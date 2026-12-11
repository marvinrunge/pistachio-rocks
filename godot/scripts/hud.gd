class_name Hud
extends CanvasLayer
## In-game heads-up display.
##
## Kept small so the sky stays clear, and drawn bigger on small screens (see
## `screen_fit.gd`). It is laid out in one of three ways:
## - classic: the status bar along the top and the achievement badges on the
##   lawn at the bottom left, where nothing falls;
## - compact: the badges join the status bar, when the screen cuts the lawn too
##   short for them (phones held sideways);
## - dock: the whole HUD sits on the lawn just below the ground line, leaving
##   all of the sky to the game, when a screen held upright has room for it.
##   It is narrower there: the status and score panels shrink and the pause
##   button moves to the second row, so it fits a phone's narrow field.

signal pause_pressed
## The HUD moved; see [method dock_bottom].
signal layout_changed

enum Layout { CLASSIC, COMPACT, DOCK }

const TOAST_LIFESPAN := 3.0
const HEALTH_COLORS := [Color8(239, 68, 68), Color8(250, 204, 21), Color8(74, 222, 128)]
const MARGIN := 10.0
## Lawn left free between the ground line and the docked HUD, where the nut
## stands and rocks land.
const DOCK_GAP := 30.0
const DOCK_TOP := Consts.GROUND_Y + DOCK_GAP
## Narrower panels in the dock: health bar, status chips and score.
const DOCK_HEALTH_WIDTH := 150.0
const DOCK_STATUS_WIDTH := 150.0
const DOCK_SCORE_WIDTH := 120.0

@onready var _health_bar: ProgressBar = %HealthBar
@onready var _health_label: Label = %HealthLabel
@onready var _status: Container = %Status
@onready var _root: Control = $Root
@onready var _bar: VBoxContainer = %Bar
@onready var _row: HBoxContainer = %Row
@onready var _row2: HBoxContainer = %Row2
@onready var _calendar: Control = %Calendar
@onready var _score_panel: Control = $Root/Bar/Row/Right
@onready var _pause: Button = %PauseButton
@onready var _season_gauge: SeasonGauge = %SeasonGauge
@onready var _event_icon: TextureRect = %EventIcon
@onready var _score_label: Label = %ScoreLabel
@onready var _rocks_label: Label = %RocksLabel
@onready var _warning: PanelContainer = %Warning
@onready var _warning_icon: TextureRect = %WarningIcon
@onready var _warning_label: Label = %WarningLabel
@onready var _toasts: VBoxContainer = %Toasts
@onready var _badges: HBoxContainer = %Badges

var _health_fill: StyleBoxFlat
var _chips: Dictionary = {}
var _badge_by_id: Dictionary = {}
var _time := 0.0
var _event := ""
var _warning_event := ""
var _layout_kind := Layout.CLASSIC
## The ScreenFit autoload, looked up so tests can load this class before the
## autoloads exist.
var _fit: Node
var _scale := 1.0
## Widths from the scene, for the layouts other than the dock.
var _wide_widths: Array[float] = []
var _laying_out := false
## Width warnings and toasts may take, in HUD pixels.
var _text_room := 780.0
## Top and bottom offsets of the warning and the toasts from the scene.
var _warning_offsets := Vector2.ZERO
var _toasts_offsets := Vector2.ZERO


func _ready() -> void:
	_fit = get_node("/root/ScreenFit")
	_health_fill = _health_bar.get_theme_stylebox("fill").duplicate()
	_health_bar.add_theme_stylebox_override("fill", _health_fill)
	%PauseButton.pressed.connect(func(): pause_pressed.emit())
	_warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for chip in [["lives", "flame"], ["block", "stone"], ["armour", "shell"], ["slam", "burst"], ["shell", "shield_plus"]]:
		var widget := Ui.icon_label(chip[1], "", 15)
		widget.visible = false
		_status.add_child(widget)
		_chips[chip[0]] = widget
	_wide_widths = [_health_bar.custom_minimum_size.x, _status.custom_minimum_size.x,
		_score_panel.custom_minimum_size.x]
	_warning_offsets = Vector2(_warning.offset_top, _warning.offset_bottom)
	_toasts_offsets = Vector2(_toasts.offset_top, _toasts.offset_bottom)
	_fit.changed.connect(_layout)
	_bar.minimum_size_changed.connect(_on_bar_resized)
	_layout()


func layout() -> Layout:
	return _layout_kind


func is_docked() -> bool:
	return _layout_kind == Layout.DOCK


## How much bigger than a world pixel the HUD is drawn.
func ui_scale() -> float:
	return _scale


## Bottom of the HUD in world pixels when it is docked below the field,
## otherwise the bottom of the field.
func dock_bottom() -> float:
	if _layout_kind != Layout.DOCK:
		return Consts.GAME_HEIGHT
	return (_bar.position.y + _bar.get_combined_minimum_size().y + MARGIN) * _scale


