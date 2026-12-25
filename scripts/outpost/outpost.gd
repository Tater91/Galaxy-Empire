class_name Outpost
extends Node3D
## Your base on the ground: ore deposits, buildings, and the rules for where they fit.

signal placed(building: Building)
signal destroyed(building: Building)

## Pieces may touch, and rounding must not count as overlapping.
const TOUCHING: float = 0.02
## How far the ends of two walls may run into each other, so freely placed corners close up.
const WALL_JOIN: float = 0.3
const NOWHERE := Vector2i(1 << 20, 0)

var state: OutpostState
var blueprints: Array[Blueprint] = []
var deposits: Array[Deposit] = []
var buildings: Dictionary[BuildingState, Building] = {}

var _tuning: Tuning
var _world: VerathPatch
var _player: Player
## Trees and the pod, before anything of ours was added.
var _nature: Array[Vector3] = []
var _nature_and_rocks: Array[Vector3] = []
var _taken: Dictionary[Vector2i, BuildingState] = {}
var _obstacles: Dictionary[BuildingState, Vector3] = {}
var _from_above: bool = false
## Where a grid wall is about to go, while the walls beside it show how they would join.
var _preview_at: Vector2i = NOWHERE


func setup(tuning: Tuning, world: VerathPatch, player: Player) -> void:
	_tuning = tuning
	_world = world
	_player = player
	_nature = world.obstacles.duplicate()
	blueprints = Blueprint.catalog(tuning)
	_place_deposits()
	_nature_and_rocks = world.obstacles.duplicate()
	state = OutpostState.new(tuning, deposits.size())


func load_save(data: Dictionary) -> void:
	state.load_save(data)
	var sound: Array[BuildingState] = []
	for building: BuildingState in state.buildings:
		if not building.free and _overlaps(state.blueprint_of(building), building.square):
			continue
		if building.free and maxf(absf(building.at.x), absf(building.at.y)) > _world.half_size:
			continue
		sound.append(building)
		_spawn(building)
	state.buildings = sound
	state.link_drills()
	for deposit: Deposit in deposits:
		_show_deposit(deposit)
	_refresh_links()


func dig(deposit: Deposit) -> bool:
	var dug := state.dig(deposit.index)
	_show_deposit(deposit)
	return dug


## Why this can't be built here, in words for the player. Empty when it can.
func problem_with(blueprint: Blueprint, square: Vector2i, turns: int = 0) -> String:
	var center := blueprint.center_of(square)
	var taken := _overlaps(blueprint, square) or _hits_free_piece(blueprint, square, turns)
	return _problem(blueprint, Footprint.new(center, Vector2.ONE * blueprint.squares * Blueprint.GRID), taken)


## The same for a piece placed off the grid.
func problem_with_free(blueprint: Blueprint, at: Vector2, angle: float) -> String:
	var piece := Footprint.new(at, blueprint.size, angle)
	return _problem(blueprint, piece, _push_out(blueprint, piece).length() > TOUCHING)


func _problem(blueprint: Blueprint, piece: Footprint, taken: bool) -> String:
	var center := piece.center
	var limit := _world.half_size - 14.0
	if absf(center.x) > limit or absf(center.y) > limit:
		return "Too close to the edge"
	if taken:
		return "Something is already built here"
	var on_deposit := _deposit_touching(piece)
	if blueprint.kind == Blueprint.DRILL:
		if on_deposit == null or not _flat(on_deposit).is_equal_approx(center):
			return "A drill has to go on an ore rock"
	elif on_deposit != null:
		return "The ore rock is in the way"
	for thing: Vector3 in _nature:
		if piece.distance_to(Vector2(thing.x, thing.y)) < thing.z:
			return "A tree or the pod is in the way"
	if piece.distance_to(_flat(_player)) < 0.45:
		return "You are standing there"
	if blueprint.kind != Blueprint.DRILL and _drop_under(piece) > _tuning.steepest_drop:
		return "The ground is too steep"
	if not state.can_afford(blueprint):
		return "You need %s" % blueprint.price()
	return ""


