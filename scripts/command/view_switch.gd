class_name ViewSwitch
extends Node3D
## One camera for both views. `blend` slides from 0 (your eyes) to 1 (overhead),
## so pressing the key again halfway simply turns it around.

signal view_changed(overhead: bool)

## How far the camera moves before the planet is gathered around it again.
const GATHER_EVERY: float = 10.0

var overhead: bool = false
var blend: float = 0.0
var camera: Camera3D
## True while the mouse wheel is held in to turn the overhead camera.
var turning: bool = false

var _tuning: Tuning
var _settings: Settings
var _player: Player
var _world: VerathPatch
var _focus: Vector3
var _yaw: float = 0.0
var _tilt: float
var _zoom: float
var _held_at: Vector2
var _zoom_wanted: float


func setup(tuning: Tuning, settings: Settings, player: Player, world: VerathPatch) -> void:
	_tuning = tuning
	_settings = settings
	_player = player
	_world = world
	_zoom = tuning.zoom_start
	_tilt = tuning.overhead_tilt_degrees
	_zoom_wanted = _zoom
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera = Camera3D.new()
	camera.far = 600.0
	camera.near = 0.06
	add_child(camera)
	camera.make_current()
	_place_camera()


func toggle() -> void:
	stop_turning()
	overhead = not overhead
	if overhead and blend <= 0.0:
		_focus = _player.global_position
		_yaw = _player.look_yaw
	_player.in_control = not overhead
	view_changed.emit(overhead)


## Hides the pointer and lets the mouse turn the camera instead.
func start_turning() -> void:
	if not overhead or turning:
		return
	_held_at = get_viewport().get_mouse_position()
	turning = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Gives the pointer back right where it was.
func stop_turning() -> void:
	if not turning:
		return
	turning = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().warp_mouse(_held_at)


## Sideways turns. Up swoops low, down climbs to look straight down, the same way
## around as looking up and down on foot.
func turn(motion: Vector2) -> void:
	var amount := Player.LOOK_SCALE * _settings.mouse_sensitivity * _tuning.drag_turn
	_yaw = wrapf(_yaw - motion.x * amount, -PI, PI)
	_tilt = clampf(_tilt + rad_to_deg(motion.y * amount), _tuning.tilt_lowest_degrees, _tuning.tilt_highest_degrees)


## Where on the screen you are aiming: the pointer from above, the middle on foot.
func aim_point() -> Vector2:
	if not overhead:
		return get_viewport().get_visible_rect().size * 0.5
	return _held_at if turning else get_viewport().get_mouse_position()


func find_player() -> void:
	_focus = _player.global_position


## The ground in the middle of the overhead view.
func looking_at() -> Vector3:
	return _focus


func heading() -> float:
	return _yaw


## Moves the view a whole number of laps, together with everything else.
func shift(by: Vector3) -> void:
	_focus += by
	camera.global_position += by


## Turns the view along with you when you walk over a pole.
func cross_pole(at_x: float, side: float) -> void:
	_yaw = wrapf(_yaw + PI, -PI, PI)
	var spot := Loop.over_pole(Vector2(_focus.x, _focus.z), at_x, side)
	_focus = Vector3(spot.x, _focus.y, spot.y)
	_place_camera()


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
	var step := Basis(Vector3.UP, _yaw) * Vector3(wish.x, 0, wish.y) * _tuning.pan_speed * _zoom * delta
	# You can't command from above what the storm at a pole hides.
	var wanted := _world.on_ground(_focus.x + step.x, clampf(_focus.z + step.z, -Loop.ice, Loop.ice))
	_focus = Vector3(wanted.x, lerpf(_focus.y, wanted.y, 1.0 - exp(-5.0 * delta)), wanted.z)


func _place_camera() -> void:
	var from := _player.eye_transform()
	var tilt := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, -deg_to_rad(_tilt))
	var to := Transform3D(tilt, _focus + tilt.z * _zoom)
	# Ride over hills instead of going through them, still looking at the same spot.
	var floor_height := _world.height_at(to.origin.x, to.origin.z) + _tuning.camera_clearance
	if to.origin.y < floor_height:
		to.origin.y = floor_height
		to = to.looking_at(_focus, Vector3.UP)
	var slide := smoothstep(0.0, 1.0, blend)
	var rise := smoothstep(0.0, 0.85, blend)
	var spot := from.origin.lerp(to.origin, slide)
	spot.y = lerpf(from.origin.y, to.origin.y, rise)
	var facing := from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), slide)
	camera.global_transform = Transform3D(Basis(facing), spot)
	if Vector2(spot.x - _world.center.x, spot.z - _world.center.z).length() > GATHER_EVERY:
		_world.gather(spot)
	_world.weather(spot.z)
	camera.fov = lerpf(_tuning.first_person_fov, _tuning.overhead_fov, slide)
	_player.set_body_visible(blend > 0.12)
	_world.set_treetop_fade(slide * _tuning.treetop_fade)
