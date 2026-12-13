extends SceneTree
## Headless smoke test for the Godot build.
##
## Drives the real main scene the way a player would: it walks every menu,
## plays a short bot-controlled run with every character (ending in the name
## entry and high-score screens), using each nut's ability on the way, then
## tours a year and a half of game time so every season and every weather
## event, the meteor shower included, runs for a while. Simple invariants are checked on every frame and the process exits
## with a non-zero code when one of them fails.
##
##   godot --headless --path godot --fixed-fps 60 -s res://tests/smoke_test.gd
##
## GDScript runtime errors do not stop the engine, so CI also scans the log for
## "SCRIPT ERROR". The local save file is backed up first and restored at the end.

const ElementScript := preload("res://scripts/element.gd")
const GroundScript := preload("res://scripts/ground.gd")

const SAVE_PATH := "user://savegame.cfg"
const MAX_ELEMENTS := 400
const FPS := 60
## Game time each character plays before the bot gives up through the pause menu.
const CHARACTER_RUN_SECONDS := 40.0
## Game time spent in a quiet month during the tour; event months run in full.
const TOUR_QUIET_SECONDS := 6.0
const TOUR_MONTHS := 18

var _main: Node
var _game: Node2D
var _save_data: Node
var _failures := PackedStringArray()
var _had_save := false
var _save_backup := PackedByteArray()
var _seasons_seen := {}
var _events_seen := {}
var _level_ups := 0
var _runs_over := 0
var _choices: Array = []
var _frames := 0
## Ability ids that went off at least once, and nuts that lost shell.
var _abilities_used := {}
var _damaged := {}
var _squirrels_seen := 0
var _mutators_seen := {}


func _initialize() -> void:
	_backup_save()
	_save_data = root.get_node("SaveData")
	# Hermetic: no network access (tests/online_test.gd covers the leaderboard).
	root.get_node("Leaderboard").base_url = ""
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	_game = _main.get_node("Game")
	_game.level_up.connect(func(choices: Array) -> void:
		_level_ups += 1
		_choices = choices
	)
	_game.run_over.connect(func(_stats: Dictionary) -> void: _runs_over += 1)
	_run()


func _run() -> void:
	await _frames_pass(2)
	await _check_menus()
	await _check_unlocks()
	_check_stat_math()
	_check_baked_ahead()
	await _check_hud()
	await _check_seismic_slam()
	await _check_leaderboard_offline()
	for character in Characters.LIST:
		await _play_character(character["id"])
	await _tour_events()
	_report()
	_restore_save()
	_release_input()
	_main.queue_free()
	# Let the audio thread drop finished sounds so nothing is reported as leaked.
	# --fixed-fps runs frames faster than real time, so also give the audio
	# thread a moment of wall-clock time.
	for voice in root.get_node("Sfx").get_children():
		voice.stop()
	await _frames_pass(2)
	OS.delay_msec(250)
	await _frames_pass(2)
	quit(1 if not _failures.is_empty() else 0)


# --- Leaderboard (offline) ----------------------------------------------------


func _check_leaderboard_offline() -> void:
	var leaderboard := root.get_node("Leaderboard")
	_expect(not leaderboard.is_enabled(), "leaderboard is disabled for the smoke test")
	var response: Dictionary = await leaderboard.fetch_scores()
	_expect(not response["ok"] and response["status"] == "OFFLINE", "offline leaderboard fails cleanly")
	var payload: Dictionary = leaderboard.run_payload({
		"score": 123.0, "year": 1, "month": 2, "month_reached": 15, "rocks_destroyed": 40,
		"acquired_skills": [{"id": "agility"}, "waterAffinity"],
		"achievements": [{"id": "rockBreaker", "level": 2, "progress": 3, "target": 100}],
		"max_health": 37.5, "final_speed": 208.0, "character_id": "walnut",
		"input": "gamepad", "field_width": 1250,
	}, "  A very long name for a nut player  ")
	_expect(payload["score"] is int and payload["score"] == 123, "payload score is an int")
	_expect(payload["name"] == "A very long name for", "payload name is trimmed to 20 characters")
	_expect(Array(payload["acquired_skills"]) == ["agility", "waterAffinity"], "payload skills are plain ids")
	_expect(Array(payload["achievements"]) == [{"id": "rockBreaker", "level": 2}], "payload achievements keep id and level")
	_expect(payload["version"] == Consts.GAME_VERSION, "payload carries the game version")
	_expect(payload["input"] == "gamepad" and payload["field_width"] == 1250, "payload carries input and field width")
	var unknown: Dictionary = leaderboard.run_payload({"input": "", "field_width": 0}, "Nut")
	_expect(not unknown.has("input") and not unknown.has("field_width"), "unknown input and width are left out")
	_expect(not unknown.has("best_combo") and not unknown.has("stomps"), "a payload without combo stats leaves them out")
	var combo: Dictionary = leaderboard.run_payload({"best_combo": 7.0, "stomps": 2}, "Nut")
	_expect(combo["best_combo"] is int and combo["best_combo"] == 7 and combo["stomps"] == 2 and not combo.has("near_misses"),
		"payload carries the best combo and stomps")
	# The world tab explains that the leaderboard is off instead of hanging.
	var screen := _main.get_node("%HighScoresScreen")
	_main._set_screen(_main.Screen.HIGH_SCORES)
	screen.present()
	screen.get_node("%WorldTab").pressed.emit()
	await _frames_pass(2)
	_expect(_label_texts(screen).any(func(text): return text.contains("turned off")), "world tab reports the disabled leaderboard")
	screen.get_node("%DeviceTab").pressed.emit()
	await _frames_pass(2)
	_main._show_start()
	await _frames_pass(2)


