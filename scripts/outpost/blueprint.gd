class_name Blueprint
extends RefCounted
## One kind of thing you can build: its name, price and size on the build grid.

const GRID: float = 2.0
const SMELTER: StringName = &"smelter"
const DRILL: StringName = &"drill"
const WALL: StringName = &"wall"
const LAMP: StringName = &"lamp"
const WALL_CORNER: StringName = &"wall_corner"
const WALL_T: StringName = &"wall_t"
const WALL_CROSS: StringName = &"wall_cross"
const GATE: StringName = &"gate"
## The sides each wall piece reaches out to, before it is turned. Every arm is half a square.
const ARMS: Dictionary[StringName, Array] = {
	WALL: [Vector2i.RIGHT, Vector2i.LEFT],
	WALL_CORNER: [Vector2i.RIGHT, Vector2i.DOWN],
	WALL_T: [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT],
	WALL_CROSS: [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP],
	GATE: [Vector2i.LEFT, Vector2i.RIGHT],
}
const WALL_THICK: float = 0.52
const TURRET: StringName = &"turret"

var kind: StringName
var title: String
var ore: int
var plates: int
## Grid squares along each side.
var squares: int
## The ground it really covers, for placing it freely.
var size: Vector2
## How much room the drone leaves around it. 0 means it flies over the top.
var drone_radius: float
## Every piece on the same number key, this one included. Empty if it is the only one.
var shapes: Array[Blueprint] = []
var health: float


func _init(new_kind: StringName, new_title: String, ore_cost: int, plate_cost: int, side: int, covers: Vector2, radius: float, toughness: float) -> void:
	kind = new_kind
	title = new_title
	ore = ore_cost
	plates = plate_cost
	squares = side
	size = covers
	drone_radius = radius
	health = toughness


## Everything that can be built, in the order of the number keys.
static func catalog(tuning: Tuning) -> Array[Blueprint]:
	var wall := _wall(WALL, "Wall", tuning.wall_plates, tuning.wall_health)
	wall.shapes = [
		wall,
		_wall(WALL_CORNER, "Corner", tuning.wall_plates, tuning.wall_health),
		_wall(WALL_T, "T", tuning.wall_plates, tuning.wall_health),
		_wall(WALL_CROSS, "Cross", tuning.wall_plates, tuning.wall_health),
		_wall(GATE, "Gate", tuning.gate_plates, tuning.wall_health),
	]
	return [
		Blueprint.new(SMELTER, "Smelter", tuning.smelter_ore, 0, 2, Vector2(3.7, 3.7), 1.7, tuning.smelter_health),
		Blueprint.new(DRILL, "Drill", 0, tuning.drill_plates, 2, Vector2(3.0, 3.0), 1.5, tuning.drill_health),
		wall,
		Blueprint.new(LAMP, "Lamp", 0, tuning.lamp_plates, 1, Vector2(0.7, 0.7), 0.3, tuning.lamp_health),
		Blueprint.new(TURRET, "Turret", 0, tuning.turret_plates, 1, Vector2(1.4, 1.4), 0.9, tuning.turret_health),
	]


static func _wall(new_kind: StringName, new_title: String, plate_cost: int, toughness: float) -> Blueprint:
	return Blueprint.new(new_kind, new_title, 0, plate_cost, 1, Vector2(GRID, WALL_THICK), 0.0, toughness)


static func is_wall_kind(any_kind: StringName) -> bool:
	return ARMS.has(any_kind)


## Any wall piece, gates included.
func is_wall() -> bool:
	return is_wall_kind(kind)


## Which ways the arms point once the piece is turned. Only wall pieces have any.
func arms_at(angle: float) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for arm: Vector2i in ARMS.get(kind, []):
		result.append(Vector2(arm).rotated(angle))
	return result


## The ground it really covers. A wall piece has one box for each arm, which can be cut
## short so that joining walls may run into each other a little.
func boxes(center: Vector2, angle: float, shorter: float = 0.0) -> Array[Footprint]:
	if not is_wall():
		return [Footprint.new(center, size, angle)]
	var result: Array[Footprint] = []
	var back := WALL_THICK * 0.5
	var ahead := GRID * 0.5 - shorter
	for arm: Vector2 in arms_at(angle):
		result.append(Footprint.new(center + arm * (ahead - back) * 0.5, Vector2(ahead + back, WALL_THICK), arm.angle()))
	return result


func price() -> String:
	return "%d ore" % ore if ore > 0 else "%d plates" % plates


## The corner square to build from when aiming at this spot.
func square_at(spot: Vector2) -> Vector2i:
	if squares % 2 == 0:
		return Vector2i((spot / GRID).round()) - Vector2i.ONE * (squares / 2)
	return Vector2i((spot / GRID).floor()) - Vector2i.ONE * (squares / 2)


func center_of(square: Vector2i) -> Vector2:
	return (Vector2(square) + Vector2.ONE * squares * 0.5) * GRID


func squares_from(square: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for z: int in squares:
		for x: int in squares:
			result.append(square + Vector2i(x, z))
	return result
