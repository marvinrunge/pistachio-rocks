extends Node2D
## Gameplay orchestration: pacing, spawning, collisions, events and rewards.
##
## The scene is inert until [method start_run] is called.
##
## Fair on every screen: the simulation runs in fixed steps of 1/60 s in
## [method _physics_process] and takes every random number that matters from
## [member rng], so the same seed and the same inputs give the same run at 30,
## 60 or 144 frames per second. Physics interpolation keeps the motion smooth in
## between. The field is as wide as the screen, but spawn rates and the Seismic
## Slam are tuned per [constant Consts.GAME_WIDTH] pixels, so every stretch of
## that width is as busy as the classic 800 x 700 window. What hunts the nut
## (squirrels, aimed lightning) appears at a set distance from it instead.
##
## Beyond surviving: catching drops builds a combo that multiplies the points
## of rocks, slams and stomps, every nut has an active ability on the Down key,
## quiet months may bring odd weather (see `Mutators`), and a Daily Challenge
## plays a run that is the same for everyone (see `Daily`).

const ElementScript := preload("res://scripts/element.gd")
const SquirrelScript := preload("res://scripts/squirrel.gd")
const FogScript := preload("res://scripts/fog_layer.gd")
const OrbScript := preload("res://scripts/orb.gd")

## How long a jump press is remembered while the nut is still in the air.
const JUMP_BUFFER_TIME := 0.15
const FIRE_DAMAGE_PER_SECOND := 1.0
const LIGHTNING_DAMAGE_RATIO := 0.33
## Lightning strikes per second on every 800 px of a thunderstorm.
const LIGHTNING_RATE := 1.5
## Strength of the white screen flash of a lightning strike. Kept soft: a wide
## screen sees a few strikes per second, and the bolt itself is bright enough.
const LIGHTNING_FLASH := 0.35
## Width of the stretch a Seismic Slam clears, centred on the nut.
const SLAM_REACH := Consts.GAME_WIDTH
## Points per rock a Seismic Slam smashes.
const SLAM_POINTS := 10
## Combo counts at which the multiplier steps up to x2, x3, x4 and x5.
const COMBO_STEPS := [5, 10, 20, 35]
## Points for landing on a squirrel (twice as many with Squirrel Bane), and
## how high the nut bounces off it.
const STOMP_POINTS := 25
const STOMP_BOUNCE := 420.0
## How far the nut's feet may sink into a squirrel and still count as landing on it.
const STOMP_TOLERANCE := 14.0
## A squirrel bite hurts like a 30 px rock.
const BITE_DAMAGE := 3.0
## Squirrels come out this far from the nut, from month 2 on in quiet months.
const SQUIRREL_DISTANCE := 300.0
const SQUIRREL_FIRST_MONTH := 2
## Seconds before the first squirrel of a month and between squirrels; autumn
## (squirrel season) sends them more often.
const SQUIRREL_FIRST_DELAY := Vector2(4.0, 9.0)
const SQUIRREL_INTERVAL := Vector2(12.0, 20.0)
const SQUIRREL_AUTUMN_INTERVAL := Vector2(8.0, 14.0)
## Aimed lightning in a thunderstorm: a marker follows the nut, stops and strikes.
const HUNTER_TRACK := 1.6
const HUNTER_LOCK := 0.7
const HUNTER_SPEED := 240.0
const HUNTER_WIDTH := 56.0
const HUNTER_INTERVAL := Vector2(3.5, 6.0)
## Lightning Sense: every bolt warns this much longer, aimed ones included.
const LIGHTNING_SENSE_BONUS := 0.3
## Squirrel Bane: squirrels run at this share of their speed.
const SQUIRREL_BANE_SPEED := 0.85
## Guardian Orb: the orbs circle this far outside the shell, one turn every
## ORB_PERIOD seconds, and rest `Skills.ORB_RECHARGE` seconds after a rock.
const ORB_GAP := 26.0
const ORB_SIZE := 10.0
const ORB_PERIOD := 1.8
## Input kinds reported with a run, see [method input_kind].
const INPUT_KINDS := ["keyboard", "gamepad", "touch"]
## The reported field width is rounded to this many pixels.
const FIELD_WIDTH_STEP := 50.0

## Emitted every frame while a run is active so the HUD can refresh.
signal hud_changed
## Emitted when a month ends; `choices` holds up to three skill dictionaries.
signal level_up(choices: Array)
## Emitted when the nut dies; `stats` describes the finished run.
signal run_over(stats: Dictionary)
## Emitted when an in-run achievement reaches its target.
signal achievement_completed(entry: Dictionary)
## Emitted when a month with odd weather begins (see `Mutators`).
signal mutator_started(mutator: Dictionary)

@onready var background: Node2D = $Background
@onready var ground: Node2D = $Ground
@onready var ground_decor: Node2D = $GroundDecor
@onready var elements_root: Node2D = $Elements
@onready var fountains: Node2D = $Fountains
@onready var player: Node2D = $Player
@onready var particles: Node2D = $Particles
@onready var weather: Node2D = $Weather
@onready var floating_text: Node2D = $FloatingText
@onready var flash_rect: ColorRect = $Flash/ColorRect

var running := false

# --- Run state ---
var score := 0.0
var month_counter := 1
var time_in_month := 0.0
var season := "spring"
var current_event := ""
var incoming_event := ""
var wind_direction := 0
var rocks_destroyed := 0
var character_id := Characters.DEFAULT_ID
var acquired_skills: Array = []
## The odd weather of this month (see `Mutators`), or an empty string.
var current_mutator := ""
## The UTC date of a Daily Challenge run, or an empty string.
var daily_date := ""

# --- Combo ---
## Drops caught, stomps, slams and pounds in a row without taking damage.
var combo := 0
var best_combo := 0
var stomps := 0

# --- Ability (see `Abilities`) ---
var ability: Dictionary = Abilities.LIST[0]
## Charges ready to use (two with Overcharge), seconds until the next charge
## is back, and seconds the ability still lasts.
var ability_charges := 1
var ability_max_charges := 1
var ability_cooldown := 0.0
var ability_time := 0.0
## Share of the recharge time left after Quick Wits, and stacks of Ability Boost.
var ability_recharge := 1.0
var ability_power := 0

# --- One-off skills (see `Skills`) ---
var squirrel_bane := false
var lightning_sense := false
var rock_crusher := false
var boulder_season := false
## Guardian Orb: where the first orb is on its circle (radians), and for each
## orb the seconds until it is back (0 when it is ready).
var orb_angle := 0.0
var orb_recharge: Array[float] = []

# --- Player stats ---
var max_health := Consts.INITIAL_MAX_HEALTH
var max_speed := Consts.MAX_PLAYER_SPEED
var extra_lives := 0
var block_chance := 0.0
## Share of rock and meteor damage the nut ignores (chestnut perk).
var damage_reduction := 0.0
## Shell HP, top speed and water healing of this run, see `NutStats`.
var stats := NutStats.new()
var drops_collected := 0
var revives := 0
var water_spawn_interval := Consts.INITIAL_WATER_SPAWN_INTERVAL
var photosynthesis_level := 0
var golden_touch_chance := 0.0

var achievements := Achievements.new()
## Every random number that changes how a run plays out comes from here.
## Purely visual randomness (particles, rock shapes, tints) uses the global
## generator, so a busy frame can never shift the run.
var rng := RandomNumberGenerator.new()
## The other streams of the run (see `Seeds`): water and snow, lucky blocks
## and golden touches, and the run's plan (wind, skill offers).
var _drop_rng := RandomNumberGenerator.new()
var _luck_rng := RandomNumberGenerator.new()
var _plan_rng := RandomNumberGenerator.new()
## Squirrels and aimed lightning, drawn anew each month from the run seed.
var _month_rng := RandomNumberGenerator.new()
var _run_seed := 0

