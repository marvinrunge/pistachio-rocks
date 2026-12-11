extends Control
## Run summary plus the name prompt for the score tables. The switch below
## the name decides whether the run is also posted to the world leaderboard.

signal name_submitted(name: String)

const UNLOCK_COLOR := Color8(250, 204, 21)

@onready var _name_edit: LineEdit = %NameEdit
@onready var _column: VBoxContainer = $Center/Column

var _unlock_banner: Control


func _ready() -> void:
	%SubmitButton.pressed.connect(submit)
	%PostOnline.toggled.connect(func(on: bool):
		Sfx.play_ui_select()
		SaveData.set_post_online(on))
	_name_edit.text_submitted.connect(func(_text): submit())


## `unlocked` lists the nuts this run unlocked; they are celebrated in a banner.
## Lays the form out for [param room] UI pixels (see `main.gd`).
func fit(room: Vector2) -> void:
	var width := clampf(room.x - 40.0, 420.0, 560.0)
	$Center/Column/Panel.custom_minimum_size.x = width
	_name_edit.custom_minimum_size.x = width - 260.0


func present(stats: Dictionary, unlocked: Array[String] = []) -> void:
	Ui.clear_children(%Summary)
	%Summary.add_child(RunSummary.build(stats))
	if _unlock_banner:
		_unlock_banner.queue_free()
		_unlock_banner = null
	if not unlocked.is_empty():
		_unlock_banner = _build_unlock_banner(unlocked)
		_column.add_child(_unlock_banner)
		_column.move_child(_unlock_banner, 1)
		Sfx.play_achievement()
	_name_edit.text = SaveData.get_player_name()
	%PostOnline.visible = Leaderboard.is_enabled()
	%PostOnline.set_pressed_no_signal(SaveData.get_post_online())
	# Deferred: the screen only becomes visible after this call returns, and a
	# hidden control cannot take focus. On a TV the button comes first: the
	# name field would open the on-screen keyboard right away.
	var first: Control = %SubmitButton if ScreenFit.tv else _name_edit
	first.grab_focus.call_deferred()


func _build_unlock_banner(ids: Array[String]) -> Control:
	var panel := PanelContainer.new()
	var style: StyleBoxFlat = panel.get_theme_stylebox("panel").duplicate()
	style.border_color = UNLOCK_COLOR
	style.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", style)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)

	var names := PackedStringArray()
	for id in ids:
		var portrait := NutPortrait.new()
		portrait.character_id = id
		portrait.open = 0.35
		portrait.bob = true
		portrait.custom_minimum_size = Vector2(48, 58)
		row.add_child(portrait)
		names.append(Characters.get_by_id(id)["name"])

	var text := VBoxContainer.new()
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", 0)
	var title := Ui.label("New nut unlocked!" if ids.size() == 1 else "New nuts unlocked!", 22, UNLOCK_COLOR)
	title.add_theme_font_override("font", title.get_theme_font("font", "HeaderLabel"))
	text.add_child(title)
	text.add_child(Ui.label(", ".join(names) + " can now be chosen in the nut menu.", 15, Color(1, 1, 1, 0.85)))
	row.add_child(text)
	return panel


## Saves the run under the name typed (also what Back does on this screen).
func submit() -> void:
	var player_name := _name_edit.text.strip_edges()
	if player_name.is_empty():
		player_name = "Anonymous Nut"
	Sfx.play_ui_select()
	name_submitted.emit(player_name.substr(0, 20))
