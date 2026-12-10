extends Node2D
## Lightweight particle system.
##
## Bursts, leaves and wind streaks are plain dictionaries updated here. They are
## drawn as quads cut from one small white texture, which the renderer batches
## into a few draw calls however many there are. Circles and polygons would each
## cost a draw call and a fresh vertex buffer every frame, which phones running
## the game in a browser cannot keep up with.
##
## Blizzard snow, by far the most numerous, is a native CPUParticles2D emitter:
## simulated in C++ and drawn as a single multimesh.

enum Kind { ROCK, WATER, DUST, LEAF, FIRE, STREAK, SPARK, WAVE }

## How long the Seismic Slam ripple takes to reach the edges of its reach.
const WAVE_LIFESPAN := 1.4

## Shapes in units of a particle's size.
const LEAF_SHAPE := [
	Vector2(-0.5, 0.0), Vector2(-0.32, -0.2), Vector2(0.0, -0.26), Vector2(0.3, -0.18),
	Vector2(0.5, 0.0), Vector2(0.3, 0.18), Vector2(0.0, 0.26), Vector2(-0.32, 0.2),
]
const SHARD_SHAPE := [Vector2(-0.5, -0.4), Vector2(0.45, -0.5), Vector2(0.5, 0.35), Vector2(-0.3, 0.5)]

## Cells of the particle texture, in pixels. Each keeps a transparent border so
## filtering never bleeds into its neighbour.
const DOT_CELL := Rect2(0, 0, 16, 16)
const SHARD_CELL := Rect2(16, 0, 16, 16)
const LEAF_CELL := Rect2(32, 0, 32, 16)
## Texture pixels per unit of size: 14 for the dot and the shard, 28 for the leaf.
const SMALL_SCALE := 14.0
const LEAF_SCALE := 28.0
## The same cells in units of size, centred on the particle.
const DOT_RECT := Rect2(-8.0 / 14.0, -8.0 / 14.0, 16.0 / 14.0, 16.0 / 14.0)
const LEAF_RECT := Rect2(-16.0 / 28.0, -8.0 / 28.0, 32.0 / 28.0, 16.0 / 28.0)

## Blizzard snow: spawns per second and how long a flake lasts at most.
const SNOW_RATE := 90.0
const SNOW_LIFETIME := 10.0

static var _atlas: ImageTexture
static var _dot: ImageTexture

var _particles: Array[Dictionary] = []
var _drawn := false
var _snow: CPUParticles2D


func _ready() -> void:
	_make_textures()
	_snow = _make_snowfall()
	add_child(_snow)
	_prime_multimesh()


func clear() -> void:
	_particles.clear()
	_snow.restart()
	_snow.emitting = false
	queue_redraw()


func count() -> int:
	return _particles.size()


## Blizzard snow over a field `width` px wide. Flakes already in the air keep
## falling after it stops.
func set_snowfall(on: bool, width: float) -> void:
	if _snow.emitting != on:
		_snow.emitting = on
	var extents := Vector2(width * 0.5, 1.0)
	if _snow.emission_rect_extents != extents:
		_snow.emission_rect_extents = extents
		_snow.position = Vector2(width * 0.5, -10.0)


## Holds the snow still while a run is paused or over, like everything else.
func set_frozen(frozen: bool) -> void:
	_snow.speed_scale = 0.0 if frozen else 1.0


func spawn(particle: Dictionary) -> void:
	if _particles.size() >= Consts.MAX_PARTICLES:
		_particles.remove_at(0)
	_particles.append(particle)


func spawn_rock_burst(center: Vector2, color: Color, golden: bool = false) -> void:
	var burst_color := Color8(255, 215, 0) if golden else color
	for i in 6 if golden else 4:
		var angle := randf() * TAU
		var speed := 100.0 + randf() * 180.0
		spawn({
			"kind": Kind.ROCK,
			"position": center,
			"velocity": Vector2(cos(angle), sin(angle)) * speed - Vector2(0.0, 200.0),
			"size": 3.0 + randf() * 4.0,
			"color": burst_color,
			"lifespan": 0.8 + randf() * 0.7,
			"rotation": randf() * TAU,
			"spin": (randf() - 0.5) * 12.0,
		})
	if golden:
		for i in 10:
			var angle := randf() * TAU
			spawn({
				"kind": Kind.SPARK,
				"position": center,
				"velocity": Vector2(cos(angle), sin(angle)) * (80.0 + randf() * 160.0),
				"size": 2.0 + randf() * 3.0,
				"color": Color8(254, 240, 138),
				"lifespan": 0.5 + randf() * 0.5,
				"rotation": 0.0,
				"spin": 0.0,
			})


