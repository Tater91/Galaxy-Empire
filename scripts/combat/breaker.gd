class_name Breaker
extends Raider
## A Remnant Breaker: slow, heavy, and armored everywhere but the core on its back.
## Grinds toward your smelter and smashes whatever stands in the way.

const BODY_RADIUS: float = 1.35
const RIDE_HEIGHT: float = 1.45
const CORE := Color(1.0, 0.50, 0.12)
## How squarely it must face something before it can hit it.
const FACING: float = 0.7
const SLAM_WARN: float = 0.7

var outpost: Outpost
## What it is about to hit. Null when it is only walking.
var victim: Building
## Set on a guard: it comes for you and not for your smelter.
var after_you: bool = false

var _wants_you: bool = false
var _look_in: float = 0.0
var _slam_in: float = 0.0
var _raised: float = 0.0
var _stuck_for: float = 0.0
var _dodge: float = 0.0
var _age: float = 0.0
var _arms: Node3D


func setup(tuning: Tuning, world: VerathPatch, player: Player, fight: Fight, new_outpost: Outpost, spot: Vector3) -> void:
	_prepare(tuning, world, player, fight, tuning.breaker_health, BODY_RADIUS)
	outpost = new_outpost
	add_child(MeshKit.instance(_build_model()))
	_arms = Node3D.new()
	_arms.add_child(MeshKit.instance(_build_arms()))
	_arms.position = Vector3(0, 0.35, -0.7)
	add_child(_arms)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 0.2, 1.7)
	light.light_color = CORE
	light.light_energy = 1.6
	light.omni_range = 4.0
	add_child(light)
	position = spot + Vector3(0, RIDE_HEIGHT, 0)
	var way := _flat_to(player.position)
	rotation.y = atan2(-way.x, -way.y)
	reset_physics_interpolation()


func _on_mood() -> void:
	victim = null
	_wants_you = false
	_raised = 0.0
	after_you = true


func hunt() -> void:
	rouse()
	after_you = false


## Walks back to its place if it has left it, then stands there.
func _keep_watch(delta: float) -> void:
	var way := _flat_to(home)
	var far := way.length()
	if far > 1.5:
		way = Vector2(way.x, way.y) / far
		var steered := _world.steer(position, Vector3(way.x, 0, way.y), minf(6.0, far), BODY_RADIUS)
		way = Vector2(steered.x, steered.z).rotated(_dodge)
		var turn := wrapf(atan2(-way.x, -way.y) - rotation.y, -PI, PI)
		rotation.y += clampf(turn, -_tuning.breaker_turn * delta, _tuning.breaker_turn * delta)
		_move(delta, maxf(0.0, cos(turn)))
	else:
		_move(delta, 0.0)
	_arms.rotation.x = lerpf(_arms.rotation.x, 0.0, 1.0 - exp(-9.0 * delta))


## Whether a hit from this spot lands on the glowing core.
func is_core(spot: Vector3) -> bool:
	return spot.is_finite() and (to_local(spot) / BODY_RADIUS).z > 0.7


func _share_taken(spot: Vector3, blast: bool) -> float:
	return 1.0 if blast or is_core(spot) else _tuning.breaker_armor_lets_in


func _act(delta: float) -> void:
	_age += delta
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.2
		_look_around()
	var way := _way_to_go()
	var turn := wrapf(atan2(-way.x, -way.y) - rotation.y, -PI, PI)
	rotation.y += clampf(turn, -_tuning.breaker_turn * delta, _tuning.breaker_turn * delta)
	var busy := _wants_you or victim != null
	_slam(delta, busy and absf(turn) < FACING)
	_move(delta, 0.0 if busy else maxf(0.0, cos(turn)))
	_arms.rotation.x = lerpf(_arms.rotation.x, 0.9 * _raised, 1.0 - exp(-(9.0 if _raised > 0.0 else 26.0) * delta))


## Picks what to hit: you if you stand right by it, else whatever is in the way.
func _look_around() -> void:
	_wants_you = not _player.down and _flat_to(_player.position).length() < _tuning.breaker_reach + BODY_RADIUS
	victim = null
	var here := Vector2(position.x, position.z)
	var goal := _goal()
	var ahead := _flat_to(goal.position if goal != null else _player.position).normalized()
	var nearest := _tuning.breaker_reach + BODY_RADIUS
	for state: BuildingState in outpost.buildings:
		var building := outpost.buildings[state]
		var gap := outpost.gap_to(state, here)
		var in_way := building == goal or _flat_to(building.position).normalized().dot(ahead) > 0.45
		if in_way and gap < nearest:
			nearest = gap
			victim = building


## The nearest smelter, or the nearest building once there are none. Nothing if it wants you.
func _goal() -> Building:
	if after_you:
		return null
	var best: Building = null
	var best_score := INF
	for state: BuildingState in outpost.buildings:
		var building := outpost.buildings[state]
		var score := _flat_to(building.position).length() + (0.0 if state.kind == Blueprint.SMELTER else 1000.0)
		if score < best_score:
			best = building
			best_score = score
	return best


