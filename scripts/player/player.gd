class_name Player
extends CharacterBody3D
## You, on foot. Stays standing here while you command from above, and can be hurt there.

signal hurt(from: Vector3)
signal went_down
signal woke_up

const RADIUS: float = 0.4
const EYE_HEIGHT: float = 1.65
const DOWN_EYE_HEIGHT: float = 0.4
const CHEST_HEIGHT: float = 1.1
const LOOK_SCALE: float = 0.0022
const LOOK_LIMIT: float = 1.5

## False while the camera is overhead, so the body stays put.
var in_control: bool = true
var look_yaw: float = 0.0
var look_pitch: float = 0.0
var walked: float = 0.0
## How far you have come each way since the last full lap of the planet, as if you had not
## been turned around at the poles.
var trip: Vector2 = Vector2.ZERO
## True after going over one pole and not yet another.
var trip_turned: bool = false
var health: float
## Knocked out, waiting to wake up at the base.
var down: bool = false
var wakes_in: float = 0.0

var _tuning: Tuning
var _settings: Settings
var _model: MeshInstance3D
var _eye: float = EYE_HEIGHT
var _since_hurt: float = INF
var _safe_for: float = 0.0


func setup(tuning: Tuning, settings: Settings) -> void:
	_tuning = tuning
	_settings = settings
	health = tuning.player_health
	add_to_group(VerathPatch.LOOPS)
	collision_layer = VerathPatch.LAYER_PLAYER
	collision_mask = VerathPatch.LAYER_GROUND | VerathPatch.LAYER_SOLID
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.4
	var capsule := CapsuleShape3D.new()
	capsule.radius = RADIUS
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
	# Right after a move around the planet the engine still hands out the old place for a frame.
	var here := get_global_transform_interpolated().origin
	if here.distance_squared_to(position) > 25.0:
		here = position
	return Transform3D(facing, here + Vector3(0, _eye, 0))


func set_body_visible(show_body: bool) -> void:
	_model.visible = show_body


func chest() -> Vector3:
	return global_position + Vector3(0, CHEST_HEIGHT, 0)


func take_hit(amount: float, from: Vector3) -> void:
	if down or _safe_for > 0.0:
		return
	health = maxf(0.0, health - amount)
	_since_hurt = 0.0
	hurt.emit(from)
	if health <= 0.0:
		down = true
		wakes_in = _tuning.wake_after
		_model.rotation.x = -PI * 0.5
		_model.position.y = 0.3
		went_down.emit()


## Puts you back on your feet somewhere safe.
func wake_at(spot: Vector3) -> void:
	down = false
	health = _tuning.player_health
	_safe_for = _tuning.wake_safe_time
	_since_hurt = INF
	velocity = Vector3.ZERO
	trip = Vector2.ZERO
	trip_turned = false
	position = spot + Vector3(0, 0.1, 0)
	_model.rotation.x = 0.0
	_model.position.y = 0.0
	_eye = EYE_HEIGHT
	reset_physics_interpolation()


func look(motion: Vector2) -> void:
	var amount := LOOK_SCALE * _settings.mouse_sensitivity
	look_yaw = wrapf(look_yaw - motion.x * amount, -PI, PI)
	look_pitch = clampf(look_pitch - motion.y * amount, -LOOK_LIMIT, LOOK_LIMIT)


func _process(delta: float) -> void:
	_eye = lerpf(_eye, DOWN_EYE_HEIGHT if down else EYE_HEIGHT, 1.0 - exp(-7.0 * delta))


func _physics_process(delta: float) -> void:
	_mend(delta)
	var wish := Vector2.ZERO
	if in_control and not down:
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
	var gone := Vector2(global_position.x - before.x, global_position.z - before.z)
	walked += gone.length()
	trip += -gone if trip_turned else gone


## You went over a pole, where everything makes a half turn.
func turned() -> void:
	look_yaw = wrapf(look_yaw + PI, -PI, PI)
	velocity = Vector3(-velocity.x, velocity.y, -velocity.z)
	trip_turned = not trip_turned
	_model.rotation.y = look_yaw
	rotation.y = 0.0


func _mend(delta: float) -> void:
	_safe_for -= delta
	if down:
		wakes_in -= delta
		if wakes_in <= 0.0:
			woke_up.emit()
		return
	_since_hurt += delta
	if _since_hurt >= _tuning.heal_after:
		health = minf(_tuning.player_health, health + _tuning.heal_per_second * delta)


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
