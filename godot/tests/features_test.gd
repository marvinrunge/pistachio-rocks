extends SceneTree
## Checks the mechanics added in 0.6.0, one by one, by stepping the simulation
## by hand:
## - caught drops build a combo that multiplies points; damage ends it;
## - squirrels come out at a set distance, chase, bite, and flee when stomped;
## - aimed lightning follows the nut, stops and strikes where it stopped;
## - every nut's ability on the Down key does what it says and recharges;
## - odd weather (mutators) comes in quiet months only and works as described;
## - the Daily Challenge is the same for everyone on a day, and the run's
##   random streams keep rocks independent of the player's choices;
## - the skill cards for abilities, squirrels and lightning, and the trade-off
##   cards, do what they say and are offered by the rules.
##
##     godot --headless --path godot -s res://tests/features_test.gd

const ElementScript := preload("res://scripts/element.gd")
const SquirrelScript := preload("res://scripts/squirrel.gd")
const SAVE_PATH := "user://savegame.cfg"
const STEP := 1.0 / 60.0
const SEED := 4242

var _game: Node2D
var _player: Node2D
var _failures := PackedStringArray()
var _checks := 0
var _had_save := false
var _save_backup := PackedByteArray()


func _initialize() -> void:
	_backup_save()
	root.get_node("Leaderboard").base_url = ""
	root.get_node("ScreenFit").dp_override = 1.0
	_run()


func _run() -> void:
	root.size = Vector2i(800, 700)
	_game = load("res://scenes/game.tscn").instantiate()
	root.add_child(_game)
	_player = _game.get_node("Player")
	await process_frame
	await process_frame
	_check_combo()
	_check_squirrel()
	_check_hunter()
	_check_abilities()
	_check_input_map()
	_check_mutators()
	_check_daily()
	_check_streams()
	_check_skill_offers()
	_check_ability_skills()
	_check_hazard_skills()
	_check_tradeoffs()
	_check_guardian_orb()
	_game.queue_free()
	await process_frame
	await _check_daily_menu()
	_restore_save()
	for voice in root.get_node("Sfx").get_children():
		voice.stop()
	print("Features test: %d checks." % _checks)
	if _failures.is_empty():
		print("Features test passed.")
	else:
		printerr("Features test failed with %d problem(s)." % _failures.size())
	quit(1 if not _failures.is_empty() else 0)


# --- Helpers -------------------------------------------------------------------


## A run that only moves when [method _step] says so, with nothing falling
## unless a check drops it.
func _start(id := Characters.DEFAULT_ID, run_seed := SEED) -> void:
	_game.start_run(id, run_seed)
	_game.set_physics_process(false)
	_quiet()


func _quiet() -> void:
	_game._rock_timer = -1.0e9
	_game._water_timer = -1.0e9
	_game._squirrel_timer = 1.0e9
	_game._clear_elements()
	for element in _game.elements_root.get_children():
		_game.elements_root.remove_child(element)
		element.free()


func _step(count := 1) -> void:
	for i in count:
		if _game.running:
			_game._physics_process(STEP)


func _drop(kind: int, x: float, y: float, size := 20.0, speed := 300.0) -> Node2D:
	var element := ElementScript.new()
	element.position = Vector2(x, y)
	_game.elements_root.add_child(element)
	element.setup(kind, size, speed, 2, Color.GRAY)
	return element


## A rock about to land with `gap` px between it and the nut (negative: on it).
func _drop_beside(gap: float, size := 20.0) -> Node2D:
	var nut: Rect2 = _player.hitbox()
	return _drop(ElementScript.Kind.ROCK, nut.end.x + gap, Consts.GROUND_Y - size - 4.0, size)


func _live_elements() -> Array:
	return _game.elements_root.get_children().filter(func(element): return not element.is_queued_for_deletion())


# --- Combo ---------------------------------------------------------------------


func _check_combo() -> void:
	var steps := {0: 1, 4: 1, 5: 2, 9: 2, 10: 3, 20: 4, 34: 4, 35: 5, 500: 5}
	for count in steps:
		_expect(_game.combo_multiplier(count) == steps[count], "a combo of %d multiplies by %d" % [count, steps[count]])

	_start()
	_drop_on(ElementScript.Kind.WATER)
	_step(3)
	_expect(_game.drops_collected == 1 and _game.combo == 1, "a caught drop adds to the combo")
	_drop_on(ElementScript.Kind.SNOW)
	_step(3)
	_expect(_game.combo == 2, "a snowflake does too")
	_drop_beside(8.0)
	_step(3)
	_expect(_game.combo == 2, "a rock landing beside the nut does not")

	# At a combo of 5 the points double; the rock that ends the combo still
	# counts with it.
	_game.combo = 4
	_drop_on(ElementScript.Kind.WATER)
	_step(3)
	_expect(_game.combo == 5 and _game.best_combo == 5, "the best combo is kept")
	var before: float = _game.score
	_drop_beside(-30.0)
	_step(3)
	var gained: float = _game.score - before - 3 * STEP
	_expect(is_equal_approx(gained, 2 * 2), "a smashed rock scores x2 at a combo of 5 (got %.2f)" % gained)
	_expect(_game.combo == 0 and _game.best_combo == 5, "taking damage ends the combo")
	var stats := _finish_stats()
	_expect(stats.get("best_combo") == 5 and stats.has("stomps") and not stats.has("near_misses"),
		"a finished run reports the best combo and stomps")


## A drop or rock about to land on the nut.
func _drop_on(kind: int, size := 20.0) -> Node2D:
	var nut: Rect2 = _player.hitbox()
	return _drop(kind, nut.get_center().x - size * 0.5, nut.position.y - size - 2.0, size)


func _finish_stats() -> Dictionary:
	var result := {}
	var capture := func(stats: Dictionary) -> void: result.merge(stats)
	_game.run_over.connect(capture)
	_game.give_up()
	_game.run_over.disconnect(capture)
	return result


# --- Squirrels ----------------------------------------------------------------


