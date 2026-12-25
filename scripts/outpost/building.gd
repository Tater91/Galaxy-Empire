class_name Building
extends StaticBody3D
## Draws one building and gives it something solid to bump into.

const HULL := Color(0.62, 0.60, 0.66)
const DARK := Color(0.26, 0.25, 0.32)
const TRIM := Color(0.85, 0.45, 0.20)
const HOT := Color(1.0, 0.45, 0.10)
const WALL_SIDES: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const FOOTING: float = 1.4

var state: BuildingState
## The part that shoots, on a turret.
var gun: TurretGun

var _model: MeshInstance3D
var _working_parts: Node3D
var _spinner: Node3D
var _label: Label3D
var _from_above: bool = false
var _soundness: float = 1.0
var _damage_smoke: CPUParticles3D
var _pipe: MeshInstance3D
var _pulse: MeshInstance3D
var _pipe_from: Vector3
var _pipe_to: Vector3
var _age: float = 0.0


func setup(new_state: BuildingState) -> void:
	state = new_state
	collision_layer = VerathPatch.LAYER_SOLID
	collision_mask = 0
	rotation.y = -state.angle if state.free else 0.0 if state.kind == Blueprint.WALL else -state.turns * PI * 0.5
	_model = MeshKit.instance(model_of(state.kind, state.turns, []))
	add_child(_model)
	match state.kind:
		Blueprint.SMELTER:
			_solid(Vector3(3.2, 2.6, 3.2), Vector3(0, 1.3, 0))
			_add_fire()
		Blueprint.DRILL:
			_solid(Vector3(2.6, 3.0, 2.6), Vector3(0, 1.5, 0))
			_add_bit()
		Blueprint.WALL:
			show_wall([])
		Blueprint.LAMP:
			_solid(Vector3(0.35, 3.2, 0.35), Vector3(0, 1.6, 0))
			_add_light(Vector3(0, 3.0, 0), Color(0.75, 1.0, 0.88), 2.2, 13.0, self)
		Blueprint.TURRET:
			_solid(Vector3(1.0, 2.3 + FOOTING, 1.0), Vector3(0, (2.3 - FOOTING) * 0.5, 0))
			_model.mesh = _turret_base().finish()
			gun = TurretGun.new()
			add_child(gun)
	if _holds_things() or state.kind == Blueprint.TURRET:
		_add_label()


func show_label(on: bool) -> void:
	_from_above = on


## Starts it smoking once it is badly hurt. 1 is as good as new.
func show_soundness(share: float) -> void:
	_soundness = share
	if share < 1.0 and _label == null:
		_add_label()
	if share < 0.6 and _damage_smoke == null:
		_damage_smoke = _smoke(Vector3(0, 1.4, 0), Color(0.12, 0.11, 0.13, 0.6))
		add_child(_damage_smoke)
	if _damage_smoke != null:
		_damage_smoke.emitting = share < 0.6


func _holds_things() -> bool:
	return state.kind == Blueprint.SMELTER or state.kind == Blueprint.DRILL


func _add_label() -> void:
	_label = Label3D.new()
	_label.position.y = 4.4 if _holds_things() else 2.6
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.fixed_size = true
	_label.pixel_size = 0.0011
	_label.font_size = 30
	_label.outline_size = 10
	_label.visible = false
	add_child(_label)


## Joins a wall to the walls beside it.
func show_wall(joined: Array[Vector2i]) -> void:
	_model.mesh = model_of(Blueprint.WALL, state.turns, joined)
	for child: Node in get_children():
		if child is CollisionShape3D:
			child.queue_free()
	for arm: Vector2i in wall_arms(state.turns, joined):
		var along := Vector3(arm.x, 0, arm.y)
		_solid(Vector3(0.4, 1.5 + FOOTING, 0.4) + along.abs() * 0.8, Vector3(0, (1.5 - FOOTING) * 0.5, 0) + along * 0.4)


## Only changes how a wall looks, to show what it would become.
func preview_wall(joined: Array[Vector2i]) -> void:
	_model.mesh = model_of(Blueprint.WALL, state.turns, joined)


