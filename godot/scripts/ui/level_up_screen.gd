extends Control
## Skill picker shown between months.

signal skill_chosen(skill: Dictionary)

## Buttons ignore input for a moment so a jump press that was still held when
## the month ended cannot pick a skill by accident.
const INPUT_GRACE := 0.6

@onready var _cards: BoxContainer = %Cards

var _stats: NutStats
var _photosynthesis_level := 0
var _ability_state: Dictionary = {}
## The cards are built once and filled anew each month: building them each
## time held up the first frame of the screen on slow TV sticks.
var _pool: Array[Button] = []
## Counts [method present] calls, so a grace timer from an earlier one does
## not enable the cards early.
var _shown := 0
## What the next month brings (an event or odd weather), under the title.
var _forecast: HBoxContainer
## The theme's border of a card at rest, kept for common cards.
var _resting_border: Color


func _ready() -> void:
	_resting_border = (get_theme_stylebox("normal", &"CardButton") as StyleBoxFlat).border_color
	_forecast = Ui.icon_label("", "", 18)
	_forecast.alignment = BoxContainer.ALIGNMENT_CENTER
	_forecast.visible = false
	%Title.get_parent().add_child(_forecast)
	%Title.get_parent().move_child(_forecast, %Title.get_index() + 1)
	# Built while the start screen shows, not when the first month ends.
	for i in Skills.CHOICE_COUNT:
		var card := _build_card()
		card.visible = false
		_pool.append(card)
		_cards.add_child(card)


## `stats` and `photosynthesis_level` let the cards show what a skill is worth
## for the nut that is playing.
## Lays the cards out for [param room] UI pixels (see `main.gd`): side by
## side, or one above the other on a narrow screen.
func fit(room: Vector2) -> void:
	_cards.vertical = false
	_cards.vertical = _cards.get_combined_minimum_size().x + 40.0 > room.x
	_cards.add_theme_constant_override("separation", 12 if _cards.vertical else 20)


## `forecast` is `game.gd`'s forecast of the next month, if it has one, and
## `ability_state` its [code]ability_state()[/code] for the ability skills.
func present(month_counter: int, choices: Array, stats: NutStats = null, photosynthesis_level := 0,
		forecast: Dictionary = {}, ability_state: Dictionary = {}) -> void:
	%Title.text = "Month %d survived!" % month_counter
	_show_subtitle(Skills.offer_floor(month_counter))
	_forecast.visible = not forecast.is_empty()
	if not forecast.is_empty():
		(_forecast.get_child(0) as TextureRect).texture = Ui.icon(forecast["icon"])
		var text: Label = _forecast.get_node("Text")
		text.text = forecast["text"]
		text.add_theme_color_override("font_color", forecast["color"])
	_stats = stats
	_photosynthesis_level = photosynthesis_level
	_ability_state = ability_state
	_shown += 1
	var shown := _shown
	var buttons: Array[Button] = []
	for i in choices.size():
		if i == _pool.size():
			var new_card := _build_card()
			_pool.append(new_card)
			_cards.add_child(new_card)
		var card := _pool[i]
		_fill_card(card, choices[i])
		card.visible = true
		card.disabled = true
		buttons.append(card)
	for i in range(choices.size(), _pool.size()):
		_pool[i].visible = false
	get_tree().create_timer(INPUT_GRACE).timeout.connect(func():
		if shown != _shown:
			return
		for button in buttons:
			button.disabled = false
		if not buttons.is_empty() and is_visible_in_tree():
			buttons[0].grab_focus())


## Under the title: what to do, or at the end of a season or year which
## rarity one of the cards is sure to have.
func _show_subtitle(floor_rarity: String) -> void:
	var subtitle: Label = $Center/Column/Subtitle
	match floor_rarity:
		"rare":
			subtitle.text = "End of the season: one card is rare or better."
		"epic":
			subtitle.text = "End of the year: one card is epic!"
		_:
			subtitle.text = "Pick a skill to carry into the next month."
	if floor_rarity.is_empty():
		subtitle.remove_theme_color_override("font_color")
	else:
		subtitle.add_theme_color_override("font_color", Skills.RARITIES[floor_rarity]["color"])


## An empty card; [method _fill_card] puts a skill on it.
func _build_card() -> Button:
	var card := Button.new()
	card.theme_type_variation = &"CardButton"
	card.custom_minimum_size = Vector2(220, 250)
	card.pressed.connect(func():
		Sfx.play_ui_select()
		skill_chosen.emit(card.get_meta("skill")))
	# Own copies, so each card's border can take its skill's colour, or its
	# rarity's until it is focused.
	# Taken from the screen, which is in the tree: the new card is not yet, and
	# would get the plain button's styles.
	for state in ["normal", "disabled", "hover", "pressed"]:
		card.add_theme_stylebox_override(state, get_theme_stylebox(state, &"CardButton").duplicate())

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
	column.add_theme_constant_override("separation", 8)
	card.add_child(column)

	var icon := Ui.icon_rect("", 64)
	icon.name = "Icon"
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(icon)

	# The rarity, and whether the card is a trade-off: something good for
	# something bad.
	var tags := HBoxContainer.new()
	tags.name = "Tags"
	tags.alignment = BoxContainer.ALIGNMENT_CENTER
	tags.add_theme_constant_override("separation", 6)
	tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(tags)
	var rarity := Ui.label("", 13)
	rarity.name = "Rarity"
	tags.add_child(rarity)
	var tag := Ui.label("· TRADE-OFF", 13, Color8(253, 186, 116))
	tag.name = "Tag"
	tags.add_child(tag)

	var title := Ui.label("", 22)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(title)

	var description := Ui.label("", 15, Color(1, 1, 1, 0.85))
	description.name = "Description"
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.custom_minimum_size = Vector2(190, 0)
	description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(description)

	var hint := Ui.label("Take it", 16)
	hint.name = "Hint"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(hint)
	return card


func _fill_card(card: Button, skill: Dictionary) -> void:
	card.set_meta("skill", skill)
	var accent: Color = skill["color"]
	for state in ["hover", "pressed"]:
		(card.get_theme_stylebox(state) as StyleBoxFlat).border_color = accent
	var rarity := Skills.rarity(skill)
	# Rare and epic cards stand out before they are focused.
	var resting := _resting_border if skill.get("rarity", "common") == "common" \
		else (rarity["color"] as Color).darkened(0.25)
	for state in ["normal", "disabled"]:
		(card.get_theme_stylebox(state) as StyleBoxFlat).border_color = resting
	var column := card.get_child(0)
	(column.get_node("Icon") as TextureRect).texture = Ui.icon(skill["icon"])
	var title: Label = column.get_node("Title")
	title.text = skill["title"]
	title.add_theme_color_override("font_color", accent)
	var tradeoff: bool = skill.get("tradeoff", false)
	var rarity_label: Label = column.get_node("Tags/Rarity")
	rarity_label.text = String(rarity["name"]).to_upper()
	rarity_label.add_theme_color_override("font_color", rarity["color"])
	(column.get_node("Tags/Tag") as Label).visible = tradeoff
	(column.get_node("Description") as Label).text = Skills.describe(skill, _stats, _photosynthesis_level, _ability_state)
	(column.get_node("Hint") as Label).text = "Take the deal" if tradeoff else "Take it"
	(column.get_node("Hint") as Label).add_theme_color_override("font_color", accent.lightened(0.3))
