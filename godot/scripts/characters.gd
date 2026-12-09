## Playable characters: their base stats, perks and how they are unlocked.
##
## Pistachio, walnut and chestnut are the hand-drawn nuts of the web version.
## Every character is drawn from three SVGs in `res://assets/` that share one
## canvas: `<id>-seed.svg`, `<id>-shell-left.svg` and `<id>-shell-right.svg`.
##
## `base` holds multipliers on the shared base values (see `NutStats.BASE`):
## `health`, `speed` and `heal`. Skills add a percentage of these base values,
## so a nut keeps its strengths for the whole run.
##
## `perks` are flat extras: `extra_lives`, `block_chance`, `damage_reduction`
## and `golden_touch_chance`.
##
## `unlock` names a lifetime progress value from `SaveData.progress_value()`
## and the target it has to reach. The first nut has no requirement.
class_name Characters
extends RefCounted

const DEFAULT_ID := "pistachio"

const LIST := [
	{
		"id": "pistachio",
		"name": "Pistachio",
		"description": "The original nut. Balanced and classic.",
		"base": {},
		"perks": {},
		"unlock": {},
	},
	{
		"id": "chestnut",
		"name": "Chestnut",
		"description": "Its spiky husk blunts every rock that lands on it.",
		"base": {},
		"perks": {"damage_reduction": 0.2},
		"unlock": {"key": "best_month", "target": 4, "text": "Reach month 4: survive the first storm"},
	},
	{
		"id": "walnut",
		"name": "Walnut",
		"description": "A tough nut to crack but a bit sluggish.",
		"width_scale": 1.1,
		"base": {"health": 1.5, "speed": 0.875},
		"perks": {},
		"unlock": {"key": "total_rocks", "target": 100, "text": "Smash 100 rocks in total"},
	},
	{
		"id": "hazelnut",
		"name": "Hazelnut",
		"description": "Drinks deep: every water drop heals a lot more.",
		"base": {"health": 0.9, "heal": 1.5},
		"perks": {},
		"unlock": {"key": "total_drops", "target": 75, "text": "Collect 75 water drops in total"},
	},
	{
		"id": "almond",
		"name": "Almond",
		"description": "Slim and swift, but its thin shell cracks sooner.",
		"base": {"health": 0.8, "speed": 1.2},
		"perks": {},
		"unlock": {"key": "best_month", "target": 7, "text": "Reach month 7 in a single run"},
	},
	{
		"id": "peanut",
		"name": "Peanut",
		"description": "Two kernels in one pod: starts with a spare life.",
		"base": {"health": 0.7},
		"perks": {"extra_lives": 1},
		"unlock": {"key": "total_revives", "target": 1, "text": "Get revived by a Phoenix Kernel"},
	},
	{
		"id": "acorn",
		"name": "Acorn",
		"description": "Its sturdy cap shrugs off some rocks. Not the fastest.",
		"base": {"speed": 0.9},
		"perks": {"block_chance": 0.15},
		"unlock": {"key": "best_month", "target": 10, "text": "Reach month 10: survive the earthquake"},
	},
	{
		"id": "coconut",
		"name": "Coconut",
		"description": "Huge, heavy and full of coconut water. Hard to miss.",
		"width_scale": 1.25,
		"height_scale": 1.2,
		"base": {"health": 2.0, "speed": 0.8, "heal": 1.25},
		"perks": {},
		"unlock": {"key": "best_month", "target": 13, "text": "Survive a whole year"},
	},
]

## Returns the character definition for `id`, falling back to the pistachio.
static func get_by_id(id: String) -> Dictionary:
	for character in LIST:
		if character["id"] == id:
			return character
	return LIST[0]

static func width_scale(character: Dictionary) -> float:
	return float(character.get("width_scale", 1.0))

static func height_scale(character: Dictionary) -> float:
	return float(character.get("height_scale", 1.0))

## Axis-aligned hitbox of a character while it still wears its shell.
static func shelled_size(character: Dictionary) -> Vector2:
	return Vector2(
		Consts.PLAYER_WIDTH * width_scale(character), Consts.PLAYER_HEIGHT * height_scale(character)
	)

## Axis-aligned hitbox of a character after its shell broke off.
static func naked_size(character: Dictionary) -> Vector2:
	return Vector2(
		Consts.NAKED_PLAYER_WIDTH * width_scale(character),
		Consts.NAKED_PLAYER_HEIGHT * height_scale(character)
	)

## Multiplier on one of the shared base values; 1.0 when the nut has none.
static func base_factor(character: Dictionary, key: String) -> float:
	var base: Dictionary = character.get("base", {})
	return float(base.get(key, 1.0))

## Flat starting perk, 0 when the nut has none.
static func perk(character: Dictionary, key: String) -> float:
	var perks: Dictionary = character.get("perks", {})
	return float(perks.get(key, 0.0))

## Loads one of the character's three textures: "seed", "shell-left" or "shell-right".
static func texture(id: String, part: String) -> Texture2D:
	return load("res://assets/%s-%s.svg" % [id, part])

## Short descriptions of the flat perks, e.g. "+1 extra life".
static func describe_perks(character: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	var lives := perk(character, "extra_lives")
	var block := perk(character, "block_chance")
	var armour := perk(character, "damage_reduction")
	var golden := perk(character, "golden_touch_chance")
	if lives > 0.0:
		lines.append("+%d extra life" % int(lives))
	if block > 0.0:
		lines.append("%d%% block chance" % roundi(block * 100.0))
	if armour > 0.0:
		lines.append("-%d%% rock damage" % roundi(armour * 100.0))
	if golden > 0.0:
		lines.append("%d%% golden touch" % roundi(golden * 100.0))
	if width_scale(character) > 1.15:
		lines.append("Bigger target")
	return lines
