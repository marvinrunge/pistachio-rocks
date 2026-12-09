extends Node2D
## Damage numbers, heal numbers and floating score popups drawn in world space.

const RISE_SPEED := 20.0

var _labels: Array[Dictionary] = []
var _font: Font


func clear() -> void:
	_labels.clear()
	queue_redraw()


func add(text: String, position_: Vector2, color: Color, lifespan := 1.0, font_size := 18) -> void:
	# Stack popups that spawn on top of a fresh one (e.g. "+2" heal and "-3"
	# damage in the same frame) so they stay readable.
	for _attempt in 4:
		var blocked := false
		for label in _labels:
			var age: float = label["max_lifespan"] - label["lifespan"]
			var offset: Vector2 = label["position"] - position_
			if age < 0.35 and absf(offset.x) < 36.0 and absf(offset.y) < 16.0:
				blocked = true
				break
		if not blocked:
			break
		position_.y -= 18.0
	_labels.append({
		"text": text,
		"position": position_,
		"color": color,
		"lifespan": lifespan,
		"max_lifespan": lifespan,
		"font_size": font_size,
	})


func add_score(amount: int, position_: Vector2, golden: bool) -> void:
	add(
		"+%d" % amount,
		position_,
		Color8(251, 191, 36) if golden else Color.WHITE,
		1.0,
		26 if golden else 18
	)


func update(delta: float) -> void:
	var alive: Array[Dictionary] = []
	for label in _labels:
		label["lifespan"] -= delta
		if label["lifespan"] <= 0.0:
			continue
		label["position"].y -= RISE_SPEED * delta
		alive.append(label)
	_labels = alive
	queue_redraw()


func _draw() -> void:
	if _font == null:
		var theme := ThemeDB.get_project_theme()
		_font = theme.get_font("font", "HeaderLabel") if theme else ThemeDB.fallback_font
	for label in _labels:
		var color: Color = label["color"]
		var life: float = clampf(label["lifespan"] / label["max_lifespan"], 0.0, 1.0)
		color.a *= life
		var size: int = label["font_size"]
		# Pop in slightly larger, then settle.
		var age: float = label["max_lifespan"] - label["lifespan"]
		size = int(size * (1.0 + maxf(0.0, 0.25 - age) * 1.6))
		var width := _font.get_string_size(label["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var origin: Vector2 = label["position"] - Vector2(width * 0.5, 0.0)
		draw_string_outline(_font, origin, label["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0, 0, 0, color.a * 0.75))
		draw_string(_font, origin, label["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
