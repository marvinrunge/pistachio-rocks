extends Control
## High scores of the current game version, in three tabs: the runs stored on
## this device, the world leaderboard (see `Leaderboard`) and today's Daily
## Challenge (see `Daily`). Every run opens its details.

signal back_pressed

enum Tab { DEVICE, WORLD, DAILY }

const MEDALS := [Color8(250, 204, 21), Color8(203, 213, 225), Color8(217, 119, 6)]
const HIGHLIGHT := Color8(163, 230, 53)
const STATUS_GOOD := Color8(163, 230, 53)
const STATUS_INFO := Color(1, 1, 1, 0.7)
const STATUS_ERROR := Color8(252, 165, 165)
## Column widths: rank, name, input, nut, survived, score. Narrow rooms (an
## upright phone) get the narrow set, where the nut shows only its portrait.
const COLUMNS := [44.0, 220.0, 44.0, 130.0, 110.0, 80.0]
const NARROW_COLUMNS := [36.0, 140.0, 36.0, 28.0, 84.0, 64.0]
const COLUMN_GAP := 12.0
const NARROW_COLUMN_GAP := 8.0
## The full table with its panel is about 720 UI px wide.
const NARROW_ROOM := 720.0
const LIST_WIDTH := 640.0
const NARROW_LIST_WIDTH := 440.0
## Width of each tab button, and on a narrow screen.
const TAB_WIDTH := 200.0
const NARROW_TAB_WIDTH := 140.0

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
var _narrow := false
## The Daily Challenge the daily tab shows.
var _daily_date := ""
## The tab whose board the run that just ended was posted to.
var _post_tab := Tab.WORLD


func _ready() -> void:
	var group := ButtonGroup.new()
	for tab in [%DeviceTab, %WorldTab, %DailyTab]:
		tab.button_group = group
		# The selected tab uses the accent style; the theme's plain "pressed"
		# look is too close to the normal one.
		tab.add_theme_stylebox_override("pressed", get_theme_stylebox("normal", "AccentButton"))
		tab.add_theme_stylebox_override("hover_pressed", get_theme_stylebox("hover", "AccentButton"))
		tab.add_theme_color_override("font_pressed_color", get_theme_color("font_color", "AccentButton"))
		tab.add_theme_color_override("font_hover_pressed_color", get_theme_color("font_hover_color", "AccentButton"))
	%DeviceTab.pressed.connect(func(): _switch_to(Tab.DEVICE))
	%WorldTab.pressed.connect(func(): _switch_to(Tab.WORLD))
	%DailyTab.pressed.connect(func(): _switch_to(Tab.DAILY))
	%BackButton.pressed.connect(func():
		Sfx.play_ui_select()
		if _detail_open:
			_render()
		else:
			back_pressed.emit())
	Leaderboard.run_posted.connect(_on_run_posted)


## Opens the screen from the menu.
## Lays the table out for [param room] UI pixels (see `main.gd`): the list
## shows as many rows as fit.
func fit(room: Vector2) -> void:
	var scroll: ScrollContainer = %Scroll
	var column: Control = $Center/Column
	_narrow = room.x < NARROW_ROOM
	var width := NARROW_LIST_WIDTH if _narrow else LIST_WIDTH
	scroll.custom_minimum_size.x = width
	%Status.custom_minimum_size.x = width
	for tab in %Tabs.get_children():
		tab.custom_minimum_size.x = NARROW_TAB_WIDTH if _narrow else TAB_WIDTH
	_fit_rows()
	var chrome := column.get_combined_minimum_size().y - scroll.custom_minimum_size.y
	scroll.custom_minimum_size.y = clampf(room.y - chrome - 40.0, 200.0, 640.0)


func present() -> void:
	_local_rank = 0
	_waiting_for_post = false
	_show_post = false
	_daily_date = Daily.today()
	_open(_tab)


