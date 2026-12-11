extends Node
## Fits the world and the UI to the screen (autoload `ScreenFit`).
##
## The world: the window shows the play field at the largest size that still
## shows all of its sky. Landscape screens show the full 700 px height and as
## much width as their shape gives (at least 800 px on an 8:7 window or
## wider). Upright and near-square screens show a narrower field, at most
## [constant BASE_WIDTH] px wide, so that the lawn below the sky takes at most
## [constant MAX_LAWN_SHARE] of the screen; on a phone held upright the field
## is down to [constant MIN_FIELD_WIDTH] px wide and everything on it is big.
## Phones held sideways cut the bottom of the lawn
## ([constant SMALL_SCREEN_HEIGHT]): the sky stays whole and everything gets
## bigger. The width a run is played on is reported with it (see `game.gd`).
##
## The UI: on small screens the HUD and the menus are drawn bigger, by up to
## [member ui_scale], so that one UI pixel is about [constant UI_TARGET_DP]
## density-independent pixels. Each layer uses as much of that as fits
## ([method fit_scale]).
##
## On a television ([member tv]) the UI also keeps clear of the screen edges,
## which some sets cut off (overscan).

signal changed

## Narrowest play field, on phones held upright.
const MIN_FIELD_WIDTH := Consts.MIN_FIELD_WIDTH
## Widest field on a screen that is narrower than the classic window.
const BASE_WIDTH := 600.0
## Most of an upright screen the lawn may take, counted from the grass tips
## ([constant GRASS_HEIGHT] above the ground line) down.
const MAX_LAWN_SHARE := 1.0 / 3.0
const GRASS_HEIGHT := 16.0
## Tallest world: below it the lawn would take more than its share.
const MAX_WORLD_HEIGHT := (Consts.GROUND_Y - GRASS_HEIGHT) / (1.0 - MAX_LAWN_SHARE)
## Visible world height on small screens in landscape: the whole sky and 60 px
## of lawn instead of 120.
const SMALL_SCREEN_HEIGHT := Consts.GROUND_Y + 60.0
## A screen whose short side is below this many density-independent pixels
## (CSS pixels on the web) is a phone.
const SMALL_SCREEN_DP := 600.0
## Wanted size of one UI pixel in density-independent pixels.
const UI_TARGET_DP := 0.85
const MAX_UI_SCALE := 1.6
## A layer is never drawn smaller than this, even if it does not fit.
const MIN_UI_SCALE := 0.6
## Room kept free around a fitted layer's content.
const FIT_MARGIN := 12.0
## Share of a TV screen kept clear of the UI on each side, as Android TV and
## Fire TV recommend: the picture's edges may be cut off (overscan).
const TV_SAFE_SHARE := 0.05

## Density-independent pixels per screen pixel; tests set it, 0 asks the screen.
var dp_override := 0.0
## Visible part of the world, in world pixels.
var world_size := Vector2(Consts.GAME_WIDTH, Consts.GAME_HEIGHT)
## How much bigger than a world pixel the UI may be drawn.
var ui_scale := 1.0
var small_screen := false
## True on a television (Android TV, Google TV, Fire TV): played with a remote
## or a gamepad, no touch screen. Start the game with `-- --tv` to try it
## elsewhere; tests set it and call [method refresh].
var tv := false
## World pixels along each screen edge that the UI keeps clear of (TVs only).
var safe_inset := Vector2.ZERO

var _refreshing := false


func _ready() -> void:
	tv = tv or detect_tv()
	get_tree().root.size_changed.connect(refresh)
	refresh()


## Asks Android whether it runs on a TV: Android TV and Google TV have the
## leanback feature, Fire TV its own. Every Android device reports a touch
## screen to Godot, so that cannot tell.
static func detect_tv() -> bool:
	if "--tv" in OS.get_cmdline_user_args():
		return true
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return false
	var activity = Engine.get_singleton("AndroidRuntime").getActivity()
	if activity == null:
		return false
	var packages = activity.getPackageManager()
	if packages == null:
		return false
	for feature in ["android.software.leanback", "amazon.hardware.fire_tv"]:
		if packages.hasSystemFeature(feature):
			return true
	return false


