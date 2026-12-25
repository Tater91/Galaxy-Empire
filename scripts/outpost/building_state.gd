class_name BuildingState
extends RefCounted
## The plain facts about one building. This is what gets saved.

var kind: StringName
var square: Vector2i
var turns: int = 0
var ore: int = 0
var plates: int = 0
var progress: float = 0.0

## Worked out from where things stand, so not saved.
var feeds: BuildingState
var working: bool = false


func to_save() -> Dictionary:
	return {
		"kind": String(kind),
		"square": [square.x, square.y],
		"turns": turns,
		"ore": ore,
		"plates": plates,
		"progress": progress,
	}