func _check_squirrel() -> void:
	_start()
	var squirrel: Node2D = _game._squirrel
	_expect(not squirrel.is_active(), "no squirrel in the first month")
	_game._squirrel_timer = 0.0
	_step()
	_expect(not squirrel.is_active(), "no squirrels in month 1 even when one is due")

	_game.month_counter = 2
	_game._squirrel_timer = 0.0
	# Near a wall, so there is room on one side only.
	_player.position.x = 60.0
	_step()
	var center: float = _player.center().x
	_expect(squirrel.x > center, "next to a wall it comes out on the open side")
	_expect(squirrel.is_active() and not squirrel.can_touch(), "a squirrel digs out in month 2")
	_expect(is_equal_approx(absf(squirrel.x - center), _game.SQUIRREL_DISTANCE),
		"it comes out %.0f px from the nut (got %.1f)" % [_game.SQUIRREL_DISTANCE, absf(squirrel.x - center)])
	_step(int(SquirrelScript.EMERGE_TIME * 60.0) + 1)
	_expect(squirrel.can_touch(), "after the mound it chases")
	var distance := absf(squirrel.x - center)
	_step(30)
	_expect(absf(squirrel.x - _player.center().x) < distance, "it runs at the nut")
	_expect(squirrel.speed < _game.max_speed, "it is slower than the nut")

	# It catches the nut on the ground: a bite.
	var health: float = _player.health
	squirrel.x = _player.center().x
	squirrel.velocity_x = 0.0
	_game.combo = 3
	_step()
	_expect(_player.health < health, "a bite hurts")
	_expect(squirrel.state == SquirrelScript.State.FLEEING and not squirrel.dizzy, "after biting it runs away")
	_expect(_game.combo == 0, "a bite ends the combo")

	# The nut lands on it: a stomp.
	squirrel.emerge(_player.center().x + 200.0, 2)
	_step(int(SquirrelScript.EMERGE_TIME * 60.0) + 1)
	squirrel.x = _player.center().x
	squirrel.velocity_x = 0.0
	var before: float = _game.score
	_player.position.y = squirrel.hitbox().position.y - _player.shelled_size().y - 4.0
	_player.velocity.y = 300.0
	for i in 10:
		_step()
		if _game.stomps > 0:
			break
	_expect(_game.stomps == 1, "landing on a squirrel stomps it")
	_expect(_player.velocity.y < 0.0, "the nut bounces off")
	_expect(squirrel.dizzy and squirrel.state == SquirrelScript.State.FLEEING, "a stomped squirrel flees, seeing stars")
	_expect(_game.score - before >= _game.STOMP_POINTS, "a stomp scores %d points" % _game.STOMP_POINTS)
	_expect(_game.combo == 1, "a stomp adds to the combo")

	# No squirrels during events, and none left over after a month.
	_start()
	_game.month_counter = 3
	_game.current_event = "storm"
	_game._squirrel_timer = 0.0
	_step()
	_expect(not squirrel.is_active(), "no squirrels during an event")


# --- Aimed lightning ------------------------------------------------------------


func _check_hunter() -> void:
	_start()
	var weather: Node2D = _game.weather
	weather.clear()
	_game._hunter_timer = 0.0
	_game._update_hunter(STEP)
	_expect(_game._hunter_phase == "track", "aimed lightning starts by following the nut")
	# The nut walks away: the marker follows, but no faster than its speed.
	var start_x: float = _game._hunter_x
	_player.position.x += 200.0
	_game._update_hunter(STEP)
	_expect(_game._hunter_x - start_x <= _game.HUNTER_SPEED * STEP + 0.01, "the marker cannot jump to the nut")
	for i in int(_game.HUNTER_TRACK * 60.0) + 1:
		_game._update_hunter(STEP)
	_expect(_game._hunter_phase == "lock", "then it stops")
	var locked: float = _game._hunter_x
	_expect(absf(locked - _player.center().x) < 1.0, "it stopped on the nut")
	# Walk away while it has stopped: the bolt strikes where the nut was.
	_player.position.x -= 120.0
	var hits: Array = []
	for i in int(_game.HUNTER_LOCK * 60.0) + 2:
		_game._update_hunter(STEP)
		hits.append_array(weather.update(STEP))
	_expect(hits.size() == 1, "one bolt strikes after the stop")
	if hits.size() == 1:
		var span: Vector2 = hits[0]
		_expect(is_equal_approx((span.x + span.y) * 0.5, locked), "it strikes where the marker stopped")
		var nut: Rect2 = _player.hitbox()
		_expect(nut.end.x < span.x or nut.position.x > span.y, "walking away in time is enough")
	_expect(_game._hunter_phase == "", "and waits for the next one")


# --- Abilities -----------------------------------------------------------------


