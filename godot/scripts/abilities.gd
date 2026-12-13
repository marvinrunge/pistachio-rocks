class_name Abilities
extends RefCounted
## Every nut has one active ability on the Down key (keyboard S or Down,
## gamepad X or D-pad down, the remote's Down, a swipe down on touch screens).
## It recharges over [code]cooldown[/code] seconds; some last
## [code]duration[/code] seconds. `game.gd` carries them out.

const LIST := [
	{
		"id": "dash",
		"character": "pistachio",
		"name": "Dash",
		"icon": "ability_dash",
		"cooldown": 5.0,
		"duration": 0.22,
		"description": "Dashes ahead in a burst of speed.",
	},
	{
		"id": "curl",
		"character": "chestnut",
		"name": "Spike Ball",
		"icon": "ability_curl",
		"cooldown": 10.0,
		"duration": 1.5,
		"description": "Curls up for 1.5 s: rocks and squirrels bounce off its spikes, but it stands still.",
	},
	{
		"id": "pound",
		"character": "walnut",
		"name": "Ground Pound",
		"icon": "ability_pound",
		"cooldown": 10.0,
		"duration": 0.0,
		"description": "Slams into the ground and smashes the rocks above the 240 px around it.",
	},
	{
		"id": "magnet",
		"character": "hazelnut",
		"name": "Water Magnet",
		"icon": "ability_magnet",
		"cooldown": 12.0,
		"duration": 4.0,
		"description": "Pulls nearby water drops in for 4 s.",
	},
	{
		"id": "doubleJump",
		"character": "almond",
		"name": "Double Jump",
		"icon": "ability_double_jump",
		"cooldown": 3.0,
		"duration": 0.0,
		"description": "Jumps once more in mid-air.",
	},
	{
		"id": "slow",
		"character": "peanut",
		"name": "Slow Motion",
		"icon": "ability_slow",
		"cooldown": 15.0,
		"duration": 3.0,
		"description": "Everything but the peanut moves at half speed for 3 s.",
	},
	{
		"id": "cap",
		"character": "acorn",
		"name": "Cap Shield",
		"icon": "ability_cap",
		"cooldown": 12.0,
		"duration": 5.0,
		"description": "Raises its cap: the next rock, bite or bolt within 5 s does no harm.",
	},
	{
		"id": "milk",
		"character": "coconut",
		"name": "Coconut Milk",
		"icon": "ability_milk",
		"cooldown": 20.0,
		"duration": 0.0,
		"description": "Drinks deep and regrows a quarter of its shell.",
	},
]

# --- Tuning ---
## Top speed of a dash, in pixels per second.
const DASH_SPEED := 560.0
## Width of the stretch a Ground Pound clears, centred on the nut.
const POUND_REACH := 240.0
## Downward speed of a Ground Pound started in mid-air.
const POUND_DIVE_SPEED := 900.0
## Upward speed of the second jump (a normal jump is 600).
const DOUBLE_JUMP_STRENGTH := 540.0
## How far away water drops feel the magnet, and how fast they come.
const MAGNET_RANGE := 320.0
const MAGNET_SPEED := 240.0
## How fast the rest of the world runs during Slow Motion.
const SLOW_FACTOR := 0.5
## Share of the maximum shell that Coconut Milk regrows.
const MILK_HEAL := 0.25
## Ability Boost: each stack adds this share to the ability's main value (how
## long it lasts, how far it reaches, how high or how much), up to
## [constant MAX_BOOST] stacks.
const BOOST_STEP := 0.3
const MAX_BOOST := 3


## The ability of the nut with [param character_id].
static func for_character(character_id: String) -> Dictionary:
	for ability in LIST:
		if ability["character"] == character_id:
			return ability
	return LIST[0]


static func get_by_id(id: String) -> Dictionary:
	for ability in LIST:
		if ability["id"] == id:
			return ability
	return {}


## The factor Ability Boost puts on the ability's main value at `power` stacks.
static func boost(power: int) -> float:
	return 1.0 + BOOST_STEP * power


## What one more stack of Ability Boost does for `ability`, with the numbers
## before and after, for the skill card.
static func boost_text(ability: Dictionary, power: int) -> String:
	var before := boost(power)
	var after := boost(power + 1)
	var percent := roundi(BOOST_STEP * 100.0)
	var duration := float(ability["duration"])
	match ability["id"]:
		"dash":
			return "Dash goes %d%% further" % percent
		"pound":
			return "Ground Pound reaches %d%% further\n%s px » %s px" % [
				percent, Ui.number(POUND_REACH * before), Ui.number(POUND_REACH * after)]
		"magnet":
			return "Water Magnet pulls from %d%% further for %d%% longer" % [percent, percent]
		"doubleJump":
			return "Double Jump goes %d%% higher" % percent
		"milk":
			return "Coconut Milk regrows %d%% more\n%s%% » %s%% of the shell" % [
				percent, Ui.number(MILK_HEAL * before * 100.0), Ui.number(MILK_HEAL * after * 100.0)]
	return "%s lasts %d%% longer\n%s s » %s s" % [
		ability["name"], percent, Ui.number(snappedf(duration * before, 0.1)), Ui.number(snappedf(duration * after, 0.1))]
