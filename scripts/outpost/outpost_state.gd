class_name OutpostState
extends RefCounted
## The outpost as plain numbers: what you carry, what is left to dig, what is built
## and how the machines run. Knows nothing about drawing.

var ore: int = 0
var plates: int = 0
## Ore ever loaded into a smelter by hand, and plates ever picked up. Used by the tasks.
var ore_loaded: int = 0
var plates_taken: int = 0
## Hand-diggable ore left in each deposit.
var deposits: Array[int] = []
## What each deposit held to begin with.
var deposit_sizes: Array[int] = []
var buildings: Array[BuildingState] = []

var _tuning: Tuning
var _blueprints: Dictionary[StringName, Blueprint] = {}


func _init(tuning: Tuning, deposit_count: int, rich_count: int = 0) -> void:
	_tuning = tuning
	for blueprint: Blueprint in Blueprint.catalog(tuning):
		_blueprints[blueprint.kind] = blueprint
		for shape: Blueprint in blueprint.shapes:
			_blueprints[shape.kind] = shape
	# The rich ones come last, so the rest keep their numbers in older saves.
	for i: int in deposit_count:
		deposit_sizes.append(tuning.deposit_ore * (tuning.rich_holds if i >= deposit_count - rich_count else 1))
	deposits = deposit_sizes.duplicate()


func blueprint_of(building: BuildingState) -> Blueprint:
	return _blueprints[building.kind]


func blueprint_for(kind: StringName) -> Blueprint:
	return _blueprints[kind]


func center_of(building: BuildingState) -> Vector2:
	return building.at if building.free else blueprint_of(building).center_of(building.square)


func count(kind: StringName) -> int:
	return buildings.reduce(func(total: int, building: BuildingState) -> int: return total + int(building.kind == kind), 0)


## All wall pieces together, gates included.
func count_walls() -> int:
	return buildings.reduce(func(total: int, building: BuildingState) -> int: return total + int(Blueprint.is_wall_kind(building.kind)), 0)


func can_afford(blueprint: Blueprint) -> bool:
	return ore >= blueprint.ore and plates >= blueprint.plates


func dig(deposit: int) -> bool:
	if deposits[deposit] <= 0:
		return false
	deposits[deposit] -= 1
	ore += 1
	return true


func add(blueprint: Blueprint, square: Vector2i, turns: int) -> BuildingState:
	var building := BuildingState.new()
	building.square = square
	building.turns = turns
	return _add(blueprint, building)


func add_free(blueprint: Blueprint, at: Vector2, angle: float) -> BuildingState:
	var building := BuildingState.new()
	building.free = true
	building.at = at
	building.angle = angle
	building.square = blueprint.square_at(at)
	return _add(blueprint, building)


func _add(blueprint: Blueprint, building: BuildingState) -> BuildingState:
	ore -= blueprint.ore
	plates -= blueprint.plates
	building.kind = blueprint.kind
	building.health = blueprint.health
	buildings.append(building)
	link_drills()
	return building


## 1 is as good as new, 0 is gone.
func soundness(building: BuildingState) -> float:
	return clampf(building.health / blueprint_of(building).health, 0.0, 1.0)


## Whole ore or plates it still takes to make this as good as new.
func repair_cost(building: BuildingState) -> int:
	var missing := blueprint_of(building).health - building.health
	if missing <= 0.0:
		return 0
	return maxi(0, ceili((missing - building.repair_paid) / _health_per_piece(building) - 0.001))


## What repairs are paid in: whatever the building was built from. Ore you can always dig by
## hand, so a smelter can always be fixed.
func repair_pays_in(building: BuildingState) -> String:
	return "ore" if blueprint_of(building).ore > 0 else "plates"


