extends Node2D
## Weather hazards drawn in front of the play field: lightning and meteor fires.

const ParticleField := preload("res://scripts/particle_field.gd")

const WARNING_DURATION := 1.2
## How long a bolt stays on screen after it struck. Only looks: the damage
## is dealt the moment it strikes.
const STRIKE_VISIBLE := 0.24
## How long a burning patch stays on the ground, in seconds.
const PATCH_LIFESPAN := 1.5
const EMBER_INTERVAL := 0.06
const MAX_EMBERS := 6

var _strikes: Array[Dictionary] = []
var _patches: Array[Dictionary] = []
var _time := 0.0
## The marker of aimed lightning (see `game.gd`): "", "track" or "lock".
var _hunter_phase := ""
var _hunter_x := 0.0
var _hunter_width := 0.0
var _hunter_progress := 0.0
## Extra warning time for new random bolts (the Lightning Sense skill).
var warning_bonus := 0.0


func clear() -> void:
	_strikes.clear()
	_patches.clear()
	_hunter_phase = ""
	queue_redraw()


func clear_strikes() -> void:
	_strikes.clear()
	queue_redraw()


func clear_patches() -> void:
	_patches.clear()
	queue_redraw()


func has_patches() -> bool:
	return not _patches.is_empty()


## A bolt that strikes `x` to `x + width` after a warning of
## [constant WARNING_DURATION] s plus [member warning_bonus], or at the next
## update if it was `warned` some other way (aimed lightning).
func add_strike(x: float, width: float, warned := false) -> void:
	var warning := WARNING_DURATION + warning_bonus
	var elapsed := warning if warned else 0.0
	_strikes.append({
		"x": x, "width": width, "elapsed": elapsed, "warning": warning, "struck": false,
		"bolt": _make_bolt(x, width),
	})


## Shows the aimed lightning marker centred on `x`: following the nut
## ("track"), stopped ("lock") or gone (""). `progress` runs from 0 to 1.
func set_hunter(phase: String, x: float, width: float, progress: float) -> void:
	_hunter_phase = phase
	_hunter_x = x
	_hunter_width = width
	_hunter_progress = progress


func add_patch(x: float, width: float) -> void:
	_patches.append({
		"x": x - 10.0,
		"width": width + 20.0,
		"lifespan": PATCH_LIFESPAN,
		"embers": [],
		"ember_timer": 0.0,
	})


## Returns true when the player's horizontal span overlaps a burning patch.
func is_over_patch(rect: Rect2) -> bool:
	for patch in _patches:
		if rect.position.x + rect.size.x > patch["x"] and rect.position.x < patch["x"] + patch["width"]:
			return true
	return false


## Advances hazards and returns the horizontal spans that struck this frame.
func update(delta: float) -> Array[Vector2]:
	_time += delta
	var hits: Array[Vector2] = []
	for strike in _strikes:
		if not strike["struck"] and strike["elapsed"] >= strike["warning"]:
			strike["struck"] = true
			Sfx.play_lightning_strike()
			hits.append(Vector2(strike["x"], strike["x"] + strike["width"]))
			continue
		strike["elapsed"] += delta
		if not strike["struck"] and strike["elapsed"] >= strike["warning"]:
			strike["struck"] = true
			Sfx.play_lightning_strike()
			hits.append(Vector2(strike["x"], strike["x"] + strike["width"]))
	_strikes = _strikes.filter(
		func(strike): return strike["elapsed"] < strike["warning"] + STRIKE_VISIBLE
	)

	for patch in _patches:
		patch["lifespan"] -= delta
		_update_embers(patch, delta)
	_patches = _patches.filter(func(patch): return patch["lifespan"] > 0.0)

	queue_redraw()
	return hits


## Embers are respawned on a fixed timer instead of inside [method _draw], so they
## flicker at the same rate no matter what the display refresh rate is.
func _update_embers(patch: Dictionary, delta: float) -> void:
	patch["ember_timer"] -= delta
	if patch["ember_timer"] > 0.0:
		return
	patch["ember_timer"] = EMBER_INTERVAL
	var embers: Array = patch["embers"]
	if embers.size() >= MAX_EMBERS:
		embers.remove_at(0)
	embers.append({
		"position": Vector2(
			patch["x"] + randf() * patch["width"], Consts.GROUND_Y + randf() * 8.0 - 4.0
		),
		"radius": randf() * 2.0 + 1.0,
		"hot": randf() < 0.5,
	})


