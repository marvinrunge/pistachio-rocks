## The skill cards offered at the end of every month.
##
## `icon` names an SVG in `res://assets/icons/`. The stat skills add a
## percentage of the nut's own base value (see `NutStats`), so the differences
## between the nuts last for the whole run.
class_name Skills
extends RefCounted

## Every card. Each offer draws from all of them (see [method roll_choices]).
const CARDS := [
	{
		"id": "shellFortification",
		"title": "Shell Fortification",
		"description": "Permanently increases your maximum Shell HP by 25% of your nut's base.",
		"color": Color("4ade80"),
		"icon": "shield",
		"rarity": "common",
	},
	{
		"id": "increasedAgility",
		"title": "Increased Agility",
		"description": "Permanently increases your top speed by 30% of your nut's base.",
		"color": Color("60a5fa"),
		"icon": "agility",
		"rarity": "common",
	},
	{
		"id": "soothingRains",
		"title": "Soothing Rains",
		"description": "Permanently reduces the time between water drops by 10%.",
		"color": Color("22d3ee"),
		"icon": "rain_cloud",
		"rarity": "common",
	},
	{
		"id": "quickWits",
		"title": "Quick Wits",
		"description": "Your ability recharges 15% faster. Stacks up to 60%.",
		"color": Color("a78bfa"),
		"icon": "quick_wits",
		"rarity": "rare",
	},
	{
		"id": "abilityBoost",
		"title": "Ability Boost",
		"description": "Your ability lasts, reaches or does 30% more. Stacks 3 times.",
		"color": Color("f472b6"),
		"icon": "ability_boost",
		"rarity": "rare",
	},
	{
		"id": "guardianOrb",
		"title": "Guardian Orb",
		"description": "An orb circles you and smashes rocks.\nIt rests 4 s after each one.",
		"color": Color("a3e635"),
		"icon": "guardian_orb",
		"rarity": "epic",
	},
	# Trade-offs: something good for something bad.
	{
		"id": "giantShell",
		"title": "Giant Shell",
		"description": "+60% max Shell HP\n− 25% bigger and 10% slower",
		"color": Color("f97316"),
		"icon": "giant_shell",
		"rarity": "rare",
		"tradeoff": true,
	},
	{
		"id": "tinySeed",
		"title": "Tiny Nut",
		"description": "25% smaller\n− 35% less max Shell HP",
		"color": Color("f97316"),
		"icon": "tiny_nut",
		"rarity": "rare",
		"tradeoff": true,
	},
	{
		"id": "rockCrusher",
		"title": "Rock Crusher",
		"description": "Double points per rock\n− and double damage",
		"color": Color("f97316"),
		"icon": "rock_crusher",
		"rarity": "epic",
		"tradeoff": true,
	},
	{
		"id": "boulderSeason",
		"title": "Boulder Season",
		"description": "40% fewer rocks, worth more\n− 50% bigger, hit harder",
		"color": Color("f97316"),
		"icon": "boulder",
		"rarity": "epic",
		"tradeoff": true,
	},
	{
		"id": "waterAffinity",
		"title": "Water Affinity",
		"description": "Water drops heal 50% of your nut's base healing more. Stacks.",
		"color": Color("38bdf8"),
		"icon": "droplet",
		"rarity": "common",
	},
	{
		"id": "blockChance",
		"title": "Stone Shell",
		"description": "Increase your chance to block rock damage by 10%. Stacks up to 75%.",
		"color": Color("c084fc"),
		"icon": "stone",
		"rarity": "rare",
	},
	{
		"id": "extraLife",
		"title": "Phoenix Kernel",
		"description": "Gain an extra life. A broken shell instantly revives at full HP.",
		"color": Color("facc15"),
		"icon": "flame",
		"rarity": "epic",
	},
	{
		"id": "squirrelBane",
		"title": "Squirrel Bane",
		"description": "Stomping a squirrel scores double, and squirrels run 15% slower.",
		"color": Color("fb923c"),
		"icon": "squirrel_bane",
		"rarity": "common",
	},
	{
		"id": "lightningSense",
		"title": "Lightning Sense",
		"description": "Every lightning bolt warns 0.3 s longer, aimed ones too.",
		"color": Color("93c5fd"),
		"icon": "lightning_sense",
		"rarity": "common",
	},
	{
		"id": "photosynthesis",
		"title": "Photosynthesis",
		"description": "Regenerate 5% of your max Shell HP every second you stand still. Stacks.",
		"color": Color("34d399"),
		"icon": "sprout",
		"rarity": "rare",
	},
	{
		"id": "goldenTouch",
		"title": "Golden Touch",
		"description": "Gain a 5% chance for destroyed rocks to grant 10x score. Stacks.",
		"color": Color("fbbf24"),
		"icon": "sparkle",
		"rarity": "epic",
	},
	{
		"id": "overcharge",
		"title": "Overcharge",
		"description": "Your ability holds two charges: use it twice in a row.",
		"color": Color("4ade80"),
		"icon": "overcharge",
		"rarity": "epic",
	},
]

