extends Node2D
## Healing fountains, the reward for completing the Rain Dancer achievement.

const WIDTH := 60.0
const HEIGHT := 100.0
const HEAL_RATE := 5.0
const BASIN_HEIGHT := 14.0

var _fountains: Array[Dictionary] = []
var _time := 0.0


func clear() -> void:
	_fountains.clear()
	queue_redraw()


## Spawns a fountain at `x`, or tops up the existing one.
func add(x: float, capacity: float) -> void:
	if _fountains.is_empty():
		_fountains.append({
			"x": x - WIDTH * 0.5,
			"capacity": capacity,
			"max_capacity": capacity,
		})
	else:
		_fountains[0]["capacity"] += capacity
		_fountains[0]["max_capacity"] += capacity
	queue_redraw()


## Moves a fountain back inside a field that got narrower.
func keep_inside(width: float) -> void:
	for fountain in _fountains:
		fountain["x"] = clampf(fountain["x"], 0.0, maxf(0.0, width - WIDTH))
	queue_redraw()


## Returns how much health the player standing at `player_rect` may drain.
##
## Only horizontal overlap counts, so the nut can also drink mid-jump, and a
## fountain only gives away what actually heals (`missing` HP), never more.
func drain(player_rect: Rect2, delta: float, missing: float) -> float:
	_time += delta
	queue_redraw()
	if _fountains.is_empty() or missing <= 0.0:
		return 0.0
	var available := 0.0
	for fountain in _fountains:
		var left: float = fountain["x"]
		if player_rect.end.x <= left or player_rect.position.x >= left + WIDTH:
			continue
		var amount: float = minf(minf(HEAL_RATE * delta, fountain["capacity"]), missing - available)
		if amount <= 0.0:
			continue
		fountain["capacity"] -= amount
		available += amount
	_fountains = _fountains.filter(func(fountain): return fountain["capacity"] > 0.001)
	return available


func _draw() -> void:
	for fountain in _fountains:
		var x: float = fountain["x"]
		var ratio: float = clampf(fountain["capacity"] / maxf(fountain["max_capacity"], 0.001), 0.0, 1.0)
		var column_height := HEIGHT * ratio
		var top := Consts.GROUND_Y - BASIN_HEIGHT - column_height
		var center := x + WIDTH * 0.5

		# Soft glow so the fountain reads as a pickup from across the field.
		draw_circle(Vector2(center, Consts.GROUND_Y - BASIN_HEIGHT - column_height * 0.5),
			WIDTH * 0.6, Color(0.4, 1.0, 1.0, 0.08))

		# Water column with a wobbling edge and a bright core.
		var wobble := sin(_time * 8.0) * 2.0
		# Keep the shoulders inside the column while it is still short.
		var shoulder := minf(8.0, column_height * 0.5)
		var column := PackedVector2Array([
			Vector2(center - WIDTH * 0.18, Consts.GROUND_Y - BASIN_HEIGHT),
			Vector2(center - WIDTH * 0.12 + wobble, top + shoulder),
			Vector2(center, top),
			Vector2(center + WIDTH * 0.12 - wobble, top + shoulder),
			Vector2(center + WIDTH * 0.18, Consts.GROUND_Y - BASIN_HEIGHT),
		])
		if column_height > 2.0:
			draw_colored_polygon(column, Color(0.2, 0.85, 1.0, 0.55))
			draw_line(Vector2(center, top + 6.0), Vector2(center, Consts.GROUND_Y - BASIN_HEIGHT),
				Color(0.85, 1.0, 1.0, 0.7), 3.0)
			# Droplets arcing out of the top and back into the basin.
			for i in 6:
				var t := fmod(_time * 0.9 + i / 6.0, 1.0)
				var side := -1.0 if i % 2 == 0 else 1.0
				var drop := Vector2(
					center + side * t * WIDTH * 0.42,
					top + (t * t * 2.0 - t) * 30.0 + t * (column_height + 4.0)
				)
				draw_circle(drop, 2.2 * (1.0 - t * 0.5), Color(0.75, 1.0, 1.0, 0.9))

		# Stone basin with a rim highlight.
		var basin := Rect2(x, Consts.GROUND_Y - BASIN_HEIGHT, WIDTH, BASIN_HEIGHT)
		draw_rect(basin, Color8(100, 116, 139), true)
		draw_rect(Rect2(x - 3.0, basin.position.y - 3.0, WIDTH + 6.0, 5.0), Color8(148, 163, 184), true)
		draw_rect(Rect2(x + 4.0, basin.position.y + 5.0, WIDTH - 8.0, 3.0), Color8(71, 85, 105), true)
		draw_rect(Rect2(x - 3.0, basin.position.y - 3.0, WIDTH + 6.0, BASIN_HEIGHT + 3.0),
			Color8(51, 65, 85), false, 1.5)
