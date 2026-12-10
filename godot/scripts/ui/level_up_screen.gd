extends Control
## Skill picker shown between months.

signal skill_chosen(skill: Dictionary)

## Buttons ignore input for a moment so a jump press that was still held when
## the month ended cannot pick a skill by accident.
const INPUT_GRACE := 0.6

@onready var _cards: BoxContainer = %Cards

var _stats: NutStats
var _photosynthesis_level := 0


## `stats` and `photosynthesis_level` let the cards show what a skill is worth
## for the nut that is playing.
## Lays the cards out for [param room] UI pixels (see `main.gd`): side by
## side, or one above the other on a narrow screen.
func fit(room: Vector2) -> void:
	_cards.vertical = false
	_cards.vertical = _cards.get_combined_minimum_size().x + 40.0 > room.x
	_cards.add_theme_constant_override("separation", 12 if _cards.vertical else 20)


func present(month_counter: int, choices: Array, stats: NutStats = null, photosynthesis_level := 0) -> void:
	%Title.text = "Month %d survived!" % month_counter
	_stats = stats
	_photosynthesis_level = photosynthesis_level
	Ui.clear_children(_cards)
	var buttons: Array[Button] = []
	for skill in choices:
		var card := _build_card(skill)
		_cards.add_child(card)
		buttons.append(card)
	for button in buttons:
		button.disabled = true
	get_tree().create_timer(INPUT_GRACE).timeout.connect(func():
		for button in buttons:
			if is_instance_valid(button):
				button.disabled = false
		if not buttons.is_empty() and is_instance_valid(buttons[0]) and is_visible_in_tree():
			buttons[0].grab_focus())


func _build_card(skill: Dictionary) -> Button:
	var card := Button.new()
	card.theme_type_variation = &"CardButton"
	card.custom_minimum_size = Vector2(220, 250)
	card.pressed.connect(func():
		Sfx.play_ui_select()
		skill_chosen.emit(skill))
	var accent: Color = skill["color"]
	for state in ["hover", "pressed"]:
		var style: StyleBoxFlat = card.get_theme_stylebox(state).duplicate()
		style.border_color = accent
		card.add_theme_stylebox_override(state, style)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
	column.add_theme_constant_override("separation", 8)
	card.add_child(column)

	var icon := Ui.icon_rect(skill["icon"], 64)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(icon)

	var title := Ui.label(skill["title"], 22, accent)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(title)

	var text := Skills.describe(skill, _stats, _photosynthesis_level)
	var description := Ui.label(text, 15, Color(1, 1, 1, 0.85))
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.custom_minimum_size = Vector2(190, 0)
	description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(description)

	var hint := Ui.label("Take it", 16, accent.lightened(0.3))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(hint)
	return card
