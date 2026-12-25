class_name Tuning
extends Resource
## Every number that changes how the game feels. Edit data/tuning.tres, not the scripts.

@export_group("Walking")
@export var walk_speed: float = 5.5
@export var sprint_speed: float = 9.0
@export var ground_grip: float = 12.0
@export var air_grip: float = 2.5
@export var jump_speed: float = 7.0
@export var gravity: float = 19.0
@export var first_person_fov: float = 78.0

@export_group("Camera lift")
## Seconds to go from first person to overhead. The pause menu can override it.
@export var lift_time: float = 0.9
@export var overhead_fov: float = 50.0
@export var overhead_tilt_degrees: float = 58.0
## How far you can swoop: low toward the horizon, and up to looking almost straight down.
@export var tilt_lowest_degrees: float = 14.0
@export var tilt_highest_degrees: float = 86.0
## Closest the overhead camera gets to the ground.
@export var camera_clearance: float = 2.0
@export var zoom_start: float = 38.0
@export var zoom_min: float = 16.0
@export var zoom_max: float = 80.0
@export var zoom_step: float = 0.12
## Overhead sliding speed, as a share of the zoom distance per second.
@export var pan_speed: float = 0.95
## Overhead turning while the mouse wheel is held in, next to the speed you look around on foot.
@export var drag_turn: float = 1.2
## How see-through the treetops get from above. 0 is solid, 1 is gone.
@export var treetop_fade: float = 0.82
## How close to a unit a click must land, in pixels.
@export var pick_radius: float = 48.0

@export_group("Drone")
@export var drone_speed: float = 9.0
@export var drone_acceleration: float = 14.0
@export var drone_hover_height: float = 1.9
@export var drone_radius: float = 0.8

@export_group("Verath")
@export var world_seed: int = 7
## Meters all the way around the planet. It has to divide evenly by the 80 m ground tiles, and
## so does the distance from pole to pole.
@export var planet_size: float = 1600.0
## Meters from the equator to a pole. A quarter of a lap, as on a real globe.
@export var planet_pole: float = 400.0
## Past this far from the equator there is only ice and storm.
@export var planet_ice: float = 320.0
## The ground around home that was there before the planet looped. The plant counts are for it.
@export var patch_size: float = 240.0
@export var tree_count: int = 300
@export var fern_count: int = 2200
@export var mushroom_count: int = 240
@export var rock_count: int = 90

@export_group("Mining")
## Seconds of drilling for one ore by hand.
@export var dig_time: float = 0.3
@export var dig_reach: float = 4.5
## Ore you can dig by hand before a deposit runs out. Drills reach deeper and never run out.
@export var deposit_ore: int = 120
@export var deposits_near: int = 3
@export var deposits_far: int = 13
## Rich ore rocks close to the Remnant outpost, inside the reach of its guards.
@export var deposits_rich: int = 2
## How many times more a rich rock holds, and how many times faster a drill on it works.
@export var rich_holds: int = 3
@export var rich_speed: float = 2.0

@export_group("Scanner")
## How far the pulse reaches, in meters, and how many seconds it takes to get there.
@export var scan_range: float = 60.0
@export var scan_time: float = 1.6
## Seconds before you can scan again.
@export var scan_wait: float = 4.0
## Seconds the marks stay on screen when you are on foot.
@export var scan_marks_last: float = 25.0

@export_group("Machines")
@export var ore_per_plate: int = 2
@export var smelt_time: float = 1.5
@export var smelter_holds: int = 40
## Seconds for a drill to bring up one ore.
@export var drill_time: float = 1.5
@export var drill_holds: int = 40
## A drill this close to a smelter feeds it by itself, measured center to center.
@export var drill_feeds_within: float = 16.0
@export var use_reach: float = 5.0

@export_group("Building")
@export var build_reach: float = 14.0
## Most the ground may rise or fall under a piece.
@export var steepest_drop: float = 1.4
## Degrees per press of R when placing freely. Holding it keeps turning.
@export var free_turn_degrees: float = 15.0
@export var smelter_ore: int = 20
@export var drill_plates: int = 12
@export var wall_plates: int = 2
@export var gate_plates: int = 4
## The most walls you can drag out in one go, and how far off you can aim while you do it on foot.
@export var drag_longest: int = 40
@export var drag_reach: float = 60.0
## Placing freely, a stretch this close to a 45 degree line is pulled straight.
@export var drag_straightens_within: float = 4.0
## A gate opens when you are this close to it.
@export var gate_opens_within: float = 2.8
@export var gate_speed: float = 4.0
## How close you have to aim to the end of a wall for the next piece to join it.
@export var wall_end_reach: float = 0.9
@export var lamp_plates: int = 3

