extends "res://tests/stage3_check.gd"
## Plays the defense part of stage 3: turret, warning, both waves, the Breaker, repairs, losing, winning.
## Run: godot --headless --path . --script res://tests/raid_check.gd
## Add `-- --shots=/some/folder` (with a display) to save pictures along the way.

const HOME := Vector2i(6, 0)


func _run() -> void:
	seed(9)
	save_at = "user://raid_check.json"
	root.size = Vector2i(1600, 900)
	Engine.max_physics_steps_per_frame = 40
	for ending: String in ["", ".backup", ".old"]:
		if FileAccess.file_exists(save_at + ending):
			DirAccess.remove_absolute(save_at + ending)
	await _start()
	_build_base()
	await _wait(0.2)
	_check_words_fit()
	await _check_noticed()
	await _check_first_wave()
	await _check_repairs()
	await _check_second_wave()
	await _check_breaker_march()
	await _check_base_hunters()
	await _check_rifle_aim()
	print("%d of %d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)


func _build_base() -> void:
	game.step = Game.Step.TURRET
	game.fight.fights_won = 1
	game.outpost.state.ore = 100
	game.outpost.state.plates = 100
	game.outpost.build(_piece(Blueprint.SMELTER), HOME, 0)
	_stand(Vector2(2, 2))


## Nothing at the top or bottom of the screen may run into something else.
func _check_words_fit() -> void:
	var hud := game.hud
	var too_wide := PackedStringArray()
	var lines: Array = Game.TASKS.values()
	for line: String in lines:
		hud._task.text = line
		hud._task.reset_size()
		if hud._task.get_global_rect().intersects(hud._status.get_global_rect()):
			too_wide.append(line)
	for line: String in [Hud.FIRST_PERSON_KEYS, Hud.OVERHEAD_KEYS]:
		hud._keys.text = line
		hud._keys.reset_size()
		if hud._keys.size.x > 1580.0:
			too_wide.append("%s (%d)" % [line.left(12), hud._keys.size.x])
	_check("the words on screen fit %s" % too_wide, too_wide.is_empty())


func _check_noticed() -> void:
	var turret := _piece(Blueprint.TURRET)
	var spot := _open_place(turret, Vector2(4, 6))
	_stand(spot + Vector2(-5, 0))
	_look_at(game.outpost.spot_for(spot))
	await _tap(KEY_5)
	await _wait(0.1)
	await _shot("1_turret_preview")
	_click(MIDDLE, MOUSE_BUTTON_LEFT)
	await _wait(0.2)
	await _tap(KEY_5)
	_check("5 builds a turret for 15 plates", game.outpost.state.count(Blueprint.TURRET) == 1 and game.outpost.state.plates == 85)
	_check("nobody comes just because of a turret", game.raid.phase == Raid.Phase.QUIET)
	_check("the task moved on", game.step == Game.Step.NEIGHBOR)
	game.outpost.build(_piece(Blueprint.TURRET), _open_square(_piece(Blueprint.TURRET), Vector2(20, 4)), 0)
	await _tap(KEY_G)
	await _wait(0.1)
	_check("G calls a practice raid", game.raid.phase == Raid.Phase.COUNTDOWN and game.raid.left > game.tuning.raid_call_time - 1.0)
	_look_at(game.raid.side + Vector3(0, 8, 0))
	await _wait(0.2)
	await _shot("2_warning")
	_check("a beam marks the side they come from", game.raid._beam.visible and game.raid.side.distance_to(game.outpost.spot_for(Vector2(14, 2))) > 35.0)


func _check_first_wave() -> void:
	_stand(Vector2(6, 4))
	game.outpost.state.plates = 60
	await _tap(KEY_G)
	await _wait(0.2)
	_check("G skips the wait: 6 Scouts, no Breaker", _count(false) == 6 and _count(true) == 0)
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(save_at))
	_check("it saved just before", int(saved["outpost"]["plates"]) == 60)
	game.outpost.state.plates = 61
	game.save_game()
	saved = JSON.parse_string(FileAccess.get_file_as_string(save_at))
	_check("and doesn't save during a raid", int(saved["outpost"]["plates"]) == 60)
	# Two turrets on their own, with you just standing there.
	Engine.time_scale = 3.0
	var waited := 0.0
	var shot_at := false
	while waited < 60.0 and game.fight.raiders.size() > 3:
		await _wait(0.2)
		waited += 0.2
		if not shot_at and game.outpost.buildings.values().any(func(each: Building) -> bool: return each.gun != null and each.gun.target != null):
			shot_at = true
			Engine.time_scale = 1.0
			await _shot("3_turret_firing")
			Engine.time_scale = 3.0
	Engine.time_scale = 1.0
	print("      two turrets alone took down 3 Scouts in %.0f s" % waited)
	_check("turrets shoot raiders by themselves", waited < 60.0)
	_wreck_all()
	await _wait(0.2)
	_check("45 seconds between waves", game.raid.phase == Raid.Phase.BREAK and game.raid.left > 43.0)


