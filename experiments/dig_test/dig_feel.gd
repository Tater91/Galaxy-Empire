class_name DigFeel
extends Node3D
## What digging sounds and looks like: the drill's hum, the crunch, flying rock and dust.
## Every sound is worked out from math, so there is nothing to license.

const RATE: int = 22050
const BURSTS: int = 10

var _hum: AudioStreamPlayer = AudioStreamPlayer.new()
var _clips: Dictionary[StringName, AudioStreamWAV] = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
var _chips: Array[CPUParticles3D] = []
var _dust: Array[CPUParticles3D] = []
var _next_burst: int = 0


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_clips = {
		&"chip": _crunch(0.08, 0.45, 55.0),
		&"crunch": _crunch(0.26, 0.20, 17.0),
		&"break": _crunch(0.70, 0.09, 7.0),
		&"fill": _crunch(0.34, 0.05, 13.0),
		&"ore": _chime(),
	}
	_hum.stream = _make_hum()
	_hum.volume_db = -60.0
	add_child(_hum)
	for i: int in 5:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	for i: int in BURSTS:
		_chips.append(_make_chips())
		_dust.append(_make_dust())


## Call every frame. `strain` is 0 for spinning free and 1 for biting into rock. `struggle` is how
## hard the ground is for this drill, 0 to 1: the motor bogs down on rock it can barely scratch.
func hum(running: bool, strain: float, struggle: float, delta: float) -> void:
	if running and not _hum.playing:
		_hum.play()
	_hum.volume_db = move_toward(_hum.volume_db, lerpf(-24.0, -15.0, strain) if running else -60.0, delta * (220.0 if running else 160.0))
	_hum.pitch_scale = lerpf(_hum.pitch_scale, lerpf(1.25, lerpf(1.1, 0.62, struggle), strain), 1.0 - exp(-10.0 * delta))
	if not running and _hum.volume_db <= -59.0:
		_hum.stop()


func play(clip: StringName, louder: float = -8.0, pitch: float = 1.0) -> void:
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = _clips[clip]
	voice.volume_db = louder
	voice.pitch_scale = randf_range(0.9, 1.1) * pitch
	voice.play()


## Throws rock out of an area, as much as came loose.
func burst(middle: Vector3, half: Vector3, cubes: float, color: Color) -> void:
	var chips := _chips[_next_burst]
	var dust := _dust[_next_burst]
	_next_burst = (_next_burst + 1) % BURSTS
	chips.color = color.darkened(0.68)
	chips.scale_amount_max = 1.7
	chips.amount = clampi(roundi(8 + cubes * 3.0), 8, 60)
	for each: CPUParticles3D in [chips, dust]:
		each.global_position = middle
		each.emission_box_extents = half * 0.8
		each.restart()


## A few chips off the face while a bite is still holding. Soft ground crumbles, hard ground spits
## small sparks of rock with a sharper tick.
func chip(spot: Vector3, color: Color, struggle: float) -> void:
	var chips := _chips[_next_burst]
	_next_burst = (_next_burst + 1) % BURSTS
	chips.color = color.darkened(0.68).lerp(Color(1.0, 0.85, 0.55), maxf(struggle - 0.7, 0.0) * 2.0)
	chips.amount = roundi(lerpf(11.0, 4.0, struggle))
	chips.scale_amount_max = lerpf(1.2, 0.45, struggle)
	chips.global_position = spot
	chips.emission_box_extents = Vector3.ONE * 0.15
	chips.restart()
	play(&"chip", -20.0, lerpf(0.7, 1.7, struggle))


func _make_chips() -> CPUParticles3D:
	var chips := _burst(1.1)
	var chip := PrismMesh.new()
	chip.left_to_right = 0.3
	chip.size = Vector3(0.09, 0.07, 0.11)
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.roughness = 1.0
	chip.material = look
	chips.mesh = chip
	chips.direction = Vector3.UP
	chips.spread = 80.0
	chips.initial_velocity_min = 1.0
	chips.initial_velocity_max = 3.6
	chips.gravity = Vector3(0, -14, 0)
	chips.angular_velocity_min = -360.0
	chips.angular_velocity_max = 360.0
	chips.particle_flag_rotate_y = true
	chips.scale_amount_min = 0.4
	chips.scale_amount_max = 1.7
	return chips


