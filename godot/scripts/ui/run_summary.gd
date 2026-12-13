class_name RunSummary
extends RefCounted
## Builds the stats panel for a finished run, shared by the game over screen
## and the high score details.

const KEY_COLOR := Color(1, 1, 1, 0.6)


static func build(stats: Dictionary) -> VBoxContainer:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 6)
	root.add_child(grid)

	var character := Characters.get_by_id(str(stats.get("character_id", Characters.DEFAULT_ID)))
	var speed_percent := roundi(float(stats.get("final_speed", Consts.MAX_PLAYER_SPEED)) / Consts.MAX_PLAYER_SPEED * 100.0)
	var rows := [
		["Score", str(int(stats.get("score", 0)))],
		["Survived", Ui.survival_text(int(stats.get("year", 0)), int(stats.get("month", 0)))],
		["Nut", str(character["name"])],
		["Rocks smashed", str(int(stats.get("rocks_destroyed", 0)))],
		["Max shell HP", Ui.number(float(stats.get("max_health", Consts.INITIAL_MAX_HEALTH)))],
		["Final speed", "%d%%" % speed_percent],
	]
	# Runs before version 0.5.0 do not know these.
	var controls := input_name(str(stats.get("input", "")))
	if not controls.is_empty():
		rows.append(["Controls", controls])
	var field_width := int(stats.get("field_width", 0))
	if field_width > 0:
		rows.append(["Field width", "%d px" % field_width])
	# Since 0.6.0.
	if stats.has("best_combo"):
		rows.append(["Close calls", str(int(stats.get("near_misses", 0)))])
		rows.append(["Best combo", str(int(stats.get("best_combo", 0)))])
		rows.append(["Squirrels", "%d stomped" % int(stats.get("stomps", 0))])
	var daily := str(stats.get("daily", ""))
	if daily == "":
		# Server entries carry the day in their board version.
		var version := str(stats.get("version", ""))
		if version.contains("-daily-"):
			var day := version.get_slice("-daily-", 1)
			daily = "%s-%s-%s" % [day.substr(0, 4), day.substr(4, 2), day.substr(6, 2)]
	if daily != "":
		rows.append(["Daily Challenge", Daily.display_date(daily)])
	for row in rows:
		grid.add_child(Ui.label(row[0], 16, KEY_COLOR))
		var value := Ui.label(row[1], 18)
		value.add_theme_font_override("font", root.get_theme_font("font", "HeaderLabel"))
		grid.add_child(value)

	var skills := skill_counts(stats.get("acquired_skills", []))
	var skill_chips: Array[Control] = []
	for id in skills:
		var skill := Skills.get_by_id(id)
		if skill.is_empty():
			continue
		var text: String = skill["title"]
		if skills[id] > 1:
			text += " x%d" % skills[id]
		skill_chips.append(_chip(skill["icon"], text, skill["color"]))
	if not skill_chips.is_empty():
		root.add_child(Ui.label("Skills", 16, KEY_COLOR))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 6)
		flow.add_theme_constant_override("v_separation", 6)
		for chip in skill_chips:
			flow.add_child(chip)
		root.add_child(flow)

	var achievements: Array = stats.get("achievements", [])
	if not achievements.is_empty():
		root.add_child(Ui.label("Achievements", 16, KEY_COLOR))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 6)
		for entry in achievements:
			var id := str(entry.get("id", ""))
			var level := int(entry.get("level", 1)) - 1
			flow.add_child(_chip(Achievements.icon_for(id), "%s Lv %d" % [Achievements.title_for(id), level], Color8(250, 204, 21)))
		root.add_child(flow)
	return root


## "Keyboard", "Gamepad" or "Touch" for a run's `input`, or an empty string.
static func input_name(kind: String) -> String:
	match kind:
		"keyboard":
			return "Keyboard"
		"gamepad":
			return "Gamepad"
		"touch":
			return "Touch"
	return ""


## Counts skills by id. Accepts plain ids or the full dictionaries older
## save files stored.
static func skill_counts(acquired: Array) -> Dictionary:
	var counts := {}
	for skill in acquired:
		var id := str(skill["id"]) if skill is Dictionary else str(skill)
		counts[id] = int(counts.get(id, 0)) + 1
	return counts


static func _chip(icon_name: String, text: String, color: Color) -> PanelContainer:
	var chip := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.16, 0.23, 1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(5)
	style.content_margin_left = 8
	style.content_margin_right = 10
	chip.add_theme_stylebox_override("panel", style)
	chip.add_child(Ui.icon_label(icon_name, text, 14, color))
	return chip
