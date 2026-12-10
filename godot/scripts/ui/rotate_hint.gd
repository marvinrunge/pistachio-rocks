class_name RotateHint
extends CanvasLayer
## A note for phones held upright in the browser: turned sideways, the play
## field is wider. Upright, the field is narrower and sits at the top, and the
## rest of the screen is ground, so nobody sees rocks coming earlier; the HUD
## moves onto that ground (see `hud.gd`) and, during a run, the note sits below
## it when there is room, never blocking anything. The start screen shows the
## same note in its menu ([method wanted]). The apps are locked to landscape
## and never show it.

const MARGIN := 24.0

## Shows the note without a touch screen (tests).
var force_touch := false
## Off while a menu covers the screen (see `main.gd`).
var active := true:
	set(value):
		if active != value:
			active = value
			refresh()

var _panel: PanelContainer
var _hud: Hud
## The ScreenFit autoload, looked up so tests can load this class before the
## autoloads exist.
var _fit: Node


func _ready() -> void:
	_fit = get_node("/root/ScreenFit")
	layer = 3
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_meta(&"fill_screen", false)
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
	_fit.changed.connect(refresh)
	refresh()


## Places the note below [param hud] when it is docked under the field.
func follow(hud: Hud) -> void:
	_hud = hud
	hud.layout_changed.connect(refresh)
	refresh()


## True when a touch screen in the browser shows the game upright.
static func applies(visible_size: Vector2, touch_web: bool) -> bool:
	return touch_web and visible_size.y > visible_size.x


## True when the note applies to this screen and device.
func wanted() -> bool:
	if not is_node_ready():
		return false
	var touch_web := force_touch or (OS.has_feature("web") and DisplayServer.is_touchscreen_available())
	return applies(_fit.world_size, touch_web)


func refresh() -> void:
	if not is_node_ready():
		return
	var world: Vector2 = _fit.world_size
	_panel.visible = active and wanted()
	if not _panel.visible:
		return
	_panel.reset_size()
	var panel_size := _panel.get_combined_minimum_size()
	var scale: float = _fit.fit_scale(panel_size)
	_fit.apply(self, scale)
	_panel.size = panel_size
	var top := (_hud.dock_bottom() if _hud else Consts.GAME_HEIGHT) + MARGIN * scale
	# Only on the ground below the field and the HUD, never over the game.
	_panel.visible = top + panel_size.y * scale <= world.y
	_panel.position = Vector2((world.x / scale - panel_size.x) * 0.5, top / scale)


func is_shown() -> bool:
	return _panel.visible


## Screen rectangle of the note, in world pixels.
func panel_rect() -> Rect2:
	return Rect2(_panel.position * scale.x, _panel.size * scale.x)
