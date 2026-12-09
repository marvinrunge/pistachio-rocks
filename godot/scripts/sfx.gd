extends Node
## Procedural sound effects.
##
## The web version synthesises every sound with the Web Audio API. This autoload
## does the same thing in Godot: short PCM buffers are rendered in the
## background right after startup (one per frame), cached as [AudioStreamWAV]
## resources and played through a small voice pool.

const MIX_RATE := 22050
const VOICE_COUNT := 12
const MASTER_VOLUME := 0.35

enum Wave { SINE, SQUARE, SAW, TRIANGLE, NOISE }

var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _cache: Dictionary = {}
var _muted := false
var _prewarm_queue: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICE_COUNT:
		var player := AudioStreamPlayer.new()
		player.bus = "Master"
		add_child(player)
		_voices.append(player)
	_muted = SaveData.get_muted()
	_prewarm_queue = SOUNDS.keys()


func _exit_tree() -> void:
	# Release every playback before the audio server shuts down on quit.
	for voice in _voices:
		voice.stop()
		voice.stream = null


func is_muted() -> bool:
	return _muted


func set_muted(value: bool) -> void:
	_muted = value
	SaveData.set_muted(value)
	if _muted:
		for voice in _voices:
			voice.stop()


func toggle_muted() -> bool:
	set_muted(not _muted)
	return _muted


# --- Game sounds -------------------------------------------------------------

## Every sound as a list of layers: [wave, start Hz, end Hz, seconds, volume].
const SOUNDS := {
	"jump": [[Wave.SINE, 220.0, 520.0, 0.18, 0.6]],
	"impact": [[Wave.NOISE, 0.0, 0.0, 0.12, 0.5], [Wave.TRIANGLE, 180.0, 60.0, 0.16, 0.5]],
	"meteor": [[Wave.NOISE, 0.0, 0.0, 0.45, 0.6], [Wave.SAW, 160.0, 40.0, 0.5, 0.5]],
	"damage": [[Wave.SQUARE, 320.0, 120.0, 0.16, 0.4]],
	"block": [[Wave.SQUARE, 640.0, 640.0, 0.05, 0.3], [Wave.TRIANGLE, 880.0, 660.0, 0.14, 0.35]],
	"water": [[Wave.SINE, 660.0, 1180.0, 0.18, 0.4]],
	"crack": [[Wave.NOISE, 0.0, 0.0, 0.28, 0.6], [Wave.SAW, 420.0, 90.0, 0.3, 0.4]],
	"game_over": [[Wave.TRIANGLE, 440.0, 110.0, 0.9, 0.5], [Wave.SINE, 220.0, 55.0, 0.9, 0.4]],
	"resurrect": [[Wave.SINE, 260.0, 900.0, 0.6, 0.45], [Wave.TRIANGLE, 520.0, 1400.0, 0.6, 0.25]],
	"golden": [[Wave.SINE, 880.0, 1320.0, 0.16, 0.35], [Wave.SINE, 1320.0, 1760.0, 0.26, 0.3]],
	"achievement": [
		[Wave.SINE, 523.0, 523.0, 0.12, 0.35],
		[Wave.SINE, 659.0, 659.0, 0.24, 0.3],
		[Wave.SINE, 784.0, 784.0, 0.42, 0.3],
	],
	"photosynthesis": [[Wave.SINE, 520.0, 780.0, 0.25, 0.25]],
	"slam": [[Wave.NOISE, 0.0, 0.0, 0.6, 0.7], [Wave.SINE, 90.0, 30.0, 0.7, 0.7]],
	"thunder": [[Wave.NOISE, 0.0, 0.0, 1.1, 0.5], [Wave.SINE, 70.0, 35.0, 1.1, 0.4]],
	"lightning": [[Wave.NOISE, 0.0, 0.0, 0.5, 0.8], [Wave.SQUARE, 1400.0, 120.0, 0.28, 0.35]],
	"storm": [[Wave.NOISE, 0.0, 0.0, 1.4, 0.35]],
	"earthquake": [[Wave.SINE, 60.0, 28.0, 1.6, 0.7], [Wave.NOISE, 0.0, 0.0, 1.6, 0.25]],
	"blizzard": [[Wave.NOISE, 0.0, 0.0, 1.6, 0.3]],
	"level_up": [[Wave.TRIANGLE, 440.0, 660.0, 0.14, 0.3], [Wave.TRIANGLE, 660.0, 880.0, 0.3, 0.28]],
	"ui_select": [[Wave.TRIANGLE, 520.0, 780.0, 0.1, 0.25]],
}


