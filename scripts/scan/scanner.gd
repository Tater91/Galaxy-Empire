class_name Scanner
extends Node3D
## Sends out a pulse that finds ore. It asks every ore source it was given, so buried ore
## only has to hand over its own list to show up here too.

signal pulsed
signal finished(count: int, nearest: OreFind)

## Ids of everything ever found. Saved with the game.
var found: Dictionary[String, bool] = {}
## Seconds the marks stay up after the last scan, on foot.
var marks_left: float = 0.0
## Seconds until it can scan again.
var wait_left: float = 0.0
var start: Vector3

var _tuning: Tuning
## Each one returns an Array[OreFind].
var _sources: Array[Callable] = []
var _radius: float = -1.0
var _hits: Array[OreFind] = []
var _pulse: MeshInstance3D
var _look: ShaderMaterial


func setup(tuning: Tuning) -> void:
	_tuning = tuning
	_look = ShaderMaterial.new()
	_look.shader = preload("res://scripts/scan/scan_pulse.gdshader")
	var screen := QuadMesh.new()
	screen.size = Vector2(2, 2)
	_pulse = MeshInstance3D.new()
	_pulse.mesh = screen
	_pulse.material_override = _look
	_pulse.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# It is drawn straight onto the screen, so it must never be skipped as out of view.
	_pulse.custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	_pulse.visible = false
	add_child(_pulse)


func add_source(source: Callable) -> void:
	_sources.append(source)


## Starts a pulse. False if the scanner is still charging.
func scan(from: Vector3) -> bool:
	if wait_left > 0.0:
		return false
	start = from
	wait_left = _tuning.scan_wait
	_radius = 0.0
	_hits.clear()
	pulsed.emit()
	return true


## Everything found so far that still has something to show.
func known() -> Array[OreFind]:
	return _everything().filter(func(find: OreFind) -> bool: return found.has(find.id))


func _process(delta: float) -> void:
	wait_left = maxf(0.0, wait_left - delta)
	marks_left = maxf(0.0, marks_left - delta)
	_pulse.visible = _radius >= 0.0
	if _radius < 0.0:
		return
	_radius += _tuning.scan_range / _tuning.scan_time * delta
	_look.set_shader_parameter(&"start", start)
	_look.set_shader_parameter(&"radius", _radius)
	_look.set_shader_parameter(&"strength", 1.0 - smoothstep(0.7, 1.0, _radius / _tuning.scan_range))
	for find: OreFind in _everything():
		if start.distance_to(find.spot) > minf(_radius, _tuning.scan_range):
			continue
		if _hits.any(func(hit: OreFind) -> bool: return hit.id == find.id):
			continue
		_hits.append(find)
		found[find.id] = true
		marks_left = _tuning.scan_marks_last
	if _radius >= _tuning.scan_range:
		_radius = -1.0
		# Hits come in as the pulse reaches them, so the first one is the closest.
		finished.emit(_hits.size(), null if _hits.is_empty() else _hits[0])


func _everything() -> Array[OreFind]:
	var result: Array[OreFind] = []
	for source: Callable in _sources:
		result.append_array(source.call())
	return result
