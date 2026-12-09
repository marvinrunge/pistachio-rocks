extends SceneTree
## Renders every app icon from the pistachio artwork (`assets/pistachio-*.svg`)
## on a grey stone, with the same SVG renderer the game uses.
##
## Run it from the repository root after changing the artwork or this script:
##     godot --headless --path godot -s res://tools/make_icons.gd
##
## It writes:
## - `icon.svg`: the project icon (window icon, web favicon and PWA icons)
## - `platform/windows/icon.ico`: 16 to 256 px
## - `platform/android/icon_192.png`: launcher icon for Android 7 and older
## - `platform/android/icon_{foreground,background,monochrome}_432.png`: adaptive icon layers
## - `platform/ios/app_icon_1024.png`: square and opaque (iOS rounds the corners)

## Every icon is drawn on a 1024 × 1024 canvas.
const SIZE := 1024.0
## Size icon.svg declares. The web export writes the favicon and the PWA
## icons (up to 512 px) from the imported project icon, so it needs no more.
const PROJECT_ICON_SIZE := 512
## Rounded corners of the desktop and web icon.
const CORNER := 184.0
## The pistachio artwork: three files with the same view box (seed and both
## shell halves). Each file holds the whole drawing and shows its part only
## through the view box, so every part is clipped to it.
const ART_VIEW := Vector2(57.646312, 81.463427)
## Where the closed nut stands on the canvas.
const NUT_HEIGHT := 740.0
const NUT_TOP := 132.0
## Icons up to this many pixels get a bigger nut on a plain stone, which reads
## better in so few pixels.
const SMALL_ICON := 32
const SMALL_NUT_HEIGHT := 880.0
const SMALL_NUT_TOP := 62.0
## The seed is drawn a little smaller, like the in-game player and NutPortrait.
const SEED_SCALE := 0.85
## Adaptive icon layers are 108 dp, of which launchers show the middle 72 dp.
## Seen through this view box the canvas is that middle part.
const ADAPTIVE_VIEW := Rect2(-256, -256, 1536, 1536)
const ICO_SIZES: Array[int] = [16, 32, 48, 64, 128, 256]

## Rock colours of the game (`element.gd`): body, its shaded side and the outline.
const ROCK := "#6e6e6e"
const OUTLINE := "#282422"

## Facets of the stone, from light (upper left, where the game's light comes
## from) to dark (lower right).
const FACETS := [
	["#8d8d8d", [0, 0, 520, 0, 390, 330, 0, 420]],
	["#7e7e7e", [520, 0, 1024, 0, 1024, 250, 720, 300, 390, 330]],
	["#787878", [0, 420, 390, 330, 290, 740, 0, 790]],
	[ROCK, [390, 330, 720, 300, 800, 680, 290, 740]],
	["#686868", [1024, 250, 1024, 700, 800, 680, 720, 300]],
	["#5e5e5e", [0, 790, 290, 740, 560, 1024, 0, 1024]],
	["#545454", [290, 740, 800, 680, 1024, 700, 1024, 1024, 560, 1024]],
]
## The lit edges between the facets.
const RIDGES := [
	[520, 0, 390, 330, 0, 420],
	[390, 330, 720, 300, 1024, 250],
	[390, 330, 290, 740, 0, 790],
	[720, 300, 800, 680, 1024, 700],
	[290, 740, 800, 680],
	[290, 740, 560, 1024],
]
const CRACKS := [
	[880, 50, 828, 148, 868, 226, 836, 300],
	[100, 872, 186, 914, 204, 1000],
	[640, 1024, 668, 962, 720, 944],
]


