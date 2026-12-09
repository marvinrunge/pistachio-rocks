extends Control
## High scores of the current game version, in two tabs: the runs stored on
## this device and the world leaderboard (see `Leaderboard`). Every run opens
## its details.

signal back_pressed

enum Tab { DEVICE, WORLD }

const MEDALS := [Color8(250, 204, 21), Color8(203, 213, 225), Color8(217, 119, 6)]
const HIGHLIGHT := Color8(163, 230, 53)
const STATUS_GOOD := Color8(163, 230, 53)
const STATUS_INFO := Color(1, 1, 1, 0.7)
const STATUS_ERROR := Color8(252, 165, 165)

@onready var _rows: VBoxContainer = %Rows

var _tab := Tab.DEVICE
var _local_rank := 0
var _detail_open := false
## True from the end of a run until `Leaderboard.run_posted` answers.
var _waiting_for_post := false
## Whether the status line reports the rank of the run that just ended.
var _show_post := false
var _world: Dictionary = {}
var _world_loading := false
var _fetch_serial := 0


func _ready() -> void:
	var group := ButtonGroup.new()
	for tab in [%DeviceTab, %WorldTab]:
		tab.button_group = group
		# The selected tab uses the accent style; the theme's plain "pressed"
		# look is too close to the normal one.
		tab.add_theme_stylebox_override("pressed", get_theme_stylebox("normal", "AccentButton"))
		tab.add_theme_stylebox_override("hover_pressed", get_theme_stylebox("hover", "AccentButton"))
		tab.add_theme_color_override("font_pressed_color", get_theme_color("font_color", "AccentButton"))
		tab.add_theme_color_override("font_hover_pressed_color", get_theme_color("font_hover_color", "AccentButton"))
	%DeviceTab.pressed.connect(func(): _switch_to(Tab.DEVICE))
	%WorldTab.pressed.connect(func(): _switch_to(Tab.WORLD))
	%BackButton.pressed.connect(func():
		Sfx.play_ui_select()
		if _detail_open:
			_render()
		else:
			back_pressed.emit())
	Leaderboard.run_posted.connect(_on_run_posted)


## Opens the screen from the menu.
func present() -> void:
	_local_rank = 0
	_waiting_for_post = false
	_show_post = false
	_open(_tab)


## Opens the screen after a run. `local_rank` is the run's place in the local
## table; with `posting` the world tab waits for `Leaderboard.post_run`.
func present_after_run(local_rank: int, posting: bool) -> void:
	_local_rank = local_rank
	_waiting_for_post = posting
	_show_post = posting
	_open(Tab.WORLD if posting else Tab.DEVICE)


func _open(tab: Tab) -> void:
	_tab = tab
	_world = {}
	(%WorldTab if tab == Tab.WORLD else %DeviceTab).button_pressed = true
	_render()
	if tab == Tab.WORLD and not _waiting_for_post:
		_fetch_world()


func _switch_to(tab: Tab) -> void:
	Sfx.play_ui_select()
	if tab == _tab and not _detail_open:
		return
	_tab = tab
	_render()
	if tab == Tab.WORLD and not _waiting_for_post:
		_fetch_world()


func _on_run_posted(_result: Dictionary) -> void:
	if not _waiting_for_post:
		return
	_waiting_for_post = false
	if visible and _tab == Tab.WORLD:
		_fetch_world()
	else:
		_render()


func _fetch_world() -> void:
	_fetch_serial += 1
	var serial := _fetch_serial
	_world_loading = true
	_render()
	var response: Dictionary = await Leaderboard.fetch_scores()
	if serial != _fetch_serial:
		return
	_world_loading = false
	_world = response
	if _tab == Tab.WORLD and not _detail_open:
		_render()


# --- Rendering -----------------------------------------------------------------


func _render() -> void:
	_detail_open = false
	%Title.text = "High Scores"
	%Tabs.visible = true
	Ui.clear_children(_rows)
	if _tab == Tab.DEVICE:
		_render_device()
	else:
		_render_world()


func _render_device() -> void:
	_set_status("", STATUS_INFO)
	var scores := SaveData.get_high_scores()
	if scores.is_empty():
		_show_message("No runs yet. Go crack some rocks!")
		return
	_show_table(scores, _local_rank - 1, false)