## A jagged bolt from the top of the screen to the middle of the strike zone:
## short straight segments that keep changing direction, plus a few forks.
## Only looks, so it uses the global random generator.
func _make_bolt(x: float, width: float) -> Dictionary:
	var center := x + width * 0.5
	var main := PackedVector2Array([Vector2(center + randf_range(-0.4, 0.4) * width, 0.0)])
	var offset := main[0].x - center
	var side := 1.0 if randf() < 0.5 else -1.0
	var y := 0.0
	var bottom := Consts.GROUND_Y - 22.0
	while y < bottom:
		y = minf(y + randf_range(16.0, 42.0), bottom)
		if randf() < 0.75:
			side = -side
		# The bolt may wander less the closer it gets to where it strikes.
		var limit := width * (1.0 - 0.75 * y / Consts.GROUND_Y)
		offset = clampf(offset + side * randf_range(8.0, 26.0), -limit, limit)
		main.append(Vector2(center + offset, y))
	main.append(Vector2(center, Consts.GROUND_Y))

	var forks: Array[PackedVector2Array] = []
	for i in randi_range(1, 3):
		var start := main[randi_range(2, maxi(2, int(main.size() * 0.6)))]
		var direction := 1.0 if randf() < 0.5 else -1.0
		var fork := PackedVector2Array([start])
		var point := start
		for j in randi_range(3, 5):
			point += Vector2(direction * randf_range(8.0, 24.0) + randf_range(-6.0, 6.0), randf_range(14.0, 30.0))
			fork.append(point)
		forks.append(fork)
	return {"main": main, "forks": forks}


## Brightness of a bolt `time` seconds after it struck: a flash, a short dip
## and a second flash, then it fades, like a real lightning stroke.
func _bolt_alpha(time: float) -> float:
	if time < 0.07:
		return 1.0
	if time < 0.11:
		return 0.35
	if time < 0.16:
		return 1.0
	return clampf(1.0 - (time - 0.16) / (STRIKE_VISIBLE - 0.16), 0.0, 1.0)