var _game_width := Consts.GAME_WIDTH
var _rock_timer := 0.0
var _water_timer := 0.0
var _slow_timer := 0.0
var _stand_still_timer := 0.0
var _heal_accumulator := 0.0
var _fire_damage_accumulator := 0.0
var _shake_timer := 0.0
var _shake_strength := 0.0
var _flash := 0.0
var _jump_buffer := 0.0
var _swipe_jump_pending := false
## Active touches in press order: index -> side (-1 left, 1 right).
var _touch_sides: Dictionary = {}
var _touch_origins: Dictionary = {}
## The kind of controller that sent the last input, see [method input_kind].
var _input_device := ""
## Simulation steps the nut was steered with each kind of controller.
var _input_steps: Dictionary = {}
## The widest field of this run, in case the window was resized while playing.
var _widest_field := Consts.GAME_WIDTH
var _ability_pending := false
var _swipe_ability_pending := false
## Last direction the nut walked, for the Dash.
var _facing := 1.0
var _pound_diving := false
var _squirrel: Node2D
var _squirrel_timer := 0.0
var _fog: ColorRect
## Holds one `orb.gd` node per Guardian Orb.
var _orb_root: Node2D
## The nut's centre before the last simulation step, for the fog.
var _nut_before := Vector2.ZERO
## Aimed lightning: "" (waiting), "track" or "lock".
var _hunter_phase := ""
var _hunter_x := 0.0
var _hunter_time := 0.0
var _hunter_timer := 0.0


func _ready() -> void:
	achievements.completed.connect(_on_achievement_completed)
	set_process(true)
	_squirrel = SquirrelScript.new()
	_squirrel.name = "Squirrel"
	add_child(_squirrel)
	move_child(_squirrel, elements_root.get_index() + 1)
	_fog = FogScript.new()
	_fog.name = "Fog"
	add_child(_fog)
	move_child(_fog, weather.get_index() + 1)
	_orb_root = Node2D.new()
	_orb_root.name = "Orbs"
	add_child(_orb_root)
	# Over the grass, which hides the nut's feet but should not hide an orb.
	move_child(_orb_root, ground_decor.get_index() + 1)
	_refresh_width()
	set_world_visible(false)


## Shows or hides everything except the animated background, so the menus can
## use the seasonal backdrop without a stray nut standing around.
func set_world_visible(value: bool) -> void:
	for node in [fountains, elements_root, player, particles, weather, floating_text, _squirrel]:
		node.visible = value
	if not value:
		_fog.clear()


## Returns the menu backdrop to a calm spring day.
func reset_background() -> void:
	_sync_scenery("spring", "", 0, 0.0)
	background.clear_storm_clouds()
	flash_rect.color = Color(1, 1, 1, 0)
	position = Vector2.ZERO
	reset_physics_interpolation()


## Notes the kind of controller in use (for the run stats) before the UI can
## consume the event.
func _input(event: InputEvent) -> void:
	var kind := input_kind(event)
	if not kind.is_empty():
		_input_device = kind


## "keyboard", "gamepad" or "touch" for an event a player steers with, or an
## empty string. Small stick movements (drift) do not count.
static func input_kind(event: InputEvent) -> String:
	if event is InputEventKey and event.pressed:
		return "keyboard"
	if event is InputEventJoypadButton and event.pressed:
		return "gamepad"
	if event is InputEventJoypadMotion and absf(event.axis_value) >= 0.5:
		return "gamepad"
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return "touch"
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if not running:
		return
	if event.is_action_pressed("jump"):
		_jump_buffer = JUMP_BUFFER_TIME
	elif event.is_action_pressed("ability"):
		_ability_pending = true
	elif event is InputEventScreenTouch:
		_handle_touch(event)
	elif event is InputEventScreenDrag:
		_handle_drag(event)


## Touch controls: hold a screen half to walk that way, swipe up to jump and
## swipe down for the ability. A swipe up made in mid-air is kept until the
## nut lands.
func _handle_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		_touch_sides.erase(event.index)
		_touch_sides[event.index] = -1 if event.position.x < _visible_width() * 0.5 else 1
		_touch_origins[event.index] = event.position.y
	else:
		_touch_sides.erase(event.index)
		_touch_origins.erase(event.index)


func _handle_drag(event: InputEventScreenDrag) -> void:
	if not _touch_origins.has(event.index):
		return
	var swipe: float = _touch_origins[event.index] - event.position.y
	if swipe > Consts.JUMP_SWIPE_THRESHOLD:
		_swipe_jump_pending = true
		_touch_origins.erase(event.index)
	elif swipe < -Consts.JUMP_SWIPE_THRESHOLD:
		_swipe_ability_pending = true
		_touch_origins.erase(event.index)


## The most recent finger wins, so sliding a thumb over to the other half of
## the screen while still holding the first one turns the nut around at once.
func _touch_direction() -> int:
	if _touch_sides.is_empty():
		return 0
	return _touch_sides.values().back()


func _visible_width() -> float:
	return get_viewport_rect().size.x


func agility_stacks() -> int:
	var stacks := 0
	for skill in acquired_skills:
		if skill["id"] == "increasedAgility":
			stacks += 1
	return stacks


## Resets every system and begins a fresh run with `id` as the chosen character.
## A `run_seed` of 0 or more replays the same random run (tests and the Daily
## Challenge use it); `daily` is the date of a Daily Challenge.
func start_run(id: String, run_seed := -1, daily := "") -> void:
	character_id = id
	daily_date = daily
	if run_seed >= 0:
		_run_seed = run_seed
	else:
		rng.randomize()
		_run_seed = Seeds.positive(Seeds.mix(rng.seed, Time.get_ticks_usec()))
	rng.seed = Seeds.stream(_run_seed, Seeds.Stream.HAZARDS)
	_drop_rng.seed = Seeds.stream(_run_seed, Seeds.Stream.DROPS)
	_luck_rng.seed = Seeds.stream(_run_seed, Seeds.Stream.LUCK)
	_plan_rng.seed = Seeds.stream(_run_seed, Seeds.Stream.PLAN)
	var character := Characters.get_by_id(id)

	score = 0.0
	month_counter = 1
	time_in_month = 0.0
	season = "spring"
	current_event = ""
	incoming_event = ""
	wind_direction = 0
	rocks_destroyed = 0
	acquired_skills = []
	current_mutator = ""
	combo = 0
	best_combo = 0
	stomps = 0
	ability = Abilities.for_character(id)
	ability_charges = 1
	ability_max_charges = 1
	ability_cooldown = 0.0
	ability_time = 0.0
	ability_recharge = 1.0
	ability_power = 0
	squirrel_bane = false
	lightning_sense = false
	rock_crusher = false
	boulder_season = false
	orb_angle = 0.0
	orb_recharge.clear()

	stats = NutStats.new(character)
	max_health = stats.value("health")
	max_speed = stats.value("speed")
	extra_lives = int(Characters.perk(character, "extra_lives"))
	block_chance = Characters.perk(character, "block_chance")
	damage_reduction = Characters.perk(character, "damage_reduction")
	drops_collected = 0
	revives = 0
	water_spawn_interval = Consts.INITIAL_WATER_SPAWN_INTERVAL
	photosynthesis_level = 0
	golden_touch_chance = Characters.perk(character, "golden_touch_chance")

	achievements.reset()

	_rock_timer = 0.0
	_water_timer = 0.0
	_slow_timer = 0.0
	_stand_still_timer = 0.0
	_heal_accumulator = 0.0
	_fire_damage_accumulator = 0.0
	_shake_timer = 0.0
	_shake_strength = 0.0
	_flash = 0.0
	_clear_input()
	_input_device = ""
	_input_steps = {}
	_facing = 1.0
	_pound_diving = false
	_reset_hunter()
	position = Vector2.ZERO

	_refresh_width()
	_widest_field = _game_width
	_clear_elements()
	particles.clear()
	floating_text.clear()
	weather.clear()
	weather.warning_bonus = 0.0
	fountains.clear()
	_fog.clear()
	_squirrel.vanish()
	_begin_month_plan()
	_sync_scenery(season, current_event, 0, 0.0)
	background.regenerate(_game_width)
	player.reset(id, _game_width * 0.5, max_health, max_health)
	_sync_orbs()
	_nut_before = player.center()
	# Start in place instead of sliding over from wherever the last run ended.
	reset_physics_interpolation()
	player.reset_physics_interpolation()

	running = true
	hud_changed.emit()


