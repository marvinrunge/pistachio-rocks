extends Control
## Lets the player pick which nut to play, and remembers the choice.

signal character_chosen(id: String)
signal back_pressed

const CARD_SIZE := Vector2(178, 238)
const STAT_COLOR := Color8(148, 197, 255)
const SELECTED_COLOR := Color8(163, 230, 53)

@onready var _grid: GridContainer = %CardGrid


func _ready() -> void:
	%BackButton.pressed.connect(func():
		Sfx.play_ui_select()
		back_pressed.emit())


## Rebuilds the cards so the current choice is highlighted and focused.
func present(selected_id: String) -> void:
	Ui.clear_children(_grid)
	var width := get_viewport_rect().size.x
	_grid.columns = clampi(int((width - 40.0) / (CARD_SIZE.x + 12.0)), 2, Characters.LIST.size())
	var focus_target: Control = null
	for character in Characters.LIST:
		var card := _build_card(character, character["id"] == selected_id)
		_grid.add_child(card)
		if character["id"] == selected_id:
			focus_target = card
	if focus_target:
		focus_target.grab_focus.call_deferred()


func _build_card(character: Dictionary, selected: bool) -> Button:
	var card := Button.new()
	card.theme_type_variation = &"CardButton"
	card.custom_minimum_size = CARD_SIZE
	card.tooltip_text = character["description"]
	card.pressed.connect(func():
		Sfx.play_ui_select()
		character_chosen.emit(character["id"]))
	if selected:
		var style: StyleBoxFlat = card.get_theme_stylebox("hover").duplicate()
		card.add_theme_stylebox_override("normal", style)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	column.add_theme_constant_override("separation", 4)
	card.add_child(column)

	var portrait := NutPortrait.new()
	portrait.character_id = character["id"]
	portrait.custom_minimum_size = Vector2(0, 92)
	portrait.bob = selected
	column.add_child(portrait)

	var name_label := Ui.label(character["name"], 22, SELECTED_COLOR if selected else Color.WHITE)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(name_label)

	var description := Ui.label(character["description"], 13, Color(1, 1, 1, 0.8))
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.custom_minimum_size = Vector2(CARD_SIZE.x - 24.0, 0)
	description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(description)

	var stats := Characters.describe_stats(character)
	var stats_label := Ui.label(
		"Balanced" if stats.is_empty() else "  ·  ".join(stats), 13, STAT_COLOR
	)
	stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats_label.custom_minimum_size = Vector2(CARD_SIZE.x - 24.0, 0)
	column.add_child(stats_label)
	return card
