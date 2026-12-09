extends SceneTree
## Checks that a run is equally hard on every screen shape and frame rate.
##
##     godot --headless --path godot -s res://tests/fairness_test.gd
##
## Screen shapes (the classic 8:7 window, 16:9, 20:9 and a phone held upright):
## - the sky above the ground is equally tall, so a rock is seen equally early;
## - every 800 px stretch gets as many rocks and drops per second as the
##   classic window, in quiet months, late months and during events;
## - a Seismic Slam smashes the same number of rocks, in the middle and at
##   either wall.
##
## Phones held upright in the browser get a note to turn sideways; it sits on
## the ground below the field.
##
## Frame rates: the test starts itself again with `--fixed-fps` 30, 60 and 144
## (`-- --replay`) and plays the same seeded, scripted run each time. Score,
## shell, position, jump height and every other result must match to the bit.

const ElementScript := preload("res://scripts/element.gd")

## Window sizes. At this scale the play field is 800, 1244 and 1556 px wide,
## and 800 px wide with extra ground below when the phone is held upright.
const WINDOWS: Array[Vector2i] = [
	Vector2i(800, 700), Vector2i(1244, 700), Vector2i(1556, 700), Vector2i(800, 1731)
]
const FRAME_RATES := [30, 60, 144]
const REPLAY_ARGUMENT := "--replay"
const REPLAY_PREFIX := "REPLAY "
## Long enough for a storm (month 3) and a thunderstorm (month 6).
const REPLAY_STEPS := 60 * 200
const REPLAY_SEED := 2024
const STEP := 1.0 / 60.0
## Simulated seconds per spawn sample.
const SAMPLE_SECONDS := 600
## [month, event] pairs: a quiet start, a late month at the spawn cap, and events.
const SAMPLES := [[1, ""], [20, ""], [6, "thunderstorm"], [20, "meteorShower"]]
## Spawn timers are exact, so the totals may only differ by a spawn or two.
const TOTAL_TOLERANCE := 0.01
## Rocks land at random places, so one 800 px stretch is a statistical sample.
const STRETCH_TOLERANCE := 0.05
## Jump apex with steps of 1/60 s: 600² / (2 · 1500) - 600 / 60 / 2.
const JUMP_HEIGHT := 115.0
const SLAM_ROCK_SPACING := 40.0
const SLAM_ROCKS := 20

var _game: Node2D
var _hint: RotateHint
var _hud: Hud
var _failures := PackedStringArray()
var _checks := 0
## Per [month, event]: rocks and drops per second on the classic field.
var _baseline: Dictionary = {}


func _initialize() -> void:
	# Hermetic: no network access.
	root.get_node("Leaderboard").base_url = ""
	_game = load("res://scenes/game.tscn").instantiate()
	root.add_child(_game)
	if REPLAY_ARGUMENT in OS.get_cmdline_user_args():
		_replay()
	else:
		_run()


func _run() -> void:
	_hint = RotateHint.new()
	_hint.force_touch = true
	root.add_child(_hint)
	_hud = load("res://scenes/ui/hud.tscn").instantiate()
	root.add_child(_hud)
	await process_frame
	for window in WINDOWS:
		root.size = window
		await process_frame
		await process_frame
		var label := "%dx%d" % [window.x, window.y]
		_check_field(window, label)
		_hud.refresh(_game)
		await process_frame
		_check_hud(window, label)
		_check_hint(window, label)
		_check_spawns(label)
		_check_slam(label)
	_game.stop()
	_check_fall_time()
	_check_run_report()
	_check_frame_rates()
	print("Fairness test: %d checks." % _checks)
	if _failures.is_empty():
		print("Fairness test passed.")
	else:
		printerr("Fairness test failed with %d problem(s)." % _failures.size())
	quit(1 if not _failures.is_empty() else 0)


# --- Screen shapes -------------------------------------------------------------


func _check_field(window: Vector2i, label: String) -> void:
	_game.start_run(Characters.DEFAULT_ID, 1)
	_game.stop()
	var expected_width := maxf(Consts.GAME_WIDTH, Consts.GAME_HEIGHT * window.x / float(window.y))
	_expect(absf(_game._game_width - expected_width) < 1.0,
		"%s: the field is %.0f px wide (got %.0f)" % [label, expected_width, _game._game_width])
	# The world is anchored at the top: no screen shows sky above y = 0, so the
	# warning time before a rock lands is the same everywhere.
	var top: Vector2 = _game.get_viewport().get_canvas_transform().affine_inverse() * Vector2.ZERO
	_expect(is_zero_approx(top.y), "%s: the top of the screen is the top of the sky (y = %.1f)" % [label, top.y])
	_expect(_game.get_viewport_rect().size.y >= Consts.GAME_HEIGHT - 0.5, "%s: the whole ground is visible" % label)