## Applies the chosen skill and starts the next month.
func apply_skill(skill: Dictionary) -> void:
	acquired_skills.append(skill)
	match skill["id"]:
		"shellFortification":
			# Raises the cap only; the shell is not refilled.
			stats.add_bonus("health", Skills.FORTIFICATION_BONUS)
			max_health = stats.value("health")
			player.max_health = max_health
		"increasedAgility":
			stats.add_bonus("speed", Skills.AGILITY_BONUS)
			max_speed = stats.value("speed")
		"waterAffinity":
			stats.add_bonus("heal", Skills.WATER_AFFINITY_BONUS)
		"soothingRains":
			water_spawn_interval *= 0.9
		"extraLife":
			extra_lives += 1
		"blockChance":
			block_chance = minf(block_chance + 0.1, Skills.MAX_BLOCK_CHANCE)
		"photosynthesis":
			photosynthesis_level += 1
		"goldenTouch":
			golden_touch_chance += Consts.GOLDEN_TOUCH_CHANCE_INCREASE
		"quickWits":
			ability_recharge = maxf(Skills.MIN_RECHARGE, ability_recharge - Skills.QUICK_WITS_BONUS)
			ability_cooldown = minf(ability_cooldown, recharge_time())
		"overcharge":
			ability_max_charges = 2
		"squirrelBane":
			squirrel_bane = true
		"lightningSense":
			lightning_sense = true
			weather.warning_bonus = LIGHTNING_SENSE_BONUS
		"abilityBoost":
			ability_power = mini(ability_power + 1, Abilities.MAX_BOOST)
		"giantShell":
			stats.add_bonus("health", Skills.GIANT_HEALTH)
			stats.add_bonus("speed", Skills.GIANT_SPEED)
			max_health = stats.value("health")
			max_speed = stats.value("speed")
			player.max_health = max_health
			player.set_size_scale(Skills.GIANT_SIZE)
		"tinySeed":
			stats.add_bonus("health", Skills.TINY_HEALTH)
			max_health = maxf(1.0, stats.value("health"))
			player.max_health = max_health
			player.health = minf(player.health, max_health)
			player.set_size_scale(Skills.TINY_SIZE)
		"rockCrusher":
			rock_crusher = true
		"boulderSeason":
			boulder_season = true
		"guardianOrb":
			if orb_recharge.size() < Skills.MAX_ORBS:
				orb_recharge.append(0.0)
			_sync_orbs()

	month_counter += 1
	time_in_month = 0.0
	season = Consts.season_for_month(month_counter)
	_sync_scenery(season, current_event, wind_direction, time_in_month)
	_start_event_if_due()
	_begin_month_plan()
	resume()
	if current_mutator != "":
		mutator_started.emit(Mutators.get_by_id(current_mutator))


## Sets up the month's odd weather, squirrels and aimed lightning, all of which
## follow from the run seed and the month alone.
func _begin_month_plan() -> void:
	current_mutator = Mutators.for_month(_run_seed, month_counter)
	_fog.fade(current_mutator == "fog")
	_month_rng = Seeds.generator(_run_seed, 3000 + month_counter)
	_squirrel_timer = _month_rng.randf_range(SQUIRREL_FIRST_DELAY.x, SQUIRREL_FIRST_DELAY.y)
	_reset_hunter()


## The event and odd weather of the next month, for the skill screen:
## `{icon, name, text, color}`, or an empty dictionary for a plain month.
func forecast() -> Dictionary:
	var next := month_counter + 1
	var event := _event_for_month(next)
	if event != "":
		return {"icon": "event_%s" % event, "name": _event_display_name(event),
			"text": "%s ahead" % _event_display_name(event), "color": Color8(252, 165, 165)}
	var mutator := Mutators.get_by_id(Mutators.for_month(_run_seed, next))
	if mutator.is_empty():
		return {}
	return {"icon": mutator["icon"], "name": mutator["name"],
		"text": "Weather report: %s" % mutator["name"], "color": mutator["color"]}


## Continues a run that was halted for a skill choice or the pause menu.
func resume() -> void:
	_clear_input()
	running = true
	hud_changed.emit()


func _clear_input() -> void:
	_jump_buffer = 0.0
	_swipe_jump_pending = false
	_ability_pending = false
	_swipe_ability_pending = false
	_touch_sides.clear()
	_touch_origins.clear()


func stop() -> void:
	running = false
	_clear_input()


## Ends the current run on purpose; the score is still recorded.
func give_up() -> void:
	if month_counter >= 1:
		_finish_run()


## Event announced by the "INCOMING" warning, or an empty string.
func upcoming_event() -> String:
	if incoming_event == "":
		return ""
	return _event_for_month(month_counter + 1)


## Purely visual animation at the display's frame rate. Nothing here changes
## how a run plays out.
func _process(delta: float) -> void:
	var frame := minf(delta, 0.1)
	# Keep the menu backdrop alive even while no run is in progress.
	background.update_clouds(frame)
	particles.set_frozen(not running)
	if not running:
		_refresh_width()
		return
	particles.update(frame)
	floating_text.update(frame)
	# Between two simulation steps, like the nut itself.
	var nut := _nut_before.lerp(player.center(), Engine.get_physics_interpolation_fraction())
	_fog.follow(nut, Vector2(_game_width, get_viewport_rect().size.y), frame)


## One simulation step of 1/60 s (`physics/common/physics_ticks_per_second`).
func _physics_process(delta: float) -> void:
	if not running:
		return
	_refresh_width()

	time_in_month += delta
	if time_in_month >= Consts.MONTH_DURATION:
		time_in_month = Consts.MONTH_DURATION
		_begin_level_up()
		return

	score += delta
	_slow_timer = maxf(0.0, _slow_timer - delta)
	player.frozen = _slow_timer > 0.0
	# Slow Motion slows down everything but the nut and the calendar.
	var world := delta
	if ability["id"] == "slow" and ability_time > 0.0:
		world *= Abilities.SLOW_FACTOR

	_update_incoming_event()
	_update_ability(delta)
	_nut_before = player.center()
	_update_player(delta)
	if not running:
		return
	_update_orbs(delta)
	_update_squirrel(world)
	if not running:
		return
	_update_weather(world)
	if not running:
		return
	_spawn_elements(world)
	_update_elements(world)
	_update_fountains(delta)
	_update_effects(delta)

	_sync_scenery(season, current_event, wind_direction, time_in_month)
	hud_changed.emit()


# --- Player ------------------------------------------------------------------


