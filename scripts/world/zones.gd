class_name Zones
extends RefCounted
## The nine zones of Verath: where each one is, and what makes it different from the rest.
##
## They are laid out anew for each game, from a number the save keeps. Zones differ in size and
## have crooked borders. Ridges run along the borders with passes through them, so a zone can be
## held at its passes, and each has a flat-topped rise that is good to build and fight from.
## Home stays in the middle of the map, on the same ground in every game.

const HOME: int = 4
## Where the second Remnant outpost stands, with its own rich ore.
const REMNANT: int = 8

## `trees`, `ferns`, `caps` and `rocks` are shares of what grows around home. `violet` turns
## leaves and ground purple. `hills` is how high they are next to home's. `ore` and `rich` count
## ore rocks. Home's own rocks are set in the tuning file.
const ALL: Array[Dictionary] = [
	{"name": "Glowcap Hollow", "trees": 0.8, "violet": 0.75, "ferns": 0.6, "caps": 4.0, "rocks": 0.6, "hills": 1.1, "ore": 5, "rich": 0},
	{"name": "The Thicket", "trees": 1.45, "violet": 0.1, "ferns": 1.5, "caps": 0.8, "rocks": 0.5, "hills": 0.9, "ore": 4, "rich": 0},
	{"name": "Ridgeback", "trees": 0.55, "violet": 0.3, "ferns": 0.6, "caps": 0.4, "rocks": 2.2, "hills": 1.9, "ore": 5, "rich": 1},
	{"name": "Palefern Flats", "trees": 0.3, "violet": 0.15, "ferns": 1.7, "caps": 0.5, "rocks": 0.5, "hills": 0.45, "ore": 5, "rich": 0},
	{"name": "Landfall", "trees": 1.0, "violet": 0.35, "ferns": 1.0, "caps": 1.0, "rocks": 1.0, "hills": 1.0, "ore": 0, "rich": 0},
	{"name": "Stonefield", "trees": 0.35, "violet": 0.3, "ferns": 0.4, "caps": 0.3, "rocks": 4.0, "hills": 0.8, "ore": 7, "rich": 0},
	{"name": "Violet Reach", "trees": 1.1, "violet": 1.0, "ferns": 0.9, "caps": 1.6, "rocks": 0.6, "hills": 1.0, "ore": 4, "rich": 1},
	{"name": "Greenmire", "trees": 0.9, "violet": 0.0, "ferns": 1.6, "caps": 1.2, "rocks": 0.4, "hills": 0.55, "ore": 5, "rich": 0},
	{"name": "The Old Watch", "trees": 0.5, "violet": 0.5, "ferns": 0.6, "caps": 0.6, "rocks": 1.6, "hills": 1.2, "ore": 3, "rich": 0},
]

## Meters between the points where the lay of the land is worked out ahead of time.
const STEP: float = 10.0
## In radians, on the globe. Least room between the middles of two zones, and around home.
const APART: float = 0.80
const APART_FROM_HOME: float = 1.12
## No zone has its middle closer to a pole than this.
const FARTHEST_NORTH: float = 0.95
const REMNANT_FROM_HOME: float = 1.4
## How uneven the zones are, and how crooked their borders.
const UNEVEN: float = 0.14
const CROOKED: float = 0.14
## What one zone has changes into what the next one has over this many meters.
const BLEND: float = 60.0
## The flat top of a rise, and where its slope ends.
const RISE_TOP: float = 22.0
const RISE_FOOT: float = 38.0

## The middle of each zone, and the rise in it (home has none).
static var middles: Array[Vector2] = []
static var rises: Array[Vector2] = []

static var _points: Array[Vector3] = []
static var _bonus: PackedFloat32Array = []
static var _bend: FastNoiseLite
static var _columns: int
static var _lines: int
static var _border: PackedFloat32Array = []
static var _mixes: Dictionary[StringName, PackedFloat32Array] = {}


## Lays out the zones. The same number always gives the same land.
static func lay_out(land: int) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = land
	_bend = FastNoiseLite.new()
	_bend.seed = land
	_bend.frequency = 1.5
	_bend.fractal_octaves = 2
	_place_middles(random)
	_work_out()
	_place_rises(random)


static func at(spot: Vector2) -> int:
	return _nearest(spot).x as int


static func middle_of(zone: int) -> Vector2:
	return middles[zone]


static func name_of(zone: int) -> String:
	return ALL[zone]["name"]


## About how many meters it is to the closest border.
static func to_border(spot: Vector2) -> float:
	return _read(_border, spot)


## How much of something there is at a spot. Changes gradually near the border between two zones.
static func mix(what: StringName, spot: Vector2) -> float:
	return _read(_mixes[what], spot)


