extends Node2D
## Sky, sun or moon, distant hills and clouds.
##
## Colours follow the season and the currently running weather event. The
## ground itself is drawn by `ground.gd`.

const ParticleField := preload("res://scripts/particle_field.gd")

const CLOUD_SPACING := 250.0
const STAR_COUNT := 60

var season := "spring"
var current_event := ""
var wind_direction := 0
var time_in_month := 0.0
var game_width := Consts.GAME_WIDTH

var _clouds: Array[Dictionary] = []
var _hills: Array[PackedVector2Array] = []
var _stars: Array[Vector3] = []
var _time := 0.0


func _ready() -> void:
	regenerate(Consts.GAME_WIDTH)


func regenerate(width: float) -> void:
	game_width = width
	_clouds.clear()
	var count: int = maxi(3, int(width / CLOUD_SPACING))
	for i in count:
		_clouds.append(_make_cloud(randf() * width, false))
	_build_hills()
	_stars.clear()
	for i in STAR_COUNT:
		_stars.append(Vector3(randf() * width, randf() * Consts.GROUND_Y * 0.7, randf() * TAU))
	queue_redraw()


## Adds the dense, fast cloud cover used by storms and thunderstorms.
func add_storm_clouds(count: int) -> void:
	clear_storm_clouds()
	for i in count:
		_clouds.append(_make_cloud(randf() * game_width, true))


func clear_storm_clouds() -> void:
	_clouds = _clouds.filter(func(cloud): return not cloud["storm"])


func update_clouds(delta: float) -> void:
	_time += delta
	if _hills.is_empty() or not is_equal_approx(_hills[0][_hills[0].size() - 2].x, game_width):
		_build_hills()
	for cloud in _clouds:
		var speed: float = cloud["speed"]
		if current_event == "storm" and wind_direction != 0:
			speed *= 2.5 if cloud["storm"] else 1.5
			cloud["position"].x += speed * delta * wind_direction
		else:
			cloud["position"].x -= speed * delta
		if cloud["position"].x < -cloud["size"].x:
			cloud["position"].x = game_width
		elif cloud["position"].x > game_width:
			cloud["position"].x = -cloud["size"].x
	queue_redraw()


func _make_cloud(x: float, storm: bool) -> Dictionary:
	var size := Vector2(80.0 + randf() * 70.0, 25.0 + randf() * 15.0)
	var cloud := {
		"position": Vector2(x, 40.0 + randf() * 100.0),
		"size": size,
		"speed": 8.0 + randf() * 12.0,
		"storm": storm,
	}
	if storm:
		cloud["position"] = Vector2(x, 50.0 + randf() * 120.0)
		cloud["size"] = Vector2(110.0 + randf() * 90.0, 34.0 + randf() * 20.0)
		cloud["speed"] = 40.0 + randf() * 40.0
	cloud["shape"] = _cloud_shape(cloud["size"])
	return cloud


## One merged outline for a cloud: puffs are unioned into a single polygon so
## translucent clouds have no darker seams where the circles overlap.
func _cloud_shape(size: Vector2) -> PackedVector2Array:
	var puffs := 3 + randi() % 3
	var shape := _ellipse(Vector2(size.x * 0.5, size.y * 0.72), Vector2(size.x * 0.48, size.y * 0.3), 20)
	for i in puffs:
		var t := (i + 0.5) / puffs
		var radius := size.y * (0.45 + 0.35 * sin(t * PI)) * randf_range(0.85, 1.1)
		var center := Vector2(size.x * (0.12 + 0.76 * t), size.y * 0.72 - radius * 0.55)
		var merged := Geometry2D.merge_polygons(shape, _ellipse(center, Vector2(radius, radius), 18))
		# The union may come back as an outline plus holes; keep the outline.
		var best_area := 0.0
		for polygon in merged:
			var area := absf(_area(polygon))
			if area > best_area:
				best_area = area
				shape = polygon
	return shape


func _area(polygon: PackedVector2Array) -> float:
	var total := 0.0
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		total += a.x * b.y - b.x * a.y
	return total * 0.5


