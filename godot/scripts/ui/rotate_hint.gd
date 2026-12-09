class_name RotateHint
extends CanvasLayer
## A note for phones held upright in the browser: turned sideways, the play
## field fills the screen. Upright, the field keeps its size at the top and the
## rest of the screen is ground, so nobody sees rocks coming earlier; the note
## sits on that ground, just below the field, and never blocks anything. The
## apps are locked to landscape and never show it.

## Only shown when the ground below the field leaves this much room for it.
const MIN_ROOM := 120.0
const MARGIN := 24.0

## Shows the note without a touch screen (tests).
var force_touch := false

var _panel: PanelContainer


func _ready() -> void:
	layer = 3
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.09, 0.16, 0.85)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(10)
	style.content_margin_left = 14
	style.content_margin_right = 16
	_panel.add_theme_stylebox_override("panel", style)
	var row := Ui.icon_label("device", "Turn your phone sideways for the full play field", 18)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(row)
	add_child(_panel)
	get_viewport().size_changed.connect(refresh)
	refresh()


## True when a touch screen in the browser shows the game upright with enough
## ground below the field for the note.
static func applies(visible_size: Vector2, touch_web: bool) -> bool:
	return touch_web and visible_size.y > visible_size.x and visible_size.y - Consts.GAME_HEIGHT >= MIN_ROOM


func refresh() -> void:
	var size := get_viewport().get_visible_rect().size
	var touch_web := force_touch or (OS.has_feature("web") and DisplayServer.is_touchscreen_available())
	_panel.visible = applies(size, touch_web)
	if not _panel.visible:
		return
	_panel.reset_size()
	var panel_size := _panel.get_combined_minimum_size()
	_panel.size = panel_size
	_panel.position = Vector2((size.x - panel_size.x) * 0.5, Consts.GAME_HEIGHT + MARGIN)


func is_shown() -> bool:
	return _panel.visible


func panel_rect() -> Rect2:
	return _panel.get_rect()