func _initialize() -> void:
	var nut := _nut(true)
	var shadow := _shadow()

	var icon := _svg(Rect2(0, 0, SIZE, SIZE), _stone(true) + shadow + nut)
	_save_text("res://icon.svg", _svg(Rect2(0, 0, SIZE, SIZE), _stone(true) + shadow + nut, PROJECT_ICON_SIZE))

	var small_icon := _svg(
		Rect2(0, 0, SIZE, SIZE),
		_stone(true, false) + _shadow(SMALL_NUT_HEIGHT, SMALL_NUT_TOP) + _nut(true, SMALL_NUT_HEIGHT, SMALL_NUT_TOP)
	)
	var ico: Array[Image] = []
	for px in ICO_SIZES:
		ico.append(_render(small_icon if px <= SMALL_ICON else icon, px))
	_save_ico("res://platform/windows/icon.ico", ico)

	_save_png("res://platform/android/icon_192.png", _render(icon, 192))
	var background := _svg(Rect2(0, 0, SIZE, SIZE), _stone(false))
	_save_png("res://platform/android/icon_background_432.png", _render(background, 432))
	_save_png("res://platform/android/icon_foreground_432.png", _render(_svg(ADAPTIVE_VIEW, shadow + nut), 432))
	# Themed icons: Android tints this layer. Without the seed the slit between
	# the halves stays open, so the nut still reads as a pistachio.
	var monochrome := _render(_svg(ADAPTIVE_VIEW, _nut(false)), 432)
	_whiten(monochrome)
	_save_png("res://platform/android/icon_monochrome_432.png", monochrome)

	var ios := _render(_svg(Rect2(0, 0, SIZE, SIZE), _stone(false) + shadow + nut), 1024)
	ios.convert(Image.FORMAT_RGB8)
	_save_png("res://platform/ios/app_icon_1024.png", ios)
	quit()


## A whole SVG document showing `view` of the canvas at `px` × `px`.
func _svg(view: Rect2, content: String, px := SIZE) -> String:
	return (
		'<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="%s">\n' % [px, px, _numbers([view.position.x, view.position.y, view.size.x, view.size.y])]
		+ '<defs>\n'
		+ '<linearGradient id="light" x1="0" y1="0" x2="1" y2="1">'
		+ '<stop offset="0" stop-color="#ffffff" stop-opacity="0.16"/>'
		+ '<stop offset="0.55" stop-color="#ffffff" stop-opacity="0"/>'
		+ '<stop offset="1" stop-color="#000000" stop-opacity="0.22"/></linearGradient>\n'
		+ '<radialGradient id="shadow"><stop offset="0" stop-color="#000000" stop-opacity="0.5"/>'
		+ '<stop offset="1" stop-color="#000000" stop-opacity="0"/></radialGradient>\n'
		+ '<clipPath id="frame"><rect width="%d" height="%d" rx="%d"/></clipPath>\n' % [SIZE, SIZE, CORNER]
		+ '<clipPath id="art"><rect width="%s" height="%s"/></clipPath>\n' % [_number(ART_VIEW.x), _number(ART_VIEW.y)]
		+ '</defs>\n'
		+ content
		+ '</svg>\n'
	)


## A grey stone face. Rounded: the desktop icon, with the game's dark rock
## outline as a rim. Square: full bleed for iOS and the Android background.
## Without details: no ridges and cracks, for the smallest icons.
func _stone(rounded: bool, detailed := true) -> String:
	var parts := PackedStringArray()
	for facet in FACETS:
		parts.append('<polygon points="%s" fill="%s"/>' % [_numbers(facet[1]), facet[0]])
	if detailed:
		for ridge in RIDGES:
			parts.append(
				'<polyline points="%s" fill="none" stroke="#b4b4b4" stroke-opacity="0.35" stroke-width="6" stroke-linejoin="round"/>' % _numbers(ridge)
			)
		for crack in CRACKS:
			parts.append(
				'<polyline points="%s" fill="none" stroke="%s" stroke-opacity="0.6" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>' % [_numbers(crack), OUTLINE]
			)
	parts.append('<rect width="%d" height="%d" fill="url(#light)"/>' % [SIZE, SIZE])
	var stone := "\n".join(parts) + "\n"
	if not rounded:
		return '<g>\n%s</g>\n' % stone
	return (
		'<g clip-path="url(#frame)">\n%s' % stone
		+ '<rect width="%d" height="%d" rx="%d" fill="none" stroke="%s" stroke-opacity="0.55" stroke-width="40"/>\n' % [SIZE, SIZE, CORNER, OUTLINE]
		+ '</g>\n'
	)


