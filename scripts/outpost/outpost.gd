class_name Outpost
extends Node3D
## Your base on the ground: ore deposits, buildings, and the rules for where they fit.

signal placed(building: Building)
signal destroyed(building: Building)

## Pieces may touch, and rounding must not count as overlapping.
const TOUCHING: float = 0.02
## How far the ends of two walls may run into each other, so freely placed corners close up.
const WALL_JOIN: float = 0.3

var state: OutpostState
var blueprints: Array[Blueprint] = []
var deposits: Array[Deposit] = []
## How many of them are around home. Those come first.
var home_deposits: int = 0
var buildings: Dictionary[BuildingState, Building] = {}

var _tuning: Tuning
var _world: VerathPatch
var _player: Player
var _taken: Dictionary[Vector2i, BuildingState] = {}
var _obstacles: Dictionary[BuildingState, Vector3] = {}
var _from_above: bool = false
## Walls shown in a shape they don't have yet.
var _previewed: Dictionary[BuildingState, Array] = {}


func setup(tuning: Tuning, world: VerathPatch, player: Player, land: int) -> void:
	_tuning = tuning
	_world = world
	_player = player
	blueprints = Blueprint.catalog(tuning)
	_place_deposits()
	_place_rich_deposits(_world.post_spots(false))
	home_deposits = deposits.size()
	_place_zone_deposits(land)
	_place_rich_deposits(_world.post_spots(true))
	var sizes: Array[int] = []
	for deposit: Deposit in deposits:
		sizes.append(tuning.deposit_ore * (tuning.rich_holds if deposit.rich else 1))
	state = OutpostState.new(tuning, sizes)


func load_save(data: Dictionary) -> void:
	state.load_save(data)
	var sound: Array[BuildingState] = []
	for building: BuildingState in state.buildings:
		if not building.free and _overlaps(state.blueprint_of(building), building.square):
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


## How far the closest of your buildings is. Endless when there are none.
func nearest_building(spot: Vector3) -> float:
	var result := INF
	for building: Building in buildings.values():
		result = minf(result, Loop.apart(_flat(building), _flat_of(spot)).length())
	return result


## Why this can't be built here, in words for the player. Empty when it can.
func problem_with(blueprint: Blueprint, square: Vector2i, turns: int = 0) -> String:
	var center := blueprint.center_of(square)
	var taken := _overlaps(blueprint, square) or _push_out(blueprint, center, turns * PI * 0.5, true).length() > TOUCHING
	return _problem(blueprint, [Footprint.new(center, Vector2.ONE * blueprint.squares * Blueprint.GRID)], taken)


## The same for a piece placed off the grid.
func problem_with_free(blueprint: Blueprint, at: Vector2, angle: float) -> String:
	return _problem(blueprint, blueprint.boxes(at, angle), _push_out(blueprint, at, angle).length() > TOUCHING)


func _problem(blueprint: Blueprint, boxes: Array[Footprint], taken: bool) -> String:
	if taken:
		return "Something is already built here"
	for box: Footprint in boxes:
		if absf(box.center.y) > Loop.ice:
			return "Nothing holds in the ice at the pole"
		var on_deposit := _deposit_touching(box)
		if blueprint.kind == Blueprint.DRILL:
			if on_deposit == null or Loop.apart(_flat(on_deposit), box.center).length() > TOUCHING:
				return "A drill has to go on an ore rock"
		elif on_deposit != null:
			return "The ore rock is in the way"
		for thing: Vector3 in _world.obstacles.around(box.center, box.half.length(), [Obstacles.Kind.NATURE]):
			if box.distance_to(Vector2(thing.x, thing.y)) < thing.z:
				return "A tree or the pod is in the way"
		for thing: Vector3 in _world.obstacles.around(box.center, box.half.length(), [Obstacles.Kind.REMNANT]):
			if box.distance_to(Vector2(thing.x, thing.y)) < thing.z:
				return "The Remnant outpost is in the way"
		if box.distance_to(Loop.near_flat(_flat(_player), box.center)) < 0.45:
			return "You are standing there"
		if blueprint.kind != Blueprint.DRILL and _drop_under(box) > _tuning.steepest_drop:
			return "The ground is too steep"
	if not state.can_afford(blueprint):
		return "You need %s" % blueprint.price()
	return ""


## Where a drill would snap to when aiming near an ore rock.
func snap(blueprint: Blueprint, spot: Vector2) -> Vector2i:
	if blueprint.kind == Blueprint.DRILL:
		for deposit: Deposit in deposits:
			var at := Loop.near_flat(_flat(deposit), spot)
			if at.distance_to(spot) < 3.5:
				return blueprint.square_at(at)
	return blueprint.square_at(spot)