## Where a drill would snap to when aiming near an ore rock.
func snap(blueprint: Blueprint, spot: Vector2) -> Vector2i:
	if blueprint.kind == Blueprint.DRILL:
		for deposit: Deposit in deposits:
			if _flat(deposit).distance_to(spot) < 3.5:
				return blueprint.square_at(_flat(deposit))
	return blueprint.square_at(spot)


## Where a freely placed piece goes when aiming here. A drill sits on its ore rock. Anything
## else slides out of whatever it runs into, so it ends up snug against it.
func snug(blueprint: Blueprint, spot: Vector2, angle: float) -> Vector2:
	if blueprint.kind == Blueprint.DRILL:
		for deposit: Deposit in deposits:
			if _flat(deposit).distance_to(spot) < 3.5:
				return _flat(deposit)
	var piece := Footprint.new(spot, blueprint.size, angle)
	for attempt: int in 6:
		var push := _push_out(blueprint, piece)
		if push.is_zero_approx():
			break
		piece.center += push
	return piece.center


func build_free(blueprint: Blueprint, at: Vector2, angle: float) -> void:
	_spawn(state.add_free(blueprint, at, angle))
	_refresh_links()


## Every ore rock, for the scanner. One with a drill on it is no longer something to look for.
func ore_finds() -> Array[OreFind]:
	var drilled: Array[Vector2] = []
	for building: BuildingState in state.buildings:
		if building.kind == Blueprint.DRILL:
			drilled.append(state.center_of(building))
	var result: Array[OreFind] = []
	for deposit: Deposit in deposits:
		var covered := drilled.any(func(at: Vector2) -> bool: return at.distance_to(_flat(deposit)) < 1.0)
		if not covered:
			result.append(OreFind.new("rock:%d" % deposit.index, deposit.global_position, state.deposits[deposit.index]))
	return result


func build(blueprint: Blueprint, square: Vector2i, turns: int) -> void:
	_spawn(state.add(blueprint, square, turns))
	_refresh_links()


func remove(building: Building) -> void:
	state.remove(building.state)
	_clear_away(building)


## Damage from raiders. At zero the building is gone, with whatever was in it.
func hurt(building: Building, amount: float) -> void:
	if not buildings.has(building.state):
		return
	building.state.health = maxf(0.0, building.state.health - amount)
	building.show_soundness(state.soundness(building.state))
	if building.state.health > 0.0:
		return
	state.lose(building.state)
	_clear_away(building)
	destroyed.emit(building)


## False if there is nothing to fix.
func repair(building: Building, amount: float) -> bool:
	if state.soundness(building.state) >= 1.0:
		return false
	building.state.health = minf(state.blueprint_of(building.state).health, building.state.health + amount)
	building.show_soundness(state.soundness(building.state))
	return true


## How far a spot is from the edge of a building.
func gap_to(building: BuildingState, spot: Vector2) -> float:
	var gap := INF
	for box: Footprint in _footprints_of(building):
		gap = minf(gap, box.distance_to(spot))
	return gap


## Trees, the pod and ore rocks: what was here before you built anything.
func nature() -> Array[Vector3]:
	return _nature_and_rocks


func _clear_away(building: Building) -> void:
	var gone := building.state
	buildings.erase(gone)
	if not gone.free:
		for square: Vector2i in state.blueprint_of(gone).squares_from(gone.square):
			_taken.erase(square)
	if _obstacles.has(gone):
		_world.obstacles.erase(_obstacles[gone])
		_obstacles.erase(gone)
	building.collision_layer = 0
	building.queue_free()
	_refresh_links()


func show_from_above(on: bool) -> void:
	_from_above = on
	for building: Building in buildings.values():
		building.show_label(on)


func spot_for(center: Vector2) -> Vector3:
	return _world.on_ground(center.x, center.y)


## An open spot to stand near your first smelter, or near the pod if you have none.
func wake_spot() -> Vector3:
	var middle := Vector2(0, 12)
	for building: BuildingState in state.buildings:
		if building.kind == Blueprint.SMELTER:
			middle = state.center_of(building)
			break
	var home := Vector2i((middle / Blueprint.GRID).floor())
	for ring: int in range(0, 20):
		for x: int in range(-ring, ring + 1):
			for z: int in range(-ring, ring + 1):
				if maxi(absi(x), absi(z)) != ring:
					continue
				var square := home + Vector2i(x, z)
				var center := (Vector2(square) + Vector2.ONE * 0.5) * Blueprint.GRID
				if _taken.has(square) or not _room_to_stand(center):
					continue
				return spot_for(center)
	return spot_for(middle)


