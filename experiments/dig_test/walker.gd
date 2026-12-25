class_name Walker
extends CharacterBody3D
## The same body and speeds as the player in the real game.

const EYE_HEIGHT: float = 1.65
const LAYER_BLOCK: int = 2

var look_yaw: float = 0.0
var look_pitch: float = 0.0
var wish: Vector2 = Vector2.ZERO
var speed: float = 5.5
var jump: bool = false


func _init() -> void:
	collision_layer = 4
	collision_mask = DigGround.LAYER_GROUND | LAYER_BLOCK
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.4
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)


func _physics_process(delta: float) -> void:
	var direction := Basis(Vector3.UP, look_yaw) * Vector3(wish.x, 0, wish.y)
	var grip := 12.0 if is_on_floor() else 2.5
	var flat := Vector3(velocity.x, 0, velocity.z).lerp(direction * speed, 1.0 - exp(-grip * delta))
	velocity = Vector3(flat.x, velocity.y, flat.z)
	if is_on_floor():
		if jump:
			velocity.y = 7.0
	else:
		velocity.y -= 19.0 * delta
	jump = false
	move_and_slide()