## Draws the pipe from a drill to the smelter it feeds. Pass itself for no pipe.
func show_pipe(to: Building) -> void:
	if _pipe != null:
		_pipe.queue_free()
		_pulse.queue_free()
		_pipe = null
		_pulse = null
	if to == self:
		return
	_pipe_from = global_position + Vector3(0, 1.0, 0)
	_pipe_to = to.global_position + Vector3(0, 1.0, 0)
	var length := _pipe_from.distance_to(_pipe_to)
	var tube := CylinderMesh.new()
	tube.top_radius = 0.13
	tube.bottom_radius = 0.13
	tube.height = length
	tube.radial_segments = 7
	var look := StandardMaterial3D.new()
	look.albedo_color = DARK
	_pipe = MeshInstance3D.new()
	_pipe.mesh = tube
	_pipe.material_override = look
	_pipe.top_level = true
	add_child(_pipe)
	var along := (_pipe_to - _pipe_from).normalized()
	_pipe.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, along)), (_pipe_from + _pipe_to) * 0.5)
	_pulse = MeshKit.instance(MeshKit.new().ball(Vector3.ZERO, Vector3.ONE * 0.45, HOT, 1.0).finish())
	_pulse.top_level = true
	_pulse.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_pulse)


func _process(delta: float) -> void:
	_age += delta
	if _working_parts != null:
		_working_parts.visible = state.working
	if _spinner != null and state.working:
		_spinner.rotation.y += delta * 5.0
		_spinner.position.y = sin(_age * 3.0) * 0.12
	if _pulse != null:
		_pulse.visible = state.working
		_pulse.global_position = _pipe_from.lerp(_pipe_to, fposmod(_age * 0.6, 1.0))
	if _label != null:
		_update_label()


func _update_label() -> void:
	var words: Array[String] = []
	if state.kind == Blueprint.DRILL:
		words.append("%d ore" % state.ore)
	elif state.kind == Blueprint.SMELTER:
		words.append("%d ore   %d plates" % [state.ore, state.plates])
	if _soundness < 1.0:
		words.append("%d%%" % ceili(_soundness * 100.0))
	_label.visible = _from_above and not words.is_empty()
	_label.text = "\n".join(words)
	_label.modulate = Color(1.0, 0.45, 0.35).lerp(Color.WHITE, _soundness)


static func wall_arms(turns: int, joined: Array[Vector2i]) -> Array[Vector2i]:
	if joined.is_empty():
		var along := WALL_SIDES[turns % 2]
		return [along, -along]
	if joined.size() == 1:
		return [joined[0], -joined[0]]
	return joined


static func model_of(kind: StringName, turns: int, joined: Array[Vector2i]) -> ArrayMesh:
	var kit := MeshKit.new()
	match kind:
		Blueprint.SMELTER:
			kit.box(Vector3(0, (0.3 - FOOTING) * 0.5, 0), Vector3(3.7, 0.3 + FOOTING, 3.7), DARK)
			kit.post(Vector3(0, 1.4, 0), 1.65, 1.15, 2.3, HULL)
			kit.box(Vector3(0, 1.95, 0), Vector3(2.75, 0.25, 2.75), TRIM)
			kit.post(Vector3(-0.6, 3.1, -0.5), 0.36, 0.28, 1.7, DARK)
			kit.box(Vector3(0, 0.95, 1.35), Vector3(1.4, 1.2, 0.7), DARK)
			kit.box(Vector3(1.5, 0.7, 0), Vector3(0.7, 0.6, 1.1), TRIM)
		Blueprint.DRILL:
			for x: float in [-1.0, 1.0]:
				for z: float in [-1.0, 1.0]:
					var lean := Basis(Vector3(z, 0, -x).normalized(), -0.2)
					kit.post(Vector3(x * 1.2, 1.0, z * 1.2), 0.16, 0.12, 4.6, HULL, 0.0, lean)
			kit.box(Vector3(0, 3.1, 0), Vector3(1.9, 0.5, 1.9), TRIM)
			kit.box(Vector3(0, 3.6, 0), Vector3(1.0, 0.7, 1.0), DARK)
			kit.box(Vector3(0, 3.7, 0.5), Vector3(0.5, 0.25, 0.1), Color(0.35, 0.95, 0.80), 0.8)
		Blueprint.WALL:
			kit.box(Vector3(0, (1.6 - FOOTING) * 0.5, 0), Vector3(0.52, 1.6 + FOOTING, 0.52), DARK)
			for arm: Vector2i in wall_arms(turns, joined):
				var along := Vector3(arm.x, 0, arm.y)
				var thick := Vector3.ONE - Vector3.UP - along.abs()
				kit.box(along * 0.5 + Vector3(0, (1.4 - FOOTING) * 0.5, 0), along.abs() + thick * 0.3 + Vector3(0, 1.4 + FOOTING, 0), HULL)
				kit.box(along * 0.5 + Vector3(0, 1.42, 0), along.abs() + thick * 0.4 + Vector3(0, 0.14, 0), TRIM)
		Blueprint.LAMP:
			kit.box(Vector3(0, (0.2 - FOOTING) * 0.5, 0), Vector3(0.7, 0.2 + FOOTING, 0.7), DARK)
			kit.post(Vector3(0, 1.5, 0), 0.12, 0.08, 2.8, HULL)
			kit.ball(Vector3(0, 3.0, 0), Vector3(0.6, 0.6, 0.6), Color(0.70, 1.0, 0.85), 1.0, 10)
			kit.post(Vector3(0, 3.35, 0), 0.40, 0.12, 0.16, DARK)
		Blueprint.TURRET:
			kit = _turret_base()
			TurretGun.add_top(kit, Vector3(0, TurretGun.HEIGHT, 0))
	return kit.finish()


