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
	{
		"id": "quickWits",
		"title": "Quick Wits",
		"description": "Your ability recharges 15% faster. Stacks up to 60%.",
		"color": Color("a78bfa"),
		"icon": "quick_wits",
	},
	{
		"id": "abilityBoost",
		"title": "Ability Boost",
		"description": "Your ability lasts, reaches or does 30% more. Stacks 3 times.",
		"color": Color("f472b6"),
		"icon": "ability_boost",
	},
	# Trade-offs: something good for something bad.
	{
		"id": "giantShell",
		"title": "Giant Shell",
		"description": "+60% max Shell HP\n− 25% bigger and 10% slower",
		"color": Color("f97316"),
		"icon": "giant_shell",
		"tradeoff": true,
	},
	{
		"id": "tinySeed",
		"title": "Tiny Nut",
		"description": "25% smaller\n− 35% less max Shell HP",
		"color": Color("f97316"),
		"icon": "tiny_nut",
		"tradeoff": true,
	},
	{
		"id": "rockCrusher",
		"title": "Rock Crusher",
		"description": "Double points per rock\n− and double damage",
		"color": Color("f97316"),
		"icon": "rock_crusher",
		"tradeoff": true,
	},
	{
		"id": "boulderSeason",
		"title": "Boulder Season",
		"description": "40% fewer rocks, worth more\n− 50% bigger, hit harder",
		"color": Color("f97316"),
		"icon": "boulder",
		"tradeoff": true,
	},
]

## The plain stat skills; every offer in a normal month has at least one.
const CLASSICS := ["shellFortification", "increasedAgility", "soothingRains"]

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
	{
		"id": "squirrelBane",
		"title": "Squirrel Bane",
		"description": "Stomping a squirrel scores double, and squirrels run 15% slower.",
		"color": Color("fb923c"),
		"icon": "squirrel_bane",
	},
	{
		"id": "lightningSense",
		"title": "Lightning Sense",
		"description": "Every lightning bolt warns 0.3 s longer, aimed ones too.",
		"color": Color("93c5fd"),
		"icon": "lightning_sense",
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
	{
		"id": "overcharge",
		"title": "Overcharge",
		"description": "Your ability holds two charges: use it twice in a row.",
		"color": Color("4ade80"),
		"icon": "overcharge",
	},
]

## Skills that only work once a run; they are not offered again.
const ONCE := [
	"overcharge", "squirrelBane", "lightningSense", "giantShell", "tinySeed", "rockCrusher", "boulderSeason",
]
## Skills that rule each other out.
const EXCLUSIVE := [["giantShell", "tinySeed"]]

## Skills offered at the end of a month.
const CHOICE_COUNT := 3
const MAX_BLOCK_CHANCE := 0.75
## Fractions of the nut's base value added per stack.
const FORTIFICATION_BONUS := 0.25
const AGILITY_BONUS := 0.3
const WATER_AFFINITY_BONUS := 0.5
## Share of the maximum shell HP regenerated per second and stack.
const PHOTOSYNTHESIS_RATE := 0.05
## Quick Wits takes this share off the recharge time per stack, down to
## [constant MIN_RECHARGE] of it.
const QUICK_WITS_BONUS := 0.15
const MIN_RECHARGE := 0.4
## Giant Shell: shell HP (share of the nut's base), size and top speed.
const GIANT_HEALTH := 0.6
const GIANT_SIZE := 1.25
const GIANT_SPEED := -0.1
## Tiny Nut: size and shell HP (share of the nut's base).
const TINY_SIZE := 0.75
const TINY_HEALTH := -0.35
## Rock Crusher: points and damage of the rocks that hit the nut.
const CRUSHER_FACTOR := 2
## Boulder Season: share of the rocks that still fall, and their size.
const BOULDER_RATE := 0.6
const BOULDER_SIZE := 1.5

