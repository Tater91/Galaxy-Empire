class_name WallRun
extends RefCounted
## Works out how a plain wall continues what is on the grid already.
##
## A plain wall follows an open wall end pointing at its square, and fills in the corner
## where two of them meet. The last wall of a run turns the corner if you carry on beside
## it. Nothing else ever changes: not a wall joined at both ends, not a wall standing alone,
## and not a corner, T, cross or gate you picked yourself.

const SIDES: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]

## What the new piece should be: a straight wall, a gate, or a corner.
var kind: StringName
var turns: int
## Walls that turn the corner to meet it, each with the turns its corner piece needs.
var bends: Dictionary[BuildingState, int] = {}

var _taken: Dictionary[Vector2i, BuildingState]


## With `own_turn` the piece stays just as you turned it.
func _init(taken: Dictionary[Vector2i, BuildingState], new_kind: StringName, square: Vector2i, new_turns: int, own_turn: bool) -> void:
	_taken = taken
	kind = new_kind
	turns = new_turns
	if kind != Blueprint.WALL and kind != Blueprint.GATE:
		return
	if not own_turn:
		_follow(square)
	for side: int in SIDES.size():
		if _points(kind, turns, side):
			var beside: BuildingState = _taken.get(square + SIDES[side])
			var arm := _loose_arm(beside, side)
			if arm >= 0:
				bends[beside] = corner_turns(arm, (side + 2) % 4)


func _follow(square: Vector2i) -> void:
	var ends: Array[int] = []
	var run_sides: Array[int] = []
	for side: int in SIDES.size():
		var beside: BuildingState = _taken.get(square + SIDES[side])
		if _reaches(beside, (side + 2) % 4):
			ends.append(side)
		elif _loose_arm(beside, side) >= 0:
			run_sides.append(side)
	if ends.size() == 2 and (ends[1] - ends[0]) % 2 == 1 and kind == Blueprint.WALL:
		kind = Blueprint.WALL_CORNER
		turns = corner_turns(ends[0], ends[1])
	elif not ends.is_empty():
		turns = ends[0]
	elif not run_sides.is_empty():
		turns = run_sides[0]


## For one end of a dragged run that carries on to the `onward` side. Becomes a corner if a
## wall beside it points at its square and nothing meets it straight on. True if it did.
func corner_toward(square: Vector2i, onward: int) -> bool:
	var back := (onward + 2) % 4
	var behind: BuildingState = _taken.get(square + SIDES[back])
	if kind != Blueprint.WALL or _reaches(behind, onward) or (behind != null and bends.has(behind)):
		return false
	for side: int in [(onward + 1) % 4, (onward + 3) % 4]:
		if _reaches(_taken.get(square + SIDES[side]), (side + 2) % 4):
			kind = Blueprint.WALL_CORNER
			turns = corner_turns(side, onward)
			return true
	return false


## The side where this straight wall is joined, if it is the end of a run and could turn to
## meet something coming from `side`. -1 if it has to stay as it is.
func _loose_arm(wall: BuildingState, side: int) -> int:
	if wall == null or wall.free or wall.kind != Blueprint.WALL or wall.turns % 2 == side % 2:
		return -1
	var ahead := _joined(wall, wall.turns)
	var behind := _joined(wall, (wall.turns + 2) % 4)
	if ahead == behind:
		return -1
	return wall.turns if ahead else (wall.turns + 2) % 4


func _joined(wall: BuildingState, side: int) -> bool:
	return _reaches(_taken.get(wall.square + SIDES[side]), (side + 2) % 4)


static func _reaches(wall: BuildingState, side: int) -> bool:
	return wall != null and Blueprint.is_wall_kind(wall.kind) and _points(wall.kind, wall.turns, side)


static func _points(any_kind: StringName, any_turns: int, side: int) -> bool:
	return Blueprint.ARMS[any_kind].has(SIDES[posmod(side - any_turns, 4)])


## A corner piece reaches out to the side it is turned to and the next one around.
static func corner_turns(one: int, other: int) -> int:
	return one if (one + 1) % 4 == other else other