func _ellipse(center: Vector2, radius: Vector2, segments: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in segments:
		var angle := TAU * i / segments
		points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	return points


func _build_hills() -> void:
	_hills.clear()
	for layer in 2:
		var points := PackedVector2Array()
		var base := Consts.GROUND_Y - (70.0 if layer == 0 else 34.0)
		var amplitude := 34.0 if layer == 0 else 20.0
		var phase := randf() * TAU
		var steps := int(game_width / 16.0) + 1
		for i in steps + 1:
			var x := game_width * i / steps
			var y := base - amplitude * (0.55 * sin(x / 190.0 + phase) + 0.3 * sin(x / 83.0 + phase * 2.0) + 0.15 * sin(x / 37.0))
			points.append(Vector2(x, y))
		points.append(Vector2(game_width, Consts.GROUND_Y + 2.0))
		points.append(Vector2(0.0, Consts.GROUND_Y + 2.0))
		_hills.append(points)


func _draw() -> void:
	_draw_sky()
	_draw_celestial()
	_draw_hills()
	_draw_clouds()
	if current_event == "blizzard":
		_draw_fog()


func _draw_sky() -> void:
	var colors := _sky_colors()
	draw_polygon(
		PackedVector2Array([
			Vector2(0, 0), Vector2(game_width, 0),
			Vector2(game_width, Consts.GROUND_Y), Vector2(0, Consts.GROUND_Y),
		]),
		PackedColorArray([colors[0], colors[0], colors[1], colors[1]])
	)


func _sky_colors() -> Array[Color]:
	match current_event:
		"thunderstorm":
			return [Color8(30, 41, 59), Color8(71, 85, 105)]
		"storm":
			return [Color8(51, 65, 85), Color8(100, 116, 139)]
		"blizzard":
			return [Color8(148, 163, 184), Color8(226, 232, 240)]
		"meteorShower":
			return [Color8(30, 27, 75), Color8(88, 28, 135)]
	match season:
		"summer":
			return [Color8(56, 189, 248), Color8(186, 230, 253)]
		"autumn":
			return [Color8(251, 146, 60), Color8(254, 215, 170)]
		"winter":
			return [Color8(148, 163, 184), Color8(241, 245, 249)]
		_:
			return [Color8(96, 165, 250), Color8(191, 219, 254)]


func _draw_celestial() -> void:
	if current_event == "meteorShower":
		for star in _stars:
			var twinkle := 0.45 + 0.4 * sin(_time * 3.0 + star.z)
			ParticleField.draw_dot(self, Vector2(star.x, star.y), Vector2.ONE * (1.2 + 0.6 * twinkle), Color(1, 1, 1, twinkle))
		var moon := Vector2(game_width * 0.8, 92.0)
		draw_circle(moon, 46.0, Color(1, 1, 0.9, 0.08))
		draw_circle(moon, 28.0, Color8(254, 249, 195))
		draw_circle(moon + Vector2(9, -6), 24.0, Color8(30, 27, 75).lerp(Color8(88, 28, 135), 0.15))
		return
	if current_event in ["storm", "thunderstorm", "blizzard"]:
		return
	var sun := Vector2(game_width * 0.82, 86.0)
	var color := Color8(253, 224, 71)
	match season:
		"summer":
			color = Color8(255, 236, 110)
		"autumn":
			sun.y = 120.0
			color = Color8(253, 186, 116)
		"winter":
			color = Color8(255, 251, 235)
	var pulse := 1.0 + 0.04 * sin(_time * 1.5)
	draw_circle(sun, 70.0 * pulse, Color(color, 0.1))
	draw_circle(sun, 50.0 * pulse, Color(color, 0.18))
	draw_circle(sun, 34.0, color)
	draw_circle(sun + Vector2(-9, -9), 14.0, Color(1, 1, 1, 0.35))


func _draw_hills() -> void:
	var colors := _hill_colors()
	for i in _hills.size():
		draw_colored_polygon(_hills[i], colors[i])


func _hill_colors() -> Array[Color]:
	var far := Color8(134, 199, 160)
	var near := Color8(86, 176, 104)
	match season:
		"summer":
			far = Color8(126, 186, 120)
			near = Color8(72, 146, 64)
		"autumn":
			far = Color8(222, 164, 108)
			near = Color8(196, 116, 52)
		"winter":
			far = Color8(203, 213, 225)
			near = Color8(226, 232, 240)
	match current_event:
		"thunderstorm":
			far = far.darkened(0.55)
			near = near.darkened(0.5)
		"storm":
			far = far.darkened(0.35)
			near = near.darkened(0.3)
		"meteorShower":
			far = Color8(67, 42, 110)
			near = Color8(44, 30, 80)
		"blizzard":
			far = Color8(203, 213, 225)
			near = Color8(226, 232, 240)
	# Distant layers fade into the sky.
	var sky := _sky_colors()[1]
	return [far.lerp(sky, 0.35), near.lerp(sky, 0.12)]


func _draw_clouds() -> void:
	for cloud in _clouds:
		var color := Color(1, 1, 1, 0.92)
		var shade := Color(0.84, 0.89, 0.95, 0.92)
		if cloud["storm"]:
			color = Color(0.36, 0.39, 0.47, 0.95)
			shade = Color(0.24, 0.27, 0.33, 0.95)
		elif current_event in ["storm", "thunderstorm"]:
			color = Color(0.7, 0.74, 0.8, 0.9)
			shade = Color(0.55, 0.6, 0.67, 0.9)
		var origin: Vector2 = cloud["position"]
		var shape: PackedVector2Array = cloud["shape"]
		draw_set_transform(origin + Vector2(0, 3))
		draw_colored_polygon(shape, shade)
		draw_set_transform(origin)
		draw_colored_polygon(shape, color)
		draw_set_transform(Vector2.ZERO)


func _draw_fog() -> void:
	var top := Consts.GROUND_Y - 150.0
	var clear := Color(1, 1, 1, 0.0)
	var thick := Color(1, 1, 1, 0.55)
	draw_polygon(
		PackedVector2Array([
			Vector2(0, top), Vector2(game_width, top),
			Vector2(game_width, Consts.GROUND_Y), Vector2(0, Consts.GROUND_Y),
		]),
		PackedColorArray([clear, clear, thick, thick])
	)