func _update_player(delta: float) -> void:
	var wind := 0.0
	if current_event == "storm":
		wind = Consts.WIND_FORCE * wind_direction

	var touch_direction := _touch_direction()
	var grounded_before: bool = player.is_on_ground()
	var wants_jump := _jump_buffer > 0.0 or _swipe_jump_pending or Input.is_action_pressed("jump")
	var left := Input.is_action_pressed("move_left") or touch_direction < 0
	var right := Input.is_action_pressed("move_right") or touch_direction > 0
	if (left or right or wants_jump) and not _input_device.is_empty():
		_input_steps[_input_device] = int(_input_steps.get(_input_device, 0)) + 1
	if left != right:
		_facing = -1.0 if left else 1.0
	if player.curled:
		# A Spike Ball stays put.
		left = false
		right = false
		wants_jump = false
	var effects: Array = player.update_physics(
		delta,
		left,
		right,
		wants_jump,
		max_speed,
		_slow_timer > 0.0,
		agility_stacks(),
		current_event == "blizzard",
		wind,
		_game_width,
		Mutators.LOW_GRAVITY_SCALE if current_mutator == "lowGravity" else 1.0
	)
	if wants_jump and grounded_before:
		_jump_buffer = 0.0
		_swipe_jump_pending = false
	else:
		_jump_buffer = maxf(0.0, _jump_buffer - delta)

	for effect in effects:
		match effect["type"]:
			"dust":
				particles.spawn_dust(effect["position"], effect["count"], effect["intensity"])
			"landed":
				if _pound_diving:
					_ground_pound()
				_try_seismic_slam()

	_update_photosynthesis(delta)


func _update_photosynthesis(delta: float) -> void:
	var idle: bool = (
		photosynthesis_level > 0
		and absf(player.velocity.x) < 1.0
		and player.is_on_ground()
		and player.health < max_health
	)
	if not idle:
		_stand_still_timer = 0.0
		return
	_stand_still_timer += delta
	if _stand_still_timer < 1.0:
		return
	_stand_still_timer -= 1.0
	var amount := snappedf(max_health * Skills.PHOTOSYNTHESIS_RATE * photosynthesis_level, 0.1)
	var recovered: bool = player.heal(amount)
	Sfx.play_photosynthesis()
	floating_text.add("+%s" % _format_number(amount), _player_label_anchor(), Color8(16, 185, 129), 0.8)
	if recovered:
		achievements.add_progress("shellEvader")


## Scores a rock or meteor that breaks on the shell or on a Guardian Orb:
## its size in points, doubled by Rock Crusher, ten times on a golden touch.
func _break_rock(element: Node2D) -> void:
	var center: Vector2 = element.hitbox().get_center()
	var points: int = maxi(1, int(round(element.size / 10.0)))
	if rock_crusher:
		points *= Skills.CRUSHER_FACTOR
	var lucky := golden_touch_chance > 0.0 and _luck_rng.randf() < golden_touch_chance
	var golden := lucky or current_mutator == "goldRain"
	if golden:
		points *= 10
		Sfx.play_golden_touch()
	rocks_destroyed += 1
	_award(points, center, golden)
	particles.spawn_rock_burst(center, element.tint, golden)
	achievements.add_progress("rockBreaker")
	if element.kind == ElementScript.Kind.METEOR:
		Sfx.play_meteor_impact()
	else:
		Sfx.play_impact(element.size)


# --- Guardian Orb ------------------------------------------------------------


## Where the orbs are now, evenly spaced on a circle around the nut. Below
## the nut they roll along the ground instead of sinking into it.
func orb_positions() -> Array[Vector2]:
	var points: Array[Vector2] = []
	var center: Vector2 = player.center()
	var size: Vector2 = player.shelled_size()
	var reach := maxf(size.x, size.y) * 0.5 + ORB_GAP
	for i in orb_recharge.size():
		var point := center + Vector2.from_angle(orb_angle + TAU * i / orb_recharge.size()) * reach
		point.y = minf(point.y, Consts.GROUND_Y - ORB_SIZE)
		points.append(point)
	return points


## Turns the orbs, lets each ready orb smash the first rock it touches (not
## meteors), and recharges the ones that did.
func _update_orbs(delta: float) -> void:
	if orb_recharge.is_empty():
		return
	orb_angle = fposmod(orb_angle + TAU / ORB_PERIOD * delta, TAU)
	var points := orb_positions()
	for i in points.size():
		orb_recharge[i] = maxf(0.0, orb_recharge[i] - delta)
		if orb_recharge[i] <= 0.0:
			for element in elements_root.get_children():
				if element.is_queued_for_deletion() or element.kind != ElementScript.Kind.ROCK:
					continue
				if _circle_meets_rect(points[i], ORB_SIZE, element.hitbox()):
					_break_rock(element)
					element.queue_free()
					orb_recharge[i] = Skills.ORB_RECHARGE
					break
		var node: Node2D = _orb_root.get_child(i)
		node.position = points[i]
		node.ready_share = 1.0 - orb_recharge[i] / Skills.ORB_RECHARGE


static func _circle_meets_rect(center: Vector2, radius: float, rect: Rect2) -> bool:
	var nearest := Vector2(clampf(center.x, rect.position.x, rect.end.x), clampf(center.y, rect.position.y, rect.end.y))
	return center.distance_squared_to(nearest) <= radius * radius


## One orb node per Guardian Orb, placed without sliding in from elsewhere.
func _sync_orbs() -> void:
	while _orb_root.get_child_count() > orb_recharge.size():
		var extra := _orb_root.get_child(_orb_root.get_child_count() - 1)
		_orb_root.remove_child(extra)
		extra.queue_free()
	while _orb_root.get_child_count() < orb_recharge.size():
		var orb: Node2D = OrbScript.new()
		orb.radius = ORB_SIZE
		_orb_root.add_child(orb)
	var points := orb_positions()
	for i in points.size():
		var node: Node2D = _orb_root.get_child(i)
		node.position = points[i]
		node.ready_share = 1.0 - orb_recharge[i] / Skills.ORB_RECHARGE
		node.reset_physics_interpolation()


## Smashes every rock above the 800 px around the nut. On the classic 800 px
## field that is the whole screen; a wider screen does not reach further.
func _try_seismic_slam() -> void:
	if not player.seismic_slam_ready:
		return
	player.seismic_slam_ready = false
	Sfx.play_seismic_slam()
	_shake_timer = 3.0
	_shake_strength = 5.0
	if _smash_rocks(slam_window(player.center().x, _game_width)) > 0:
		_add_combo()


## The Ground Pound ability: a small slam of [constant Abilities.POUND_REACH] px.
func _ground_pound() -> void:
	_pound_diving = false
	Sfx.play_pound()
	if _shake_timer < 0.6:
		_shake_timer = 0.6
		_shake_strength = 3.0
	particles.spawn_dust(Vector2(player.center().x, Consts.GROUND_Y), 14, 90.0)
	var reach := Abilities.POUND_REACH * Abilities.boost(ability_power)
	if _smash_rocks(slam_window(player.center().x, _game_width, reach)) > 0:
		_add_combo()


## Smashes every rock (not meteors) above the stretch `window.x` to
## `window.y`, for [constant SLAM_POINTS] each. Returns how many it smashed.
func _smash_rocks(window: Vector2) -> int:
	particles.spawn_quake_wave(Vector2(player.center().x, Consts.GROUND_Y), window.x, window.y)
	var destroyed := 0
	for element in elements_root.get_children():
		if element.is_queued_for_deletion() or element.kind != ElementScript.Kind.ROCK:
			continue
		var center: Vector2 = element.hitbox().get_center()
		if center.x < window.x or center.x > window.y:
			continue
		destroyed += 1
		_award(SLAM_POINTS, center)
		particles.spawn_rock_burst(center, element.tint)
		element.queue_free()
	rocks_destroyed += destroyed
	return destroyed


