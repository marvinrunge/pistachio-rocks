extends Node2D
## A Guardian Orb circling the nut (see `game.gd`). It glows while it is ready
## and shows a ring filling up while it recharges after smashing a rock.

const COLOR := Color("a3e635")
const GLOW := Color(0.78, 0.95, 0.45)

## The orb's hit radius in px.
var radius := 9.0
## 1 when the orb is ready, less while it recharges.
var ready_share := 1.0:
	set(value):
		value = clampf(value, 0.0, 1.0)
		# Exact: a share a hair below 1 must still turn into the ready glow.
		if value != ready_share:
			ready_share = value
			queue_redraw()


func _draw() -> void:
	if ready_share >= 1.0:
		draw_circle(Vector2.ZERO, radius * 2.0, Color(GLOW, 0.14))
		draw_circle(Vector2.ZERO, radius * 1.4, Color(GLOW, 0.3))
		draw_circle(Vector2.ZERO, radius, COLOR)
		draw_circle(Vector2.ZERO, radius, Color(0.16, 0.3, 0.05, 0.9), false, 2.0, true)
		draw_circle(Vector2(-radius, -radius) * 0.32, radius * 0.32, Color(1, 1, 1, 0.75))
		return
	draw_circle(Vector2.ZERO, radius * 0.55, Color(COLOR, 0.4))
	draw_arc(Vector2.ZERO, radius, -PI * 0.5, -PI * 0.5 + TAU * ready_share, 24, Color(GLOW, 0.8), 2.0, true)