func _label_texts(node: Node) -> Array:
	var texts := []
	for child in node.find_children("*", "Label", true, false):
		if child.is_visible_in_tree():
			texts.append(child.text)
	return texts


# --- Menus -------------------------------------------------------------------


func _check_menus() -> void:
	_expect(_screen() == _main.Screen.START, "starts on the start screen")
	for button in ["CharacterButton", "ScoresButton", "InstructionsButton", "AboutButton"]:
		_main._on_start_action(button)
		await _frames_pass(3)
		_expect(_screen() != _main.Screen.START, "%s opens a screen" % button)
		_expect(not _game.running, "%s does not start the game" % button)
		# Esc returns to the start screen from every sub-menu.
		await _tap("pause")
		_expect(_screen() == _main.Screen.START, "pause key leaves the %s screen" % button)

	var muted: bool = _save_data.get_muted()
	await _tap("toggle_mute")
	_expect(_save_data.get_muted() != muted, "M toggles the saved mute setting")
	await _tap("toggle_mute")
	_expect(_save_data.get_muted() == muted, "M toggles mute back")


# --- Unlocks and stats -------------------------------------------------------


func _check_unlocks() -> void:
	# Start from an empty save; the real one is restored at the end.
	_save_data._config = ConfigFile.new()
	_expect(_save_data.is_unlocked(Characters.DEFAULT_ID), "the pistachio is always unlocked")
	_expect(not _save_data.is_unlocked("chestnut"), "the chestnut starts locked")
	_expect(_save_data.unlocked_count() == 1, "a fresh save has one nut")

	_main._on_start_action("CharacterButton")
	await _frames_pass(2)
	_main.get_node("%CharacterSelect").character_chosen.emit("chestnut")
	await _frames_pass(2)
	_expect(_save_data.get_selected_character() == Characters.DEFAULT_ID, "a locked nut cannot be chosen")
	await _tap("pause")

	var fresh: Array[String] = _save_data.record_run({"month_reached": 4, "rocks_destroyed": 30})
	_expect(Array(fresh) == ["chestnut"], "reaching month 4 unlocks the chestnut (got %s)" % [fresh])
	fresh = _save_data.record_run({"month_reached": 2, "rocks_destroyed": 70, "drops_collected": 10})
	_expect(Array(fresh) == ["walnut"], "100 smashed rocks in total unlock the walnut (got %s)" % [fresh])
	_expect(_save_data.progress_value("runs") == 2, "runs are counted")
	_expect(_save_data.progress_value("best_month") == 4, "the best month is kept")

	# Old saves get their progress from the stored high scores.
	var old := ConfigFile.new()
	old.set_value("scores", "0.3.0", [{"year": 0, "month": 9, "rocks_destroyed": 120, "score": 300}])
	_save_data._config = old
	_save_data._migrate_progress()
	for id in ["chestnut", "walnut", "almond", "acorn"]:
		_expect(_save_data.is_unlocked(id), "migration from old scores unlocks %s" % id)
	_expect(not _save_data.is_unlocked("coconut"), "migration keeps the coconut locked")

	_save_data.unlock_all()
	_expect(_save_data.unlocked_count() == Characters.LIST.size(), "unlock_all unlocks every nut")


