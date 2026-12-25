class_name Loop
extends RefCounted
## The planet's shape: a flat map that wraps onto a globe, with every place on it just once.
##
## East and west it loops: every place exists again one lap away, and things are drawn at the
## copy nearest the camera, so nothing ever happens at a seam. North and south it ends at a
## pole. Walk over one and you come down the other side of the globe, half a lap around, facing
## away from the pole. Here that is a half turn of everything near you, on bare ice in a storm
## too thick to see out of, so it can't be noticed.
##
## "Home" is the copy that gets saved: from minus half a lap to plus half a lap, between the poles.

## Meters around the planet. 0 means it doesn't loop.
static var size: float = 0.0
## Meters from the equator to a pole.
static var pole: float = 0.0
## Past this far from the equator there is only bare ice.
static var ice: float = 0.0


## The short way from one flat spot to another, not counting ways over a pole.
static func apart(from: Vector2, to: Vector2) -> Vector2:
	var way := to - from
	if size > 0.0:
		way.x -= roundf(way.x / size) * size
	return way


## The same between two places, ignoring height.
static func flat(from: Vector3, to: Vector3) -> Vector2:
	return apart(Vector2(from.x, from.z), Vector2(to.x, to.z))


## The way to go from one flat spot to another, over a pole if that is shorter.
static func route(from: Vector2, to: Vector2) -> Vector2:
	var best := apart(from, to)
	if size <= 0.0:
		return best
	var turned := absf(from.y) > pole
	var start := home_flat(from)
	var goal := home_flat(to)
	for side: float in [0.0, -1.0, 1.0]:
		var way := apart(start, goal)
		if side != 0.0:
			var over := over_pole(goal, start.x, side)
			way = Vector2(apart(start, over).x, over.y - start.y)
		if way.length_squared() < best.length_squared() - 0.01:
			best = -way if turned else way
	return best


## The same between two places, ignoring height.
static func route_flat(from: Vector3, to: Vector3) -> Vector2:
	return route(Vector2(from.x, from.z), Vector2(to.x, to.z))


## A spot as it lies past the pole for someone who walks over it at this x. Works both ways.
static func over_pole(spot: Vector2, at_x: float, side: float) -> Vector2:
	return Vector2(2.0 * at_x + size * 0.5 - spot.x, side * 2.0 * pole - spot.y)


## The copy of a flat spot closest to another one.
static func near_flat(spot: Vector2, to: Vector2) -> Vector2:
	return to + apart(to, spot)


## The copy of a place closest to another one.
static func near(spot: Vector3, to: Vector3) -> Vector3:
	var way := flat(to, spot)
	return Vector3(to.x + way.x, spot.y, to.z + way.y)


static func home_flat(spot: Vector2) -> Vector2:
	if size <= 0.0:
		return spot
	if absf(spot.y) > pole:
		spot = Vector2(spot.x + size * 0.5, signf(spot.y) * 2.0 * pole - spot.y)
	return Vector2(fposmod(spot.x + size * 0.5, size) - size * 0.5, spot.y)


static func home(spot: Vector3) -> Vector3:
	var flat_spot := home_flat(Vector2(spot.x, spot.z))
	return Vector3(flat_spot.x, spot.y, flat_spot.y)


## The same for a square of the build grid.
static func home_square(square: Vector2i) -> Vector2i:
	if size <= 0.0:
		return square
	var around := roundi(size / Blueprint.GRID)
	return Vector2i(posmod(square.x + around / 2, around) - around / 2, square.y)


## Where a flat spot is on a globe of size 1. Up is north, and the middle of the map faces z.
static func on_globe(spot: Vector2) -> Vector3:
	var home := home_flat(spot)
	var east := home.x / size * TAU
	var north := -home.y / pole * PI * 0.5
	return Vector3(sin(east) * cos(north), sin(north), cos(east) * cos(north))


## How deep into the ice a spot is: 0 at its edge and 1 at the pole.
static func cold(z: float) -> float:
	return 0.0 if size <= 0.0 else clampf((pole - absf(absf(z) - pole) - ice) / (pole - ice), 0.0, 1.0)