## Screen rectangle (world pixels) of the status bar and of the badges.
func bar_rect() -> Rect2:
	return _screen_rect(_bar.position, _bar_size())


func badges_rect() -> Rect2:
	return _screen_rect(_badges.global_position, _badges.get_combined_minimum_size())


func _screen_rect(at: Vector2, extent: Vector2) -> Rect2:
	return Rect2(at * _scale, extent * _scale)


func _bar_size() -> Vector2:
	return Vector2(maxf(_bar.size.x, _bar.get_combined_minimum_size().x), _bar.get_combined_minimum_size().y)


func _layout() -> void:
	_laying_out = true
	var world: Vector2 = _fit.world_size
	var wanted: float = _fit.ui_scale
	var inset: Vector2 = _fit.safe_inset
	# A remote has no use for a button to tap.
	_pause.visible = not _fit.tv
	# Dock below the ground line when the lawn there holds the whole HUD.
	_arrange(Layout.DOCK)
	var dock_scale := _width_fit(wanted, world)
	var dock_height := (_bar.get_combined_minimum_size().y + MARGIN) * dock_scale + inset.y
	if world.y - DOCK_TOP >= dock_height:
		_apply(Layout.DOCK, dock_scale, world)
	else:
		# Otherwise the badges go on the lawn, or into the bar if it is too short.
		_arrange(Layout.CLASSIC)
		var scale := _width_fit(wanted, world)
		var lawn := world.y - Consts.GROUND_Y
		if lawn >= (AchievementBadge.SIZE + MARGIN * 2.0) * scale + inset.y:
			_apply(Layout.CLASSIC, scale, world)
		else:
			_arrange(Layout.COMPACT)
			_apply(Layout.COMPACT, _width_fit(wanted, world), world)
	_laying_out = false


## Puts the calendar, the badges and the pause button where [param kind]
## wants them, and sizes the panels.
func _arrange(kind: Layout) -> void:
	match kind:
		Layout.DOCK:
			_move(_calendar, _row2, 0)
			_move(_badges, _row2, 1)
			_move(_pause, _row2, -1)
		Layout.COMPACT:
			_move(_calendar, _row, 1)
			_move(_badges, _row, 2)
			_move(_pause, _row, -1)
		_:
			_move(_calendar, _row, 1)
			_move(_badges, _root, -1)
			_move(_pause, _row, -1)
	var dock := kind == Layout.DOCK
	_row2.visible = dock
	_health_bar.custom_minimum_size.x = DOCK_HEALTH_WIDTH if dock else _wide_widths[0]
	_status.custom_minimum_size.x = DOCK_STATUS_WIDTH if dock else _wide_widths[1]
	_score_panel.custom_minimum_size.x = DOCK_SCORE_WIDTH if dock else _wide_widths[2]


## Moves [param node] under [param parent] at [param index] (-1: last).
func _move(node: Control, parent: Node, index: int) -> void:
	if node.get_parent() != parent:
		node.reparent(parent, false)
	parent.move_child(node, index)


## The wanted scale, or less if the bar would not fit across the screen
## (within the TV safe area).
func _width_fit(wanted: float, world: Vector2) -> float:
	var need := _bar.get_combined_minimum_size().x + MARGIN * 2.0
	var free: float = world.x - _fit.safe_inset.x * 2.0
	return clampf(minf(wanted, free / need), _fit.MIN_UI_SCALE, maxf(wanted, _fit.MIN_UI_SCALE))


func _apply(kind: Layout, scale: float, world: Vector2) -> void:
	_layout_kind = kind
	_scale = scale
	_fit.apply(self, scale)
	var room := world / scale
	# On a TV everything keeps clear of the screen edges as well.
	var edge: Vector2 = Vector2.ONE * MARGIN + _fit.safe_inset / scale
	var top: float = edge.y
	if kind == Layout.DOCK:
		top = DOCK_TOP / scale
	_bar.position = Vector2(edge.x, top)
	_bar.size = Vector2(room.x - edge.x * 2.0, 0.0)
	if kind == Layout.CLASSIC:
		_badges.position = Vector2(edge.x, room.y - edge.y - AchievementBadge.SIZE)
	# They sit below a bar at the top, which a TV moves down.
	var shift := top - MARGIN if kind != Layout.DOCK else 0.0
	_warning.offset_top = _warning_offsets.x + shift
	_warning.offset_bottom = _warning_offsets.y + shift
	_toasts.offset_top = _toasts_offsets.x + shift
	_toasts.offset_bottom = _toasts_offsets.y + shift
	# Warnings and toasts stay within a narrow field.
	_text_room = room.x - edge.x * 2.0
	for pair in [[_warning, 200.0], [_toasts, 300.0]]:
		var half := minf(pair[1], _text_room * 0.5)
		pair[0].offset_left = -half
		pair[0].offset_right = half
	_limit_text(_warning_label, _text_room - _warning_icon.custom_minimum_size.x - 12.0
		- _warning.get_theme_stylebox("panel").get_minimum_size().x)
	layout_changed.emit()


