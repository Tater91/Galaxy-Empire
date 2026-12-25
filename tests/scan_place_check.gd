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
	await _check_wall_pieces()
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
	_click(Vector2(800, 450), MOUSE_BUTTON_RIGHT)
	await _wait(0.05)

	var square := _open_run(wall, middle + Vector2(-14, 0))
	game.outpost.build(wall, square, 0)
	var beside := wall.center_of(square) + Vector2(0, 0.62)
	_check("a lamp fits in the empty half of a wall's square", game.outpost.problem_with_free(lamp, beside, 0.0).is_empty())
	game.outpost.build_free(lamp, beside, 0.0)
	var count := state.buildings.size()
	var plates := state.plates
	var node: Building = game.outpost.buildings[state.buildings[-1]]
	game.outpost.remove(node)
	_check("taking a free piece down gives its price back", state.buildings.size() == count - 1 and state.plates == plates + game.tuning.lamp_plates)
	_check("and leaves the grid piece it stood beside", not game.outpost.problem_with(wall, square).is_empty())


## Every wall piece is picked by hand and keeps its shape, whatever stands beside it.
func _check_wall_pieces() -> void:
	var state := game.outpost.state
	state.plates = 200
	var wall := game.outpost.blueprints[2]
	var square := _open_run(wall, _flat(game.player) + Vector2(10, 0))
	game.view._focus = game.outpost.spot_for(wall.center_of(square))
	await _wait(0.2)
	await _tap(KEY_3)
	var names: Array[StringName] = [game.builder.chosen.kind]
	for i: int in 4:
		await _tap(KEY_3)
		names.append(game.builder.chosen.kind)
	_check("3 steps through all five pieces", str(names) == str([Blueprint.WALL, Blueprint.WALL_CORNER, Blueprint.WALL_T, Blueprint.WALL_CROSS, Blueprint.GATE]))
	await _tap(KEY_3)
	_check("and back to straight", game.builder.chosen == wall)
	await _check_wheel(wall)
	# A closed square of 3 by 3 with a wall in the middle: the case that went wrong.
	var before := state.buildings.size()
	for x: int in 3:
		for z: int in 3:
			var kind := Blueprint.WALL
			var turns := 0
			if x != 1 and z != 1:
				kind = Blueprint.WALL_CORNER
				turns = {Vector2i(0, 0): 0, Vector2i(2, 0): 1, Vector2i(2, 2): 2, Vector2i(0, 2): 3}[Vector2i(x, z)]
			elif x != 1:
				turns = 1
			game.outpost.build(_shape(kind), square + Vector2i(x, z), turns)
	var middle: BuildingState = state.buildings[before + 4]
	_check("a wall inside a square stays a plain straight wall", middle.kind == Blueprint.WALL and game.outpost.buildings[middle]._model.mesh.get_aabb().size.z < 0.6)
	await _wait(0.1)
	await _shot("6_square_with_wall_inside")
	await _tap(KEY_3)
	_check("corner is next", game.builder.chosen.kind == Blueprint.WALL_CORNER)
	_click(Vector2(800, 450), MOUSE_BUTTON_RIGHT)
	await _wait(0.05)
	_check("right-click puts the wall away", game.builder.chosen == null)
	for i: int in 9:
		game.outpost.remove(game.outpost.buildings[state.buildings[-1]])
	_check("taking them down gives every plate back", state.plates == 200 and state.buildings.size() == before)
	await _check_runs(wall, square)
	await _check_joining(wall, wall.center_of(square))
	await _check_gate(square)


