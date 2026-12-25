class_name Shot
extends Node3D
## Something that flies and hits: a Scout's bolt or a launcher shell.

signal landed(spot: Vector3, thing: Object)

const LIFE: float = 6.0

var _velocity: Vector3
var _drop: float
var _layers: int
var _age: float = 0.0


func setup(from: Vector3, velocity: Vector3, drop: float, layers: int, look: Mesh) -> void:
	_velocity = velocity
	_drop = drop
	_layers = layers
	position = from
	add_to_group(VerathPatch.LOOPS)
	var model := MeshKit.instance(look)
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(model)
	_face()
	reset_physics_interpolation()


## Checks the whole stretch flown each step, so a fast shot can't skip through a wall.
func _physics_process(delta: float) -> void:
	_age += delta
	_velocity.y -= _drop * delta
	var next := position + _velocity * delta
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(position, next, _layers))
	if not hit.is_empty():
		landed.emit(hit["position"], hit["collider"])
		queue_free()
	elif _age > LIFE:
		queue_free()
	else:
		position = next
		_face()


func _face() -> void:
	if absf(_velocity.normalized().y) < 0.99:
		look_at_from_position(position, position + _velocity)


## It went over a pole, where everything makes a half turn.
func turned() -> void:
	_velocity = Vector3(-_velocity.x, _velocity.y, -_velocity.z)
