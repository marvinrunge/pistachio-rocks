## Playable characters and their starting stats.
##
## The first three mirror `game/characters/*` from the web version. Every
## character is drawn from three SVGs in `res://assets/` that share one canvas:
## `<id>-seed.svg`, `<id>-shell-left.svg` and `<id>-shell-right.svg`.
##
## Supported stat keys: `max_health`, `max_speed`, `extra_lives`,
## `block_chance`, `bonus_heal` and `golden_touch_chance`.
class_name Characters
extends RefCounted

const DEFAULT_ID := "pistachio"

const LIST := [
	{
		"id": "pistachio",
		"name": "Pistachio",
		"description": "The original nut. Balanced and classic.",
		"width_scale": 1.0,
		"stats": {},
	},
	{
		"id": "walnut",
		"name": "Walnut",
		"description": "A tough nut to crack but a bit sluggish.",
		"width_scale": 1.1,
		"stats": {"max_health": 10.0, "max_speed": -20.0},
	},
	{
		"id": "chestnut",
		"name": "Chestnut",
		"description": "Spiky husk, soft heart. A dependable all-rounder.",
		"width_scale": 1.0,
		"stats": {},
	},
	{
		"id": "almond",
		"name": "Almond",
		"description": "Slim and swift, but its thin shell cracks sooner.",
		"width_scale": 1.0,
		"stats": {"max_speed": 30.0, "max_health": -4.0},
	},
	{
		"id": "hazelnut",
		"name": "Hazelnut",
		"description": "Drinks deep: every water drop heals a little more.",
		"width_scale": 1.0,
		"stats": {"bonus_heal": 1.0, "max_health": -2.0},
	},
	{
		"id": "peanut",
		"name": "Peanut",
		"description": "Two kernels in one pod: starts with a spare life.",
		"width_scale": 1.0,
		"stats": {"extra_lives": 1.0, "max_health": -6.0},
	},
	{
		"id": "acorn",
		"name": "Acorn",
		"description": "Its sturdy cap shrugs off some rocks. Not the fastest.",
		"width_scale": 1.0,
		"stats": {"block_chance": 0.15, "max_speed": -15.0},
	},
]

## Returns the character definition for `id`, falling back to the pistachio.
static func get_by_id(id: String) -> Dictionary:
	for character in LIST:
		if character["id"] == id:
			return character
	return LIST[0]

## Axis-aligned hitbox of a character while it still wears its shell.
static func shelled_size(character: Dictionary) -> Vector2:
	return Vector2(Consts.PLAYER_WIDTH * float(character["width_scale"]), Consts.PLAYER_HEIGHT)

## Axis-aligned hitbox of a character after its shell broke off.
static func naked_size(character: Dictionary) -> Vector2:
	return Vector2(
		Consts.NAKED_PLAYER_WIDTH * float(character["width_scale"]), Consts.NAKED_PLAYER_HEIGHT
	)

## Reads a starting stat modifier, defaulting to 0 when the character has none.
static func stat(character: Dictionary, key: String) -> float:
	var stats: Dictionary = character["stats"]
	return float(stats.get(key, 0.0))

## Loads one of the character's three textures: "seed", "shell-left" or "shell-right".
static func texture(id: String, part: String) -> Texture2D:
	return load("res://assets/%s-%s.svg" % [id, part])

## Human readable summary of the starting modifiers, one entry per stat.
static func describe_stats(character: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	var health := stat(character, "max_health")
	var speed := stat(character, "max_speed")
	var lives := stat(character, "extra_lives")
	var block := stat(character, "block_chance")
	var heal := stat(character, "bonus_heal")
	var golden := stat(character, "golden_touch_chance")
	if not is_zero_approx(health):
		lines.append("%+d shell HP" % int(health))
	if not is_zero_approx(speed):
		lines.append("%+d speed" % int(speed))
	if lives > 0.0:
		lines.append("+%d extra life" % int(lives))
	if block > 0.0:
		lines.append("%d%% block" % roundi(block * 100.0))
	if heal > 0.0:
		lines.append("+%d water heal" % int(heal))
	if golden > 0.0:
		lines.append("%d%% golden touch" % roundi(golden * 100.0))
	return lines
