class_name Mutators
extends RefCounted
## Odd weather in the quiet months: from month 2 on, about every other month
## without an event brings one of these. The skill screen forecasts it and the
## month opens with a weather report.
##
## Which month gets which weather depends only on the run seed, so a Daily
## Challenge has the same weather for everyone. Every mutator works per pixel
## or per 800 px, like the rest of the game.

const LIST := [
	{
		"id": "goldRain",
		"name": "Gold Rain",
		"icon": "mutator_goldRain",
		"color": Color8(250, 204, 21),
		"report": "Gold Rain: every rock you smash is golden and worth ten times the points.",
	},
	{
		"id": "lowGravity",
		"name": "Low Gravity",
		"icon": "mutator_lowGravity",
		"color": Color8(196, 181, 253),
		"report": "Low Gravity: you jump twice as high and rocks fall slower.",
	},
	{
		"id": "hail",
		"name": "Hail",
		"icon": "mutator_hail",
		"color": Color8(186, 230, 253),
		"report": "Hail: lots of small, fast hailstones.",
	},
	{
		"id": "fog",
		"name": "Fog",
		"icon": "mutator_fog",
		"color": Color8(203, 213, 225),
		"report": "Fog: you only see what is close to you.",
	},
]

## The first month that can have odd weather.
const FIRST_MONTH := 2
## Chance that a quiet month has odd weather.
const CHANCE := 0.5

# --- Tuning ---
## Gravity on the nut during Low Gravity, and how fast rocks fall then.
const LOW_GRAVITY_SCALE := 0.5
const LOW_GRAVITY_FALL := 0.75
## Hail: more stones, smaller and faster than rocks.
const HAIL_RATE := 1.8
const HAIL_MIN_SIZE := 9.0
const HAIL_MAX_SIZE := 16.0
const HAIL_SPEED := 1.35
## Fog: how far around the nut it stays clear, and where it is thickest.
const FOG_CLEAR := 150.0
const FOG_THICK := 260.0


## The odd weather of [param month] in the run with [param run_seed], or an
## empty string. Event months never have any.
static func for_month(run_seed: int, month: int) -> String:
	if month < FIRST_MONTH or (month - 1) % 3 == 2:
		return ""
	var generator := Seeds.generator(run_seed, 1000 + month)
	if generator.randf() >= CHANCE:
		return ""
	return LIST[generator.randi_range(0, LIST.size() - 1)]["id"]


static func get_by_id(id: String) -> Dictionary:
	for mutator in LIST:
		if mutator["id"] == id:
			return mutator
	return {}
