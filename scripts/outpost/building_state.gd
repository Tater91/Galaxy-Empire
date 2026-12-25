class_name BuildingState
extends RefCounted
## The plain facts about one building. This is what gets saved.

var kind: StringName
var square: Vector2i
var turns: int = 0
## For a straight wall that turned the corner by itself: how it was turned before. -1 if not.
var straight_turns: int = -1
## Sides where it got an arm to meet a piece built there. Each goes again with that piece.
var added_sides: Array[int] = []
## For a gate: it no longer opens by itself when you walk up.
var stays_shut: bool = false
## Placed off the grid. Then `at` and `angle` say where it stands, not the square and turns.
var free: bool = false
var at: Vector2
var angle: float = 0.0
var ore: int = 0
var plates: int = 0
var progress: float = 0.0
var health: float = 0.0
## Health already paid for but not put back yet, so small repairs add up to a fair price.
var repair_paid: float = 0.0

## Worked out from where things stand, so not saved.
var feeds: BuildingState
var working: bool = false
## A drill standing on a rich ore rock.
var rich: bool = false


## Which way it faces, on the grid or off it.
func facing() -> float:
	return angle if free else turns * PI * 0.5


func to_save() -> Dictionary:
	var result := {
		"kind": String(kind),
		"square": [square.x, square.y],
		"turns": turns,
		"ore": ore,
		"plates": plates,
		"progress": progress,
		"health": health,
		"repair_paid": repair_paid,
	}
	if straight_turns >= 0:
		result["straight_turns"] = straight_turns
	if not added_sides.is_empty():
		result["added_sides"] = added_sides.duplicate()
	if stays_shut:
		result["stays_shut"] = true
	if free:
		result["at"] = [at.x, at.y]
		result["angle"] = angle
	return result