## The stretch (`x` to `y`) a slam at `center_x` clears: `reach` wide
## ([constant SLAM_REACH] for a Seismic Slam), centred on the nut and pushed
## back inside the field at a wall.
static func slam_window(center_x: float, width: float, reach := SLAM_REACH) -> Vector2:
	reach = minf(reach, width)
	var left := clampf(center_x - reach * 0.5, 0.0, width - reach)
	return Vector2(left, left + reach)


# --- Combo -------------------------------------------------------------------


## The points multiplier for a combo of `count`: x1, then one more at every
## step of [constant COMBO_STEPS].
static func combo_multiplier(count: int) -> int:
	var multiplier := 1
	for step in COMBO_STEPS:
		if count >= step:
			multiplier += 1
	return multiplier


## Adds `points` times the combo multiplier to the score and shows them at
## `at`. Returns the points added.
func _award(points: int, at: Vector2, golden := false) -> int:
	var total := points * combo_multiplier(combo)
	score += total
	floating_text.add_score(total, at, golden)
	return total


func _add_combo() -> void:
	var before := combo_multiplier(combo)
	combo += 1
	best_combo = maxi(best_combo, combo)
	var after := combo_multiplier(combo)
	if after > before:
		Sfx.play_combo()
		floating_text.add("COMBO x%d!" % after, _player_label_anchor() - Vector2(0, 22), Color8(250, 204, 21), 1.2, 24)


## Damage ends the combo.
func _break_combo() -> void:
	if combo >= COMBO_STEPS[0]:
		floating_text.add("combo lost", _player_label_anchor() - Vector2(0, 22), Color8(252, 165, 165), 0.9, 15)
	combo = 0


# --- Ability -----------------------------------------------------------------


## Recharges the ability one charge at a time and uses it when Down was
## pressed.
func _update_ability(delta: float) -> void:
	if ability_charges < ability_max_charges:
		ability_cooldown = maxf(0.0, ability_cooldown - delta)
		if ability_cooldown <= 0.0:
			ability_charges += 1
			if ability_charges < ability_max_charges:
				ability_cooldown = recharge_time()
	if ability_time > 0.0:
		ability_time = maxf(0.0, ability_time - delta)
		if ability_time <= 0.0:
			_end_ability()
	var pressed := _ability_pending or _swipe_ability_pending
	_ability_pending = false
	_swipe_ability_pending = false
	if pressed and ability_ready() and _use_ability():
		ability_charges -= 1
		if ability_cooldown <= 0.0:
			ability_cooldown = recharge_time()
		ability_time = ability_duration()


## Whether Down would use the ability now: a charge is ready and the last use
## is over.
func ability_ready() -> bool:
	return ability_charges > 0 and ability_time <= 0.0


## Seconds one charge takes to come back, after Quick Wits.
func recharge_time() -> float:
	return float(ability["cooldown"]) * ability_recharge


## How long the ability lasts, after Ability Boost.
func ability_duration() -> float:
	return float(ability["duration"]) * Abilities.boost(ability_power)


## The ability and the skills that change it, for the skill cards.
func ability_state() -> Dictionary:
	return {"ability": ability, "recharge": ability_recharge, "power": ability_power, "orbs": orb_recharge.size()}


## Carries out the nut's ability. Returns false if it would do nothing right
## now (a second jump on the ground, a drink with a full shell), so the press
## is not wasted.
func _use_ability() -> bool:
	match ability["id"]:
		"dash":
			player.velocity.x = _facing * Abilities.DASH_SPEED
			player.dash_time = ability_duration()
			Sfx.play_dash()
			for i in 3:
				particles.spawn_streak(player.center() + Vector2(0, (i - 1) * 10.0),
					Vector2(-_facing * 300.0, 0.0), 2.0, Color(1, 1, 1, 0.6), 0.3)
		"curl":
			player.curled = true
			Sfx.play_block()
		"pound":
			if player.is_on_ground():
				_ground_pound()
			else:
				_pound_diving = true
				player.velocity.y = maxf(player.velocity.y, Abilities.POUND_DIVE_SPEED)
				player.velocity.x = 0.0
		"magnet":
			Sfx.play_water_collect()
		"doubleJump":
			if player.is_on_ground():
				return false
			# Ability Boost makes it this much higher: height grows with speed².
			player.velocity.y = -Abilities.DOUBLE_JUMP_STRENGTH * sqrt(Abilities.boost(ability_power))
			Sfx.play_jump()
			particles.spawn_dust(Vector2(player.center().x, player.hitbox().end.y), 8, 50.0)
		"slow":
			Sfx.play_slow_motion()
		"cap":
			player.cap_shield = true
			Sfx.play_block()
		"milk":
			if player.health >= max_health:
				return false
			var amount := snappedf(max_health * Abilities.MILK_HEAL * Abilities.boost(ability_power), 0.1)
			Sfx.play_water_collect()
			particles.spawn_water_splash(player.center())
			floating_text.add("+%s" % _format_number(amount), _player_label_anchor(), Color8(240, 249, 255))
			if player.heal(amount):
				achievements.add_progress("shellEvader")
	return true


func _end_ability() -> void:
	match ability["id"]:
		"curl":
			player.curled = false
		"cap":
			player.cap_shield = false


## Whether the ability is lasting right now (Spike Ball, Water Magnet, ...).
func ability_active() -> bool:
	return ability_time > 0.0


## The Cap Shield takes one hit. Returns true if it did.
func _use_cap_shield() -> bool:
	if not player.cap_shield:
		return false
	player.cap_shield = false
	ability_time = 0.0
	Sfx.play_block()
	floating_text.add("BLOCK!", _player_label_anchor(), Color8(96, 165, 250))
	return true


# --- Squirrels ---------------------------------------------------------------


## Sends a squirrel now and then and settles what happens when it meets the nut.
func _update_squirrel(delta: float) -> void:
	var allowed := month_counter >= SQUIRREL_FIRST_MONTH and current_event == ""
	if not _squirrel.is_active() and allowed:
		_squirrel_timer -= delta
		if _squirrel_timer <= 0.0:
			_spawn_squirrel()
	var center: Vector2 = player.center()
	if _squirrel.update(delta, center.x, _game_width) == "out":
		Sfx.play_squirrel()
	if not _squirrel.can_touch():
		return
	var nut: Rect2 = player.hitbox()
	var body: Rect2 = _squirrel.hitbox()
	if not nut.intersects(body):
		return
	var away := 1.0 if _squirrel.x >= center.x else -1.0
	var landed_on: bool = player.velocity.y > 0.0 and nut.end.y <= body.position.y + STOMP_TOLERANCE
	if landed_on or player.curled:
		stomps += 1
		Sfx.play_stomp()
		_award(STOMP_POINTS * (2 if squirrel_bane else 1), body.get_center() - Vector2(0, 20))
		_add_combo()
		if landed_on:
			player.velocity.y = -STOMP_BOUNCE
		_squirrel.flee(away, true)
		return
	_squirrel.flee(away, false)
	floating_text.add("BITE!", _player_label_anchor() - Vector2(0, 20), Color8(251, 146, 60))
	_take_hit(maxf(1.0, roundf(BITE_DAMAGE * (1.0 + (month_counter - 1) * 0.1))), true)


## Out of a burrow [constant SQUIRREL_DISTANCE] px to one side of the nut (the
## other side if there is no room), so it is the same chase on every screen.
func _spawn_squirrel() -> void:
	var interval := SQUIRREL_AUTUMN_INTERVAL if season == "autumn" else SQUIRREL_INTERVAL
	_squirrel_timer = _month_rng.randf_range(interval.x, interval.y)
	var center: float = player.center().x
	var side := -1.0 if _month_rng.randf() < 0.5 else 1.0
	var margin: float = SquirrelScript.BODY.x
	var x := center + side * SQUIRREL_DISTANCE
	if x < margin or x > _game_width - margin:
		x = center - side * SQUIRREL_DISTANCE
	if x < margin or x > _game_width - margin:
		# A narrow field: as far away as it gets.
		x = margin if center > _game_width * 0.5 else _game_width - margin
	_squirrel.emerge(x, month_counter, SQUIRREL_BANE_SPEED if squirrel_bane else 1.0)


