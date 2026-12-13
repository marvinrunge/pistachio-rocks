extends Node2D
## The playable nut: physics, shell state and rendering.
##
## `position` is the top-left corner of the shelled hitbox, so the naked body can
## be aligned inside it exactly.

const SHELL_MAX_OPEN_ANGLE := 20.0
const SHELL_REFORM_DURATION := 0.5
const SHELL_DEBRIS_LIFESPAN := 1.5
## How close to the ground line counts as standing on it.
const GROUND_TOLERANCE := 0.001

var character: Dictionary = Characters.get_by_id(Characters.DEFAULT_ID)
var velocity := Vector2.ZERO
var health := 0.0
var max_health := Consts.INITIAL_MAX_HEALTH
var is_naked := false
var is_half_shell := false
var has_reinforced_shell := false
var seismic_slam_ready := false
var frozen := false
## Seconds left of a Dash (see `Abilities`): the speed limit is lifted.
var dash_time := 0.0
## Curled up into a spiky ball (Spike Ball).
var curled := false
## The raised cap of the Cap Shield.
var cap_shield := false
## Size against the nut's normal size (Giant Shell, Tiny Nut).
var size_scale := 1.0
var _ice_style: StyleBoxFlat

var _seed_texture: Texture2D
var _shell_left_texture: Texture2D
var _shell_right_texture: Texture2D
var _debris: Array[Dictionary] = []
var _reform_progress := -1.0
var _time := 0.0


func _ready() -> void:
	set_character(Characters.DEFAULT_ID)


func set_character(id: String) -> void:
	character = Characters.get_by_id(id)
	_seed_texture = load("res://assets/%s-seed.svg" % id)
	_shell_left_texture = load("res://assets/%s-shell-left.svg" % id)
	_shell_right_texture = load("res://assets/%s-shell-right.svg" % id)
	queue_redraw()


func shelled_size() -> Vector2:
	return Characters.shelled_size(character) * size_scale


func naked_size() -> Vector2:
	return Characters.naked_size(character) * size_scale


## Grows or shrinks the nut (Giant Shell, Tiny Nut), standing on the same spot.
func set_size_scale(value: float) -> void:
	var feet := Vector2(position.x + shelled_size().x * 0.5, position.y + shelled_size().y)
	size_scale = value
	position = feet - Vector2(shelled_size().x * 0.5, shelled_size().y)
	reset_physics_interpolation()
	queue_redraw()


## Current collision rectangle in canvas space.
func hitbox() -> Rect2:
	var shelled := shelled_size()
	if is_naked:
		var naked := naked_size()
		return Rect2(
			position + Vector2((shelled.x - naked.x) * 0.5, shelled.y - naked.y), naked
		)
	return Rect2(position, shelled)


func center() -> Vector2:
	return position + shelled_size() * 0.5


func is_on_ground() -> bool:
	return position.y >= _ground_top() - GROUND_TOLERANCE


func reset(character_id: String, start_x: float, start_health: float, start_max_health: float) -> void:
	set_character(character_id)
	max_health = start_max_health
	health = start_health
	is_naked = false
	is_half_shell = false
	has_reinforced_shell = false
	seismic_slam_ready = false
	frozen = false
	dash_time = 0.0
	curled = false
	cap_shield = false
	size_scale = 1.0
	velocity = Vector2.ZERO
	_debris.clear()
	_reform_progress = -1.0
	position = Vector2(start_x - shelled_size().x * 0.5, _ground_top())
	queue_redraw()