func _render_world() -> void:
	var post: Dictionary = Leaderboard.last_post if _show_post else {}
	if not Leaderboard.is_enabled():
		_set_status("", STATUS_INFO)
		_show_message("The world leaderboard is turned off in this build.")
		return
	if _waiting_for_post:
		_set_status("", STATUS_INFO)
		_show_message("Posting your run to the world leaderboard...")
		return
	if _world_loading or _world.is_empty():
		_set_status(_post_status(post), _post_color(post))
		_show_message("Loading the world leaderboard...")
		return
	if not _world["ok"]:
		_set_status(_post_status(post), _post_color(post))
		_show_message(Leaderboard.describe_failure(_world))
		return

	var entries: Array = _world["entries"]
	var own_id := ""
	var own_rank := 0
	if post.get("ok", false) and post.get("entry") is Dictionary:
		own_id = str(post["entry"].get("id", ""))
		own_rank = int(post["rank"])
	var status := _post_status(post)
	if status.is_empty():
		status = "Top %d of %d runs worldwide (version %s)" % [entries.size(), int(_world["total"]), Consts.GAME_VERSION]
	_set_status(status, _post_color(post))
	if entries.is_empty():
		_show_message("Nobody has posted a run yet. Be the first!")
		return

	var highlight := -1
	for i in entries.size():
		if not own_id.is_empty() and str(entries[i].get("id", "")) == own_id:
			highlight = i
	_show_table(entries, highlight, true)
	if own_rank > 0 and highlight == -1:
		# The new run did not make the top list: show it below, with its rank.
		var gap := Ui.label("...", 18, Color(1, 1, 1, 0.4))
		gap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_rows.add_child(gap)
		var row := _build_row(own_rank, post["entry"], true)
		_rows.add_child(row)
		row.grab_focus.call_deferred()


func _post_status(post: Dictionary) -> String:
	if post.is_empty():
		return ""
	if post.get("ok", false):
		var rank := int(post["rank"])
		var total := int(post["total"])
		if rank == 1:
			return "Your run is #1 in the world!"
		return "Your run is #%d of %d worldwide." % [rank, total]
	return Leaderboard.describe_failure(post) + " Your score is saved on this device."


func _post_color(post: Dictionary) -> Color:
	if post.is_empty():
		return STATUS_INFO
	return STATUS_GOOD if post.get("ok", false) else STATUS_ERROR


func _set_status(text: String, color: Color) -> void:
	%Status.text = text
	%Status.visible = not text.is_empty()
	%Status.add_theme_color_override("font_color", color)


func _show_message(text: String) -> void:
	var message := Ui.label(text, 20)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows.add_child(message)
	%Hint.visible = false
	(%WorldTab if _tab == Tab.WORLD else %DeviceTab).grab_focus.call_deferred()


## Lists `entries` (best first) and highlights the one at `highlight_index`.
## With `shared_ranks`, equal scores share a rank like on the server.
func _show_table(entries: Array, highlight_index: int, shared_ranks: bool) -> void:
	%Hint.visible = true
	_rows.add_child(_header())
	var focus_target: Control = null
	var rank := 0
	for i in entries.size():
		if not shared_ranks or i == 0 or int(entries[i].get("score", 0)) != int(entries[i - 1].get("score", 0)):
			rank = i + 1
		var row := _build_row(rank, entries[i], i == highlight_index)
		_rows.add_child(row)
		if focus_target == null or i == highlight_index:
			focus_target = row
	# The list (a FocusScroll) brings the focused row into view, outline included.
	focus_target.grab_focus.call_deferred()


func _header() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for cell in [["#", 44, HORIZONTAL_ALIGNMENT_RIGHT], ["Name", 220, 0], ["Input", 44, HORIZONTAL_ALIGNMENT_CENTER],
			["Nut", 130, 0], ["Survived", 110, 0], ["Score", 80, HORIZONTAL_ALIGNMENT_RIGHT]]:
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
	row.add_child(_cell(str(entry.get("name", "Anonymous Nut")), 220, color))
	row.add_child(_input_cell(str(entry.get("input", ""))))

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


## How the run was played (keyboard, gamepad or touch); empty for older runs.
func _input_cell(kind: String) -> Control:
	var cell := CenterContainer.new()
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.custom_minimum_size = Vector2(44, 0)
	if not RunSummary.input_name(kind).is_empty():
		cell.add_child(Ui.icon_rect(kind, 22))
	return cell


func _show_details(rank: int, entry: Dictionary) -> void:
	_detail_open = true
	%Title.text = "#%d  %s" % [rank, entry.get("name", "Anonymous Nut")]
	%Tabs.visible = false
	%Hint.visible = false
	_set_status("", STATUS_INFO)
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