func _check_repairs() -> void:
	var wall := _piece(Blueprint.WALL)
	var square := _open_square(wall, Vector2(8, 8))
	game.outpost.state.plates = 20
	game.outpost.build(wall, square, 0)
	var state := game.outpost.state.buildings[-1]
	var building := game.outpost.buildings[state]
	game.outpost.hurt(building, 90.0)
	await _face(building.position + Vector3(0, 0.9, 0), 3.0)
	await _wait(0.1)
	# Bolts from the wave before can still be in the air, so ask the wall how hurt it is.
	var hurt_to := "%d%%" % ceili(game.outpost.state.soundness(state) * 100.0)
	_check("a damaged piece says how to fix it (%s)" % game._prompt(), game._prompt().contains("Hold H to repair: 1 plate   (%s)" % hurt_to) and game.outpost.state.soundness(state) < 0.35)
	await _shot("4_damaged_wall")
	await _hold(KEY_H, 0.6)
	var partly := game.outpost.state.soundness(state)
	await _wait(0.3)
	_check("holding H repairs it, letting go stops (%.0f%%)" % (partly * 100.0), partly > 0.4 and partly < 1.0 and game.outpost.state.soundness(state) == partly)
	await _hold(KEY_H, 1.2)
	_check("until it is as good as new, for 1 plate in all", game.outpost.state.soundness(state) == 1.0 and game.outpost.state.plates == 17)
	_check_repair_prices()
	game.outpost.hurt(building, 70.0)
	var before := game.outpost.state.plates
	game.outpost.remove(building)
	_check("taking down a damaged piece pays back less", game.outpost.state.plates == before)
	game.outpost.build(wall, square, 0)
	game.outpost.hurt(game.outpost.buildings[game.outpost.state.buildings[-1]], 1000.0)
	_check("enough damage destroys it", game.outpost.state.count(Blueprint.WALL) == 0 and game.outpost.problem_with(wall, square).is_empty())


func _check_repair_prices() -> void:
	var state := game.outpost.state
	var had := Vector2i(state.ore, state.plates)
	var smelter := state.buildings[0]
	# Stray shots from the wave before may have chipped it already.
	var full := state.blueprint_of(smelter).health
	print("      the smelter was at %.0f%% before this" % (smelter.health / full * 100.0))
	smelter.health = full * 0.01
	state.ore = 0
	_check("no ore, no repair", not state.repair(smelter, 50.0) and game._repair_words(smelter) == "Repair needs 10 ore. You have none")
	state.ore = 4
	state.plates = 0
	for i: int in 200:
		state.repair(smelter, 5.0)
	_check("4 ore fixes 4 ore's worth, and a smelter never needs plates", state.ore == 0 and is_equal_approx(smelter.health, full * 0.41))
	state.ore = 50
	for i: int in 200:
		state.repair(smelter, 5.0)
	_check("all of it costs half the price of a new one", smelter.health == full and state.ore == 44)
	state.ore = had.x
	state.plates = had.y


