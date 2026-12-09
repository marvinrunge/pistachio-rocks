class_name Hud
extends CanvasLayer
## In-game heads-up display.
##
## Kept small so the sky stays clear: the status bar runs along the top and the
## achievement badges sit on the lawn at the bottom left, where nothing falls.
## A screen held upright with room below the play field gets the whole HUD
## there instead (the dock), leaving all of the sky to the game.

signal pause_pressed

const TOAST_LIFESPAN := 3.0
const HEALTH_COLORS := [Color8(239, 68, 68), Color8(250, 204, 21), Color8(74, 222, 128)]
const MARGIN := 10.0
## Height of the status bar, the row of status chips included.
const BAR_HEIGHT := 80.0
const BADGE_GAP := 10.0
## Room the dock takes below the play field.
const DOCK_HEIGHT := MARGIN + BAR_HEIGHT + BADGE_GAP + AchievementBadge.SIZE + MARGIN

@onready var _health_bar: ProgressBar = %HealthBar
@onready var _health_label: Label = %HealthLabel
@onready var _status: HBoxContainer = %Status
@onready var _top: HBoxContainer = $Root/Top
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


func _ready() -> void:
	_health_fill = _health_bar.get_theme_stylebox("fill").duplicate()
	_health_bar.add_theme_stylebox_override("fill", _health_fill)
	%PauseButton.pressed.connect(func(): pause_pressed.emit())
	for chip in [["lives", "flame"], ["block", "stone"], ["armour", "shell"], ["slam", "burst"], ["shell", "shield_plus"]]:
		var widget := Ui.icon_label(chip[1], "", 15)
		widget.visible = false
		_status.add_child(widget)
		_chips[chip[0]] = widget
	get_viewport().size_changed.connect(_layout)
	_layout()


## True when the screen leaves room for the whole HUD below the play field.
static func docked(visible_size: Vector2) -> bool:
	return visible_size.y - Consts.GAME_HEIGHT >= DOCK_HEIGHT


## Room the HUD takes below the play field on a screen of this size.
static func dock_height(visible_size: Vector2) -> float:
	return DOCK_HEIGHT if docked(visible_size) else 0.0


func is_docked() -> bool:
	return docked(get_viewport().get_visible_rect().size)


func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	var top := MARGIN
	var badges_y := view.y - MARGIN - AchievementBadge.SIZE
	if docked(view):
		top = Consts.GAME_HEIGHT + MARGIN
		badges_y = top + BAR_HEIGHT + BADGE_GAP
	_top.offset_top = top
	_top.offset_bottom = top + BAR_HEIGHT
	_badges.position = Vector2(MARGIN, badges_y)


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
	if warning != "":
		_warning_label.text = warning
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
	var tween := panel.create_tween()
	panel.modulate.a = 0.0
	tween.tween_property(panel, "modulate:a", 1.0, 0.2)
	tween.tween_interval(TOAST_LIFESPAN - 0.6)
	tween.tween_property(panel, "modulate:a", 0.0, 0.4)
	tween.tween_callback(panel.queue_free)


func _set_chip(key: String, shown: bool, text: String) -> void:
	var chip: HBoxContainer = _chips[key]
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
