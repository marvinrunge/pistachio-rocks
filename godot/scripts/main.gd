extends Node
## Root state machine: owns the game world, the HUD and every UI screen.

enum Screen { START, CHARACTER_SELECT, INFO, PLAYING, PAUSED, LEVEL_UP, NAME_ENTRY, HIGH_SCORES }

const INSTRUCTIONS_TEXT := """[b][color=#a3e635]Goal[/color][/b]
Survive as many months as you can. Falling rocks crack your shell; smash them while you still wear it to build your score.

[b][color=#a3e635]Controls[/color][/b]
%s

[b][color=#a3e635]Shell and seed[/color][/b]
Your shell takes the damage. When it breaks, the bare seed is left and the next rock is fatal. Water drops heal and can regrow a broken shell; snow heals too but slows you down for a moment.

[b][color=#a3e635]Combos[/color][/b]
Every drop you catch adds to your combo, and so do stomping a squirrel, a Seismic Slam and a Ground Pound. At a combo of 5, 10, 20 and 35 every point from rocks, slams and stomps is worth x2 up to x5. Taking damage ends the combo, but the rock that ends it still counts in full: build it up, then cash it in on a big rock.

[b][color=#a3e635]Abilities[/color][/b]
Every nut has an ability on [b]Down[/b] that recharges after use: the pistachio dashes, the chestnut curls into a spike ball, the walnut pounds the ground, the hazelnut pulls in water, the almond jumps twice, the peanut slows time, the acorn raises its cap as a shield and the coconut drinks its milk.

[b][color=#a3e635]Squirrels[/color][/b]
From the second month on, squirrels dig out of the lawn and chase you. Jump over them or land on them to scare them off; if one catches you, it bites.

[b][color=#a3e635]Seasons and events[/color][/b]
Every month you survive lets you pick a skill. The third month of every season brings an event: storms push you around, thunderstorms strike with lightning (watch for the marker that follows you and get out of the way once it stops), earthquakes shake rocks loose, blizzards freeze the ground and meteor showers set it on fire. Other months may bring odd weather, announced by a weather report: Gold Rain, Low Gravity, Hail or Fog.

[b][color=#a3e635]Daily Challenge[/color][/b]
Once a day everyone plays the same run with the same nut: same weather, same squirrels and, on a field of the same width, the same rocks. It has its own leaderboard for the day.

[b][color=#a3e635]Nuts and skills[/color][/b]
Every nut has its own base values for shell, speed and water healing, plus perks such as an extra life or a chance to block. Skills add a percentage of your nut's base value, so a tough nut grows tougher and a fast nut faster. Some skills improve your ability: it recharges faster, lasts or reaches further, or holds two charges. Trade-off cards give something good for something bad, such as a giant shell that makes you a bigger target. Cards are common, rare or epic: the rarer, the less often they come up, like the Guardian Orb that circles you and smashes rocks. The end of every season brings one rare card or better, the end of every year an epic one. Finish the challenge on a locked card to unlock that nut.

[b][color=#a3e635]Achievements[/color][/b]
Rain Dancer spawns a healing fountain, Rock Breaker charges a Seismic Slam for your next landing and Escape The Reaper grows an extra shell layer."""

## Back requests this few frames apart are one press (see [method _go_back]).
const BACK_REPEAT_FRAMES := 3

const CONTROLS_TEXT := """Keyboard: [b]A / D[/b] or the [b]arrow keys[/b] to move, [b]Space, W, Up[/b] or [b]Enter[/b] to jump, [b]S[/b] or [b]Down[/b] for your nut's ability.
Touch: hold the left or right half of the screen to walk, swipe up to jump, swipe down for the ability.
Gamepad: left stick or D-pad to move, bottom face button or [b]Up[/b] to jump, left face button or [b]Down[/b] for the ability.
[b]Esc / P / Start[/b] pauses, [b]M[/b] mutes, [b]F / F11[/b] toggles full screen."""

const TV_CONTROLS_TEXT := """Remote: [b]Left / Right[/b] to move, [b]Up[/b] or the [b]Select[/b] button to jump, [b]Down[/b] for your nut's ability. Tap Up, then steer in the air.
[b]Back, Menu[/b] or [b]Play[/b] pauses; [b]Back[/b] also leaves every menu.
Gamepad: left stick or D-pad to move, bottom face button or [b]Up[/b] to jump, left face button or [b]Down[/b] for the ability, [b]Start[/b] pauses."""

const ABOUT_TEXT := """[b]Pistachio[/b] — a small arcade game about a nut that has to survive a year of falling rocks, storms, heat waves and blizzards. Made with Godot 4.

Get the game for Android phones and tablets, Fire TV, Android TV, Windows, macOS and Linux at [b]pistachio.rocks/download[/b], or play it in the browser at pistachio.rocks.

Scores are saved on your device. If you allow it on the game-over screen, your run (name, nut, score and run stats) is also posted to the world leaderboard. New nuts are unlocked by playing: each one has its own challenge, shown on its card.

The nut artwork is hand-drawn as SVG. The UI font is Fredoka (SIL Open Font License)."""

