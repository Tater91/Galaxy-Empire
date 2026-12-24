class_name ViewSwitch
extends Node3D
## One camera for both views. `blend` slides from 0 (your eyes) to 1 (overhead),
## so pressing the key again halfway simply turns it around.

signal view_changed(overhead: bool)

var overhead: bool = false
var blend: float = 0.0
var camera: Camera3D

var _tuning: Tuning
var _settings: Settings
var _player: Player
var _world: VerathPatch
var _focus: Vector3
var _yaw: float = 0.0
var _zoom: float
var _zoom_wanted: float


func setup(tuning: Tuning, settings: Settings, player: Player, world: VerathPatch) -> void:
	_tuning = tuning
	_settings = settings
	_player = player
	_world = world
	_zoom = tuning.zoom_start
	_zoom_wanted = _zoom
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera = Camera3D.new()
	camera.far = 600.0
	camera.near = 0.06
	add_child(camera)
	camera.make_current()
	_place_camera()


func toggle() -> void:
	overhead = not overhead
	if overhead and blend <= 0.0:
		_focus = _player.global_position
		_yaw = _player.look_yaw
	_player.in_control = not overhead
	view_changed.emit(overhead)


func find_player() -> void:
	_focus = _player.global_position


func zoom(steps: float) -> void:
	_zoom_wanted = clampf(_zoom_wanted * (1.0 + steps * _tuning.zoom_step), _tuning.zoom_min, _tuning.zoom_max)


func _process(delta: float) -> void:
	blend = move_toward(blend, 1.0 if overhead else 0.0, delta / maxf(_settings.lift_time, 0.05))
	if overhead:
		_slide(delta)
	_zoom = lerpf(_zoom, _zoom_wanted, 1.0 - exp(-12.0 * delta))
	_place_camera()


func _slide(delta: float) -> void:
	var wish := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	_yaw += Input.get_axis(&"turn_right", &"turn_left") * deg_to_rad(_tuning.turn_speed_degrees) * delta
	var step := Basis(Vector3.UP, _yaw) * Vector3(wish.x, 0, wish.y) * _tuning.pan_speed * _zoom * delta
	var wanted := _world.keep_inside(_focus + step)
	_focus = Vector3(wanted.x, lerpf(_focus.y, wanted.y, 1.0 - exp(-5.0 * delta)), wanted.z)


func _place_camera() -> void:
	var from := _player.eye_transform()
	var tilt := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, -deg_to_rad(_tuning.overhead_tilt_degrees))
	var to := Transform3D(tilt, _focus + tilt.z * _zoom)
	var slide := smoothstep(0.0, 1.0, blend)
	var rise := smoothstep(0.0, 0.85, blend)
	var spot := from.origin.lerp(to.origin, slide)
	spot.y = lerpf(from.origin.y, to.origin.y, rise)
	var facing := from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), slide)
	camera.global_transform = Transform3D(Basis(facing), spot)
	camera.fov = lerpf(_tuning.first_person_fov, _tuning.overhead_fov, slide)
	_player.set_body_visible(blend > 0.12)
	_world.set_treetop_fade(slide * _tuning.treetop_fade)
