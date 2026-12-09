extends Control
## Run summary plus the name prompt for the local score table.

signal name_submitted(name: String)

@onready var _name_edit: LineEdit = %NameEdit


func _ready() -> void:
	%SubmitButton.pressed.connect(_submit)
	_name_edit.text_submitted.connect(func(_text): _submit())


func present(stats: Dictionary) -> void:
	Ui.clear_children(%Summary)
	%Summary.add_child(RunSummary.build(stats))
	_name_edit.text = SaveData.get_player_name()
	# Deferred: the screen only becomes visible after this call returns, and a
	# hidden control cannot take focus.
	_name_edit.grab_focus.call_deferred()


func _submit() -> void:
	var player_name := _name_edit.text.strip_edges()
	if player_name.is_empty():
		player_name = "Anonymous Nut"
	Sfx.play_ui_select()
	name_submitted.emit(player_name.substr(0, 20))
