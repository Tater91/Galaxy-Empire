class_name Raid
extends Node3D
## When The Remnant comes, in how many waves, from which side, and who won.

signal noticed
## The last moment before the first wave.
signal about_to_start
signal wave_started(number: int)
signal wave_cleared(number: int)
signal won
signal lost(plates_taken: int)

enum Phase { QUIET, COUNTDOWN, FIGHTING, BREAK }

const BEAM_COLOR := Color(1.0, 0.18, 0.12, 0.30)

var phase: Phase = Phase.QUIET
## Seconds until the next wave.
var left: float = 0.0
## Waves finished so far in this raid.
var wave: int = 0
var raids_won: int = 0
var ever_noticed: bool = false
## Where the next wave comes from.
var side: Vector3

var _tuning: Tuning
var _world: VerathPatch
var _outpost: Outpost
var _fight: Fight
var _player: Player
var _beam: MeshInstance3D


func setup(tuning: Tuning, world: VerathPatch, player: Player, outpost: Outpost, fight: Fight) -> void:
	_tuning = tuning
	_world = world
	_player = player
	_outpost = outpost
	_fight = fight
	_beam = MeshInstance3D.new()
	var post := CylinderMesh.new()
	post.top_radius = 1.2
	post.bottom_radius = 1.2
	post.height = 90.0
	_beam.mesh = post
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = BEAM_COLOR
	look.disable_fog = true
	_beam.material_override = look
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_beam.visible = false
	add_child(_beam)
	outpost.placed.connect(_on_placed)
	outpost.destroyed.connect(_on_destroyed)
	fight.cleared.connect(_on_cleared)


## True from the first wave to the end. Nothing is saved in between.
func running() -> bool:
	return phase == Phase.FIGHTING or phase == Phase.BREAK


## Waiting for the next wave to arrive.
func counting() -> bool:
	return phase == Phase.COUNTDOWN or phase == Phase.BREAK


func waves() -> int:
	return _tuning.raid_scouts.size()


## Starts the countdown to a raid.
func begin(seconds: float) -> void:
	ever_noticed = true
	phase = Phase.COUNTDOWN
	wave = 0
	left = seconds
	_choose_side(Vector3.INF)


func skip_wait() -> void:
	if counting():
		left = 0.0


func to_save() -> Dictionary:
	return {
		"won": raids_won,
		"noticed": ever_noticed,
		"left": left if phase == Phase.COUNTDOWN else -1.0,
		"side": [side.x, side.z],
	}


func load_save(data: Dictionary) -> void:
	raids_won = maxi(0, SaveFile.whole(data, "won"))
	ever_noticed = data.get("noticed") is bool and data["noticed"]
	var seconds := SaveFile.number(data, "left", -1.0)
	if seconds < 0.0:
		return
	begin(clampf(seconds, _tuning.raid_call_time, _tuning.raid_warning))
	var from := SaveFile.numbers(data, "side")
	if from.size() == 2:
		_set_side(_world.keep_inside(Vector3(from[0], 0, from[1]), 20.0))


func _physics_process(delta: float) -> void:
	_beam.visible = counting()
	if not counting():
		return
	left = maxf(0.0, left - delta)
	if left <= 0.0 and not _fight.active:
		_send_wave()


func _send_wave() -> void:
	if phase == Phase.COUNTDOWN:
		about_to_start.emit()
	phase = Phase.FIGHTING
	var scouts := _tuning.raid_scouts[wave]
	var at_base := roundi(scouts * _tuning.raid_base_share) if wave > 0 else 0
	_fight.start(scouts, _tuning.raid_breakers[wave], side, at_base)
	wave += 1
	wave_started.emit(wave)


func _on_cleared() -> void:
	if phase != Phase.FIGHTING:
		return
	if wave >= waves():
		phase = Phase.QUIET
		raids_won += 1
		won.emit()
		return
	phase = Phase.BREAK
	left = _tuning.raid_break
	_choose_side(side)
	wave_cleared.emit(wave)


func _on_placed(building: Building) -> void:
	if building.state.kind == Blueprint.TURRET and not ever_noticed and phase == Phase.QUIET:
		begin(_tuning.raid_warning)
		noticed.emit()


func _on_destroyed(building: Building) -> void:
	if not running() or building.state.kind != Blueprint.SMELTER or _outpost.state.count(Blueprint.SMELTER) > 0:
		return
	phase = Phase.QUIET
	var taken := _outpost.state.plates
	_outpost.state.plates = 0
	_fight.call_off(building.position)
	lost.emit(taken)


## Your base, as far as the raiders care.
func _middle() -> Vector3:
	for building: BuildingState in _outpost.buildings:
		if building.kind == Blueprint.SMELTER:
			return _outpost.buildings[building].position
	return _player.position


## Picks a side well clear of the base and, if it can, well away from the last one.
func _choose_side(last: Vector3) -> void:
	var middle := _middle()
	var best := middle
	var best_score := -INF
	for i: int in 24:
		var way := Vector2.from_angle(randf() * TAU) * _tuning.raid_distance
		var spot := _world.keep_inside(middle + Vector3(way.x, 0, way.y), 20.0)
		var score := minf(spot.distance_to(middle) / _tuning.raid_distance, 0.8)
		if last.is_finite():
			score += minf((spot - middle).angle_to(last - middle), 1.7)
		if score > best_score + 0.01:
			best = spot
			best_score = score
	_set_side(best)


func _set_side(spot: Vector3) -> void:
	side = spot
	_beam.position = spot + Vector3(0, 40.0, 0)
