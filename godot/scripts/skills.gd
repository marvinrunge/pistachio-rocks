## Skill pools offered at the end of every month.
##
## `icon` names an SVG in `res://assets/icons/`. The stat skills add a
## percentage of the nut's own base value (see `NutStats`), so the differences
## between the nuts last for the whole run.
class_name Skills
extends RefCounted

const PERMANENT_POOL := [
	{
		"id": "shellFortification",
		"title": "Shell Fortification",
		"description": "Permanently increases your maximum Shell HP by 25% of your nut's base.",
		"color": Color("4ade80"),
		"icon": "shield",
	},
	{
		"id": "increasedAgility",
		"title": "Increased Agility",
		"description": "Permanently increases your top speed by 30% of your nut's base.",
		"color": Color("60a5fa"),
		"icon": "agility",
	},
	{
		"id": "soothingRains",
		"title": "Soothing Rains",
		"description": "Permanently reduces the time between water drops by 10%.",
		"color": Color("22d3ee"),
		"icon": "rain_cloud",
	},
]

const EVENT_POOL := [
	{
		"id": "waterAffinity",
		"title": "Water Affinity",
		"description": "Water drops heal 50% of your nut's base healing more. Stacks.",
		"color": Color("38bdf8"),
		"icon": "droplet",
	},
	{
		"id": "blockChance",
		"title": "Stone Shell",
		"description": "Increase your chance to block rock damage by 10%. Stacks up to 75%.",
		"color": Color("c084fc"),
		"icon": "stone",
	},
	{
		"id": "extraLife",
		"title": "Phoenix Kernel",
		"description": "Gain an extra life. A broken shell instantly revives at full HP.",
		"color": Color("facc15"),
		"icon": "flame",
	},
]

const YEARLY_POOL := [
	{
		"id": "photosynthesis",
		"title": "Photosynthesis",
		"description": "Regenerate 5% of your max Shell HP every second you stand still. Stacks.",
		"color": Color("34d399"),
		"icon": "sprout",
	},
	{
		"id": "goldenTouch",
		"title": "Golden Touch",
		"description": "Gain a 5% chance for destroyed rocks to grant 10x score. Stacks.",
		"color": Color("fbbf24"),
		"icon": "sparkle",
	},
]

## Skills offered at the end of a month.
const CHOICE_COUNT := 3
const MAX_BLOCK_CHANCE := 0.75
## Fractions of the nut's base value added per stack.
const FORTIFICATION_BONUS := 0.25
const AGILITY_BONUS := 0.3
const WATER_AFFINITY_BONUS := 0.5
## Share of the maximum shell HP regenerated per second and stack.
const PHOTOSYNTHESIS_RATE := 0.05

## Description with the concrete numbers for the nut that is playing, e.g.
## "+7.5 max Shell HP / 30 » 37.5". Falls back to the generic text.
static func describe(skill: Dictionary, stats: NutStats, photosynthesis_level := 0) -> String:
	if stats == null:
		return skill["description"]
	match skill["id"]:
		"shellFortification":
			return _change_text("max Shell HP", stats, "health", FORTIFICATION_BONUS)
		"increasedAgility":
			return _change_text("top speed", stats, "speed", AGILITY_BONUS)
		"waterAffinity":
			return _change_text("healing per water drop", stats, "heal", WATER_AFFINITY_BONUS)
		"photosynthesis":
			var per_level := stats.value("health") * PHOTOSYNTHESIS_RATE
			return "Regenerate %s HP every second you stand still (%s » %s HP/s)." % [
				Ui.number(per_level),
				Ui.number(per_level * photosynthesis_level),
				Ui.number(per_level * (photosynthesis_level + 1)),
			]
	return skill["description"]


static func _change_text(label: String, stats: NutStats, key: String, fraction: float) -> String:
	var before := stats.value(key)
	var after := before + stats.gain(key, fraction)
	var lines := PackedStringArray([
		"+%s %s" % [Ui.number(after - before), label],
		"%s » %s" % [Ui.number(before), Ui.number(after)],
	])
	# The bonus is a share of the nut's base value, so strong nuts gain more.
	var factor := stats.factor(key)
	if not is_equal_approx(factor, 1.0):
		lines.append("%d%% of the normal bonus" % roundi(factor * 100.0))
	return "\n".join(lines)

## Looks a skill up in every pool. Saved scores only need to store the id.
static func get_by_id(id: String) -> Dictionary:
	for pool in [PERMANENT_POOL, EVENT_POOL, YEARLY_POOL]:
		for skill in pool:
			if skill["id"] == id:
				return skill
	return {}

## Picks up to three skills for the level-up screen.
##
## Yearly skills are offered after every twelfth month, event skills after the
## other event months and permanent skills for all remaining months. The game
## passes its run generator as `rng`, so a seeded run offers the same skills.
static func roll_choices(month_counter: int, block_chance: float, rng: RandomNumberGenerator = null) -> Array:
	var pool: Array = []
	var event_just_ended := (month_counter - 1) % 3 == 2
	if event_just_ended and month_counter > 0 and month_counter % 12 == 0:
		pool = YEARLY_POOL.duplicate()
	elif event_just_ended:
		for skill in EVENT_POOL:
			if skill["id"] == "blockChance" and block_chance >= MAX_BLOCK_CHANCE:
				continue
			pool.append(skill)
	else:
		pool = PERMANENT_POOL.duplicate()
	if rng == null:
		pool.shuffle()
	else:
		# Fisher-Yates with the given generator.
		for i in range(pool.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var swap = pool[i]
			pool[i] = pool[j]
			pool[j] = swap
	return pool.slice(0, CHOICE_COUNT)