## The HUD covers no more of the sky on one screen than on another: the
## status bar takes the same strip at the top and the badges sit on the lawn,
## where nothing falls. With room below the field, all of it moves there.
func _check_hud(window: Vector2i, label: String) -> void:
	var view := _game.get_viewport_rect().size
	var bar: Rect2 = _hud.get_node("Root/Top").get_global_rect()
	var badges: Rect2 = _hud.get_node("%Badges").get_global_rect()
	_expect(_hud.get_node("%Badges").get_child_count() == 3, "%s: one badge per achievement" % label)
	_expect(badges.end.y <= view.y and badges.end.x <= view.x, "%s: the badges are on screen (%s)" % [label, badges])
	var upright := window.y > window.x
	_expect(_hud.is_docked() == upright, "%s: the HUD is %s" % [label, "below the field" if upright else "on the field"])
	if _hud.is_docked():
		_expect(bar.position.y >= Consts.GAME_HEIGHT, "%s: the status bar is below the field (%s)" % [label, bar])
		_expect(badges.position.y >= bar.end.y, "%s: the badges are below the status bar" % label)
		_expect(badges.end.y <= Consts.GAME_HEIGHT + Hud.DOCK_HEIGHT, "%s: the dock is %.0f px tall" % [label, Hud.DOCK_HEIGHT])
	else:
		_expect(is_equal_approx(bar.position.y, Hud.MARGIN) and bar.end.y <= Hud.MARGIN + Hud.BAR_HEIGHT + 0.5,
			"%s: the status bar keeps to its strip at the top (%s)" % [label, bar])
		_expect(badges.position.y >= Consts.GROUND_Y, "%s: the badges sit on the lawn (%s)" % [label, badges])


func _check_hint(window: Vector2i, label: String) -> void:
	var upright := window.y > window.x
	_expect(_hint.is_shown() == upright, "%s: the turn-sideways note is %s" % [label, "shown" if upright else "hidden"])
	if upright:
		var rect := _hint.panel_rect()
		var below := Consts.GAME_HEIGHT + Hud.dock_height(Vector2(window))
		_expect(rect.position.y >= below and rect.end.y <= _game.get_viewport_rect().size.y,
			"%s: the note sits on the ground below the field and the HUD (%s)" % [label, rect])
	_expect(not RotateHint.applies(Vector2(800, 1731), false), "the note is only for touch screens in the browser")


## Spawns for a while at every [month, event] and counts what comes down.
func _check_spawns(label: String) -> void:
	var width: float = _game._game_width
	var stretches := width / Consts.GAME_WIDTH
	for sample in SAMPLES:
		var month: int = sample[0]
		var event: String = sample[1]
		var name := "%s, month %d%s" % [label, month, (" " + event) if event != "" else ""]
		_game.start_run(Characters.DEFAULT_ID, 7)
		_game.stop()
		_game.month_counter = month
		_game.current_event = event
		var rocks := 0
		var rocks_in_stretch := 0
		var drops := 0
		var spawn_heights_ok := true
		for step in SAMPLE_SECONDS * 60:
			_game._spawn_elements(STEP)
			for element in _game.elements_root.get_children():
				if element.is_queued_for_deletion():
					continue
				if not is_equal_approx(element.position.y, -element.size):
					spawn_heights_ok = false
				if element.is_hazard():
					rocks += 1
					if element.hitbox().get_center().x < Consts.GAME_WIDTH:
						rocks_in_stretch += 1
				else:
					drops += 1
				_game.elements_root.remove_child(element)
				element.free()
		_expect(spawn_heights_ok, "%s: everything starts just above the top edge" % name)

		var rates: Dictionary = _game.spawn_rates(month, event, width, _game.water_spawn_interval)
		var rocks_per_second := rocks / float(SAMPLE_SECONDS)
		var drops_per_second := drops / float(SAMPLE_SECONDS)
		_expect_close(rocks_per_second, rates["rocks"], TOTAL_TOLERANCE, "%s: rocks per second follow spawn_rates" % name)
		_expect_close(drops_per_second, rates["drops"], TOTAL_TOLERANCE, "%s: drops per second follow spawn_rates" % name)

		var key := "%d|%s" % [month, event]
		var per_stretch := {
			"rocks": rocks_per_second / stretches,
			"drops": drops_per_second / stretches,
			"stretch": rocks_in_stretch / float(SAMPLE_SECONDS),
		}
		if not _baseline.has(key):
			_baseline[key] = per_stretch
			continue
		var base: Dictionary = _baseline[key]
		_expect_close(per_stretch["rocks"], base["rocks"], TOTAL_TOLERANCE, "%s: rocks per 800 px as on the classic field" % name)
		_expect_close(per_stretch["drops"], base["drops"], TOTAL_TOLERANCE, "%s: drops per 800 px as on the classic field" % name)
		_expect_close(per_stretch["stretch"], base["stretch"], STRETCH_TOLERANCE, "%s: the leftmost 800 px get as many rocks as the classic field" % name)