func _check_second_wave() -> void:
	await _tap(KEY_G)
	await _wait(0.2)
	_check("wave 2: 8 Scouts and a Breaker", _count(false) == 8 and _count(true) == 1)
	for raider: Raider in game.fight.raiders.duplicate():
		if raider is Scout:
			raider.take_hit(1000.0)
	for state: BuildingState in game.outpost.state.buildings.duplicate():
		if state.kind == Blueprint.TURRET:
			game.outpost.remove(game.outpost.buildings[state])
	var breaker := _breaker()
	breaker.set_physics_process(false)
	breaker.position = game.world.on_ground(0, -9) + Vector3(0, Breaker.RIDE_HEIGHT, 0)
	breaker.rotation.y = PI
	breaker.reset_physics_interpolation()
	_stand(Vector2(0, 0))
	await _tap(KEY_Q)
	_look_at(breaker.position + Vector3(0, 0.2, 0))
	await _wait(0.2)
	await _shot("5_breaker_front")
	var health := breaker.health
	_click(MIDDLE, MOUSE_BUTTON_LEFT)
	await _wait(0.2)
	var front := health - breaker.health
	breaker.rotation.y = 0.0
	breaker.reset_physics_interpolation()
	await _wait(0.2)
	await _shot("6_breaker_back")
	health = breaker.health
	_click(MIDDLE, MOUSE_BUTTON_LEFT)
	await _wait(0.2)
	var back := health - breaker.health
	_check("the rifle barely marks its front (%.1f) and hurts its core (%.1f)" % [front, back], front > 0.0 and front < 2.0 and back == game.tuning.rifle_damage)
	breaker.rotation.y = PI
	breaker.health = breaker.max_health
	await _tap(KEY_Q)
	var shells := 0
	while is_instance_valid(breaker) and shells < 6:
		await _wait(0.2)
		_click(MIDDLE, MOUSE_BUTTON_LEFT)
		shells += 1
		await _wait(0.6)
		if is_instance_valid(breaker) and not breaker.is_queued_for_deletion():
			await _wait(game.arms.reload)
	_check("3 shells crack one", shells == 3)
	await _wait(0.2)
	_check("the raid is won", game.raid.phase == Raid.Phase.QUIET and game.raid.raids_won == 1)
	_check("the outpost task is still there", game.step == Game.Step.NEIGHBOR)
	game.outpost.build(_piece(Blueprint.TURRET), _open_square(_piece(Blueprint.TURRET), Vector2(20, 6)), 0)
	game.save_game()
	await _start()
	_check("the win was saved", game.raid.raids_won == 1)
	_check("coming back to a base with a turret doesn't call a raid", game.outpost.state.count(Blueprint.TURRET) > 0 and game.raid.phase == Raid.Phase.QUIET)
	game.outpost.remove(game.outpost.buildings[game.outpost.state.buildings[-1]])


