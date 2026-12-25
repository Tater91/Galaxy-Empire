class_name Loop
extends RefCounted
## The planet has no edge. Every place on it exists again one lap away in each direction, and
## this works out which copy of a place is the close one.
##
## Things are drawn at whichever copy is nearest the camera, so nothing ever happens at a seam:
## ground you walk away from is moved around to the front of you, out of sight.
## "Home" is the copy that gets saved, from minus half a lap to plus half a lap.

## Meters around the planet. 0 means it doesn't loop.
static var size: float = 0.0


## The short way from one flat spot to another.
static func apart(from: Vector2, to: Vector2) -> Vector2:
	var way := to - from
	return way if size <= 0.0 else way - (way / size).round() * size


## The same between two places, ignoring height.
static func flat(from: Vector3, to: Vector3) -> Vector2:
	return apart(Vector2(from.x, from.z), Vector2(to.x, to.z))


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
	return Vector2(fposmod(spot.x + size * 0.5, size), fposmod(spot.y + size * 0.5, size)) - Vector2.ONE * size * 0.5


static func home(spot: Vector3) -> Vector3:
	var flat_spot := home_flat(Vector2(spot.x, spot.z))
	return Vector3(flat_spot.x, spot.y, flat_spot.y)


## The same for a square of the build grid.
static func home_square(square: Vector2i) -> Vector2i:
	if size <= 0.0:
		return square
	var around := roundi(size / Blueprint.GRID)
	return Vector2i(posmod(square.x + around / 2, around), posmod(square.y + around / 2, around)) - Vector2i.ONE * (around / 2)
