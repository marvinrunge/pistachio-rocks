extends Node2D
## Weather hazards drawn in front of the play field: lightning and meteor fires.

const WARNING_DURATION := 1.2
const STRIKE_VISIBLE := 0.12
## The web build starts patches at 3 s but ages them twice per frame, so they
## really burn for 1.5 s. The port uses the effective duration.
const PATCH_LIFESPAN := 1.5
const EMBER_INTERVAL := 0.06
const MAX_EMBERS := 6

var _strikes: Array[Dictionary] = []
var _patches: Array[Dictionary] = []
var _time := 0.0


func clear() -> void:
	_strikes.clear()
	_patches.clear()
	queue_redraw()


func clear_strikes() -> void:
	_strikes.clear()
	queue_redraw()


func clear_patches() -> void:
	_patches.clear()
	queue_redraw()


func has_patches() -> bool:
	return not _patches.is_empty()


func add_strike(x: float, width: float) -> void:
	_strikes.append({"x": x, "width": width, "elapsed": 0.0, "struck": false, "bolt": _make_bolt(x, width)})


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
		strike["elapsed"] += delta
		if not strike["struck"] and strike["elapsed"] >= WARNING_DURATION:
			strike["struck"] = true
			Sfx.play_lightning_strike()
			hits.append(Vector2(strike["x"], strike["x"] + strike["width"]))
	_strikes = _strikes.filter(
		func(strike): return strike["elapsed"] < WARNING_DURATION + STRIKE_VISIBLE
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


func _make_bolt(x: float, width: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var center := x + width * 0.5
	var segments := 12
	for i in segments + 1:
		var t := float(i) / float(segments)
		var jitter := 0.0 if i == 0 or i == segments else (randf() - 0.5) * width
		points.append(Vector2(center + jitter, Consts.GROUND_Y * t))
	return points


func _draw() -> void:
	for patch in _patches:
		var alpha: float = minf(1.0, patch["lifespan"] / 1.0)
		var center := Vector2(patch["x"] + patch["width"] * 0.5, Consts.GROUND_Y + 4.0)
		_draw_ellipse(center, Vector2(patch["width"] * 0.5, 8.0), Color(0.23, 0.18, 0.13, alpha))
		_draw_ellipse(center, Vector2(patch["width"] * 0.38, 5.0), Color(0.45, 0.12, 0.05, alpha * 0.8))
		# Flickering flame tongues along the scorched strip.
		var tongues := int(patch["width"] / 9.0)
		for i in tongues:
			var x: float = patch["x"] + (i + 0.5) * patch["width"] / tongues
			var height := (6.0 + 5.0 * sin(_time * 14.0 + i * 1.7)) * alpha
			var base := Consts.GROUND_Y + 2.0
			draw_colored_polygon(
				PackedVector2Array([Vector2(x - 3.5, base), Vector2(x + 3.5, base), Vector2(x, base - height)]),
				Color(0.98, 0.45, 0.09, alpha * 0.9)
			)
			draw_colored_polygon(
				PackedVector2Array([Vector2(x - 1.8, base), Vector2(x + 1.8, base), Vector2(x, base - height * 0.55)]),
				Color(1.0, 0.9, 0.4, alpha)
			)
		for ember in patch["embers"]:
			var ember_color := Color8(254, 240, 138) if ember["hot"] else Color8(249, 115, 22)
			draw_circle(ember["position"], ember["radius"], Color(ember_color, alpha))

	for strike in _strikes:
		if strike["struck"]:
			var bolt: PackedVector2Array = strike["bolt"]
			draw_polyline(bolt, Color(0.6, 0.8, 1.0, 0.25), 18.0, true)
			draw_polyline(bolt, Color(0.8, 0.9, 1.0, 0.6), 7.0, true)
			draw_polyline(bolt, Color(1, 1, 1, 1), 2.5, true)
			_draw_ellipse(Vector2(bolt[bolt.size() - 1].x, Consts.GROUND_Y), Vector2(28, 7), Color(1, 1, 0.85, 0.7))
		else:
			var progress: float = strike["elapsed"] / WARNING_DURATION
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


func _draw_ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 20:
		var angle := TAU * i / 20.0
		points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	draw_colored_polygon(points, color)