## Opens the screen after a run. `local_rank` is the run's place in the local
## table; with `posting` the world tab waits for `Leaderboard.post_run`. A
## Daily Challenge run (`daily` is its date) opens the daily tab.
func present_after_run(local_rank: int, posting: bool, daily := "") -> void:
	_local_rank = local_rank
	_waiting_for_post = posting
	_show_post = posting
	_daily_date = daily if daily != "" else Daily.today()
	_post_tab = Tab.DAILY if daily != "" else Tab.WORLD
	if daily != "":
		_open(Tab.DAILY)
	else:
		_open(Tab.WORLD if posting else Tab.DEVICE)


func _tab_button(tab: Tab) -> Button:
	match tab:
		Tab.WORLD:
			return %WorldTab
		Tab.DAILY:
			return %DailyTab
	return %DeviceTab


## Whether `tab` shows a list from the server.
static func _is_online(tab: Tab) -> bool:
	return tab == Tab.WORLD or tab == Tab.DAILY


func _open(tab: Tab) -> void:
	_tab = tab
	_world = {}
	_tab_button(tab).button_pressed = true
	_render()
	if _is_online(tab) and not _waits(tab):
		_fetch_world()


func _switch_to(tab: Tab) -> void:
	Sfx.play_ui_select()
	if tab == _tab and not _detail_open:
		return
	_tab = tab
	_world = {}
	_world_loading = false
	_fetch_serial += 1
	_render()
	if _is_online(tab) and not _waits(tab):
		_fetch_world()


## Whether `tab` still waits for the run that just ended to be posted.
func _waits(tab: Tab) -> bool:
	return _waiting_for_post and tab == _post_tab


## The server board of the current tab.
func _board() -> String:
	return Daily.board_version(_daily_date) if _tab == Tab.DAILY else Consts.GAME_VERSION


func _on_run_posted(_result: Dictionary) -> void:
	if not _waiting_for_post:
		return
	_waiting_for_post = false
	if visible and _tab == _post_tab:
		_fetch_world()
	else:
		_render()


func _fetch_world() -> void:
	_fetch_serial += 1
	var serial := _fetch_serial
	var tab := _tab
	_world_loading = true
	_render()
	var response: Dictionary = await Leaderboard.fetch_scores(Leaderboard.PAGE_SIZE, _board())
	if serial != _fetch_serial or tab != _tab:
		return
	_world_loading = false
	_world = response
	if not _detail_open:
		_render()


# --- Rendering -----------------------------------------------------------------


func _render() -> void:
	_detail_open = false
	%Title.text = "High Scores"
	%Tabs.visible = true
	Ui.clear_children(_rows)
	match _tab:
		Tab.DEVICE:
			_render_device()
		Tab.WORLD:
			_render_world()
		Tab.DAILY:
			_render_daily()


func _render_device() -> void:
	_set_status("", STATUS_INFO)
	var scores := SaveData.get_high_scores()
	if scores.is_empty():
		_show_message("No runs yet. Go crack some rocks!")
		return
	_show_table(scores, _local_rank - 1, false)


## The day's challenge and nut and the best score on this device, then the
## day's board.
func _render_daily() -> void:
	var nut: String = Characters.get_by_id(Daily.character_for(_daily_date))["name"]
	var best := SaveData.daily_best(_daily_date)
	var info := Ui.label("%s · %s · %s" % [Daily.display_date(_daily_date), nut,
		"your best: %d" % best if best >= 0 else "not played yet"], 16, Color8(250, 204, 21))
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows.add_child(info)
	_render_world()


func _render_world() -> void:
	var post: Dictionary = Leaderboard.last_post if _show_post and _tab == _post_tab else {}
	if not Leaderboard.is_enabled():
		_set_status("", STATUS_INFO)
		_show_message("The world leaderboard is turned off in this build.")
		return
	if _waits(_tab):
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
	if status.is_empty() and _tab == Tab.DAILY:
		status = "Top %d of %d runs today" % [entries.size(), int(_world["total"])]
	elif status.is_empty():
		status = "Top %d of %d runs worldwide (version %s)" % [entries.size(), int(_world["total"]), Consts.GAME_VERSION]
	_set_status(status, _post_color(post))
	if entries.is_empty():
		_show_message("Nobody has posted a run today. Be the first!" if _tab == Tab.DAILY
			else "Nobody has posted a run yet. Be the first!")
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
		_fit_rows()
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
	_tab_button(_tab).grab_focus.call_deferred()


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
	_fit_rows()
	# The list (a FocusScroll) brings the focused row into view, outline included.
	focus_target.grab_focus.call_deferred()