## Lets a Breaker loose on the base with nobody stopping it.
func _check_breaker_march() -> void:
	game.raid.raids_won = 0
	game.step = Game.Step.NEIGHBOR
	var state := game.outpost.state
	state.plates = 200
	game.outpost.build(_piece(Blueprint.TURRET), _open_square(_piece(Blueprint.TURRET), Vector2(20, 6)), 0)
	await _tap(KEY_G)
	await _wait(0.1)
	_check("G calls a raid once you have a turret", game.raid.phase == Raid.Phase.COUNTDOWN and game.raid.left <= game.tuning.raid_call_time)
	await _tap(KEY_G)
	await _wait(0.1)
	_wreck_all()
	await _wait(0.1)
	var smelter := game.outpost.buildings[state.buildings[0]]
	var wall := _piece(Blueprint.WALL)
	var way := _side_with_room(_flat(smelter), wall)
	var middle := _flat(smelter) + way * 8.0
	# A line of walls straight across its path.
	for i: int in range(-3, 4):
		var at := middle + way.orthogonal() * i * 2.0
		var angle := way.orthogonal().angle()
		if game.outpost.problem_with_free(wall, at, angle).is_empty():
			game.outpost.build_free(wall, at, angle)
	var walls := state.count(Blueprint.WALL)
	await _tap(KEY_G)
	await _wait(0.1)
	for raider: Raider in game.fight.raiders.duplicate():
		if raider is Scout:
			raider.take_hit(1000.0)
	_stand(_flat(smelter) - way * 14.0)
	var breaker := _breaker()
	var trip := breaker.position.distance_to(smelter.position)
	var waited := 0.0
	var at_wall := -1.0
	state.plates = 44
	Engine.time_scale = 5.0
	while waited < 150.0 and game.raid.running():
		await _wait(0.2)
		waited += 0.2
		if at_wall < 0.0 and state.count(Blueprint.WALL) < walls:
			at_wall = waited
			Engine.time_scale = 1.0
			await _look_from(breaker.position, way)
			await _shot("7_breaker_at_wall")
			Engine.time_scale = 5.0
			_stand(_flat(smelter) - way * 14.0)
	Engine.time_scale = 1.0
	print("      %d walls stood; it came %.0f m, broke through one at %.0f s, and the smelter fell at %.0f s" % [walls, trip, at_wall, waited])
	_check("a Breaker nobody stops breaks through walls", at_wall > 0.0)
	_check("and takes the smelter", state.count(Blueprint.SMELTER) == 0 and waited < 150.0)
	_check("which loses the raid and your plates", game.raid.phase == Raid.Phase.QUIET and state.plates == 0 and not game.fight.active)
	_check("RAID LOST is on the screen", game.fight_hud._since_ending < FightHud.ENDING_TIME and not game.fight_hud._ending_won)
	_check("what still stands is yours", state.count(Blueprint.TURRET) == 1)
	await _shot("8_lost")
	await _wait(Raider.LEAVE_TIME + 0.5)
	_check("the raiders leave", game.fight.get_children().filter(func(each: Node) -> bool: return each is Raider and not game.fight.calm.has(each)).is_empty())
	await _tap(KEY_G)
	await _wait(0.1)
	_check("no raid until you have a smelter again", game.raid.phase == Raid.Phase.QUIET and not game.fight.active)
	state.ore = 20
	game.outpost.build(_piece(Blueprint.SMELTER), _open_square(_piece(Blueprint.SMELTER), Vector2(12, 2)), 0)
	await _tap(KEY_G)
	await _wait(0.1)
	_check("then you can try again", game.raid.phase == Raid.Phase.COUNTDOWN and game.raid.wave == 0)


## Moves the raid to a side where the whole line of walls fits and the turret is out of the way.
func _side_with_room(from: Vector2, wall: Blueprint) -> Vector2:
	var turret: BuildingState = game.outpost.state.buildings.filter(func(each: BuildingState) -> bool: return each.kind == Blueprint.TURRET)[0]
	var turret_way := (game.outpost.state.center_of(turret) - from).normalized()
	for i: int in 64:
		var way := Vector2.from_angle(i * TAU / 64.0)
		var fits := range(-3, 4).all(func(n: int) -> bool: return game.outpost.problem_with_free(wall, from + way * 8.0 + way.orthogonal() * n * 2.0, way.orthogonal().angle()).is_empty())
		var spot := game.world.on_ground(from.x + way.x * 60.0, from.y + way.y * 60.0)
		if fits and way.dot(turret_way) < 0.3 and game.world.keep_inside(spot, 20.0).distance_to(spot) < 0.1:
			game.raid._set_side(spot)
			return way
	_check("found a side with room for the walls", false)
	return Vector2.RIGHT


