extends Control
## Title screen. Emits [signal action] with the id of the pressed button.

signal action(id: String)

@onready var _mute_button: Button = %MuteButton
@onready var _fullscreen_button: Button = %FullscreenButton


func _ready() -> void:
	for button in %Buttons.get_children():
		if button is Button:
			button.pressed.connect(_on_button_pressed.bind(button.name))
	_mute_button.pressed.connect(_on_mute_pressed)
	_fullscreen_button.pressed.connect(func():
		Sfx.play_ui_select()
		Ui.toggle_fullscreen())
	# Phones and tablets already run full screen.
	_fullscreen_button.visible = not OS.has_feature("mobile")
	_refresh_mute()


func refresh(character_id: String) -> void:
	%CharacterButton.text = "Nut: %s" % Characters.get_by_id(character_id)["name"]
	%CharacterButton.icon = Characters.texture(character_id, "seed")
	%Logo.character_id = character_id
	%VersionLabel.text = "v%s" % Consts.GAME_VERSION
	_refresh_mute()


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
