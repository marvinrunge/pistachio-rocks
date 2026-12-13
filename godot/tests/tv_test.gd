extends SceneTree
## Playing on a TV (Android TV, Google TV, Fire TV) with the remote control:
## the remote's keys start a run, move, jump, pause and go back, Back is
## handled once although Android reports it twice, and the HUD and the menus
## keep clear of the screen edges that a TV may cut off.
##
##     godot --headless --path godot -s res://tests/tv_test.gd

const SAVE_PATH := "user://savegame.cfg"
## A 1080p TV (320 dpi: two pixels per density-independent pixel) and a 720p
## one (213 dpi).
const SCREENS := [[Vector2i(1920, 1080), 0.5], [Vector2i(1280, 720), 0.75]]
const TOLERANCE := 0.5

var _fit: Node
var _main: Node
var _game: Node2D
var _hud: CanvasLayer
var _failures := PackedStringArray()
var _had_save := false
var _save_backup := PackedByteArray()


func _initialize() -> void:
	_backup_save()
	root.get_node("Leaderboard").base_url = ""
	_fit = root.get_node("ScreenFit")
	_run()


func _run() -> void:
	_check_input_map()
	_expect(not _fit.detect_tv(), "a desktop without --tv is no TV")
	_fit.tv = true
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	_game = _main.get_node("Game")
	_hud = _main.get_node("Hud")
	await _frames(2)
	root.get_node("SaveData")._config = ConfigFile.new()
	for screen in SCREENS:
		_fit.dp_override = screen[1]
		root.size = screen[0]
		_fit.refresh()
		await _frames(3)
		await _play_with_remote("%dx%d" % [screen[0].x, screen[0].y])
	_fit.tv = false
	_fit.dp_override = 0.0
	print("TV test %s." % ("passed" if _failures.is_empty() else "FAILED"))
	for failure in _failures:
		printerr("FAIL: ", failure)
	_restore_save()
	_main.queue_free()
	for voice in root.get_node("Sfx").get_children():
		voice.stop()
	await _frames(2)
	quit(1 if not _failures.is_empty() else 0)


## The keys a Fire TV remote sends (Godot names its Select button Enter) and
## the gamepad buttons an Android TV remote may send instead.
func _check_input_map() -> void:
	var keys := {
		KEY_LEFT: "move_left", KEY_RIGHT: "move_right", KEY_UP: "jump", KEY_ENTER: "jump",
		KEY_DOWN: "ability", KEY_MENU: "pause", KEY_MEDIAPLAY: "pause", KEY_BACK: "back",
	}
	for key in keys:
		_expect(InputMap.event_is_action(_key(key, true), keys[key]),
			"%s is %s" % [OS.get_keycode_string(key), keys[key]])
	var buttons := {
		JOY_BUTTON_A: "jump", JOY_BUTTON_DPAD_UP: "jump", JOY_BUTTON_DPAD_LEFT: "move_left",
		JOY_BUTTON_DPAD_RIGHT: "move_right", JOY_BUTTON_DPAD_DOWN: "ability",
		JOY_BUTTON_START: "pause", JOY_BUTTON_BACK: "back",
	}
	for button in buttons:
		_expect(InputMap.event_is_action(_button(button, true), buttons[button]),
			"gamepad button %d is %s" % [button, buttons[button]])
	# The menus take the gamepad's A and B, and any gamepad counts: on Android
	# a remote may be the first.
	_expect(InputMap.event_is_action(_button(JOY_BUTTON_A, true), "ui_accept"), "A presses menu buttons")
	_expect(InputMap.event_is_action(_button(JOY_BUTTON_B, true), "ui_cancel"), "B is cancel")
	var second := _button(JOY_BUTTON_DPAD_LEFT, true)
	second.device = 1
	_expect(InputMap.event_is_action(second, "move_left"), "a second gamepad moves too")
	_expect(not ProjectSettings.get_setting("application/config/quit_on_go_back", true),
		"Back does not quit the app by itself")