func spawn_water_splash(center: Vector2) -> void:
	for i in 5:
		var angle := PI + randf() * PI
		var speed := 60.0 + randf() * 100.0
		spawn({
			"kind": Kind.WATER,
			"position": center,
			"velocity": Vector2(cos(angle) * speed, -absf(sin(angle)) * speed * 2.2),
			"size": 1.5 + randf() * 2.0,
			"color": Color(0.75, 0.9, 1.0, 0.9),
			"lifespan": 0.5 + randf() * 0.5,
			"rotation": 0.0,
			"spin": 0.0,
		})


func spawn_dust(origin: Vector2, count_: int, intensity: float) -> void:
	for i in count_:
		var angle := PI + randf() * PI
		var speed := intensity * (0.5 + randf())
		spawn({
			"kind": Kind.DUST,
			"position": origin,
			"velocity": Vector2(cos(angle) * speed, -absf(sin(angle)) * speed * 0.6),
			"size": 2.0 + randf() * 3.0,
			"color": Color(0.63, 0.47, 0.35, 0.6),
			"lifespan": 0.4 + randf() * 0.4,
			"rotation": 0.0,
			"spin": 0.0,
		})


func spawn_phoenix(origin: Vector2) -> void:
	var colors := [Color8(239, 68, 68), Color8(249, 115, 22), Color8(234, 179, 8)]
	for i in 30:
		var angle := -PI * 0.5 + (randf() - 0.5) * 2.0
		var speed := 100.0 + randf() * 200.0
		spawn({
			"kind": Kind.FIRE,
			"position": origin,
			"velocity": Vector2(cos(angle), sin(angle)) * speed,
			"size": 3.0 + randf() * 5.0,
			"color": colors[randi() % colors.size()],
			"lifespan": 0.5 + randf() * 0.8,
			"rotation": randf() * TAU,
			"spin": (randf() - 0.5) * 2.0,
		})


func spawn_autumn_leaf(game_width: float) -> void:
	var colors := [Color8(217, 119, 6), Color8(245, 158, 11), Color8(180, 83, 9), Color8(220, 38, 38)]
	spawn({
		"kind": Kind.LEAF,
		"position": Vector2(randf() * game_width, -10.0),
		"velocity": Vector2(20.0 - randf() * 40.0, 50.0 + randf() * 20.0),
		"size": 10.0 + randf() * 5.0,
		"color": colors[randi() % colors.size()],
		"lifespan": 10.0,
		"rotation": randf() * TAU,
		"spin": (randf() - 0.5) * 2.0,
		"phase": randf() * TAU,
	})


## A wind streak: a short line moving at `velocity`.
func spawn_streak(position_: Vector2, velocity: Vector2, width: float, color: Color, lifespan: float) -> void:
	spawn({
		"kind": Kind.STREAK,
		"position": position_,
		"velocity": velocity,
		"size": width,
		"color": color,
		"lifespan": lifespan,
		"rotation": 0.0,
		"spin": 0.0,
	})


## The Seismic Slam ripple: it runs along the ground from `origin` to `left` and
## `right`, the edges of the slam's reach, and marks them for a moment.
func spawn_quake_wave(origin: Vector2, left: float, right: float) -> void:
	spawn({
		"kind": Kind.WAVE,
		"position": origin,
		"velocity": Vector2.ZERO,
		"size": 0.0,
		"color": Color8(250, 204, 21),
		"lifespan": WAVE_LIFESPAN,
		"rotation": 0.0,
		"spin": 0.0,
		"left": left,
		"right": right,
	})


func update(delta: float) -> void:
	var kept := 0
	for i in _particles.size():
		var particle := _particles[i]
		particle["lifespan"] -= delta
		if particle["lifespan"] <= 0.0:
			continue
		match particle["kind"]:
			Kind.ROCK, Kind.DUST, Kind.WATER:
				particle["velocity"].y += Consts.GRAVITY * 0.8 * delta
			Kind.SPARK:
				particle["velocity"] *= maxf(0.0, 1.0 - delta * 3.0)
			Kind.FIRE:
				particle["velocity"].y -= Consts.GRAVITY * 0.2 * delta
				particle["size"] = maxf(0.0, particle["size"] - delta * 2.0)
			Kind.LEAF:
				# Leaves sway from side to side while they drift down.
				particle["phase"] += delta * 2.0
				particle["velocity"].x += sin(particle["phase"]) * 30.0 * delta
		particle["position"] += particle["velocity"] * delta
		particle["rotation"] += particle["spin"] * delta
		_particles[kept] = particle
		kept += 1
	_particles.resize(kept)
	# Nothing to draw, and nothing left over from the last frame to erase.
	if kept > 0 or _drawn:
		queue_redraw()


