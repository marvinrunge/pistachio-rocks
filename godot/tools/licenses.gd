extends SceneTree
## Writes Godot Engine's MIT licence and the notices of its third-party
## components into the file named after `--`, for the desktop downloads:
##     godot --headless --path godot -s res://tools/licenses.gd -- Godot-Engine.txt


func _init() -> void:
	var out := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	out.store_string("Pistachio is made with Godot Engine (https://godotengine.org).\n\n")
	out.store_string("Godot Engine\n============\n\n%s\n\n" % Engine.get_license_text())
	out.store_string("Third-party components in Godot Engine\n======================================\n")
	for component: Dictionary in Engine.get_copyright_info():
		out.store_string("\n%s\n" % component.name)
		for part: Dictionary in component.parts:
			for line: String in part.copyright:
				out.store_string("  (c) %s\n" % line)
			out.store_string("  License: %s\n" % part.license)
	var licenses := Engine.get_license_info()
	for license: String in licenses:
		out.store_string("\n\n%s\n%s\n\n%s\n" % [license, "-".repeat(license.length()), licenses[license]])
	out.close()
	quit()