## Density-independent pixels per physical pixel of the screen.
static func dp_per_pixel() -> float:
	var scale := DisplayServer.screen_get_scale()
	var result := 1.0 / scale if scale > 0.0 else 1.0
	if scale <= 1.0 and (OS.has_feature("windows") or OS.has_feature("linuxbsd")):
		# Windows and X11 report the scale as a DPI instead.
		var dpi := DisplayServer.screen_get_dpi()
		if dpi > 0:
			result = 96.0 / dpi
	return clampf(result, 0.2, 2.0)


static func is_small(pixels: Vector2, dp: float) -> bool:
	return minf(pixels.x, pixels.y) * dp < SMALL_SCREEN_DP


## The base size the window stretches: its shape decides which side grows.
## Upright screens get a base as narrow as needed to keep the world at most
## [constant MAX_WORLD_HEIGHT] tall.
static func world_base(pixels: Vector2, dp: float) -> Vector2:
	var height := SMALL_SCREEN_HEIGHT if is_small(pixels, dp) else Consts.GAME_HEIGHT
	var aspect := pixels.x / maxf(pixels.y, 1.0)
	return Vector2(clampf(MAX_WORLD_HEIGHT * aspect, MIN_FIELD_WIDTH, BASE_WIDTH), height)


## Visible world size for a window of [param pixels] screen pixels.
static func world_size_for(pixels: Vector2, dp: float) -> Vector2:
	var base := world_base(pixels, dp)
	var aspect := pixels.x / maxf(pixels.y, 1.0)
	if aspect >= base.x / base.y:
		return Vector2(base.y * aspect, base.y)
	return Vector2(base.x, base.x / aspect)


## The largest wanted UI scale for a window of [param pixels] screen pixels.
static func ui_scale_for(pixels: Vector2, dp: float) -> float:
	var world := world_size_for(pixels, dp)
	var dp_per_world_pixel := pixels.y / world.y * dp
	return clampf(UI_TARGET_DP / dp_per_world_pixel, 1.0, MAX_UI_SCALE)


func refresh() -> void:
	if _refreshing:
		return
	_refreshing = true
	var window := get_tree().root
	var pixels := Vector2(window.size)
	if pixels.x > 0.0 and pixels.y > 0.0:
		var dp := dp_override if dp_override > 0.0 else dp_per_pixel()
		small_screen = is_small(pixels, dp)
		var base := Vector2i(world_base(pixels, dp).round())
		if window.content_scale_size != base:
			window.content_scale_size = base
		world_size = window.get_visible_rect().size
		ui_scale = ui_scale_for(pixels, dp)
		safe_inset = world_size * TV_SAFE_SHARE if tv else Vector2.ZERO
	_refreshing = false
	changed.emit()


## Scale for a UI layer whose content needs [param content] UI pixels: up to
## [member ui_scale], as far as it fits [param room] world pixels.
func fit_scale(content: Vector2, room: Vector2 = Vector2.ZERO) -> float:
	if room == Vector2.ZERO:
		room = safe_size()
	var free := room - Vector2.ONE * FIT_MARGIN * 2.0
	var fit := minf(free.x / maxf(content.x, 1.0), free.y / maxf(content.y, 1.0))
	return clampf(minf(ui_scale, fit), MIN_UI_SCALE, maxf(ui_scale, MIN_UI_SCALE))


## The part of the world the UI may use: all of it, or on a TV all but the
## edges ([member safe_inset]).
func safe_size() -> Vector2:
	return world_size - safe_inset * 2.0


## Draws [param layer] at [param scale] and sizes its full-screen controls to
## the visible area in the layer's own (scaled) pixels.
func apply(layer: CanvasLayer, scale: float) -> void:
	layer.scale = Vector2(scale, scale)
	var size := world_size / scale
	for child in layer.get_children():
		var control := child as Control
		if control and control.get_meta(&"fill_screen", true):
			control.set_anchors_preset(Control.PRESET_TOP_LEFT)
			control.position = Vector2.ZERO
			control.size = size