@onready var _game: Node2D = $Game
@onready var _hud: CanvasLayer = $Hud
@onready var _start_screen: Control = %StartScreen
@onready var _character_select: Control = %CharacterSelect
@onready var _info_screen: Control = %InfoScreen
@onready var _pause_screen: Control = %PauseScreen
@onready var _level_up_screen: Control = %LevelUpScreen
@onready var _name_entry_screen: Control = %NameEntryScreen
@onready var _high_scores_screen: Control = %HighScoresScreen
@onready var _screens: CanvasLayer = $Screens

var _rotate_hint: RotateHint

var _screen := Screen.START
## Frame in which Back was last handled: Android sends one press of the
## remote's Back button both as a key and as a go-back request.
var _last_back_frame := -100
var _last_rank := 0
var _last_stats: Dictionary = {}


func _ready() -> void:
	_game.hud_changed.connect(_on_hud_changed)
	_game.level_up.connect(_on_level_up)
	_game.run_over.connect(_on_run_over)
	_game.achievement_completed.connect(_hud.show_achievement)
	_game.mutator_started.connect(_hud.show_report)
	_hud.pause_pressed.connect(_pause)

	_start_screen.action.connect(_on_start_action)
	_character_select.character_chosen.connect(_on_character_chosen)
	_character_select.back_pressed.connect(_show_start)
	_info_screen.back_pressed.connect(_show_start)
	_pause_screen.resume_pressed.connect(_resume)
	_pause_screen.give_up_pressed.connect(_give_up)
	_level_up_screen.skill_chosen.connect(_on_skill_chosen)
	_name_entry_screen.name_submitted.connect(_on_name_submitted)
	_high_scores_screen.back_pressed.connect(_show_start)

	_rotate_hint = RotateHint.new()
	_rotate_hint.name = "RotateHint"
	add_child(_rotate_hint)
	_rotate_hint.follow(_hud)
	ScreenFit.changed.connect(_fit_screens)

	_show_start()


func _notification(what: int) -> void:
	# Never let the nut die while the window is in the background.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if _screen == Screen.PLAYING:
			_pause()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_mute"):
		Sfx.toggle_muted()
		_start_screen.refresh(SaveData.get_selected_character())
	elif event.is_action_pressed("toggle_fullscreen"):
		Ui.toggle_fullscreen()
	elif event.is_action_pressed("pause") or _is_tv_media_key(event):
		match _screen:
			Screen.PLAYING:
				_pause()
			Screen.PAUSED:
				_resume()
			Screen.CHARACTER_SELECT, Screen.INFO, Screen.HIGH_SCORES:
				Sfx.play_ui_select()
				_show_start()
			_:
				return
	elif event.is_action_pressed("back"):
		_go_back()
	elif event is InputEventJoypadButton and event.is_action_pressed("ui_cancel") and _screen != Screen.PLAYING:
		# The gamepad's B button leaves menus, as on a TV; it never pauses a run.
		_go_back()
	else:
		return
	get_viewport().set_input_as_handled()


## Play/Pause, Rewind and Fast Forward on a Fire TV remote: Godot does not name
## these keys on Android, so they arrive as unknown keys. On a TV they pause.
static func _is_tv_media_key(event: InputEvent) -> bool:
	return ScreenFit.tv and event is InputEventKey and event.pressed and not event.echo \
		and event.physical_keycode == KEY_UNKNOWN and event.unicode == 0


## The Back button of a remote, a phone or a gamepad: pauses a run, resumes a
## paused one, leaves menus and, on the start screen of an Android app, quits.
func _go_back() -> void:
	var frame := Engine.get_process_frames()
	if frame - _last_back_frame <= BACK_REPEAT_FRAMES:
		return
	_last_back_frame = frame
	match _screen:
		Screen.PLAYING:
			_pause()
		Screen.PAUSED:
			_resume()
		Screen.CHARACTER_SELECT, Screen.INFO, Screen.HIGH_SCORES:
			Sfx.play_ui_select()
			_show_start()
		Screen.NAME_ENTRY:
			_name_entry_screen.submit()
		Screen.START:
			if OS.has_feature("android"):
				get_tree().quit()


## The How To Play text; a TV lists the remote instead of keyboard and touch.
static func instructions_text(tv: bool) -> String:
	return INSTRUCTIONS_TEXT % (TV_CONTROLS_TEXT if tv else CONTROLS_TEXT)


func _set_screen(screen: Screen) -> void:
	_screen = screen
	_start_screen.visible = screen == Screen.START
	_character_select.visible = screen == Screen.CHARACTER_SELECT
	_info_screen.visible = screen == Screen.INFO
	_pause_screen.visible = screen == Screen.PAUSED
	_level_up_screen.visible = screen == Screen.LEVEL_UP
	_name_entry_screen.visible = screen == Screen.NAME_ENTRY
	_high_scores_screen.visible = screen == Screen.HIGH_SCORES
	var in_world := screen == Screen.PLAYING or screen == Screen.LEVEL_UP or screen == Screen.PAUSED
	_hud.visible = in_world
	_game.set_world_visible(in_world)
	if _rotate_hint:
		_rotate_hint.active = screen == Screen.PLAYING
	_fit_screens()