func play_jump() -> void:
	_play("jump")


func play_impact(size: float, volume: float = 1.0) -> void:
	## Bigger rocks thud lower than small pebbles.
	var pitch: float = clampf(remap(size, Consts.MIN_ELEMENT_SIZE, Consts.MAX_ELEMENT_SIZE, 1.4, 0.7), 0.5, 2.0)
	_play("impact", pitch, volume)


func play_meteor_impact() -> void:
	_play("meteor")


func play_damage() -> void:
	_play("damage")


func play_block() -> void:
	_play("block")


func play_water_collect() -> void:
	_play("water")


func play_shell_crack() -> void:
	_play("crack")


func play_game_over() -> void:
	_play("game_over")


func play_resurrect() -> void:
	_play("resurrect")


func play_golden_touch() -> void:
	_play("golden")


func play_achievement() -> void:
	_play("achievement")


func play_photosynthesis() -> void:
	_play("photosynthesis")


func play_seismic_slam() -> void:
	_play("slam")


func play_thunder() -> void:
	_play("thunder")


func play_lightning_strike() -> void:
	_play("lightning")


func play_storm() -> void:
	_play("storm")


func play_earthquake() -> void:
	_play("earthquake")


func play_blizzard() -> void:
	_play("blizzard")


func play_level_up() -> void:
	_play("level_up")


func play_ui_select() -> void:
	_play("ui_select")


# --- Synthesis ---------------------------------------------------------------


## Renders one not-yet-cached sound per frame, so every buffer is ready long
## before it is first needed and no frame stalls on synthesis mid-run.
func _prewarm_next() -> void:
	if _prewarm_queue.is_empty():
		set_process(false)
		return
	_stream(_prewarm_queue.pop_back())


func _process(_delta: float) -> void:
	_prewarm_next()


func _stream(key: String) -> AudioStreamWAV:
	var stream: AudioStreamWAV = _cache.get(key)
	if stream == null:
		stream = _render(SOUNDS[key])
		_cache[key] = stream
	return stream


## Plays a cached sound. `pitch` and `volume` are applied on the voice instead
## of being baked into the buffer, so one buffer serves every variation.
func _play(key: String, pitch: float = 1.0, volume: float = 1.0) -> void:
	if _muted or _voices.is_empty():
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = _stream(key)
	voice.pitch_scale = clampf(pitch, 0.1, 4.0)
	voice.volume_db = linear_to_db(clampf(volume, 0.0, 1.0) * MASTER_VOLUME)
	voice.play()


## Mixes every layer into a single 16 bit mono buffer with an exponential decay.
func _render(layers: Array) -> AudioStreamWAV:
	var longest := 0.0
	for layer in layers:
		longest = maxf(longest, float(layer[3]))
	var frames := int(longest * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(frames)

	for layer in layers:
		var wave: Wave = layer[0]
		var freq_start := float(layer[1])
		var freq_end := float(layer[2])
		var duration := float(layer[3])
		var volume := float(layer[4])
		var layer_frames: int = min(frames, int(duration * MIX_RATE))
		var phase := 0.0
		for i in layer_frames:
			var t := float(i) / float(MIX_RATE)
			var progress := t / maxf(duration, 0.0001)
			var frequency: float = lerpf(freq_start, freq_end, progress)
			phase += TAU * frequency / float(MIX_RATE)
			var envelope: float = pow(1.0 - progress, 2.0)
			samples[i] += _wave_sample(wave, phase) * volume * envelope

	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var value := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, value)

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = data
	return stream


func _wave_sample(wave: Wave, phase: float) -> float:
	match wave:
		Wave.SINE:
			return sin(phase)
		Wave.SQUARE:
			return 1.0 if sin(phase) >= 0.0 else -1.0
		Wave.SAW:
			return fmod(phase, TAU) / PI - 1.0
		Wave.TRIANGLE:
			return asin(sin(phase)) * 2.0 / PI
		Wave.NOISE:
			return randf() * 2.0 - 1.0
	return 0.0
