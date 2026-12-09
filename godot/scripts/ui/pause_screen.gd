extends Control
## Pause overlay. Ending the run from here still records the score.

signal resume_pressed
signal give_up_pressed


func _ready() -> void:
	%ResumeButton.pressed.connect(func():
		Sfx.play_ui_select()
		resume_pressed.emit())
	%GiveUpButton.pressed.connect(func():
		Sfx.play_ui_select()
		give_up_pressed.emit())
	%MuteButton.pressed.connect(func():
		Sfx.toggle_muted()
		Sfx.play_ui_select()
		_refresh())


func present() -> void:
	_refresh()
	%ResumeButton.grab_focus.call_deferred()


func _refresh() -> void:
	var muted := Sfx.is_muted()
	%MuteButton.text = "Sound off" if muted else "Sound on"
	%MuteButton.icon = Ui.icon("speaker_off" if muted else "speaker_on")
