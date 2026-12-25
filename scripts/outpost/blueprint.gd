class_name Blueprint
extends RefCounted
## One kind of thing you can build: its name, price and size on the build grid.

const GRID: float = 2.0
const SMELTER: StringName = &"smelter"
const DRILL: StringName = &"drill"
const WALL: StringName = &"wall"
const LAMP: StringName = &"lamp"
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
	return [
		Blueprint.new(SMELTER, "Smelter", tuning.smelter_ore, 0, 2, Vector2(3.7, 3.7), 1.7, tuning.smelter_health),
		Blueprint.new(DRILL, "Drill", 0, tuning.drill_plates, 2, Vector2(3.0, 3.0), 1.5, tuning.drill_health),
		Blueprint.new(WALL, "Wall", 0, tuning.wall_plates, 1, Vector2(2.0, 0.52), 0.0, tuning.wall_health),
		Blueprint.new(LAMP, "Lamp", 0, tuning.lamp_plates, 1, Vector2(0.7, 0.7), 0.3, tuning.lamp_health),
		Blueprint.new(TURRET, "Turret", 0, tuning.turret_plates, 1, Vector2(1.4, 1.4), 0.9, tuning.turret_health),
	]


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
