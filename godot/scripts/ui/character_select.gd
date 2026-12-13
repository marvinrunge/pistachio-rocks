extends Control
## Lets the player pick which nut to play, and remembers the choice.
##
## Unlocked nuts show their base values as bars (100 % = pistachio), their
## perks and their ability; locked nuts show a silhouette with their challenge
## and progress.

signal character_chosen(id: String)
signal back_pressed

const CARD_SIZE := Vector2(178, 240)
const ABILITY_COLOR := Color8(250, 204, 21)
const PERK_COLOR := Color8(148, 197, 255)
const SELECTED_COLOR := Color8(163, 230, 53)
const LOCKED_COLOR := Color(1, 1, 1, 0.55)
const ERROR_COLOR := Color8(248, 113, 113)
## Stat bars: key, label, colour. A full bar is 200 % of the pistachio's value.
const BARS := [
	["health", "Shell", Color8(74, 222, 128)],
	["speed", "Speed", Color8(96, 165, 250)],
	["heal", "Water", Color8(34, 211, 238)],
]
const BAR_MAX := 2.0

@onready var _grid: GridContainer = %CardGrid
@onready var _scroll: ScrollContainer = %Scroll
@onready var _info: Label = %Info


func _ready() -> void:
	%BackButton.pressed.connect(func():
		Sfx.play_ui_select()
		back_pressed.emit())


## Rebuilds the cards so the current choice is highlighted and focused.
func present(selected_id: String) -> void:
	Ui.clear_children(_grid)
	%Progress.text = "%d / %d nuts unlocked" % [SaveData.unlocked_count(), Characters.LIST.size()]
	var focus_target: Control = null
	for character in Characters.LIST:
		var selected: bool = character["id"] == selected_id
		var card := _build_card(character, selected)
		_grid.add_child(card)
		if selected:
			focus_target = card

	fit(size if size.x > 0.0 else get_viewport_rect().size)
	_scroll.scroll_vertical = 0

	_show_info(Characters.get_by_id(selected_id))
	if focus_target:
		focus_target.grab_focus.call_deferred()


## Lays the cards out for [param room] UI pixels (see `main.gd`): as many
## columns as fit, scrolling only when the grid is taller than the room.
func fit(room: Vector2) -> void:
	_grid.columns = clampi(int((room.x - 40.0) / (CARD_SIZE.x + 12.0)), 2, 4)
	var rows := ceili(Characters.LIST.size() / float(_grid.columns))
	var grid_height := rows * CARD_SIZE.y + (rows - 1) * 12.0
	var grid_width := _grid.columns * CARD_SIZE.x + (_grid.columns - 1) * 12.0
	# The padding around the grid leaves room for the focus outline of the outer cards.
	var padding := 2.0 * FocusScroll.PADDING
	var height := maxf(CARD_SIZE.y * 0.75, room.y - 196.0)
	_scroll.custom_minimum_size = Vector2(grid_width + padding + 8.0, minf(grid_height + padding, height))


func _build_card(character: Dictionary, selected: bool) -> Button:
	var id: String = character["id"]
	var unlocked := SaveData.is_unlocked(id)
	var card := Button.new()
	card.theme_type_variation = &"CardButton"
	card.custom_minimum_size = CARD_SIZE
	card.tooltip_text = character["description"] if unlocked else Unlocks.text(character)
	card.focus_entered.connect(_show_info.bind(character))
	card.mouse_entered.connect(_show_info.bind(character))
	card.pressed.connect(func():
		if not SaveData.is_unlocked(id):
			Sfx.play_block()
			_info.text = "Locked: %s" % Unlocks.text(character)
			_info.add_theme_color_override("font_color", ERROR_COLOR)
			return
		Sfx.play_ui_select()
		character_chosen.emit(id))
	if selected:
		var style: StyleBoxFlat = card.get_theme_stylebox("hover").duplicate()
		style.border_color = SELECTED_COLOR
		card.add_theme_stylebox_override("normal", style)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	column.add_theme_constant_override("separation", 4)
	card.add_child(column)

	var portrait := NutPortrait.new()
	portrait.character_id = id
	portrait.custom_minimum_size = Vector2(0, 80)
	portrait.bob = selected
	portrait.locked = not unlocked
	column.add_child(portrait)

	var name_color := SELECTED_COLOR if selected else (Color.WHITE if unlocked else LOCKED_COLOR)
	var name_label := Ui.label(character["name"], 22, name_color)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(name_label)

	if unlocked:
		_add_stats(column, character)
	else:
		_add_requirement(column, character)
	return card


func _add_stats(column: VBoxContainer, character: Dictionary) -> void:
	for bar in BARS:
		var factor := Characters.base_factor(character, bar[0])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var name_label := Ui.label(bar[1], 12, Color(1, 1, 1, 0.7))
		name_label.custom_minimum_size = Vector2(40, 0)
		row.add_child(name_label)
		var progress := _bar(factor / BAR_MAX, bar[2])
		progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(progress)
		var value := Ui.label("%d%%" % roundi(factor * 100.0), 12, bar[2] if not is_equal_approx(factor, 1.0) else Color(1, 1, 1, 0.7))
		value.custom_minimum_size = Vector2(36, 0)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		column.add_child(row)

	var perks := Characters.describe_perks(character)
	var perk_label := Ui.label("No perk: all-rounder" if perks.is_empty() else "\n".join(perks), 13, PERK_COLOR)
	perk_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	perk_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	perk_label.custom_minimum_size = Vector2(CARD_SIZE.x - 24.0, 0)
	perk_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	perk_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	column.add_child(perk_label)

	var ability := Abilities.for_character(character["id"])
	var ability_row := Ui.icon_label(ability["icon"], ability["name"], 14, ABILITY_COLOR)
	ability_row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(ability_row)


func _add_requirement(column: VBoxContainer, character: Dictionary) -> void:
	var lock := Ui.icon_label("lock", "Locked", 14, LOCKED_COLOR)
	lock.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(lock)

	var text := Ui.label(Unlocks.text(character), 13, Color(1, 1, 1, 0.8))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.custom_minimum_size = Vector2(CARD_SIZE.x - 24.0, 0)
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	column.add_child(text)

	var current := Unlocks.current(character, SaveData)
	var target := Unlocks.target(character)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var progress := _bar(current / float(maxi(target, 1)), Color8(250, 204, 21))
	progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(progress)
	var count := Ui.label("%d / %d" % [current, target], 12, Color(1, 1, 1, 0.7))
	count.custom_minimum_size = Vector2(52, 0)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(count)
	column.add_child(row)


func _bar(ratio: float, color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size = Vector2(0, 8)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.max_value = 1.0
	bar.step = 0.0
	bar.value = clampf(ratio, 0.0, 1.0)
	var fill: StyleBoxFlat = bar.get_theme_stylebox("fill").duplicate()
	fill.bg_color = color
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func _show_info(character: Dictionary) -> void:
	_info.remove_theme_color_override("font_color")
	if SaveData.is_unlocked(character["id"]):
		var ability := Abilities.for_character(character["id"])
		_info.text = "%s %s: %s" % [character["description"], ability["name"], ability["description"]]
	else:
		_info.text = "%s is locked. %s." % [character["name"], Unlocks.text(character)]