## Everything on a turret that doesn't turn.
static func _turret_base() -> MeshKit:
	var kit := MeshKit.new()
	kit.box(Vector3(0, (0.25 - FOOTING) * 0.5, 0), Vector3(1.4, 0.25 + FOOTING, 1.4), DARK)
	kit.post(Vector3(0, 0.95, 0), 0.5, 0.26, 1.5, HULL)
	kit.post(Vector3(0, 1.72, 0), 0.34, 0.34, 0.14, TRIM)
	return kit


func _solid(size: Vector3, at: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = at
	add_child(shape)


func _add_fire() -> void:
	_working_parts = Node3D.new()
	add_child(_working_parts)
	var fire := MeshKit.new()
	fire.box(Vector3(0, 0.95, 1.71), Vector3(0.95, 0.75, 0.06), HOT, 1.0)
	fire.post(Vector3(-0.6, 3.97, -0.5), 0.22, 0.22, 0.05, HOT, 1.0)
	_working_parts.add_child(MeshKit.instance(fire.finish()))
	_add_light(Vector3(0, 1.1, 2.4), HOT, 2.0, 8.0, _working_parts)
	_working_parts.add_child(_smoke(Vector3(-0.6, 4.0, -0.5), Color(0.55, 0.50, 0.60, 0.35)))


static func _smoke(at: Vector3, color: Color) -> CPUParticles3D:
	var smoke := CPUParticles3D.new()
	smoke.position = at
	smoke.amount = 14
	smoke.lifetime = 2.6
	smoke.direction = Vector3.UP
	smoke.spread = 10.0
	smoke.gravity = Vector3(0.4, 0.3, 0)
	smoke.initial_velocity_min = 0.8
	smoke.initial_velocity_max = 1.3
	smoke.scale_amount_min = 0.5
	smoke.scale_amount_max = 1.1
	var puff := SphereMesh.new()
	puff.radius = 0.3
	puff.height = 0.6
	puff.radial_segments = 7
	puff.rings = 4
	var look := StandardMaterial3D.new()
	look.albedo_color = color
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff.material = look
	smoke.mesh = puff
	return smoke


func _add_bit() -> void:
	var kit := MeshKit.new()
	kit.post(Vector3(0, 1.7, 0), 0.22, 0.22, 2.8, DARK)
	for i: int in 5:
		kit.box(Vector3(0, 0.6 + i * 0.45, 0), Vector3(1.0, 0.12, 0.24), TRIM, 0.0, Basis(Vector3.UP, i * 0.7))
	_spinner = MeshKit.instance(kit.finish())
	_spinner.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_spinner)


func _add_light(at: Vector3, color: Color, energy: float, reach: float, parent: Node3D) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	parent.add_child(light)