func _make_dust() -> CPUParticles3D:
	var dust := _burst(1.3)
	dust.amount = 7
	var puff := QuadMesh.new()
	puff.size = Vector2(1.6, 1.6)
	var soft := Gradient.new()
	soft.set_color(0, Color.WHITE)
	soft.set_color(1, Color(1, 1, 1, 0))
	var blob := GradientTexture2D.new()
	blob.gradient = soft
	blob.fill = GradientTexture2D.FILL_RADIAL
	blob.fill_from = Vector2(0.5, 0.5)
	blob.fill_to = Vector2(1.0, 0.5)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.vertex_color_use_as_albedo = true
	look.albedo_texture = blob
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.proximity_fade_enabled = true
	look.proximity_fade_distance = 0.6
	puff.material = look
	dust.mesh = puff
	dust.direction = Vector3.UP
	dust.spread = 180.0
	dust.initial_velocity_min = 0.2
	dust.initial_velocity_max = 0.9
	dust.gravity = Vector3(0, 0.2, 0)
	dust.scale_amount_min = 0.6
	dust.scale_amount_max = 1.5
	var fade := Gradient.new()
	fade.set_color(0, Color(0.30, 0.26, 0.34, 0.45))
	fade.set_color(1, Color(0.30, 0.26, 0.34, 0.0))
	dust.color_ramp = fade
	return dust


func _burst(lifetime: float) -> CPUParticles3D:
	var burst := CPUParticles3D.new()
	burst.one_shot = true
	burst.emitting = false
	burst.explosiveness = 0.95
	burst.lifetime = lifetime
	burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(burst)
	return burst


## Falling rock: a low thud under hiss that comes in lumps. `bright` is how sharp the hiss is.
static func _crunch(length: float, bright: float, fade: float) -> AudioStreamWAV:
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var hiss := 0.0
	var lump := 1.0
	return _wave(length, func(time: float, i: int) -> float:
		if i % 500 == 0:
			lump = random.randf_range(0.25, 1.0)
		hiss = lerpf(hiss, random.randf_range(-1.0, 1.0), bright)
		var thud := sin(TAU * 62.0 * time) * exp(-fade * 1.5 * time)
		return (hiss * lump / sqrt(bright) * 0.8 + thud * 0.5) * exp(-fade * time))


static func _chime() -> AudioStreamWAV:
	return _wave(0.35, func(time: float, _i: int) -> float:
		return (sin(TAU * 1180.0 * time) + 0.6 * sin(TAU * 1770.0 * time)) * 0.4 * exp(-13.0 * time))


## Exactly 20 turns of the motor, so it loops without a click.
static func _make_hum() -> AudioStreamWAV:
	var random := RandomNumberGenerator.new()
	random.seed = 9
	var grit := 0.0
	var clip := _wave(20.0 / 70.0, func(time: float, _i: int) -> float:
		grit = lerpf(grit, random.randf_range(-1.0, 1.0), 0.3)
		var turn := TAU * 70.0 * time
		return (sin(turn) + 0.6 * sin(turn * 2.0) + 0.45 * sin(turn * 3.0) + 0.3 * sin(turn * 7.0)) * 0.3 + grit * 0.25)
	clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
	clip.loop_end = clip.data.size() / 2
	return clip


static func _wave(length: float, at: Callable) -> AudioStreamWAV:
	var count := int(length * RATE)
	var bytes: PackedByteArray = []
	bytes.resize(count * 2)
	for i: int in count:
		var value: float = at.call(float(i) / RATE, i)
		bytes.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 32000.0))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = bytes
	return clip