func _header() -> Control:
	var row := HBoxContainer.new()
	for cell in [["#", HORIZONTAL_ALIGNMENT_RIGHT], ["Name", 0], ["Input", HORIZONTAL_ALIGNMENT_CENTER],
			["Nut", 0], ["Survived", 0], ["Score", HORIZONTAL_ALIGNMENT_RIGHT]]:
		var label := Ui.label(cell[0], 14, Color(1, 1, 1, 0.5))
		label.horizontal_alignment = cell[1]
		label.clip_text = true
		row.add_child(label)
	return row


## Sizes the table columns (and the details grid) for the room `fit` measured.
func _fit_rows() -> void:
	if _rows == null:
		return
	var widths: Array = NARROW_COLUMNS if _narrow else COLUMNS
	for child in _rows.get_children():
		if child is VBoxContainer and child.get_child_count() > 0 and child.get_child(0) is GridContainer:
			# The details of a run (see `RunSummary`): two columns when narrow.
			(child.get_child(0) as GridContainer).columns = 2 if _narrow else 4
			continue
		var row: HBoxContainer = child as HBoxContainer
		if row == null and child is Button and child.get_child_count() > 0:
			row = child.get_child(0) as HBoxContainer
		if row == null or row.get_child_count() != widths.size():
			continue
		row.add_theme_constant_override("separation", int(NARROW_COLUMN_GAP if _narrow else COLUMN_GAP))
		for i in widths.size():
			(row.get_child(i) as Control).custom_minimum_size.x = widths[i]
		var nut := row.get_child(3)
		if nut is HBoxContainer and nut.get_child_count() > 1:
			# The nut's name; its portrait stays.
			(nut.get_child(1) as Control).visible = not _narrow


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
	button.add_child(row)

	var color := HIGHLIGHT if highlight else Color.WHITE
	var rank_color: Color = MEDALS[rank - 1] if rank <= MEDALS.size() else color
	row.add_child(_cell("%d." % rank, rank_color, HORIZONTAL_ALIGNMENT_RIGHT))
	row.add_child(_cell(str(entry.get("name", "Anonymous Nut")), color))
	row.add_child(_input_cell(str(entry.get("input", ""))))

	var character := Characters.get_by_id(str(entry.get("character_id", Characters.DEFAULT_ID)))
	var nut := HBoxContainer.new()
	nut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nut.add_theme_constant_override("separation", 6)
	var portrait := NutPortrait.new()
	portrait.character_id = character["id"]
	portrait.custom_minimum_size = Vector2(22, 28)
	nut.add_child(portrait)
	var nut_name := _cell(str(character["name"]), color)
	nut_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nut.add_child(nut_name)
	row.add_child(nut)

	row.add_child(_cell("Y%d M%d" % [int(entry.get("year", 0)), int(entry.get("month", 0))], color))
	row.add_child(_cell(str(int(entry.get("score", 0))), rank_color if rank <= 3 else color, HORIZONTAL_ALIGNMENT_RIGHT))
	return button


## How the run was played (keyboard, gamepad or touch); empty for older runs.
func _input_cell(kind: String) -> Control:
	var cell := CenterContainer.new()
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	_fit_rows()
	%BackButton.grab_focus.call_deferred()


## A table cell; `_fit_rows` sets its width.
func _cell(text: String, color: Color, alignment := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Ui.label(text, 18, color)
	label.horizontal_alignment = alignment
	label.clip_text = true
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return label
