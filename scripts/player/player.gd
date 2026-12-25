class_name Player
extends CharacterBody3D
## You, on foot. Stays standing here while you command from above.

const EYE_HEIGHT: float = 1.65
const LOOK_SCALE: float = 0.0022
const LOOK_LIMIT: float = 1.5

## False while the camera is overhead, so the body stays put.
var in_control: bool = true
var look_yaw: float = 0.0
var look_pitch: float = 0.0
var walked: float = 0.0

var _tuning: Tuning
var _settings: Settings
var _model: MeshInstance3D


func setup(tuning: Tuning, settings: Settings) -> void:
	_tuning = tuning
	_settings = settings
	collision_layer = 4
	collision_mask = VerathPatch.LAYER_GROUND | VerathPatch.LAYER_SOLID
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.4
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	_model = MeshKit.instance(_build_model())
	add_child(_model)
	var ring := Marker.ring(0.75, 0.95, Color(1.0, 0.55, 0.15))
	ring.position.y = 0.2
	_model.add_child(ring)
	set_body_visible(false)


func eye_transform() -> Transform3D:
	var facing := Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, look_pitch)
	return Transform3D(facing, get_global_transform_interpolated().origin + Vector3(0, EYE_HEIGHT, 0))


func set_body_visible(show_body: bool) -> void:
	_model.visible = show_body


func look(motion: Vector2) -> void:
	var amount := LOOK_SCALE * _settings.mouse_sensitivity
	look_yaw = wrapf(look_yaw - motion.x * amount, -PI, PI)
	look_pitch = clampf(look_pitch - motion.y * amount, -LOOK_LIMIT, LOOK_LIMIT)


func _physics_process(delta: float) -> void:
	var wish := Vector2.ZERO
	if in_control:
		wish = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		if is_on_floor() and Input.is_action_just_pressed(&"jump"):
			velocity.y = _tuning.jump_speed
	var direction := Basis(Vector3.UP, look_yaw) * Vector3(wish.x, 0, wish.y)
	var speed := _tuning.sprint_speed if Input.is_action_pressed(&"sprint") else _tuning.walk_speed
	var grip := _tuning.ground_grip if is_on_floor() else _tuning.air_grip
	var flat := Vector3(velocity.x, 0, velocity.z).lerp(direction * speed, 1.0 - exp(-grip * delta))
	velocity = Vector3(flat.x, velocity.y, flat.z)
	if not is_on_floor():
		velocity.y -= _tuning.gravity * delta
	_model.rotation.y = look_yaw
	var before := global_position
	move_and_slide()
	walked += Vector2(global_position.x - before.x, global_position.z - before.z).length()


func _build_model() -> ArrayMesh:
	var suit := Color(0.85, 0.50, 0.18)
	var dark := Color(0.18, 0.18, 0.24)
	var kit := MeshKit.new()
	kit.ball(Vector3(0, 1.1, 0), Vector3(0.62, 0.85, 0.42), suit)
	kit.ball(Vector3(0, 1.68, 0), Vector3(0.44, 0.46, 0.46), Color(0.9, 0.9, 0.92), 0.0, 10)
	kit.ball(Vector3(0, 1.69, -0.12), Vector3(0.34, 0.24, 0.30), Color(0.35, 0.95, 0.80), 0.6, 10)
	kit.box(Vector3(0, 1.15, 0.27), Vector3(0.42, 0.55, 0.22), dark)
	for side: float in [-1.0, 1.0]:
		kit.post(Vector3(side * 0.16, 0.4, 0), 0.10, 0.13, 0.8, dark)
		kit.post(Vector3(side * 0.38, 1.08, 0), 0.07, 0.10, 0.65, suit.darkened(0.15), 0.0, Basis(Vector3.BACK, side * 0.18))
	return kit.finish()