func _check_abilities() -> void:
	var ids := {}
	for character in Characters.LIST:
		var ability := Abilities.for_character(character["id"])
		_expect(ability["character"] == character["id"], "%s has an ability of its own" % character["id"])
		_expect(Ui.icon(ability["icon"]) != null, "%s has an icon" % ability["id"])
		_expect(float(ability["cooldown"]) > float(ability["duration"]), "%s recharges after it ends" % ability["id"])
		ids[ability["id"]] = true
	_expect(ids.size() == Characters.LIST.size(), "every nut has a different ability")

	# Dash: a burst of speed in the walking direction.
	_start("pistachio")
	_press_ability()
	_expect(is_equal_approx(_player.velocity.x, Abilities.DASH_SPEED), "Dash bursts ahead (%.0f px/s)" % _player.velocity.x)
	_expect(_game.ability_cooldown > 4.9, "Dash starts its cooldown")
	var x: float = _player.position.x
	_press_ability()
	_step(20)
	_expect(_player.velocity.x <= _game.max_speed + 0.01, "after the dash the speed limit is back")
	_expect(_player.position.x - x > _game.max_speed * 20.0 * STEP, "a dash goes further than walking")
	_expect(_game.ability_cooldown > 0.0, "a second press while recharging does nothing")
	_step(int(5.0 * 60.0))
	_expect(is_zero_approx(_game.ability_cooldown), "Dash recharges in 5 s")

	# Spike Ball: rocks bounce off, and it stands still.
	_start("chestnut")
	_press_ability()
	_expect(_player.curled, "Spike Ball curls up")
	var health: float = _player.health
	Input.action_press("move_right")
	x = _player.position.x
	_drop_beside(-30.0)
	_step(10)
	Input.action_release("move_right")
	_expect(is_equal_approx(_player.health, health) and _game.rocks_destroyed == 1, "rocks shatter on the spikes")
	_expect(is_equal_approx(_player.position.x, x), "a spike ball does not walk")
	_step(90)
	_expect(not _player.curled, "it uncurls after 1.5 s")

	# Ground Pound: smashes the rocks above the 240 px around the nut.
	_start("walnut")
	var center: float = _player.center().x
	var near_rocks := [_drop(ElementScript.Kind.ROCK, center - 100.0, 200.0), _drop(ElementScript.Kind.ROCK, center + 80.0, 100.0)]
	var far_rocks := [_drop(ElementScript.Kind.ROCK, center - 200.0, 200.0), _drop(ElementScript.Kind.ROCK, center + 160.0, 100.0)]
	_press_ability()
	_expect(near_rocks.all(func(rock): return rock.is_queued_for_deletion()), "Ground Pound smashes the rocks near the nut")
	_expect(far_rocks.all(func(rock): return not rock.is_queued_for_deletion()), "and leaves the ones further away")
	_expect(_game.rocks_destroyed == 2 and _game.combo == 1, "they count as smashed and add to the combo")
	# Started in mid-air, it dives first.
	_start("walnut")
	_player.position.y -= 150.0
	_press_ability()
	_expect(_player.velocity.y >= Abilities.POUND_DIVE_SPEED, "in mid-air it dives")
	var rock := _drop(ElementScript.Kind.ROCK, _player.center().x + 50.0, 100.0, 20.0, 1.0)
	_step(20)
	_expect(rock.is_queued_for_deletion(), "and pounds on landing")

	# Water Magnet: drops drift towards the nut.
	_start("hazelnut")
	center = _player.center().x
	var drop := _drop(ElementScript.Kind.WATER, center + 200.0, 50.0, 15.0, 60.0)
	_press_ability()
	_step(30)
	_expect(drop.position.x + 7.5 < center + 200.0 - 100.0, "Water Magnet pulls drops in")

	# Double Jump: only in mid-air.
	_start("almond")
	_press_ability()
	_expect(is_zero_approx(_game.ability_cooldown), "on the ground Double Jump waits for the air")
	Input.action_press("jump")
	_step()
	Input.action_release("jump")
	_step(10)
	_press_ability()
	_expect(is_equal_approx(_player.velocity.y, -Abilities.DOUBLE_JUMP_STRENGTH + Consts.GRAVITY * STEP),
		"in mid-air it jumps again (%.1f)" % _player.velocity.y)
	_expect(_game.ability_cooldown > 2.9, "and recharges")

	# Slow Motion: everything else at half speed.
	_start("peanut")
	var slow := _drop(ElementScript.Kind.ROCK, 50.0, 0.0, 20.0, 120.0)
	var y: float = slow.position.y
	_press_ability()
	_step(60)
	var moved := slow.position.y - y
	_expect(absf(moved - 120.0 * 0.5) < 3.0, "Slow Motion halves the fall (%.1f px in a second)" % moved)
	_expect(is_equal_approx(_game.time_in_month, 61 * STEP), "the month goes on at full speed")

	# Cap Shield: the next hit does no harm.
	_start("acorn")
	_game.block_chance = 0.0
	_press_ability()
	_expect(_player.cap_shield, "Cap Shield raises the cap")
	health = _player.health
	_drop_beside(-30.0)
	_step(5)
	_expect(is_equal_approx(_player.health, health) and not _player.cap_shield, "it takes one hit")
	_drop_beside(-30.0)
	_step(5)
	_expect(_player.health < health, "the next hit hurts again")

	# Coconut Milk: regrows a quarter of the shell, but not when it is whole.
	_start("coconut")
	_press_ability()
	_expect(is_zero_approx(_game.ability_cooldown), "Coconut Milk waits while the shell is whole")
	_player.health = _game.max_health * 0.5
	_press_ability()
	_expect(is_equal_approx(_player.health, snappedf(_game.max_health * 0.75, 0.1)), "it regrows a quarter of the shell")
	_expect(_game.ability_cooldown > 19.9, "and recharges for 20 s")
	_game.stop()


func _press_ability() -> void:
	_game._ability_pending = true
	_step()


## The ability is on Down: S and the Down arrow, a gamepad's X and D-pad down,
## and the remote's Down (a Down arrow key).
func _check_input_map() -> void:
	for key in [KEY_S, KEY_DOWN]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = true
		_expect(InputMap.event_is_action(event, "ability"), "%s uses the ability" % OS.get_keycode_string(key))
	for button in [JOY_BUTTON_X, JOY_BUTTON_DPAD_DOWN]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = true
		_expect(InputMap.event_is_action(event, "ability"), "gamepad button %d uses the ability" % button)
	# A swipe down on a touch screen.
	_start("pistachio")
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = Vector2(300, 300)
	_game._handle_touch(touch)
	var drag := InputEventScreenDrag.new()
	drag.position = Vector2(300, 300 + Consts.JUMP_SWIPE_THRESHOLD + 5.0)
	_game._handle_drag(drag)
	_step()
	_expect(_game.ability_cooldown > 0.0, "a swipe down uses the ability")
	_game.stop()


# --- Mutators ------------------------------------------------------------------


