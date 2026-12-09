## The scaling stats of one run: shell HP, top speed and water healing.
##
## Each nut multiplies the shared base values, and every skill adds a
## percentage of the nut's own base value. A walnut with 150 % shell therefore
## gains 50 % more HP from each Shell Fortification than the pistachio does,
## and the gap between the nuts never shrinks during a run.
class_name NutStats
extends RefCounted

const BASE := {
	"health": Consts.INITIAL_MAX_HEALTH,
	"speed": Consts.MAX_PLAYER_SPEED,
	"heal": Consts.WATER_HEAL_AMOUNT,
}

## The nut's starting value per stat (base value times its multiplier).
var base: Dictionary = {}
## Sum of all skill bonuses per stat, as a fraction of `base` (0.25 = +25 %).
var bonus: Dictionary = {}


func _init(character: Dictionary = {}) -> void:
	for key in BASE:
		var factor := Characters.base_factor(character, key) if not character.is_empty() else 1.0
		base[key] = float(BASE[key]) * factor
		bonus[key] = 0.0


## Current value of a scaling stat.
func value(key: String) -> float:
	return float(base[key]) * (1.0 + float(bonus[key]))


## Absolute amount a bonus of `fraction` would add for this nut.
func gain(key: String, fraction: float) -> float:
	return float(base[key]) * fraction


func add_bonus(key: String, fraction: float) -> void:
	bonus[key] = float(bonus[key]) + fraction


## The nut's base value relative to the pistachio (1.0 = 100 %).
func factor(key: String) -> float:
	return float(base[key]) / float(BASE[key])
