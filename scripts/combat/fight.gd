class_name Fight
extends Node3D
## Runs the shooting: brings raiders in, works out every hit, keeps their fire fair,
## and says when the last one is down. `Raid` decides when they come.

signal started
signal cleared
## A shot of yours landed, and what it did.
signal scored(result: Raider.Result)

const BOLT_COLOR := Color(1.0, 0.25, 0.15)
const BLAST_COLOR := Color(1.0, 0.62, 0.22)
const RIFLE_COLOR := Color(0.55, 1.0, 0.85)
const ARMOR_COLOR := Color(0.75, 0.75, 0.8)

## Machines that are after you or your base. As long as there are any, a fight is on.
var raiders: Array[Raider] = []
## Machines standing watch at a Remnant outpost. Not a fight, and turrets leave them be.
var calm: Array[Raider] = []
var active: bool = false
var fights_won: int = 0
## Middle of where they came from.
var came_from: Vector3
var sounds: Sounds

var _tuning: Tuning
var _world: VerathPatch
var _player: Player
var _outpost: Outpost
var _from_above: bool = false
var _bolt_look: ArrayMesh
var _shell_look: ArrayMesh


func setup(tuning: Tuning, world: VerathPatch, player: Player, outpost: Outpost, new_sounds: Sounds) -> void:
	_tuning = tuning
	_world = world
	_player = player
	_outpost = outpost
	sounds = new_sounds
	_bolt_look = MeshKit.new().box(Vector3.ZERO, Vector3(0.10, 0.10, 0.9), BOLT_COLOR, 1.0).finish()
	_shell_look = MeshKit.new().ball(Vector3.ZERO, Vector3(0.24, 0.24, 0.5), BLAST_COLOR, 1.0).finish()
	outpost.placed.connect(func(building: Building) -> void:
		if building.gun != null:
			building.gun.setup(tuning, self, building))
	outpost.destroyed.connect(func(building: Building) -> void:
		flash(building.position + Vector3(0, 1.0, 0), 2.6, BLAST_COLOR, 40)
		sounds.play_at(&"crumble", building.position, 5.0))


## Brings in raiders together from one spot. `at_base` of the Scouts go for your buildings.
func start(scouts: int, breakers: int, from: Vector3, at_base: int = 0) -> void:
	active = true
	came_from = from
	for i: int in scouts:
		var beside := Vector2.from_angle(i * TAU / scouts) * 4.5
		var scout := Scout.new()
		add_child(scout)
		scout.setup(_tuning, _world, _player, self, i, _world.clear_spot(from + Vector3(beside.x, 0, beside.y), Scout.BODY_RADIUS))
		if i >= scouts - at_base:
			scout.go_for_base(_outpost)
		_add(scout)
	for i: int in breakers:
		var breaker := Breaker.new()
		add_child(breaker)
		breaker.setup(_tuning, _world, _player, self, _outpost, _world.clear_spot(from + Vector3(i * 4.0, 0, 0), Breaker.BODY_RADIUS))
		_add(breaker)
	started.emit()


## Puts one calm machine on watch.
func add_guard(heavy: bool, number: int, home: Vector3) -> Raider:
	var guard: Raider
	if heavy:
		var breaker := Breaker.new()
		add_child(breaker)
		breaker.setup(_tuning, _world, _player, self, _outpost, home)
		guard = breaker
	else:
		var scout := Scout.new()
		add_child(scout)
		scout.setup(_tuning, _world, _player, self, number, home)
		guard = scout
	guard.guard(home)
	guard.show_from_above(_from_above)
	guard.wrecked.connect(_on_wrecked)
	calm.append(guard)
	return guard


## A guard turns on you, and the fight is on.
func rouse(guard: Raider) -> void:
	if not calm.has(guard):
		return
	calm.erase(guard)
	raiders.append(guard)
	came_from = guard.position
	guard.rouse()
	if not active:
		active = true
		started.emit()


