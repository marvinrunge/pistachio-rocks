extends SceneTree
## Renders the TV art: the Android TV launcher banner, which the Android
## export puts into the app (`addons/android_tv/`), and the pictures the
## stores ask for when an app runs on TVs.
##
## The pictures need a renderer, so run it with a display (from the repository
## root, after changing the artwork, the scenery or this script):
##     xvfb-run -a -s "-screen 0 2048x1280x24" godot --path godot \
##         --rendering-driver opengl3 --fixed-fps 60 -s res://tools/make_store_art.gd
##
## It writes:
## - `platform/android/tv_banner.png` (320 × 180): the banner Android TV and
##   Fire TV show in their app rows. Committed: the export reads it.
## - `builds/store/` (not committed): `tv_banner_1280x720.png` (Google Play's TV
##   banner and Amazon's Fire TV app icon), `feature_graphic_1024x500.png`
##   (Google Play), `icon_512.png` and `icon_114.png` (store icons, from the
##   iOS icon that `tools/make_icons.gd` renders), `tv_background_1920x1080.png`
##   (Amazon's Fire TV background) and five TV screenshots at 1920 × 1080,
##   taken in TV mode as a Fire TV shows the game.

const BANNER := "res://platform/android/tv_banner.png"
const STORE := "res://builds/store"
const BANNER_SIZE := Vector2i(1280, 720)
const FEATURE_SIZE := Vector2i(1024, 500)
const ICON := "res://platform/ios/app_icon_1024.png"
const TV_SIZE := Vector2i(1920, 1080)
## A 1080p TV draws two pixels per density-independent pixel.
const TV_DP_PER_PIXEL := 0.5

var _fit: Node
var _main: Node
var _game: Node2D
var _had_save := false
var _save_backup := PackedByteArray()


func _initialize() -> void:
	_had_save = FileAccess.file_exists("user://savegame.cfg")
	if _had_save:
		_save_backup = FileAccess.get_file_as_bytes("user://savegame.cfg")
	root.get_node("Leaderboard").base_url = ""
	_fit = root.get_node("ScreenFit")
	_fit.tv = true
	_fit.dp_override = TV_DP_PER_PIXEL
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	_game = _main.get_node("Game")
	_run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(STORE))
	# Kept out of the project: Godot would import the pictures and export them.
	FileAccess.open(STORE + "/.gdignore", FileAccess.WRITE)
	await _frames(2)
	_prepare_save()

	# The banner: the start screen's logo on the spring meadow.
	await _resize(BANNER_SIZE)
	_main._show_start()
	_main.get_node("Screens").visible = false
	var logo := await _add_logo(1.0)
	await _frames(30)
	var banner := await _capture()
	_save(banner, STORE + "/tv_banner_1280x720.png")
	var small := banner.duplicate()
	small.resize(320, 180, Image.INTERPOLATE_LANCZOS)
	_save(small, BANNER)
	logo.queue_free()

	# Google Play's feature graphic: the same, wider.
	await _resize(FEATURE_SIZE)
	logo = await _add_logo(1.0)
	await _frames(30)
	_save(await _capture(), STORE + "/feature_graphic_1024x500.png")
	logo.queue_free()

	var icon := Image.load_from_file(ProjectSettings.globalize_path(ICON))
	for size in [512, 114]:
		var copy := icon.duplicate()
		copy.convert(Image.FORMAT_RGB8)
		copy.resize(size, size, Image.INTERPOLATE_LANCZOS)
		_save(copy, STORE + "/icon_%d.png" % size)

	# The backdrop alone, for Amazon's Fire TV background.
	await _resize(TV_SIZE)
	await _frames(30)
	_save(await _capture(), STORE + "/tv_background_1920x1080.png")
	_main.get_node("Screens").visible = true

	# Screenshots as a TV shows the game.
	_main._show_start()
	await _frames(30)
	_save(await _capture(), STORE + "/tv_screenshot_1_start.png")

	_main._on_start_action("CharacterButton")
	await _frames(30)
	_save(await _capture(), STORE + "/tv_screenshot_2_nuts.png")

	await _play("summer", "", 5, 420)
	_save(await _capture(), STORE + "/tv_screenshot_3_play.png")
	await _play("winter", "blizzard", 12, 420)
	_save(await _capture(), STORE + "/tv_screenshot_4_blizzard.png")

	var choices: Array = []
	_game.level_up.connect(func(list: Array) -> void: choices = list, CONNECT_ONE_SHOT)
	_game.time_in_month = Consts.MONTH_DURATION - 0.05
	for i in 60:
		await process_frame
		if not choices.is_empty():
			break
	await create_timer(_main.get_node("%LevelUpScreen").INPUT_GRACE + 0.2).timeout
	_save(await _capture(), STORE + "/tv_screenshot_5_skills.png")

	_game.stop()
	_restore_save()
	_fit.tv = false
	quit()