func _draw() -> void:
	_drawn = not _particles.is_empty()
	# Quads first, all from the one texture, so they batch together.
	for particle in _particles:
		var color: Color = particle["color"]
		color.a *= clampf(particle["lifespan"], 0.0, 1.0)
		var at: Vector2 = particle["position"]
		var size: float = particle["size"]
		match particle["kind"]:
			Kind.LEAF:
				_quad(LEAF_CELL, LEAF_RECT, at, particle["rotation"], size, color)
			Kind.ROCK:
				_quad(SHARD_CELL, DOT_RECT, at, particle["rotation"], size, color)
			Kind.FIRE:
				_quad(DOT_CELL, DOT_RECT, at, 0.0, size * 2.0, Color(color, color.a * 0.25))
				_quad(DOT_CELL, DOT_RECT, at, 0.0, size, color)
			Kind.SPARK:
				_quad(DOT_CELL, DOT_RECT, at, 0.0, size * 2.0, Color(color, color.a * 0.3))
				_quad(DOT_CELL, DOT_RECT, at, 0.0, size * 0.9, Color(1, 1, 1, color.a))
			Kind.WATER, Kind.DUST:
				_quad(DOT_CELL, DOT_RECT, at, 0.0, size, color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for particle in _particles:
		match particle["kind"]:
			Kind.STREAK:
				var color: Color = particle["color"]
				color.a *= clampf(particle["lifespan"], 0.0, 1.0)
				var tail: Vector2 = particle["velocity"] * 0.035
				draw_line(particle["position"] - tail, particle["position"], color, particle["size"])
			Kind.WAVE:
				var color: Color = particle["color"]
				color.a *= clampf(particle["lifespan"], 0.0, 1.0)
				_draw_wave(particle, color)


## One cell of the texture, `size` px across (a dot's diameter), turned by `angle`.
func _quad(cell: Rect2, rect: Rect2, at: Vector2, angle: float, size: float, color: Color) -> void:
	draw_set_transform(at, angle, Vector2(size, size))
	draw_texture_rect_region(_atlas, rect, cell, color)


func _draw_wave(particle: Dictionary, color: Color) -> void:
	var progress: float = 1.0 - particle["lifespan"] / WAVE_LIFESPAN
	var reach := 1.0 - pow(1.0 - minf(1.0, progress * 2.0), 3.0)
	var origin: Vector2 = particle["position"]
	var edges := Vector2(particle["left"], particle["right"])
	var left := lerpf(origin.x, edges.x, reach)
	var right := lerpf(origin.x, edges.y, reach)
	# A glowing strip of shaken ground, then the two wave fronts.
	draw_rect(Rect2(left, origin.y - 5.0, right - left, 10.0), Color(color, color.a * 0.35))
	draw_line(Vector2(left, origin.y), Vector2(right, origin.y), Color(1, 1, 0.8, color.a * 0.8), 2.5)
	for front in [left, right]:
		var bump := PackedVector2Array()
		for i in 11:
			var angle := PI * i / 10.0
			bump.append(Vector2(front - cos(angle) * 22.0, origin.y - sin(angle) * 16.0))
		draw_colored_polygon(bump, Color(color, color.a * 0.75))
	# Posts at the edges of the reach.
	for edge in [edges.x, edges.y]:
		var top := Vector2(edge, origin.y - 70.0)
		draw_line(Vector2(edge, origin.y), top, Color(color, color.a * 0.9), 4.0)
		draw_circle(top, 6.0, Color(1, 1, 0.8, color.a))


func _make_snowfall() -> CPUParticles2D:
	var snow := CPUParticles2D.new()
	snow.name = "Snowfall"
	snow.emitting = false
	snow.amount = int(SNOW_RATE * SNOW_LIFETIME)
	snow.lifetime = SNOW_LIFETIME
	# Flakes last 6 to 10 s, so most melt away before the ground.
	snow.lifetime_randomness = 0.4
	# Flakes stay where they are if the field resizes.
	snow.local_coords = false
	snow.texture = _dot
	snow.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	snow.emission_rect_extents = Vector2(Consts.GAME_WIDTH * 0.5, 1.0)
	snow.position = Vector2(Consts.GAME_WIDTH * 0.5, -10.0)
	snow.direction = Vector2.DOWN
	snow.spread = 22.0
	snow.gravity = Vector2.ZERO
	snow.initial_velocity_min = 42.0
	snow.initial_velocity_max = 72.0
	# 2 to 6 px across; the dot is 14 px.
	snow.scale_amount_min = 2.0 / SMALL_SCALE
	snow.scale_amount_max = 6.0 / SMALL_SCALE
	var opacity := Gradient.new()
	opacity.set_color(0, Color(1, 1, 1, 0.6))
	opacity.set_color(1, Color(1, 1, 1, 0.9))
	snow.color_initial_ramp = opacity
	# Each flake fades out over the last second or so of its life.
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.87, Color.WHITE)
	snow.color_ramp = fade
	return snow