func _check_mutators() -> void:
	var seen := {}
	var quiet := 0
	var odd := 0
	for run_seed in 300:
		_expect(Mutators.for_month(run_seed, 1) == "", "no odd weather in month 1")
		for month in range(2, 25):
			var mutator := Mutators.for_month(run_seed, month)
			_expect(mutator == Mutators.for_month(run_seed, month), "the weather of a month is fixed by the seed")
			if (month - 1) % 3 == 2:
				_expect(mutator == "", "no odd weather in an event month")
				continue
			quiet += 1
			if mutator != "":
				odd += 1
				seen[mutator] = true
	var share := odd / float(quiet)
	_expect(absf(share - Mutators.CHANCE) < 0.05, "about half the quiet months have odd weather (%.2f)" % share)
	_expect(seen.size() == Mutators.LIST.size(), "every kind of odd weather comes up")
	for mutator in Mutators.LIST:
		_expect(Ui.icon(mutator["icon"]) != null, "%s has an icon" % mutator["id"])

	# Hail: more, smaller stones.
	var plain: Dictionary = _game.spawn_rates(5, "", 800.0, 2.5)
	var hail: Dictionary = _game.spawn_rates(5, "", 800.0, 2.5, "hail")
	_expect(is_equal_approx(hail["rocks"], plain["rocks"] * Mutators.HAIL_RATE), "hail brings %.1fx the stones" % Mutators.HAIL_RATE)
	_start()
	_game.current_mutator = "hail"
	for i in 20:
		_game._spawn_hazard()
	_expect(_live_elements().all(func(stone): return stone.size >= Mutators.HAIL_MIN_SIZE and stone.size <= Mutators.HAIL_MAX_SIZE),
		"hailstones are small")

	# Low Gravity: twice as high.
	_start()
	_game.current_mutator = "lowGravity"
	var ground: float = _player.position.y
	var apex := 0.0
	Input.action_press("jump")
	_step()
	Input.action_release("jump")
	for i in 120:
		_step()
		apex = maxf(apex, ground - _player.position.y)
	_expect(apex > 220.0, "Low Gravity jumps twice as high (%.0f px)" % apex)

	# Gold Rain: every smashed rock is golden.
	_start()
	_game.current_mutator = "goldRain"
	var before: float = _game.score
	_drop_beside(-30.0, 20.0)
	_step(3)
	var gained: float = _game.score - before - 3 * STEP
	_expect(is_equal_approx(gained, 20.0), "Gold Rain makes a 2-point rock worth 20 (got %.2f)" % gained)

	# Fog: drawn around the nut.
	_start()
	_game.current_mutator = "fog"
	_game._fog.fade(true)
	for i in 30:
		_game._process(STEP * 2.0)
	_expect(_game._fog.visible and _game._fog.strength > 0.5, "Fog thickens around the nut")
	_game.set_world_visible(false)
	_expect(not _game._fog.visible, "and goes with the world")
	_game.set_world_visible(true)

	# The skill screen forecasts the next month; a month with odd weather
	# announces itself.
	var run_seed := _seed_with_mutator(2)
	_game.start_run(Characters.DEFAULT_ID, run_seed)
	_game.set_physics_process(false)
	var forecast: Dictionary = _game.forecast()
	_expect(str(forecast.get("text", "")).contains(Mutators.get_by_id(Mutators.for_month(run_seed, 2))["name"]),
		"the forecast names next month's weather")
	var reports: Array = []
	var listen := func(mutator: Dictionary) -> void: reports.append(mutator["id"])
	_game.mutator_started.connect(listen)
	_game.apply_skill({"id": "none"})
	_game.mutator_started.disconnect(listen)
	_expect(reports == [Mutators.for_month(run_seed, 2)] and _game.current_mutator == reports[0],
		"month 2 opens with its weather report")
	_game.month_counter = 2
	_expect(_game.forecast().get("icon", "") == "event_storm", "the forecast warns of an event")
	_game.stop()


func _seed_with_mutator(month: int) -> int:
	for run_seed in 1000:
		if Mutators.for_month(run_seed, month) != "":
			return run_seed
	return 0


# --- Daily Challenge and random streams -----------------------------------------


func _check_daily() -> void:
	var day := "2026-12-13"
	_expect(Daily.seed_for(day) == Daily.seed_for(day) and Daily.seed_for(day) >= 0, "a day has one seed")
	_expect(Daily.seed_for(day) != Daily.seed_for("2026-12-14"), "the next day has another")
	var nuts := {}
	var date := Time.get_unix_time_from_datetime_string("2026-01-01T12:00:00")
	for i in 60:
		var key := Time.get_date_string_from_unix_time(date + i * 86400)
		nuts[Daily.character_for(key)] = true
	_expect(nuts.size() >= 6, "the nut of the day changes (%d nuts in 60 days)" % nuts.size())
	var board := Daily.board_version(day)
	var pattern := RegEx.create_from_string("^[A-Za-z0-9._-]{1,32}$")
	_expect(pattern.search(board) != null and board.ends_with("-daily-20261213"), "the day's board is a valid version (%s)" % board)
	_expect(Daily.display_date(day) == "Sun 13 Dec", "dates read nicely (%s)" % Daily.display_date(day))

	var save_data := root.get_node("SaveData")
	save_data._config = ConfigFile.new()
	_expect(save_data.daily_best(day) == -1, "an unplayed day has no best")
	_expect(save_data.record_daily(day, 300), "a first run is the day's best")
	_expect(not save_data.record_daily(day, 200) and save_data.daily_best(day) == 300, "a worse run keeps the best")
	_expect(save_data.daily_runs(day) == 2, "the runs of the day are counted")
	for i in save_data.DAILY_DAYS + 5:
		save_data.record_daily(Time.get_date_string_from_unix_time(date + i * 86400), i)
	_expect(save_data._config.get_section_keys("daily").size() == save_data.DAILY_DAYS, "only the last days are kept")


## The rocks of a run do not depend on how much water falls (a skill can change
## that), so everyone on a field of the same width sees the same rocks.
func _check_streams() -> void:
	var first := _hazard_positions(1.0)
	var second := _hazard_positions(0.5)
	_expect(first.size() > 20 and first == second, "rocks fall the same way whatever the water does")
	_game.start_run(Characters.DEFAULT_ID, SEED)
	var a: int = _game.rng.seed
	_game.start_run(Characters.DEFAULT_ID, SEED + 1)
	_expect(a != _game.rng.seed, "another seed, other rocks")
	_game.start_run(Characters.DEFAULT_ID)
	var b: int = _game._run_seed
	_game.start_run(Characters.DEFAULT_ID)
	_expect(b != _game._run_seed, "a normal run gets a fresh seed")
	_game.stop()


func _hazard_positions(water_factor: float) -> Array:
	_game.start_run(Characters.DEFAULT_ID, SEED)
	_game.stop()
	_game.water_spawn_interval *= water_factor
	var positions := []
	for i in 60 * 20:
		_game._spawn_elements(STEP)
	for element in _game.elements_root.get_children():
		if element.is_hazard() and not element.is_queued_for_deletion():
			positions.append(element.position.x)
	_game._clear_elements()
	return positions


# --- Skill cards -----------------------------------------------------------------


