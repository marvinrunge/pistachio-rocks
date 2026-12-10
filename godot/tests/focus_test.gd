extends SceneTree
## Every control that keyboard or gamepad players can focus must show its whole
## focus outline: neither a scroll list nor the window edge may cut it off.
## Visits every screen in a few window shapes and focuses each control in turn.
##
##     godot --headless --path godot -s res://tests/focus_test.gd

const SAVE_PATH := "user://savegame.cfg"
## Landscape (the base size), wide, and a phone held sideways and upright (at
## one screen pixel per density-independent pixel, so the UI is scaled up).
const WINDOWS: Array[Vector2i] = [
	Vector2i(800, 700), Vector2i(1280, 720), Vector2i(844, 390), Vector2i(390, 844),
]
## Rounding of half a pixel is fine.
const TOLERANCE := 0.5

var _main: Node
var _game: Node2D
var _failures := PackedStringArray()
var _checked := 0
var _choices: Array = []
var _had_save := false
var _save_backup := PackedByteArray()


func _initialize() -> void:
	_backup_save()
	root.get_node("Leaderboard").base_url = ""
	root.get_node("ScreenFit").dp_override = 1.0
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	_game = _main.get_node("Game")
	_game.level_up.connect(func(choices: Array) -> void: _choices = choices)
	_run()


func _run() -> void:
	await _frames(2)
	_prepare_save()
	for window in WINDOWS:
		root.size = window
		await _frames(3)
		await _check_all_screens("%dx%d" % [window.x, window.y])
	print("Focus test: %d focus outlines checked." % _checked)
	for failure in _failures:
		printerr("FAIL: ", failure)
	print("Focus test %s." % ("passed" if _failures.is_empty() else "FAILED"))
	_restore_save()
	_main.queue_free()
	for voice in root.get_node("Sfx").get_children():
		voice.stop()
	await _frames(2)
	quit(1 if not _failures.is_empty() else 0)


## Enough content for every list to scroll: some nuts unlocked, some locked,
## and a full high score table.
func _prepare_save() -> void:
	var save_data := root.get_node("SaveData")
	save_data._config = ConfigFile.new()
	save_data.record_run({"month_reached": 5, "rocks_destroyed": 60, "drops_collected": 40})
	for i in 20:
		save_data.add_high_score({
			"name": "Tester %d" % i, "score": 1000 - i * 37, "year": i % 3, "month": i % 12,
			"month_reached": 5, "character_id": Characters.LIST[i % 2]["id"], "rocks_destroyed": 40,
			"max_health": 25, "final_speed": 205,
			"acquired_skills": ["shellFortification", "increasedAgility"],
			"achievements": [{"id": "rockBreaker", "level": 2}],
		})


func _check_all_screens(window: String) -> void:
	_main._show_start()
	await _check_screen(window, "start screen")

	_main._on_start_action("CharacterButton")
	await _check_screen(window, "character select")

	for action in ["InstructionsButton", "AboutButton"]:
		_main._show_start()
		_main._on_start_action(action)
		await _check_screen(window, "info screen (%s)" % action)

	_main._show_start()
	_main._on_start_action("ScoresButton")
	await _check_screen(window, "high scores, device tab")
	var scores := _main.get_node("%HighScoresScreen")
	scores.get_node("%WorldTab").pressed.emit()
	await _check_screen(window, "high scores, world tab")
	scores.get_node("%DeviceTab").pressed.emit()
	await _frames(2)
	scores._show_details(1, root.get_node("SaveData").get_high_scores()[0])
	await _check_screen(window, "high score details")

	_main._start_run()
	await _frames(2)
	_main._pause()
	await _check_screen(window, "pause menu")
	_main._resume()

	_choices = []
	_game.time_in_month = Consts.MONTH_DURATION - 0.05
	for i in 30:
		await _frames(1)
		if not _choices.is_empty():
			break
	_expect(not _choices.is_empty(), "%s: a month passes and a skill can be picked" % window)
	await _check_screen(window, "level up")
	if not _choices.is_empty():
		_main._on_skill_chosen(_choices[0])

	_game.give_up()
	await _frames(2)
	# The post switch is only shown with the world leaderboard on.
	_main.get_node("%NameEntryScreen").get_node("%PostOnline").visible = true
	await _check_screen(window, "name entry")
	_main._on_name_submitted("Focus Test")
	await _check_screen(window, "high scores after a run")
	_main._show_start()
	await _frames(2)


## Focuses every focusable control that is on screen and checks its outline.
func _check_screen(window: String, screen: String) -> void:
	await _frames(3)
	if screen == "level up":
		# The skill cards ignore input for a moment after they appear.
		await create_timer(_main.get_node("%LevelUpScreen").INPUT_GRACE + 0.1).timeout
		await _frames(2)
	var controls: Array[Control] = []
	for node in _main.find_children("*", "Control", true, false):
		var control := node as Control
		if control.focus_mode == Control.FOCUS_ALL and control.is_visible_in_tree():
			if not (control is BaseButton and control.disabled):
				controls.append(control)
	_expect(not controls.is_empty(), "%s, %s: something can be focused" % [window, screen])
	for control in controls:
		control.grab_focus()
		# Scroll lists follow the focus on the next frames.
		await _frames(3)
		if control.has_focus():
			_check_outline(control, "%s, %s: %s" % [window, screen, _describe(control)])


func _check_outline(control: Control, context: String) -> void:
	var style := control.get_theme_stylebox("focus")
	if style == null or style is StyleBoxEmpty:
		return
	var outline := Rect2(Vector2.ZERO, control.size).grow_individual(
		_expand(style, "left"), _expand(style, "top"), _expand(style, "right"), _expand(style, "bottom")
	)
	outline = control.get_global_transform_with_canvas() * outline
	var visible := control.get_viewport().get_visible_rect()
	var clipped_by := "the window"
	var parent := control.get_parent()
	while parent:
		if parent is Control and (parent.clip_contents or parent is ScrollContainer):
			var area: Rect2 = parent.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, parent.size)
			if not area.grow(TOLERANCE).encloses(outline):
				clipped_by = _describe(parent)
			visible = visible.intersection(area)
		parent = parent.get_parent()
	_checked += 1
	if not visible.grow(TOLERANCE).encloses(outline):
		_failures.append("%s: focus outline %s is cut off by %s (visible %s)" % [context, outline, clipped_by, visible])


func _expand(style: StyleBox, side: String) -> float:
	var value: Variant = style.get("expand_margin_" + side)
	return float(value) if value != null else 0.0


func _describe(control: Node) -> String:
	var text := ""
	if control is Button and not control.text.is_empty():
		text = ' "%s"' % control.text.get_slice("\n", 0).left(24)
	return "%s%s" % [_main.get_path_to(control), text]


func _expect(condition: bool, description: String) -> void:
	if not condition:
		_failures.append(description)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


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