func _on_bar_resized() -> void:
	if _laying_out:
		return
	# A longer score or more status chips: lay out again if the bar overflows.
	if (_bar.get_combined_minimum_size().x + MARGIN * 2.0) * _scale > _fit.world_size.x - _fit.safe_inset.x * 2.0 + 0.5:
		_layout.call_deferred()
	elif _layout_kind == Layout.DOCK:
		layout_changed.emit()


## Wraps [param label] onto more lines when its text is wider than [param width].
static func _limit_text(label: Label, width: float) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.custom_minimum_size.x = 0.0
	if label.get_minimum_size().x > width:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = width


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if _warning.visible:
		_warning.modulate.a = 0.75 + 0.25 * sin(_time * 8.0)


## Clears leftover toasts from the previous run.
func reset() -> void:
	Ui.clear_children(_toasts)
	Ui.clear_children(_badges)
	_badge_by_id.clear()
	_event = "-"
	_warning_event = ""


func refresh(game: Node) -> void:
	var max_health: float = maxf(1.0, game.max_health)
	var health: float = game.player.health
	_health_bar.max_value = max_health
	_health_bar.value = health
	_health_label.text = "%s / %s" % [Ui.number(minf(ceilf(health), game.max_health)), Ui.number(game.max_health)]
	var ratio := health / max_health
	var fill: Color = HEALTH_COLORS[2]
	if ratio < 0.3:
		fill = HEALTH_COLORS[0]
	elif ratio < 0.6:
		fill = HEALTH_COLORS[1]
	if game.player.is_naked:
		# Pulse while the bare seed is exposed: the next hit is fatal.
		fill = HEALTH_COLORS[0].lerp(Color.WHITE, 0.4 + 0.4 * sin(_time * 10.0))
	_health_fill.bg_color = fill

	_set_chip("lives", game.extra_lives > 0, "x%d" % game.extra_lives)
	_set_chip("block", game.block_chance > 0.0, "%d%%" % roundi(game.block_chance * 100.0))
	_set_chip("armour", game.damage_reduction > 0.0, "-%d%%" % roundi(game.damage_reduction * 100.0))
	_set_chip("slam", game.player.seismic_slam_ready, "SLAM")
	_set_chip("shell", game.player.has_reinforced_shell, "EXTRA SHELL")
	_status.visible = _status.get_children().any(func(chip): return chip.visible)

	_season_gauge.set_state(game.month_counter, game.time_in_month)
	if _event != game.current_event:
		_event = game.current_event
		_event_icon.visible = _event != ""
		if _event != "":
			_event_icon.texture = Ui.icon("event_%s" % _event)

	_score_label.text = "%d" % int(game.score)
	_rocks_label.text = "%d smashed" % game.rocks_destroyed

	var warning: String = game.incoming_event
	_warning.visible = warning != ""
	if warning != "" and warning != _warning_label.text:
		_warning_label.text = warning
		_limit_text(_warning_label, _text_room - _warning_icon.custom_minimum_size.x - 12.0
			- _warning.get_theme_stylebox("panel").get_minimum_size().x)
	if warning != "":
		var upcoming: String = game.upcoming_event()
		if upcoming != _warning_event:
			_warning_event = upcoming
			_warning_icon.texture = Ui.icon("event_%s" % upcoming)

	_refresh_achievements(game.achievements.all())


func show_achievement(entry: Dictionary) -> void:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"HudPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var row := Ui.icon_label(
		entry["icon"], "%s unlocked! (Lv %d)" % [entry["title"], entry["level"]], 22, Color8(250, 204, 21)
	)
	panel.add_child(row)
	_toasts.add_child(panel)
	var text: Label = row.get_node("Text")
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_limit_text(text, _text_room - 28.0 - 6.0 - panel.get_theme_stylebox("panel").get_minimum_size().x)
	var tween := panel.create_tween()
	panel.modulate.a = 0.0
	tween.tween_property(panel, "modulate:a", 1.0, 0.2)
	tween.tween_interval(TOAST_LIFESPAN - 0.6)
	tween.tween_property(panel, "modulate:a", 0.0, 0.4)
	tween.tween_callback(panel.queue_free)


func _set_chip(key: String, shown: bool, text: String) -> void:
	var chip: Control = _chips[key]
	chip.visible = shown
	if shown:
		chip.get_node("Text").text = text


func _refresh_achievements(entries: Array) -> void:
	for entry in entries:
		var id: String = entry["id"]
		if not _badge_by_id.has(id):
			var badge := AchievementBadge.new()
			badge.setup(entry)
			_badges.add_child(badge)
			_badge_by_id[id] = badge
		_badge_by_id[id].set_progress(entry["progress"], entry["target"], entry["level"])


func badge(id: String) -> AchievementBadge:
	return _badge_by_id.get(id)