## Spots spread over the globe at random, but none too close to another.
static func _place_middles(random: RandomNumberGenerator) -> void:
	var room := APART
	var tries := 0
	middles.clear()
	while middles.size() < ALL.size():
		tries += 1
		if tries % 300 == 0:
			# A bad start left no space for the rest. Begin again, a little less picky.
			middles.clear()
			room *= 0.97
		if middles.size() == HOME:
			middles.append(Vector2.ZERO)
			continue
		var up := asin(random.randf_range(-1.0, 1.0))
		var spot := Vector2(random.randf_range(-0.5, 0.5) * Loop.size, up / (PI * 0.5) * Loop.pole)
		var from_home := Loop.on_globe(spot).angle_to(Loop.on_globe(Vector2.ZERO))
		var fits := absf(up) < FARTHEST_NORTH and from_home > (REMNANT_FROM_HOME if middles.size() == REMNANT else APART_FROM_HOME)
		for other: Vector2 in middles:
			fits = fits and (other == Vector2.ZERO or Loop.on_globe(spot).angle_to(Loop.on_globe(other)) > room)
		if fits:
			middles.append(spot.round())
	_points.clear()
	_bonus.clear()
	for zone: int in ALL.size():
		_points.append(Loop.on_globe(middles[zone]))
		_bonus.append(0.10 if zone == HOME else random.randf_range(-0.5, 0.5) * UNEVEN)


## The zone a spot is in, how far off that zone's middle seems, and how much farther the next one's.
static func _nearest(spot: Vector2) -> Vector3:
	var point := Loop.on_globe(spot)
	point = (point + Vector3(_bend.get_noise_3d(point.x, point.y, point.z), _bend.get_noise_3d(point.x + 9.0, point.y, point.z), _bend.get_noise_3d(point.x, point.y + 9.0, point.z)) * CROOKED * 2.0).normalized()
	var best := 0
	var closest := INF
	var second := INF
	for zone: int in _points.size():
		var away := acos(clampf(point.dot(_points[zone]), -1.0, 1.0)) - _bonus[zone]
		if away < closest:
			second = closest
			closest = away
			best = zone
		elif away < second:
			second = away
	return Vector3(best, closest, second - closest)


static func _work_out() -> void:
	_columns = roundi(Loop.size / STEP)
	_lines = roundi(Loop.pole * 2.0 / STEP) + 1
	var meters := Loop.size / TAU
	_border.resize(_columns * _lines)
	for what: StringName in [&"trees", &"violet", &"ferns", &"caps", &"rocks", &"hills"]:
		_mixes[what] = PackedFloat32Array()
		_mixes[what].resize(_columns * _lines)
	for i: int in _columns * _lines:
		var spot := Vector2(i % _columns, i / _columns) * STEP - Vector2(Loop.size * 0.5, Loop.pole)
		var near := _nearest(spot)
		_border[i] = near.z * 0.5 * meters
		var point := Loop.on_globe(spot)
		var total := 0.0
		var shares: PackedFloat32Array = []
		for zone: int in _points.size():
			var away := acos(clampf(point.dot(_points[zone]), -1.0, 1.0)) - _bonus[zone]
			shares.append(away)
		var closest := INF
		for away: float in shares:
			closest = minf(closest, away)
		for zone: int in shares.size():
			shares[zone] = pow(maxf(0.0, 1.0 - (shares[zone] - closest) * 0.5 * meters / BLEND), 2.0)
			total += shares[zone]
		for what: StringName in _mixes:
			var sum := 0.0
			for zone: int in shares.size():
				if shares[zone] > 0.0:
					sum += shares[zone] * float(ALL[zone][what])
			_mixes[what][i] = sum / total


## A value between the points worked out ahead of time.
static func _read(values: PackedFloat32Array, spot: Vector2) -> float:
	var home := (Loop.home_flat(spot) + Vector2(Loop.size * 0.5, Loop.pole)) / STEP
	var x := int(home.x)
	var z := mini(int(home.y), _lines - 2)
	var share := home - Vector2(x, z)
	x %= _columns
	var right := (x + 1) % _columns
	var top := lerpf(values[z * _columns + x], values[z * _columns + right], share.x)
	var bottom := lerpf(values[(z + 1) * _columns + x], values[(z + 1) * _columns + right], share.x)
	return lerpf(top, bottom, share.y)


## Well inside its zone and off the ice, near the zone's middle if there is room there.
static func _place_rises(random: RandomNumberGenerator) -> void:
	rises.clear()
	for zone: int in ALL.size():
		var best := middles[zone]
		var best_score := -INF
		for attempt: int in 0 if zone == HOME else 60:
			var spot := middles[zone] + Vector2.from_angle(random.randf() * TAU) * random.randf() * 90.0
			var score := minf(_read(_border, spot), 70.0) + random.randf() * 20.0 - maxf(0.0, absf(spot.y) + RISE_FOOT + 15.0 - Loop.ice) * 10.0
			if at(spot) == zone and score > best_score:
				best = (spot / Blueprint.GRID).round() * Blueprint.GRID
				best_score = score
		rises.append(best)