## With a wall in hand the wheel picks its shape. With Ctrl, or no wall, it zooms as before.
func _check_wheel(wall: Blueprint) -> void:
	var before := game.view._zoom_wanted
	var zoom := before
	var names_by_wheel: Array[StringName] = []
	for i: int in 5:
		await _wheel(MOUSE_BUTTON_WHEEL_DOWN)
		names_by_wheel.append(game.builder.chosen.kind)
	_check("the wheel goes through all five shapes and around", str(names_by_wheel) == str([Blueprint.WALL_CORNER, Blueprint.WALL_T, Blueprint.WALL_CROSS, Blueprint.GATE, Blueprint.WALL]))
	await _wheel(MOUSE_BUTTON_WHEEL_UP)
	_check("rolling the other way goes back", game.builder.chosen.kind == Blueprint.GATE)
	await _wheel(MOUSE_BUTTON_WHEEL_DOWN)
	_check("the camera stays put meanwhile", is_equal_approx(game.view._zoom_wanted, zoom))
	await _shot("14_wheel_shapes")
	await _wheel(MOUSE_BUTTON_WHEEL_DOWN, true)
	_check("Ctrl and the wheel zooms with a wall in hand", game.view._zoom_wanted > zoom and game.builder.chosen == wall)
	await _wheel(MOUSE_BUTTON_WHEEL_UP, true)
	await _tap(KEY_4)
	zoom = game.view._zoom_wanted
	await _wheel(MOUSE_BUTTON_WHEEL_DOWN)
	_check("with a lamp in hand the wheel zooms", game.view._zoom_wanted > zoom and game.builder.chosen.kind == Blueprint.LAMP)
	game.view._zoom_wanted = before
	await _wait(0.6)
	await _tap(KEY_3)


func _wheel(button: MouseButton, ctrl: bool = false) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = root.get_final_transform() * Vector2(800, 450)
		event.global_position = event.position
		event.ctrl_pressed = ctrl
		event.pressed = down
		Input.parse_input_event(event)
	await _wait(0.05)