## Every card has an icon and a text; every offer has a common card; one-off
## cards, rivals and maxed cards are not offered again.
func _check_skill_offers() -> void:
	var ids := {}
	for skill in Skills.CARDS:
		_expect(not ids.has(skill["id"]), "%s is listed once" % skill["id"])
		ids[skill["id"]] = true
		_expect(Ui.icon(skill["icon"]) != null, "%s has an icon" % skill["id"])
		_expect(Skills.get_by_id(skill["id"]) == skill, "%s can be looked up" % skill["id"])
		for character in Characters.LIST:
			var stats := NutStats.new(character)
			var state := {"ability": Abilities.for_character(character["id"]), "recharge": 1.0, "power": 0}
			var text := Skills.describe(skill, stats, 0, state)
			_expect(not text.is_empty() and not text.contains("%"[0] + "s"),
				"%s describes itself for the %s" % [skill["id"], character["id"]])

	var seen := {}
	var generator := RandomNumberGenerator.new()
	for run_seed in 400:
		generator.seed = run_seed
		var offer := Skills.roll_choices(1, [], generator)
		_expect(offer.size() == 3, "a normal month offers three cards")
		_expect(offer.any(func(skill): return skill["rarity"] == "common"), "always with a common card")
		for skill in offer:
			seen[skill["id"]] = true
		generator.seed = run_seed
		_expect(Skills.roll_choices(1, [], generator) == offer, "the offer follows the seed")
	for skill in Skills.CARDS:
		_expect(seen.has(skill["id"]), "%s comes up in normal months" % skill["id"])
	_check_rarities()

	var taken := [Skills.get_by_id("overcharge"), Skills.get_by_id("giantShell"), Skills.get_by_id("rockCrusher")]
	var maxed := Skills.maxed(taken, 0.0, 1.0, 0)
	for id in ["overcharge", "giantShell", "tinySeed", "rockCrusher"]:
		_expect(id in maxed, "%s is not offered again" % id)
	_expect(not "boulderSeason" in maxed and not "quickWits" in maxed, "the others still are")
	maxed = Skills.maxed([], Skills.MAX_BLOCK_CHANCE, Skills.MIN_RECHARGE, Abilities.MAX_BOOST)
	_expect("blockChance" in maxed and "quickWits" in maxed and "abilityBoost" in maxed, "maxed cards are left out")
	for month in [1, 12]:
		for i in 50:
			var offer := Skills.roll_choices(month, maxed + Skills.ONCE)
			_expect(not offer.any(func(skill): return skill["id"] in maxed + Skills.ONCE), "left-out cards stay out")


## Rarities: every card has one, the offers follow their chances, and the
## ends of seasons and years bring rarer cards.
func _check_rarities() -> void:
	for skill in Skills.CARDS:
		_expect(Skills.RARITIES.has(skill.get("rarity", "")), "%s has a rarity" % skill["id"])
	for id in ["shellFortification", "increasedAgility", "soothingRains"]:
		_expect(Skills.get_by_id(id)["rarity"] == "common", "%s is common" % id)
	_expect(Skills.RARITY_ORDER.size() == Skills.RARITIES.size()
		and Skills.RARITY_ORDER.all(func(key): return Skills.RARITIES.has(key)), "the rarities are in order")
	var total := 0.0
	for key in Skills.RARITIES:
		total += float(Skills.RARITIES[key]["chance"])
	_expect(is_equal_approx(total, 1.0), "the rarity chances add up to 100 %")

	var generator := RandomNumberGenerator.new()
	generator.seed = 2024
	var slots := {"common": 0, "rare": 0, "epic": 0}
	var offers := {}
	var count := 3000
	for i in count:
		for skill in Skills.roll_choices(1, [], generator):
			slots[skill["rarity"]] += 1
			offers[skill["id"]] = int(offers.get(skill["id"], 0)) + 1
	var share := func(key: String) -> float: return float(slots[key]) / (count * Skills.CHOICE_COUNT)
	_expect(share.call("common") > 0.67 and share.call("common") < 0.75, "about 70 %% of the cards are common (%.3f)" % share.call("common"))
	_expect(share.call("rare") > 0.21 and share.call("rare") < 0.28, "about 25 %% rare (%.3f)" % share.call("rare"))
	_expect(share.call("epic") > 0.03 and share.call("epic") < 0.07, "and about 5 %% epic (%.3f)" % share.call("epic"))
	var least_common := count
	var most_epic := 0
	for skill in Skills.CARDS:
		if skill["rarity"] == "common":
			least_common = mini(least_common, int(offers.get(skill["id"], 0)))
		elif skill["rarity"] == "epic":
			most_epic = maxi(most_epic, int(offers.get(skill["id"], 0)))
	_expect(most_epic * 3 < least_common, "an epic card comes up far less often than a common one (%d, %d)" % [most_epic, least_common])

	# The end of a season promises a rare or epic card, the end of a year an
	# epic one, in the middle of the offer.
	_expect(Skills.offer_floor(1) == "" and Skills.offer_floor(3) == "rare" and Skills.offer_floor(9) == "rare"
		and Skills.offer_floor(12) == "epic" and Skills.offer_floor(24) == "epic" and Skills.offer_floor(0) == "",
		"seasons end on a rare card, years on an epic one")
	var common := func(skill): return skill["rarity"] == "common"
	var season_epics := 0
	var year_cards := {}
	for i in 600:
		var season := Skills.roll_choices(6, [], generator)
		_expect(season.size() == 3 and season[1]["rarity"] != "common" and season.any(common),
			"the end of a season: a rare or epic card in the middle, and a common one")
		if season[1]["rarity"] == "epic":
			season_epics += 1
		var year := Skills.roll_choices(12, [], generator)
		_expect(year.size() == 3 and year[1]["rarity"] == "epic" and year.any(common),
			"the end of a year: an epic card in the middle, and a common one")
		year_cards[year[1]["id"]] = true
	_expect(season_epics > 60 and season_epics < 160, "a season's card is epic about one time in six (%d of 600)" % season_epics)
	for skill in Skills.CARDS:
		if skill["rarity"] == "epic":
			_expect(year_cards.has(skill["id"]), "%s can crown a year" % skill["id"])

	# A rarity the pool has run out of gives its slots to the others.
	var not_epic := Skills.CARDS.filter(func(skill): return skill["rarity"] != "epic").map(
		func(skill): return skill["id"])
	var epics := Skills.CARDS.filter(func(skill): return skill["rarity"] == "epic").map(
		func(skill): return skill["id"])
	for i in 50:
		var offer := Skills.roll_choices(1, not_epic, generator)
		_expect(offer.size() == mini(Skills.CHOICE_COUNT, epics.size())
			and offer.all(func(skill): return skill["rarity"] == "epic"), "only the epic cards are left to offer")
	for i in 50:
		var offer := Skills.roll_choices(1, epics, generator)
		_expect(offer.size() == 3 and offer.all(func(skill): return skill["rarity"] != "epic"),
			"a pool without epic cards still fills three slots")
		offer = Skills.roll_choices(12, epics, generator)
		_expect(offer.size() == 3 and offer.all(func(skill): return skill["rarity"] != "epic"),
			"and so does a year's end without them")


