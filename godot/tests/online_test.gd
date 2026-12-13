extends SceneTree
## End-to-end test of the world leaderboard against a running backend, normally
## the Firebase emulators (see `.github/workflows/backend.yml`):
##
##   firebase emulators:exec --only functions,firestore \
##     "godot --headless --path godot -s res://tests/online_test.gd -- \
##      --leaderboard-url=http://127.0.0.1:5001/pistachio-rocksgit-75387-5c432/europe-west3"
##
## It talks to the backend through the real `Leaderboard` autoload, then plays
## one (very short) run through the real menus and checks that the world tab
## shows its rank, then plays a Daily Challenge and checks that it lands on the
## day's board. Never point it at production: it posts runs.
## The local save file is backed up first and restored at the end.

const SAVE_PATH := "user://savegame.cfg"
const DEADLINE_MSEC := 90000

var _leaderboard: Node
var _failures := PackedStringArray()
var _had_save := false
var _save_backup := PackedByteArray()
var _started_msec := 0


func _initialize() -> void:
	_started_msec = Time.get_ticks_msec()
	_leaderboard = root.get_node("Leaderboard")
	_backup_save()
	_run()


func _run() -> void:
	if _leaderboard.base_url == _leaderboard.DEFAULT_URL or not _leaderboard.is_enabled():
		_fail("pass --leaderboard-url=<emulator url>; refusing to post test runs to production")
		_finish()
		return
	print("Leaderboard: ", _leaderboard.base_url)
	await _check_api()
	await _check_game_flow()
	await _check_daily_flow()
	_finish()


func _check_api() -> void:
	# A plausible run: posted, ranked and listed.
	await _begin_run("walnut")
	_expect(_leaderboard.has_session(), "start returns a session")
	var stats := _stats(42, "walnut")
	var posted: Dictionary = await _leaderboard.post_run(stats, "  Online   Test  ")
	_expect(posted["ok"], "a plausible run is accepted (%s)" % posted.get("message", ""))
	if posted["ok"]:
		_expect(posted["rank"] >= 1 and posted["total"] >= posted["rank"], "rank %d of %d" % [posted["rank"], posted["total"]])
		_expect(str(posted["entry"].get("name", "")) == "Online Test", "the server cleans the name")
		_expect(str(posted["entry"].get("character_id", "")) == "walnut", "the entry keeps the nut")
		_expect(str(posted["entry"].get("input", "")) == "touch", "the entry keeps the input method")
		_expect(int(posted["entry"].get("field_width", 0)) == 1250, "the entry keeps the field width")
		_expect(int(posted["entry"].get("near_misses", 0)) == 4 and int(posted["entry"].get("best_combo", 0)) == 5
			and int(posted["entry"].get("stomps", 0)) == 1, "the entry keeps close calls, best combo and stomps")
		var listed: Dictionary = await _leaderboard.fetch_scores(50)
		_expect(listed["ok"], "scores can be fetched")
		var ids: Array = listed.get("entries", []).map(func(entry): return str(entry.get("id", "")))
		_expect(str(posted["entry"].get("id", "")) in ids, "the posted run is listed")
		var scores: Array = listed.get("entries", []).map(func(entry): return int(entry.get("score", 0)))
		var sorted := scores.duplicate()
		sorted.sort()
		sorted.reverse()
		_expect(scores == sorted, "scores are sorted best first")

	# The session is used up.
	var again: Dictionary = await _leaderboard.post_run(stats, "Twice")
	_expect(not again["ok"] and again["status"] == "NO_SESSION", "a run can only be posted once")

	# An impossible score for a run that lasted seconds.
	await _begin_run("pistachio")
	var cheat := _stats(999999, "pistachio")
	var rejected: Dictionary = await _leaderboard.post_run(cheat, "Cheater")
	_expect(not rejected["ok"] and rejected["status"] == "PERMISSION_DENIED", "an implausible score is rejected (%s)" % rejected.get("status", ""))

	# Months that cannot have been played since the session started.
	await _begin_run("pistachio")
	var fast := _stats(400, "pistachio")
	fast["year"] = 1
	fast["month"] = 0
	fast["month_reached"] = 13
	var too_fast: Dictionary = await _leaderboard.post_run(fast, "Speedy")
	_expect(not too_fast["ok"] and too_fast["status"] == "PERMISSION_DENIED", "a year in seconds is rejected (%s)" % too_fast.get("status", ""))

	# Errors from the server arrive as statuses, not crashes.
	var bad: Dictionary = await _leaderboard.call_function("submit", {"session_id": 12})
	_expect(not bad["ok"] and bad["status"] in ["INVALID_ARGUMENT", "NOT_FOUND"], "bad input is refused (%s)" % bad.get("status", ""))


