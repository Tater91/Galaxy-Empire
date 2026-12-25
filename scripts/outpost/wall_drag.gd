class_name WallDrag
extends RefCounted
## A run of plain walls dragged out in one go, turning wherever a corner was locked.
##
## It ends early at the first thing in its way, or when the plates run out. On the grid
## its corners are corner pieces, and its two ends join up with what is there already. Off
## the grid each stretch goes at any angle and ends exactly where you aim: when that isn't a
## whole number of walls, they overlap a little instead of leaving a gap.

## How far a wall reaches past a locked corner if it can, to fill the notch on its outside.
const PAST_CORNER: float = 0.15

## How each wall goes in. Empty when the run is off the grid.
var plans: Array[WallRun] = []
var squares: Array[Vector2i] = []
## The middle of each wall, and which way it faces.
var spots: Array[Vector2] = []
var angles: Array[float] = []
## Why it ended early, and where the next wall would have gone. Empty if it got there.
var stopped: String = ""
var stopped_at: Vector2
var stopped_angle: float = 0.0
## Every standing wall that turns the corner to meet it. Null when there are none to show.
var bends: WallRun

var _outpost: Outpost
var _wall: Blueprint


func _init(outpost: Outpost, wall: Blueprint) -> void:
	_outpost = outpost
	_wall = wall


## Through these squares, each straight across or straight down from the one before.
## Starting on a standing wall carries on from it.
func on_grid(corners: Array[Vector2i], longest: int) -> void:
	var path: Array[Vector2i] = [corners[0]]
	for corner: Vector2i in corners.slice(1):
		while path[-1] != corner:
			path.append(path[-1] + (corner - path[-1]).sign())
	if path.size() > 1 and _wall_stands_on(path[0]):
		path.pop_front()
	# Ending on the first square means closing the shape.
	if path.size() > 4 and path[-1] == path[0]:
		path.pop_back()
	for i: int in mini(path.size(), longest):
		var shape := _shape_at(path, i)
		var problem := _outpost.problem_with(_outpost.state.blueprint_for(shape[0]), path[i], shape[1])
		if path[i] in squares:
			problem = "The run crosses itself"
		if not _room_for(_wall.center_of(path[i]), shape[1] * PI * 0.5, problem):
			break
		squares.append(path[i])
	if squares.is_empty():
		return
	for i: int in squares.size():
		var shape := _shape_at(squares, i)
		var plan := _outpost.plan_wall(_outpost.state.blueprint_for(shape[0]), squares[i], shape[1], true)
		plans.append(plan)
	if not _closes(squares):
		var alone := _side(path[0], path[1]) if path.size() > 1 else 0
		_join_end(0, _side(squares[0], squares[1]) if squares.size() > 1 else alone)
		_join_end(squares.size() - 1, _side(squares[-1], squares[-2]) if squares.size() > 1 else (alone + 2) % 4)
	bends = _outpost.plan_wall(_wall, squares[0], 0, true)
	bends.bends = plans[0].bends.duplicate()
	bends.bends.merge(plans[-1].bends)
	if not _outpost.problem_with_plan(bends).is_empty():
		for plan: WallRun in plans:
			plan.bends.clear()
		bends.bends.clear()
	for i: int in plans.size():
		angles[i] = plans[i].turns * PI * 0.5


## Off the grid, from point to point.
func anywhere(corners: Array[Vector2], longest: int) -> void:
	for i: int in corners.size() - 1:
		var way := corners[i].direction_to(corners[i + 1])
		var length := maxf(corners[i].distance_to(corners[i + 1]), Blueprint.GRID)
		# A hair over a whole number of walls doesn't need one more.
		var count := maxi(1, ceili(length / Blueprint.GRID - 0.01))
		# Reach past locked corners only with length to spare, never by paying for a wall.
		var starts := i > 0
		var ends := i < corners.size() - 2
		var past := clampf((count * Blueprint.GRID - length) / maxi(1, int(starts) + int(ends)), 0.0, PAST_CORNER)
		var from := corners[i] - (way * past if starts else Vector2.ZERO)
		length += past * (int(starts) + int(ends))
		for k: int in count:
			if spots.size() >= longest:
				return
			var along := Blueprint.GRID * 0.5
			if count > 1:
				along += (length - Blueprint.GRID) * k / (count - 1)
			var spot := from + way * along
			if not _room_for(spot, way.angle(), _outpost.problem_with_free(_wall, spot, way.angle())):
				return


func build() -> void:
	for i: int in spots.size():
		if plans.is_empty():
			_outpost.build_free(_wall, spots[i], angles[i])
		else:
			_outpost.build_plan(plans[i], squares[i])


## What it makes and costs, and why it ends early if it does.
func words() -> String:
	var count := spots.size()
	if count == 0:
		return stopped
	var result := "%d %s, %d plates" % [count, "wall" if count == 1 else "walls", count * _wall.plates]
	return result if stopped.is_empty() else "%s\nEnds early: %s" % [result, stopped]


func _room_for(spot: Vector2, angle: float, problem: String) -> bool:
	if problem.is_empty() and _outpost.state.plates < _wall.plates * (spots.size() + 1):
		problem = "You are out of plates"
	if not problem.is_empty():
		stopped = problem
		stopped_at = spot
		stopped_angle = angle
		return false
	spots.append(spot)
	angles.append(angle)
	return true


## The kind and turns of the wall at this step, from the squares before and after it.
static func _shape_at(path: Array[Vector2i], index: int) -> Array:
	var around: Array[int] = []
	var closed := _closes(path)
	if index > 0 or closed:
		around.append(_side(path[index], path[index - 1]))
	if index < path.size() - 1 or closed:
		around.append(_side(path[index], path[(index + 1) % path.size()]))
	if around.is_empty():
		return [Blueprint.WALL, 0]
	if around.size() == 1 or around[0] % 2 == around[1] % 2:
		return [Blueprint.WALL, around[0]]
	return [Blueprint.WALL_CORNER, WallRun.corner_turns(around[0], around[1])]


## Whether the last wall points at the first one, or the other way around.
static func _closes(path: Array[Vector2i]) -> bool:
	if path.size() < 4 or (path[0] - path[-1]).length_squared() != 1:
		return false
	return path[-1] * 2 - path[-2] == path[0] or path[0] * 2 - path[1] == path[-1]


static func _side(from: Vector2i, to: Vector2i) -> int:
	return WallRun.SIDES.find((to - from).sign())


## Turns an end of the run into a corner if that joins it to a wall pointing at it.
func _join_end(index: int, onward: int) -> void:
	var plan := plans[index]
	var before := plan.turns
	if not plan.corner_toward(squares[index], onward):
		return
	if not _outpost.problem_with(_outpost.state.blueprint_for(plan.kind), squares[index], plan.turns).is_empty():
		plan.kind = Blueprint.WALL
		plan.turns = before


func _wall_stands_on(square: Vector2i) -> bool:
	return _outpost.state.buildings.any(func(each: BuildingState) -> bool:
		return not each.free and each.square == Loop.home_square(square) and Blueprint.is_wall_kind(each.kind))
