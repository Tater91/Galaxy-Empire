class_name HandDrill
extends Node3D
## The tool in your hands. Hold the button on an ore rock to dig.

signal dug

## True while the button is held.
var digging: bool = false
## In your hands. False while you hold a gun.
var held: bool = true

var _tuning: Tuning
var _outpost: Outpost
var _view: ViewSwitch
var _tool: Node3D
var _beam: MeshInstance3D
var _sparks: CPUParticles3D
var _progress: float = 0.0


func setup(tuning: Tuning, outpost: Outpost, view: ViewSwitch) -> void:
	_tuning = tuning
	_outpost = outpost
	_view = view
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var kit := MeshKit.new()
	kit.box(Vector3(0, 0, 0), Vector3(0.09, 0.11, 0.34), Building.HULL)
	kit.box(Vector3(0, 0.06, 0.02), Vector3(0.05, 0.03, 0.22), Building.TRIM)
	kit.post(Vector3(0, 0, -0.26), 0.035, 0.05, 0.2, Building.DARK, 0.0, Basis(Vector3.RIGHT, PI * 0.5))
	kit.ball(Vector3(0, 0, -0.37), Vector3.ONE * 0.05, Building.HOT, 1.0)
	kit.box(Vector3(0, -0.11, 0.1), Vector3(0.06, 0.14, 0.07), Building.DARK, 0.0, Basis(Vector3.RIGHT, -0.3))
	var model := MeshKit.instance(kit.finish())
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tool = Node3D.new()
	_tool.add_child(model)
	_view.camera.add_child(_tool)
	_tool.position = Vector3(0.30, -0.24, -0.55)
	_tool.scale = Vector3.ONE * 0.75
	_beam = MeshInstance3D.new()
	var line := CylinderMesh.new()
	line.top_radius = 0.018
	line.bottom_radius = 0.018
	line.height = 1.0
	line.radial_segments = 6
	_beam.mesh = line
	_beam.material_override = _glow()
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.visible = false
	add_child(_beam)
	_sparks = CPUParticles3D.new()
	_sparks.amount = 20
	_sparks.lifetime = 0.45
	_sparks.spread = 60.0
	_sparks.direction = Vector3.UP
	_sparks.initial_velocity_min = 1.5
	_sparks.initial_velocity_max = 3.5
	_sparks.emitting = false
	var chip := BoxMesh.new()
	chip.size = Vector3.ONE * 0.05
	chip.material = _glow()
	_sparks.mesh = chip
	add_child(_sparks)


## The deposit or building you are close to and looking at.
func looking_at(reach: float) -> Node3D:
	var hit := _look(reach)
	var thing := hit.get("collider") as Node3D
	if thing is Deposit or thing is Building:
		return thing
	var eye := _view.camera.global_transform
	var gate := _outpost.gate_on(eye.origin, hit.get("position", eye.origin - eye.basis.z * reach))
	return gate if gate != null else thing


func _physics_process(delta: float) -> void:
	_tool.visible = held and _view.blend < 0.05
	var hit: Dictionary = _look(_tuning.dig_reach) if digging else {}
	var deposit := hit.get("collider") as Deposit
	var working := deposit != null and _outpost.state.deposits[deposit.index] > 0
	_beam.visible = working
	_sparks.emitting = working
	if not working:
		_progress = 0.0
		return
	var spot: Vector3 = hit["position"]
	var tip := _tool.global_transform * Vector3(0, 0, -0.38)
	var length := tip.distance_to(spot)
	_beam.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, (spot - tip) / length)).scaled_local(Vector3(1, length, 1)), (tip + spot) * 0.5)
	_sparks.global_position = spot
	_progress += delta / _tuning.dig_time
	if _progress >= 1.0:
		_progress -= 1.0
		if _outpost.dig(deposit):
			dug.emit()


func _look(reach: float) -> Dictionary:
	var eye := _view.camera.global_transform
	var query := PhysicsRayQueryParameters3D.create(eye.origin, eye.origin - eye.basis.z * reach, VerathPatch.LAYER_GROUND | VerathPatch.LAYER_SOLID)
	return get_world_3d().direct_space_state.intersect_ray(query)


static func _glow() -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_color = Color(1.0, 0.62, 0.22)
	return look