## Where a freely placed piece goes when aiming here. A drill sits on its ore rock. Anything
## else slides out of whatever it runs into, so it ends up snug against it.
func snug(blueprint: Blueprint, spot: Vector2, angle: float) -> Vector2:
	if blueprint.kind == Blueprint.DRILL:
		for deposit: Deposit in deposits:
			var rock := Loop.near_flat(_flat(deposit), spot)
			if rock.distance_to(spot) < 3.5:
				return rock
	var at := spot
	for attempt: int in 6:
		var push := _push_out(blueprint, at, angle)
		if push.is_zero_approx():
			break
		at += push
	return at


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
		var covered := drilled.any(func(at: Vector2) -> bool: return Loop.apart(at, _flat(deposit)).length() < 1.0)
		if not covered:
			result.append(OreFind.new("rock:%d" % deposit.index, deposit.global_position, state.deposits[deposit.index]))
	return result


func build(blueprint: Blueprint, square: Vector2i, turns: int) -> void:
	_spawn(state.add(blueprint, square, turns))
	_refresh_links()


## How a wall piece would go on this square, given what stands around it.
func plan_wall(blueprint: Blueprint, square: Vector2i, turns: int, own_turn: bool) -> WallRun:
	return WallRun.new(_taken, blueprint.kind, square, turns, own_turn)


## The first wall the plan would turn into something in its way, or "" if there is none.
func problem_with_plan(plan: WallRun) -> String:
	for wall: BuildingState in plan.bends:
		var shape := state.blueprint_for(plan.bends[wall][0])
		if _push_out(shape, state.center_of(wall), plan.bends[wall][1] * PI * 0.5, true).length() > TOUCHING:
			return "Something stands where the walls would join"
	return ""


func build_plan(plan: WallRun, square: Vector2i) -> void:
	preview_plan(null)
	for wall: BuildingState in plan.bends:
		var before := wall.turns
		var sides := WallRun.sides_of(wall)
		_reshape(wall, plan.bends[wall][0], plan.bends[wall][1])
		if wall.kind == Blueprint.WALL_CORNER:
			wall.straight_turns = before
		else:
			wall.added_sides.append_array(WallRun.sides_of(wall).filter(func(side: int) -> bool: return not side in sides))
	build(state.blueprint_for(plan.kind), square, plan.turns)


## Shows the walls beside a planned piece the way they will end up. Null puts them back.
func preview_plan(plan: WallRun) -> void:
	var wanted: Dictionary[BuildingState, Array] = {}
	if plan != null:
		wanted = plan.bends
	if wanted == _previewed:
		return
	for wall: BuildingState in _previewed:
		if buildings.has(wall):
			buildings[wall].preview(wall.kind, wall.turns)
	for wall: BuildingState in wanted:
		buildings[wall].preview(wanted[wall][0], wanted[wall][1])
	_previewed = wanted.duplicate()


## Swaps a standing wall for another wall piece that costs the same, damage and all.
func _reshape(wall: BuildingState, kind: StringName, turns: int) -> void:
	_clear_away(buildings[wall])
	wall.kind = kind
	wall.turns = turns
	_spawn(wall)


## Walls that changed shape to meet this one change back once it is gone.
func _straighten_around(gone: BuildingState) -> void:
	if gone.free or not Blueprint.is_wall_kind(gone.kind):
		return
	for side: int in WallRun.SIDES.size():
		var wall: BuildingState = _taken.get(Loop.home_square(gone.square + WallRun.SIDES[side]))
		if wall == null:
			continue
		var facing_it := (side + 2) % 4
		if facing_it in wall.added_sides:
			wall.added_sides.erase(facing_it)
			var left := WallRun.shape_with(WallRun.sides_of(wall).filter(func(each: int) -> bool: return each != facing_it))
			_reshape(wall, left[0], left[1])
			continue
		if wall.straight_turns < 0 or wall.kind != Blueprint.WALL_CORNER:
			continue
		# Only if the arm toward the gone wall is the one that was added.
		var toward := Vector2(-WallRun.SIDES[side])
		if state.blueprint_of(wall).arms_at(wall.facing()).any(func(arm: Vector2) -> bool: return arm.is_equal_approx(toward)) and wall.straight_turns % 2 != side % 2:
			_reshape(wall, Blueprint.WALL, wall.straight_turns)
			wall.straight_turns = -1


func remove(building: Building) -> void:
	state.remove(building.state)
	_clear_away(building)
	_straighten_around(building.state)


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
	_straighten_around(building.state)
	destroyed.emit(building)


## False if there is nothing to fix, or nothing to fix it with.
func repair(building: Building, amount: float) -> bool:
	if not state.repair(building.state, amount):
		return false
	building.show_soundness(state.soundness(building.state))
	return true


## How far a spot is from the edge of a building.
func gap_to(building: BuildingState, spot: Vector2) -> float:
	var gap := INF
	for box: Footprint in _boxes_of(building, spot):
		gap = minf(gap, box.distance_to(spot))
	return gap