## The soft shadow the nut casts on the stone.
func _shadow(height := NUT_HEIGHT, top := NUT_TOP) -> String:
	return '<ellipse cx="%s" cy="%s" rx="%s" ry="%s" fill="url(#shadow)"/>\n' % [
		_number(SIZE / 2), _number(top + height - 6), _number(height * 0.34), _number(height * 0.075)
	]


## The closed pistachio: seed (optional) and both shell halves, stacked like
## NutPortrait draws them.
func _nut(with_seed: bool, height := NUT_HEIGHT, top := NUT_TOP) -> String:
	var width := height * ART_VIEW.x / ART_VIEW.y
	var box := Rect2(SIZE / 2 - width / 2, top, width, height)
	var parts := ""
	if with_seed:
		var seed_size := box.size * SEED_SCALE
		parts += _art("seed", Rect2(box.position + (box.size - seed_size) / 2, seed_size))
	parts += _art("shell-left", box)
	parts += _art("shell-right", box)
	return parts


## One part of the artwork, scaled into `box` and clipped to its view box.
func _art(part: String, box: Rect2) -> String:
	var text := FileAccess.get_file_as_string("res://assets/pistachio-%s.svg" % part)
	var start := text.find(">", text.find("<svg")) + 1
	var body := text.substr(start, text.rfind("</svg>") - start)
	# Editor data and ids (repeated in all three files) are not needed.
	for pattern in [
		"<sodipodi:namedview[^>]*/>", "<sodipodi:namedview[\\s\\S]*?</sodipodi:namedview>",
		"<defs[^>]*/>", "\\s+(inkscape|sodipodi):[\\w-]+=\"[^\"]*\"", "\\s+id=\"[^\"]*\"",
	]:
		body = RegEx.create_from_string(pattern).sub(body, "", true)
	var scale := box.size.y / ART_VIEW.y
	return '<g transform="translate(%s) scale(%s)"><g clip-path="url(#art)">%s</g></g>\n' % [
		_numbers([box.position.x, box.position.y]), _number(scale), body.strip_edges()
	]


func _render(svg: String, px: int) -> Image:
	var image := Image.new()
	var error := image.load_svg_from_string(svg, px / SIZE)
	assert(error == OK, "SVG could not be rendered")
	if image.get_width() != px:
		image.resize(px, px, Image.INTERPOLATE_LANCZOS)
	return image


## Keeps the shape (alpha) and paints it white.
func _whiten(image: Image) -> void:
	for y in image.get_height():
		for x in image.get_width():
			image.set_pixel(x, y, Color(1, 1, 1, image.get_pixel(x, y).a))


func _number(value: float) -> String:
	return ("%.3f" % value).rstrip("0").rstrip(".")


func _numbers(values: Array) -> String:
	return " ".join(values.map(func(value): return _number(value)))


func _save_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	print("wrote ", path)


func _save_png(path: String, image: Image) -> void:
	var error := image.save_png(path)
	assert(error == OK, "could not write " + path)
	print("wrote ", path, " (", image.get_width(), " px)")


## An .ico with one PNG per size, the format the Windows export embeds.
func _save_ico(path: String, images: Array[Image]) -> void:
	var pngs: Array[PackedByteArray] = []
	for image in images:
		pngs.append(image.save_png_to_buffer())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_16(0)  # reserved
	file.store_16(1)  # type: icon
	file.store_16(pngs.size())
	var offset := 6 + 16 * pngs.size()
	for i in pngs.size():
		var px := images[i].get_width()
		file.store_8(px % 256)  # width, 0 means 256
		file.store_8(px % 256)  # height
		file.store_8(0)  # no palette
		file.store_8(0)  # reserved
		file.store_16(1)  # colour planes
		file.store_16(32)  # bits per pixel
		file.store_32(pngs[i].size())
		file.store_32(offset)
		offset += pngs[i].size()
	for png in pngs:
		file.store_buffer(png)
	print("wrote ", path, " (", ", ".join(images.map(func(image): return str(image.get_width()))), " px)")