## Some Scouts leave you alone and shoot turrets and drills.
func _check_base_hunters() -> void:
	game.raid.phase = Raid.Phase.QUIET
	var state := game.outpost.state
	var turret: BuildingState = state.buildings.filter(func(each: BuildingState) -> bool: return each.kind == Blueprint.TURRET)[0]
	var building := game.outpost.buildings[turret]
	# Shut the gun off, so this only measures what the Scouts do.
	building.gun.set_physics_process(false)
	building.gun.set_process(false)
	_stand(_flat(building) + Vector2(45, 0) * (-1.0 if building.position.x > 0.0 else 1.0))
	game.player.health = game.tuning.player_health
	game.fight.start(3, 0, _off(building, 25.0), 3)
	await _wait(0.1)
	_check("base Scouts pick the turret", game.fight.raiders.all(func(each: Raider) -> bool: return (each as Scout).prey == building))
	var before := game.outpost.state.soundness(turret)
	Engine.time_scale = 3.0
	await _wait(12.0)
	Engine.time_scale = 1.0
	var after := game.outpost.state.soundness(turret)
	print("      3 base Scouts took a turret from %.0f%% to %.0f%% in 12 s" % [before * 100.0, after * 100.0])
	_check("and wear it down without shooting you", after < before and game.player.health == game.tuning.player_health)
	game.outpost.hurt(building, 10000.0)
	await _wait(0.4)
	_check("with nothing left to shoot they turn on you", game.fight.raiders.all(func(each: Raider) -> bool: return (each as Scout).prey == null))
	_wreck_all()


func _off(building: Building, far: float) -> Vector3:
	return game.world.clear_spot(game.world.keep_inside(building.position + Vector3(0, 0, far), 20.0), 1.0)


## How forgiving the rifle is, with aim that is a little off.
func _check_rifle_aim() -> void:
	game.raid.phase = Raid.Phase.QUIET
	_stand(Vector2(0, 0))
	game.fight.start(1, 0, game.fight.far_spot())
	var scout := game.fight.raiders[0]
	scout.set_physics_process(false)
	scout.position = game.world.on_ground(0, -12) + Vector3(0, 1.3, 0)
	scout.reset_physics_interpolation()
	await _wait(0.1)
	var eye := game.player.eye_transform().origin
	var full := scout.health
	game.fight.fire_rifle(eye, (scout.position + Vector3(1.0, 0, 0) - eye).normalized())
	_check("a rifle shot 30 cm off still hits", scout.health < full)
	full = scout.health
	game.fight.fire_rifle(eye, (scout.position + Vector3(1.6, 0, 0) - eye).normalized())
	_check("one nearly a meter off doesn't", scout.health == full)


func _look_from(spot: Vector3, way: Vector2) -> void:
	var side := way.orthogonal() * 8.0
	_stand(Vector2(spot.x + side.x, spot.z + side.y))
	_look_at(spot)
	await _wait(0.15)


func _piece(kind: StringName) -> Blueprint:
	return game.outpost.blueprints.filter(func(each: Blueprint) -> bool: return each.kind == kind)[0]


func _open_square(blueprint: Blueprint, near: Vector2) -> Vector2i:
	for ring: int in range(0, 9):
		for x: int in range(-ring, ring + 1):
			for z: int in range(-ring, ring + 1):
				var square := blueprint.square_at(near) + Vector2i(x, z)
				if game.outpost.problem_with(blueprint, square).is_empty():
					return square
	return Vector2i.ZERO


func _open_place(blueprint: Blueprint, near: Vector2) -> Vector2:
	return blueprint.center_of(_open_square(blueprint, near))


func _count(breakers: bool) -> int:
	return game.fight.raiders.filter(func(each: Raider) -> bool: return (each is Breaker) == breakers).size()


func _breaker() -> Breaker:
	return game.fight.raiders.filter(func(each: Raider) -> bool: return each is Breaker)[0]


func _wreck_all() -> void:
	for raider: Raider in game.fight.raiders.duplicate():
		raider.take_hit(10000.0, Vector3.ZERO, Vector3.INF, true)
