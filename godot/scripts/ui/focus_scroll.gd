class_name FocusScroll
extends ScrollContainer
## A scroll list that keyboard and gamepad players can move through: it scrolls
## the focused control into view together with its focus outline, which the
## theme draws outside the control (Godot's own `follow_focus` only brings the
## control itself into view, so the outline would be cut off).
##
## Put the list's content into a MarginContainer with [constant PADDING] on
## every side, so the outline also fits at the ends and sides of the list.

## Room for the focus outline around a control: the theme's focus style reaches
## 3 px outside, plus a little air.
const PADDING := 6


func _ready() -> void:
	follow_focus = false
	get_viewport().gui_focus_changed.connect(_on_focus_changed)


func _on_focus_changed(control: Control) -> void:
	if not is_ancestor_of(control) or not is_visible_in_tree():
		return
	# Freshly built rows get their size during the next layout pass.
	await get_tree().process_frame
	if is_instance_valid(control) and control.has_focus():
		reveal(control)


## Scrolls just far enough to show `control` with room for its outline.
func reveal(control: Control) -> void:
	var view := get_global_rect()
	var v_bar := get_v_scroll_bar()
	if v_bar.visible:
		view.size.x -= v_bar.size.x
	var h_bar := get_h_scroll_bar()
	if h_bar.visible:
		view.size.y -= h_bar.size.y
	var target := control.get_global_rect().grow(PADDING)
	if vertical_scroll_mode != SCROLL_MODE_DISABLED:
		scroll_vertical += _shift(target.position.y, target.end.y, view.position.y, view.end.y)
	if horizontal_scroll_mode != SCROLL_MODE_DISABLED:
		scroll_horizontal += _shift(target.position.x, target.end.x, view.position.x, view.end.x)


## How far to scroll so that `start`..`end` lies inside `view_start`..`view_end`.
## A target larger than the view keeps its start in view.
static func _shift(start: float, end: float, view_start: float, view_end: float) -> int:
	if start < view_start:
		return floori(start - view_start)
	if end > view_end:
		return mini(ceili(end - view_end), floori(start - view_start))
	return 0