func _check_ability_skills() -> void:
	# Quick Wits: 15 % faster per card, down to 40 %.
	_start("pistachio")
	_game.apply_skill(Skills.get_by_id("quickWits"))
	_quiet()
	_press_ability()
	_expect(is_equal_approx(_game.ability_cooldown, 5.0 * 0.85 - STEP) or is_equal_approx(_game.ability_cooldown, 5.0 * 0.85),
		"Quick Wits: Dash recharges in 4.25 s (%.3f)" % _game.ability_cooldown)
	for i in 6:
		_game.apply_skill(Skills.get_by_id("quickWits"))
	_expect(is_equal_approx(_game.ability_recharge, Skills.MIN_RECHARGE), "Quick Wits stops at 60 %")
	_expect(_game.ability_cooldown <= 5.0 * Skills.MIN_RECHARGE + 0.001, "and shortens a running recharge")

	# Overcharge: two uses in a row, then one charge back at a time.
	_start("pistachio")
	_game.apply_skill(Skills.get_by_id("overcharge"))
	_quiet()
	_press_ability()
	_expect(_game.ability_charges == 1 and _game.ability_cooldown > 4.9, "Overcharge: one charge left after a dash")
	_step(int(Abilities.get_by_id("dash")["duration"] * 60.0) + 2)
	_press_ability()
	_expect(_game.ability_charges == 0, "a second dash right away")
	_press_ability()
	_expect(_game.ability_charges == 0 and not _game.ability_ready(), "then it is empty")
	_step(5 * 60)
	# The first charge was back 5 s after the first dash; the second is on its way.
	_expect(_game.ability_charges == 1 and _game.ability_cooldown > 4.5, "one charge comes back, and the next recharges")
	_step(5 * 60 + 1)
	_expect(_game.ability_charges == 2 and is_zero_approx(_game.ability_cooldown), "then both are back")

	# Ability Boost: 30 % more of the ability's main value.
	_start("chestnut")
	_game.apply_skill(Skills.get_by_id("abilityBoost"))
	_quiet()
	_press_ability()
	_expect(is_equal_approx(_game.ability_time, 1.5 * 1.3 - STEP) or is_equal_approx(_game.ability_time, 1.5 * 1.3),
		"Ability Boost: Spike Ball lasts 1.95 s (%.3f)" % _game.ability_time)
	_start("walnut")
	_game.apply_skill(Skills.get_by_id("abilityBoost"))
	_quiet()
	var center: float = _player.center().x
	var reached := _drop(ElementScript.Kind.ROCK, center + 140.0 - 10.0, 200.0)
	var beyond := _drop(ElementScript.Kind.ROCK, center + 170.0, 200.0)
	_press_ability()
	_expect(reached.is_queued_for_deletion() and not beyond.is_queued_for_deletion(), "Ground Pound reaches 312 px")
	_start("coconut")
	_game.apply_skill(Skills.get_by_id("abilityBoost"))
	_quiet()
	_player.health = 1.0
	_press_ability()
	_expect(is_equal_approx(_player.health, 1.0 + snappedf(_game.max_health * 0.325, 0.1)), "Coconut Milk regrows 32.5 %")
	_start("almond")
	for i in 3:
		_game.apply_skill(Skills.get_by_id("abilityBoost"))
	_quiet()
	_player.position.y -= 100.0
	_player.velocity.y = 0.0
	_press_ability()
	var strength := absf(_player.velocity.y - Consts.GRAVITY * STEP)
	_expect(is_equal_approx(strength * strength, pow(Abilities.DOUBLE_JUMP_STRENGTH, 2) * 1.9),
		"three boosts make the second jump 90 %% higher (%.1f)" % strength)
	_game.stop()


func _check_hazard_skills() -> void:
	# Squirrel Bane: double points for a stomp, a slower squirrel.
	_start()
	_game.apply_skill(Skills.get_by_id("squirrelBane"))
	_quiet()
	var squirrel: Node2D = _game._squirrel
	_game._spawn_squirrel()
	var normal: float = minf(SquirrelScript.MAX_SPEED, SquirrelScript.BASE_SPEED)
	_expect(is_equal_approx(squirrel.speed, normal * _game.SQUIRREL_BANE_SPEED), "Squirrel Bane slows squirrels")
	_step(int(SquirrelScript.EMERGE_TIME * 60.0) + 1)
	squirrel.x = _player.center().x
	squirrel.velocity_x = 0.0
	_player.position.y = squirrel.hitbox().position.y - _player.shelled_size().y - 4.0
	_player.velocity.y = 300.0
	var before: float = _game.score
	for i in 10:
		_step()
		if _game.stomps > 0:
			break
	_expect(_game.score - before >= 2 * _game.STOMP_POINTS and _game.score - before < 2 * _game.STOMP_POINTS + 1.0,
		"a stomp scores double (%.2f)" % (_game.score - before))

	# Lightning Sense: every bolt warns longer.
	_start()
	_game.apply_skill(Skills.get_by_id("lightningSense"))
	_quiet()
	_expect(is_equal_approx(_game.hunter_lock(), _game.HUNTER_LOCK + 0.3), "Lightning Sense: aimed lightning waits longer")
	_game.weather.add_strike(100.0, 40.0)
	var strike: Dictionary = _game.weather._strikes.back()
	_expect(is_equal_approx(strike["warning"], _game.weather.WARNING_DURATION + 0.3), "and so do random bolts")
	var hits: Array = []
	for i in int((_game.weather.WARNING_DURATION + 0.25) * 60.0):
		hits.append_array(_game.weather.update(STEP))
	_expect(hits.is_empty(), "a bolt has not struck after the normal warning")
	for i in 6:
		hits.append_array(_game.weather.update(STEP))
	_expect(hits.size() == 1, "it strikes 0.3 s later")
	_game.start_run(Characters.DEFAULT_ID, SEED)
	_expect(is_zero_approx(_game.weather.warning_bonus) and not _game.lightning_sense, "a new run starts without it")
	_game.stop()


