extends Node2D
## The ground in two layers, both ported from `game/drawing.ts`.
##
## `layer = BASE` draws the soil gradient, snow cover and blizzard drifts behind
## the player. `layer = DECOR` draws grass blades, spring flowers and autumn
## leaves in front of the player, so the nut stands *in* the meadow.
##
## The decoration has thousands of blades, so it is baked into one ArrayMesh
## whenever the season, event or width changes, instead of every frame.

enum Layer { BASE, DECOR }

const FLOWER_COLORS := [
	Color8(248, 113, 113), Color8(251, 191, 36), Color8(167, 139, 250),
	Color8(244, 114, 182), Color8(96, 165, 250), Color8(255, 255, 255),
]
const LEAF_COLORS := [Color8(217, 119, 6), Color8(245, 158, 11), Color8(180, 83, 9)]
## Grass blades per pixel of width (the web build uses 6; 3 looks the same at
## this size and halves the vertex count).
const GRASS_DENSITY := 3.0

@export var layer := Layer.BASE

var season := "spring"
var current_event := ""
var time_in_month := 0.0
var game_width := Consts.GAME_WIDTH

var _baked_key := ""
var _mesh: ArrayMesh


func _process(_delta: float) -> void:
	var key := "%s|%s|%d|%d" % [season, current_event, int(game_width), int(_bottom())]
	if key != _baked_key:
		_baked_key = key
		if layer == Layer.DECOR:
			_bake_decor()
		queue_redraw()
	elif layer == Layer.BASE and current_event == "blizzard":
		queue_redraw()


## Bottom edge of the visible area: on tall (portrait) screens the viewport
## grows below the 700 px design height and the soil must reach it.
func _bottom() -> float:
	return maxf(Consts.GAME_HEIGHT, get_viewport_rect().size.y + 40.0)


func _draw() -> void:
	if layer == Layer.DECOR:
		if _mesh:
			draw_mesh(_mesh, null)
		return
	_draw_base()


func _ground_colors() -> Array[Color]:
	var from := Color8(34, 197, 94)
	var to := Color8(22, 101, 52)
	if season == "summer" or current_event == "meteorShower":
		from = Color8(42, 116, 37)
		to = Color8(68, 161, 45)
	elif season == "autumn":
		from = Color8(249, 115, 22)
		to = Color8(180, 83, 9)
	if current_event == "thunderstorm":
		from = from.darkened(0.4)
		to = to.darkened(0.4)
	return [from, to]


func _draw_base() -> void:
	var bottom := _bottom()
	var colors := _ground_colors()
	var top := Consts.GROUND_Y
	var deep := colors[1].darkened(0.35)
	draw_polygon(
		PackedVector2Array([
			Vector2(0, top), Vector2(game_width, top), Vector2(game_width, Consts.GAME_HEIGHT),
			Vector2(0, Consts.GAME_HEIGHT),
		]),
		PackedColorArray([colors[0], colors[0], colors[1], colors[1]])
	)
	if bottom > Consts.GAME_HEIGHT:
		draw_polygon(
			PackedVector2Array([
				Vector2(0, Consts.GAME_HEIGHT), Vector2(game_width, Consts.GAME_HEIGHT),
				Vector2(game_width, bottom), Vector2(0, bottom),
			]),
			PackedColorArray([colors[1], colors[1], deep, deep])
		)
	# A darker rim gives the horizon line some weight.
	draw_rect(Rect2(0, top, game_width, 3.0), Color(0, 0, 0, 0.12), true)

	if season == "winter":
		draw_rect(Rect2(0, top, game_width, bottom - top), Color(1, 1, 1, 0.95), true)
		draw_polygon(
			PackedVector2Array([Vector2(0, top), Vector2(game_width, top), Vector2(game_width, top + 15), Vector2(0, top + 15)]),
			PackedColorArray([Color(0.59, 0.59, 0.78, 0.25), Color(0.59, 0.59, 0.78, 0.25), Color(0.59, 0.59, 0.78, 0), Color(0.59, 0.59, 0.78, 0)])
		)
		_draw_ellipse(Vector2(game_width * 0.25, top + Consts.GROUND_HEIGHT * 0.8), Vector2(50, 10), Color(0.68, 0.85, 0.9, 0.25))
		_draw_ellipse(Vector2(game_width * 0.75, top + Consts.GROUND_HEIGHT * 0.85), Vector2(75, 12), Color(0.68, 0.85, 0.9, 0.25))

	if current_event == "blizzard":
		# Snow slowly piles up over the course of the month, in soft drifts.
		var height := clampf(time_in_month / Consts.MONTH_DURATION, 0.0, 1.0) * 40.0
		if height > 1.0:
			var drift := PackedVector2Array()
			var segments := 50
			for i in segments + 1:
				var x := game_width * i / segments
				# The ripple scales with the drift so it never dips below the ground line.
				var ripple := sin(i / 7.0 + 1.0) * 0.125 + sin(i / 2.5) * 0.075
				drift.append(Vector2(x, top - height * (1.0 - ripple)))
			drift.append(Vector2(game_width, top))
			drift.append(Vector2(0, top))
			draw_colored_polygon(drift, Color.WHITE)

	if current_event == "storm":
		draw_rect(Rect2(0, top, game_width, bottom - top), Color(0.28, 0.33, 0.41, 0.4), true)


func _draw_ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 24:
		var angle := TAU * i / 24.0
		points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	draw_colored_polygon(points, color)


## Deterministic pseudo random numbers, as in the web build, so the meadow
## looks the same every time a season comes around.
func _rand(seed_value: float) -> float:
	var x := sin(seed_value) * 10000.0
	return x - floorf(x)


