extends Control
## Local score table for the current game version, with per-run details.

signal back_pressed

const MEDALS := [Color8(250, 204, 21), Color8(203, 213, 225), Color8(217, 119, 6)]
const HIGHLIGHT := Color8(163, 230, 53)

@onready var _rows: VBoxContainer = %Rows

var _highlight_rank := 0
var _detail_open := false


func _ready() -> void:
	%BackButton.pressed.connect(func():
		Sfx.play_ui_select()
		if _detail_open:
			present(_highlight_rank)
		else:
			back_pressed.emit())


func present(highlight_rank: int = 0) -> void:
	_highlight_rank = highlight_rank
	_detail_open = false
	%Title.text = "High Scores"
	%Hint.visible = true
	Ui.clear_children(_rows)
	var scores := SaveData.get_high_scores()
	if scores.is_empty():
		var empty := Ui.label("No runs yet. Go crack some rocks!", 20)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_rows.add_child(empty)
		%Hint.visible = false
		%BackButton.grab_focus.call_deferred()
		return
	_rows.add_child(_header())
	var focus_target: Control = null
	for i in scores.size():
		var row := _build_row(i + 1, scores[i], i + 1 == highlight_rank)
		_rows.add_child(row)
		if focus_target == null or i + 1 == highlight_rank:
			focus_target = row
	focus_target.grab_focus.call_deferred()
	if highlight_rank > 0:
		# Bring a freshly placed run into view.
		await get_tree().process_frame
		if is_instance_valid(focus_target):
			%Scroll.ensure_control_visible(focus_target)


func _header() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for cell in [["#", 44, HORIZONTAL_ALIGNMENT_RIGHT], ["Name", 250, 0], ["Nut", 130, 0],
			["Survived", 110, 0], ["Score", 80, HORIZONTAL_ALIGNMENT_RIGHT]]:
		var label := Ui.label(cell[0], 14, Color(1, 1, 1, 0.5))
		label.custom_minimum_size = Vector2(cell[1], 0)
		label.horizontal_alignment = cell[2]
		row.add_child(label)
	return row


func _build_row(rank: int, entry: Dictionary, highlight: bool) -> Button:
	var button := Button.new()
	button.flat = true
	button.custom_minimum_size = Vector2(0, 38)
	button.pressed.connect(func():
		Sfx.play_ui_select()
		_show_details(rank, entry))

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 12)
	button.add_child(row)

	var color := HIGHLIGHT if highlight else Color.WHITE
	var rank_color: Color = MEDALS[rank - 1] if rank <= MEDALS.size() else color
	row.add_child(_cell("%d." % rank, 44, rank_color, HORIZONTAL_ALIGNMENT_RIGHT))
	row.add_child(_cell(str(entry.get("name", "Anonymous Nut")), 250, color))

	var character := Characters.get_by_id(str(entry.get("character_id", Characters.DEFAULT_ID)))
	var nut := HBoxContainer.new()
	nut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nut.custom_minimum_size = Vector2(130, 0)
	nut.add_theme_constant_override("separation", 6)
	var portrait := NutPortrait.new()
	portrait.character_id = character["id"]
	portrait.custom_minimum_size = Vector2(22, 28)
	nut.add_child(portrait)
	nut.add_child(_cell(str(character["name"]), 100, color))
	row.add_child(nut)

	row.add_child(_cell(
		"Y%d M%d" % [int(entry.get("year", 0)), int(entry.get("month", 0))], 110, color
	))
	row.add_child(_cell(str(int(entry.get("score", 0))), 80, rank_color if rank <= 3 else color, HORIZONTAL_ALIGNMENT_RIGHT))
	return button


func _show_details(rank: int, entry: Dictionary) -> void:
	_detail_open = true
	%Title.text = "#%d  %s" % [rank, entry.get("name", "Anonymous Nut")]
	%Hint.visible = false
	Ui.clear_children(_rows)
	_rows.add_child(RunSummary.build(entry))
	%BackButton.grab_focus.call_deferred()


func _cell(
	text: String,
	width: float,
	color: Color,
	alignment := HORIZONTAL_ALIGNMENT_LEFT
) -> Label:
	var label := Ui.label(text, 18, color)
	label.custom_minimum_size = Vector2(width, 0)
	label.horizontal_alignment = alignment
	label.clip_text = true
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return label
