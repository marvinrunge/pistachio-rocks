extends Node2D
## A single falling element: rock, meteor, water drop or snowflake.
##
## `position` is the top-left corner of the element's square hitbox, matching the
## coordinates used by the original canvas renderer. Everything is drawn around
## the hitbox centre.

enum Kind { ROCK, WATER, SNOW, METEOR }

const OUTLINE := Color8(40, 36, 34)

var kind: Kind = Kind.ROCK
var size := Consts.MIN_ELEMENT_SIZE
var speed := Consts.MIN_ELEMENT_SPEED
var damage := 0
var tint := Color.TRANSPARENT
var spin := 0.0

var _angular_velocity := 0.0
var _shape := PackedVector2Array()
var _time := 0.0


func setup(
	element_kind: int, element_size: float, element_speed: float, element_damage: int, element_tint: Color
) -> void:
	kind = element_kind
	size = element_size
	speed = element_speed
	damage = element_damage
	tint = element_tint
	spin = randf() * TAU
	_angular_velocity = randf_range(-1.6, 1.6) if kind == Kind.ROCK else randf_range(-0.8, 0.8)
	if kind == Kind.ROCK:
		_shape = _make_rock_shape()
	queue_redraw()


func advance(delta: float) -> void:
	position.y += speed * delta
	_time += delta
	if kind == Kind.ROCK or kind == Kind.SNOW or kind == Kind.METEOR:
		spin += _angular_velocity * delta
		queue_redraw()


## Collision rectangle. Water drops are drawn taller than wide, so their hitbox
## is nudged down to line up with the visible drop.
func hitbox() -> Rect2:
	var offset := size * 0.5 if kind == Kind.WATER else 0.0
	return Rect2(position.x, position.y + offset, size, size)


func is_hazard() -> bool:
	return kind == Kind.ROCK or kind == Kind.METEOR


## Y coordinate at which the element touches the ground.
func ground_contact_y() -> float:
	return position.y + size


func _draw() -> void:
	match kind:
		Kind.SNOW:
			_draw_snow()
		Kind.WATER:
			_draw_water()
		Kind.METEOR:
			_draw_meteor()
		_:
			_draw_rock()


## An irregular, slightly squashed boulder outline around the origin.
func _make_rock_shape() -> PackedVector2Array:
	var points := PackedVector2Array()
	var corners := randi_range(7, 10)
	var squash := randf_range(0.8, 1.0)
	for i in corners:
		var angle := TAU * (i + randf_range(-0.25, 0.25)) / corners
		var radius := size * 0.5 * randf_range(0.82, 1.05)
		points.append(Vector2(cos(angle) * radius, sin(angle) * radius * squash))
	return points


func _draw_rock() -> void:
	var color: Color = tint if tint.a > 0.0 else Color8(110, 110, 110)
	draw_set_transform(Vector2(size, size) * 0.5, spin, Vector2.ONE)
	# The light stays at the upper left while the rock tumbles, so it is
	# expressed in the rock's own, rotated frame.
	var light := Vector2(-1, -1).normalized().rotated(-spin)
	draw_colored_polygon(_shape, color.darkened(0.32))
	var shifted := PackedVector2Array()
	for point in _shape:
		shifted.append(point + light * size * 0.14)
	for lit in Geometry2D.intersect_polygons(_shape, shifted):
		draw_colored_polygon(lit, color)
	var facet := PackedVector2Array()
	for point in _shape:
		facet.append(point * 0.42 + light * size * 0.16)
	draw_colored_polygon(facet, Color(color.lightened(0.3), 0.7))
	draw_polyline(_shape + PackedVector2Array([_shape[0]]), OUTLINE, maxf(1.5, size * 0.065), true)
	if size > 26.0:
		# Big boulders get a crack.
		var start := _shape[0] * 0.75
		draw_polyline(
			PackedVector2Array([start, start * 0.45 + Vector2(0, size * 0.06), Vector2(size * 0.04, size * 0.1)]),
			Color(OUTLINE, 0.75), 1.4, true
		)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_water() -> void:
	var width := size
	var height := size * 1.5
	var tip := Vector2(width * 0.5, 0.0)
	var bottom := Vector2(width * 0.5, height)
	var points := PackedVector2Array()
	# Same two bezier curves as the web drop.
	for i in 13:
		points.append(_cubic(tip, Vector2(width, height * 0.4), Vector2(width, height * 0.8), bottom, i / 12.0))
	for i in range(1, 12):
		points.append(_cubic(bottom, Vector2(0.0, height * 0.8), Vector2(0.0, height * 0.4), tip, i / 12.0))
	draw_circle(Vector2(width * 0.5, height * 0.65), width * 0.75, Color(0.23, 0.51, 0.96, 0.15))
	draw_colored_polygon(points, Color(0.23, 0.51, 0.96, 0.85))
	draw_polyline(points + PackedVector2Array([points[0]]), Color8(173, 216, 230), 2.0, true)
	draw_circle(Vector2(width * 0.36, height * 0.6), width * 0.13, Color(1, 1, 1, 0.75))