func _clear_away(building: Building) -> void:
	var gone := building.state
	buildings.erase(gone)
	if not gone.free:
		for square: Vector2i in state.blueprint_of(gone).squares_from(gone.square):
			_taken.erase(Loop.home_square(square))
	if _obstacles.has(gone):
		_world.obstacles.remove(_obstacles[gone], Obstacles.Kind.BUILDING)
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
				if _taken.has(Loop.home_square(square)) or not _room_to_stand(center):
					continue
				return spot_for(center)
	return spot_for(middle)


func _room_to_stand(center: Vector2) -> bool:
	for building: BuildingState in buildings:
		if building.free and _boxes_of(building, center).any(func(box: Footprint) -> bool: return box.distance_to(center) < 0.6):
			return false
	return not _world.obstacles.touches(center, 0.6)


func _physics_process(delta: float) -> void:
	state.tick(delta)
	for building: Building in buildings.values():
		if building.state.kind == Blueprint.GATE:
			building.move_door(_should_open(building), _tuning.gate_speed * delta)


func _should_open(gate: Building) -> bool:
	var spot := _player.global_position
	if gate.state.stays_shut:
		# Never close on someone standing in it.
		return gate.is_open() and gate.in_doorway(spot, Player.RADIUS)
	return gate.global_position.distance_to(spot) < _tuning.gate_opens_within


## The nearest gate a look passes through. An open gate's door is down in the ground, and a
## shut one is low enough to look over, so there is often nothing solid to hit.
func gate_on(from: Vector3, to: Vector3) -> Building:
	var nearest: Building = null
	for building: Building in buildings.values():
		if building.state.kind != Blueprint.GATE or not building.doorway_on(from, to):
			continue
		if nearest == null or from.distance_to(building.global_position) < from.distance_to(nearest.global_position):
			nearest = building
	return nearest


func _spawn(building: BuildingState) -> void:
	var blueprint := state.blueprint_of(building)
	var node := Building.new()
	add_child(node)
	node.position = Loop.near(spot_for(state.center_of(building)), _world.center)
	node.setup(building)
	if building.kind == Blueprint.DRILL:
		building.rich = deposits.any(func(deposit: Deposit) -> bool: return deposit.rich and Loop.apart(_flat(deposit), state.center_of(building)).length() < 1.0)
	node.reset_physics_interpolation()
	node.show_label(_from_above)
	_world.clear_plants(node.position, (blueprint.size.length() if building.free else blueprint.squares * Blueprint.GRID) * 0.5 + 0.3)
	buildings[building] = node
	if not building.free:
		for square: Vector2i in blueprint.squares_from(building.square):
			_taken[Loop.home_square(square)] = building
	if blueprint.drone_radius > 0.0:
		var thing := Vector3(node.position.x, node.position.z, blueprint.drone_radius)
		_obstacles[building] = thing
		_world.obstacles.add(thing, Obstacles.Kind.BUILDING)
	node.show_soundness(state.soundness(building))
	placed.emit(node)


## Redraws the drill pipes.
func _refresh_links() -> void:
	for building: BuildingState in buildings:
		if building.kind == Blueprint.DRILL:
			buildings[building].show_pipe(buildings[building.feeds if building.feeds != null else building])


## The ground a building covers, at the copy of it closest to a spot.
func _boxes_of(building: BuildingState, near: Vector2, shorter: float = 0.0) -> Array[Footprint]:
	return state.blueprint_of(building).boxes(Loop.near_flat(state.center_of(building), near), building.facing(), shorter)


## The biggest push needed to get a piece clear of what is standing.
func _push_out(blueprint: Blueprint, at: Vector2, angle: float, only_free: bool = false) -> Vector2:
	var result := Vector2.ZERO
	for building: BuildingState in buildings:
		if only_free and not building.free:
			continue
		var both_walls := blueprint.is_wall() and Blueprint.is_wall_kind(building.kind)
		var shorter := WALL_JOIN if both_walls else 0.0
		for box: Footprint in blueprint.boxes(at, angle, shorter):
			for other: Footprint in _boxes_of(building, at, shorter):
				var push := box.push_from(other)
				if push.length() > result.length():
					result = push
	return result