## How often each rarity fills a slot of an offer. When the pool has no card of
## the rarity left, the slot goes to the other rarities in the same ratio.
const RARITIES := {
	"common": {"name": "Common", "chance": 0.7, "color": Color("cbd5e1")},
	"rare": {"name": "Rare", "chance": 0.25, "color": Color("7dd3fc")},
	"epic": {"name": "Epic", "chance": 0.05, "color": Color("d8b4fe")},
}
## The rarities from the most common up.
const RARITY_ORDER := ["common", "rare", "epic"]
## At the end of a season (its event month) one card of the offer is at least
## rare, at the end of a year at least epic.
const SEASON_FLOOR := "rare"
const YEAR_FLOOR := "epic"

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
## Guardian Orb: most orbs a nut can have, and the seconds an orb rests after
## smashing a rock.
const MAX_ORBS := 3
const ORB_RECHARGE := 4.0

## Description with the concrete numbers for the nut that is playing, e.g.
## "+7.5 max Shell HP / 30 » 37.5". Falls back to the generic text.
## `ability_state` is `game.gd`'s [code]ability_state()[/code]: the nut's
## ability, the share of its recharge time left after Quick Wits, the stacks
## of Ability Boost and the number of Guardian Orbs.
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
			"guardianOrb":
				var orbs := int(ability_state.get("orbs", 0))
				if orbs == 0:
					return "An orb circles you and smashes rocks.\nIt rests %s s after each one." % Ui.number(ORB_RECHARGE)
				return "One more orb smashes rocks\n%d » %d orbs, %s s rest each" % [orbs, orbs + 1, Ui.number(ORB_RECHARGE)]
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

## The rarity entry of [constant RARITIES] for a skill.
static func rarity(skill: Dictionary) -> Dictionary:
	return RARITIES[skill.get("rarity", "common")]

## Looks a card up by its id. Saved scores only need to store the id.
static func get_by_id(id: String) -> Dictionary:
	for skill in CARDS:
		if skill["id"] == id:
			return skill
	return {}

## Ids of the skills that cannot be offered any more: one-off skills already
## taken (and the ones they rule out), and Stone Shell, Quick Wits, Ability
## Boost and Guardian Orb at their limits.
static func maxed(acquired: Array, block_chance: float, recharge: float, boost_power := 0) -> Array:
	var ids := []
	var orbs := 0
	for skill in acquired:
		var id: String = skill["id"] if skill is Dictionary else str(skill)
		if id in ONCE and not id in ids:
			ids.append(id)
		if id == "guardianOrb":
			orbs += 1
	if orbs >= MAX_ORBS:
		ids.append("guardianOrb")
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


## The rarity one card of the offer after `month_counter` is guaranteed to
## have at least: [constant YEAR_FLOOR] after every twelfth month,
## [constant SEASON_FLOOR] after the other season ends, none otherwise.
static func offer_floor(month_counter: int) -> String:
	if month_counter <= 0 or month_counter % 3 != 0:
		return ""
	return YEAR_FLOOR if month_counter % 12 == 0 else SEASON_FLOOR


## Picks up to three skills for the level-up screen.
##
## Each slot first rolls a rarity (see [constant RARITIES]), then one of the
## cards of that rarity. At the end of a season or year one card, shown in the
## middle, is at least [method offer_floor]'s rarity; every offer has at least
## one common card. Skills in `excluded` (see [method maxed]) are left out. The
## game passes its run generator as `rng`, so a seeded run offers the same
## skills.
static func roll_choices(month_counter: int, excluded: Array = [], rng: RandomNumberGenerator = null) -> Array:
	var pool: Array = CARDS.filter(func(skill): return not skill["id"] in excluded)
	var special := {}
	var floor_rarity := offer_floor(month_counter)
	if not floor_rarity.is_empty():
		var lowest := RARITY_ORDER.find(floor_rarity)
		var rare_enough := pool.filter(
			func(skill): return RARITY_ORDER.find(skill.get("rarity", "common")) >= lowest)
		if not rare_enough.is_empty():
			special = _roll_card(rare_enough, rng)
			pool.erase(special)
	var offered := []
	var slots := CHOICE_COUNT - (0 if special.is_empty() else 1)
	while offered.size() < slots and not pool.is_empty():
		var skill := _roll_card(pool, rng)
		offered.append(skill)
		pool.erase(skill)
	var common := func(skill): return skill.get("rarity", "common") == "common"
	if not offered.is_empty() and not offered.any(common):
		var commons := pool.filter(common)
		if not commons.is_empty():
			offered[offered.size() - 1] = commons[_roll_index(commons.size(), rng)]
	if not special.is_empty():
		offered.insert(mini(1, offered.size()), special)
	return offered


## One card of `pool`: a rarity by its chance among the rarities the pool still
## has, then one of its cards of that rarity.
static func _roll_card(pool: Array, rng: RandomNumberGenerator) -> Dictionary:
	var total := 0.0
	for key in RARITY_ORDER:
		if pool.any(func(skill): return skill.get("rarity", "common") == key):
			total += float(RARITIES[key]["chance"])
	var roll := (rng.randf() if rng != null else randf()) * total
	var picked := ""
	for key in RARITY_ORDER:
		if not pool.any(func(skill): return skill.get("rarity", "common") == key):
			continue
		picked = key
		roll -= float(RARITIES[key]["chance"])
		if roll < 0.0:
			break
	var cards := pool.filter(func(skill): return skill.get("rarity", "common") == picked)
	return cards[_roll_index(cards.size(), rng)]


static func _roll_index(count: int, rng: RandomNumberGenerator) -> int:
	return rng.randi_range(0, count - 1) if rng != null else randi_range(0, count - 1)
