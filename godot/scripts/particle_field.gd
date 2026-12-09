extends Node2D
## Lightweight particle system.
##
## Thousands of tiny sprites would be wasteful here, so particles are plain
## dictionaries updated and drawn in bulk, exactly like the canvas version.

enum Kind { ROCK, WATER, DUST, LEAF, FIRE, SNOW, STREAK, SPARK }

const LEAF_SHAPE := [
	Vector2(-0.5, 0.0), Vector2(-0.32, -0.2), Vector2(0.0, -0.26), Vector2(0.3, -0.18),
	Vector2(0.5, 0.0), Vector2(0.3, 0.18), Vector2(0.0, 0.26), Vector2(-0.32, 0.2),
]

var _particles: Array[Dictionary] = []


func clear() -> void:
	_particles.clear()
	queue_redraw()


func count() -> int:
	return _particles.size()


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


func update(delta: float) -> void:
	var alive: Array[Dictionary] = []
	for particle in _particles:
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
		alive.append(particle)
	_particles = alive
	queue_redraw()


func _draw() -> void:
	for particle in _particles:
		var color: Color = particle["color"]
		var fade: float = clampf(particle["lifespan"], 0.0, 1.0)
		color.a *= fade
		var position_: Vector2 = particle["position"]
		var size: float = particle["size"]
		match particle["kind"]:
			Kind.LEAF:
				draw_set_transform(position_, particle["rotation"], Vector2.ONE * size)
				draw_colored_polygon(PackedVector2Array(LEAF_SHAPE), color)
				draw_line(Vector2(-0.5, 0.0), Vector2(0.5, 0.0), color.darkened(0.35), 1.0 / size)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			Kind.FIRE:
				draw_circle(position_, size, Color(color, color.a * 0.25))
				draw_circle(position_, size * 0.5, color)
			Kind.SPARK:
				draw_circle(position_, size, Color(color, color.a * 0.3))
				draw_circle(position_, size * 0.45, Color(1, 1, 1, color.a))
			Kind.ROCK:
				draw_set_transform(position_, particle["rotation"], Vector2.ONE * size)
				draw_colored_polygon(
					PackedVector2Array([Vector2(-0.5, -0.4), Vector2(0.45, -0.5), Vector2(0.5, 0.35), Vector2(-0.3, 0.5)]),
					color
				)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			Kind.STREAK:
				var tail: Vector2 = particle["velocity"] * 0.035
				draw_line(position_ - tail, position_, color, size)
			Kind.WATER, Kind.SNOW, Kind.DUST:
				draw_circle(position_, size * 0.5, color)