func _bake_decor() -> void:
	var items: Array = []  # [y, callable]
	var verts := PackedVector2Array()
	var colors := PackedColorArray()
	var top := Consts.GROUND_Y

	if season != "winter":
		var base_hue := 142.0
		if season == "summer" or current_event == "meteorShower":
			base_hue = 110.0
		if season == "autumn":
			base_hue = 30.0
		var darken := 0.6 if current_event == "thunderstorm" else 1.0
		var count := int(game_width * GRASS_DENSITY)
		for i in count:
			var s := (i + 1) * 1234.567
			var x := _rand(s) * game_width
			var y := top + _rand(s + 1.0) * Consts.GROUND_HEIGHT
			var height := _rand(s + 2.0) * 15.0 + 10.0
			var width := _rand(s + 3.0) * 1.2 + 0.8
			var tilt := (_rand(s + 4.0) - 0.5) * 10.0
			var hue := (base_hue + _rand(s + 5.0) * 30.0 - 15.0) / 360.0
			var color := Color.from_hsv(
				fposmod(hue, 1.0), 0.45 + _rand(s + 6.0) * 0.35, (0.35 + _rand(s + 7.0) * 0.4) * darken
			)
			items.append([y, 0, x, height, width, tilt, color])

	if season == "spring":
		var flower_count := int(game_width / 6.0)
		for i in flower_count:
			var s := (i + 1) * 987.654
			var x := _rand(s) * game_width
			var base_y := top + _rand(s + 1.0) * Consts.GROUND_HEIGHT
			var size := _rand(s + 2.0) * 8.0 + 6.0
			var color: Color = FLOWER_COLORS[int(_rand(s + 3.0) * FLOWER_COLORS.size())]
			var stalk := _rand(s + 4.0) * 15.0 + 10.0
			var tilt := (_rand(s + 5.0) - 0.5) * 8.0
			items.append([base_y, 1, x, stalk, size, tilt, color])

	if season == "autumn":
		for i in 20:
			var s := (i + 1) * 4321.123
			var y := top + _rand(s + 1.0) * Consts.GROUND_HEIGHT
			var color: Color = LEAF_COLORS[i % LEAF_COLORS.size()]
			items.append([y, 2, _rand(s) * game_width, _rand(s + 2.0) * 10.0 + 8.0, _rand(s + 3.0) * TAU, 0.0, color])

	# Painter's algorithm: things further down the screen are closer.
	items.sort_custom(func(a, b): return a[0] < b[0])
	for item in items:
		match item[1]:
			0:
				_add_blade(verts, colors, item[2], item[0], item[3], item[4], item[5], item[6])
			1:
				_add_flower(verts, colors, item[2], item[0], item[3], item[4], item[5], item[6])
			2:
				_add_leaf(verts, colors, Vector2(item[2], item[0]), item[3], item[4], item[6])

	_mesh = null
	if verts.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _add_triangle(verts: PackedVector2Array, colors: PackedColorArray, a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color) -> void:
	verts.append_array([a, b, c])
	colors.append_array([ca, cb, cc])


## A curved, pointed blade from (x, y) up to its tip, darker at the root.
func _add_blade(verts: PackedVector2Array, colors: PackedColorArray, x: float, y: float, height: float, width: float, tilt: float, color: Color) -> void:
	var root := color.darkened(0.3)
	var tip := Vector2(x + tilt, y - height)
	var mid_left := Vector2(x - width * 0.35 + tilt * 0.3, y - height * 0.5)
	var mid_right := Vector2(x + width * 0.45 + tilt * 0.35, y - height * 0.5)
	var left := Vector2(x - width * 0.5, y)
	var right := Vector2(x + width * 0.5, y)
	_add_triangle(verts, colors, left, right, mid_right, root, root, color)
	_add_triangle(verts, colors, left, mid_right, mid_left, root, color, color)
	_add_triangle(verts, colors, mid_left, mid_right, tip, color, color, color.lightened(0.15))


func _add_flower(verts: PackedVector2Array, colors: PackedColorArray, x: float, base_y: float, stalk: float, size: float, tilt: float, color: Color) -> void:
	var head := Vector2(x + tilt, base_y - stalk)
	var stem := Color8(6, 78, 59)
	# Stalk as a thin quad.
	_add_triangle(verts, colors, Vector2(x - 0.75, base_y), Vector2(x + 0.75, base_y), head + Vector2(0.75, 0), stem, stem, stem)
	_add_triangle(verts, colors, Vector2(x - 0.75, base_y), head + Vector2(0.75, 0), head - Vector2(0.75, 0), stem, stem, stem)
	# Five petals around a dark centre.
	var petal := size * 0.3
	for i in 5:
		var angle := TAU * i / 5.0 + tilt
		_add_disc(verts, colors, head + Vector2(cos(angle), sin(angle)) * size * 0.28, petal, color, 7)
	_add_disc(verts, colors, head, size * 0.2, Color8(120, 53, 15), 8)


func _add_leaf(verts: PackedVector2Array, colors: PackedColorArray, center: Vector2, size: float, rotation_: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 10:
		var angle := TAU * i / 10.0
		points.append(center + Vector2(cos(angle) * size * 0.5, sin(angle) * size * 0.3).rotated(rotation_))
	var faded := Color(color, 0.85)
	for i in points.size():
		_add_triangle(verts, colors, center, points[i], points[(i + 1) % points.size()], faded, faded, faded)


func _add_disc(verts: PackedVector2Array, colors: PackedColorArray, center: Vector2, radius: float, color: Color, segments: int) -> void:
	for i in segments:
		var a := TAU * i / segments
		var b := TAU * (i + 1) / segments
		_add_triangle(
			verts, colors, center,
			center + Vector2(cos(a), sin(a)) * radius, center + Vector2(cos(b), sin(b)) * radius,
			color, color, color
		)
