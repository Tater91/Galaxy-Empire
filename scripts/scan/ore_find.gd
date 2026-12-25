class_name OreFind
extends RefCounted
## One place with ore that the scanner can pick up. Whatever holds ore, on the ground or
## buried in it, describes itself with one of these.

## Stays the same between sessions, so a found place stays found.
var id: String
var spot: Vector3
## Ore left to dig by hand.
var left: int
## Meters below the ground. 0 for a rock sitting on top.
var depth: float


func _init(new_id: String, new_spot: Vector3, ore_left: int, meters_down: float = 0.0) -> void:
	id = new_id
	spot = new_spot
	left = ore_left
	depth = meters_down