## Guardian Orb: orbs circle the nut, smash the rocks they touch and rest.
func _check_guardian_orb() -> void:
	var orb := Skills.get_by_id("guardianOrb")
	_expect(orb["rarity"] == "epic", "Guardian Orb is epic")
	_start("pistachio")
	var plain_reach: float = maxf(_player.shelled_size().x, _player.shelled_size().y) * 0.5 + _game.ORB_GAP
	_game.apply_skill(orb)
	_quiet()
	_game.block_chance = 0.0
	_expect(_game.orb_recharge.size() == 1 and _game._orb_root.get_child_count() == 1, "Guardian Orb: one orb")
	var reach: float = _game.orb_positions()[0].distance_to(_player.center())
	_expect(is_equal_approx(reach, plain_reach) and reach > _player.shelled_size().y * 0.5,
		"it circles outside the shell (%.0f px)" % reach)
	var angle: float = _game.orb_angle
	var quarter := roundi(_game.ORB_PERIOD * 60.0 / 4.0)
	_step(quarter)
	_expect(absf(angle_difference(angle, _game.orb_angle) - TAU * quarter / (_game.ORB_PERIOD * 60.0)) < 0.01,
		"and turns once every %s s" % _game.ORB_PERIOD)

	# A rock where the orb is about to be breaks, without touching the shell.
	var next_spot := func() -> Vector2:
		var next: float = _game.orb_angle + TAU / _game.ORB_PERIOD * STEP
		return _player.center() + Vector2.from_angle(next) * reach
	_game.orb_angle = -PI * 0.5
	var rocks: int = _game.rocks_destroyed
	var score: float = _game.score
	var health: float = _player.health
	var spot: Vector2 = next_spot.call()
	var rock := _drop(ElementScript.Kind.ROCK, spot.x - 15.0, spot.y - 15.0, 30.0, 0.0)
	_step()
	_expect(rock.is_queued_for_deletion() and _game.rocks_destroyed == rocks + 1, "the orb smashes a rock it touches")
	_expect(_game.score - score >= 3.0, "for the rock's points (%.1f)" % (_game.score - score))
	_expect(is_equal_approx(_player.health, health), "and the shell takes no damage")
	_expect(_game.orb_recharge[0] > Skills.ORB_RECHARGE - 0.1 and _game._orb_root.get_child(0).ready_share < 0.1,
		"then the orb rests")
	spot = next_spot.call()
	rock = _drop(ElementScript.Kind.ROCK, spot.x - 15.0, spot.y - 15.0, 30.0, 0.0)
	_step()
	_expect(not rock.is_queued_for_deletion(), "a resting orb smashes nothing")
	_quiet()
	_step(roundi(Skills.ORB_RECHARGE * 60.0))
	_expect(_game.orb_recharge[0] == 0.0 and _game._orb_root.get_child(0).ready_share == 1.0,
		"after %s s it is back" % Skills.ORB_RECHARGE)
	_game.orb_angle = -PI * 0.5
	spot = next_spot.call()
	var meteor := _drop(ElementScript.Kind.METEOR, spot.x - 15.0, spot.y - 15.0, 30.0, 0.0)
	_step()
	_expect(not meteor.is_queued_for_deletion() and _game.orb_recharge[0] == 0.0, "meteors are too much for it")
	_quiet()

	# More orbs, evenly spaced, up to three.
	_expect(not "guardianOrb" in Skills.maxed([orb, orb], 0.0, 1.0), "a second and third orb can be offered")
	_expect("guardianOrb" in Skills.maxed([orb, orb, orb], 0.0, 1.0), "but no fourth")
	for i in 3:
		_game.apply_skill(orb)
	_quiet()
	_expect(_game.orb_recharge.size() == Skills.MAX_ORBS and _game._orb_root.get_child_count() == Skills.MAX_ORBS,
		"three orbs at most")
	_game.orb_angle = PI * 0.5
	_expect(is_equal_approx(_game.orb_positions()[0].y, Consts.GROUND_Y - _game.ORB_SIZE),
		"below the nut an orb rolls along the ground")
	_player.position.y -= 120.0
	var points: Array = _game.orb_positions()
	_player.position.y += 120.0
	_expect(is_equal_approx(points[0].distance_to(points[1]), reach * sqrt(3.0))
		and is_equal_approx(points[1].distance_to(points[2]), reach * sqrt(3.0)), "evenly spaced")
	var state: Dictionary = {"ability": _game.ability, "recharge": 1.0, "power": 0, "orbs": 0}
	_expect(Skills.describe(orb, _game.stats, 0, state).contains("%s s" % Ui.number(Skills.ORB_RECHARGE))
		and orb["description"].contains("%s s" % Ui.number(Skills.ORB_RECHARGE)), "the card names the rest")
	state["orbs"] = 2
	_expect(Skills.describe(orb, _game.stats, 0, state).contains("2 » 3"), "and how many orbs there will be")
	_game.start_run("pistachio", SEED)
	_expect(_game.orb_recharge.is_empty() and _game._orb_root.get_child_count() == 0, "a new run starts without orbs")

	# A Giant Shell carries its orb further out.
	_start("pistachio")
	_game.apply_skill(Skills.get_by_id("giantShell"))
	_game.apply_skill(orb)
	_quiet()
	_expect(_game.orb_positions()[0].distance_to(_player.center()) > reach + 5.0, "a giant nut's orb circles wider")