# --- Elements ----------------------------------------------------------------


## Spawns per second on a field `width` px wide: `rocks` (meteors during a
## meteor shower, hailstones in a month of Hail) and `drops` (water or snow).
##
## The pacing is defined for the classic 800 px field, caps included, and then
## multiplied by the number of 800 px stretches, so every stretch of a wide
## screen is exactly as busy as the classic window. `rock_factor` thins the
## rocks out (Boulder Season).
static func spawn_rates(month: int, event: String, width: float, water_interval: float, mutator := "",
		rock_factor := 1.0) -> Dictionary:
	var rock_interval := maxf(
		Consts.ELEMENT_SPAWN_INTERVAL * pow(0.92, month - 1), Consts.MIN_ELEMENT_SPAWN_INTERVAL
	)
	match event:
		"earthquake":
			rock_interval /= 1.5
		"thunderstorm":
			rock_interval *= 2.0
		"meteorShower":
			rock_interval = maxf(rock_interval * 0.6, 0.1)
	var drop_interval := water_interval
	if event == "thunderstorm":
		drop_interval /= 3.0
	var stretches := width / Consts.GAME_WIDTH
	var rocks := stretches / rock_interval
	if mutator == "hail":
		rocks *= Mutators.HAIL_RATE
	rocks *= rock_factor
	return {"rocks": rocks, "drops": stretches / drop_interval}


## The timers count spawns, not seconds, and keep the remainder, so the rates
## stay exact whatever the width (and after a resize).
func _spawn_elements(delta: float) -> void:
	var rates := spawn_rates(month_counter, current_event, _game_width, water_spawn_interval, current_mutator,
		Skills.BOULDER_RATE if boulder_season else 1.0)
	_rock_timer += delta * rates["rocks"]
	while _rock_timer >= 1.0:
		_rock_timer -= 1.0
		_spawn_hazard()
	_water_timer += delta * rates["drops"]
	while _water_timer >= 1.0:
		_water_timer -= 1.0
		_spawn_drop()

	if season == "autumn" and randf() < delta * 10.0:
		particles.spawn_autumn_leaf(_game_width)


func _spawn_hazard() -> void:
	var kind: int = ElementScript.Kind.ROCK
	var speed_multiplier := 1.0
	var size := rng.randf_range(Consts.MIN_ELEMENT_SIZE, Consts.MAX_ELEMENT_SIZE)
	if current_event == "meteorShower":
		kind = ElementScript.Kind.METEOR
		speed_multiplier = 1.5
	elif current_event == "earthquake":
		size = rng.randf_range(Consts.MIN_ELEMENT_SIZE, 25.0)
	elif current_mutator == "hail":
		size = rng.randf_range(Mutators.HAIL_MIN_SIZE, Mutators.HAIL_MAX_SIZE)
		speed_multiplier = Mutators.HAIL_SPEED
	if current_mutator == "lowGravity":
		speed_multiplier *= Mutators.LOW_GRAVITY_FALL
	if boulder_season:
		size *= Skills.BOULDER_SIZE

	var damage_multiplier := 1.0 + (month_counter - 1) * 0.1
	var base_damage: int = int(round(size / 10.0))
	if kind == ElementScript.Kind.METEOR:
		base_damage *= 2
	var damage: int = maxi(1, int(round(base_damage * damage_multiplier)))

	var difficulty := 1.0 + sqrt(maxf(0.0, month_counter - 1.0)) * 0.15
	var speed := (
		rng.randf_range(Consts.MIN_ELEMENT_SPEED, Consts.MAX_ELEMENT_SPEED)
		* difficulty
		* speed_multiplier
	)

	_add_element(rng, kind, size, speed, damage, _hazard_color(damage_multiplier))


## Rocks darken and redden as their damage multiplier grows; gold rain gilds
## them and hail is icy. The tint is only looks, so it uses the global random
## generator.
func _hazard_color(damage_multiplier: float) -> Color:
	match current_mutator:
		"goldRain":
			return Color8(234 + randi() % 16, 179 + randi() % 30, 8 + randi() % 30)
		"hail":
			return Color8(214 + randi() % 20, 236 + randi() % 14, 250)
	if damage_multiplier <= 1.5:
		match season:
			"summer":
				return Color8(190 + randi() % 20, 170 + randi() % 20, 140 + randi() % 20)
			"winter":
				return Color8(220 + randi() % 20, 225 + randi() % 20, 230 + randi() % 20)
			_:
				return Color8(100 + randi() % 20, 100 + randi() % 20, 100 + randi() % 20)
	var intensity: float = minf(1.0, (damage_multiplier - 1.5) / 2.0)
	var r := int(100 - intensity * 50)
	var g := int(100 - intensity * 80)
	var b := int(100 - intensity * 80)
	if intensity > 0.5:
		r += 40
	return Color8(r, g, b)


func _spawn_drop() -> void:
	var size := Consts.WATER_DROP_SIZE
	var kind: int = ElementScript.Kind.WATER
	match season:
		"summer":
			size *= 0.7
		"autumn":
			size *= 1.3
		"winter":
			kind = ElementScript.Kind.SNOW
	_add_element(_drop_rng, kind, size, Consts.MIN_ELEMENT_SPEED, 0, Color.TRANSPARENT)


## Drops an element at a random place, drawn from `generator`.
func _add_element(generator: RandomNumberGenerator, kind: int, size: float, speed: float, damage: int, tint: Color) -> void:
	var element := ElementScript.new()
	element.position = Vector2(generator.randf() * maxf(1.0, _game_width - size), -size)
	elements_root.add_child(element)
	element.reset_physics_interpolation()
	element.setup(kind, size, fall_speed(speed, size), damage, tint)


## The speeds are balanced for a sky of [constant Consts.BALANCED_SKY] px. Scaled
## to the actual sky, an element of `size` takes exactly as long to land.
static func fall_speed(speed: float, size: float) -> float:
	return speed * (Consts.GROUND_Y + size) / (Consts.BALANCED_SKY + size)


func _update_elements(delta: float) -> void:
	var player_rect: Rect2 = player.hitbox()
	var magnet: bool = ability["id"] == "magnet" and ability_time > 0.0
	var nut_x: float = player.center().x
	var consumed := false
	for element in elements_root.get_children():
		if element.is_queued_for_deletion():
			continue
		element.advance(delta)
		if magnet and not element.is_hazard():
			var center: float = element.position.x + element.size * 0.5
			if absf(center - nut_x) < Abilities.MAGNET_RANGE * Abilities.boost(ability_power):
				element.position.x += move_toward(center, nut_x, Abilities.MAGNET_SPEED * delta) - center
		if not consumed and running and player_rect.intersects(element.hitbox()):
			consumed = true
			_resolve_player_collision(element)
			element.queue_free()
			if not running:
				return
			continue
		if element.ground_contact_y() >= Consts.GROUND_Y:
			_resolve_ground_collision(element)
			element.queue_free()


