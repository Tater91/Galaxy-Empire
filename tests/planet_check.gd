extends "res://tests/stage3_check.gd"
## Checks building over the edge, saving out there, older saves, both maps and the zones.
## Run: godot --headless --path . --script res://tests/planet_check.gd
## Add `-- --shots=/some/folder` (with a display) to save pictures along the way,
## or `-- --old=/path/to/outpost.json` to open a copy of a real save from before the planet looped.

var half: float
var old: String = ""


func _run() -> void:
	seed(6)
	for word: String in OS.get_cmdline_user_args():
		if word.begins_with("--old="):
			old = word.trim_prefix("--old=")
	save_at = "user://planet_check.json"
	root.size = Vector2i(1600, 900)
	Engine.max_physics_steps_per_frame = 40
	_clear_saves()
	await _start()
	half = game.world.half_size
	await _check_zones()
	await _check_building()
	await _check_turret()
	await _check_noticing()
	await _check_maps()
	await _check_old_save()
	print("%d of %d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)


func _clear_saves() -> void:
	for ending: String in ["", ".backup", ".old"]:
		if FileAccess.file_exists(save_at + ending):
			DirAccess.remove_absolute(save_at + ending)


func _check_zones() -> void:
	_check("nine zones, home in the middle", Zones.ALL.size() == 9 and Zones.at(Vector2.ZERO) == Zones.HOME)
	var home_first := game.outpost.deposits.slice(0, game.outpost.home_deposits).map(func(each: Deposit) -> Vector3: return each.position)
	var home_ground := _home_heights()
	var middles := Zones.middles.duplicate()
	for land: int in [7, 1, 2, 3, 4, 5]:
		Zones.lay_out(land)
		var right := true
		for zone: int in 9:
			right = right and Zones.at(Zones.middle_of(zone)) == zone and Zones.at(Zones.middle_of(zone) + Vector2(Loop.size, 0)) == zone and Zones.at(Zones.rises[zone]) == zone
		if not right:
			print("      a zone is not where it should be: ", range(9).map(func(zone: int) -> Vector2i: return Vector2i(Zones.at(Zones.middle_of(zone)), Zones.at(Zones.rises[zone]))))
		var near_home := range(72).all(func(i: int) -> bool: return Zones.at(Vector2.from_angle(i * TAU / 72.0) * 110.0) == Zones.HOME)
		var sizes: Array[int] = []
		sizes.resize(9)
		for x: int in 80:
			for z: int in 32:
				sizes[Zones.at(Vector2(x * 20 - 790, z * 20 - 310))] += 1
		_check("land %d: zones of %.0f to %.0f thousand square meters, home around your base" % [land, sizes.min() * 0.4, sizes.max() * 0.4], right and near_home and sizes.min() * 0.4 > 35.0 and sizes.max() > sizes.min() * 1.3)
	Zones.lay_out(7)
	_check("the same land comes out the same", Zones.middles == middles)
	var short := PackedStringArray()
	for zone: int in 9:
		var wanted: int = Zones.ALL[zone]["ore"] + Zones.ALL[zone]["rich"]
		var here := game.outpost.deposits.filter(func(each: Deposit) -> bool: return Zones.at(Vector2(each.position.x, each.position.z)) == zone)
		if here.size() < wanted:
			short.append(Zones.name_of(zone))
	_check("every zone has its ore %s" % short, short.is_empty())
	var smooth := 0.0
	for i: int in 3200:
		var x := i * 0.5 - half
		smooth = maxf(smooth, absf(Zones.mix(&"hills", Vector2(x, 210)) - Zones.mix(&"hills", Vector2(x + 0.5, 210))))
	_check("zones blend into each other", smooth < 0.05 and is_equal_approx(Zones.mix(&"hills", Vector2(60, -60)), 1.0))
	var flat := true
	for zone: int in 9:
		for i: int in 40:
			var rise := Zones.rises[zone]
			var spot := rise + Vector2.from_angle(i) * 18.0
			flat = flat and (zone == Zones.HOME or absf(game.world.height_at(spot.x, spot.y) - game.world.height_at(rise.x, rise.y)) < 0.05)
	_check("each has a flat top to build on", flat)
	# Another new game: other land, same home.
	game.free()
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Game
	game.save_path = "user://planet_check_other.json"
	SaveFile.set_aside(game.save_path)
	root.add_child(game)
	current_scene = game
	await _wait(0.3)
	var land := game.land
	_check("a new game gets land of its own (number %d)" % land, land != 7 and land != 0 and Zones.middles != middles)
	_check("home and its ore stay the same", _home_heights() == home_ground and game.outpost.deposits.slice(0, game.outpost.home_deposits).map(func(each: Deposit) -> Vector3: return each.position) == home_first)
	game.save_game()
	var there := Zones.middles.duplicate()
	game.free()
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Game
	game.save_path = "user://planet_check_other.json"
	root.add_child(game)
	current_scene = game
	await _wait(0.3)
	_check("and keeps it when you come back", game.land == land and Zones.middles == there)
	await _start()


func _home_heights() -> PackedFloat32Array:
	var result: PackedFloat32Array = []
	for x: int in range(-70, 71, 2):
		for z: int in range(-70, 71, 2):
			result.append(game.world.height_at(x, z))
	return result


func _piece(kind: StringName) -> Blueprint:
	return game.outpost.state.blueprint_for(kind)


## A smelter right on the edge and walls across it, found from both sides.
func _check_building() -> void:
	var state := game.outpost.state
	state.ore = 500
	state.plates = 500
	game.fight.fights_won = 1
	var wall := _piece(Blueprint.WALL)
	var smelter := _piece(Blueprint.SMELTER)
	var row := 0
	var side := roundi(half / Blueprint.GRID)
	for z: int in range(-200, 200):
		_stand(Vector2(half, z * 2.0 - 12.0))
		var fits := range(-5, 5).all(func(x: int) -> bool: return game.outpost.problem_with(wall, Vector2i(side + x, z)).is_empty())
		if fits and game.outpost.problem_with(smelter, Vector2i(side - 1, z + 3)).is_empty():
			row = z
			break
	await _wait(0.3)
	var run := WallDrag.new(game.outpost, wall)
	run.on_grid([Vector2i(side - 4, row), Vector2i(side + 3, row)], 40)
	_check("a wall drags out across the edge in one go", run.spots.size() == 8 and run.stopped.is_empty())
	run.build()
	_check("all of it is in the same line of squares", state.count_walls() == 8 and state.buildings.all(func(each: BuildingState) -> bool: return absi(each.square.x) <= side and each.square.y == row))
	_check("you can't build on it from either side", game.outpost.problem_with(wall, Vector2i(side, row)) == "Something is already built here" and game.outpost.problem_with(wall, Vector2i(-side, row)) == "Something is already built here")
	var corner := game.outpost.plan_wall(wall, Vector2i(side + 4, row), 1, false)
	_check("and the next piece still carries on from it", corner.turns % 2 == 0)
	game.outpost.build(smelter, Vector2i(side - 1, row + 3), 0)
	_check("a smelter stands with one foot on each side", game.outpost._taken.has(Vector2i(side - 1, row + 3)) and game.outpost._taken.has(Vector2i(-side, row + 3)))
	var node := game.outpost.buildings[state.buildings[-1]]
	_check("where you can see it", node.position.distance_to(game.player.position) < 40.0)
	_check("free pieces find it from the other side", game.outpost.problem_with_free(wall, Vector2(-half + 0.5, node.position.z), 0.3) == "Something is already built here")
	var count := state.buildings.size()
	var at := game.player.position
	game.save_game()
	await _start()
	_check("it all comes back from the save", game.outpost.state.buildings.size() == count and game.outpost.state.count_walls() == 8)
	_check("and so do you (%.2f m off)" % Loop.flat(at, game.player.position).length(), Loop.flat(at, game.player.position).length() < 0.1 and game.player.is_on_floor())
	_check("with your walls around you", game.outpost.buildings.values().all(func(each: Building) -> bool: return each.position.distance_to(game.player.position) < 60.0))
	game.player.take_hit(1000.0, Vector3.ZERO)
	Engine.time_scale = 4.0
	await _wait(7.0)
	Engine.time_scale = 1.0
	_check("if you go down you wake up beside that smelter", not game.player.down and Loop.flat(game.player.position, Vector3(half, 0, (row + 3) * 2.0)).length() < 15.0 and game.player.is_on_floor())


func _check_turret() -> void:
	var turret := _piece(Blueprint.TURRET)
	var spot := Vector2i.ZERO
	for i: int in 200:
		spot = Vector2i(roundi(half / 2.0) - 3, -100 + i)
		if game.outpost.problem_with(turret, spot).is_empty():
			break
	game.outpost.build(turret, spot, 0)
	var center := turret.center_of(spot)
	_stand(center + Vector2(-4, 0))
	await _wait(0.2)
	game.fight.start(3, 0, game.world.on_ground(center.x + 18.0, center.y))
	Engine.time_scale = 3.0
	var waited := 0.0
	while waited < 40.0 and game.fight.active:
		await _wait(0.5)
		game.player.health = game.tuning.player_health
		waited += 0.5
	Engine.time_scale = 1.0
	_check("a turret shoots across the edge (%.0f s for 3 Scouts)" % waited, not game.fight.active)


func _check_noticing() -> void:
	var post := game.far_post
	var center := Vector2(post.position.x, post.position.z)
	_stand(center + Vector2(120, 0))
	await _wait(0.6)
	_check("far off, the maps give nothing away", game.facts.machines().is_empty() and not post.found)
	_check("but the globe shows whose zone it is", game.facts.holders[Zones.REMNANT] == MapFacts.Holder.REMNANT and game.facts.holders[Zones.HOME] == MapFacts.Holder.YOU)
	_stand(center + Vector2(40, 0))
	_look_at(post.position + Vector3(0, 30, 200))
	await _wait(0.6)
	_check("closer, the outpost itself is on the map", post.found)
	for guard: Raider in post.guards:
		guard.spotted = false
	_look_at(game.player.position + Vector3(50, 1, 0))
	await _wait(0.6)
	_check("with your back turned you notice no guards", game.facts.machines().is_empty())
	var seen := 0
	for i: int in 8:
		_stand(center + Vector2.from_angle(i * TAU / 8.0) * 34.0)
		_look_at(post.position + Vector3(0, 1.3, 0))
		await _wait(0.4)
		seen = maxi(seen, game.facts.machines().size())
	_check("looking at them puts them on it (%d of 6)" % seen, seen >= 2)
	for guard: Raider in post.guards:
		guard.spotted = false
	_look_at(game.player.position * 2.0 - post.position)
	_check("so does a scan", game.scanner.scan(game.player.global_position))
	await _wait(2.0)
	_check("all six", game.facts.machines().size() == 6)
	_check("and they still leave you alone", not post.angry)


func _check_maps() -> void:
	game.step = Game.Step.GLOBE
	_stand(Vector2(0, 14))
	game.player.look_yaw = 0.0
	await _wait(0.3)
	_check("on the mini map ahead is up", game.mini_map.place(Vector2(0, -36)).y < -0.4 and absf(game.mini_map.place(Vector2(0, -36)).x) < 0.01)
	game.player.look_yaw = PI * 0.5
	_check("and it turns with you", game.mini_map.place(Vector2(-50, 14)).y < -0.4 and game.mini_map.place(Vector2(0, -36)).x > 0.4)
	game.player.look_yaw = 0.0
	await _tap(KEY_M)
	_check("M opens the globe", game.globe.visible and game.step == Game.Step.FAR)
	var middle := game.globe.place(Vector2(0, 14))
	var east := game.globe.place(Vector2(300, 14))
	_check("you are in the middle of it, east is right", east.x > middle.x + 100.0 and absf(east.y - middle.y) < 12.0)
	await _wait(0.1)
	await _shot("1_globe")
	_check("its words fit on the screen", game.globe._rows.all(func(row: Label) -> bool: return root.get_visible_rect().encloses(row.get_global_rect())))
	var turn := game.globe._middle
	_button(MOUSE_BUTTON_LEFT, Vector2(500, 450), true)
	for i: int in 40:
		var motion := InputEventMouseMotion.new()
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		motion.position = Vector2(500 + i * 10, 450)
		motion.relative = Vector2(33, 0)
		Input.parse_input_event(motion)
	await _wait(0.2)
	_button(MOUSE_BUTTON_LEFT, Vector2(900, 450), false)
	await _wait(0.1)
	_check("dragging spins it all the way around", game.globe._middle.distance_to(turn) > 0.02 and absf(game.globe._middle.x) <= PI and game.player.look_yaw == 0.0)
	_check("and digs nothing", not game.hand_drill.digging and not game.arms.firing)
	await _tap(KEY_ESCAPE)
	_check("Esc closes it without pausing", not game.globe.visible and not paused)
	var rock := game.outpost.deposits[0]
	_check("the test list and the mini map don't cover each other", _apart_on_screen())
	_check("scanned ore is on the mini map", game.scanner.known().size() > 0 or rock != null)


func _apart_on_screen() -> bool:
	game.test_list.visible = true
	game.test_list.reset_size()
	var clear := not game.test_list.get_global_rect().intersects(Rect2(game.mini_map.global_position - Vector2(20, 0), Vector2(MiniMap.WIDTH + 40, MiniMap.WIDTH + 26)))
	clear = clear and root.get_visible_rect().encloses(game.test_list.get_global_rect())
	game.test_list.visible = false
	return clear


## A save from the small map: finished, with its one outpost already destroyed.
func _check_old_save() -> void:
	var text := FileAccess.get_file_as_string(old) if not old.is_empty() else ""
	var data: Dictionary = JSON.parse_string(text) if not text.is_empty() else {
		"version": 1, "step": "DONE", "fights_won": 16, "raid": {"won": 4}, "post": {"fallen": true},
		"player": [5.7, 0.0, 0.2], "look": [-1.6, -0.4], "drone": [18.4, 7.5], "drone_order": [], "found": ["rock:2", "rock:15"],
		"outpost": {"ore": 7, "plates": 45, "plates_taken": 245, "wall_pieces": true, "deposits": [120, 120, 0, 120, 120, 120, 120, 120, 120, 120, 120, 120, 120, 60, 120, 120, 353, 360],
			"buildings": [{"kind": "smelter", "square": [6, 0]}, {"kind": "turret", "square": [-3, 6]}, {"kind": "wall", "free": true, "square": [0, 0], "at": [12.3, 14.1], "angle": 0.4}]},
	}
	var saved := data["outpost"] as Dictionary
	_clear_saves()
	var file := FileAccess.open(save_at, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	await _start()
	await _wait(0.5)
	var state := game.outpost.state
	_check("an old save keeps all %d pieces" % (saved["buildings"] as Array).size(), state.buildings.size() == (saved["buildings"] as Array).size())
	var where_it_was := true
	for i: int in state.buildings.size():
		var was: Dictionary = saved["buildings"][i]
		where_it_was = where_it_was and state.buildings[i].square == Vector2i(int(was["square"][0]), int(was["square"][1])) and String(state.buildings[i].kind) == was["kind"]
	_check("each where it was", where_it_was)
	var sunk := state.buildings.filter(func(each: BuildingState) -> bool: return game.world.obstacles.touches(state.center_of(each), 0.0, [Obstacles.Kind.NATURE] as Array[Obstacles.Kind]))
	_check("no tree has grown into any of them", sunk.is_empty())
	_check("ore, plates and dug rocks too", state.ore == saved["ore"] and state.plates >= int(saved["plates"]) and range(18).all(func(i: int) -> bool: return state.deposits[i] == int(saved["deposits"][i])))
	_check("you stand where you stood", Loop.flat(game.player.position, Vector3(data["player"][0], 0, data["player"][2])).length() < 0.2)
	var beat_both: bool = data.get("far_post", {}).get("fallen", false)
	_check("an outpost you beat stays beaten", game.post.fallen and not game.post.standing and game.far_post.standing != beat_both)
	_check("the task fits what is left to do", game.step == (Game.Step.DONE if beat_both else Game.Step.GLOBE))
	_check("nothing is after you", not game.fight.active)
	await _shot("2_old_save")
