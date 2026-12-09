class_name AchievementBadge
extends Control
## One in-run achievement as a small round badge: its icon, a ring that fills
## up towards the next level and, once it has been reached, the level in a
## bubble at the bottom right (the same level the unlock toast names).

const SIZE := 56.0
const RADIUS := 25.0
const RING_WIDTH := 5.0
const ICON_SIZE := 26.0
const BUBBLE_RADIUS := 10.0
const FONT_SIZE := 13
const GOLD := Color8(250, 204, 21)
const DISC := Color(0.06, 0.09, 0.16, 0.75)
const TRACK := Color(1, 1, 1, 0.16)
const INK := Color8(42, 26, 12)
## Seconds the full ring glows after a level is reached.
const CELEBRATION := 0.9

var id := ""
var _icon: Texture2D
var _target := 0.0
var _shown := 0.0
var _level := 1
var _glow := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	pivot_offset = Vector2(SIZE, SIZE) * 0.5


func setup(entry: Dictionary) -> void:
	id = entry["id"]
	name = "Badge_%s" % id
	_icon = Ui.icon(entry["icon"])
	_level = entry["level"]
	set_progress(entry["progress"], entry["target"], entry["level"])
	_shown = _target


## Ring share of the way to the next level, from 0 to 1.
func ratio() -> float:
	return _target


## Times the achievement has been completed this run.
func reached() -> int:
	return _level - 1


func set_progress(progress: int, target: int, new_level: int) -> void:
	var ratio_now := clampf(float(progress) / maxf(1.0, float(target)), 0.0, 1.0)
	if new_level > _level:
		_celebrate()
	_level = new_level
	if ratio_now < _shown:
		# A new level starts the ring from scratch instead of draining it.
		_shown = ratio_now
	if not is_equal_approx(ratio_now, _target):
		_target = ratio_now
		queue_redraw()


func _celebrate() -> void:
	_glow = CELEBRATION
	scale = Vector2.ONE * 1.3
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	queue_redraw()


func _process(delta: float) -> void:
	var redraw := false
	if not is_equal_approx(_shown, _target):
		_shown = move_toward(_shown, _target, delta * 2.0)
		redraw = true
	if _glow > 0.0:
		_glow = maxf(0.0, _glow - delta)
		redraw = true
	if redraw:
		queue_redraw()


func _draw() -> void:
	var center := Vector2(RADIUS + 1.0, RADIUS + 1.0)
	var ring_radius := RADIUS - RING_WIDTH * 0.5
	var glow := _glow / CELEBRATION
	if glow > 0.0:
		draw_circle(center, RADIUS + 4.0 * glow, Color(GOLD, 0.35 * glow))
	draw_circle(center, RADIUS, DISC)
	draw_arc(center, ring_radius, 0.0, TAU, 48, TRACK, RING_WIDTH, true)
	var sweep := 1.0 if glow > 0.0 else _shown
	if sweep > 0.0:
		var points := maxi(4, ceili(48.0 * sweep))
		draw_arc(center, ring_radius, -PI * 0.5, -PI * 0.5 + TAU * sweep, points, GOLD.lerp(Color.WHITE, 0.5 * glow), RING_WIDTH, true)
	if _icon:
		var icon_size := Vector2(ICON_SIZE, ICON_SIZE)
		draw_texture_rect(_icon, Rect2(center - icon_size * 0.5, icon_size), false)
	if reached() > 0:
		draw_bubble(self, center + Vector2(RADIUS, RADIUS) * 0.72, str(reached()), GOLD)


## Draws a small round label on [param canvas], widened into a pill for
## longer text. Shared with the season gauge.
static func draw_bubble(canvas: Control, at: Vector2, text: String, fill: Color) -> void:
	var font := canvas.get_theme_font("font", "Label")
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	var half := maxf(0.0, text_size.x * 0.5 + 4.0 - BUBBLE_RADIUS)
	for layer in [[BUBBLE_RADIUS + 1.5, Color(INK, 0.85)], [BUBBLE_RADIUS, fill]]:
		var radius: float = layer[0]
		var color: Color = layer[1]
		canvas.draw_circle(at - Vector2(half, 0), radius, color)
		canvas.draw_circle(at + Vector2(half, 0), radius, color)
		if half > 0.0:
			canvas.draw_rect(Rect2(at - Vector2(half, radius), Vector2(half * 2.0, radius * 2.0)), color)
	var baseline := at.y + (font.get_ascent(FONT_SIZE) - font.get_descent(FONT_SIZE)) * 0.5
	canvas.draw_string(font, Vector2(at.x - text_size.x * 0.5, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, INK)
