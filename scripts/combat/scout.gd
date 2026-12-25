class_name Scout
extends Raider
## A Remnant Scout: a fast, weak hunting machine. It strafes, works its way behind you,
## glows for a moment, then fires a short burst. A few, with yellow eyes, go for your
## turrets and drills instead, and turn on you once those are gone.

const BODY_RADIUS: float = 0.7
const EYE := Color(1.0, 0.16, 0.12)
const BASE_EYE := Color(1.0, 0.82, 0.15)
const CALM_EYE := Color(0.75, 0.85, 1.0)

enum Mode { REST, WARN, FIRE }

var mode: Mode = Mode.REST
## True while it has a clear shot at what it hunts.
var sees_you: bool = false
## The building it is after. Null when it is after you.
var prey: Building

## Where on the circle around you it wants to be, measured from the way you face.
var _place: float
var _outpost: Outpost
var _phase: float
var _timer: float
var _shots_left: int = 0
var _blind_for: float = 0.0
var _look_in: float = 0.0
var _age: float = 0.0
var _model: MeshInstance3D
var _eye: MeshInstance3D


func setup(tuning: Tuning, world: VerathPatch, player: Player, fight: Fight, number: int, spot: Vector3) -> void:
	_prepare(tuning, world, player, fight, tuning.scout_health, BODY_RADIUS)
	# Even ones circle behind you, odd ones strafe in front.
	var side := 1.0 if number % 4 < 2 else -1.0
	_place = (PI - 0.6 if number % 2 == 0 else 0.55) * side
	_phase = number * 1.9
	_timer = randf_range(0.6, tuning.scout_rest_max)
	_model = MeshKit.instance(_build_model())
	add_child(_model)
	_eye = MeshKit.instance(_eye_mesh(EYE))
	_model.add_child(_eye)
	position = spot + Vector3(0, tuning.scout_hover, 0)
	reset_physics_interpolation()


func _on_mood() -> void:
	mode = Mode.REST
	_timer = randf_range(0.6, _tuning.scout_rest_max)
	_blind_for = 0.0
	_eye.mesh = _eye_mesh(CALM_EYE if calm else EYE)


## Drifts in a slow circle around its place, looking the way it goes.
func _keep_watch(delta: float) -> void:
	_age += delta
	var around := Vector2.from_angle(_age * 0.35 + _phase) * 3.0
	var to_place := _flat_to(home + Vector3(around.x, 0, around.y))
	var far := to_place.length()
	_fly(to_place / maxf(far, 0.01), minf(far * 1.2, _tuning.scout_speed * 0.6), _tuning.scout_hover, delta)
	if Vector2(velocity.x, velocity.z).length() > 0.3:
		rotation.y = lerp_angle(rotation.y, atan2(-velocity.x, -velocity.z), 1.0 - exp(-4.0 * delta))
	_model.rotation.z = lerpf(_model.rotation.z, 0.0, 1.0 - exp(-8.0 * delta))
	_model.position.y = sin(_age * 2.0 + _phase) * 0.1
	_eye.scale = Vector3.ONE


func go_for_base(outpost: Outpost) -> void:
	_outpost = outpost
	_eye.mesh = _eye_mesh(BASE_EYE)
	_choose_prey()


func _eye_mesh(color: Color) -> ArrayMesh:
	return MeshKit.new().ball(Vector3(0, 0, -0.52), Vector3.ONE * 0.34, color, 1.0, 10).finish()


## The nearest turret or drill. With none left it hunts you like the rest.
func _choose_prey() -> void:
	prey = null
	var nearest := INF
	for state: BuildingState in _outpost.buildings:
		if state.kind != Blueprint.TURRET and state.kind != Blueprint.DRILL:
			continue
		var building := _outpost.buildings[state]
		var away := _flat_to(building.position).length()
		if away < nearest:
			nearest = away
			prey = building
	if prey == null:
		_outpost = null
		_eye.mesh = _eye_mesh(EYE)


## The middle of what it shoots at.
func _aim() -> Vector3:
	return Loop.near(prey.position + Vector3(0, 1.0, 0) if is_instance_valid(prey) else _player.chest(), position)


func _pushed(push: Vector3) -> void:
	velocity += push


func _act(delta: float) -> void:
	_age += delta
	_look_around(delta)
	_move(delta)
	_shoot(delta)
	_pose(delta)


func _look_around(delta: float) -> void:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.15
		if _outpost != null:
			_choose_prey()
		var line := PhysicsRayQueryParameters3D.create(position, _aim(), VerathPatch.LAYER_GROUND | VerathPatch.LAYER_SOLID)
		var hit := get_world_3d().direct_space_state.intersect_ray(line)
		sees_you = hit.is_empty() or (prey != null and hit["collider"] == prey)
	var near := _flat_to(_aim()).length() < _tuning.scout_sight
	# Climb for a better look, and stay up a moment after finding one.
	if near and not sees_you:
		_blind_for = minf(_blind_for + delta, _tuning.scout_climb_after + 2.0)
	else:
		_blind_for = maxf(0.0, _blind_for - delta)


