class_name DigRules
extends RefCounted
## Every number that decides how hard the ground is and how fast it breaks. Tune them here.

enum { DIRT, ROCK, ORE, HARD }

## Health is for one cubic meter. One bite is two to four of them.
const MATERIALS: Array[Dictionary] = [
	{"name": "Dirt", "health": 15.0, "color": Color(0.80, 0.55, 0.36)},
	{"name": "Rock", "health": 30.0, "color": Color(0.78, 0.72, 0.86)},
	{"name": "Ore", "health": 45.0, "color": Color(1.0, 0.62, 0.22)},
	{"name": "Hard rock", "health": 120.0, "color": Color(0.45, 0.80, 0.95)},
]
## `power` is health taken off each second. `against` is how well it bites into each material above:
## 1 is normal, 0.5 is half speed. `brush` is the biggest bite, as a radius in meters.
const DRILLS: Array[Dictionary] = [
	{"name": "Hand drill", "power": 120.0, "against": [1.0, 1.0, 1.0, 0.5], "brush": 1.0},
	{"name": "Heavy drill", "power": 240.0, "against": [1.0, 1.0, 1.0, 1.0], "brush": 1.25},
	{"name": "Diamond drill", "power": 480.0, "against": [1.0, 1.0, 1.0, 1.5], "brush": 1.5},
]
## Dirt goes this far down from the untouched surface. Hard rock starts this far down.
const DIRT_DEEP: float = 2.5
const HARD_DEEP: float = 20.0
## Ground you started on and left heals after this many seconds.
const HEALS_AFTER: float = 120.0
## Bites are lumps, not balls: this much bigger or smaller from place to place, as a share.
const LUMPY: float = 0.22


## Health one cubic meter has against this drill. Twice as much means half as fast.
static func toughness(material: int, drill: int) -> float:
	return MATERIALS[material].health / DRILLS[drill].against[material]


## Cubic meters a second this drill puts back when filling.
static func fill_speed(drill: int) -> float:
	return DRILLS[drill].power / MATERIALS[ROCK].health