## Draws one invisible particle for a few frames while the menu shows, so the
## browser compiles the shader for particle meshes before the first blizzard
## rather than in the middle of a run.
func _prime_multimesh() -> void:
	var primer := CPUParticles2D.new()
	primer.name = "Primer"
	primer.amount = 1
	primer.lifetime = 1.0
	primer.texture = _dot
	primer.color = Color(1, 1, 1, 0)
	primer.gravity = Vector2.ZERO
	primer.position = Vector2(Consts.GAME_WIDTH * 0.5, Consts.GROUND_Y * 0.5)
	add_child(primer)
	get_tree().create_timer(0.5).timeout.connect(primer.queue_free)


## Draws a filled circle, or an ellipse with two radii, on `canvas` as a quad of
## the particle texture. Unlike draw_circle, quads batch into one draw call and
## need no vertex buffer of their own, which matters for anything redrawn every
## frame.
static func draw_dot(canvas: CanvasItem, center: Vector2, radius: Vector2, color: Color) -> void:
	_make_textures()
	var half := radius * (DOT_CELL.size.x * 0.5 / (SMALL_SCALE * 0.5))
	canvas.draw_texture_rect_region(_atlas, Rect2(center - half, half * 2.0), DOT_CELL, color)


## Paints the particle texture once: white shapes with soft edges, tinted by
## each particle's colour when drawn.
static func _make_textures() -> void:
	if _atlas != null:
		return
	var image := Image.create_empty(64, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 1, 1, 0))
	var circle := []
	for i in 48:
		circle.append(Vector2.from_angle(TAU * i / 48.0) * 0.5)
	_paint(image, DOT_CELL, SMALL_SCALE, circle)
	_paint(image, SHARD_CELL, SMALL_SCALE, SHARD_SHAPE)
	_paint(image, LEAF_CELL, LEAF_SCALE, LEAF_SHAPE, true)
	_atlas = ImageTexture.create_from_image(image)
	_dot = ImageTexture.create_from_image(image.get_region(Rect2i(DOT_CELL)))


## Fills `cell` with the convex `shape` (in units of size, `scale` pixels each),
## sampling four rows per pixel. With `vein`, a darker line about a screen
## pixel wide runs along the middle, as on a leaf.
static func _paint(image: Image, cell: Rect2, scale: float, shape: Array, vein := false) -> void:
	var center := cell.get_center()
	for y in range(int(cell.position.y), int(cell.end.y)):
		var cover := PackedFloat32Array()
		cover.resize(int(cell.size.x))
		for sample in 4:
			var row := _span(shape, (y + (sample + 0.5) / 4.0 - center.y) / scale)
			var low := center.x + row.x * scale
			var high := center.x + row.y * scale
			for x in cover.size():
				var left := cell.position.x + x
				cover[x] += clampf(minf(high, left + 1.0) - maxf(low, left), 0.0, 1.0) / 4.0
		var shade := 1.0
		if vein:
			shade = lerpf(0.65, 1.0, clampf(absf(y + 0.5 - center.y) - 0.5, 0.0, 1.0))
		for x in cover.size():
			image.set_pixel(int(cell.position.x) + x, y, Color(shade, shade, shade, cover[x]))


## Where the convex `shape` covers the horizontal line at `y`: Vector2(left,
## right), or zero length if it misses.
static func _span(shape: Array, y: float) -> Vector2:
	var low := INF
	var high := -INF
	for i in shape.size():
		var a: Vector2 = shape[i]
		var b: Vector2 = shape[(i + 1) % shape.size()]
		if (a.y <= y and y < b.y) or (b.y <= y and y < a.y):
			var x := a.x + (y - a.y) / (b.y - a.y) * (b.x - a.x)
			low = minf(low, x)
			high = maxf(high, x)
	return Vector2(low, high) if low < high else Vector2.ZERO