func _move(delta: float) -> void:
	var to_you := _flat_to(_aim())
	var distance := maxf(to_you.length(), 0.01)
	var inward := to_you / distance
	var wish := inward
	var top_speed := _tuning.scout_speed
	if distance < _tuning.scout_circle * 1.7:
		top_speed = _tuning.scout_circle_speed
		var facing := Vector2(-sin(_player.look_yaw), -cos(_player.look_yaw))
		var gap := wrapf(facing.angle() + _place - (-inward).angle(), -PI, PI)
		var around := clampf(gap * 2.0, -1.0, 1.0)
		if prey != null or absf(gap) < 0.5:
			around = sin(_age * 1.6 + _phase)
		wish = (-inward).rotated(PI * 0.5) * around + inward * clampf((distance - _tuning.scout_circle) / 3.0, -1.0, 1.0)
	for other: Raider in _fight.raiders:
		var apart := Vector2(position.x - other.position.x, position.z - other.position.z)
		if other != self and apart.length() < 3.0:
			wish += apart.normalized() * 0.7
	var hover := _tuning.scout_climb if _blind_for >= _tuning.scout_climb_after else _tuning.scout_hover
	_fly(wish, minf(wish.length(), 1.0) * top_speed, hover, delta)


## Flies this way over the ground, around what is in the way.
func _fly(wish: Vector2, speed: float, hover: float, delta: float) -> void:
	if speed > 0.1:
		var way := Vector3(wish.x, 0, wish.y).normalized()
		var steered := _world.steer(position, way, 6.0, BODY_RADIUS)
		wish = Vector2(steered.x, steered.z) * speed
	else:
		wish = Vector2.ZERO
	var flat := Vector2(velocity.x, velocity.z).move_toward(wish, _tuning.scout_acceleration * delta)
	var ahead := position + velocity * 0.25
	var ground := maxf(_world.height_at(position.x, position.z), _world.height_at(ahead.x, ahead.z))
	var rise := clampf((ground + hover - position.y) * 5.0, -8.0, 8.0)
	velocity = Vector3(flat.x, rise, flat.y)
	move_and_slide()


func _shoot(delta: float) -> void:
	_timer -= delta
	if _player.down and prey == null:
		mode = Mode.REST
		_timer = maxf(_timer, 0.8)
		return
	if _timer > 0.0:
		return
	match mode:
		Mode.REST:
			if sees_you and _flat_to(_aim()).length() < _tuning.scout_sight and _fight.may_fire(prey != null):
				mode = Mode.WARN
				_timer = _tuning.scout_warn_time
				_fight.sounds.play_at(&"warn", position, -6.0)
		Mode.WARN:
			mode = Mode.FIRE
			_shots_left = _tuning.scout_burst
		Mode.FIRE:
			_fight.fire_bolt(self, _aim())
			_shots_left -= 1
			_timer = _tuning.scout_burst_gap
			if _shots_left <= 0:
				mode = Mode.REST
				_timer = randf_range(_tuning.scout_rest_min, _tuning.scout_rest_max)


func _pose(delta: float) -> void:
	var to_you := _aim() - position
	rotation.y = lerp_angle(rotation.y, atan2(-to_you.x, -to_you.z), 1.0 - exp(-9.0 * delta))
	var sideways := velocity.dot(global_basis.x) / _tuning.scout_speed
	_model.rotation.z = lerpf(_model.rotation.z, -sideways * 0.45, 1.0 - exp(-8.0 * delta))
	_model.position.y = sin(_age * 3.0 + _phase) * 0.07
	var glow := 1.0 if mode == Mode.REST else 1.9 + 0.3 * sin(_age * 50.0)
	_eye.scale = Vector3(glow, glow, 1.0)


func _build_model() -> ArrayMesh:
	var plate := Color(0.34, 0.33, 0.38)
	var dark := Color(0.13, 0.12, 0.16)
	var mark := Color(0.72, 0.10, 0.12)
	var kit := MeshKit.new()
	kit.ball(Vector3(0, 0, 0), Vector3(0.75, 0.62, 1.15), dark, 0.0, 6)
	kit.box(Vector3(0, 0.27, 0.08), Vector3(0.55, 0.16, 0.95), plate, 0.0, Basis(Vector3.RIGHT, 0.12))
	kit.box(Vector3(0, 0.37, 0.15), Vector3(0.14, 0.08, 0.8), mark, 0.25, Basis(Vector3.RIGHT, 0.12))
	for side: float in [-1.0, 1.0]:
		var tilt := Basis(Vector3.BACK, side * 0.5) * Basis(Vector3.UP, side * 0.45)
		kit.box(Vector3(side * 0.72, 0.18, 0.2), Vector3(0.95, 0.07, 0.42), plate, 0.0, tilt)
		kit.box(Vector3(side * 1.1, 0.38, 0.38), Vector3(0.12, 0.34, 0.5), mark)
		kit.post(Vector3(side * 0.36, -0.2, -0.45), 0.07, 0.05, 0.75, plate, 0.0, Basis(Vector3.RIGHT, -PI * 0.5))
	kit.post(Vector3(0, 0, 0.62), 0.24, 0.17, 0.22, Color(1.0, 0.35, 0.15), 0.9, Basis(Vector3.RIGHT, PI * 0.5))
	return kit.finish()