## Plays one run through the real menus and checks the world tab.
func _check_game_flow() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	# The classic 800 x 700 window: a headless window is tiny and would make a
	# phone-sized field.
	root.get_node("ScreenFit").dp_override = 1.0
	root.size = Vector2i(800, 700)
	await process_frame
	await process_frame
	var save_data := root.get_node("SaveData")
	save_data.set_post_online(true)
	main._start_run()
	while _leaderboard._starting and not _timed_out():
		await process_frame
	_expect(_leaderboard.has_session(), "starting a run opens a session")
	# Survive a moment so the run has a small, plausible score.
	await create_timer(1.0).timeout
	main._give_up()
	await process_frame
	await process_frame
	_expect(main._screen == main.Screen.NAME_ENTRY, "giving up opens the name entry")
	var name_entry := main.get_node("%NameEntryScreen")
	_expect(name_entry.get_node("%PostOnline").visible, "the post switch is shown when online")
	name_entry.name_submitted.emit("Flow Test")
	await process_frame
	_expect(main._screen == main.Screen.HIGH_SCORES, "saving opens the high scores")
	var screen := main.get_node("%HighScoresScreen")
	_expect(screen.get_node("%WorldTab").button_pressed, "the world tab is opened after a posted run")
	# Polled rather than awaited: the answer may already be in.
	var post: Dictionary = _leaderboard.last_post
	while post.is_empty() and not _timed_out():
		await process_frame
		post = _leaderboard.last_post
	_expect(post.get("ok", false), "the run is posted (%s)" % post.get("message", ""))
	if post.get("ok", false):
		# The test window is the classic 800 x 700; no real input events were sent.
		_expect(int(post["entry"].get("field_width", 0)) == 800, "a played run reports its field width")
		_expect(str(post["entry"].get("input", "x")) == "", "a run without steering reports no input method")
	# Wait for the list to load and render.
	while screen._world_loading or screen._world.is_empty():
		if _timed_out():
			break
		await process_frame
	await process_frame
	var status: String = screen.get_node("%Status").text
	_expect(status.contains("#"), "the status shows the world rank: %s" % status)
	var names := []
	for label in screen.find_children("*", "Label", true, false):
		names.append(label.text)
	_expect("Flow Test" in names, "the world tab lists the new run")
	main.queue_free()
	await process_frame


## Plays today's Daily Challenge through the real menus: it goes to the day's
## board, with the day's nut, and the daily tab shows it.
func _check_daily_flow() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var today := Daily.today()
	main._on_start_action("DailyButton")
	var game: Node = main.get_node("Game")
	_expect(game.daily_date == today and game.character_id == Daily.character_for(today),
		"the Daily Challenge plays the day's nut")
	while _leaderboard._starting and not _timed_out():
		await process_frame
	_expect(_leaderboard.has_session(), "the Daily Challenge opens a session")
	await create_timer(1.0).timeout
	main._give_up()
	await process_frame
	main.get_node("%NameEntryScreen").name_submitted.emit("Daily Test")
	await process_frame
	var screen := main.get_node("%HighScoresScreen")
	_expect(screen.get_node("%DailyTab").button_pressed, "the daily tab is opened after a Daily Challenge")
	var post: Dictionary = _leaderboard.last_post
	while post.is_empty() and not _timed_out():
		await process_frame
		post = _leaderboard.last_post
	_expect(post.get("ok", false), "the Daily Challenge is posted (%s)" % post.get("message", ""))
	if post.get("ok", false):
		_expect(str(post["entry"].get("version", "")) == Daily.board_version(today), "it lands on the day's board")
		var id := str(post["entry"].get("id", ""))
		var world: Dictionary = await _leaderboard.fetch_scores(50)
		_expect(world["ok"] and not id in world["entries"].map(func(entry): return str(entry.get("id", ""))),
			"the Daily Challenge stays off the version's board")
	while screen._world_loading or screen._world.is_empty():
		if _timed_out():
			break
		await process_frame
	await process_frame
	var names := []
	for label in screen.find_children("*", "Label", true, false):
		names.append(label.text)
	_expect("Daily Test" in names, "the daily tab lists the new run")
	_expect(root.get_node("SaveData").daily_best(today) >= 0, "the day's best is kept on the device")
	main.queue_free()
	await process_frame


func _begin_run(character_id: String) -> void:
	_leaderboard.begin_run(character_id)
	while _leaderboard._starting and not _timed_out():
		await process_frame


func _stats(score: int, character_id: String) -> Dictionary:
	return {
		"score": score,
		"year": 0,
		"month": 0,
		"month_reached": 1,
		"rocks_destroyed": 3,
		"drops_collected": 2,
		"revives": 0,
		"max_health": 20.0,
		"final_speed": 160.0,
		"acquired_skills": [],
		"achievements": [],
		"character_id": character_id,
		"version": Consts.GAME_VERSION,
		"input": "touch",
		"field_width": 1250,
		"near_misses": 4,
		"best_combo": 5,
		"stomps": 1,
	}


func _timed_out() -> bool:
	if Time.get_ticks_msec() - _started_msec < DEADLINE_MSEC:
		return false
	_fail("timed out")
	return true


func _expect(condition: bool, description: String) -> void:
	if condition:
		print("ok: ", description)
	else:
		_fail(description)


func _fail(description: String) -> void:
	_failures.append(description)
	printerr("FAIL: ", description)


func _finish() -> void:
	_restore_save()
	if _failures.is_empty():
		print("Online test passed.")
	else:
		printerr("Online test failed with %d problem(s)." % _failures.size())
	quit(1 if not _failures.is_empty() else 0)


func _backup_save() -> void:
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_save_backup = FileAccess.get_file_as_bytes(SAVE_PATH)


func _restore_save() -> void:
	if _had_save:
		var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		file.store_buffer(_save_backup)
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