func _resolve_player_collision(element: Node2D) -> void:
	var center: Vector2 = element.hitbox().get_center()
	if element.is_hazard():
		_break_rock(element)
		if player.curled:
			# It bounces off the spikes.
			return
		var damage := float(element.damage) * (Skills.CRUSHER_FACTOR if rock_crusher else 1)
		_take_hit(damage, element.kind != ElementScript.Kind.METEOR)
		return

	# Water and snow heal, snow additionally freezes the nut for a moment.
	Sfx.play_water_collect()
	particles.spawn_water_splash(center)
	var heal := stats.value("heal")
	match season:
		"summer":
			heal *= 0.5
		"autumn":
			heal *= 1.5
	heal = snappedf(heal, 0.1)
	drops_collected += 1
	_add_combo()
	if element.kind == ElementScript.Kind.SNOW:
		_slow_timer = 2.0
	floating_text.add("+%s" % _format_number(heal), _player_label_anchor(), Color8(34, 197, 94))
	if player.heal(heal):
		achievements.add_progress("shellEvader")
	achievements.add_progress("rainDancer")


func _resolve_ground_collision(element: Node2D) -> void:
	var center := Vector2(
		element.position.x + element.size * 0.5, Consts.GROUND_Y - element.size * 0.5
	)
	if element.kind == ElementScript.Kind.METEOR:
		Sfx.play_meteor_impact()
		weather.add_patch(element.position.x, element.size)
		particles.spawn_rock_burst(center, element.tint)
	elif element.kind == ElementScript.Kind.ROCK:
		Sfx.play_impact(element.size, 0.2)
		particles.spawn_rock_burst(center, element.tint)
	else:
		particles.spawn_water_splash(Vector2(center.x, Consts.GROUND_Y))


func _clear_elements() -> void:
	for element in elements_root.get_children():
		element.queue_free()


# --- Damage and death --------------------------------------------------------


## A rock, meteor or squirrel bite of `damage`. The Cap Shield or a lucky
## block (not against meteors) stops it; the chestnut's husk blunts it.
func _take_hit(damage: float, blockable: bool) -> void:
	if _use_cap_shield():
		return
	if blockable and block_chance > 0.0 and _luck_rng.randf() < block_chance:
		Sfx.play_block()
		floating_text.add("BLOCK!", _player_label_anchor(), Color8(96, 165, 250))
		return
	_damage_player(snappedf(damage * (1.0 - damage_reduction), 0.1), Color8(239, 68, 68))


## Rock and meteor hits. At 0 HP every hit breaks the next shell stage
## (reinforced shell -> half shell -> naked) and a hit on the naked seed is fatal.
func _damage_player(amount: float, color: Color) -> void:
	if amount <= 0.0:
		return
	_break_combo()
	floating_text.add("-%s" % _format_number(amount), _player_label_anchor(), color)
	var remaining: float = maxf(0.0, player.health - amount)
	if remaining > 0.0:
		player.health = remaining
		Sfx.play_damage()
		return

	if _try_extra_life():
		return

	if player.break_shell():
		_finish_run()
	else:
		Sfx.play_shell_crack()


## Lightning hits a third of the maximum shell HP. A lethal strike strips the
## whole shell at once and a strike on the naked seed ends the run outright,
## extra lives or not (web behaviour).
func _strike_player() -> void:
	if _use_cap_shield():
		return
	_break_combo()
	if player.is_naked:
		_finish_run()
		return
	var damage := ceilf(max_health * LIGHTNING_DAMAGE_RATIO)
	floating_text.add("-%s" % _format_number(damage), _player_label_anchor(), Color8(239, 68, 68))
	var remaining: float = player.health - damage
	if remaining > 0.0:
		player.health = remaining
		Sfx.play_damage()
		return
	if _try_extra_life():
		return
	if player.health > 0.0:
		Sfx.play_shell_crack()
	player.strip_shell()


## Burning ground slowly eats the shell but never the seed itself: once the
## shell is gone, fire does nothing more (web behaviour).
func _burn_player(amount: float) -> void:
	if player.health <= 0.0:
		return
	var damage: float = minf(amount, player.health)
	if combo > 0:
		_break_combo()
	_fire_damage_accumulator += damage
	if _fire_damage_accumulator >= 1.0:
		var shown := floorf(_fire_damage_accumulator)
		floating_text.add("-%d" % int(shown), _player_label_anchor(), Color8(249, 115, 22))
		_fire_damage_accumulator -= shown
	var remaining: float = player.health - damage
	if remaining > 0.0:
		player.health = remaining
		return
	if _try_extra_life():
		return
	Sfx.play_shell_crack()
	player.strip_shell()


## Spends a Phoenix Kernel to restore the full shell. Returns false without one.
func _try_extra_life() -> bool:
	if extra_lives <= 0:
		return false
	extra_lives -= 1
	revives += 1
	Sfx.play_resurrect()
	_flash = 0.8
	player.revive()
	particles.spawn_phoenix(player.center())
	return true


func _finish_run() -> void:
	running = false
	_clear_input()
	var months_survived := month_counter - 1
	run_over.emit({
		"score": int(score),
		"year": int(months_survived / 12),
		"month": months_survived % 12,
		"rocks_destroyed": rocks_destroyed,
		"month_reached": month_counter,
		"drops_collected": drops_collected,
		"revives": revives,
		"max_health": max_health,
		"final_speed": max_speed,
		"acquired_skills": acquired_skills.map(func(skill): return skill["id"]),
		"character_id": character_id,
		# A Daily Challenge goes to the board of its day.
		"version": Daily.board_version(daily_date) if daily_date != "" else Consts.GAME_VERSION,
		"achievements": achievements.completed_entries(),
		"input": dominant_input(),
		"field_width": field_width(),
		"best_combo": best_combo,
		"stomps": stomps,
		"daily": daily_date,
	})


## The kind of controller the nut was steered with most this run, or an empty
## string if it never moved.
func dominant_input() -> String:
	var best := ""
	for kind in INPUT_KINDS:
		if int(_input_steps.get(kind, 0)) > int(_input_steps.get(best, 0)):
			best = kind
	return best


## The widest field of this run in pixels, rounded to [constant FIELD_WIDTH_STEP].
func field_width() -> int:
	return int(snappedf(_widest_field, FIELD_WIDTH_STEP))


# --- Weather events ----------------------------------------------------------


func _start_event_if_due() -> void:
	_clear_event_effects()
	if (month_counter - 1) % 3 != 2:
		return
	current_event = _event_for_month(month_counter)
	match current_event:
		"storm":
			wind_direction = -1 if _plan_rng.randf() < 0.5 else 1
			background.add_storm_clouds(10)
			Sfx.play_storm()
		"thunderstorm":
			background.add_storm_clouds(7)
		"earthquake":
			Sfx.play_earthquake()
		"blizzard":
			Sfx.play_blizzard()
	_sync_scenery(season, current_event, wind_direction, time_in_month)


func _clear_event_effects() -> void:
	current_event = ""
	wind_direction = 0
	incoming_event = ""
	_reset_hunter()
	_sync_scenery(season, "", 0, time_in_month)
	background.clear_storm_clouds()
	weather.clear()


## Returns the event that runs during `month`, or an empty string.
func _event_for_month(month: int) -> String:
	if (month - 1) % 3 != 2:
		return ""
	var season_index := int(floor((month - 1) / 3.0)) % 4
	var year := Consts.year_for_month(month)
	if year >= 2 and (year - 2) % 3 == 0 and season_index == 1:
		return "meteorShower"
	match season_index:
		0:
			return "storm"
		1:
			return "thunderstorm"
		2:
			return "earthquake"
		_:
			return "blizzard"


func _update_incoming_event() -> void:
	var warning := ""
	if (month_counter - 1) % 3 == 1 and time_in_month >= Consts.MONTH_DURATION - 6.0:
		var upcoming := _event_for_month(month_counter + 1)
		if upcoming != "":
			warning = "%s INCOMING" % _event_display_name(upcoming).to_upper()
	incoming_event = warning