## Puts health back and pays for it a piece at a time. False if nothing was fixed.
func repair(building: BuildingState, amount: float) -> bool:
	var blueprint := blueprint_of(building)
	var wanted := minf(amount, blueprint.health - building.health)
	if wanted <= 0.0:
		return false
	while building.repair_paid < wanted and (ore if blueprint.ore > 0 else plates) > 0:
		if blueprint.ore > 0:
			ore -= 1
		else:
			plates -= 1
		building.repair_paid += _health_per_piece(building)
	var fixed := minf(wanted, building.repair_paid)
	building.repair_paid -= fixed
	building.health += fixed
	if building.health >= blueprint.health - 0.01:
		building.health = blueprint.health
	return fixed > 0.0


## How much health one ore or plate puts back.
func _health_per_piece(building: BuildingState) -> float:
	var blueprint := blueprint_of(building)
	return blueprint.health / maxf(0.001, maxi(blueprint.ore, blueprint.plates) * _tuning.repair_price_share)


## Takes a building down. Its price and whatever was inside come back to you. A damaged one
## gives back only its share, or taking down and rebuilding would be a cheap repair.
func remove(building: BuildingState) -> void:
	var blueprint := blueprint_of(building)
	ore += floori(blueprint.ore * soundness(building)) + building.ore
	plates += floori(blueprint.plates * soundness(building)) + building.plates
	lose(building)


## Gone, with everything in it.
func lose(building: BuildingState) -> void:
	buildings.erase(building)
	link_drills()


## Points every drill at its nearest smelter in reach.
func link_drills() -> void:
	for drill: BuildingState in buildings:
		drill.feeds = null
		if drill.kind != Blueprint.DRILL:
			continue
		var nearest := _tuning.drill_feeds_within
		for smelter: BuildingState in buildings:
			if smelter.kind != Blueprint.SMELTER:
				continue
			var distance := center_of(drill).distance_to(center_of(smelter))
			if distance <= nearest:
				nearest = distance
				drill.feeds = smelter


## How much ore you could put in right now.
func room_for_ore(smelter: BuildingState) -> int:
	return mini(ore, _tuning.smelter_holds - smelter.ore)


## Empties a machine into your pack, tops a smelter up with ore, or flips a gate between
## opening by itself and staying shut. False if nothing happened.
func use(building: BuildingState) -> bool:
	var moved := 0
	if building.kind == Blueprint.SMELTER:
		moved += building.plates
		plates += building.plates
		plates_taken += building.plates
		building.plates = 0
		var load_in := room_for_ore(building)
		building.ore += load_in
		ore -= load_in
		ore_loaded += load_in
		moved += load_in
	elif building.kind == Blueprint.DRILL:
		moved += building.ore
		ore += building.ore
		building.ore = 0
	elif building.kind == Blueprint.GATE:
		building.stays_shut = not building.stays_shut
		return true
	return moved > 0


func tick(delta: float) -> void:
	for building: BuildingState in buildings:
		match building.kind:
			Blueprint.DRILL:
				_run_drill(building, delta)
			Blueprint.SMELTER:
				_run_smelter(building, delta)


func _run_drill(drill: BuildingState, delta: float) -> void:
	drill.working = drill.ore < _tuning.drill_holds
	if drill.working:
		drill.progress += delta / _tuning.drill_time * (_tuning.rich_speed if drill.rich else 1.0)
		if drill.progress >= 1.0:
			drill.progress -= 1.0
			drill.ore += 1
	if drill.feeds != null:
		var moved := mini(drill.ore, _tuning.smelter_holds - drill.feeds.ore)
		drill.ore -= moved
		drill.feeds.ore += moved


func _run_smelter(smelter: BuildingState, delta: float) -> void:
	smelter.working = smelter.ore >= _tuning.ore_per_plate and smelter.plates < _tuning.smelter_holds
	if not smelter.working:
		smelter.progress = 0.0
		return
	smelter.progress += delta / _tuning.smelt_time
	if smelter.progress >= 1.0:
		smelter.progress -= 1.0
		smelter.ore -= _tuning.ore_per_plate
		smelter.plates += 1