## Starts a run at [param month] with the scenery of [param season] and
## [param event], and lets it play for [param frames] frames while a simple
## bot dodges and the nut cannot die.
func _play(season: String, event: String, month: int, frames: int) -> void:
	_main._show_start()
	_main._start_run()
	_game.month_counter = month
	var direction := 1
	for i in frames:
		_game.season = season
		_game.current_event = event
		_game.time_in_month = 4.0
		_game.player.health = _game.player.max_health
		if i % 50 == 0:
			direction = -direction
			Input.action_release("move_left" if direction > 0 else "move_right")
			Input.action_press("move_right" if direction > 0 else "move_left")
		if i % 37 == 0:
			Input.action_press("jump")
		elif i % 37 == 3:
			Input.action_release("jump")
		await physics_frame
	for action in ["move_left", "move_right", "jump"]:
		Input.action_release(action)
	await _frames(2)


## The start screen's logo (nut and title), centred on the screen and drawn
## [param scale] times its size on the banner.
func _add_logo(scale: float) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 50
	root.add_child(layer)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", roundi(36 * scale))
	layer.add_child(row)
	var nut := NutPortrait.new()
	nut.open = 0.12
	nut.custom_minimum_size = Vector2(190, 260) * scale
	row.add_child(nut)
	var title := Label.new()
	title.theme_type_variation = &"TitleLabel"
	title.text = "PISTACHIO"
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(title)
	# Theme lookups work once the nodes are in the tree.
	await process_frame
	var font_size := roundi(128 * scale)
	var factor := float(font_size) / title.get_theme_font_size("font_size")
	title.add_theme_font_size_override("font_size", font_size)
	for constant in ["outline_size", "shadow_offset_y"]:
		title.add_theme_constant_override(constant, roundi(title.get_theme_constant(constant) * factor))
	for part in ["seed", "shell-left", "shell-right"]:
		var texture := _svg_texture(part, 260.0 * scale)
		match part:
			"seed": nut._seed = texture
			"shell-left": nut._left = texture
			_: nut._right = texture
	nut.queue_redraw()
	await _frames(2)
	row.reset_size()
	# The layer works in the stretched view's units, not in pixels.
	row.position = ((root.get_visible_rect().size - row.size) * 0.5).round()
	return layer


func _svg_texture(part: String, height: float) -> ImageTexture:
	var svg := FileAccess.get_file_as_string("res://assets/%s-%s.svg" % [Characters.DEFAULT_ID, part])
	var natural := Image.new()
	natural.load_svg_from_string(svg, 1.0)
	var image := Image.new()
	image.load_svg_from_string(svg, height / natural.get_height())
	return ImageTexture.create_from_image(image)


## Some nuts unlocked, so the nut menu shows both kinds of cards.
func _prepare_save() -> void:
	var save_data := root.get_node("SaveData")
	save_data._config = ConfigFile.new()
	save_data.record_run({"month_reached": 5, "rocks_destroyed": 60, "drops_collected": 40})


func _resize(size: Vector2i) -> void:
	root.size = size
	_fit.refresh()
	await _frames(3)


func _capture() -> Image:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image


func _save(image: Image, path: String) -> void:
	var error := image.save_png(ProjectSettings.globalize_path(path))
	if error != OK:
		printerr("Could not write %s: %s" % [path, error_string(error)])
		quit(1)
		return
	print("Wrote %s (%d x %d)" % [path, image.get_width(), image.get_height()])


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _restore_save() -> void:
	if _had_save:
		var file := FileAccess.open("user://savegame.cfg", FileAccess.WRITE)
		if file:
			file.store_buffer(_save_backup)
	elif FileAccess.file_exists("user://savegame.cfg"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://savegame.cfg"))