## Clicks plain walls around a square without ever pressing R, like Scott does.
func _check_runs(wall: Blueprint, square: Vector2i) -> void:
	var state := game.outpost.state
	var before := state.buildings.size()
	if game.builder.free:
		await _tap(KEY_V)
	game.builder.turns = 0
	await _tap(KEY_3)
	var ring: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2), Vector2i(1, 2), Vector2i(0, 2), Vector2i(0, 1)]
	for i: int in ring.size():
		var spot := _screen(wall.center_of(square + ring[i]))
		await _point(spot)
		await _wait(0.05)
		if i == 3:
			var last := game.outpost.buildings[state.buildings[-1]]
			_check("the end of the run is shown turning the corner before you click", last.state.kind == Blueprint.WALL and last._model.mesh.get_aabb().size.z > 1.2)
			await _shot("12_run_turning")
		_click(spot, MOUSE_BUTTON_LEFT)
		await _wait(0.05)
	var kinds := {}
	for i: int in 8:
		kinds[state.buildings[before + i].square - square] = state.buildings[before + i].kind
	var joined := true
	for i: int in 8:
		var each := state.buildings[before + i]
		for arm: Vector2 in state.blueprint_of(each).arms_at(each.facing()):
			joined = joined and (each.square - square + Vector2i(arm.round())) in ring
	print("      ", kinds)
	_check("eight plain walls make a closed square with its corners", state.buildings.size() == before + 8 and kinds[Vector2i(2, 0)] == Blueprint.WALL_CORNER and kinds[Vector2i(2, 2)] == Blueprint.WALL_CORNER and kinds[Vector2i(0, 2)] == Blueprint.WALL_CORNER)
	_check("every arm of it meets another wall", joined and kinds[Vector2i(0, 0)] == Blueprint.WALL_CORNER)
	var was := JSON.stringify(state.to_save()["buildings"].map(_place_of))
	var spot := _screen(wall.center_of(square + Vector2i(1, 1)))
	await _point(spot)
	_click(spot, MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	_check("a wall inside it is plain and changes nothing around it", state.buildings[-1].kind == Blueprint.WALL and JSON.stringify(state.to_save()["buildings"].slice(0, -1).map(_place_of)) == was)
	await _shot("13_square_from_plain_walls")
	_click(Vector2(800, 450), MOUSE_BUTTON_RIGHT)
	await _wait(0.05)
	while state.buildings.size() > before + 4:
		game.outpost.remove(game.outpost.buildings[state.buildings[-1]])
	_check("the corner is still there", state.buildings[before + 2].kind == Blueprint.WALL_CORNER)
	game.outpost.remove(game.outpost.buildings[state.buildings[-1]])
	_check("taking away the wall it turned for straightens it again", state.buildings[before + 2].kind == Blueprint.WALL)
	await _tap(KEY_3)
	spot = _screen(wall.center_of(square + Vector2i(2, 1)))
	await _point(spot)
	await _tap(KEY_R)
	await _wait(0.05)
	_click(spot, MOUSE_BUTTON_LEFT)
	await _wait(0.05)
	_check("R overrides it: the run stays straight", state.buildings[-1].kind == Blueprint.WALL and state.buildings[before + 2].kind == Blueprint.WALL)
	game.outpost.remove(game.outpost.buildings[state.buildings[-1]])
	_click(Vector2(800, 450), MOUSE_BUTTON_RIGHT)
	await _wait(0.05)
	game.outpost.build(_shape(Blueprint.WALL_T), square + Vector2i(3, 0), 1)
	_check("a T you picked is never changed", game.outpost.plan_wall(wall, square + Vector2i(3, 1), 0, false).bends.is_empty())
	while state.buildings.size() > before:
		game.outpost.remove(game.outpost.buildings[state.buildings[-1]])


## Placed freely, a piece joins only the end or side it is aimed at.
func _check_joining(wall: Blueprint, at: Vector2) -> void:
	var state := game.outpost.state
	var angle := deg_to_rad(20.0)
	game.outpost.build_free(wall, at, angle)
	var end := at + Vector2.from_angle(angle)
	await _tap(KEY_3)
	if not game.builder.free:
		await _tap(KEY_V)
	await _point(_screen(end + Vector2(0.2, 0.1)))
	await _wait(0.1)
	_check("a straight wall carries on from the end you aim at", game.builder._joined and game.builder._spot.distance_to(at + Vector2.from_angle(angle) * 2.0) < 0.01)
	for i: int in 6:
		await _tap(KEY_R)
	_check("R swings it around that end into a corner", game.builder._spot.distance_to(end + Vector2.from_angle(angle + PI * 0.5)) < 0.01 and game.builder.problem.is_empty())
	await _shot("8_joined_corner")
	_click(_screen(end + Vector2(0.2, 0.1)), MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	_check("and it builds there", state.buildings[-1].free and state.buildings[-1].at.distance_to(end + Vector2.from_angle(angle + PI * 0.5)) < 0.01)
	var joint := game.outpost.wall_joint(at + Vector2.from_angle(angle - PI * 0.5) * 0.3, game.outpost.buildings[state.buildings[-2]])
	_check("aiming at the side of a wall butts up against that side", joint.size() == 2 and joint[1].is_equal_approx(Vector2.from_angle(angle - PI * 0.5)))
	await _tap(KEY_3)
	var tries: Array[float] = []
	await _point(_screen(at - Vector2.from_angle(angle) * 1.1))
	for i: int in 2:
		await _wait(0.1)
		tries.append(game.builder._facing)
		await _tap(KEY_R)
	_check("a corner piece joins either way around", game.builder._joined and absf(angle_difference(tries[0], tries[1])) > 1.0)
	await _point(_screen(at + Vector2.from_angle(angle - PI * 0.5) * 4.0))
	await _wait(0.1)
	_check("out in the open it joins nothing", not game.builder._joined)
	await _tap(KEY_V)
	_click(Vector2(800, 450), MOUSE_BUTTON_RIGHT)
	await _wait(0.05)
	for i: int in 2:
		game.outpost.remove(game.outpost.buildings[state.buildings[-1]])


func _check_gate(square: Vector2i) -> void:
	var gate := _shape(Blueprint.GATE)
	var stood := game.player.position
	game.outpost.build(gate, square, 0)
	var state: BuildingState = game.outpost.state.buildings[-1]
	var node := game.outpost.buildings[state]
	await _wait(0.4)
	_check("a gate is shut when nobody is near", node._opened == 0.0)
	await _tap(KEY_TAB)
	await _wait(1.2)
	game.player.position = node.position + Vector3(0, 0.1, 2.2)
	game.player.look_yaw = 0.0
	game.player.look_pitch = -0.1
	game.player.velocity = Vector3.ZERO
	game.player.reset_physics_interpolation()
	await _wait(0.1)
	await _shot("9_gate_opening")
	await _wait(0.5)
	_check("it opens when you walk up", node._opened == 1.0)
	_check("an open gate says what E does", game.hud._prompt.visible and "keep it shut" in game.hud._prompt.text)
	await _tap(KEY_E)
	await _wait(0.6)
	_check("E makes it stay shut with you right there", state.stays_shut and node._opened == 0.0 and node._shut_lights.visible)
	await _shot("15_gate_stays_shut")
	var tool := game.arms.tool
	await _tap(KEY_3)
	await _wheel(MOUSE_BUTTON_WHEEL_DOWN)
	_check("on foot the wheel picks the shape and leaves the guns alone", game.builder.chosen.kind == Blueprint.WALL_CORNER and game.arms.tool == tool)
	_click(Vector2(800, 450), MOUSE_BUTTON_RIGHT)
	await _wait(0.05)
	await _tap(KEY_E)
	await _wait(0.6)
	_check("E again lets it open by itself", not state.stays_shut and node._opened == 1.0)
	game.player.position = node.position + Vector3(0, 0.1, 0)
	game.player.velocity = Vector3.ZERO
	state.stays_shut = true
	await _wait(0.6)
	_check("it never closes on you", node._opened == 1.0)
	game.player.position = node.position + Vector3(0, 0.1, 2.2)
	game.player.velocity = Vector3.ZERO
	await _wait(0.6)
	_check("and shuts once you step out", node._opened == 0.0)
	var again := OutpostState.new(game.tuning, game.outpost.deposits.size())
	again.load_save(JSON.parse_string(JSON.stringify(game.outpost.state.to_save())))
	_check("the switch is saved", again.buildings[-1].stays_shut)
	await _tap(KEY_TAB)
	await _wait(1.2)
	game.view._focus = node.global_position
	await _wait(0.2)
	await _point(_screen(game.outpost.state.center_of(state)))
	await _tap(KEY_E)
	_check("E works on a gate from above too", not state.stays_shut)
	await _tap(KEY_TAB)
	await _wait(1.2)
	await _hold_key(KEY_W, 0.9)
	_check("you can walk through", game.player.position.z < node.position.z - 0.8)
	game.player.position = node.position + Vector3(0, 0.1, -5.0)
	game.player.reset_physics_interpolation()
	await _wait(0.6)
	_check("and it shuts behind you", node._opened == 0.0)
	game.player.position = stood
	game.player.reset_physics_interpolation()
	game.outpost.remove(node)
	await _tap(KEY_TAB)
	await _wait(1.3)


func _shape(kind: StringName) -> Blueprint:
	for each: Blueprint in game.outpost.blueprints[2].shapes:
		if each.kind == kind:
			return each
	return null


func _screen(spot: Vector2) -> Vector2:
	return game.view.camera.unproject_position(game.outpost.spot_for(spot))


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
	await _drag(Vector2(0, -2000))
	_check("moving up swoops down low (%d degrees)" % roundi(game.view._tilt), is_equal_approx(game.view._tilt, game.tuning.tilt_lowest_degrees))
	await _shot("10_swooped_low")
	_check("without going into the ground", game.view.camera.global_position.y > game.world.height_at(game.view.camera.global_position.x, game.view.camera.global_position.z) + 1.0)
	await _drag(Vector2(0, 2000))
	_check("moving down climbs to look almost straight down", game.view.camera.global_basis.z.y > 0.99)
	await _shot("11_straight_down")
	await _drag(Vector2(0, -170))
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
	_check("old joined walls come back looking the same", await _old_walls_match())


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


## A square with a wall inside and a loose end, saved the old way. Every wall must point at
## exactly the neighbors it used to join.
func _old_walls_match() -> bool:
	_clear_saves()
	var squares: Array[Vector2i] = []
	for x: int in 5:
		for z: int in 5:
			if x % 2 == 0 or z % 2 == 0:
				squares.append(Vector2i(x - 2, z - 16))
	squares.append(Vector2i(3, -14))
	var saved := squares.map(func(each: Vector2i) -> Dictionary: return {"kind": "wall", "square": [each.x, each.y], "turns": 0})
	_write(SAVE, JSON.stringify({"version": 1, "step": "DONE", "fights_won": 1, "outpost": {"buildings": saved}}))
	await _start()
	var right := game.outpost.state.buildings.size() == squares.size()
	for building: BuildingState in game.outpost.state.buildings:
		var arms := game.outpost.state.blueprint_of(building).arms_at(building.facing())
		var joined := 0
		for side: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			if building.square + side in squares:
				joined += 1
				right = right and arms.any(func(arm: Vector2) -> bool: return arm.is_equal_approx(Vector2(side)))
		right = right and arms.size() == maxi(joined, 2)
	var kinds: Array = game.outpost.state.to_save()["buildings"].map(func(each: Dictionary) -> String: return "%s %d" % [each["kind"], each["turns"]])
	game.save_game()
	await _start()
	return right and kinds == game.outpost.state.to_save()["buildings"].map(func(each: Dictionary) -> String: return "%s %d" % [each["kind"], each["turns"]])