func _way_to_go() -> Vector2:
	if _wants_you:
		return _flat_to(_player.position)
	if is_instance_valid(victim):
		return _flat_to(victim.position)
	var goal := _goal()
	var to_goal := _flat_to(goal.position if goal != null else _player.position)
	var way := to_goal.normalized()
	# Steers around trees and rocks, but not buildings. Those it goes through.
	var steered := _world.steer(position, Vector3(way.x, 0, way.y), minf(6.0, to_goal.length()), BODY_RADIUS, _in_its_way())
	return Vector2(steered.x, steered.z).rotated(_dodge)


func _in_its_way() -> Array[Vector3]:
	var things := outpost.nature().duplicate()
	for part: Node in get_tree().get_nodes_in_group(RemnantPart.GROUP):
		var spot := (part as RemnantPart).global_position
		things.append(Vector3(spot.x, spot.z, (part as RemnantPart).body_radius))
	return things


func _move(delta: float, share: float) -> void:
	var pace := _tuning.breaker_speed * share
	var forward := -global_basis.z * pace
	var ground := _world.height_at(position.x, position.z)
	velocity = Vector3(forward.x, clampf((ground + RIDE_HEIGHT - position.y) * 5.0, -5.0, 5.0), forward.z)
	var before := position
	move_and_slide()
	var moved := Vector2(position.x - before.x, position.z - before.z).length()
	if share > 0.5 and moved < pace * delta * 0.3:
		_stuck_for += delta
		if _stuck_for > 1.5:
			# Wedged on something. Try going around one side, then the other.
			_dodge = 1.2 if _dodge <= 0.0 else -1.2
			_stuck_for = 0.0
	elif _dodge != 0.0:
		_stuck_for += delta
		if _stuck_for > 2.0:
			_dodge = 0.0
			_stuck_for = 0.0
	else:
		_stuck_for = 0.0


## Lifts both arms as a warning, then brings them down.
func _slam(delta: float, in_place: bool) -> void:
	_slam_in -= delta
	if _raised > 0.0:
		_raised = maxf(0.0, _raised - delta / SLAM_WARN)
		if _raised <= 0.0:
			_slam_in = _tuning.breaker_slam_every - SLAM_WARN
			if in_place:
				_land_slam()
		else:
			_arms.rotation.x = maxf(_arms.rotation.x, 0.0)
	elif in_place and _slam_in <= 0.0:
		_raised = 1.0


func _land_slam() -> void:
	var spot := position - global_basis.z * (BODY_RADIUS + 0.9) - Vector3(0, 0.7, 0)
	_fight.flash(spot, 1.1, Color(0.85, 0.75, 0.65), 16)
	_fight.sounds.play_at(&"slam", spot, 4.0)
	if _wants_you:
		_player.take_hit(_tuning.breaker_player_damage, position)
	elif is_instance_valid(victim):
		outpost.hurt(victim, _tuning.breaker_slam_damage)


func _build_model() -> ArrayMesh:
	var plate := Color(0.36, 0.35, 0.40)
	var dark := Color(0.13, 0.12, 0.16)
	var mark := Color(0.72, 0.10, 0.12)
	var kit := MeshKit.new()
	kit.box(Vector3(0, 0.05, 0.05), Vector3(1.7, 1.3, 2.0), dark)
	kit.box(Vector3(0, 0.25, -0.95), Vector3(2.3, 1.6, 0.35), plate, 0.0, Basis(Vector3.RIGHT, 0.22))
	kit.box(Vector3(0, 0.62, -1.12), Vector3(1.5, 0.16, 0.2), Color(1.0, 0.16, 0.12), 0.9, Basis(Vector3.RIGHT, 0.22))
	kit.box(Vector3(0, 0.82, 0.1), Vector3(1.9, 0.28, 1.9), plate)
	kit.box(Vector3(0, 0.99, 0.1), Vector3(0.4, 0.08, 1.8), mark, 0.2)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 1.12, -0.85, 0.05), Vector3(0.6, 0.95, 2.7), dark)
		kit.box(Vector3(side * 1.12, -0.32, 0.05), Vector3(0.7, 0.14, 2.8), plate)
		kit.box(Vector3(side * 0.98, 0.35, 0.95), Vector3(0.22, 0.9, 0.7), plate)
		for step: int in 3:
			kit.post(Vector3(side * 1.44, -0.95, -0.85 + step * 0.9), 0.3, 0.3, 0.08, plate, 0.0, Basis(Vector3.BACK, PI * 0.5))
	kit.ball(Vector3(0, 0.2, 1.15), Vector3(1.15, 1.0, 0.75), CORE, 1.0, 12)
	return kit.finish()


func _build_arms() -> ArrayMesh:
	var plate := Color(0.42, 0.40, 0.45)
	var kit := MeshKit.new()
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 1.35, 0, -0.5), Vector3(0.3, 0.35, 1.5), Color(0.18, 0.17, 0.21))
		kit.box(Vector3(side * 1.35, -0.2, -1.35), Vector3(0.62, 0.9, 0.62), plate)
		kit.box(Vector3(side * 1.35, -0.2, -1.68), Vector3(0.5, 0.7, 0.08), Color(0.72, 0.10, 0.12), 0.2)
	return kit.finish()
