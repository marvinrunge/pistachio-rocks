extends SceneTree
## Renders the boot splash `theme/splash.png`: the pistachio and the PISTACHIO title
## of the start screen, on the blue the start screen's sky begins with.
##
## The title needs a renderer, so run it with a display (from the repository
## root, after changing the artwork, the title style or this script):
##     xvfb-run -a godot --path godot --rendering-driver opengl3 -s res://tools/make_splash.gd
##
## The image is square and opaque, with the logo across its middle half. The
## boot splash (stretch mode Keep) and the web loading screen fit it to the
## screen, so the logo is neither cut off nor huge on any screen shape, and the
## background blends into `application/boot_splash/bg_color`, which must be
## [constant BACKGROUND] (the web build and the PWA use it too, see
## `export_presets.cfg`).

const SIZE := 1536
const BACKGROUND := Color8(66, 112, 172)
## The start screen's logo (`start_screen.tscn`) drawn this many times bigger.
const SCALE := 2.4
const NUT_HEIGHT := 112.0
const NUT_OPEN := 0.12
const GAP := 8.0
const OUT := "res://theme/splash.png"


func _initialize() -> void:
	_render()


func _render() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(SIZE, SIZE)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)

	var background := ColorRect.new()
	background.color = BACKGROUND
	background.size = Vector2(SIZE, SIZE)
	viewport.add_child(background)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(GAP * SCALE))
	viewport.add_child(column)

	var nut := NutPortrait.new()
	nut.open = NUT_OPEN
	nut.custom_minimum_size = Vector2(0.0, NUT_HEIGHT * SCALE)
	column.add_child(nut)

	var title := Label.new()
	title.theme_type_variation = &"TitleLabel"
	title.text = "PISTACHIO"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	# Theme lookups work once the nodes are in the tree.
	await process_frame
	# The theme's sizes, scaled: the font is drawn at full size, not stretched.
	title.add_theme_font_size_override("font_size", roundi(title.get_theme_font_size("font_size") * SCALE))
	for constant in ["outline_size", "shadow_offset_y"]:
		title.add_theme_constant_override(constant, roundi(title.get_theme_constant(constant) * SCALE))
	# The game imports the artwork small; render it at the size it is drawn.
	var height := NUT_HEIGHT * SCALE
	nut._seed = _svg_texture("seed", height)
	nut._left = _svg_texture("shell-left", height)
	nut._right = _svg_texture("shell-right", height)
	nut.queue_redraw()
	await process_frame
	column.reset_size()
	column.position = ((Vector2(SIZE, SIZE) - column.size) * 0.5).round()

	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	var error := image.save_png(ProjectSettings.globalize_path(OUT))
	if error != OK:
		printerr("Could not write %s: %s" % [OUT, error_string(error)])
		quit(1)
		return
	print("Wrote %s (%d x %d), logo %s" % [OUT, SIZE, SIZE, Rect2(column.position, column.size)])
	quit()


## A part of the pistachio rendered from its SVG at [param height] pixels.
func _svg_texture(part: String, height: float) -> ImageTexture:
	var svg := FileAccess.get_file_as_string("res://assets/%s-%s.svg" % [Characters.DEFAULT_ID, part])
	var natural := Image.new()
	natural.load_svg_from_string(svg, 1.0)
	var image := Image.new()
	image.load_svg_from_string(svg, height / natural.get_height())
	return ImageTexture.create_from_image(image)
