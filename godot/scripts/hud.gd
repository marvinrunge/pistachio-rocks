extends CanvasLayer
## In-game heads-up display.

signal pause_pressed

const TOAST_LIFESPAN := 3.0
const HEALTH_COLORS := [Color8(239, 68, 68), Color8(250, 204, 21), Color8(74, 222, 128)]

@onready var _health_bar: ProgressBar = %HealthBar
@onready var _health_label: Label = %HealthLabel
@onready var _status: HBoxContainer = %Status
@onready var _season_icon: TextureRect = %SeasonIcon
@onready var _date_label: Label = %DateLabel
@onready var _month_bar: ProgressBar = %MonthBar
@onready var _event_row: HBoxContainer = %EventRow
@onready var _event_icon: TextureRect = %EventIcon
@onready var _event_label: Label = %EventLabel
@onready var _score_label: Label = %ScoreLabel
@onready var _rocks_label: Label = %RocksLabel
@onready var _warning: PanelContainer = %Warning
@onready var _warning_icon: TextureRect = %WarningIcon
@onready var _warning_label: Label = %WarningLabel
@onready var _toasts: VBoxContainer = %Toasts
@onready var _achievement_rows: VBoxContainer = %Rows

var _health_fill: StyleBoxFlat
var _chips: Dictionary = {}
var _achievement_widgets: Dictionary = {}
var _time := 0.0
var _season := ""
var _event := ""
var _warning_event := ""


func _ready() -> void:
	_health_fill = _health_bar.get_theme_stylebox("fill").duplicate()
	_health_bar.add_theme_stylebox_override("fill", _health_fill)
	var month_fill: StyleBoxFlat = _month_bar.get_theme_stylebox("fill").duplicate()
	month_fill.bg_color = Color8(250, 204, 21)
	_month_bar.add_theme_stylebox_override("fill", month_fill)
	%PauseButton.pressed.connect(func(): pause_pressed.emit())
	for chip in [["lives", "flame"], ["block", "stone"], ["armour", "shell"], ["slam", "burst"], ["shell", "shield_plus"]]:
		var widget := Ui.icon_label(chip[1], "", 15)
		widget.visible = false
		_status.add_child(widget)
		_chips[chip[0]] = widget


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if _warning.visible:
		_warning.modulate.a = 0.75 + 0.25 * sin(_time * 8.0)


## Clears leftover toasts from the previous run.
func reset() -> void:
	Ui.clear_children(_toasts)
	Ui.clear_children(_achievement_rows)
	_achievement_widgets.clear()
	_season = ""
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

	var year: int = Consts.year_for_month(game.month_counter)
	var month_in_year: int = ((game.month_counter - 1) % 12) + 1
	_date_label.text = "Year %d · Month %d · %s" % [year, month_in_year, game.season.capitalize()]
	if _season != game.season:
		_season = game.season
		_season_icon.texture = Ui.icon("season_%s" % _season)
	_month_bar.value = game.time_in_month / Consts.MONTH_DURATION * 100.0

	if _event != game.current_event:
		_event = game.current_event
		_event_row.visible = _event != ""
		if _event != "":
			_event_icon.texture = Ui.icon("event_%s" % _event)
			_event_label.text = game.event_display_name().to_upper()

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
		if not _achievement_widgets.has(id):
			_achievement_widgets[id] = _build_achievement_row(entry)
		var widgets: Dictionary = _achievement_widgets[id]
		widgets["bar"].max_value = entry["target"]
		widgets["bar"].value = entry["progress"]
		widgets["count"].text = "%d/%d" % [entry["progress"], entry["target"]]
		widgets["level"].text = "Lv %d" % entry["level"]


func _build_achievement_row(entry: Dictionary) -> Dictionary:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	row.add_child(Ui.icon_rect(entry["icon"], 20))
	var title := Ui.label(entry["title"], 13, Color(1, 1, 1, 0.85))
	title.custom_minimum_size = Vector2(122, 0)
	row.add_child(title)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(54, 8)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill: StyleBoxFlat = bar.get_theme_stylebox("fill").duplicate()
	fill.bg_color = Color8(250, 204, 21)
	fill.border_width_bottom = 0
	bar.add_theme_stylebox_override("fill", fill)
	row.add_child(bar)
	var count := Ui.label("", 12, Color(1, 1, 1, 0.7))
	count.custom_minimum_size = Vector2(36, 0)
	row.add_child(count)
	var level := Ui.label("", 12, Color8(250, 204, 21))
	row.add_child(level)
	_achievement_rows.add_child(row)
	return {"bar": bar, "count": count, "level": level}