func _check_stat_math() -> void:
	_expect(Characters.LIST.size() == 8, "there are eight nuts")
	var walnut := NutStats.new(Characters.get_by_id("walnut"))
	_expect(is_equal_approx(walnut.value("health"), 30.0), "the walnut starts with 30 HP")
	walnut.add_bonus("health", Skills.FORTIFICATION_BONUS)
	_expect(is_equal_approx(walnut.value("health"), 37.5), "Shell Fortification gives the walnut +7.5 HP")
	var pistachio := NutStats.new(Characters.get_by_id("pistachio"))
	pistachio.add_bonus("health", Skills.FORTIFICATION_BONUS)
	_expect(is_equal_approx(pistachio.value("health"), 25.0), "Shell Fortification still gives the pistachio +5 HP")
	var hazelnut := NutStats.new(Characters.get_by_id("hazelnut"))
	hazelnut.add_bonus("heal", Skills.WATER_AFFINITY_BONUS)
	_expect(is_equal_approx(hazelnut.value("heal"), 4.5), "Water Affinity gives the hazelnut +1.5 healing")
	var coconut := Characters.get_by_id("coconut")
	_expect(Characters.shelled_size(coconut).is_equal_approx(Vector2(50, 60)), "the coconut is a bigger target")
	_expect(not Skills.describe(Skills.get_by_id("shellFortification"), walnut).is_empty(), "skills describe their effect")


## A charged Seismic Slam goes off on the next landing, whether the jump was
## tapped or held. The fixed 60 Hz steps bring a jump back down to exactly the
## ground line, which once did not count as landing.
func _check_seismic_slam() -> void:
	_main._show_start()
	_main._start_run()
	for i in 5:
		await physics_frame
	for mode in ["tapped", "held"]:
		_game.player.seismic_slam_ready = true
		_game._shake_timer = 0.0
		Input.action_press("jump")
		var fired := false
		for i in 120:
			await physics_frame
			_game.player.health = _game.player.max_health
			if i == 3 and mode == "tapped":
				Input.action_release("jump")
			if not _game.player.seismic_slam_ready:
				fired = true
				break
		Input.action_release("jump")
		_expect(fired and _game._shake_timer > 0.0, "a Seismic Slam goes off on landing (jump %s)" % mode)
		for i in 60:
			await physics_frame
	_main._show_start()


## Month changes must not wait for work a TV stick needs long for: every
## meadow a run can show and every sound are ready (baked and rendered on
## worker threads since startup), and events that leave the grass alone keep
## the season's meadow.
func _check_baked_ahead() -> void:
	_expect(GroundScript.meadow_look("spring", "storm") == GroundScript.meadow_look("spring", ""),
		"a storm keeps the spring meadow")
	_expect(GroundScript.meadow_look("summer", "meteorShower") == GroundScript.meadow_look("summer", ""),
		"a meteor shower keeps the summer meadow")
	_expect(GroundScript.meadow_look("summer", "thunderstorm") != GroundScript.meadow_look("summer", ""),
		"a thunderstorm darkens the meadow")
	var width: float = _game.ground_decor.game_width
	var spring: ArrayMesh = GroundScript.meadow("spring", "", width)
	_expect(spring != null and GroundScript.meadow("spring", "storm", width) == spring, "the storm reuses the spring mesh")
	GroundScript._finish_bakes()
	for scene in GroundScript.SCENES:
		var look := GroundScript.meadow_look(scene[0], scene[1])
		_expect(GroundScript._meadows.has(look), "the %s meadow is baked ahead" % look)
	var sfx := root.get_node("Sfx")
	for key in sfx.SOUNDS:
		sfx._stream(key)
	_expect(sfx._renders.is_empty() and sfx._cache.size() == sfx.SOUNDS.size(), "every sound is rendered")


# --- HUD ---------------------------------------------------------------------