func _room_to_stand(center: Vector2) -> bool:
	for building: BuildingState in buildings:
		if building.free and _footprints_of(building)[0].distance_to(center) < 0.6:
			return false
	return _world.obstacles.all(func(thing: Vector3) -> bool: return center.distance_to(Vector2(thing.x, thing.y)) > thing.z + 0.6)


func _physics_process(delta: float) -> void:
	state.tick(delta)


func _spawn(building: BuildingState) -> void:
	var blueprint := state.blueprint_of(building)
	var node := Building.new()
	add_child(node)
	node.position = spot_for(state.center_of(building))
	node.setup(building)
	node.reset_physics_interpolation()
	node.show_label(_from_above)
	_world.clear_plants(node.position, (blueprint.size.length() if building.free else blueprint.squares * Blueprint.GRID) * 0.5 + 0.3)
	buildings[building] = node
	if not building.free:
		for square: Vector2i in blueprint.squares_from(building.square):
			_taken[square] = building
	if blueprint.drone_radius > 0.0:
		var thing := Vector3(node.position.x, node.position.z, blueprint.drone_radius)
		_obstacles[building] = thing
		_world.obstacles.append(thing)
	node.show_soundness(state.soundness(building))
	placed.emit(node)


## Redraws whatever depends on its neighbors: wall joints and drill pipes.
func _refresh_links() -> void:
	_preview_at = NOWHERE
	for building: BuildingState in buildings:
		if building.kind == Blueprint.DRILL:
			buildings[building].show_pipe(buildings[building.feeds if building.feeds != null else building])
		elif building.kind == Blueprint.WALL and not building.free:
			buildings[building].show_wall(joined_to(building.square))


## Bends the walls beside this square the way they will bend once a wall stands on it.
## Pass NOWHERE to put them back.
func preview_wall(square: Vector2i) -> void:
	if square == _preview_at:
		return
	var before := _preview_at
	_preview_at = square
	for middle: Vector2i in [before, square]:
		if middle == NOWHERE:
			continue
		for side: Vector2i in Building.WALL_SIDES:
			var beside: BuildingState = _taken.get(middle + side)
			if beside == null or beside.kind != Blueprint.WALL:
				continue
			var joined := joined_to(beside.square)
			if middle == square:
				joined = _with(joined, -side)
			buildings[beside].preview_wall(joined)


## Adds a side, in the same order a built wall lists them.
static func _with(joined: Array[Vector2i], extra: Vector2i) -> Array[Vector2i]:
	return Building.WALL_SIDES.filter(func(side: Vector2i) -> bool: return side == extra or joined.has(side))


## Which sides of a grid square have a grid wall next to them.
func joined_to(square: Vector2i) -> Array[Vector2i]:
	var joined: Array[Vector2i] = []
	for side: Vector2i in Building.WALL_SIDES:
		var beside: BuildingState = _taken.get(square + side)
		if beside != null and beside.kind == Blueprint.WALL:
			joined.append(side)
	return joined


## The ground a standing piece really covers. A grid wall has one box for each arm.
func _footprints_of(building: BuildingState) -> Array[Footprint]:
	var blueprint := state.blueprint_of(building)
	var center := state.center_of(building)
	if building.free:
		return [Footprint.new(center, blueprint.size, building.angle)]
	if building.kind == Blueprint.WALL:
		return _wall_footprints(center, building.turns, joined_to(building.square))
	return [Footprint.new(center, blueprint.size)]


static func _wall_footprints(center: Vector2, turns: int, joined: Array[Vector2i]) -> Array[Footprint]:
	var result: Array[Footprint] = []
	for arm: Vector2i in Building.wall_arms(turns, joined):
		# From the middle post, 0.26 back from the center, to the edge of the square.
		result.append(Footprint.new(center + Vector2(arm) * 0.37, Vector2(1.26, 0.52), Vector2(arm).angle()))
	return result


