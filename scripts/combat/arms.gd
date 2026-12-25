class_name Arms
extends Node3D
## What is in your hands: the drill, the rifle or the launcher. Also fires the guns.

signal swapped

enum Tool { DRILL, RIFLE, LAUNCHER }

const NAMES: Dictionary[Tool, String] = {Tool.DRILL: "Drill", Tool.RIFLE: "Rifle", Tool.LAUNCHER: "Launcher"}
const REST_AT := Vector3(0.27, -0.25, -0.5)

var tool: Tool = Tool.DRILL
## True while the button is held.
var firing: bool = false:
	set(value):
		firing = value
		_pulled = _pulled or value
## 0 is cool, 1 is locked until it cools right down.
var heat: float = 0.0
var overheated: bool = false
## Seconds until the launcher can fire again.
var reload: float = 0.0

var _tuning: Tuning
var _view: ViewSwitch
var _player: Player
var _fight: Fight
var _drill: HandDrill
var _models: Dictionary[Tool, Node3D] = {}
var _tracer: MeshInstance3D
var _tracer_left: float = 0.0
var _next_shot: float = 0.0
## A click too quick for the physics step to see still counts as one pull.
var _pulled: bool = false
var _since_shot: float = INF
var _kick: float = 0.0


func setup(tuning: Tuning, view: ViewSwitch, player: Player, fight: Fight, drill: HandDrill) -> void:
	_tuning = tuning
	_view = view
	_player = player
	_fight = fight
	_drill = drill
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_models[Tool.RIFLE] = _hold(_rifle_model())
	_models[Tool.LAUNCHER] = _hold(_launcher_model())
	var line := BoxMesh.new()
	line.size = Vector3(0.025, 0.025, 1.0)
	_tracer = MeshInstance3D.new()
	_tracer.mesh = line
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_color = Color(0.55, 1.0, 0.85)
	_tracer.material_override = look
	_tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tracer.visible = false
	add_child(_tracer)


func swap(steps: int) -> void:
	tool = posmod(tool + steps, Tool.size()) as Tool
	firing = false
	_drill.digging = false
	_drill.held = tool == Tool.DRILL
	_next_shot = 0.15
	_kick = 1.5
	_fight.sounds.play(&"swap", -8.0)
	swapped.emit()


func ready_to_fire() -> bool:
	return _view.blend <= 0.0 and not _player.down


func _process(delta: float) -> void:
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-14.0 * delta))
	for each: Tool in _models:
		var model := _models[each]
		model.visible = each == tool and _view.blend < 0.05 and not _player.down
		model.position = REST_AT + Vector3(0, -0.03, 0.09) * _kick
		model.rotation.x = 0.09 * _kick
	_tracer_left -= delta
	_tracer.visible = _tracer_left > 0.0


func _physics_process(delta: float) -> void:
	_next_shot -= delta
	_since_shot += delta
	reload = maxf(0.0, reload - delta)
	if _since_shot > _tuning.rifle_cool_delay:
		heat = maxf(0.0, heat - _tuning.rifle_cool_per_second * delta)
		if heat <= 0.0:
			overheated = false
	var wanted := firing or _pulled
	_pulled = false
	if not wanted or not ready_to_fire():
		return
	if tool == Tool.RIFLE and not overheated and _next_shot <= 0.0:
		_fire_rifle()
	elif tool == Tool.LAUNCHER and reload <= 0.0 and _next_shot <= 0.0:
		_fire_launcher()


func _fire_rifle() -> void:
	# Keeping the leftover time holds the true rate of fire between physics steps.
	_next_shot = maxf(_next_shot, -1.0 / Engine.physics_ticks_per_second) + 1.0 / _tuning.rifle_shots_per_second
	_since_shot = 0.0
	_kick = minf(_kick + 0.45, 1.0)
	var eye := _player.eye_transform()
	var end := _fight.fire_rifle(eye.origin, -eye.basis.z)
	_draw_tracer(eye * (REST_AT + Vector3(0, 0.03, -0.5)), end)
	_fight.sounds.play(&"rifle", -7.0)
	heat += _tuning.rifle_heat_per_shot
	if heat >= 1.0:
		heat = 1.0
		overheated = true
		_fight.sounds.play(&"overheat", -8.0)


func _fire_launcher() -> void:
	reload = _tuning.launcher_reload
	_kick = 2.6
	var eye := _player.eye_transform()
	_fight.fire_shell(eye.origin, -eye.basis.z)
	_fight.sounds.play(&"launcher", -1.0)


func _draw_tracer(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.5:
		return
	var way := (to - from) / length
	var up := Vector3.UP if absf(way.y) < 0.99 else Vector3.RIGHT
	_tracer.global_transform = Transform3D(Basis.looking_at(way, up).scaled_local(Vector3(1, 1, length)), (from + to) * 0.5)
	_tracer_left = 0.045


func _hold(mesh: ArrayMesh) -> Node3D:
	var model := MeshKit.instance(mesh)
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.scale = Vector3.ONE * 0.8
	model.visible = false
	_view.camera.add_child(model)
	return model


func _rifle_model() -> ArrayMesh:
	var kit := MeshKit.new()
	kit.box(Vector3(0, 0, 0.02), Vector3(0.08, 0.12, 0.42), Building.HULL)
	kit.box(Vector3(0, -0.02, 0.29), Vector3(0.06, 0.14, 0.2), Building.DARK)
	kit.post(Vector3(0, 0.01, -0.38), 0.022, 0.026, 0.42, Building.DARK, 0.0, Basis(Vector3.RIGHT, PI * 0.5))
	kit.box(Vector3(0, 0.0, -0.24), Vector3(0.07, 0.07, 0.16), Building.TRIM)
	kit.box(Vector3(0, 0.085, 0.0), Vector3(0.025, 0.04, 0.2), Building.DARK)
	kit.box(Vector3(0.043, 0.02, 0.03), Vector3(0.006, 0.03, 0.24), Color(0.45, 1.0, 0.85), 1.0)
	kit.box(Vector3(-0.043, 0.02, 0.03), Vector3(0.006, 0.03, 0.24), Color(0.45, 1.0, 0.85), 1.0)
	kit.box(Vector3(0, -0.13, 0.12), Vector3(0.055, 0.16, 0.07), Building.DARK, 0.0, Basis(Vector3.RIGHT, -0.3))
	return kit.finish()


func _launcher_model() -> ArrayMesh:
	var along := Basis(Vector3.RIGHT, PI * 0.5)
	var kit := MeshKit.new()
	kit.post(Vector3(0, 0, -0.1), 0.09, 0.09, 0.8, Building.HULL, 0.0, along)
	kit.post(Vector3(0, 0, -0.48), 0.115, 0.115, 0.12, Building.TRIM, 0.0, along)
	kit.post(Vector3(0, 0, -0.545), 0.07, 0.07, 0.01, Building.HOT, 1.0, along)
	kit.post(Vector3(0, 0, 0.05), 0.125, 0.125, 0.22, Building.DARK, 0.0, along)
	kit.box(Vector3(0, 0.13, -0.05), Vector3(0.03, 0.06, 0.16), Building.DARK)
	kit.box(Vector3(0, -0.16, 0.16), Vector3(0.06, 0.18, 0.08), Building.DARK, 0.0, Basis(Vector3.RIGHT, -0.3))
	return kit.finish()