func _check_hud() -> void:
	_expect(is_zero_approx(SeasonGauge.season_fill(1, 0.0)), "the season icon starts empty")
	_expect(is_equal_approx(SeasonGauge.season_fill(5, 15.0), 0.5), "halfway through a season the icon is half full")
	_expect(is_equal_approx(SeasonGauge.season_fill(6, Consts.MONTH_DURATION), 1.0), "the season icon is full at its end")
	_expect(is_zero_approx(SeasonGauge.season_fill(7, 0.0)), "the next season starts empty")

	_main._on_start_action("PlayButton")
	await _frames_pass(2)
	var hud: Hud = _main.get_node("Hud")
	_game.month_counter = 5
	_game.time_in_month = 15.0
	_game.current_event = "storm"
	for i in Consts.ROCK_BREAKER_TARGET / 2:
		_game.achievements.add_progress("rockBreaker")
	for i in Consts.RAIN_DANCER_TARGET:
		_game.achievements.add_progress("rainDancer")
	hud.refresh(_game)
	var gauge: SeasonGauge = hud.get_node("%SeasonGauge")
	_expect(gauge.season() == "summer" and is_equal_approx(gauge.fill(), 0.5), "the HUD shows the season and its progress")
	_expect(hud.get_node("%EventIcon").visible, "the HUD shows the running event")
	_expect(is_equal_approx(hud.badge("rockBreaker").ratio(), 0.5), "a badge ring shows the way to the next level")
	_expect(hud.badge("rainDancer").reached() == 1 and is_zero_approx(hud.badge("rainDancer").ratio()),
		"a completed badge shows its level and starts its ring again")
	_expect(hud.badge("shellEvader").reached() == 0, "a badge shows no level before it is reached")
	# Leave without finishing the run, so nothing is recorded.
	_main._show_start()
	await _frames_pass(2)
	_expect(_screen() == _main.Screen.START and not _game.running, "back to the start screen after the HUD check")


# --- Character runs ----------------------------------------------------------


func _play_character(id: String) -> void:
	_main._on_start_action("CharacterButton")
	await _frames_pass(2)
	_main.get_node("%CharacterSelect").character_chosen.emit(id)
	await _frames_pass(2)
	_expect(_save_data.get_selected_character() == id, "%s can be selected" % id)
	_expect(_screen() == _main.Screen.START, "choosing %s returns to the start screen" % id)

	_main._on_start_action("PlayButton")
	await _frames_pass(1)
	_expect(_game.running, "%s run starts" % id)
	_expect(_game.character_id == id, "run uses %s" % id)
	var character := Characters.get_by_id(id)
	var expected_health := NutStats.new(character).value("health")
	_expect(is_equal_approx(_game.max_health, expected_health), "%s starts with %s HP" % [id, expected_health])
	_expect(is_equal_approx(_game.damage_reduction, Characters.perk(character, "damage_reduction")), "%s has its damage perk" % id)
	_expect(_game.extra_lives == int(Characters.perk(character, "extra_lives")), "%s has its extra lives" % id)

	var runs_before := _runs_over
	var paused_once := false
	var frames := int(CHARACTER_RUN_SECONDS * FPS)
	for i in frames:
		if _runs_over > runs_before:
			break
		if _screen() == _main.Screen.LEVEL_UP:
			_pick_skill()
		if not paused_once and i == FPS * 3 and _game.running:
			paused_once = true
			await _check_pause()
		_bot_step()
		await process_frame
		_check_invariants(id)

	if _runs_over == runs_before:
		# Still alive: end the run from the pause menu, which keeps the score.
		await _tap("pause")
		_expect(_screen() == _main.Screen.PAUSED, "%s run can be paused before giving up" % id)
		_main.get_node("%PauseScreen").give_up_pressed.emit()
		await _frames_pass(2)
	_release_input()
	var ability := Abilities.for_character(id)
	if ability["id"] != "milk" or _damaged.has(id):
		_expect(_abilities_used.has(ability["id"]), "%s used its ability (%s)" % [id, ability["name"]])
	_expect(_runs_over == runs_before + 1, "%s run ends exactly once" % id)
	_expect(_screen() == _main.Screen.NAME_ENTRY, "%s run ends on the name entry screen" % id)

	var scores_before: int = _save_data.get_high_scores().size()
	_main.get_node("%NameEntryScreen").name_submitted.emit("Smoke Bot")
	await _frames_pass(2)
	_expect(_screen() == _main.Screen.HIGH_SCORES, "saving the score opens the high scores")
	var scores: Array = _save_data.get_high_scores()
	_expect(
		scores.size() == mini(scores_before + 1, _save_data.MAX_SCORES),
		"%s score is stored" % id
	)
	await _tap("pause")
	_expect(_screen() == _main.Screen.START, "back to the start screen after %s" % id)


