extends Node2D
## A squirrel that pops out of a burrow and chases the nut along the ground.
##
## It is announced by a shaking mound, runs at the nut a little slower than
## the nut can walk and needs a moment to turn around, so it can be jumped
## over. Landing on it scares it off; if it catches the nut, it bites and runs.
## After [constant CHASE_TIME] seconds it gets bored and leaves.
##
## `game.gd` decides when and where one appears and what touching it does. The
## node sits at the squirrel's feet, so physics interpolation keeps it smooth.

enum State { HIDDEN, EMERGING, CHASING, FLEEING }

## The mound shakes for this long before the squirrel comes out.
const EMERGE_TIME := 0.9
const CHASE_TIME := 9.0
const ACCELERATION := 420.0
const BASE_SPEED := 112.0
const SPEED_PER_MONTH := 3.0
const MAX_SPEED := 136.0
const FLEE_SPEED := 300.0
## The body the nut can touch; the tail is only looks.
const BODY := Vector2(34.0, 22.0)
const BURROW_FADE := 2.5

const FUR := Color8(181, 101, 45)
const FUR_DARK := Color8(128, 64, 26)
const BELLY := Color8(244, 211, 168)
const OUTLINE := Color8(40, 26, 12)
const SOIL := Color8(92, 61, 36)

var state := State.HIDDEN
## Centre of the body, in canvas pixels.
var x := 0.0
var velocity_x := 0.0
var facing := 1.0
var speed := BASE_SPEED
## Seeing stars after the nut landed on it.
var dizzy := false

var _timer := 0.0
var _time := 0.0
var _burrow_x := 0.0
var _burrow_alpha := 0.0


func is_active() -> bool:
	return state != State.HIDDEN


## Only a chasing squirrel can bite or be stomped.
func can_touch() -> bool:
	return state == State.CHASING


func hitbox() -> Rect2:
	return Rect2(x - BODY.x * 0.5, Consts.GROUND_Y - BODY.y, BODY.x, BODY.y)


## Starts digging up at [param at_x]; it gets a little faster every month.
## [param speed_factor] slows it down (the Squirrel Bane skill).
func emerge(at_x: float, month: int, speed_factor := 1.0) -> void:
	state = State.EMERGING
	x = at_x
	_burrow_x = at_x
	_burrow_alpha = 1.0
	velocity_x = 0.0
	dizzy = false
	_timer = EMERGE_TIME
	speed = minf(MAX_SPEED, BASE_SPEED + SPEED_PER_MONTH * maxi(0, month - 2)) * speed_factor
	position = Vector2(x, Consts.GROUND_Y)
	reset_physics_interpolation()
	queue_redraw()


## Runs off towards [param direction] (-1 or 1), seeing stars if [param stunned].
func flee(direction: float, stunned: bool) -> void:
	state = State.FLEEING
	facing = signf(direction) if direction != 0.0 else 1.0
	velocity_x = facing * FLEE_SPEED
	dizzy = stunned


func vanish() -> void:
	state = State.HIDDEN
	_burrow_alpha = 0.0
	queue_redraw()


## One simulation step. Returns "out" when it has come out of the ground,
## "bored" when it gives up and "gone" when it has left the field.
func update(delta: float, target_x: float, width: float) -> String:
	_time += delta
	_burrow_alpha = maxf(0.0, _burrow_alpha - delta / BURROW_FADE) if state != State.EMERGING else 1.0
	var result := ""
	match state:
		State.EMERGING:
			_timer -= delta
			facing = 1.0 if target_x >= x else -1.0
			if _timer <= 0.0:
				state = State.CHASING
				_timer = CHASE_TIME
				result = "out"
		State.CHASING:
			_timer -= delta
			if _timer <= 0.0:
				flee(-1.0 if x < width * 0.5 else 1.0, false)
				result = "bored"
			else:
				var desired := signf(target_x - x) * speed
				velocity_x = move_toward(velocity_x, desired, ACCELERATION * delta)
				x = clampf(x + velocity_x * delta, BODY.x * 0.5, width - BODY.x * 0.5)
				if absf(velocity_x) > 8.0:
					facing = signf(velocity_x)
		State.FLEEING:
			x += velocity_x * delta
			if x < -60.0 or x > width + 60.0:
				state = State.HIDDEN
				result = "gone"
	position = Vector2(x, Consts.GROUND_Y)
	queue_redraw()
	return result


# --- Drawing -----------------------------------------------------------------


