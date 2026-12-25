class_name Drone
extends Node3D
## A hovering helper that goes where it is told, whichever view you are in.

signal arrived

const ARRIVE_DISTANCE: float = 0.35
const GIVE_UP_AFTER: float = 2.5

const RING_CHOSEN := Color(0.35, 1.0, 0.75)
const RING_IDLE := Color(1.0, 1.0, 1.0, 0.55)

## Picked by the player.
var selected: bool = false:
	set(value):
		selected = value
		_update_ring()
## Seen from overhead, where a small drone needs a ring to be easy to find.
var from_above: bool = false:
	set(value):
		from_above = value
		_update_ring()
var has_order: bool = false
var order_spot: Vector3

var _tuning: Tuning
var _world: VerathPatch
var _velocity: Vector3 = Vector3.ZERO
var _age: float = 0.0
var _closest: float = INF
var _stuck_for: float = 0.0
var _model: MeshInstance3D
var _ring: MeshInstance3D


func setup(tuning: Tuning, world: VerathPatch, spot: Vector3) -> void:
	_tuning = tuning
	_world = world
	position = spot + Vector3(0, tuning.drone_hover_height, 0)
	_model = MeshKit.instance(_build_model())
	add_child(_model)
	_ring = Marker.ring(1.25, 1.45, RING_IDLE)
	add_child(_ring)
	_update_ring()


## Sends the drone to a spot. Returns the spot it will really go to.
func order_move(spot: Vector3) -> Vector3:
	order_spot = _world.clear_spot(spot, _tuning.drone_radius)
	has_order = true
	_closest = INF
	_stuck_for = 0.0
	return order_spot


func _physics_process(delta: float) -> void:
	_age += delta
	var wanted := Vector3.ZERO
	if has_order:
		var to_go := Vector3(order_spot.x - position.x, 0, order_spot.z - position.z)
		var distance := to_go.length()
		if distance < _closest - 0.05:
			_closest = distance
			_stuck_for = 0.0
		else:
			_stuck_for += delta
		if distance < ARRIVE_DISTANCE or _stuck_for > GIVE_UP_AFTER:
			has_order = false
			arrived.emit()
		else:
			var speed := minf(_tuning.drone_speed, sqrt(2.0 * _tuning.drone_acceleration * 0.6 * distance))
			wanted = _steer(to_go / distance, distance) * speed
	_velocity = _velocity.move_toward(wanted, _tuning.drone_acceleration * delta)
	position += _velocity * delta
	_push_out_of_obstacles()
	var ahead := position + _velocity * 0.25
	var floor_height := maxf(_world.height_at(position.x, position.z), _world.height_at(ahead.x, ahead.z))
	position.y = lerpf(position.y, floor_height + _tuning.drone_hover_height, 1.0 - exp(-6.0 * delta))
	_pose(delta)


## Bends the path sideways around whatever is in the way.
func _steer(direction: Vector3, distance: float) -> Vector3:
	var result := Vector2(direction.x, direction.z)
	var forward := result
	for thing: Vector3 in _world.obstacles:
		var offset := Vector2(thing.x - position.x, thing.y - position.z)
		var gap := thing.z + _tuning.drone_radius + 0.4
		var along := offset.dot(forward)
		if along < 0.0 or along > minf(6.0, distance) + gap:
			continue
		var across := offset.dot(forward.orthogonal())
		if absf(across) >= gap:
			continue
		var side := -1.0 if across > 0.0 else 1.0
		var closeness := 1.0 - clampf((offset.length() - gap) / 6.0, 0.0, 1.0)
		result += forward.orthogonal() * side * closeness * 1.8
	result = result.normalized()
	return Vector3(result.x, 0, result.y)


func _push_out_of_obstacles() -> void:
	for thing: Vector3 in _world.obstacles:
		var away := Vector2(position.x - thing.x, position.z - thing.y)
		var needed := thing.z + _tuning.drone_radius * 0.8
		var distance := away.length()
		if distance < needed and distance > 0.001:
			away *= needed / distance
			position.x = thing.x + away.x
			position.z = thing.y + away.y


func _pose(delta: float) -> void:
	_model.position.y = sin(_age * 2.2) * 0.08
	if _velocity.length() > 0.5:
		rotation.y = lerp_angle(rotation.y, atan2(-_velocity.x, -_velocity.z), 1.0 - exp(-7.0 * delta))
	var lean := _velocity.length() / _tuning.drone_speed * 0.3
	_model.rotation.x = lerpf(_model.rotation.x, -lean, 1.0 - exp(-6.0 * delta))
	_ring.global_position = _world.on_ground(position.x, position.z) + Vector3(0, 0.25, 0)


func _update_ring() -> void:
	if _ring == null:
		return
	_ring.visible = selected or from_above
	(_ring.material_override as StandardMaterial3D).albedo_color = RING_CHOSEN if selected else RING_IDLE


func _build_model() -> ArrayMesh:
	var shell := Color(0.88, 0.90, 0.94)
	var dark := Color(0.52, 0.55, 0.64)
	var kit := MeshKit.new()
	kit.ball(Vector3.ZERO, Vector3(0.95, 0.5, 1.2), shell, 0.0, 12)
	kit.ball(Vector3(0, 0.0, -0.48), Vector3(0.36, 0.24, 0.36), Color(0.30, 0.95, 1.0), 1.0, 10)
	kit.box(Vector3(0, 0.22, 0.25), Vector3(0.16, 0.16, 0.6), Color(0.85, 0.50, 0.18))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.box(Vector3(x * 0.5, 0.05, z * 0.42), Vector3(0.55, 0.07, 0.10), dark, 0.0, Basis(Vector3.UP, -x * z * 0.6))
			kit.post(Vector3(x * 0.78, 0.06, z * 0.62), 0.30, 0.30, 0.10, dark)
			kit.post(Vector3(x * 0.78, -0.01, z * 0.62), 0.22, 0.22, 0.06, Color(0.30, 0.95, 1.0), 0.8)
	return kit.finish()
