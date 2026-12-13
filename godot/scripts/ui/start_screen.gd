extends Control
## Title screen. Emits [signal action] with the id of the pressed button.

signal action(id: String)

## Below this many UI pixels of height the buttons form two columns and the
## logo shrinks, so the menu can be drawn bigger on phones held sideways.
const TALL_LAYOUT_HEIGHT := 680.0
const LOGO_HEIGHT := 112.0
const SHORT_LOGO_HEIGHT := 72.0
const SHORT_BUTTON_WIDTH := 250.0
## The downloads page: the app for phones, TVs and computers.
const DOWNLOAD_URL := "https://pistachio.rocks/download/"

@onready var _mute_button: Button = %MuteButton
@onready var _fullscreen_button: Button = %FullscreenButton

## "Turn sideways" for phones held upright in the browser (see `RotateHint`).
var _rotate_note: PanelContainer


func _ready() -> void:
	for button in %Buttons.get_children():
		if button is Button:
			# Grid cells only stretch children that expand.
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.pressed.connect(_on_button_pressed.bind(button.name))
	_mute_button.pressed.connect(_on_mute_pressed)
	_fullscreen_button.pressed.connect(func():
		Sfx.play_ui_select()
		Ui.toggle_fullscreen())
	# Phones, tablets and TVs already run full screen.
	_fullscreen_button.visible = not OS.has_feature("mobile") and not ScreenFit.tv
	if offers_download():
		_add_download_button()
	_rotate_note = PanelContainer.new()
	_rotate_note.theme_type_variation = &"HudPanel"
	_rotate_note.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_rotate_note.add_child(Ui.icon_label("device", "Turn your phone sideways for a wider field", 16))
	_rotate_note.visible = false
	var column: Control = $Center/Column
	column.add_child(_rotate_note)
	column.move_child(_rotate_note, %VersionLabel.get_index())
	_refresh_mute()


## Whether the start screen links to the downloads page: in the browser,
## except on iPhones and iPads, for which there is no app.
static func offers_download() -> bool:
	return OS.has_feature("web") and not OS.has_feature("web_ios")


func _add_download_button() -> void:
	var button := Button.new()
	button.name = "DownloadButton"
	button.text = "Get the app"
	button.icon = Ui.icon("download")
	button.add_theme_font_size_override("font_size", 16)
	button.pressed.connect(func():
		Sfx.play_ui_select()
		OS.shell_open(DOWNLOAD_URL))
	$Center/Column/Options.add_child(button)


func show_rotate_note(show: bool) -> void:
	_rotate_note.visible = show


func refresh(character_id: String) -> void:
	# Today's challenge and its nut, with the best score of the day so far.
	var today := Daily.today()
	var daily_nut: String = Characters.get_by_id(Daily.character_for(today))["name"]
	var best := SaveData.daily_best(today)
	%DailyButton.text = "Daily: %s" % daily_nut if best < 0 else "Daily: %s (best %d)" % [daily_nut, best]
	%CharacterButton.text = "Nut: %s" % Characters.get_by_id(character_id)["name"]
	%CharacterButton.icon = Characters.texture(character_id, "seed")
	%Logo.character_id = character_id
	%VersionLabel.text = "v%s" % Consts.GAME_VERSION
	_refresh_mute()


## Lays the menu out for [param room] UI pixels (see `main.gd`).
func fit(room: Vector2) -> void:
	var short := room.y < TALL_LAYOUT_HEIGHT
	%Buttons.columns = 2 if short else 1
	%Logo.custom_minimum_size.y = SHORT_LOGO_HEIGHT if short else LOGO_HEIGHT
	for button in %Buttons.get_children():
		button.custom_minimum_size.x = SHORT_BUTTON_WIDTH if short else 0.0


func focus_default() -> void:
	%PlayButton.grab_focus.call_deferred()


func _on_button_pressed(id: StringName) -> void:
	Sfx.play_ui_select()
	action.emit(String(id))


func _on_mute_pressed() -> void:
	Sfx.toggle_muted()
	Sfx.play_ui_select()
	_refresh_mute()


func _refresh_mute() -> void:
	var muted := Sfx.is_muted()
	_mute_button.text = "Sound off" if muted else "Sound on"
	_mute_button.icon = Ui.icon("speaker_off" if muted else "speaker_on")
