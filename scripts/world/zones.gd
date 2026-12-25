class_name Zones
extends RefCounted
## The nine zones of Verath: where each one is, and what makes it different from the rest.
## Rows run north to south, columns west to east. Home is in the middle, but on a planet that
## loops every zone has all the others around it.

const SIDE: int = 3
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


## Meters along one side of a zone.
static func width() -> float:
	return Loop.size / SIDE


static func at(spot: Vector2) -> int:
	var place := Vector2i(((Loop.home_flat(spot) / Loop.size + Vector2.ONE * 0.5) * SIDE).floor())
	return clampi(place.y, 0, SIDE - 1) * SIDE + clampi(place.x, 0, SIDE - 1)


static func middle_of(zone: int) -> Vector2:
	return (Vector2(zone % SIDE, zone / SIDE) - Vector2.ONE) * width()


static func name_of(zone: int) -> String:
	return ALL[zone]["name"]


## How much of something there is at a spot. Changes gradually near the border between two zones.
static func mix(what: StringName, spot: Vector2, border: float = 60.0) -> float:
	var place := Loop.home_flat(spot) / width() + Vector2.ONE * (SIDE * 0.5 - 0.5)
	var low := place.floor()
	var sharp := width() / border
	var share := ((place - low - Vector2.ONE * 0.5) * sharp + Vector2.ONE * 0.5).clamp(Vector2.ZERO, Vector2.ONE)
	share = share * share * (Vector2.ONE * 3.0 - share * 2.0)
	var x := posmod(int(low.x), SIDE)
	var z := posmod(int(low.y), SIDE)
	var x_next := (x + 1) % SIDE
	var z_next := (z + 1) % SIDE
	var top := lerpf(ALL[z * SIDE + x][what], ALL[z * SIDE + x_next][what], share.x)
	var bottom := lerpf(ALL[z_next * SIDE + x][what], ALL[z_next * SIDE + x_next][what], share.x)
	return lerpf(top, bottom, share.y)
