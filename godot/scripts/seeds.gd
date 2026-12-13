class_name Seeds
extends RefCounted
## Turns one run seed into the independent seeds a run is made of.
##
## A run draws its random numbers from several generators, one per kind of
## thing, so that one kind never shifts another: rocks fall the same way
## whether or not the player took a skill that brings more water, and the
## month's weather and skill offers do not depend on how many rocks fell.
## Everyone who plays the Daily Challenge on a field of the same width sees the
## same rocks and drops, and everyone gets the same weather, squirrels and
## skill offers (for the same picks).

## Streams of a run, see [method stream]: falling rocks and lightning, water and
## snow, lucky blocks and golden touches, and the run's plan (wind direction,
## skill offers).
enum Stream { HAZARDS, DROPS, LUCK, PLAN }

const _GOLDEN := -7046029254386353131 # 0x9E3779B97F4A7C15
const _MIX_1 := -4658895280553007687 # 0xBF58476D1CE4E5B9
const _MIX_2 := -7723592293110705685 # 0x94D049BB133111EB
const MAX_SEED := 9223372036854775807


## SplitMix64 of [param value] and [param salt]: a well-spread 64-bit number
## that is the same on every platform.
static func mix(value: int, salt: int) -> int:
	var z := value + (salt + 1) * _GOLDEN
	z = (z ^ _shr(z, 30)) * _MIX_1
	z = (z ^ _shr(z, 27)) * _MIX_2
	return z ^ _shr(z, 31)


## A seed of 0 or more (a run seed, see `game.gd`).
static func positive(value: int) -> int:
	return value & MAX_SEED


## The seed of one stream of the run with [param run_seed].
static func stream(run_seed: int, which: Stream) -> int:
	return mix(run_seed, 100 + which)


## A generator for a one-off decision, e.g. the weather of a month.
static func generator(run_seed: int, salt: int) -> RandomNumberGenerator:
	var result := RandomNumberGenerator.new()
	result.seed = mix(run_seed, salt)
	return result


## Logical shift right (GDScript's `>>` keeps the sign).
static func _shr(value: int, bits: int) -> int:
	return (value >> bits) & ((1 << (64 - bits)) - 1)
