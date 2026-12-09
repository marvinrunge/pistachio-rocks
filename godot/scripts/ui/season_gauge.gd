class_name SeasonGauge
extends Control
## The calendar as one icon. The season's icon fills up from the bottom over
## its three months and then gives way to the next season's empty icon. Three
## pips below count the months of the season (each one ends with a skill pick,
## the third brings the event) and a bubble shows the year.

const ICON_SIZE := 44.0
const PIP_RADIUS := 3.5
const PIP_SPACING := 11.0
const PIP_GAP := 6.0
## The part of the season still to come: a pale silhouette of the icon.
const EMPTY := Color(0.8, 0.85, 0.95, 0.3)
const GOLD := Color8(250, 204, 21)
const MONTHS_PER_SEASON := 3

var _season := ""
var _icon: Texture2D
var _fill := 0.0
var _month := 0
var _year := 1


func _init() -> void:
	custom_minimum_size = Vector2(ICON_SIZE + 10.0, ICON_SIZE + PIP_GAP + PIP_RADIUS * 2.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Share of the season that has passed, from 0 to 1.
static func season_fill(month_counter: int, time_in_month: float) -> float:
	var month := (month_counter - 1) % MONTHS_PER_SEASON
	var month_share := clampf(time_in_month / Consts.MONTH_DURATION, 0.0, 1.0)
	return (month + month_share) / MONTHS_PER_SEASON


func set_state(month_counter: int, time_in_month: float) -> void:
	var season := Consts.season_for_month(month_counter)
	if season != _season:
		_season = season
		_icon = Ui.icon("season_%s" % season)
	_month = (month_counter - 1) % MONTHS_PER_SEASON
	_year = Consts.year_for_month(month_counter)
	_fill = season_fill(month_counter, time_in_month)
	queue_redraw()


func season() -> String:
	return _season


func fill() -> float:
	return _fill


func _draw() -> void:
	var rect := Rect2(Vector2((size.x - ICON_SIZE) * 0.5, 0.0), Vector2(ICON_SIZE, ICON_SIZE))
	if _icon:
		draw_texture_rect(_icon, rect, false, EMPTY)
		if _fill > 0.0:
			var texture_size := _icon.get_size()
			var shown := rect.size.y * _fill
			var target := Rect2(rect.position.x, rect.end.y - shown, rect.size.x, shown)
			var source := Rect2(0.0, texture_size.y * (1.0 - _fill), texture_size.x, texture_size.y * _fill)
			draw_texture_rect_region(_icon, target, source)
	var pip_y := ICON_SIZE + PIP_GAP + PIP_RADIUS
	for index in MONTHS_PER_SEASON:
		var at := Vector2(size.x * 0.5 + (index - 1) * PIP_SPACING, pip_y)
		var color := Color(1, 1, 1, 0.25)
		if index < _month:
			color = GOLD
		elif index == _month:
			color = Color.WHITE
		draw_circle(at, PIP_RADIUS, color)
	AchievementBadge.draw_bubble(self, rect.end - Vector2(8.0, 6.0), "Y%d" % _year, Color(0.85, 0.9, 1.0))
