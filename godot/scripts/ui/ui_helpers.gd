class_name Ui
extends RefCounted
## Small helpers shared by the UI screens.


## Removes and frees every child of [param parent] immediately.
##
## [method Node.queue_free] alone is deferred, so freshly rebuilt lists would
## briefly contain both the old and the new children.
static func clear_children(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


## Loads an icon from `res://assets/icons/`.
static func icon(name: String) -> Texture2D:
	var path := "res://assets/icons/%s.svg" % name
	if not ResourceLoader.exists(path):
		return null
	return load(path)


## A fixed-size icon for use inside containers.
static func icon_rect(name: String, size: float) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = icon(name)
	rect.custom_minimum_size = Vector2(size, size)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## A label with an optional size and colour, ignoring the mouse.
static func label(text: String, size: int = 0, color: Color = Color.TRANSPARENT) -> Label:
	var result := Label.new()
	result.text = text
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if size > 0:
		result.add_theme_font_size_override("font_size", size)
	if color.a > 0.0:
		result.add_theme_color_override("font_color", color)
	return result


## An icon followed by a label, used for stat chips and table cells.
static func icon_label(icon_name: String, text: String, size: int = 16, color: Color = Color.TRANSPARENT) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	row.add_child(icon_rect(icon_name, size + 6))
	var text_label := label(text, size, color)
	text_label.name = "Text"
	row.add_child(text_label)
	return row


## Gives keyboard and gamepad users a starting point on a freshly shown screen.
static func focus_first(root: Node) -> void:
	var target := _find_focusable(root)
	if target:
		target.grab_focus.call_deferred()


static func _find_focusable(node: Node) -> Control:
	if node is Control and node.focus_mode == Control.FOCUS_ALL and node.is_visible_in_tree():
		if not (node is BaseButton and node.disabled):
			return node
	for child in node.get_children():
		var found := _find_focusable(child)
		if found:
			return found
	return null


## "Year 2, Month 3" style survival time for summaries and tables.
## Whole numbers without decimals, anything else with one ("37.5").
static func number(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return String.num(value, 1)


static func survival_text(year: int, month: int) -> String:
	var parts := PackedStringArray()
	if year > 0:
		parts.append("%d year%s" % [year, "" if year == 1 else "s"])
	if month > 0 or year == 0:
		parts.append("%d month%s" % [month, "" if month == 1 else "s"])
	return " ".join(parts)


## Switches between windowed and full screen mode (desktop and web).
static func toggle_fullscreen() -> void:
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