## The biggest push needed to get a freely placed piece clear of what is standing.
func _push_out(blueprint: Blueprint, piece: Footprint) -> Vector2:
	var result := Vector2.ZERO
	for building: BuildingState in buildings:
		var trial := piece
		if building.kind == Blueprint.WALL and blueprint.kind == Blueprint.WALL:
			trial = Footprint.new(piece.center, blueprint.size - Vector2(WALL_JOIN * 2.0, 0), piece.angle)
		for box: Footprint in _footprints_of(building):
			var push := trial.push_from(box)
			if push.length() > result.length():
				result = push
	return result


## Whether a grid piece would run into one placed off the grid. Only then does its real
## shape matter, since grid pieces keep to their own squares.
func _hits_free_piece(blueprint: Blueprint, square: Vector2i, turns: int) -> bool:
	var center := blueprint.center_of(square)
	var mine: Array[Footprint] = [Footprint.new(center, blueprint.size)]
	if blueprint.kind == Blueprint.WALL:
		var joined := joined_to(square)
		mine = _wall_footprints(center, turns, joined)
		# The walls next to it reach out to meet it, so their new arms need room too.
		for side: Vector2i in joined:
			mine.append_array(_wall_footprints(blueprint.center_of(square + side), 0, [-side]).slice(0, 1))
	for building: BuildingState in buildings:
		if not building.free:
			continue
		var other := _footprints_of(building)[0]
		if building.kind == Blueprint.WALL and blueprint.kind == Blueprint.WALL:
			other = Footprint.new(other.center, blueprint.size - Vector2(WALL_JOIN * 2.0, 0), other.angle)
		if mine.any(func(box: Footprint) -> bool: return box.push_from(other).length() > TOUCHING):
			return true
	return false


func _overlaps(blueprint: Blueprint, square: Vector2i) -> bool:
	return blueprint.squares_from(square).any(func(each: Vector2i) -> bool: return _taken.has(each))


func _drop_under(piece: Footprint) -> float:
	var low := INF
	var high := -INF
	for point: Vector2 in piece.points():
		var height := _world.height_at(point.x, point.y)
		low = minf(low, height)
		high = maxf(high, height)
	return high - low


func _deposit_touching(piece: Footprint) -> Deposit:
	for deposit: Deposit in deposits:
		if piece.distance_to(_flat(deposit)) < Deposit.ROCK_RADIUS:
			return deposit
	return null


func _show_deposit(deposit: Deposit) -> void:
	deposit.show_left(float(state.deposits[deposit.index]) / _tuning.deposit_ore)


## A few in the clearing to start on, the rest out in the jungle. Always on grid corners
## so a drill fits squarely on top.
func _place_deposits() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = _tuning.world_seed + 2
	var tries := 0
	while deposits.size() < _tuning.deposits_near + _tuning.deposits_far and tries < 5000:
		tries += 1
		var near := deposits.size() < _tuning.deposits_near
		var away := random.randf_range(14.0, 21.0) if near else random.randf_range(34.0, 98.0)
		var spot := (Vector2.from_angle(random.randf() * TAU) * away / Blueprint.GRID).round() * Blueprint.GRID
		if not _good_deposit_spot(spot):
			continue
		var deposit := Deposit.new()
		add_child(deposit)
		deposit.position = spot_for(spot)
		deposit.setup(deposits.size())
		deposit.reset_physics_interpolation()
		deposits.append(deposit)
		_world.obstacles.append(Vector3(spot.x, spot.y, Deposit.ROCK_RADIUS))


func _good_deposit_spot(spot: Vector2) -> bool:
	if spot.distance_to(_flat(_player)) < 8.0 or _drop_under(Footprint.new(spot, Vector2.ONE * 4.0)) > _tuning.steepest_drop:
		return false
	for deposit: Deposit in deposits:
		if spot.distance_to(_flat(deposit)) < 12.0:
			return false
	return _nature.all(func(thing: Vector3) -> bool: return spot.distance_to(Vector2(thing.x, thing.y)) > thing.z + 3.2)


static func _flat(thing: Node3D) -> Vector2:
	return Vector2(thing.position.x, thing.position.z)
