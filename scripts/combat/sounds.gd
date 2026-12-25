class_name Sounds
extends Node3D
## Every sound, worked out from math when the game starts. No recordings, so nothing to license.

const RATE: int = 22050

var _clips: Dictionary[StringName, AudioStreamWAV] = {}
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func setup() -> void:
	_random.seed = 11
	_clips = {
		&"rifle": _clip(0.16, 0.75, 1.0, 1300.0, 170.0, 34.0),
		&"launcher": _clip(0.38, 0.55, 1.0, 260.0, 55.0, 11.0),
		&"blast": _clip(1.0, 0.75, 0.16, 120.0, 32.0, 5.0),
		&"bolt": _clip(0.2, 0.12, 1.0, 950.0, 260.0, 17.0),
		&"warn": _clip(0.4, 0.0, 1.0, 420.0, 1150.0, -1.0),
		&"hit": _clip(0.07, 0.3, 1.0, 1900.0, 1300.0, 45.0),
		&"wreck": _clip(0.5, 0.7, 0.45, 420.0, 60.0, 9.0),
		&"hurt": _clip(0.24, 0.35, 0.2, 190.0, 80.0, 14.0),
		&"overheat": _clip(0.8, 0.9, 0.7, 700.0, 300.0, 4.5),
		&"swap": _clip(0.08, 0.5, 0.5, 500.0, 800.0, 40.0),
		&"alarm": _clip(1.1, 0.0, 1.0, 330.0, 330.0, 2.0, 5.0),
		&"scan": _clip(0.9, 0.0, 1.0, 1250.0, 480.0, 4.5),
		&"found": _clip(0.3, 0.0, 1.0, 880.0, 1320.0, 11.0),
		&"turret": _clip(0.12, 0.6, 1.0, 900.0, 240.0, 40.0),
		&"clank": _clip(0.18, 0.15, 1.0, 2300.0, 2100.0, 26.0),
		&"slam": _clip(0.55, 0.65, 0.2, 95.0, 38.0, 9.0),
		&"crumble": _clip(1.3, 0.9, 0.22, 90.0, 40.0, 3.2),
		&"repair": _clip(0.13, 0.35, 1.0, 1500.0, 900.0, 26.0),
		&"horn": _clip(1.8, 0.1, 0.3, 110.0, 104.0, 1.1),
		&"clear": _clip(0.8, 0.0, 1.0, 520.0, 780.0, 3.5),
	}


## In your own ears.
func play(clip: StringName, louder: float = 0.0) -> void:
	var voice := AudioStreamPlayer.new()
	voice.stream = _clips[clip]
	voice.volume_db = louder
	voice.pitch_scale = randf_range(0.95, 1.05)
	voice.finished.connect(voice.queue_free)
	add_child(voice)
	voice.play()


## Somewhere in the world, so you can hear which side it came from.
func play_at(clip: StringName, spot: Vector3, louder: float = 0.0) -> void:
	var voice := AudioStreamPlayer3D.new()
	voice.stream = _clips[clip]
	voice.volume_db = louder
	voice.unit_size = 14.0
	voice.max_distance = 140.0
	voice.pitch_scale = randf_range(0.92, 1.08)
	voice.finished.connect(voice.queue_free)
	add_child(voice)
	voice.global_position = spot
	voice.play()


func clip_named(clip: StringName) -> AudioStreamWAV:
	return _clips[clip]


func names() -> Array[StringName]:
	return _clips.keys()


static func set_volume(share: float) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(share, 0.0001)))


## A tone sliding from one pitch to another, mixed with hiss, fading out.
## `bright` is how sharp the hiss is. A fade below zero swells up instead. `beat` pulses it.
func _clip(length: float, hiss: float, bright: float, from: float, to: float, fade: float, beat: float = 0.0) -> AudioStreamWAV:
	var count := int(length * RATE)
	var bytes: PackedByteArray = []
	bytes.resize(count * 2)
	var phase := 0.0
	var soft := 0.0
	for i: int in count:
		var time := float(i) / RATE
		var share := time / length
		phase += TAU * lerpf(from, to, sqrt(share)) / RATE
		soft = lerpf(soft, _random.randf_range(-1.0, 1.0), bright)
		var tone := sin(phase) + 0.3 * sin(phase * 2.0)
		var level := exp(-time * fade) if fade >= 0.0 else share * share
		if beat > 0.0:
			level *= 0.5 + 0.5 * signf(sin(TAU * beat * time))
		# A few thousandths of a second to rise and fall, so clips never click.
		level *= minf(1.0, time * 500.0) * minf(1.0, (length - time) * 120.0)
		var loud := hiss * soft / sqrt(bright) + (1.0 - hiss) * tone
		bytes.encode_s16(i * 2, int(clampf(loud * level * 0.6, -1.0, 1.0) * 32000.0))
	var result := AudioStreamWAV.new()
	result.format = AudioStreamWAV.FORMAT_16_BITS
	result.mix_rate = RATE
	result.data = bytes
	return result
