extends SceneTree
## Plays stage 2 with real key and mouse events: dig, smelt, build in both views, save, reload.
## Run: godot --headless --path . --script res://tests/stage2_check.gd
## Add `-- --shots=/some/folder` (with a display) to save pictures along the way.

const SAVE: String = "user://stage2_check.json"

var game: Game
var failures: int = 0
var checks: int = 0
var shots: String = ""


func _initialize() -> void:
	for word: String in OS.get_cmdline_user_args():
		if word.begins_with("--shots="):
			shots = word.trim_prefix("--shots=")
	_run()


func _run() -> void:
	root.size = Vector2i(1600, 900)
	for ending: String in ["", ".backup", ".old", ".damaged"]:
		if FileAccess.file_exists(SAVE + ending):
			DirAccess.remove_absolute(SAVE + ending)
	await _start()
	await _check_digging()
	await _check_building()
	await _check_machines()
	await _check_overhead()
	await _check_saving()
	await _check_damaged_saves()
	print("%d of %d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)


func _start() -> void:
	if game != null:
		game.free()
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Game
	game.save_path = SAVE
	game.land = 7
	root.add_child(game)
	current_scene = game
	await _wait(0.4)


func _check_digging() -> void:
	var wanted := game.tuning.deposits_near + game.tuning.deposits_far + game.tuning.deposits_rich
	for zone: Dictionary in Zones.ALL:
		wanted += zone["ore"] + zone["rich"]
	wanted += game.tuning.deposits_rich
	_check("all %d ore rocks found a place" % wanted, game.outpost.deposits.size() == wanted)
	var rock := game.outpost.deposits[0]
	await _face(rock.position + Vector3(0, 0.5, 0), 3.2)
	await _shot("1_ore_rock")
	_button(MOUSE_BUTTON_LEFT, Vector2(800, 450), true)
	await _wait(1.0)
	await _shot("2_digging")
	await _wait(1.0)
	_button(MOUSE_BUTTON_LEFT, Vector2(800, 450), false)
	await _wait(0.1)
	var dug := game.outpost.state.ore
	_check("holding left-click digs ore (%d in 2 seconds)" % dug, dug >= 5 and dug <= 7)
	_check("the rock has that much less", game.outpost.state.deposits[0] == game.tuning.deposit_ore - dug)
	await _wait(0.5)
	_check("letting go stops digging", game.outpost.state.ore == dug)
	_button(MOUSE_BUTTON_LEFT, Vector2(800, 450), true)
	await _tap(KEY_TAB)
	await _wait(1.2)
	_check("lifting the camera stops digging", game.outpost.state.ore <= dug + 1)
	_button(MOUSE_BUTTON_LEFT, Vector2(800, 450), false)
	await _tap(KEY_TAB)
	await _wait(1.2)
	game.outpost.state.deposits[0] = 1
	var before := game.outpost.state.ore
	_button(MOUSE_BUTTON_LEFT, Vector2(800, 450), true)
	await _wait(1.0)
	_button(MOUSE_BUTTON_LEFT, Vector2(800, 450), false)
	_check("a rock runs out", game.outpost.state.ore == before + 1 and game.outpost.state.deposits[0] == 0)
	game.outpost.state.deposits[0] = game.tuning.deposit_ore


func _check_building() -> void:
	game.step = Game.Step.DIG
	var rock := game.outpost.deposits[0]
	var spot := _open_spot(game.outpost.blueprints[0], _flat(rock), 6.0)
	game.outpost.state.ore = 5
	await _face(game.outpost.spot_for(spot), 7.0)
	await _tap(KEY_1)
	await _wait(0.1)
	_check("1 picks the smelter", game.builder.chosen != null and game.builder.chosen.kind == Blueprint.SMELTER)
	_click(Vector2(800, 450), MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	_check("can't build without enough ore", game.outpost.buildings.is_empty() and game.outpost.state.ore == 5)
	game.outpost.state.ore = 30
	await _wait(0.1)
	await _shot("3_smelter_preview")
	_click(Vector2(800, 450), MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	_check("left-click builds the smelter and takes its price", game.outpost.state.count(Blueprint.SMELTER) == 1 and game.outpost.state.ore == 10)
	_check("the piece is put away when you can't pay for another", game.builder.chosen == null)
	_check("the task moved on", game.step == Game.Step.LOAD)
	_check("can't build on top of it", not game.outpost.problem_with(game.outpost.blueprints[3], game.outpost.blueprints[3].square_at(spot)).is_empty())
	var feet := _flat(game.player)
	_check("can't build on yourself", game.outpost.problem_with(game.outpost.blueprints[3], game.outpost.blueprints[3].square_at(feet)) == "You are standing there")


func _check_machines() -> void:
	var state := game.outpost.state
	var smelter := state.buildings[0]
	await _face(game.outpost.buildings[smelter].position + Vector3(0, 1.0, 0), 4.0)
	await _tap(KEY_E)
	_check("E loads the smelter", state.ore == 0 and smelter.ore >= 8)
	await _wait(1.0)
	await _shot("4_smelting")
	await _wait(7.5)
	_check("10 ore becomes 5 plates", smelter.plates == 5 and smelter.ore == 0)
	await _tap(KEY_E)
	_check("E takes the plates", state.plates == 5 and smelter.plates == 0)

	state.plates = 40
	var rock := game.outpost.deposits[0]
	await _face(rock.position + Vector3(0, 0.2, 0), 5.0)
	await _tap(KEY_2)
	await _wait(0.1)
	_click(Vector2(800, 450), MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	_check("a drill goes on an ore rock", state.count(Blueprint.DRILL) == 1 and state.plates == 28)
	_check("a drill can't go on bare ground", game.outpost.problem_with(game.outpost.blueprints[1], Vector2i(0, 4)) == "A drill has to go on an ore rock")
	await _tap(KEY_2)
	await _wait(4.0)
	_check("the drill feeds the smelter by itself", smelter.ore + smelter.plates * 2 >= 2)
	_check("taking the drill down gives everything back", await _take_down_drill())
	await _tap(KEY_2)
	await _wait(0.1)
	_click(Vector2(800, 450), MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	_check("and it can be built again", state.count(Blueprint.DRILL) == 1)
	await _tap(KEY_2)


func _take_down_drill() -> bool:
	if game.outpost.state.count(Blueprint.DRILL) != 1 or game.outpost.state.plates != 28:
		return false
	await _tap(KEY_X)
	await _wait(0.1)
	return game.outpost.state.count(Blueprint.DRILL) == 0 and game.outpost.state.plates == 40


func _check_overhead() -> void:
	var state := game.outpost.state
	state.plates = 60
	await _tap(KEY_TAB)
	await _wait(1.3)
	await _tap(KEY_3)
	var wall := game.outpost.blueprints[2]
	var corner := _open_run(wall, _flat(game.player))
	for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(3, 1), Vector2i(3, 2)]:
		var target := game.outpost.spot_for(wall.center_of(corner + step))
		await _point(game.view.camera.unproject_position(target))
		_click(game.view.camera.unproject_position(target), MOUSE_BUTTON_LEFT)
		await _wait(0.05)
	_check("6 walls built from above with the mouse", state.count_walls() == 6 and state.plates == 48)
	_check("every outpost task is done", game.step == Game.Step.GUNS)
	await _tap(KEY_4)
	await _point(game.view.camera.unproject_position(game.outpost.spot_for(wall.center_of(corner + Vector2i(1, 2)))))
	_click(game.view.camera.unproject_position(game.outpost.spot_for(wall.center_of(corner + Vector2i(1, 2)))), MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	_check("a lamp too", state.count(Blueprint.LAMP) == 1)
	await _wait(0.2)
	await _shot("5_overhead_base")
	_click(Vector2(800, 450), MOUSE_BUTTON_RIGHT)
	await _wait(0.05)
	_check("right-click stops building and doesn't order the drone", game.builder.chosen == null and not game.drone.has_order)
	await _point(game.view.camera.unproject_position(game.drone.global_position))
	_click(game.view.camera.unproject_position(game.drone.global_position), MOUSE_BUTTON_LEFT)
	await _wait(0.05)
	_check("the drone can still be picked", game.commander.chosen == game.drone)
	await _tap(KEY_TAB)
	await _wait(1.2)
	await _face(game.outpost.spot_for(wall.center_of(corner + Vector2i(1, 1))), 9.0)
	await _shot("6_base_on_foot")


func _check_saving() -> void:
	game.drone.order_move(game.world.on_ground(60, 60))
	await _tap(KEY_ESCAPE)
	_check("pausing saves the game", FileAccess.file_exists(SAVE))
	var before := JSON.stringify(game.outpost.state.to_save())
	var stood := game.player.position
	var yaw := game.player.look_yaw
	await _shot("7_menu")
	paused = false
	await _start()
	paused = true
	_check("everything built and carried comes back", _close_enough(before, JSON.stringify(game.outpost.state.to_save())))
	paused = false
	_check("you stand where you left off", game.player.position.distance_to(stood) < 0.3 and absf(game.player.look_yaw - yaw) < 0.01)
	_check("the drone carries on with its order", game.drone.has_order)
	_check("the tasks don't start again", game.step == Game.Step.GUNS)
	_check("the drill is still joined to the smelter", game.outpost.state.buildings.any(func(each: BuildingState) -> bool: return each.feeds != null))
	await _wait(0.3)
	game.outpost.state.ore = 77
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await _start()
	_check("closing the window saves too", game.outpost.state.ore == 77)


func _check_damaged_saves() -> void:
	game.outpost.state.ore = 88
	game.save_game()
	_write(SAVE, "{ this is not a save")
	await _start()
	_check("a damaged save falls back to the backup", game.outpost.state.ore == 77 and game.outpost.buildings.size() == 9)
	game.save_game()
	_write(SAVE, JSON.stringify({"version": 1, "player": "here", "look": [[]], "step": 9, "outpost": {"ore": "lots", "deposits": [null], "buildings": [4, {"kind": "castle"}, {"kind": "smelter", "square": "x"}]}}))
	await _start()
	_check("a save full of nonsense still starts", game.outpost.state.ore == 0 and game.outpost.buildings.is_empty() and game.player.is_on_floor())
	game.outpost.state.ore = 55
	game.save_game()
	await _tap(KEY_ESCAPE)
	game.hud.start_over_asked.emit()
	await _wait(0.6)
	_check("starting over moves the old save aside", not FileAccess.file_exists(SAVE) and FileAccess.file_exists(SAVE + ".old") and not paused)


## Same save, allowing for machines running a moment between saving and looking.
func _close_enough(before: String, after: String) -> bool:
	var a: Dictionary = JSON.parse_string(before)
	var b: Dictionary = JSON.parse_string(after)
	for key: String in ["ore", "plates", "deposits"]:
		if a[key] != b[key]:
			return false
	var was: Array = a["buildings"]
	var now: Array = b["buildings"]
	if was.size() != now.size():
		return false
	for i: int in was.size():
		for key: String in ["kind", "square", "turns"]:
			if was[i][key] != now[i][key]:
				return false
		if absf(was[i]["ore"] - now[i]["ore"]) > 2.0 or absf(was[i]["plates"] - now[i]["plates"]) > 1.0:
			return false
	return true


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


## Closest open spot to build on, at least `away` from the middle.
func _open_spot(blueprint: Blueprint, middle: Vector2, away: float) -> Vector2:
	var had := game.outpost.state.ore
	game.outpost.state.ore = 1000
	var best := Vector2.INF
	for x: int in range(-8, 9):
		for z: int in range(-8, 9):
			var square := blueprint.square_at(middle) + Vector2i(x, z)
			var center := blueprint.center_of(square)
			if center.distance_to(middle) >= away and center.distance_to(middle) < best.distance_to(middle) and game.outpost.problem_with(blueprint, square).is_empty():
				best = center
	game.outpost.state.ore = had
	return best


## A 4 by 3 block of open squares near the middle.
func _open_run(blueprint: Blueprint, middle: Vector2) -> Vector2i:
	for ring: int in range(1, 9):
		for x: int in range(-ring, ring + 1):
			for z: int in range(-ring, ring + 1):
				var corner := blueprint.square_at(middle) + Vector2i(x, z)
				var open := true
				for i: int in 12:
					if not game.outpost.problem_with(blueprint, corner + Vector2i(i % 4, i / 4)).is_empty():
						open = false
						break
				if open:
					return corner
	return Vector2i.ZERO


## Stands you in the open, `away` from the target, looking at it.
func _face(target: Vector3, away: float) -> void:
	for i: int in 16:
		var side := Vector2.from_angle(i * TAU / 16.0) * away
		var spot := game.world.on_ground(target.x + side.x, target.z + side.y)
		game.player.position = spot + Vector3(0, 0.05, 0)
		game.player.velocity = Vector3.ZERO
		game.player.reset_physics_interpolation()
		var toward := target - (spot + Vector3(0, Player.EYE_HEIGHT, 0))
		game.player.look_yaw = atan2(-toward.x, -toward.z)
		game.player.look_pitch = atan2(toward.y, Vector2(toward.x, toward.z).length())
		await _wait(0.12)
		if _flat(game.player).distance_to(Vector2(spot.x, spot.z)) > 0.1:
			continue
		var query := PhysicsRayQueryParameters3D.create(spot + Vector3(0, Player.EYE_HEIGHT, 0), target, VerathPatch.LAYER_SOLID)
		var hit := game.get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty() or (hit["position"] as Vector3).distance_to(target) < 2.6:
			return


func _flat(thing: Node3D) -> Vector2:
	return Vector2(thing.position.x, thing.position.z)


func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
	print("%s  %s" % ["ok  " if passed else "FAIL", label])


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _tap(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		await _wait(0.05)


func _point(spot: Vector2) -> void:
	root.warp_mouse(spot)
	var event := InputEventMouseMotion.new()
	event.position = root.get_final_transform() * spot
	event.global_position = event.position
	Input.parse_input_event(event)
	await _wait(0.05)


func _click(spot: Vector2, button: MouseButton) -> void:
	_button(button, spot, true)
	_button(button, spot, false)


func _button(button: MouseButton, spot: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = root.get_final_transform() * spot
	event.global_position = event.position
	event.pressed = down
	Input.parse_input_event(event)


func _shot(label: String) -> void:
	if shots.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [shots, label])
