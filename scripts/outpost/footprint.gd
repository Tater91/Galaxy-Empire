class_name Footprint
extends RefCounted
## The patch of ground a piece really covers: a box that can be turned any way.
## The build grid rounds pieces up to whole squares. This is what is left without the rounding.

var center: Vector2
var half: Vector2
var angle: float


func _init(new_center: Vector2, size: Vector2, new_angle: float = 0.0) -> void:
	center = new_center
	half = size * 0.5
	angle = new_angle


## Shortest distance from the edge to a point. 0 inside.
func distance_to(point: Vector2) -> float:
	return ((point - center).rotated(-angle).abs() - half).max(Vector2.ZERO).length()


## The shortest move that gets this clear of the other one. Zero if they don't overlap.
func push_from(other: Footprint) -> Vector2:
	var best := Vector2.ZERO
	var least := INF
	var apart := center - other.center
	for turn: float in [angle, angle + PI * 0.5, other.angle, other.angle + PI * 0.5]:
		var way := Vector2.from_angle(turn)
		var overlap := _reach(way) + other._reach(way) - absf(apart.dot(way))
		if overlap <= 0.0:
			return Vector2.ZERO
		if overlap < least:
			least = overlap
			best = way * overlap * (1.0 if apart.dot(way) >= 0.0 else -1.0)
	return best


## The corners, the middles of the sides and the center.
func points() -> Array[Vector2]:
	var result: Array[Vector2] = []
	for x: float in [-half.x, 0.0, half.x]:
		for y: float in [-half.y, 0.0, half.y]:
			result.append(center + Vector2(x, y).rotated(angle))
	return result


func _reach(way: Vector2) -> float:
	return half.x * absf(way.dot(Vector2.from_angle(angle))) + half.y * absf(way.dot(Vector2.from_angle(angle + PI * 0.5)))
