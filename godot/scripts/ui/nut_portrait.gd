class_name NutPortrait
extends Control
## Draws a complete nut (seed plus both shell halves) for menus.
##
## The three character SVGs share one canvas, so they are simply stacked; the
## seed is drawn a little smaller, exactly like the in-game player.

## Character id whose textures are shown.
@export var character_id := Characters.DEFAULT_ID:
	set(value):
		character_id = value
		_load_textures()
## 0 = closed shell, 1 = halves fully swung open to show the seed.
@export_range(0.0, 1.0) var open := 0.0:
	set(value):
		open = value
		queue_redraw()
## Gentle idle bobbing, handy on the title screen.
@export var bob := false
## Draws a dark silhouette instead of the artwork, for nuts not unlocked yet.
@export var locked := false:
	set(value):
		locked = value
		queue_redraw()

const SILHOUETTE := Color(0.03, 0.06, 0.1, 0.85)

var _seed: Texture2D
var _left: Texture2D
var _right: Texture2D
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_load_textures()


func _process(delta: float) -> void:
	if bob and is_visible_in_tree():
		_time += delta
		queue_redraw()


func _load_textures() -> void:
	_seed = Characters.texture(character_id, "seed")
	_left = Characters.texture(character_id, "shell-left")
	_right = Characters.texture(character_id, "shell-right")
	queue_redraw()


func _draw() -> void:
	if _seed == null or _left == null or _right == null:
		return
	var aspect := float(_left.get_width()) / float(_left.get_height())
	var height := minf(size.y, size.x / aspect)
	var draw_size := Vector2(height * aspect, height)
	var origin := (size - draw_size) * 0.5
	if bob:
		origin.y += sin(_time * 2.4) * height * 0.03

	var seed_size := draw_size * 0.85
	var tint := SILHOUETTE if locked else Color.WHITE
	draw_texture_rect(_seed, Rect2(origin + (draw_size - seed_size) * 0.5, seed_size), false, tint)

	var angle := deg_to_rad(open * 22.0)
	var pivot := origin + Vector2(draw_size.x * 0.5, draw_size.y)
	_draw_half(_left, origin, draw_size, pivot, -angle, tint)
	_draw_half(_right, origin, draw_size, pivot, angle, tint)


func _draw_half(
	texture: Texture2D, origin: Vector2, draw_size: Vector2, pivot: Vector2, angle: float, tint: Color
) -> void:
	draw_set_transform(pivot, angle, Vector2.ONE)
	draw_texture_rect(texture, Rect2(origin - pivot, draw_size), false, tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