func _check_tradeoffs() -> void:
	# Giant Shell: more shell, a bigger and slower nut, feet on the ground.
	_start("pistachio")
	var size: Vector2 = _player.shelled_size()
	var feet: float = _player.position.y + size.y
	_game.apply_skill(Skills.get_by_id("giantShell"))
	_expect(is_equal_approx(_game.max_health, 20.0 * 1.6) and is_equal_approx(_player.max_health, 32.0), "Giant Shell: 32 HP")
	_expect(is_equal_approx(_game.max_speed, 160.0 * 0.9), "and 10 % slower")
	_expect(_player.shelled_size().is_equal_approx(size * Skills.GIANT_SIZE), "and 25 % bigger")
	_expect(is_equal_approx(_player.position.y + _player.shelled_size().y, feet), "standing where it stood")
	_game.start_run("pistachio", SEED)
	_expect(_player.shelled_size().is_equal_approx(size), "a new run starts at normal size")

	# Tiny Nut: smaller, less shell.
	_start("pistachio")
	_game.apply_skill(Skills.get_by_id("tinySeed"))
	_expect(is_equal_approx(_game.max_health, 13.0) and _player.health <= 13.0, "Tiny Nut: 13 HP")
	_expect(_player.shelled_size().is_equal_approx(size * Skills.TINY_SIZE), "and 25 % smaller")

	# Rock Crusher: double points and double damage.
	_start("pistachio")
	_game.block_chance = 0.0
	var health: float = _player.health
	_drop_on(ElementScript.Kind.ROCK, 20.0)
	_step(3)
	var plain_damage: float = health - _player.health
	_start("pistachio")
	_game.apply_skill(Skills.get_by_id("rockCrusher"))
	_quiet()
	_game.block_chance = 0.0
	health = _player.health
	var before: float = _game.score
	_drop_on(ElementScript.Kind.ROCK, 20.0)
	_step(3)
	var gained: float = _game.score - before - 3 * STEP
	_expect(is_equal_approx(gained, 4.0), "Rock Crusher: a 2-point rock scores 4 (%.2f)" % gained)
	_expect(plain_damage > 0.0 and is_equal_approx(health - _player.health, plain_damage * 2.0),
		"and hurts twice as much (%.1f, normally %.1f)" % [health - _player.health, plain_damage])

	# Boulder Season: fewer, bigger rocks.
	var plain: Dictionary = _game.spawn_rates(5, "", 800.0, 2.5)
	var boulders: Dictionary = _game.spawn_rates(5, "", 800.0, 2.5, "", Skills.BOULDER_RATE)
	_expect(is_equal_approx(boulders["rocks"], plain["rocks"] * 0.6) and is_equal_approx(boulders["drops"], plain["drops"]),
		"Boulder Season: 40 % fewer rocks, as many drops")
	_start()
	_game.apply_skill(Skills.get_by_id("boulderSeason"))
	_quiet()
	for i in 30:
		_game._spawn_hazard()
	_expect(_live_elements().all(func(rock): return rock.size >= Consts.MIN_ELEMENT_SIZE * 1.5 - 0.01),
		"and every rock 50 % bigger")
	_game.stop()


## The start screen offers the day's challenge, which plays the day's nut and
## seed whether or not that nut is unlocked.
func _check_daily_menu() -> void:
	var save_data := root.get_node("SaveData")
	save_data._config = ConfigFile.new()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var today := Daily.today()
	var nut: String = Characters.get_by_id(Daily.character_for(today))["name"]
	var button: Button = main.get_node("%StartScreen").get_node("%DailyButton")
	_expect(button.visible and button.text.contains(nut), "the start screen offers today's challenge (%s)" % button.text)
	main._on_start_action("DailyButton")
	var game: Node2D = main.get_node("Game")
	_expect(game.running and game.daily_date == today, "the Daily Challenge starts")
	_expect(game.character_id == Daily.character_for(today), "with the nut of the day, even a locked one")
	_expect(game._run_seed == Daily.seed_for(today), "and the seed of the day")
	var stats := {}
	game.run_over.connect(func(result: Dictionary) -> void: stats.merge(result))
	main._give_up()
	await process_frame
	_expect(stats.get("version") == Daily.board_version(today) and stats.get("daily") == today,
		"the run goes to the day's board")
	_expect(save_data.daily_best(today) == int(stats.get("score", -2)), "the day's best is kept")
	main.get_node("%NameEntryScreen").name_submitted.emit("Daily Bot")
	await process_frame
	_expect(main.get_node("%HighScoresScreen").get_node("%DailyTab").button_pressed, "the daily tab opens after the run")

	# Skill cards: trade-offs are marked, ability skills name the ability.
	main._start_run()
	var screen: Control = main.get_node("%LevelUpScreen")
	var choices := [Skills.get_by_id("giantShell"), Skills.get_by_id("abilityBoost"), Skills.get_by_id("shellFortification")]
	screen.present(1, choices, game.stats, 0, {}, game.ability_state())
	await process_frame
	var cards: Array = screen.get_node("%Cards").get_children()
	var texts := cards.map(func(card): return card.get_child(0).get_node("Description").text)
	_expect(cards[0].get_child(0).get_node("Tags/Tag").visible and not cards[1].get_child(0).get_node("Tags/Tag").visible,
		"trade-off cards are marked")
	var rarities := cards.map(func(card): return card.get_child(0).get_node("Tags/Rarity").text)
	_expect(rarities == ["RARE", "RARE", "COMMON"], "every card names its rarity (%s)" % [rarities])
	var resting := cards.map(func(card): return (card.get_theme_stylebox("normal") as StyleBoxFlat).border_color)
	_expect(resting[0] == resting[1] and resting[0] != resting[2], "rare cards wear their rarity's border")
	screen.present(1, [Skills.get_by_id("rockCrusher")], game.stats, 0, {}, game.ability_state())
	await process_frame
	_expect(cards[0].get_child(0).get_node("Tags/Rarity").text == "EPIC"
		and (cards[0].get_theme_stylebox("normal") as StyleBoxFlat).border_color != resting[0],
		"and epic cards theirs")
	_expect(cards[0].get_child(0).get_node("Hint").text == "Take the deal", "and offer a deal")
	_expect(str(texts[1]).contains(game.ability["name"]), "Ability Boost names the nut's ability (%s)" % texts[1])
	var subtitle: Label = screen.get_node("Center/Column/Subtitle")
	_expect(subtitle.text.begins_with("Pick a skill"), "a normal month just asks for a pick")
	screen.present(3, choices, game.stats, 0, {}, game.ability_state())
	_expect(subtitle.text.contains("rare"), "the end of a season promises a rare card (%s)" % subtitle.text)
	screen.present(12, choices, game.stats, 0, {}, game.ability_state())
	_expect(subtitle.text.contains("epic"), "the end of a year an epic one (%s)" % subtitle.text)
	screen.present(1, choices, game.stats, 0, {}, game.ability_state())
	_expect(subtitle.text.begins_with("Pick a skill") and not subtitle.has_theme_color_override("font_color"),
		"and the next month asks plainly again")
	game.stop()
	main.queue_free()
	await process_frame


# --- Bookkeeping ---------------------------------------------------------------


func _expect(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		return
	_failures.append(description)
	printerr("FAIL: ", description)


func _backup_save() -> void:
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if _had_save:
		_save_backup = FileAccess.get_file_as_bytes(SAVE_PATH)


func _restore_save() -> void:
	if _had_save:
		var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		file.store_buffer(_save_backup)
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