## A guard gives up and goes home. With the last one, the fight ends without a winner.
func settle(guard: Raider) -> void:
	if not raiders.has(guard):
		return
	raiders.erase(guard)
	calm.append(guard)
	guard.guard(guard.home)
	if raiders.is_empty():
		active = false


## Everything left turns and goes. The fight is over, but not won.
func call_off(from: Vector3) -> void:
	for raider: Raider in raiders:
		raider.leave(from)
	raiders.clear()
	active = false


func show_from_above(on: bool) -> void:
	_from_above = on
	for raider: Raider in raiders + calm:
		raider.show_from_above(on)


## Only a few may fire at once, so being surrounded stays survivable.
func may_fire(at_base: bool) -> bool:
	var busy := 0
	for raider: Raider in raiders:
		var scout := raider as Scout
		if scout != null and scout.mode != Scout.Mode.REST and (scout.prey != null) == at_base:
			busy += 1
	return busy < (_tuning.base_scouts_firing_at_once if at_base else _tuning.scouts_firing_at_once)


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
			return
		flash(spot, 0.25, BOLT_COLOR, 5)
		if thing is Building:
			_outpost.hurt(thing as Building, _tuning.scout_building_damage))
	sounds.play_at(&"bolt", from)


## A rifle shot. Passing very close to a raider counts as a hit. Returns where it ended.
func fire_rifle(from: Vector3, way: Vector3) -> Vector3:
	var to := from + way * _tuning.rifle_range
	var hit := _ray(from, to)
	var spot: Vector3 = hit.get("position", to)
	var raider := hit.get("collider") as Raider
	if raider == null:
		raider = _near_miss(from, way, from.distance_to(spot))
		if raider != null:
			spot = Geometry3D.get_closest_point_to_segment(raider.position, from, spot)
	if raider != null:
		_score(_shoot(raider, _tuning.rifle_damage, way * 1.2, spot, RIFLE_COLOR))
	elif not hit.is_empty():
		flash(spot, 0.22, RIFLE_COLOR, 6)
		if hit["collider"] is RemnantPart:
			_score((hit["collider"] as RemnantPart).take_hit(_tuning.rifle_damage * _tuning.rifle_against_buildings))
	return spot


func fire_turret(from: Vector3, raider: Raider) -> void:
	var middle := Loop.near(raider.position, from)
	var way := (middle - from).normalized()
	var spot := middle - way * raider.body_radius
	sounds.play_at(&"turret", from, -4.0)
	if randf() > _tuning.turret_hits:
		tracer(from, spot + Vector3(randf_range(-1.5, 1.5), randf_range(0.5, 1.5), randf_range(-1.5, 1.5)), TurretGun.SHOT_COLOR)
		return
	tracer(from, spot, TurretGun.SHOT_COLOR)
	_shoot(raider, _tuning.turret_damage, way, spot, TurretGun.SHOT_COLOR)


func fire_shell(from: Vector3, way: Vector3) -> void:
	var shell := Shot.new()
	add_child(shell)
	shell.setup(from, way * _tuning.launcher_speed, _tuning.launcher_drop, VerathPatch.LAYER_GROUND | VerathPatch.LAYER_SOLID | VerathPatch.LAYER_RAIDER, _shell_look)
	shell.landed.connect(func(spot: Vector3, _thing: Object) -> void: blast(spot))


## Hurts every raider in reach, less the farther out it is. Never hurts you or your base.
func blast(spot: Vector3) -> void:
	flash(spot, _tuning.launcher_blast * 0.9, BLAST_COLOR, 34)
	sounds.play_at(&"blast", spot, 6.0)
	var hits := 0
	var wrecks := 0
	for raider: Raider in raiders + calm:
		var away := raider.position - spot
		var distance := maxf(0.0, away.length() - raider.body_radius)
		if distance > _tuning.launcher_blast:
			continue
		var share := lerpf(1.0, _tuning.launcher_edge_share, distance / _tuning.launcher_blast)
		var result := raider.take_hit(_tuning.launcher_damage * share, away.normalized() * 9.0 * share, spot, true)
		hits += 1
		wrecks += int(result == Raider.Result.WRECKED)
	for node: Node in get_tree().get_nodes_in_group(RemnantPart.GROUP):
		var part := node as RemnantPart
		var gap := maxf(0.0, Vector2(part.global_position.x - spot.x, part.global_position.z - spot.z).length() - part.body_radius)
		if gap > _tuning.launcher_blast or part.health <= 0.0:
			continue
		var result := part.take_hit(_tuning.launcher_damage * lerpf(1.0, _tuning.launcher_edge_share, gap / _tuning.launcher_blast))
		hits += 1
		wrecks += int(result == Raider.Result.WRECKED)
	if hits > 0:
		_score(Raider.Result.WRECKED if wrecks > 0 else Raider.Result.HIT)