## The end of a wall, or the side of one, that a new wall piece would join when aiming here.
## Gives the point where they meet and the way leading out of it. Empty if neither is close.
func wall_joint(aim: Vector2, against: Building) -> Array[Vector2]:
	var ends: Array[Array] = []
	for building: BuildingState in buildings:
		for arm: Vector2 in state.blueprint_of(building).arms_at(building.facing()):
			ends.append([Loop.near_flat(state.center_of(building), aim) + arm * Blueprint.GRID * 0.5, arm])
	var best: Array[Vector2] = []
	var nearest := _tuning.wall_end_reach
	for i: int in ends.size():
		var spot: Vector2 = ends[i][0]
		var distance := spot.distance_to(aim)
		if distance >= nearest:
			continue
		var used := false
		for k: int in ends.size():
			used = used or (k != i and spot.distance_to(ends[k][0]) < 0.15)
		if not used:
			nearest = distance
			best = [spot, ends[i][1]]
	if not best.is_empty() or against == null or not Blueprint.is_wall_kind(against.state.kind):
		return best
	# Not near an open end, but pointing at a wall: butt up against the side of it.
	var center := Loop.near_flat(state.center_of(against.state), aim)
	for arm: Vector2 in state.blueprint_of(against.state).arms_at(against.state.facing()):
		var along := clampf((aim - center).dot(arm), 0.0, Blueprint.GRID * 0.5)
		var across := (aim - center).dot(arm.orthogonal())
		if (aim - center).distance_to(arm * along) > Blueprint.WALL_THICK:
			continue
		var out := arm.orthogonal() * (1.0 if across >= 0.0 else -1.0)
		return [center + arm * along + out * Blueprint.WALL_THICK * 0.5, out]
	return best


func _overlaps(blueprint: Blueprint, square: Vector2i) -> bool:
	return blueprint.squares_from(square).any(func(each: Vector2i) -> bool: return _taken.has(Loop.home_square(each)))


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
		if piece.distance_to(Loop.near_flat(_flat(deposit), piece.center)) < Deposit.ROCK_RADIUS:
			return deposit
	return null


func _show_deposit(deposit: Deposit) -> void:
	deposit.show_left(float(state.deposits[deposit.index]) / state.deposit_sizes[deposit.index])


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
		_add_deposit(spot, false)


## Rich ore just inside the guards' reach, so working it means dealing with them first.
func _place_rich_deposits(spots: Array[Vector3]) -> void:
	if spots.is_empty():
		return
	var middle := _flat_of(spots[0])
	var before := deposits.size()
	for ring: float in [17.0, 19.0, 21.0]:
		for i: int in 32:
			if deposits.size() - before >= _tuning.deposits_rich:
				break
			var spot := ((middle + Vector2.from_angle(i * TAU / 32.0) * ring) / Blueprint.GRID).round() * Blueprint.GRID
			if _good_deposit_spot(spot):
				_add_deposit(spot, true)


## What the other eight zones hold, in new places each game. A couple of rocks lie on the
## rise, easy to hold. Rich ones lie out by the border, where anyone can get at them. These come
## after home's, so older saves keep their numbers.
func _place_zone_deposits(land: int) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = land + 3
	for zone: int in Zones.ALL.size():
		var rich: int = Zones.ALL[zone]["rich"]
		var wanted: int = Zones.ALL[zone]["ore"] + rich
		var placed_here := 0
		for attempt: int in wanted * 200:
			if placed_here >= wanted:
				break
			var is_rich := placed_here < rich
			var on_rise := not is_rich and placed_here < rich + 2 and zone != Zones.REMNANT and attempt < 150
			var away := Vector2.from_angle(random.randf() * TAU) * (random.randf_range(8.0, 19.0) if on_rise else sqrt(random.randf()) * 220.0)
			var spot := ((Zones.rises[zone] + away) / Blueprint.GRID).round() * Blueprint.GRID
			var border := Zones.to_border(spot)
			if Zones.at(spot) != zone or border < 14.0 or is_rich and border > 34.0:
				continue
			if _good_deposit_spot(spot):
				_add_deposit(Loop.home_flat(spot), is_rich)
				placed_here += 1


func _add_deposit(spot: Vector2, rich: bool) -> void:
	var deposit := Deposit.new()
	add_child(deposit)
	deposit.position = spot_for(spot)
	deposit.setup(deposits.size(), rich)
	deposit.reset_physics_interpolation()
	deposits.append(deposit)
	_world.obstacles.add(Vector3(spot.x, spot.y, Deposit.ROCK_RADIUS), Obstacles.Kind.ORE)


func _good_deposit_spot(spot: Vector2) -> bool:
	if absf(spot.y) > Loop.ice - 15.0:
		return false
	if spot.distance_to(_flat(_player)) < 8.0 or _drop_under(Footprint.new(spot, Vector2.ONE * 4.0)) > _tuning.steepest_drop:
		return false
	for deposit: Deposit in deposits:
		if Loop.apart(spot, _flat(deposit)).length() < 12.0:
			return false
	return not _world.obstacles.touches(spot, 3.2, [Obstacles.Kind.NATURE])


static func _flat(thing: Node3D) -> Vector2:
	return _flat_of(thing.position)


static func _flat_of(spot: Vector3) -> Vector2:
	return Vector2(spot.x, spot.z)