func _check_pause() -> void:
	await _tap("pause")
	_expect(_screen() == _main.Screen.PAUSED, "pause key opens the pause menu")
	_expect(not _game.running, "pausing stops the simulation")
	var score_before: float = _game.score
	await _frames_pass(10)
	_expect(is_equal_approx(_game.score, score_before), "score does not grow while paused")
	await _tap("pause")
	_expect(_screen() == _main.Screen.PLAYING, "pause key resumes")
	_expect(_game.running, "resuming restarts the simulation")


# --- Season and event tour ---------------------------------------------------


func _tour_events() -> void:
	_main._on_character_chosen(Characters.DEFAULT_ID)
	await _frames_pass(1)
	_main._on_start_action("PlayButton")
	await _frames_pass(1)
	var runs_before := _runs_over
	# Plenty of phoenix revivals so the bot sees the whole calendar.
	_game.extra_lives = 999

	while _game.month_counter <= TOUR_MONTHS and _runs_over == runs_before:
		var month: int = _game.month_counter
		var event_month := (month - 1) % 3 == 2
		if not event_month:
			_game.time_in_month = maxf(_game.time_in_month, Consts.MONTH_DURATION - TOUR_QUIET_SECONDS)
		while _game.month_counter == month and _runs_over == runs_before:
			if _screen() == _main.Screen.LEVEL_UP:
				_pick_skill()
				break
			_bot_step()
			await process_frame
			_check_invariants("tour month %d" % month)
		await process_frame

	_release_input()
	_expect(_runs_over == runs_before, "tour run survives with extra lives")
	_expect(_level_ups >= TOUR_MONTHS, "a skill is offered after every month")
	for season in ["spring", "summer", "autumn", "winter"]:
		_expect(_seasons_seen.has(season), "season %s was played" % season)
	for event in ["storm", "thunderstorm", "earthquake", "blizzard", "meteorShower"]:
		_expect(_events_seen.has(event), "event %s was played" % event)

	_main._pause()
	await _frames_pass(1)
	_main.get_node("%PauseScreen").give_up_pressed.emit()
	await _frames_pass(2)
	_expect(_screen() == _main.Screen.NAME_ENTRY, "giving up shows the run summary")
	await _tap("pause")
	_main._show_start()
	await _frames_pass(1)


# --- Helpers -----------------------------------------------------------------


## Moves towards the nearest water drop and steps away from rocks about to land.
func _bot_step() -> void:
	if not _game.running:
		_release_input()
		return
	var player: Node2D = _game.player
	var px: float = player.center().x
	var target := px
	var best := INF
	var dodge := 0
	for element in _game.elements_root.get_children():
		var ex: float = element.position.x + element.size * 0.5
		var ey: float = element.position.y + element.size * 0.5
		if element.kind == ElementScript.Kind.WATER or element.kind == ElementScript.Kind.SNOW:
			var distance := absf(ex - px) + (Consts.GROUND_Y - ey) * 0.5
			if distance < best:
				best = distance
				target = ex
		elif ey > Consts.GROUND_Y - 240.0 and absf(ex - px) < 56.0:
			dodge = 1 if px >= ex else -1
	var direction := dodge
	if direction == 0 and absf(target - px) > 14.0:
		direction = 1 if target > px else -1
	_set_action("move_left", direction < 0)
	_set_action("move_right", direction > 0)
	_set_action("jump", randf() < 0.03)
	# The ability, through the input map like a key press: now and then, in
	# mid-air for a second jump and with a cracked shell for a drink.
	var useful := true
	match _game.ability["id"]:
		"doubleJump":
			useful = not player.is_on_ground()
		"milk":
			useful = player.health < player.max_health
	if useful and _game.ability_ready() and randf() < 0.02:
		var press := InputEventAction.new()
		press.action = "ability"
		press.pressed = true
		Input.parse_input_event(press)
		var release := InputEventAction.new()
		release.action = "ability"
		Input.parse_input_event(release)


func _pick_skill() -> void:
	_expect(not _choices.is_empty(), "level up offers skills")
	if _choices.is_empty():
		_main._on_skill_chosen({"id": "none"})
		return
	_main.get_node("%LevelUpScreen").skill_chosen.emit(_choices[randi() % _choices.size()])
	_choices = []