## Advances physics for one step and returns dust particle spawn requests.
## [param gravity_scale] is below 1 in a month of Low Gravity.
func update_physics(
	delta: float,
	input_left: bool,
	input_right: bool,
	jump_pressed: bool,
	max_speed: float,
	slowed: bool,
	agility_stacks: int,
	icy_ground: bool,
	wind: float,
	game_width: float,
	gravity_scale := 1.0
) -> Array[Dictionary]:
	var effects: Array[Dictionary] = []
	var grounded := is_on_ground()

	var friction := Consts.ICE_FRICTION if (icy_ground and grounded) else Consts.GROUND_FRICTION
	if agility_stacks > 0 and not icy_ground:
		friction += friction * (agility_stacks * 0.5)

	var acceleration := Consts.PLAYER_ACCELERATION * (1.0 + agility_stacks * 0.25)
	if slowed:
		acceleration *= 0.5

	if input_left:
		velocity.x -= acceleration * delta
	elif input_right:
		velocity.x += acceleration * delta

	velocity.x += wind * delta

	var dashing := dash_time > 0.0
	dash_time = maxf(0.0, dash_time - delta)
	if not input_left and not input_right and grounded and not dashing and not is_zero_approx(velocity.x):
		var previous_speed := absf(velocity.x)
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		if agility_stacks > 0 and previous_speed > 50.0 and randf() < 0.3:
			effects.append({"type": "dust", "position": _feet(), "count": 2, "intensity": 30.0})

	var speed_cap := max_speed * (0.5 if slowed else 1.0)
	if dashing:
		speed_cap = maxf(speed_cap, Abilities.DASH_SPEED)
	velocity.x = clampf(velocity.x, -speed_cap, speed_cap)
	position.x += velocity.x * delta

	if jump_pressed and grounded:
		velocity.y = -Consts.JUMP_STRENGTH
		Sfx.play_jump()
		effects.append({"type": "dust", "position": _feet(), "count": 10, "intensity": 60.0})

	velocity.y += Consts.GRAVITY * gravity_scale * delta
	position.y += velocity.y * delta

	# The fixed 60 Hz steps bring a jump back down to exactly the ground line,
	# so reaching it counts as landing, not only passing it.
	var landed := false
	if position.y >= _ground_top() - GROUND_TOLERANCE:
		landed = not grounded
		position.y = _ground_top()
		velocity.y = 0.0

	position.x = clampf(position.x, 0.0, maxf(0.0, game_width - shelled_size().x))
	if is_zero_approx(position.x) or is_equal_approx(position.x, game_width - shelled_size().x):
		velocity.x = 0.0

	if landed:
		effects.append({"type": "landed", "position": _feet(), "count": 0, "intensity": 0.0})

	_update_animations(delta)
	queue_redraw()
	return effects


## Applies healing and returns true when the shell grew back from 0 HP.
func heal(amount: float) -> bool:
	if amount <= 0.0:
		return false
	var previous := health
	health = minf(max_health, health + amount)
	if health <= previous:
		return false
	if (is_naked or is_half_shell) and is_zero_approx(previous):
		is_naked = false
		is_half_shell = false
		_reform_progress = 0.0
		return true
	return false


## Revives the nut with a full shell (Phoenix Kernel).
func revive() -> void:
	health = max_health
	is_naked = false
	is_half_shell = false
	_reform_progress = 0.0


## Breaks the next shell stage. Returns true when the nut has no shell left.
func break_shell() -> bool:
	health = 0.0
	if has_reinforced_shell and not is_half_shell and not is_naked:
		has_reinforced_shell = false
		is_half_shell = true
		_spawn_debris(true, false)
		return false
	if is_half_shell:
		is_half_shell = false
		is_naked = true
		_spawn_debris(false, true)
		return false
	if is_naked:
		return true
	is_naked = true
	_spawn_debris(true, true)
	return false


## Removes whatever shell is left in one go (lightning, fire). The reinforced
## shell reward is kept for later.
func strip_shell() -> void:
	health = 0.0
	if is_naked:
		return
	_spawn_debris(not is_half_shell, true)
	is_half_shell = false
	is_naked = true


func _ground_top() -> float:
	return Consts.GROUND_Y - shelled_size().y


func _feet() -> Vector2:
	return Vector2(position.x + shelled_size().x * 0.5, Consts.GROUND_Y)


func _spawn_debris(left: bool, right: bool) -> void:
	var origin := center()
	if left:
		_debris.append({
			"texture": _shell_left_texture,
			"position": origin,
			"velocity": Vector2(-100.0 - randf() * 50.0, -400.0 - randf() * 100.0),
			"rotation": 0.0,
			"spin": deg_to_rad(-200.0 - randf() * 100.0),
			"lifespan": SHELL_DEBRIS_LIFESPAN,
		})
	if right:
		_debris.append({
			"texture": _shell_right_texture,
			"position": origin,
			"velocity": Vector2(100.0 + randf() * 50.0, -400.0 - randf() * 100.0),
			"rotation": 0.0,
			"spin": deg_to_rad(200.0 + randf() * 100.0),
			"lifespan": SHELL_DEBRIS_LIFESPAN,
		})


