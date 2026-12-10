extends Control
## Reusable text screen used for "How To Play" and "About".

signal back_pressed


func _ready() -> void:
	%BackButton.pressed.connect(func():
		Sfx.play_ui_select()
		back_pressed.emit())
	var bold := get_theme_font("font", "HeaderLabel")
	%Body.add_theme_font_override("bold_font", bold)


## Lays the text out for [param room] UI pixels (see `main.gd`): the text area
## takes the room there is, between a narrow phone and the full panel.
func fit(room: Vector2) -> void:
	var scroll: ScrollContainer = %Body.get_parent()
	var column: Control = $Center/Column
	var chrome := column.get_combined_minimum_size().y - scroll.custom_minimum_size.y
	scroll.custom_minimum_size = Vector2(
		clampf(room.x - 80.0, 320.0, 640.0), clampf(room.y - chrome - 40.0, 200.0, 560.0)
	)


## `body` may use BBCode, e.g. [b]bold[/b] or [color=...].
func show_content(title: String, body: String) -> void:
	%Title.text = title
	%Body.text = body
	%Body.get_parent().scroll_vertical = 0
	%BackButton.grab_focus.call_deferred()