func _draw() -> void:
	# Burning patches redraw every frame and a meteor shower leaves many, so
	# they are quads and triangles, which batch, grouped by kind: scorch marks,
	# then flame tongues, then embers.
	for patch in _patches:
		var alpha := _patch_alpha(patch)
		var center := Vector2(patch["x"] + patch["width"] * 0.5, Consts.GROUND_Y + 4.0)
		_draw_ellipse(center, Vector2(patch["width"] * 0.5, 8.0), Color(0.23, 0.18, 0.13, alpha))
		_draw_ellipse(center, Vector2(patch["width"] * 0.38, 5.0), Color(0.45, 0.12, 0.05, alpha * 0.8))
	var no_uvs := PackedVector2Array()
	for patch in _patches:
		var alpha := _patch_alpha(patch)
		var outer := PackedColorArray([Color(0.98, 0.45, 0.09, alpha * 0.9)])
		var inner := PackedColorArray([Color(1.0, 0.9, 0.4, alpha)])
		# Flickering flame tongues along the scorched strip.
		var tongues := int(patch["width"] / 9.0)
		for i in tongues:
			var x: float = patch["x"] + (i + 0.5) * patch["width"] / tongues
			var height := (6.0 + 5.0 * sin(_time * 14.0 + i * 1.7)) * alpha
			var base := Consts.GROUND_Y + 2.0
			draw_primitive(
				PackedVector2Array([Vector2(x - 3.5, base), Vector2(x + 3.5, base), Vector2(x, base - height)]),
				outer, no_uvs
			)
			draw_primitive(
				PackedVector2Array([Vector2(x - 1.8, base), Vector2(x + 1.8, base), Vector2(x, base - height * 0.55)]),
				inner, no_uvs
			)
	for patch in _patches:
		var alpha := _patch_alpha(patch)
		for ember in patch["embers"]:
			var ember_color := Color8(254, 240, 138) if ember["hot"] else Color8(249, 115, 22)
			_draw_ellipse(ember["position"], Vector2.ONE * ember["radius"], Color(ember_color, alpha))

	for strike in _strikes:
		if strike["struck"]:
			var alpha := _bolt_alpha(strike["elapsed"] - strike["warning"])
			var main: PackedVector2Array = strike["bolt"]["main"]
			for fork in strike["bolt"]["forks"]:
				draw_polyline(fork, Color(0.6, 0.8, 1.0, 0.2 * alpha), 7.0, true)
				draw_polyline(fork, Color(0.9, 0.95, 1.0, 0.85 * alpha), 1.6, true)
			draw_polyline(main, Color(0.6, 0.8, 1.0, 0.22 * alpha), 16.0, true)
			draw_polyline(main, Color(0.8, 0.9, 1.0, 0.6 * alpha), 6.0, true)
			draw_polyline(main, Color(1, 1, 1, alpha), 2.5, true)
			_draw_ellipse(Vector2(main[main.size() - 1].x, Consts.GROUND_Y), Vector2(28, 7), Color(1, 1, 0.85, 0.7 * alpha))
		else:
			var progress: float = strike["elapsed"] / strike["warning"]
			var pulse: float = 0.15 + absf(sin(progress * PI * 6.0)) * 0.25
			var rect := Rect2(strike["x"], 0.0, strike["width"], Consts.GROUND_Y)
			var top := Color(1.0, 0.9, 0.3, pulse * 0.35)
			var bottom := Color(1.0, 0.9, 0.3, pulse)
			draw_polygon(
				PackedVector2Array([rect.position, Vector2(rect.end.x, 0), rect.end, Vector2(rect.position.x, rect.end.y)]),
				PackedColorArray([top, top, bottom, bottom])
			)
			# A shrinking target marker on the ground shows where it will hit.
			var marker := Vector2(rect.get_center().x, Consts.GROUND_Y)
			_draw_ellipse(marker, Vector2(rect.size.x * (1.2 - progress * 0.6), 6.0), Color(1.0, 0.85, 0.2, 0.25 + progress * 0.5))


	if _hunter_phase != "":
		_draw_hunter()


## A crosshair on the ground under a thin column of light: orange while it
## follows the nut, red and pulsing fast once it has stopped.
func _draw_hunter() -> void:
	var locked := _hunter_phase == "lock"
	var color := Color8(239, 68, 68) if locked else Color8(251, 146, 60)
	var pulse := 0.5 + 0.5 * absf(sin(_time * (22.0 if locked else 8.0)))
	var half := _hunter_width * 0.5
	var alpha := (0.12 + 0.18 * _hunter_progress) * (0.6 + 0.4 * pulse)
	var column := Rect2(_hunter_x - half, 0.0, _hunter_width, Consts.GROUND_Y)
	var top := Color(color, 0.0)
	var bottom := Color(color, alpha)
	draw_polygon(
		PackedVector2Array([column.position, Vector2(column.end.x, 0), column.end, Vector2(column.position.x, column.end.y)]),
		PackedColorArray([top, top, bottom, bottom])
	)
	var ground := Vector2(_hunter_x, Consts.GROUND_Y)
	var radius := half * (1.3 - 0.4 * _hunter_progress) if not locked else half * 0.9
	var ring := PackedVector2Array()
	for i in 25:
		var angle := TAU * i / 24.0
		ring.append(ground + Vector2(cos(angle) * radius, sin(angle) * radius * 0.28))
	draw_polyline(ring, Color(color, 0.55 + 0.45 * pulse), 3.0, true)
	for side in [-1.0, 1.0]:
		draw_line(ground + Vector2(side * (radius + 8.0), 0), ground + Vector2(side * (radius - 8.0), 0), Color(color, 0.9), 3.0, true)


func _patch_alpha(patch: Dictionary) -> float:
	return minf(1.0, patch["lifespan"] / 1.0)


func _draw_ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	ParticleField.draw_dot(self, center, radius, color)