func _update_animations(delta: float) -> void:
	_time += delta
	for piece in _debris:
		piece["velocity"].y += Consts.GRAVITY * 0.8 * delta
		piece["position"] += piece["velocity"] * delta
		piece["rotation"] += piece["spin"] * delta
		piece["lifespan"] -= delta
	_debris = _debris.filter(func(piece): return piece["lifespan"] > 0.0)

	if _reform_progress >= 0.0:
		_reform_progress += delta / SHELL_REFORM_DURATION
		if _reform_progress >= 1.0:
			_reform_progress = -1.0


func _draw() -> void:
	if _seed_texture == null or _shell_left_texture == null:
		return

	var shelled := shelled_size()
	var naked := naked_size()
	var aspect := float(_shell_left_texture.get_width()) / float(_shell_left_texture.get_height())
	var draw_size := Vector2(shelled.y * aspect, shelled.y)
	var draw_origin := Vector2((shelled.x - draw_size.x) * 0.5, 0.0)

	_draw_shadow(shelled)
	if seismic_slam_ready:
		_draw_slam_charge(shelled)

	for piece in _debris:
		draw_set_transform(to_local(piece["position"]), piece["rotation"], Vector2.ONE)
		draw_texture_rect(piece["texture"], Rect2(-draw_size * 0.5, draw_size), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# The seed body is always visible; it sits on the ground once the shell is gone.
	var seed_size := Vector2(naked.y * aspect, naked.y)
	var seed_origin := Vector2((shelled.x - seed_size.x) * 0.5, (shelled.y - seed_size.y) * 0.5)
	if is_naked and _reform_progress < 0.0:
		seed_origin.y = shelled.y - seed_size.y
	draw_texture_rect(_seed_texture, Rect2(seed_origin, seed_size), false)

	if not is_naked or _reform_progress >= 0.0:
		_draw_shells(shelled, draw_size, draw_origin)

	if curled:
		_draw_spikes(shelled)
	if cap_shield:
		_draw_cap(shelled)
	if frozen:
		_draw_ice_overlay(draw_origin, draw_size)


func _draw_shells(shelled: Vector2, draw_size: Vector2, draw_origin: Vector2) -> void:
	var health_ratio := 0.0 if max_health <= 0.0 else clampf(health / max_health, 0.0, 1.0)
	var angle := deg_to_rad((1.0 - health_ratio) * SHELL_MAX_OPEN_ANGLE)
	var pivot := Vector2(shelled.x * 0.5, shelled.y)

	var slide := 0.0
	if _reform_progress >= 0.0:
		var eased := 1.0 - pow(1.0 - _reform_progress, 3.0)
		slide = draw_size.x * 0.25 * (1.0 - eased)

	if not is_half_shell:
		_draw_shell_half(_shell_left_texture, draw_origin - Vector2(slide, 0.0), draw_size, pivot, -angle)
	_draw_shell_half(_shell_right_texture, draw_origin + Vector2(slide, 0.0), draw_size, pivot, angle)


func _draw_shell_half(
	texture: Texture2D, origin: Vector2, size: Vector2, pivot: Vector2, angle: float
) -> void:
	# Rotate around the pivot by translating it to the origin first.
	var offset := pivot - Vector2(cos(angle) * pivot.x - sin(angle) * pivot.y,
		sin(angle) * pivot.x + cos(angle) * pivot.y)
	draw_set_transform(offset, angle, Vector2.ONE)
	draw_texture_rect(texture, Rect2(origin, size), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A soft shadow on the ground that shrinks while the nut is in the air.
func _draw_shadow(shelled: Vector2) -> void:
	var height := maxf(0.0, _ground_top() - position.y)
	var scale_ := clampf(1.0 - height / 220.0, 0.35, 1.0)
	var center := Vector2(shelled.x * 0.5, Consts.GROUND_Y - position.y + 1.0)
	var points := PackedVector2Array()
	for i in 16:
		var angle := TAU * i / 16.0
		points.append(center + Vector2(cos(angle) * shelled.x * 0.55, sin(angle) * 4.0) * scale_)
	draw_colored_polygon(points, Color(0, 0, 0, 0.22 * scale_))


## Crackling sparks around the nut while a Seismic Slam is charged (web parity).
func _draw_slam_charge(shelled: Vector2) -> void:
	var center := shelled * 0.5
	var radius := 42.0
	draw_circle(center, radius + 6.0, Color(0.98, 0.75, 0.14, 0.08))
	for i in 3:
		var angle := TAU * i / 3.0 + _time * 6.0
		var points := PackedVector2Array()
		for j in 9:
			var r := radius + (randf() - 0.5) * 14.0
			points.append(center + Vector2(cos(angle), sin(angle)) * r)
			angle += 0.18
		draw_polyline(points, Color(0.98, 0.75, 0.14, 0.45), 5.0, true)
		draw_polyline(points, Color8(254, 240, 138), 2.0, true)


## Spike Ball: a ring of husk spikes around the curled-up nut.
func _draw_spikes(shelled: Vector2) -> void:
	var center := shelled * 0.5
	var radius := maxf(shelled.x, shelled.y) * 0.55
	var points := PackedVector2Array()
	for i in 28:
		var angle := TAU * i / 28.0 + _time * 0.8
		var length := radius + (9.0 if i % 2 == 0 else 0.0)
		points.append(center + Vector2(cos(angle), sin(angle)) * length)
	draw_colored_polygon(points, Color(0.45, 0.33, 0.12, 0.55))
	draw_polyline(points + PackedVector2Array([points[0]]), Color8(40, 26, 12), 2.0, true)


## Cap Shield: an acorn cap held up like an umbrella.
func _draw_cap(shelled: Vector2) -> void:
	var top := Vector2(shelled.x * 0.5, -10.0 + sin(_time * 4.0) * 1.5)
	var half := shelled.x * 0.75
	var dome := PackedVector2Array()
	for i in 17:
		var angle := PI + PI * i / 16.0
		dome.append(top + Vector2(cos(angle) * half, sin(angle) * half * 0.55))
	draw_colored_polygon(dome, Color8(146, 98, 48))
	for i in 4:
		var y := top.y - half * 0.12 * (i + 0.5)
		var width := half * sqrt(maxf(0.0, 1.0 - pow((top.y - y) / (half * 0.55), 2.0)))
		draw_line(Vector2(top.x - width + 3.0, y), Vector2(top.x + width - 3.0, y), Color8(110, 70, 30), 1.5, true)
	draw_polyline(dome + PackedVector2Array([dome[0]]), Color8(40, 26, 12), 2.5, true)
	draw_line(top + Vector2(0, -half * 0.55), top + Vector2(0, -half * 0.55 - 6.0), Color8(40, 26, 12), 3.0, true)


func _draw_ice_overlay(origin: Vector2, size: Vector2) -> void:
	var padding := 5.0
	var rect := Rect2(origin - Vector2(padding, padding), size + Vector2(padding, padding) * 2.0)
	if _ice_style == null:
		_ice_style = StyleBoxFlat.new()
		_ice_style.bg_color = Color(0.68, 0.87, 0.96, 0.55)
		_ice_style.border_color = Color(1, 1, 1, 0.85)
		_ice_style.set_border_width_all(2)
		_ice_style.set_corner_radius_all(6)
	draw_style_box(_ice_style, rect)
	draw_line(rect.position + Vector2(7, 9), rect.position + Vector2(15, 24), Color(1, 1, 1, 0.9), 2.0, true)
	draw_line(rect.position + Vector2(13, 8), rect.position + Vector2(17, 15), Color(1, 1, 1, 0.7), 1.5, true)
	draw_line(rect.end - Vector2(14, 22), rect.end - Vector2(8, 9), Color(1, 1, 1, 0.8), 1.5, true)