func to_save() -> Dictionary:
	return {
		"ore": ore,
		"plates": plates,
		"ore_loaded": ore_loaded,
		"plates_taken": plates_taken,
		"wall_pieces": true,
		"deposits": deposits.duplicate(),
		"buildings": buildings.map(func(building: BuildingState) -> Dictionary: return building.to_save()),
	}


## Fills this state from a save. Anything missing or strange is skipped.
func load_save(data: Dictionary) -> void:
	ore = maxi(0, SaveFile.whole(data, "ore"))
	plates = maxi(0, SaveFile.whole(data, "plates"))
	ore_loaded = SaveFile.whole(data, "ore_loaded")
	plates_taken = SaveFile.whole(data, "plates_taken")
	var left := SaveFile.numbers(data, "deposits")
	for i: int in mini(left.size(), deposits.size()):
		deposits[i] = clampi(int(left[i]), 0, deposit_sizes[i])
	buildings.clear()
	var saved: Variant = data.get("buildings")
	if saved is Array:
		for entry: Variant in saved as Array:
			if entry is Dictionary:
				_load_building(entry as Dictionary)
	if data.get("wall_pieces") != true:
		_fix_old_walls()
	link_drills()


## Walls used to take their shape from the walls around them. Gives each one from such a
## save the piece that looks the same, so an old base comes back unchanged.
func _fix_old_walls() -> void:
	const SIDES: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
	var walls: Dictionary[Vector2i, BuildingState] = {}
	for building: BuildingState in buildings:
		if building.kind == Blueprint.WALL and not building.free:
			walls[building.square] = building
	for square: Vector2i in walls:
		var wall := walls[square]
		var joined: Array[int] = []
		for i: int in SIDES.size():
			if walls.has(square + SIDES[i]):
				joined.append(i)
		match joined.size():
			1:
				wall.turns = joined[0]
			2:
				wall.turns = joined[0]
				if joined[1] - joined[0] != 2:
					wall.kind = Blueprint.WALL_CORNER
					# Right and up are neighbors too, going around the other way.
					if joined == [0, 3]:
						wall.turns = 3
			3:
				wall.kind = Blueprint.WALL_T
				wall.turns = (6 - joined[0] - joined[1] - joined[2] + 1) % 4
			4:
				wall.kind = Blueprint.WALL_CROSS


func _load_building(entry: Dictionary) -> void:
	var kind := StringName(str(entry.get("kind", "")))
	var square := SaveFile.numbers(entry, "square")
	if not _blueprints.has(kind) or square.size() != 2:
		return
	var building := BuildingState.new()
	building.kind = kind
	building.square = Vector2i(int(square[0]), int(square[1]))
	building.turns = posmod(SaveFile.whole(entry, "turns"), 4)
	if kind == Blueprint.WALL_CORNER and entry.has("straight_turns"):
		building.straight_turns = posmod(SaveFile.whole(entry, "straight_turns"), 4)
	for side: float in SaveFile.numbers(entry, "added_sides"):
		if WallRun.sides_of(building).size() > 2 and int(side) in WallRun.sides_of(building) and not int(side) in building.added_sides:
			building.added_sides.append(int(side))
	building.stays_shut = kind == Blueprint.GATE and entry.get("stays_shut") == true
	var at := SaveFile.numbers(entry, "at")
	if at.size() == 2:
		building.free = true
		building.at = Vector2(at[0], at[1])
		building.angle = SaveFile.number(entry, "angle")
	building.ore = maxi(0, SaveFile.whole(entry, "ore"))
	building.plates = maxi(0, SaveFile.whole(entry, "plates"))
	building.progress = clampf(SaveFile.number(entry, "progress"), 0.0, 1.0)
	var toughness := _blueprints[kind].health
	building.health = clampf(SaveFile.number(entry, "health", toughness), 1.0, toughness)
	building.repair_paid = clampf(SaveFile.number(entry, "repair_paid"), 0.0, toughness)
	buildings.append(building)