func _event_display_name(event: String) -> String:
	match event:
		"meteorShower":
			return "Meteor Shower"
		"thunderstorm":
			return "Thunderstorm"
		"storm":
			return "Storm"
		"earthquake":
			return "Earthquake"
		"blizzard":
			return "Blizzard"
	return ""


func event_display_name() -> String:
	return _event_display_name(current_event)


func _update_weather(delta: float) -> void:
	match current_event:
		"thunderstorm":
			if rng.randf() < delta * LIGHTNING_RATE * (_game_width / Consts.GAME_WIDTH):
				weather.add_strike(rng.randf() * maxf(1.0, _game_width - 50.0), 40.0 + rng.randf() * 20.0)
			if randf() < delta * 0.3:
				Sfx.play_thunder()
			_update_hunter(delta)
		"earthquake":
			if randf() < delta * 20.0:
				particles.spawn_dust(
					Vector2(randf() * _game_width, Consts.GROUND_Y), 1, 40.0
				)
		"blizzard":
			if randf() < delta * 20.0:
				particles.spawn_streak(
					Vector2(_game_width + 20.0, randf() * Consts.GAME_HEIGHT),
					Vector2(-800.0 - randf() * 300.0, (randf() - 0.5) * 20.0),
					1.0 + randf(), Color(1, 1, 1, 0.4), 0.8 + randf() * 0.5
				)
		"storm":
			if wind_direction != 0 and randf() < delta * 80.0:
				var from_left := wind_direction > 0
				particles.spawn_streak(
					Vector2(-20.0 if from_left else _game_width + 20.0, randf() * Consts.GROUND_Y),
					Vector2((700.0 + randf() * 400.0) * wind_direction, (randf() - 0.5) * 30.0),
					1.0 + randf() * 2.0, Color(1, 1, 1, 0.6), 0.6 + randf() * 0.6
				)
	particles.set_snowfall(current_event == "blizzard", _game_width)

	var strikes: Array = weather.update(delta)
	var player_rect: Rect2 = player.hitbox()
	for span in strikes:
		_flash = maxf(_flash, LIGHTNING_FLASH)
		if player_rect.position.x < span.y and player_rect.position.x + player_rect.size.x > span.x:
			_strike_player()
			if not running:
				return

	if weather.has_patches() and player.is_on_ground() and weather.is_over_patch(player_rect):
		_burn_player(FIRE_DAMAGE_PER_SECOND * delta)


## Aimed lightning: every few seconds a marker follows the nut for
## [constant HUNTER_TRACK] s, stops for [constant HUNTER_LOCK] s and strikes
## there. Walking away while it has stopped is enough.
func _update_hunter(delta: float) -> void:
	var nut_x: float = player.center().x
	match _hunter_phase:
		"":
			_hunter_timer -= delta
			if _hunter_timer <= 0.0:
				_hunter_phase = "track"
				_hunter_time = 0.0
				_hunter_x = nut_x
		"track":
			_hunter_time += delta
			_hunter_x = move_toward(_hunter_x, nut_x, HUNTER_SPEED * delta)
			if _hunter_time >= HUNTER_TRACK:
				_hunter_phase = "lock"
				_hunter_time = 0.0
		"lock":
			_hunter_time += delta
			if _hunter_time >= hunter_lock():
				weather.add_strike(_hunter_x - HUNTER_WIDTH * 0.5, HUNTER_WIDTH, true)
				_hunter_phase = ""
				_hunter_timer = _month_rng.randf_range(HUNTER_INTERVAL.x, HUNTER_INTERVAL.y)
	var progress := 0.0
	if _hunter_phase == "track":
		progress = _hunter_time / HUNTER_TRACK
	elif _hunter_phase == "lock":
		progress = _hunter_time / hunter_lock()
	weather.set_hunter(_hunter_phase, _hunter_x, HUNTER_WIDTH, progress)


## How long aimed lightning waits after it stopped, longer with Lightning Sense.
func hunter_lock() -> float:
	return HUNTER_LOCK + (LIGHTNING_SENSE_BONUS if lightning_sense else 0.0)


func _reset_hunter() -> void:
	_hunter_phase = ""
	_hunter_time = 0.0
	_hunter_timer = HUNTER_INTERVAL.x * 0.5
	if weather != null:
		weather.set_hunter("", 0.0, 0.0, 0.0)


# --- Rewards and effects -----------------------------------------------------


func _update_fountains(delta: float) -> void:
	var missing: float = maxf(0.0, max_health - player.health)
	var amount: float = fountains.drain(player.hitbox(), delta, missing)
	if amount <= 0.0:
		return
	if player.heal(amount):
		achievements.add_progress("shellEvader")
	_heal_accumulator += amount
	if _heal_accumulator >= 1.0:
		floating_text.add(
			"+%d" % int(_heal_accumulator), _player_label_anchor(), Color8(0, 255, 255)
		)
		_heal_accumulator -= floorf(_heal_accumulator)


func _update_effects(delta: float) -> void:
	var offset := Vector2.ZERO
	if current_event == "earthquake":
		offset += Vector2(randf() - 0.5, randf() - 0.5) * 4.0
	if _shake_timer > 0.0:
		_shake_timer -= delta
		var strength := _shake_strength * clampf(_shake_timer / 3.0, 0.0, 1.0)
		offset += Vector2(randf() - 0.5, randf() - 0.5) * strength * 2.0
	position = offset

	_flash = maxf(0.0, _flash - delta * 4.0)
	if ability["id"] == "slow" and ability_time > 0.0 and _flash < 0.12:
		# Slow Motion tints the world blue.
		flash_rect.color = Color(0.55, 0.7, 1.0, 0.12)
	else:
		flash_rect.color = Color(1, 1, 1, _flash)


func _on_achievement_completed(entry: Dictionary) -> void:
	match entry["id"]:
		"rainDancer":
			# Scaled by the nut's base shell, so it is worth the same to every nut.
			fountains.add(player.center().x, float(entry["target"]) * stats.factor("health"))
		"rockBreaker":
			player.seismic_slam_ready = true
		"shellEvader":
			player.has_reinforced_shell = true
	achievement_completed.emit(entry)


# --- Helpers -----------------------------------------------------------------


func _begin_level_up() -> void:
	running = false
	incoming_event = ""
	_clear_event_effects()
	_squirrel.vanish()
	_fog.fade(false)
	var excluded := Skills.maxed(acquired_skills, block_chance, ability_recharge, ability_power)
	level_up.emit(Skills.roll_choices(month_counter, excluded, _plan_rng))


## Follows the window width. When the window gets narrower, whatever is left
## beyond the new edge goes, and the nut is pulled back in.
func _refresh_width() -> void:
	var width := maxf(Consts.MIN_FIELD_WIDTH, get_viewport_rect().size.x)
	if width < _game_width:
		for element in elements_root.get_children():
			if element.position.x + element.size > width:
				element.queue_free()
		fountains.keep_inside(width)
		player.position.x = minf(player.position.x, width - player.shelled_size().x)
	_game_width = width
	if running:
		_widest_field = maxf(_widest_field, width)
	background.game_width = _game_width
	ground.game_width = _game_width
	ground_decor.game_width = _game_width


## Pushes the current season and weather to every scenery layer.
func _sync_scenery(season_: String, event: String, wind: int, month_time: float) -> void:
	for layer in [background, ground, ground_decor]:
		layer.season = season_
		layer.current_event = event
		layer.time_in_month = month_time
	background.wind_direction = wind


func _player_label_anchor() -> Vector2:
	return Vector2(player.center().x, player.position.y - 8.0)


func _format_number(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return "%.1f" % value