func _play_with_remote(screen: String) -> void:
	var safe: Rect2 = Rect2(_fit.safe_inset, _fit.safe_size())
	_expect(_fit.safe_inset.x > 0.0 and _fit.safe_inset.y > 0.0, "%s: a TV keeps its edges clear" % screen)
	_expect(_main.instructions_text(true).contains("Remote:") and not _main.instructions_text(true).contains("Touch:"),
		"%s: How To Play explains the remote" % screen)
	_expect(_main.instructions_text(true).contains("Down"), "%s: How To Play puts the ability on Down" % screen)

	# The start screen: Select on the focused Play button starts a run.
	_main._show_start()
	await _frames(3)
	_check_menu(screen, "start screen", safe)
	var focused := root.gui_get_focus_owner()
	_expect(focused != null and focused.name == "PlayButton", "%s: Play has the focus" % screen)
	await _tap(KEY_ENTER)
	_expect(_main._screen == _main.Screen.PLAYING, "%s: Select on Play starts a run" % screen)
	await _frames(2)

	# The HUD keeps clear of the edges and has no button to tap.
	_expect(not _hud.get_node("%PauseButton").visible, "%s: no pause button to tap" % screen)
	_expect(safe.grow(TOLERANCE).encloses(_hud.bar_rect()),
		"%s: the status bar %s stays in the safe area %s" % [screen, _hud.bar_rect(), safe])
	if _hud.layout() == _hud.Layout.CLASSIC:
		_expect(safe.grow(TOLERANCE).encloses(_hud.badges_rect()),
			"%s: the badges %s stay in the safe area %s" % [screen, _hud.badges_rect(), safe])

	# Right walks, Select and Up jump.
	var player: Node2D = _game.get_node("Player")
	var start_x := player.position.x
	_send(_key(KEY_RIGHT, true))
	await _physics(30)
	_send(_key(KEY_RIGHT, false))
	_expect(player.position.x > start_x + 20.0, "%s: Right walks (%.0f -> %.0f)" % [screen, start_x, player.position.x])
	await _physics(30)
	for key in [KEY_ENTER, KEY_UP]:
		var ground: float = player.position.y
		await _tap(key, 1)
		await _physics(10)
		_expect(player.position.y < ground - 20.0, "%s: %s jumps" % [screen, OS.get_keycode_string(key)])
		await _physics(70)

	# Back pauses once, although Android also sends a go-back request for it.
	_send(_key(KEY_BACK, true))
	_main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(1)
	_send(_key(KEY_BACK, false))
	await _frames(2)
	_expect(_main._screen == _main.Screen.PAUSED, "%s: Back pauses (and only once)" % screen)
	_check_menu(screen, "pause menu", safe)
	await _frames(_main.BACK_REPEAT_FRAMES + 1)
	_main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(2)
	_expect(_main._screen == _main.Screen.PLAYING, "%s: Back resumes" % screen)

	# The gamepad's A button presses the focused Resume button.
	await _tap(KEY_MENU)
	await _frames(2)
	focused = root.gui_get_focus_owner()
	_expect(focused != null and focused.name == "ResumeButton", "%s: Resume has the focus" % screen)
	_send(_button(JOY_BUTTON_A, true))
	_send(_button(JOY_BUTTON_A, false))
	await _frames(2)
	_expect(_main._screen == _main.Screen.PLAYING, "%s: A on Resume resumes" % screen)

	# Menu and Play pause and resume, as do the media keys Godot cannot name.
	for key in [KEY_MENU, KEY_MEDIAPLAY, KEY_UNKNOWN]:
		await _tap(key)
		_expect(_main._screen == _main.Screen.PAUSED, "%s: %s pauses" % [screen, OS.get_keycode_string(key)])
		await _tap(key)
		_expect(_main._screen == _main.Screen.PLAYING, "%s: %s resumes" % [screen, OS.get_keycode_string(key)])

	# After the run, Select saves the score without the on-screen keyboard.
	_game.give_up()
	await _frames(3)
	_expect(_main._screen == _main.Screen.NAME_ENTRY, "%s: the run ends" % screen)
	_check_menu(screen, "name entry", safe)
	focused = root.gui_get_focus_owner()
	_expect(focused != null and focused.name == "SubmitButton", "%s: Save has the focus, not the name field" % screen)
	await _frames(_main.BACK_REPEAT_FRAMES + 1)
	await _tap(KEY_BACK)
	_expect(_main._screen == _main.Screen.HIGH_SCORES, "%s: Back saves the score" % screen)
	_check_menu(screen, "high scores", safe)
	await _frames(_main.BACK_REPEAT_FRAMES + 1)
	await _tap(KEY_BACK)
	_expect(_main._screen == _main.Screen.START, "%s: Back leaves the high scores" % screen)

	# The gamepad's B button leaves a menu too.
	_main._on_start_action("InstructionsButton")
	await _frames(3)
	_check_menu(screen, "how to play", safe)
	await _frames(_main.BACK_REPEAT_FRAMES + 1)
	_send(_button(JOY_BUTTON_B, true))
	_send(_button(JOY_BUTTON_B, false))
	await _frames(2)
	_expect(_main._screen == _main.Screen.START, "%s: B leaves How To Play" % screen)
	# Outside Android, Back on the start screen does not quit.
	await _frames(_main.BACK_REPEAT_FRAMES + 1)
	await _tap(KEY_BACK)
	_expect(_main._screen == _main.Screen.START, "%s: Back on the start screen stays" % screen)


## Every visible control of the shown menu lies inside the TV safe area.
func _check_menu(screen: String, menu: String, safe: Rect2) -> void:
	for layer_child in _main.get_node("Screens").get_children():
		var shown := layer_child as Control
		if shown == null or not shown.visible:
			continue
		var center: Control = shown.get_node("Center")
		var box: Control = center.get_child(0)
		var rect: Rect2 = box.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, box.size)
		_expect(safe.grow(TOLERANCE).encloses(rect),
			"%s, %s: the menu %s stays in the safe area %s" % [screen, menu, rect, safe])


func _key(key: Key, pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	return event


func _button(button: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(key: Key, frames := 2) -> void:
	_send(_key(key, true))
	await _physics(1)
	_send(_key(key, false))
	await _frames(frames)


func _expect(condition: bool, description: String) -> void:
	if not condition:
		_failures.append(description)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _physics(count: int) -> void:
	for i in count:
		await physics_frame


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
