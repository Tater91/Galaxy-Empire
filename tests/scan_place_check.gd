extends "res://tests/stage2_check.gd"
## Plays the changes Scott asked for after stage 2: the ore scanner, placing off the grid,
## and turning the overhead camera with the mouse wheel held in.
## Run: godot --headless --path . --script res://tests/scan_place_check.gd
## Add `-- --shots=/some/folder` (with a display) to save pictures along the way.


func _run() -> void:
	root.size = Vector2i(1600, 900)
	_clear_saves()
	await _start()
	await _check_test_list()
	await _check_scanner()
	await _check_free_place()
	await _check_grid_and_free()
	await _check_corner_preview()
	await _check_turning()
	await _check_old_and_new_saves()
	print("%d of %d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)


func _clear_saves() -> void:
	for ending: String in ["", ".backup", ".old", ".damaged"]:
		if FileAccess.file_exists(SAVE + ending):
			DirAccess.remove_absolute(SAVE + ending)


func _check_test_list() -> void:
	_check("the test list starts closed", not game.test_list.visible)
	await _tap(KEY_T)
	await _wait(0.2)
	var place := game.test_list.get_global_rect()
	_check("T opens it, with this build's list in it", game.test_list.visible and game.test_list.get_child(0).get_child_count() > 3)
	_check("it fits on the screen (%d to %d of 900)" % [place.position.y, place.end.y], place.end.y <= 830.0 and place.end.x <= 1600.0)
	await _shot("7_test_list")
	await _tap(KEY_T)
	_check("T closes it", not game.test_list.visible)


func _check_scanner() -> void:
	game.step = Game.Step.SCAN
	var from := game.player.global_position
	var near := 0
	for deposit: Deposit in game.outpost.deposits:
		if deposit.global_position.distance_to(from) <= game.tuning.scan_range:
			near += 1
	_check("nothing is marked before a scan", game.scanner.known().is_empty())
	var closest := game.outpost.deposits[0]
	for deposit: Deposit in game.outpost.deposits:
		if deposit.global_position.distance_to(from) < closest.global_position.distance_to(from):
			closest = deposit
	var way := closest.global_position - from
	game.player.look_yaw = atan2(-way.x, -way.z)
	await _tap(KEY_C)
	await _wait(0.45)
	_check("the pulse takes time to spread", game.scanner.found.size() < near)
	await _shot("1_scan_pulse")
	await _wait(1.4)
	_check("C finds every ore rock in range (%d) and no others" % near, near > 0 and game.scanner.known().size() == near)
	_check("the scan task moved on", game.step == Game.Step.DIG)
	_check("it says how far the closest one is", game.hud._note.text.contains("The closest is %d m" % roundi(closest.global_position.distance_to(from))))
	await _shot("2_marks_on_foot")
	await _tap(KEY_C)
	_check("it has to charge before the next scan", game.hud._note.text == "The scanner is charging")

	# Buried ore doesn't exist yet. This stands in for it, to prove the scanner is ready.
	var buried := OreFind.new("vein:1", from + Vector3(6, -14, 0), 300, 14.0)
	game.scanner.add_source(func() -> Array[OreFind]: return [buried])
	await _wait(game.tuning.scan_wait)
	await _tap(KEY_C)
	await _wait(1.9)
	_check("ore deep in the ground shows up too", game.scanner.known().any(func(find: OreFind) -> bool: return find.id == "vein:1"))
	_check("and says how far down it is", ScanHud.words_for(buried, from) == "300 ore, 15 m, 14 m down")
	game.scanner._sources.pop_back()

	await _tap(KEY_TAB)
	await _wait(1.3)
	await _shot("3_marks_from_above")
	await _point(game.view.camera.unproject_position(game.drone.global_position))
	_click(game.view.camera.unproject_position(game.drone.global_position), MOUSE_BUTTON_LEFT)
	game.scanner.wait_left = 0.0
	await _tap(KEY_C)
	_check("from above, the picked drone scans", game.commander.chosen == game.drone and game.scanner.start.distance_to(game.drone.global_position) < 1.0)
	await _tap(KEY_TAB)
	await _wait(1.8)


func _check_free_place() -> void:
	var state := game.outpost.state
	state.ore = 100
	state.plates = 100
	var smelter := game.outpost.blueprints[0]
	var spot := _open_spot(smelter, _flat(game.player), 7.0)
	game.outpost.build(smelter, smelter.square_at(spot), 0)
	var lamp := game.outpost.blueprints[3]
	await _face(game.outpost.spot_for(spot) + Vector3(0, 0.6, 0), 6.0)
	await _tap(KEY_4)
	await _tap(KEY_V)
	await _wait(0.1)
	_check("V turns on free placing", game.builder.free and game.builder.problem.is_empty())
	await _shot("4_free_lamp_preview")
	_click(Vector2(800, 450), MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	var built := state.buildings[-1]
	var gap := Footprint.new(spot, smelter.size).distance_to(built.at) - lamp.size.x * 0.5
	_check("a lamp goes right up against the smelter (gap %.2f m)" % gap, built.free and built.kind == Blueprint.LAMP and gap > -0.05 and gap < 0.2)
	_check("no second lamp in the same place", not game.outpost.problem_with_free(lamp, built.at, 0.0).is_empty())
	var kept := game.builder.angle
	await _tap(KEY_R)
	_check("R turns it a little at a time", is_equal_approx(game.builder.angle, kept + deg_to_rad(game.tuning.free_turn_degrees)))
	await _tap(KEY_V)
	_check("V goes back to the grid", not game.builder.free)
	await _tap(KEY_4)
	_check("free placing keeps the other rules", game.outpost.problem_with_free(lamp, _flat(game.player), 0.0) == "You are standing there"
			and game.outpost.problem_with_free(lamp, _flat(game.outpost.deposits[0]), 0.0) == "The ore rock is in the way"
			and game.outpost.problem_with_free(game.outpost.blueprints[1], _flat(game.player) + Vector2(3, 0), 0.0) == "A drill has to go on an ore rock")


## Walls from above at an angle, and grid and free pieces next to each other.
func _check_grid_and_free() -> void:
	var state := game.outpost.state
	var wall := game.outpost.blueprints[2]
	var lamp := game.outpost.blueprints[3]
	await _tap(KEY_TAB)
	await _wait(1.3)
	var corner := _open_run(wall, _flat(game.player))
	var middle := wall.center_of(corner)
	await _tap(KEY_3)
	await _tap(KEY_V)
	await _tap(KEY_R)
	await _tap(KEY_R)
	var along := Vector2.from_angle(game.builder.angle)
	var before := state.count(Blueprint.WALL)
	for i: int in 3:
		var screen := game.view.camera.unproject_position(game.outpost.spot_for(middle + Vector2(1.5, 0.5) + along * 2.0 * i))
		await _point(screen)
		_click(screen, MOUSE_BUTTON_LEFT)
		await _wait(0.1)
	var free_walls := state.buildings.filter(func(each: BuildingState) -> bool: return each.free and each.kind == Blueprint.WALL)
	_check("a slanted row of walls from above", state.count(Blueprint.WALL) == before + 3 and free_walls.size() == 3)
	_check("end to end with no gap", free_walls.size() == 3 and (free_walls[0] as BuildingState).at.distance_to((free_walls[1] as BuildingState).at) < 2.1)
	_check("a grid piece can't go through a free one", free_walls.size() == 3 and not game.outpost.problem_with(wall, wall.square_at((free_walls[0] as BuildingState).at)).is_empty())
	await _shot("5_free_walls_from_above")
	await _tap(KEY_V)
	await _tap(KEY_3)

	var square := _open_run(wall, middle + Vector2(-14, 0))
	game.outpost.build(wall, square, 0)
	var beside := wall.center_of(square) + Vector2(0, 0.62)
	_check("a lamp fits in the empty half of a wall's square", game.outpost.problem_with_free(lamp, beside, 0.0).is_empty())
	game.outpost.build_free(lamp, beside, 0.0)
	_check("a wall that would grow into that lamp is refused", not game.outpost.problem_with(wall, square + Vector2i(0, 1)).is_empty())
	_check("a wall that wouldn't is fine", game.outpost.problem_with(wall, square + Vector2i(1, 0)).is_empty())
	var count := state.buildings.size()
	var plates := state.plates
	var node: Building = game.outpost.buildings[state.buildings[-1]]
	game.outpost.remove(node)
	_check("taking a free piece down gives its price back", state.buildings.size() == count - 1 and state.plates == plates + game.tuning.lamp_plates)
	_check("and leaves the grid piece it stood beside", not game.outpost.problem_with(wall, square).is_empty())


## The see-through wall and its neighbors must look just like what gets built.
func _check_corner_preview() -> void:
	var wall := game.outpost.blueprints[2]
	var square := _open_run(wall, _flat(game.player) + Vector2(10, 0))
	game.view._focus = game.outpost.spot_for(wall.center_of(square))
	game.outpost.build(wall, square, 0)
	game.outpost.build(wall, square + Vector2i(1, 0), 0)
	var corner: Building = game.outpost.buildings[game.outpost.state.buildings[-1]]
	var straight := corner._model.mesh.get_aabb()
	await _wait(0.2)
	var screen := game.view.camera.unproject_position(game.outpost.spot_for(wall.center_of(square + Vector2i(1, 1))))
	await _tap(KEY_3)
	await _point(screen)
	await _wait(0.1)
	var ghost := game.builder._ghost.mesh.get_aabb()
	var bent := corner._model.mesh.get_aabb()
	_check("the wall beside it already bends into the corner", bent != straight)
	await _shot("6_corner_preview")
	await _point(screen + Vector2(300, 0))
	await _wait(0.1)
	_check("aiming away puts it back", corner._model.mesh.get_aabb() == straight)
	await _point(screen)
	_click(screen, MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	var built: Building = game.outpost.buildings[game.outpost.state.buildings[-1]]
	_check("what you get is what the preview showed", built.state.square == square + Vector2i(1, 1) and built._model.mesh.get_aabb() == ghost and corner._model.mesh.get_aabb() == bent)
	await _tap(KEY_3)


func _check_turning() -> void:
	var spot := Vector2(500, 300)
	await _point(spot)
	var facing := game.view.camera.global_basis.z
	await _hold_key(KEY_E, 0.3)
	await _hold_key(KEY_Q, 0.2)
	_check("Q and E no longer turn the camera", game.view.camera.global_basis.z.is_equal_approx(facing))
	await _drag(Vector2(300, 0))
	_check("moving the mouse alone doesn't turn it", game.view.camera.global_basis.z.is_equal_approx(facing))
	_button(MOUSE_BUTTON_MIDDLE, spot, true)
	await _wait(0.05)
	var focus := game.view._focus
	await _drag(Vector2(300, 0))
	var turned := rad_to_deg(Vector2(facing.x, facing.z).angle_to(Vector2(game.view.camera.global_basis.z.x, game.view.camera.global_basis.z.z)))
	_check("holding the wheel in and moving the mouse turns it (%d degrees)" % roundi(turned), turned > 30.0 and turned < 70.0)
	_check("it turns around the same spot on the ground", Vector2(focus.x, focus.z).distance_to(Vector2(game.view._focus.x, game.view._focus.z)) < 0.01)
	_check("your aim stays put while it turns", game.view.aim_point().distance_to(spot) < 1.0)
	_button(MOUSE_BUTTON_MIDDLE, spot, false)
	await _wait(0.05)
	facing = game.view.camera.global_basis.z
	await _drag(Vector2(300, 0))
	_check("letting go stops it", not game.view.turning and game.view.camera.global_basis.z.is_equal_approx(facing))
	_button(MOUSE_BUTTON_MIDDLE, spot, true)
	await _wait(0.05)
	await _tap(KEY_TAB)
	_check("dropping back in lets go of it", not game.view.turning)
	_button(MOUSE_BUTTON_MIDDLE, spot, false)
	await _wait(1.2)


func _check_old_and_new_saves() -> void:
	var before := JSON.stringify(game.outpost.state.to_save()["buildings"].map(_place_of))
	var found := game.scanner.found.size()
	game.save_game()
	await _start()
	_check("free pieces come back exactly where they stood", before.contains("angle") and JSON.stringify(game.outpost.state.to_save()["buildings"].map(_place_of)) == before)
	_check("what the scanner found is remembered", found > 0 and game.scanner.found.size() == found)
	_check("a save from before this update still loads", await _old_save_loads())


## What Scott has on his PC: no "found", no "at".
func _old_save_loads() -> bool:
	_clear_saves()
	_write(SAVE, JSON.stringify({"version": 1, "step": "DONE", "fights_won": 1, "outpost": {"ore": 9, "plates": 4, "buildings": [{"kind": "wall", "square": [3, 9], "turns": 1}]}}))
	await _start()
	return game.step == Game.Step.TURRET and game.outpost.buildings.size() == 1 and not game.outpost.state.buildings[0].free


func _place_of(saved: Dictionary) -> Dictionary:
	var result := {}
	for key: String in ["kind", "square", "turns", "at", "angle"]:
		if saved.has(key):
			result[key] = saved[key]
	return result


func _drag(motion: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = motion
	event.screen_relative = motion
	event.position = root.get_final_transform() * Vector2(500, 300)
	Input.parse_input_event(event)
	await _wait(0.1)


func _hold_key(key: Key, seconds: float) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		await _wait(seconds if down else 0.05)