func _check_invariants(context: String) -> void:
	_frames += 1
	if not _game.running:
		return
	_seasons_seen[_game.season] = true
	if _game.current_event != "":
		_events_seen[_game.current_event] = true
	if _game.current_mutator != "":
		_mutators_seen[_game.current_mutator] = true
	if _game.ability_charges < _game.ability_max_charges:
		_abilities_used[_game.ability["id"]] = true
	if _game._squirrel.state == _game._squirrel.State.EMERGING and _game._squirrel._timer >= _game._squirrel.EMERGE_TIME - 1.0 / FPS:
		_squirrels_seen += 1
	var player: Node2D = _game.player
	if player.health < player.max_health:
		_damaged[_game.character_id] = true
	_expect(_game.combo >= 0 and _game.best_combo >= _game.combo, "%s: the best combo is at least the combo" % context)
	_expect(_game.ability_cooldown <= _game.recharge_time() + 0.001, "%s: the recharge stays within its length" % context)
	_expect(_game.orb_recharge.size() <= Skills.MAX_ORBS
		and _game.orb_recharge.all(func(rest): return rest >= 0.0 and rest <= Skills.ORB_RECHARGE)
		and _game._orb_root.get_child_count() == _game.orb_recharge.size()
		and _game.orb_positions().all(func(point): return point.y <= Consts.GROUND_Y - _game.ORB_SIZE + 0.01),
		"%s: the orbs stay in order, above the ground" % context)
	_expect(_game.ability_charges >= 0 and _game.ability_charges <= _game.ability_max_charges, "%s: charges stay in range" % context)
	_expect(player.position.y + player.shelled_size().y <= Consts.GROUND_Y + 0.5, "%s: the nut never sinks into the ground" % context)
	_expect(_game.current_event == "" or not _game._squirrel.is_active(), "%s: no squirrels during an event" % context)
	_expect(_game.current_event == "" or _game.current_mutator == "", "%s: no odd weather during an event" % context)
	var health: float = player.health
	_expect(is_finite(health), "%s: health is a number" % context)
	_expect(health >= 0.0 and health <= player.max_health + 0.001, "%s: health %.2f within 0..%.2f" % [context, health, player.max_health])
	_expect(is_equal_approx(player.max_health, _game.max_health), "%s: player and game agree on max HP" % context)
	_expect(player.position.is_finite(), "%s: player position is finite" % context)
	var centre_x: float = player.center().x
	_expect(centre_x >= -1.0 and centre_x <= _game._game_width + 1.0, "%s: player stays on screen (x=%.1f)" % [context, centre_x])
	_expect(_game.elements_root.get_child_count() < MAX_ELEMENTS, "%s: element count stays bounded" % context)
	_expect(_game.particles.count() <= Consts.MAX_PARTICLES, "%s: particle count stays bounded" % context)
	_expect(is_finite(_game.score) and _game.score >= 0.0, "%s: score is valid" % context)


func _expect(condition: bool, description: String) -> void:
	if condition:
		return
	# Report each distinct failure once instead of once per frame.
	if description in _failures:
		return
	_failures.append(description)
	printerr("FAIL: ", description)


func _screen() -> int:
	return _main._screen


func _tap(action: String) -> void:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	Input.parse_input_event(press)
	await _frames_pass(1)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)
	await _frames_pass(2)


func _set_action(action: String, pressed: bool) -> void:
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _release_input() -> void:
	for action in ["move_left", "move_right", "jump"]:
		Input.action_release(action)


func _frames_pass(count: int) -> void:
	for i in count:
		await process_frame


func _report() -> void:
	print("Smoke test: %d frames, %d level ups, %d finished runs." % [_frames, _level_ups, _runs_over])
	print("Seasons: %s" % ", ".join(PackedStringArray(_seasons_seen.keys())))
	print("Events: %s" % ", ".join(PackedStringArray(_events_seen.keys())))
	print("Odd weather: %s" % ", ".join(PackedStringArray(_mutators_seen.keys())))
	print("Abilities used: %s; squirrels: %d" % [", ".join(PackedStringArray(_abilities_used.keys())), _squirrels_seen])
	if _failures.is_empty():
		print("Smoke test passed.")
	else:
		printerr("Smoke test failed with %d problem(s)." % _failures.size())


func _backup_save() -> void:
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_save_backup = FileAccess.get_file_as_bytes(SAVE_PATH)


func _restore_save() -> void:
	if _had_save:
		var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if file:
			file.store_buffer(_save_backup)
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
