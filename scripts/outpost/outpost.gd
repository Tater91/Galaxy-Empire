class_name Outpost
extends Node3D
## Your base on the ground: ore deposits, buildings, and the rules for where they fit.

var state: OutpostState
var blueprints: Array[Blueprint] = []
var deposits: Array[Deposit] = []
var buildings: Dictionary[BuildingState, Building] = {}

var _tuning: Tuning
var _world: VerathPatch
var _player: Player
## Trees and the pod, before anything of ours was added.
var _nature: Array[Vector3] = []
var _taken: Dictionary[Vector2i, BuildingState] = {}
var _obstacles: Dictionary[BuildingState, Vector3] = {}
var _from_above: bool = false


func setup(tuning: Tuning, world: VerathPatch, player: Player) -> void:
	_tuning = tuning
	_world = world
	_player = player
	_nature = world.obstacles.duplicate()
	blueprints = Blueprint.catalog(tuning)
	_place_deposits()
	state = OutpostState.new(tuning, deposits.size())


func load_save(data: Dictionary) -> void:
	state.load_save(data)
	var sound: Array[BuildingState] = []
	for building: BuildingState in state.buildings:
		if _overlaps(state.blueprint_of(building), building.square):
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
func problem_with(blueprint: Blueprint, square: Vector2i) -> String:
	var center := blueprint.center_of(square)
	var half := blueprint.squares * Blueprint.GRID * 0.5
	var limit := _world.half_size - 14.0
	if absf(center.x) > limit or absf(center.y) > limit:
		return "Too close to the edge"
	if _overlaps(blueprint, square):
		return "Something is already built here"
	var on_deposit := _deposit_touching(center, half)
	if blueprint.kind == Blueprint.DRILL:
		if on_deposit == null or not _flat(on_deposit).is_equal_approx(center):
			return "A drill has to go on an ore rock"
	elif on_deposit != null:
		return "The ore rock is in the way"
	for thing: Vector3 in _nature:
		if _distance_to_box(Vector2(thing.x, thing.y), center, half) < thing.z:
			return "A tree or the pod is in the way"
	if _distance_to_box(_flat(_player), center, half) < 0.45:
		return "You are standing there"
	if blueprint.kind != Blueprint.DRILL and _drop_under(center, half) > _tuning.steepest_drop:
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


func build(blueprint: Blueprint, square: Vector2i, turns: int) -> void:
	_spawn(state.add(blueprint, square, turns))
	_refresh_links()


func remove(building: Building) -> void:
	var gone := building.state
	state.remove(gone)
	buildings.erase(gone)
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
	return _world.obstacles.all(func(thing: Vector3) -> bool: return center.distance_to(Vector2(thing.x, thing.y)) > thing.z + 0.6)


func _physics_process(delta: float) -> void:
	state.tick(delta)


func _spawn(building: BuildingState) -> void:
	var blueprint := state.blueprint_of(building)
	var node := Building.new()
	add_child(node)
	node.position = spot_for(blueprint.center_of(building.square))
	node.setup(building)
	node.reset_physics_interpolation()
	node.show_label(_from_above)
	_world.clear_plants(node.position, blueprint.squares * Blueprint.GRID * 0.5 + 0.3)
	buildings[building] = node
	for square: Vector2i in blueprint.squares_from(building.square):
		_taken[square] = building
	if blueprint.drone_radius > 0.0:
		var thing := Vector3(node.position.x, node.position.z, blueprint.drone_radius)
		_obstacles[building] = thing
		_world.obstacles.append(thing)


## Redraws whatever depends on its neighbors: wall joints and drill pipes.
func _refresh_links() -> void:
	for building: BuildingState in buildings:
		if building.kind == Blueprint.DRILL:
			buildings[building].show_pipe(buildings[building.feeds if building.feeds != null else building])
		elif building.kind == Blueprint.WALL:
			var joined: Array[Vector2i] = []
			for side: Vector2i in Building.WALL_SIDES:
				var beside: BuildingState = _taken.get(building.square + side)
				if beside != null and beside.kind == Blueprint.WALL:
					joined.append(side)
			buildings[building].show_wall(joined)


func _overlaps(blueprint: Blueprint, square: Vector2i) -> bool:
	return blueprint.squares_from(square).any(func(each: Vector2i) -> bool: return _taken.has(each))


func _drop_under(center: Vector2, half: float) -> float:
	var low := INF
	var high := -INF
	for x: float in [-half, 0.0, half]:
		for z: float in [-half, 0.0, half]:
			var height := _world.height_at(center.x + x, center.y + z)
			low = minf(low, height)
			high = maxf(high, height)
	return high - low


func _deposit_touching(center: Vector2, half: float) -> Deposit:
	for deposit: Deposit in deposits:
		if _distance_to_box(_flat(deposit), center, half) < Deposit.ROCK_RADIUS:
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
	if spot.distance_to(_flat(_player)) < 8.0 or _drop_under(spot, 2.0) > _tuning.steepest_drop:
		return false
	for deposit: Deposit in deposits:
		if spot.distance_to(_flat(deposit)) < 12.0:
			return false
	return _nature.all(func(thing: Vector3) -> bool: return spot.distance_to(Vector2(thing.x, thing.y)) > thing.z + 3.2)


static func _distance_to_box(point: Vector2, center: Vector2, half: float) -> float:
	var outside := (point - center).abs() - Vector2.ONE * half
	return outside.max(Vector2.ZERO).length()


static func _flat(thing: Node3D) -> Vector2:
	return Vector2(thing.position.x, thing.position.z)