func _draw() -> void:
	if _burrow_alpha > 0.0:
		_draw_burrow(Vector2(_burrow_x - x, 0.0), _burrow_alpha)
	if state == State.HIDDEN:
		return
	var grow := 1.0
	var shake := 0.0
	if state == State.EMERGING:
		var progress := 1.0 - _timer / EMERGE_TIME
		# First the mound shakes, then the squirrel climbs out.
		shake = sin(_time * 50.0) * 2.0 * (1.0 - progress)
		grow = clampf((progress - 0.45) / 0.55, 0.0, 1.0)
		_draw_mound(Vector2(shake, 0.0), 1.0 - grow * 0.6)
	if grow <= 0.0:
		return
	draw_set_transform(Vector2(shake, 0.0), 0.0, Vector2(facing, grow))
	_draw_body()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if dizzy:
		_draw_stars()


## Feet at the origin, facing right (the transform flips it).
func _draw_body() -> void:
	var running := state == State.CHASING or state == State.FLEEING
	var step := sin(_time * 22.0) if running else 0.0
	var wag := sin(_time * (14.0 if running else 6.0)) * 3.0
	# Bushy tail: overlapping puffs curling up behind the body.
	var puffs: Array[Vector3] = []
	for i in 7:
		var t := i / 6.0
		var bend := sin(t * PI * 1.1)
		puffs.append(Vector3(-14.0 - bend * 12.0 + t * t * 10.0 + wag * t, -8.0 - t * 34.0, 8.5 - t * 1.5))
	for puff in puffs:
		draw_circle(Vector2(puff.x, puff.y), puff.z + 2.0, OUTLINE)
	for puff in puffs:
		draw_circle(Vector2(puff.x, puff.y), puff.z, FUR_DARK)
	for puff in puffs:
		draw_circle(Vector2(puff.x + 1.5, puff.y - 1.5), puff.z * 0.6, FUR)
	# Legs, then the body over them.
	for leg in [[-9.0, step], [7.0, -step]]:
		var base := Vector2(leg[0], -5.0)
		draw_line(base, base + Vector2(leg[1] * 4.0, 5.0), OUTLINE, 4.0, true)
	_ellipse(Vector2(0.0, -11.0), Vector2(16.0, 10.5), OUTLINE)
	_ellipse(Vector2(0.0, -11.0), Vector2(14.0, 8.5), FUR)
	_ellipse(Vector2(4.0, -8.0), Vector2(8.0, 4.5), BELLY)
	# Head with an ear, an eye and a nose.
	var head := Vector2(13.0, -19.0 + step * 0.8)
	draw_colored_polygon(PackedVector2Array([head + Vector2(-5, -5), head + Vector2(-1, -15), head + Vector2(2, -5)]), OUTLINE)
	draw_colored_polygon(PackedVector2Array([head + Vector2(-3.5, -5.5), head + Vector2(-1, -12), head + Vector2(0.8, -5.5)]), FUR_DARK)
	draw_circle(head, 9.0, OUTLINE)
	draw_circle(head, 7.5, FUR)
	draw_circle(head + Vector2(3.5, 2.5), 3.5, BELLY)
	draw_circle(head + Vector2(2.5, -1.5), 1.9, OUTLINE)
	draw_circle(head + Vector2(3.0, -2.1), 0.6, Color.WHITE)
	draw_circle(head + Vector2(7.5, 1.5), 1.6, OUTLINE)


func _draw_burrow(at: Vector2, alpha: float) -> void:
	_ellipse(at + Vector2(0, 2), Vector2(20.0, 6.0), Color(SOIL.darkened(0.5), alpha))
	_ellipse(at + Vector2(0, 2.5), Vector2(14.0, 3.5), Color(0.05, 0.03, 0.02, alpha))


func _draw_mound(at: Vector2, amount: float) -> void:
	if amount <= 0.0:
		return
	var points := PackedVector2Array()
	for i in 13:
		var angle := PI + PI * i / 12.0
		points.append(at + Vector2(cos(angle) * 22.0, sin(angle) * 12.0 * amount))
	draw_colored_polygon(points, SOIL)
	draw_polyline(points, OUTLINE, 2.0, true)
	for i in 3:
		var crumb := at + Vector2(-12.0 + i * 12.0, -6.0 * amount + sin(_time * 40.0 + i) * 2.0)
		draw_circle(crumb, 2.0, SOIL.lightened(0.2))


func _draw_stars() -> void:
	for i in 3:
		var angle := _time * 7.0 + TAU * i / 3.0
		var at := Vector2(cos(angle) * 14.0 + facing * 10.0, -38.0 + sin(angle) * 4.0)
		var points := PackedVector2Array()
		for j in 10:
			var radius := 4.5 if j % 2 == 0 else 2.0
			var a := TAU * j / 10.0 - PI * 0.5
			points.append(at + Vector2(cos(a), sin(a)) * radius)
		draw_colored_polygon(points, Color8(253, 224, 71))


func _ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 18:
		var angle := TAU * i / 18.0
		points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	draw_colored_polygon(points, color)