## Description with the concrete numbers for the nut that is playing, e.g.
## "+7.5 max Shell HP / 30 » 37.5". Falls back to the generic text.
## `ability_state` is `game.gd`'s [code]ability_state()[/code]: the nut's
## ability, the share of its recharge time left after Quick Wits and the stacks
## of Ability Boost.
static func describe(skill: Dictionary, stats: NutStats, photosynthesis_level := 0,
		ability_state := {}) -> String:
	if not ability_state.is_empty():
		var ability: Dictionary = ability_state["ability"]
		var recharge: float = ability_state["recharge"]
		match skill["id"]:
			"quickWits":
				var cooldown := float(ability["cooldown"])
				var after := maxf(MIN_RECHARGE, recharge - QUICK_WITS_BONUS)
				return "%s recharges %d%% faster\n%s s » %s s" % [
					ability["name"], roundi((recharge - after) * 100.0),
					Ui.number(snappedf(cooldown * recharge, 0.1)), Ui.number(snappedf(cooldown * after, 0.1)),
				]
			"overcharge":
				return "%s holds two charges: use it twice in a row." % ability["name"]
			"abilityBoost":
				return Abilities.boost_text(ability, int(ability_state["power"]))
	if stats == null:
		return skill["description"]
	match skill["id"]:
		"giantShell":
			var health := stats.value("health")
			var slower := roundi(-stats.gain("speed", GIANT_SPEED) / stats.value("speed") * 100.0)
			return "+%s max Shell HP (%s » %s)\n− 25%% bigger, %d%% slower" % [
				Ui.number(stats.gain("health", GIANT_HEALTH)), Ui.number(health),
				Ui.number(health + stats.gain("health", GIANT_HEALTH)), slower,
			]
		"tinySeed":
			var health := stats.value("health")
			var after := maxf(1.0, health + stats.gain("health", TINY_HEALTH))
			return "25%% smaller\n− %s max Shell HP (%s » %s)" % [
				Ui.number(health - after), Ui.number(health), Ui.number(after)]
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

## Ids of the skills that cannot be offered any more: one-off skills already
## taken (and the ones they rule out), and Stone Shell, Quick Wits and Ability
## Boost at their limits.
static func maxed(acquired: Array, block_chance: float, recharge: float, boost_power := 0) -> Array:
	var ids := []
	for skill in acquired:
		var id: String = skill["id"] if skill is Dictionary else str(skill)
		if id in ONCE and not id in ids:
			ids.append(id)
	if block_chance >= MAX_BLOCK_CHANCE - 0.001:
		ids.append("blockChance")
	if recharge <= MIN_RECHARGE + 0.001:
		ids.append("quickWits")
	if boost_power >= Abilities.MAX_BOOST:
		ids.append("abilityBoost")
	for group in EXCLUSIVE:
		if group.any(func(id): return id in ids):
			for id in group:
				if not id in ids:
					ids.append(id)
	return ids


## Picks up to three skills for the level-up screen.
##
## Yearly skills are offered after every twelfth month, event skills after the
## other event months and permanent skills for all remaining months, always
## with at least one plain stat skill among them. Skills in `excluded` (see
## [method maxed]) are left out. The game passes its run generator as `rng`,
## so a seeded run offers the same skills.
static func roll_choices(month_counter: int, excluded: Array = [], rng: RandomNumberGenerator = null) -> Array:
	var source: Array = PERMANENT_POOL
	var event_just_ended := (month_counter - 1) % 3 == 2
	if event_just_ended and month_counter > 0 and month_counter % 12 == 0:
		source = YEARLY_POOL
	elif event_just_ended:
		source = EVENT_POOL
	var pool: Array = source.filter(func(skill): return not skill["id"] in excluded)
	if rng == null:
		pool.shuffle()
	else:
		# Fisher-Yates with the given generator.
		for i in range(pool.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var swap = pool[i]
			pool[i] = pool[j]
			pool[j] = swap
	if source == PERMANENT_POOL and pool.size() > CHOICE_COUNT:
		var offered := pool.slice(0, CHOICE_COUNT)
		if not offered.any(func(skill): return skill["id"] in CLASSICS):
			for i in range(CHOICE_COUNT, pool.size()):
				if pool[i]["id"] in CLASSICS:
					var swap = pool[CHOICE_COUNT - 1]
					pool[CHOICE_COUNT - 1] = pool[i]
					pool[i] = swap
					break
	return pool.slice(0, CHOICE_COUNT)