@export_group("You in a fight")
@export var player_health: float = 100.0
## Seconds without being hit before you start to heal.
@export var heal_after: float = 5.0
@export var heal_per_second: float = 12.0
## Seconds between going down and waking up at your base.
@export var wake_after: float = 5.0
## Seconds after waking up when nothing can hurt you.
@export var wake_safe_time: float = 2.0

@export_group("Rifle")
@export var rifle_damage: float = 14.0
@export var rifle_shots_per_second: float = 8.0
@export var rifle_range: float = 160.0
## Heat runs from 0 to 1. At 1 the rifle locks until it is fully cool.
## How close a shot may pass and still hit, in meters, and extra for each meter of distance.
@export var rifle_forgive: float = 0.35
@export var rifle_forgive_far: float = 0.022
@export var rifle_heat_per_shot: float = 0.055
@export var rifle_cool_per_second: float = 0.55
@export var rifle_cool_delay: float = 0.25

@export_group("Launcher")
@export var launcher_damage: float = 90.0
## Share of the damage left at the very edge of the blast.
@export var launcher_edge_share: float = 0.2
@export var launcher_blast: float = 3.8
@export var launcher_reload: float = 2.8
@export var launcher_speed: float = 34.0
@export var launcher_drop: float = 9.0

@export_group("Scouts")
@export var scouts_called: int = 4
@export var scout_health: float = 40.0
@export var scout_speed: float = 9.5
## Speed while circling you, slower so you can track them.
@export var scout_circle_speed: float = 7.0
@export var scout_acceleration: float = 24.0
@export var scout_hover: float = 1.3
## How high a Scout climbs when walls or trees keep it from seeing you.
@export var scout_climb: float = 4.8
@export var scout_climb_after: float = 2.0
## How far from you they circle.
@export var scout_circle: float = 11.0
@export var scout_sight: float = 24.0
@export var scout_start_distance: float = 52.0
## Seconds of glowing before it fires, so you can react.
@export var scout_warn_time: float = 0.45
@export var scout_burst: int = 3
@export var scout_burst_gap: float = 0.14
@export var scout_rest_min: float = 1.9
@export var scout_rest_max: float = 3.1
@export var scout_bolt_damage: float = 5.0
@export var scout_building_damage: float = 2.0
@export var scout_bolt_speed: float = 30.0
@export var scout_spread_degrees: float = 2.0
## Most Scouts that may be shooting at the same moment.
@export var scouts_firing_at_once: int = 2

@export_group("Breakers")
@export var breaker_health: float = 260.0
## Share of rifle and turret damage that gets through the armor.
@export var breaker_armor_lets_in: float = 0.08
@export var breaker_speed: float = 2.8
## How fast it turns, in radians per second. You can outrun this to get behind it.
@export var breaker_turn: float = 0.9
@export var breaker_reach: float = 1.5
@export var breaker_slam_every: float = 1.8
@export var breaker_slam_damage: float = 45.0
@export var breaker_player_damage: float = 30.0

@export_group("Turrets")
@export var turret_plates: int = 15
@export var turret_range: float = 28.0
@export var turret_shots_per_second: float = 2.5
@export var turret_damage: float = 7.0
## Share of its shots that hit.
@export var turret_hits: float = 0.75

@export_group("Damage and repair")
@export var smelter_health: float = 320.0
@export var drill_health: float = 180.0
@export var wall_health: float = 135.0
@export var lamp_health: float = 45.0
@export var turret_health: float = 200.0
## Health put back each second while you hold the repair key.
@export var repair_per_second: float = 60.0
## What fixing something from nothing costs, as a share of its price. A scratch costs a scratch's worth.
@export_range(0.0, 1.0) var repair_price_share: float = 0.5

@export_group("Remnant outpost")
@export var post_scouts: int = 5
@export var post_breakers: int = 1
@export var post_core_health: float = 520.0
@export var post_shed_health: float = 240.0
@export var post_generator_health: float = 160.0
## Share of a rifle shot that counts against its buildings. The launcher does full damage.
@export var rifle_against_buildings: float = 0.35
## How near you get before you are told what the place is.
@export var post_seen_within: float = 48.0
## How near you get before the guards turn on you.
@export var post_guarded_within: float = 22.0
## Get farther away than this and they give up and go home.
@export var post_chase_within: float = 60.0
@export var post_calms_after: float = 5.0

@export_group("Raid")
## Seconds of warning when you call a raid yourself.
@export var raid_call_time: float = 20.0
@export var raid_break: float = 45.0
@export var raid_distance: float = 60.0
## Raiders in each wave.
@export var raid_scouts: Array[int] = [6, 8]
@export var raid_breakers: Array[int] = [0, 1]
## Share of the Scouts that shoot your turrets and drills instead of you, after the first group. 0 turns it off.
@export var raid_base_share: float = 0.35
## How many Scouts may shoot at the base at once. They don't count against the ones shooting at you.
@export var base_scouts_firing_at_once: int = 2

@export_group("Saving")
@export var autosave_every: float = 60.0
