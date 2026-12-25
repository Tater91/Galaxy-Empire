class_name Fight
extends Node3D
## Runs a fight: brings the Scouts in, keeps their shooting fair, and says when it is over.

signal started
signal won
## A shot of yours landed. `wrecked` when it finished the target.
signal scored(wrecked: bool)

const BOLT_COLOR := Color(1.0, 0.25, 0.15)
const BLAST_COLOR := Color(1.0, 0.62, 0.22)

var scouts: Array[Scout] = []
var active: bool = false
var fights_won: int = 0
## Middle of where they came from.
var came_from: Vector3
var sounds: Sounds

var _tuning: Tuning
var _world: VerathPatch
var _player: Player
var _from_above: bool = false
var _bolt_look: ArrayMesh
var _shell_look: ArrayMesh


func setup(tuning: Tuning, world: VerathPatch, player: Player, new_sounds: Sounds) -> void:
	_tuning = tuning
	_world = world
	_player = player
	sounds = new_sounds
	_bolt_look = MeshKit.new().box(Vector3.ZERO, Vector3(0.10, 0.10, 0.9), BOLT_COLOR, 1.0).finish()
	_shell_look = MeshKit.new().ball(Vector3.ZERO, Vector3(0.24, 0.24, 0.5), BLAST_COLOR, 1.0).finish()


## Brings in Scouts together from one random side.
func start(count: int) -> void:
	if active:
		return
	active = true
	came_from = _far_spot()
	for i: int in count:
		var beside := Vector2.from_angle(i * TAU / count) * 4.0
		var scout := Scout.new()
		add_child(scout)
		scout.setup(_tuning, _world, _player, self, i, _world.clear_spot(came_from + Vector3(beside.x, 0, beside.y), Scout.BODY_RADIUS))
		scout.show_from_above(_from_above)
		scout.wrecked.connect(_on_wrecked)
		scouts.append(scout)
	started.emit()


func show_from_above(on: bool) -> void:
	_from_above = on
	for scout: Scout in scouts:
		scout.show_from_above(on)


## Only a few may fire at once, so being surrounded stays survivable.
func may_fire() -> bool:
	var busy := 0
	for scout: Scout in scouts:
		if scout.mode != Scout.Mode.REST:
			busy += 1
	return busy < _tuning.scouts_firing_at_once


func fire_bolt(scout: Scout, target: Vector3) -> void:
	var from := scout.position
	var way := (target - from).normalized()
	var spread := deg_to_rad(_tuning.scout_spread_degrees)
	way = way.rotated(Vector3.UP, randfn(0.0, spread)).normalized()
	way.y += randfn(0.0, spread)
	var bolt := Shot.new()
	add_child(bolt)
	bolt.setup(from, way.normalized() * _tuning.scout_bolt_speed, 0.0, VerathPatch.LAYER_GROUND | VerathPatch.LAYER_SOLID | VerathPatch.LAYER_PLAYER, _bolt_look)
	bolt.landed.connect(func(spot: Vector3, thing: Object) -> void:
		if thing == _player:
			_player.take_hit(_tuning.scout_bolt_damage, from)
		else:
			flash(spot, 0.25, BOLT_COLOR, 5))
	sounds.play_at(&"bolt", from)


## A rifle shot. Returns where it ended.
func fire_rifle(from: Vector3, way: Vector3) -> Vector3:
	var to := from + way * _tuning.rifle_range
	var layers := VerathPatch.LAYER_GROUND | VerathPatch.LAYER_SOLID | VerathPatch.LAYER_RAIDER
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, layers))
	if hit.is_empty():
		return to
	var spot: Vector3 = hit["position"]
	flash(spot, 0.22, Color(0.55, 1.0, 0.85), 6)
	var scout := hit["collider"] as Scout
	if scout != null:
		scout.take_hit(_tuning.rifle_damage, way * 1.2)
		_score(scout.health <= 0.0)
	return spot


func fire_shell(from: Vector3, way: Vector3) -> void:
	var shell := Shot.new()
	add_child(shell)
	shell.setup(from, way * _tuning.launcher_speed, _tuning.launcher_drop, VerathPatch.LAYER_GROUND | VerathPatch.LAYER_SOLID | VerathPatch.LAYER_RAIDER, _shell_look)
	shell.landed.connect(func(spot: Vector3, _thing: Object) -> void: blast(spot))


## Hurts every raider in reach, less the farther out it is. Never hurts you or your base.
func blast(spot: Vector3) -> void:
	flash(spot, _tuning.launcher_blast * 0.75, BLAST_COLOR, 34)
	sounds.play_at(&"blast", spot, 6.0)
	var hits := 0
	var wrecks := 0
	for scout: Scout in scouts.duplicate():
		var away := scout.position - spot
		var distance := maxf(0.0, away.length() - Scout.BODY_RADIUS)
		if distance > _tuning.launcher_blast:
			continue
		var share := lerpf(1.0, _tuning.launcher_edge_share, distance / _tuning.launcher_blast)
		scout.take_hit(_tuning.launcher_damage * share, away.normalized() * 9.0 * share)
		hits += 1
		wrecks += int(scout.health <= 0.0)
	if hits > 0:
		_score(wrecks > 0)


func flash(spot: Vector3, size: float, color: Color, bits: int) -> void:
	var burst := Burst.new()
	add_child(burst)
	burst.setup(spot, size, color, bits)


func _score(wrecked: bool) -> void:
	sounds.play(&"hit", -5.0)
	scored.emit(wrecked)


func _on_wrecked(scout: Scout) -> void:
	scouts.erase(scout)
	flash(scout.position, 1.6, Color(1.0, 0.42, 0.18), 26)
	sounds.play_at(&"wreck", scout.position, 3.0)
	if scouts.is_empty():
		active = false
		fights_won += 1
		won.emit()


## Somewhere well away from you, inside the edge of the map.
func _far_spot() -> Vector3:
	var best := _player.position
	var best_distance := 0.0
	for i: int in 16:
		var side := Vector2.from_angle(randf() * TAU) * _tuning.scout_start_distance
		var spot := _world.keep_inside(_player.position + Vector3(side.x, 0, side.y), 20.0)
		var distance := spot.distance_to(_player.position)
		if distance > best_distance:
			best = spot
			best_distance = distance
		if distance > _tuning.scout_start_distance * 0.9:
			break
	return best
