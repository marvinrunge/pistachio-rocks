## Unlock requirements of the nuts (see the `unlock` entry in `Characters.LIST`).
##
## A requirement names a lifetime progress value kept by `SaveData`
## (`best_month`, `total_rocks`, `total_drops`, `total_revives`, ...) and the
## target it has to reach. `save` is the SaveData node; it is passed in so the
## autoload can use these helpers while it is still being created.
class_name Unlocks
extends RefCounted


static func requirement(character: Dictionary) -> Dictionary:
	return character.get("unlock", {})


static func is_free(character: Dictionary) -> bool:
	return requirement(character).is_empty()


static func target(character: Dictionary) -> int:
	return int(requirement(character).get("target", 0))


## Progress towards the requirement, capped at the target.
static func current(character: Dictionary, save: Object) -> int:
	var key := str(requirement(character).get("key", ""))
	if key.is_empty():
		return 0
	return mini(int(save.progress_value(key)), target(character))


static func is_met(character: Dictionary, save: Object) -> bool:
	return is_free(character) or current(character, save) >= target(character)


static func text(character: Dictionary) -> String:
	return str(requirement(character).get("text", ""))