## A row of rocks across the whole field; a slam in the middle and at either
## wall must smash the same 800 px worth of them.
func _check_slam(label: String) -> void:
	var width: float = _game._game_width
	var window: Vector2 = _game.slam_window(width * 0.5, width)
	_expect(is_equal_approx(window.y - window.x, minf(Consts.GAME_WIDTH, width)), "%s: the slam reaches 800 px" % label)
	for spot in ["left wall", "middle", "right wall"]:
		_game.start_run(Characters.DEFAULT_ID, 3)
		_game.stop()
		var player: Node2D = _game.player
		var player_width: float = player.shelled_size().x
		match spot:
			"left wall":
				player.position.x = 0.0
			"middle":
				player.position.x = width * 0.5 - player_width * 0.5
			"right wall":
				player.position.x = width - player_width
		var x := SLAM_ROCK_SPACING * 0.5
		while x < width:
			var rock := ElementScript.new()
			rock.position = Vector2(x - 15.0, 200.0)
			_game.elements_root.add_child(rock)
			rock.setup(ElementScript.Kind.ROCK, 30.0, 100.0, 1, Color.GRAY)
			x += SLAM_ROCK_SPACING
		player.seismic_slam_ready = true
		_game._try_seismic_slam()
		_expect(_game.rocks_destroyed == SLAM_ROCKS,
			"%s: a slam at the %s smashes %d rocks (got %d)" % [label, spot, SLAM_ROCKS, _game.rocks_destroyed])
		_expect(is_equal_approx(_game.score, SLAM_ROCKS * _game.SLAM_POINTS),
			"%s: a slam at the %s scores %d points" % [label, spot, SLAM_ROCKS * _game.SLAM_POINTS])
		_game._clear_elements()


# --- Balance -------------------------------------------------------------------


## The sky is taller than the one the speeds were balanced for; elements fall
## faster so they still take as long to land.
func _check_fall_time() -> void:
	for size in [Consts.MIN_ELEMENT_SIZE, Consts.MAX_ELEMENT_SIZE]:
		for speed in [Consts.MIN_ELEMENT_SPEED, Consts.MAX_ELEMENT_SPEED]:
			var balanced: float = (Consts.BALANCED_SKY + size) / speed
			var actual: float = (Consts.GROUND_Y + size) / _game.fall_speed(speed, size)
			_expect(is_equal_approx(actual, balanced),
				"a %d px element at %d px/s lands after %.3f s as balanced (got %.3f s)" % [size, speed, balanced, actual])


# --- What a run reports -------------------------------------------------------


## Input method and field width go with every run, for the leaderboard.
func _check_run_report() -> void:
	var key := InputEventKey.new()
	key.pressed = true
	var drift := InputEventJoypadMotion.new()
	drift.axis_value = 0.2
	var stick := InputEventJoypadMotion.new()
	stick.axis_value = -0.8
	var touch := InputEventScreenTouch.new()
	_expect(_game.input_kind(key) == "keyboard", "a key press counts as keyboard")
	_expect(_game.input_kind(drift) == "", "stick drift does not count")
	_expect(_game.input_kind(stick) == "gamepad", "a stick push counts as gamepad")
	_expect(_game.input_kind(touch) == "touch", "a touch counts as touch")
	_game.start_run(Characters.DEFAULT_ID, 5)
	_expect(_game.dominant_input() == "", "a run without steering reports no input method")
	_game._input_steps = {"keyboard": 10, "touch": 30}
	_expect(_game.dominant_input() == "touch", "the controls used most are reported")
	_game._widest_field = 1244.0
	_expect(_game.field_width() == 1250, "the field width is rounded to 50 px")
	_game.stop()


# --- Frame rates ---------------------------------------------------------------