func _cubic(a: Vector2, b: Vector2, c: Vector2, d: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return a * u * u * u + b * 3.0 * u * u * t + c * 3.0 * u * t * t + d * t * t * t


func _draw_snow() -> void:
	var center := Vector2(size, size) * 0.5
	var half := size * 0.5
	draw_circle(center, half * 0.9, Color(1, 1, 1, 0.18))
	var width := maxf(1.5, size * 0.12)
	for i in 6:
		var angle := spin + TAU * i / 6.0
		var direction := Vector2(cos(angle), sin(angle))
		draw_line(center, center + direction * half, Color.WHITE, width, true)
		var branch := center + direction * half * 0.55
		for side in [-1.0, 1.0]:
			draw_line(branch, branch + direction.rotated(side * 0.8) * half * 0.3, Color.WHITE, width * 0.75, true)
	draw_circle(center, width, Color(0.88, 0.95, 1.0))


func _draw_meteor() -> void:
	var center := Vector2(size, size) * 0.5
	var radius := size * 0.5
	var flicker := 1.0 + 0.08 * sin(_time * 30.0 + spin * 10.0)
	# Tapered trail first, so the head draws on top of it.
	var trail := size * 2.8 * flicker
	draw_polygon(
		PackedVector2Array([
			center + Vector2(-radius * 0.95, 0), center + Vector2(radius * 0.95, 0),
			center + Vector2(radius * 0.15, -trail), center + Vector2(-radius * 0.15, -trail),
		]),
		PackedColorArray([
			Color(0.98, 0.55, 0.12, 0.85), Color(0.98, 0.55, 0.12, 0.85),
			Color(0.94, 0.27, 0.27, 0.0), Color(0.94, 0.27, 0.27, 0.0),
		])
	)
	draw_polygon(
		PackedVector2Array([
			center + Vector2(-radius * 0.5, 0), center + Vector2(radius * 0.5, 0),
			center + Vector2(0, -trail * 0.6),
		]),
		PackedColorArray([Color(1, 0.94, 0.55, 0.9), Color(1, 0.94, 0.55, 0.9), Color(1, 0.94, 0.55, 0.0)])
	)
	draw_circle(center, radius * 1.5 * flicker, Color(0.98, 0.45, 0.09, 0.18))
	draw_circle(center, radius, Color8(234, 88, 12))
	draw_circle(center + Vector2(-radius, -radius) * 0.12, radius * 0.72, Color8(249, 115, 22))
	draw_circle(center + Vector2(-radius, -radius) * 0.18, radius * 0.42, Color8(254, 240, 138))
	draw_circle(center + Vector2(-radius, -radius) * 0.22, radius * 0.16, Color.WHITE)
