class_name Obstacles
extends RefCounted
## Everything solid enough to steer around, sorted by where it stands so that looking up what
## is nearby stays quick on a whole planet. Each thing is its x and z position, then its radius.

enum Kind { NATURE, ORE, BUILDING, REMNANT }

const EVERYTHING: Array[Kind] = [Kind.NATURE, Kind.ORE, Kind.BUILDING, Kind.REMNANT]
## One lap of the planet has to be a whole number of these.
const CELL: float = 12.0
## Nothing in here is wider than this from its middle.
const WIDEST: float = 3.0

var _cells: Dictionary[Kind, Dictionary] = {}


func _init() -> void:
	for kind: Kind in EVERYTHING:
		_cells[kind] = {}


func add(thing: Vector3, kind: Kind) -> void:
	var cell := _cell_of(thing)
	if not _cells[kind].has(cell):
		_cells[kind][cell] = [] as Array[Vector3]
	(_cells[kind][cell] as Array[Vector3]).append(_home(thing))


func remove(thing: Vector3, kind: Kind) -> void:
	var cell := _cell_of(thing)
	if _cells[kind].has(cell):
		(_cells[kind][cell] as Array[Vector3]).erase(_home(thing))


## Whatever might reach within this distance of a spot, at the copies closest to it.
func around(spot: Vector2, reach: float, kinds: Array[Kind] = EVERYTHING) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var wide := Vector2.ONE * (reach + WIDEST)
	var low := Vector2i(((spot - wide) / CELL).floor())
	var high := Vector2i(((spot + wide) / CELL).floor())
	for x: int in range(low.x, high.x + 1):
		for z: int in range(low.y, high.y + 1):
			var cell := _home_cell(Vector2i(x, z))
			var shift := Vector3((x - cell.x) * CELL, (z - cell.y) * CELL, 0)
			for kind: Kind in kinds:
				var things: Variant = _cells[kind].get(cell)
				if things != null:
					for thing: Vector3 in things as Array[Vector3]:
						result.append(thing + shift)
	return result


## Whether the edge of anything is closer to a spot than this.
func touches(spot: Vector2, gap: float, kinds: Array[Kind] = EVERYTHING) -> bool:
	for thing: Vector3 in around(spot, gap, kinds):
		if spot.distance_to(Vector2(thing.x, thing.y)) < thing.z + gap:
			return true
	return false


func _home(thing: Vector3) -> Vector3:
	var spot := Loop.home_flat(Vector2(thing.x, thing.y))
	return Vector3(spot.x, spot.y, thing.z)


func _cell_of(thing: Vector3) -> Vector2i:
	return _home_cell(Vector2i((Loop.home_flat(Vector2(thing.x, thing.y)) / CELL).floor()))


func _home_cell(cell: Vector2i) -> Vector2i:
	if Loop.size <= 0.0:
		return cell
	var count := roundi(Loop.size / CELL)
	return Vector2i(posmod(cell.x + count / 2, count), posmod(cell.y + count / 2, count)) - Vector2i.ONE * (count / 2)