func _check_frame_rates() -> void:
	var results := {}
	for fps in FRAME_RATES:
		var output := []
		var arguments := [
			"--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--fixed-fps", str(fps), "-s", "res://tests/fairness_test.gd", "--", REPLAY_ARGUMENT,
		]
		var code := OS.execute(OS.get_executable_path(), arguments, output, true)
		var text := "\n".join(PackedStringArray(output))
		_expect(code == 0, "%d fps: the replay exits cleanly (code %d)" % [fps, code])
		_expect(not text.contains("SCRIPT ERROR"), "%d fps: the replay logs no script errors" % fps)
		for line in text.split("\n"):
			if line.begins_with(REPLAY_PREFIX):
				var parsed: Variant = JSON.parse_string(line.trim_prefix(REPLAY_PREFIX))
				if parsed is Dictionary:
					results[fps] = parsed
		if not results.has(fps):
			_expect(false, "%d fps: the replay reports its result" % fps)
			printerr(text)
			continue
		var result: Dictionary = results[fps]
		print("%d fps: score %s, month %d, rocks %d, drops %d, revives %d, jump %.4f px" % [
			fps, result["score"], int(result["month"]), int(result["rocks"]), int(result["drops"]),
			int(result["revives"]), float(result["jump"])])
		_expect(int(result["month"]) >= 7, "%d fps: the replay reaches month 7" % fps)
		_expect(int(result["rocks"]) > 0 and int(result["drops"]) > 0, "%d fps: the replay smashes rocks and drinks" % fps)
		_expect(absf(float(result["jump"]) - JUMP_HEIGHT) < 0.01,
			"%d fps: a jump is %.0f px high (got %.4f)" % [fps, JUMP_HEIGHT, float(result["jump"])])
	if results.size() == FRAME_RATES.size():
		var reference: Dictionary = results[FRAME_RATES[0]]
		for fps in FRAME_RATES:
			_expect(results[fps]["hash"] == reference["hash"],
				"%d fps plays exactly the same run as %d fps" % [fps, FRAME_RATES[0]])


## Child process: plays the scripted run and prints its fingerprint.
func _replay() -> void:
	var driver := ReplayDriver.new()
	driver.game = _game
	driver.steps_to_play = REPLAY_STEPS
	root.add_child(driver)
	await process_frame
	_game.level_up.connect(func(choices: Array) -> void: _game.apply_skill(choices[0]))
	_game.start_run(Characters.DEFAULT_ID, REPLAY_SEED)
	# Survive the whole script: a revive is part of the result, not its end.
	_game.extra_lives = 999
	await driver.finished
	print(REPLAY_PREFIX + JSON.stringify(driver.result))
	quit(0)


## Plays a fixed input script, one entry per simulation step. It runs before
## the game in every step (lower physics priority), like real input would.
class ReplayDriver extends Node:
	signal finished

	var game: Node2D
	var steps_to_play := 0
	var result: Dictionary = {}
	var _step := 0
	var _highest := 0.0

	func _init() -> void:
		process_physics_priority = -100

	func _physics_process(_delta: float) -> void:
		if game == null or not game.running or not result.is_empty():
			return
		var player: Node2D = game.player
		var ground_top: float = Consts.GROUND_Y - player.shelled_size().y
		_highest = maxf(_highest, ground_top - player.position.y)
		if _step == steps_to_play:
			game.stop()
			_release()
			result = _fingerprint()
			finished.emit()
			return
		var phase := _step % 240
		_press("move_right", phase < 110)
		_press("move_left", phase >= 120 and phase < 230)
		_press("jump", _step % 53 == 0)
		_step += 1

	func _press(action: String, pressed: bool) -> void:
		if pressed:
			Input.action_press(action)
		else:
			Input.action_release(action)

	func _release() -> void:
		for action in ["move_left", "move_right", "jump"]:
			Input.action_release(action)

	func _fingerprint() -> Dictionary:
		var player: Node2D = game.player
		var elements := []
		for element in game.elements_root.get_children():
			if not element.is_queued_for_deletion():
				elements.append([element.kind, element.position, element.size, element.speed])
		var state := [
			game.score, game.rocks_destroyed, game.drops_collected, game.revives, game.extra_lives,
			game.month_counter, game.time_in_month, game.max_health, game.max_speed,
			player.health, player.position, player.velocity, player.is_naked, player.is_half_shell,
			game.acquired_skills.map(func(skill): return skill["id"]),
			elements, game.rng.state, _highest,
		]
		return {
			"hash": var_to_bytes(state).hex_encode().sha256_text(),
			"score": "%.4f" % game.score,
			"month": game.month_counter,
			"rocks": game.rocks_destroyed,
			"drops": game.drops_collected,
			"revives": game.revives,
			"jump": _highest,
		}


# --- Helpers -------------------------------------------------------------------


func _expect_close(value: float, expected: float, tolerance: float, description: String) -> void:
	var ok := absf(value - expected) <= absf(expected) * tolerance + 1e-9
	_expect(ok, "%s (%.4f, expected %.4f ±%d%%)" % [description, value, expected, int(tolerance * 100.0)])


func _expect(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		return
	_failures.append(description)
	printerr("FAIL: ", description)