## Draws the menus as big as the screen allows, up to the UI scale of
## `screen_fit.gd`: the shown screen first lays itself out for the room it gets
## at that scale ([code]fit(room)[/code]), and the scale shrinks if it still
## does not fit.
func _fit_screens() -> void:
	var shown: Control = null
	for child in _screens.get_children():
		if child is Control and child.visible:
			shown = child
	_start_screen.show_rotate_note(_rotate_hint != null and _rotate_hint.wanted())
	var scale := ScreenFit.ui_scale
	if shown:
		for attempt in 2:
			var room := ScreenFit.safe_size() / scale
			if shown.has_method("fit"):
				shown.fit(room)
			scale = ScreenFit.fit_scale(_content_size(shown))
	ScreenFit.apply(_screens, scale)
	if shown and shown.has_method("fit"):
		shown.fit(ScreenFit.safe_size() / scale)


## The room the content of [param screen] needs, in UI pixels.
static func _content_size(screen: Control) -> Vector2:
	var need := Vector2.ZERO
	for child in screen.get_children():
		if child is Control and child.visible:
			need = need.max(child.get_combined_minimum_size())
	return need


func _show_start() -> void:
	_game.stop()
	_game.reset_background()
	_start_screen.refresh(SaveData.get_selected_character())
	_set_screen(Screen.START)
	_start_screen.focus_default()


func _on_start_action(id: String) -> void:
	match id:
		"PlayButton":
			_start_run()
		"DailyButton":
			_start_run(Daily.today())
		"CharacterButton":
			_character_select.present(SaveData.get_selected_character())
			_set_screen(Screen.CHARACTER_SELECT)
		"ScoresButton":
			_last_rank = 0
			_high_scores_screen.present()
			_set_screen(Screen.HIGH_SCORES)
		"InstructionsButton":
			_info_screen.show_content("How To Play", instructions_text(ScreenFit.tv))
			_set_screen(Screen.INFO)
		"AboutButton":
			_info_screen.show_content("About", ABOUT_TEXT)
			_set_screen(Screen.INFO)


## Starts a run with the chosen nut, or the Daily Challenge of `daily` (a UTC
## date) with the day's nut and seed.
func _start_run(daily := "") -> void:
	if daily == "":
		var character := SaveData.get_selected_character()
		_game.start_run(character)
		Leaderboard.begin_run(character)
	else:
		var character := Daily.character_for(daily)
		_game.start_run(character, Daily.seed_for(daily), daily)
		Leaderboard.begin_run(character, Daily.board_version(daily))
	_hud.reset()
	_set_screen(Screen.PLAYING)


func _pause() -> void:
	if _screen != Screen.PLAYING:
		return
	_game.stop()
	Sfx.play_ui_select()
	_set_screen(Screen.PAUSED)
	_pause_screen.present()


func _resume() -> void:
	if _screen != Screen.PAUSED:
		return
	_set_screen(Screen.PLAYING)
	_game.resume()


func _give_up() -> void:
	_set_screen(Screen.PLAYING)
	_game.give_up()


func _on_character_chosen(id: String) -> void:
	if not SaveData.is_unlocked(id):
		return
	SaveData.set_selected_character(id)
	_show_start()


func _on_hud_changed() -> void:
	_hud.refresh(_game)


func _on_level_up(choices: Array) -> void:
	Sfx.play_level_up()
	_level_up_screen.present(_game.month_counter, choices, _game.stats, _game.photosynthesis_level, _game.forecast(),
		_game.ability_state())
	_set_screen(Screen.LEVEL_UP)


func _on_skill_chosen(skill: Dictionary) -> void:
	_set_screen(Screen.PLAYING)
	_game.apply_skill(skill)


func _on_run_over(stats: Dictionary) -> void:
	Sfx.play_game_over()
	_last_stats = stats
	var unlocked := SaveData.record_run(stats)
	if str(stats.get("daily", "")) != "":
		SaveData.record_daily(stats["daily"], int(stats["score"]))
	_name_entry_screen.present(stats, unlocked)
	_set_screen(Screen.NAME_ENTRY)


func _on_name_submitted(player_name: String) -> void:
	SaveData.set_player_name(player_name)
	var entry := _last_stats.duplicate(true)
	entry["name"] = player_name
	entry["date"] = Time.get_datetime_string_from_system(true)
	_last_rank = SaveData.add_high_score(entry)
	var posting := Leaderboard.is_enabled() and SaveData.get_post_online()
	_high_scores_screen.present_after_run(_last_rank, posting, str(_last_stats.get("daily", "")))
	_set_screen(Screen.HIGH_SCORES)
	if posting:
		Leaderboard.post_run(_last_stats, player_name)