## A Remnant building coming down.
func crumble(spot: Vector3, size: float) -> void:
	flash(spot + Vector3(0, 1.5, 0), size * 1.8, BLAST_COLOR, 44)
	sounds.play_at(&"crumble", spot, 6.0)


func flash(spot: Vector3, size: float, color: Color, bits: int) -> void:
	var burst := Burst.new()
	add_child(burst)
	burst.setup(spot, size, color, bits)


## A line of light that is gone in a blink.
func tracer(from: Vector3, to: Vector3, color: Color) -> void:
	var length := from.distance_to(to)
	if length < 0.5:
		return
	var line := BoxMesh.new()
	line.size = Vector3(0.025, 0.025, length)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_color = color
	line.material = look
	var streak := MeshInstance3D.new()
	streak.mesh = line
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	streak.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(streak)
	var way := (to - from) / length
	streak.transform = Transform3D(Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.99 else Vector3.RIGHT), (from + to) * 0.5)
	get_tree().create_timer(0.045, false).timeout.connect(streak.queue_free)


## Somewhere well away from you, inside the edge of the map.
func far_spot() -> Vector3:
	var best := _player.position
	var best_distance := 0.0
	for i: int in 16:
		var side := Vector2.from_angle(randf() * TAU) * _tuning.scout_start_distance
		var spot := _world.on_ground(_player.position.x + side.x, _player.position.z + side.y)
		var distance := spot.distance_to(_player.position)
		if distance > best_distance:
			best = spot
			best_distance = distance
		if distance > _tuning.scout_start_distance * 0.9:
			break
	return best


func _add(raider: Raider) -> void:
	raider.show_from_above(_from_above)
	raider.wrecked.connect(_on_wrecked)
	raiders.append(raider)


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var layers := VerathPatch.LAYER_GROUND | VerathPatch.LAYER_SOLID | VerathPatch.LAYER_RAIDER
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, layers))


## The raider this shot just barely missed, if any, before it hit something else.
func _near_miss(from: Vector3, way: Vector3, reach: float) -> Raider:
	var best: Raider = null
	var closest := INF
	for raider: Raider in raiders + calm:
		var along := (raider.position - from).dot(way)
		if along <= 0.0 or along > reach:
			continue
		var miss := raider.position.distance_to(from + way * along) - raider.body_radius
		if miss < maxf(_tuning.rifle_forgive, along * _tuning.rifle_forgive_far) and along < closest:
			closest = along
			best = raider
	return best


func _shoot(raider: Raider, damage: float, push: Vector3, spot: Vector3, color: Color) -> Raider.Result:
	var result := raider.take_hit(damage, push, spot)
	flash(spot, 0.22, ARMOR_COLOR if result == Raider.Result.ARMOR else color, 6)
	return result


func _score(result: Raider.Result) -> void:
	if result == Raider.Result.ARMOR:
		sounds.play(&"clank", -9.0)
	else:
		sounds.play(&"hit", -5.0)
	scored.emit(result)


func _on_wrecked(raider: Raider) -> void:
	raiders.erase(raider)
	calm.erase(raider)
	flash(raider.position, raider.body_radius * 2.3, Color(1.0, 0.42, 0.18), 26)
	sounds.play_at(&"wreck", raider.position, 3.0 if raider is Scout else 8.0)
	if active and raiders.is_empty():
		active = false
		fights_won += 1
		cleared.emit()
