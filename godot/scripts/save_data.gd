extends Node
## Local persistence for high scores, settings and the chosen character.
##
## Everything is stored in `user://savegame.cfg`, so the game can be played
## completely offline.

const SAVE_PATH := "user://savegame.cfg"
const MAX_SCORES := 20
## Daily Challenge results are kept for this many days.
const DAILY_DAYS := 30

var _config := ConfigFile.new()


## Loaded in `_init` rather than `_ready`: other autoloads (Sfx) read settings
## from their own `_ready`, which can run before this node's `_ready` does.
func _init() -> void:
	_config.load(SAVE_PATH)
	_migrate_progress()


func get_player_name() -> String:
	return str(_config.get_value("player", "name", ""))


func set_player_name(name: String) -> void:
	_config.set_value("player", "name", name)
	_save()


## The chosen nut, or the pistachio while the saved choice is still locked.
func get_selected_character() -> String:
	var id := str(_config.get_value("player", "character", Characters.DEFAULT_ID))
	return id if is_unlocked(id) else Characters.DEFAULT_ID


func set_selected_character(id: String) -> void:
	if not is_unlocked(id):
		return
	_config.set_value("player", "character", id)
	_save()


# --- Progress and unlocks ----------------------------------------------------


## Lifetime counters that unlock new nuts (see `Unlocks`): `runs`, `best_month`,
## `total_rocks`, `total_drops`, `total_revives` and `total_months`.
func progress_value(key: String) -> int:
	return int(_config.get_value("progress", key, 0))


func is_unlocked(id: String) -> bool:
	var character := Characters.get_by_id(id)
	if character["id"] != id:
		return false
	return Unlocks.is_free(character) or id in _unlocked_ids()


func unlocked_count() -> int:
	return Characters.LIST.filter(func(character): return is_unlocked(character["id"])).size()


## Adds a finished run to the lifetime counters. Returns the ids of the nuts
## that this run unlocked, in list order.
func record_run(stats: Dictionary) -> Array[String]:
	var month_reached := int(stats.get("month_reached", 1))
	_add_progress("runs", 1)
	_add_progress("total_rocks", int(stats.get("rocks_destroyed", 0)))
	_add_progress("total_drops", int(stats.get("drops_collected", 0)))
	_add_progress("total_revives", int(stats.get("revives", 0)))
	_add_progress("total_months", maxi(0, month_reached - 1))
	_config.set_value("progress", "best_month", maxi(progress_value("best_month"), month_reached))
	var fresh := _refresh_unlocks()
	_save()
	return fresh


## Unlocks every nut. Used by the smoke test.
func unlock_all() -> void:
	var ids: Array = []
	for character in Characters.LIST:
		ids.append(character["id"])
	_config.set_value("progress", "unlocked", ids)
	_save()


func _unlocked_ids() -> Array:
	return _config.get_value("progress", "unlocked", [])


func _add_progress(key: String, amount: int) -> void:
	_config.set_value("progress", key, progress_value(key) + amount)


## Stores every nut whose requirement is met. Unlocks are kept even if a
## requirement changes later.
func _refresh_unlocks() -> Array[String]:
	var unlocked := _unlocked_ids()
	var fresh: Array[String] = []
	for character in Characters.LIST:
		var id: String = character["id"]
		if Unlocks.is_free(character) or id in unlocked:
			continue
		if Unlocks.is_met(character, self):
			unlocked.append(id)
			fresh.append(id)
	_config.set_value("progress", "unlocked", unlocked)
	return fresh


## Saves from before the unlock system get their progress from the stored
## high scores once, so returning players do not start from scratch.
func _migrate_progress() -> void:
	if _config.has_section_key("progress", "runs") or not _config.has_section("scores"):
		return
	var runs := 0
	var best_month := 0
	var rocks := 0
	var months := 0
	for version in _config.get_section_keys("scores"):
		for entry in _config.get_value("scores", version, []):
			var survived := int(entry.get("year", 0)) * 12 + int(entry.get("month", 0))
			runs += 1
			months += survived
			best_month = maxi(best_month, survived + 1)
			rocks += int(entry.get("rocks_destroyed", 0))
	_config.set_value("progress", "runs", runs)
	_config.set_value("progress", "best_month", best_month)
	_config.set_value("progress", "total_rocks", rocks)
	_config.set_value("progress", "total_months", months)
	_refresh_unlocks()
	_save()


## Whether finished runs are posted to the world leaderboard.
func get_post_online() -> bool:
	return bool(_config.get_value("settings", "post_online", true))


func set_post_online(value: bool) -> void:
	_config.set_value("settings", "post_online", value)
	_save()


func get_muted() -> bool:
	return bool(_config.get_value("settings", "muted", false))


func set_muted(value: bool) -> void:
	_config.set_value("settings", "muted", value)
	_save()


## High score entries are dictionaries (name, score, character, month, ...).
func get_high_scores() -> Array:
	var scores: Array = _config.get_value("scores", Consts.GAME_VERSION, [])
	return scores.duplicate(true)


## Stores `entry` and returns its 1-based rank in the (trimmed) score table.
func add_high_score(entry: Dictionary) -> int:
	var scores := get_high_scores()
	scores.append(entry)
	scores.sort_custom(func(a, b): return int(a["score"]) > int(b["score"]))
	if scores.size() > MAX_SCORES:
		scores = scores.slice(0, MAX_SCORES)
	_config.set_value("scores", Consts.GAME_VERSION, scores)
	_save()
	for i in scores.size():
		if is_same(scores[i], entry):
			return i + 1
	return 0


# --- Daily Challenge ---------------------------------------------------------


## The best score of the Daily Challenge of `date` ("YYYY-MM-DD") on this
## device, or -1 if it was not played.
func daily_best(date: String) -> int:
	return int(_config.get_value("daily", date, {}).get("best", -1))


func daily_runs(date: String) -> int:
	return int(_config.get_value("daily", date, {}).get("runs", 0))


## Records a Daily Challenge run. Returns true for a new best of the day.
func record_daily(date: String, score: int) -> bool:
	var best := daily_best(date)
	_config.set_value("daily", date, {"best": maxi(best, score), "runs": daily_runs(date) + 1})
	# Only the last days are kept.
	var dates := Array(_config.get_section_keys("daily"))
	dates.sort()
	while dates.size() > DAILY_DAYS:
		_config.erase_section_key("daily", dates.pop_front())
	_save()
	return score > best


func _save() -> void:
	var error := _config.save(SAVE_PATH)
	if error != OK:
		push_warning("Could not write save file: %s" % error_string(error))
