extends SceneTree
## Plays the first part of stage 3 with real key and mouse events: guns, Scouts, going down, winning.
## Run: godot --headless --path . --script res://tests/stage3_check.gd
## Add `-- --shots=/some/folder` (with a display) to save pictures along the way.

var save_at: String = "user://stage3_check.json"
const MIDDLE := Vector2(800, 450)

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
	seed(5)
	root.size = Vector2i(1600, 900)
	for ending: String in ["", ".backup", ".old"]:
		if FileAccess.file_exists(save_at + ending):
			DirAccess.remove_absolute(save_at + ending)
	await _start()
	_check_sounds()
	await _check_tools()
	await _check_hunting()
	await _check_going_down()
	await _check_quitting()
	await _check_shooting()
	await _check_launcher()
	await _check_cover()
	print("%d of %d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)


func _start() -> void:
	if game != null:
		game.free()
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Game
	game.save_path = save_at
	game.land = 7
	root.add_child(game)
	current_scene = game
	await _wait(0.4)


func _check_sounds() -> void:
	var good := true
	for clip: StringName in game.sounds.names():
		var data := game.sounds.clip_named(clip).data
		var peak := 0
		var total := 0.0
		for i: int in data.size() / 2:
			var level := absi(data.decode_s16(i * 2))
			peak = maxi(peak, level)
			total += level
		if peak < 5000 or total / (data.size() / 2) < 400.0:
			good = false
			print("      %s is too quiet: peak %d, average %.0f" % [clip, peak, total / (data.size() / 2)])
	_check("all %d sounds have something in them" % game.sounds.names().size(), good)


func _check_tools() -> void:
	game.step = Game.Step.GUNS
	await _tap(KEY_Q)
	_check("Q takes out the rifle", game.arms.tool == Arms.Tool.RIFLE and not game.hand_drill.held)
	await _wait(0.1)
	_check("the task moved on", game.step == Game.Step.CALL)
	await _shot("1_rifle")
	_button(MOUSE_BUTTON_LEFT, MIDDLE, true)
	await _wait(1.0)
	_check("holding left-click fires and builds heat (%.2f after a second)" % game.arms.heat, game.arms.heat > 0.35 and game.arms.heat < 0.55)
	await _shot("2_firing")
	await _wait(1.8)
	_check("it overheats and stops", game.arms.overheated)
	_button(MOUSE_BUTTON_LEFT, MIDDLE, false)
	await _wait(2.3)
	_check("and cools off again", not game.arms.overheated and game.arms.heat == 0.0)
	await _tap(KEY_Q)
	_check("Q again takes out the launcher", game.arms.tool == Arms.Tool.LAUNCHER)
	await _wait(0.2)
	await _shot("3_launcher")
	_click(MIDDLE, MOUSE_BUTTON_WHEEL_UP)
	await _wait(0.05)
	_check("the wheel swaps too", game.arms.tool == Arms.Tool.RIFLE)
	var ore := game.outpost.state.ore
	await _face(game.outpost.deposits[0].position + Vector3(0, 0.5, 0), 3.2)
	_button(MOUSE_BUTTON_LEFT, MIDDLE, true)
	await _wait(0.8)
	_button(MOUSE_BUTTON_LEFT, MIDDLE, false)
	_check("a gun doesn't dig", game.outpost.state.ore == ore)


## Stands still in the open and lets them do their worst.
func _check_hunting() -> void:
	_stand(Vector2(0, 0))
	await _tap(KEY_G)
	await _wait(0.1)
	_check("G calls in %d Scouts" % game.tuning.scouts_called, game.fight.active and game.fight.raiders.size() == game.tuning.scouts_called)
	_check("the game saved just before", FileAccess.file_exists(save_at))
	_check("the task moved on again", game.step == Game.Step.FIGHT)
	var nearest := INF
	for scout: Scout in game.fight.raiders:
		nearest = minf(nearest, scout.position.distance_to(game.player.position))
	_check("they start well away (%.0f m)" % nearest, nearest > 30.0)
	await _shot("4_coming")
	var waited := 0.0
	var first_hit := -1.0
	var behind := 0
	var looks := 0
	var most_firing := 0
	var inside := true
	while waited < 60.0 and not game.player.down:
		await _wait(0.1)
		waited += 0.1
		if first_hit < 0.0 and game.player.health < game.tuning.player_health:
			first_hit = waited
			await _shot("5_hit")
		var firing := 0
		for scout: Scout in game.fight.raiders:
			firing += int(scout.mode != Scout.Mode.REST)
			var ground := game.world.height_at(scout.position.x, scout.position.z)
			inside = inside and scout.position.y > ground + 0.3 and maxf(absf(scout.position.x), absf(scout.position.z)) < game.world.half_size
			if first_hit > 0.0:
				looks += 1
				var away := _flat(scout) - _flat(game.player)
				behind += int(away.dot(Vector2(-sin(game.player.look_yaw), -cos(game.player.look_yaw))) < 0.0)
		most_firing = maxi(most_firing, firing)
	print("      first hit after %.1f s, down after %.1f s, behind you %.0f%% of the time" % [first_hit, waited, 100.0 * behind / maxi(looks, 1)])
	_check("standing still gets you shot, but not at once", first_hit > 0.0 and game.player.down and waited - first_hit > 4.0)
	_check("some work their way behind you", behind > looks * 0.25)
	_check("never more than %d firing at once" % game.tuning.scouts_firing_at_once, most_firing <= game.tuning.scouts_firing_at_once)
	_check("they stay above ground and on the map", inside)


func _check_going_down() -> void:
	var where := game.player.position
	await _wait(0.3)
	await _shot("6_down")
	await _hold(KEY_W, 0.5)
	_check("you can't walk while down", game.player.position.distance_to(where) < 0.6)
	_button(MOUSE_BUTTON_LEFT, MIDDLE, true)
	await _wait(0.3)
	_check("or shoot", game.arms.heat == 0.0)
	_button(MOUSE_BUTTON_LEFT, MIDDLE, false)
	await _wait(game.tuning.wake_after - 0.6)
	_check("you wake up healthy", not game.player.down and game.player.health == game.tuning.player_health)
	_check("back at your base", _flat(game.player).distance_to(Vector2(0, 12)) < 8.0 and game.player.is_on_floor())
	_check("the fight is still going", game.fight.active)
	await _tap(KEY_TAB)
	await _wait(1.3)
	_check("from above, a ring marks every Scout", game.fight.raiders.all(func(scout: Raider) -> bool: return scout._ring.visible))
	var waited := 0.0
	while game.player.health >= game.tuning.player_health and waited < 25.0:
		await _wait(0.1)
		waited += 0.1
	_check("your body can be hurt while you are above", game.player.health < game.tuning.player_health)
	await _shot("7_above")
	await _tap(KEY_TAB)
	await _wait(1.2)


func _check_quitting() -> void:
	game.outpost.state.ore += 500
	await _tap(KEY_ESCAPE)
	await _shot("8_menu")
	paused = false
	await _start()
	_check("quitting mid-fight goes back to just before it", not game.fight.active and game.outpost.state.ore < 500 and game.step == Game.Step.CALL)
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(save_at))
	old.erase("fights_won")
	old["step"] = "DONE"
	var file := FileAccess.open(save_at, FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	await _start()
	_check("a finished stage 2 save picks up at the guns", game.step == Game.Step.GUNS)


## Tracks each Scout with the crosshair and holds the trigger, the way a player would.
func _check_shooting() -> void:
	_stand(Vector2(0, 0))
	await _tap(KEY_Q)
	await _tap(KEY_G)
	await _wait(3.5)
	var waited := 0.0
	var pictured := false
	while game.fight.active and waited < 60.0:
		var target := _nearest_seen()
		if target != null:
			_look_at(target.position)
		if target != null and not game.arms.firing and not game.arms.overheated:
			_button(MOUSE_BUTTON_LEFT, MIDDLE, true)
		elif target == null and game.arms.firing:
			_button(MOUSE_BUTTON_LEFT, MIDDLE, false)
		await physics_frame
		waited += 1.0 / 60.0
		if not pictured and target != null and target.position.distance_to(game.player.position) < 15.0:
			pictured = true
			await _shot("9_scout")
	_button(MOUSE_BUTTON_LEFT, MIDDLE, false)
	print("      perfect aim clears them in %.1f s with %.0f health left" % [waited, game.player.health])
	_check("the rifle can win the fight", not game.fight.active and game.fight.fights_won == 1)
	await _wait(0.2)
	_check("the gun tasks are done", game.step == Game.Step.TURRET)
	await _start()
	_check("the win was saved", game.fight.fights_won == 1 and game.step == Game.Step.TURRET)
	game.player.take_hit(50.0, Vector3.ZERO)
	await _wait(game.tuning.heal_after - 1.0)
	_check("you don't heal right away", game.player.health == 50.0)
	await _wait(6.5)
	_check("but you do after a rest", game.player.health == game.tuning.player_health)


func _check_launcher() -> void:
	_stand(Vector2(0, 0))
	await _tap(KEY_Q)
	await _tap(KEY_Q)
	game.fight.start(4, 0, game.fight.far_spot())
	for i: int in 4:
		var scout := game.fight.raiders[i]
		scout.set_physics_process(false)
		scout.position = game.world.on_ground(-3.0 + i * 2.0, -18.0) + Vector3(0, 1.3, 0)
		scout.reset_physics_interpolation()
	await _wait(0.2)
	_look_at(game.world.on_ground(0, -18) + Vector3(0, 1.5, 0))
	await _wait(0.1)
	_click(MIDDLE, MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	_check("one click fires one shell", game.arms.reload > 2.0)
	await _wait(0.45)
	await _shot("10_blast")
	await _wait(0.3)
	print("      one shell left %d of 4 bunched Scouts" % game.fight.raiders.size())
	_check("one shell breaks up a group without clearing it", game.fight.raiders.size() in [1, 2])
	for scout: Scout in game.fight.raiders.duplicate():
		scout.take_hit(1000.0)
	await _wait(0.1)
	_check("the fight ends with the last one", not game.fight.active)
	var smelter := game.outpost.blueprints[0]
	game.outpost.state.ore = 100
	game.outpost.build(smelter, Vector2i(4, 4), 0)
	game.fight.blast(game.player.position)
	_check("blasts never hurt you or your base", game.player.health == game.tuning.player_health and game.outpost.buildings.size() == 1)


## Low walls stop bolts, so Scouts have to climb to reach you behind them.
func _check_cover() -> void:
	var wall := game.outpost.blueprints[2]
	game.outpost.state.plates = 200
	for i: int in 4:
		game.outpost.build(wall, [Vector2i(-1, -2), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-2, -1)][i], i)
		game.outpost.build(wall, [Vector2i(0, -2), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-2, 0)][i], i)
		game.outpost.build(wall.shapes[1], [Vector2i(-2, -2), Vector2i(1, -2), Vector2i(1, 1), Vector2i(-2, 1)][i], i)
	_stand(Vector2(0, 0))
	await _wait(0.2)
	game.fight.start(4, 0, game.fight.far_spot())
	for scout: Scout in game.fight.raiders:
		scout.set_physics_process(false)
	var shooter := game.fight.raiders[0]
	shooter.position = game.world.on_ground(0, -10) + Vector3(0, 1.0, 0)
	for i: int in 20:
		game.fight.fire_bolt(shooter, game.player.position + Vector3(0, 0.7, 0))
	await _wait(0.8)
	_check("a wall stops low shots", game.player.health == game.tuning.player_health)
	for scout: Scout in game.fight.raiders:
		scout.set_physics_process(true)
	var highest := 0.0
	var waited := 0.0
	while waited < 45.0 and game.player.health >= game.tuning.player_health:
		await _wait(0.1)
		waited += 0.1
		for scout: Scout in game.fight.raiders:
			highest = maxf(highest, scout.position.y - game.world.height_at(scout.position.x, scout.position.z))
	await _shot("11_behind_walls")
	_check("a ring of walls doesn't make you safe (hit after %.0f s, Scouts rose to %.1f m)" % [waited, highest], waited < 45.0 and highest > 2.5)
	game.player.take_hit(1000.0, Vector3.ZERO)
	await _wait(game.tuning.wake_after + 0.3)
	var free := game.outpost.problem_with(wall, wall.square_at(_flat(game.player)))
	_check("you wake near the smelter, not inside something", _flat(game.player).distance_to(Vector2(10, 10)) < 9.0 and free == "You are standing there")


func _nearest_seen() -> Scout:
	var best: Scout = null
	for scout: Scout in game.fight.raiders:
		var eye := game.player.eye_transform().origin
		var query := PhysicsRayQueryParameters3D.create(eye, scout.position, VerathPatch.LAYER_GROUND | VerathPatch.LAYER_SOLID)
		if game.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			if best == null or eye.distance_to(scout.position) < eye.distance_to(best.position):
				best = scout
	return best


func _look_at(target: Vector3) -> void:
	var toward := target - game.player.eye_transform().origin
	game.player.look_yaw = atan2(-toward.x, -toward.z)
	game.player.look_pitch = atan2(toward.y, Vector2(toward.x, toward.z).length())


func _stand(spot: Vector2) -> void:
	game.player.position = game.world.on_ground(spot.x, spot.y) + Vector3(0, 0.05, 0)
	game.player.velocity = Vector3.ZERO
	game.player.reset_physics_interpolation()


func _hold(key: Key, seconds: float) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		if down:
			await _wait(seconds)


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
