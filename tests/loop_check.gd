extends "res://tests/stage3_check.gd"
## Runs around the planet, and has raiders and the drone cross the place where the map used to end.
## Run: godot --headless --path . --script res://tests/loop_check.gd
## `-- --part=laps` and `-- --part=chase` run half each, so they can run side by side.
## Add `-- --shots=/some/folder` (with a display) to save pictures along the way.

var half: float
var part: String = ""


func _run() -> void:
	seed(5)
	for word: String in OS.get_cmdline_user_args():
		if word.begins_with("--part="):
			part = word.trim_prefix("--part=")
	save_at = "user://loop_check%s.json" % part
	root.size = Vector2i(1600, 900)
	Engine.max_physics_steps_per_frame = 40
	_clear_saves()
	await _start()
	half = game.world.half_size
	game.step = Game.Step.DONE
	_check_ground()
	if part != "chase":
		await _check_lap(Vector2.RIGHT)
		await _check_lap(Vector2.UP)
	if part != "laps":
		await _check_scouts_chase()
		await _check_guards_chase()
		await _check_breaker()
		await _check_drone()
		await _check_overhead()
		await _check_coming_back()
	print("%d of %d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)


func _clear_saves() -> void:
	for ending: String in ["", ".backup", ".old"]:
		if FileAccess.file_exists(save_at + ending):
			DirAccess.remove_absolute(save_at + ending)


## Hurries time along. The engine stretches each physics step by time_scale, so there are more
## steps to match, and everything moves just as far per step as it does in play.
func _speed_up(times: float) -> void:
	Engine.time_scale = times
	Engine.physics_ticks_per_second = roundi(60.0 * times)


func _check_ground() -> void:
	var world := game.world
	var worst := 0.0
	var steepest := 0.0
	var usual := 0.0
	for i: int in 800:
		var along := i - Loop.pole + 0.3
		var heights: Array[float] = []
		for far: float in [half - 0.01, half + 0.01, -half + 0.01, 100.0, 100.02]:
			heights.append(world.height_at(far, along))
		worst = maxf(worst, absf(heights[1] - heights[2]))
		steepest = maxf(steepest, absf(heights[1] - heights[0]))
		usual = maxf(usual, absf(heights[4] - heights[3]))
	_check("the ground is the same a lap later (%.4f m off)" % worst, worst < 0.001)
	_check("no step where the edges meet (%.3f m, %.3f elsewhere)" % [steepest, usual], steepest < 0.04)
	_check("home is as flat as ever, and the rim is gone", world.height_at(0, 12) == 0.0 and world.height_at(118, 0) < 12.0)
	var bad := 0
	for i: int in 400:
		var spot := Vector2(randf_range(-9000, 9000), randf_range(-Loop.pole, Loop.pole))
		var home := Loop.home_flat(spot)
		if absf(home.x) > half or absf(home.y) > Loop.pole or Loop.apart(home, spot).length() > 0.01:
			bad += 1
		if game.world.obstacles.around(spot, 20.0).size() != game.world.obstacles.around(home, 20.0).size():
			bad += 1
	_check("every place is found again from any number of laps away", bad == 0)


## Whether there is ground under everything you could see from here.
func _covered() -> bool:
	var world := game.world
	var here := game.player.position
	for tile: VerathPatch.Tile in world._tiles.values():
		var away := tile.position + Vector3(VerathPatch.TILE, 0, VerathPatch.TILE) * 0.5 - here
		if absf(away.x) > half + VerathPatch.LOOP_SLACK + ViewSwitch.GATHER_EVERY + 2.0:
			return false
	return true


## Sprints with the real keys, around trees, until the game says you are all the way around.
func _check_lap(way: Vector2) -> void:
	_stand(Vector2(0, 14))
	game.player.trip = Vector2.ZERO
	game.player.trip_turned = false
	await _wait(0.2)
	_speed_up(10.0)
	var keys: Array[Key] = [KEY_W, KEY_SHIFT]
	for key: Key in keys:
		_press(key, true)
	var before := game.player.position
	var start := before
	var biggest := 0.0
	var in_air := 0
	var longest_fall := 0
	var gaps := 0
	var ticks := 0
	var crossed := 0
	var aside_until := 0
	var mark := Vector2.ONE * 100.0
	var zones: Dictionary[String, bool] = {}
	while ticks < 60 * 300:
		await physics_frame
		ticks += 1
		var here := game.player.position
		if here.distance_to(before) > 100.0:
			crossed += 1
		else:
			biggest = maxf(biggest, here.distance_to(before))
		before = here
		in_air = 0 if game.player.is_on_floor() else in_air + 1
		longest_fall = maxi(longest_fall, in_air)
		zones[Zones.name_of(game.zone)] = true
		if ticks % 60 == 0 and not _covered():
			gaps += 1
		# Back toward the line, so it ends where it began.
		var drift := game.player.trip.dot(way.orthogonal())
		var wish := (way - way.orthogonal() * clampf(drift * 0.05, -0.5, 0.5)).normalized()
		# Wedged between two trees: step aside for a moment, as anyone would.
		if ticks % 60 == 0:
			if game.player.trip.distance_to(mark) < 2.0:
				aside_until = ticks + 50
			mark = game.player.trip
		if ticks < aside_until:
			wish = (way.orthogonal() - way * 0.5).normalized()
		if game.player.trip_turned:
			wish = -wish
		var steered := game.world.steer(here, Vector3(wish.x, 0, wish.y), 6.0, Player.RADIUS + 0.5)
		game.player.look_yaw = atan2(-steered.x, -steered.z)
		game.player.health = game.tuning.player_health
		if game.hud._note.text.contains("all the way around"):
			break
	for key: Key in keys:
		_press(key, false)
	_speed_up(1.0)
	await _wait(0.2)
	_check("a full lap %s takes %.0f s of sprinting, through %d zones" % ["east" if way.x != 0.0 else "north", ticks / 60.0, zones.size()], game.hud._note.text.contains("all the way around") and zones.size() >= 3)
	_check("it ends where it began (%.1f m off)" % Loop.flat(start, game.player.position).length(), crossed == (0 if way.x != 0.0 else 2) and Loop.flat(start, game.player.position).length() < 12.0)
	_check("no jump on the way (longest step %.2f m, off the ground %.2f s)" % [biggest, longest_fall / 60.0], biggest < 0.35 and longest_fall < 45)
	_check("the ground was always there ahead", gaps == 0)
	game.hud.show_note("", 0.0)
	game.hud._note.text = ""


func _press(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = down
	Input.parse_input_event(event)


## Moves you along like someone running, and counts what the pack does meanwhile.
func _run_away(way: Vector2, meters: float, pace: float, pack: Array[Raider]) -> Dictionary:
	var farthest := 0.0
	var biggest := 0.0
	var shots := 0
	var left: Dictionary[Raider, int] = {}
	var places: Dictionary[Raider, Vector3] = {}
	var gone := 0.0
	while gone < meters:
		await physics_frame
		var step := pace / 60.0
		gone += step
		var steered := game.world.steer(game.player.position, Vector3(way.x, 0, way.y), 6.0, Player.RADIUS + 0.5) * step
		var spot := game.world.on_ground(game.player.position.x + steered.x, game.player.position.z + steered.z)
		game.player.position = spot + Vector3(0, 0.05, 0)
		game.player.velocity = Vector3.ZERO
		game.player.health = game.tuning.player_health
		for raider: Raider in pack:
			farthest = maxf(farthest, raider._flat_to(game.player.position).length())
			if places.has(raider):
				biggest = maxf(biggest, Loop.flat(places[raider], raider.position).length())
			places[raider] = raider.position
			if raider is Scout:
				var now := (raider as Scout)._shots_left
				if now < left.get(raider, 0):
					shots += 1
				left[raider] = now
	return {"farthest": farthest, "biggest": biggest, "shots": shots}


## How often you are hit standing still this long.
func _hits_in(seconds: float) -> int:
	var hits := [0]
	var count_hit := func(_from: Vector3) -> void: hits[0] += 1
	game.player.hurt.connect(count_hit)
	var waited := 0.0
	while waited < seconds:
		await _wait(0.25)
		waited += 0.25
		game.player.health = game.tuning.player_health
	game.player.hurt.disconnect(count_hit)
	return hits[0]


func _all_over(pack: Array) -> bool:
	return pack.all(func(each: Raider) -> bool: return is_instance_valid(each) and Loop.home(each.position).x < 0.0)


func _check_scouts_chase() -> void:
	_stand(Vector2(half - 90.0, 60))
	await _wait(0.3)
	await _tap(KEY_G)
	await _wait(0.2)
	var pack := game.fight.raiders.duplicate()
	_check("Scouts come at the far edge too", pack.size() == game.tuning.scouts_called)
	_speed_up(5.0)
	await _wait(6.0)
	var result: Dictionary = await _run_away(Vector2.RIGHT, 200.0, 7.0, pack)
	_check("you crossed the edge, and so did every Scout", Loop.home(game.player.position).x < 0.0 and _all_over(pack))
	_check("they stayed on you (never over %.0f m behind)" % result["farthest"], result["farthest"] < 45.0)
	_check("none of them jumped (longest step %.2f m)" % result["biggest"], result["biggest"] < 0.6)
	_check("they shot at you all the way (%d shots)" % result["shots"], result["shots"] > 10)
	var hits: int = await _hits_in(10.0)
	_speed_up(1.0)
	_check("and hit you when you stop (%d times in 10 s)" % hits, hits > 0)
	_check("they stand on the copy of the ground you see", pack.all(func(each: Raider) -> bool: return each.position.distance_to(game.player.position) < 60.0))
	await _shot("1_chased")
	for raider: Raider in pack:
		raider.take_hit(1000.0)
	await _wait(0.2)


## The real outpost guards. They give up long before the edge, so here they are stubborn for a while.
func _check_guards_chase() -> void:
	var post := game.far_post
	var center := Vector2(post.position.x, post.position.z)
	_check("the far outpost stands in %s" % Zones.name_of(Zones.at(center)), post.standing and Zones.at(center) == Zones.REMNANT and center.distance_to(Zones.rises[Zones.REMNANT]) < 1.0 and post.guards.size() == 6)
	var give_up := game.tuning.post_chase_within
	game.tuning.post_chase_within = half
	_stand(center + Vector2(17, 0))
	await _wait(0.4)
	_check("coming close turns them on you", post.angry and game.fight.active)
	var scouts: Array[Raider] = post.guards.filter(func(each: Raider) -> bool: return each is Scout)
	_speed_up(5.0)
	var to_edge := half - Loop.home_flat(center).x
	var result: Dictionary = await _run_away(Vector2.RIGHT, maxf(to_edge + 60.0, 200.0), 5.5, scouts)
	_check("its Scouts follow you over the edge, %.0f m from home, shooting (%d shots)" % [scouts[0]._flat_to(scouts[0].home).length(), result["shots"]], _all_over(scouts) and result["shots"] > 10)
	game.tuning.post_chase_within = give_up
	var waited := 0.0
	while waited < 30.0 and post.angry:
		await _wait(0.5)
		game.player.health = game.tuning.player_health
		waited += 0.5
	_check("then they give up", not post.angry and not game.fight.active)
	waited = 0.0
	while waited < 200.0 and not post.guards.all(func(each: Raider) -> bool: return each._flat_to(each.home).length() < 8.0):
		await _wait(1.0)
		waited += 1.0
	_speed_up(1.0)
	_check("and every one finds its way home over it (%.0f s)" % waited, waited > 5.0 and waited < 200.0)


func _check_breaker() -> void:
	var smelter := game.outpost.blueprints[0]
	game.outpost.state.ore = 200
	game.outpost.state.plates = 200
	var square := Vector2i.ZERO
	for i: int in 200:
		square = smelter.square_at(Vector2(half + 12.0, -80.0 + i))
		if game.outpost.problem_with(smelter, square).is_empty():
			break
	_check("you can build past the edge", game.outpost.problem_with(smelter, square).is_empty())
	game.outpost.build(smelter, square, 0)
	var state: BuildingState = game.outpost.state.buildings[-1]
	var middle := smelter.center_of(square)
	_stand(middle + Vector2(0, 30))
	await _wait(0.3)
	game.fight.start(0, 1, game.world.on_ground(middle.x - 36.0, middle.y))
	var breaker := game.fight.raiders[0]
	_speed_up(5.0)
	var waited := 0.0
	while waited < 40.0 and state.health >= smelter.health:
		await _wait(0.5)
		waited += 0.5
	_speed_up(1.0)
	_check("a Breaker walks over the edge and smashes it (%.0f s)" % waited, state.health < smelter.health and Loop.home(breaker.position).x < 0.0)
	breaker.take_hit(10000.0, Vector3.ZERO, Vector3.INF, true)
	await _wait(0.1)
	game.outpost.remove(game.outpost.buildings[state])


func _check_drone() -> void:
	var world := game.world
	game.drone.position = Loop.near(world.on_ground(half - 15.0, 30.0), world.center) + Vector3(0, 2, 0)
	var goal := world.on_ground(-half + 15.0, 30.0)
	game.drone.order_move(goal)
	_speed_up(4.0)
	var farthest := 0.0
	var waited := 0.0
	while game.drone.has_order and waited < 30.0:
		await _wait(0.2)
		waited += 0.2
		farthest = maxf(farthest, Loop.flat(game.drone.position, goal).length())
	_speed_up(1.0)
	_check("the drone takes the short way over the edge (%.1f s)" % waited, farthest < 35.0 and waited < 10.0 and Loop.flat(game.drone.position, game.drone.order_spot).length() < 1.0)


func _check_overhead() -> void:
	_stand(Vector2(half - 6.0, 0))
	await _wait(0.2)
	var body := game.player.position
	await _tap(KEY_TAB)
	await _wait(1.2)
	_speed_up(4.0)
	_press(KEY_D, true)
	await _wait(12.0)
	_press(KEY_D, false)
	_speed_up(1.0)
	var looked := Loop.flat(body, game.view.looking_at()).length()
	_check("from above you can slide over the edge and on", game.view.looking_at().x > half + 200.0)
	_check("your body stays put (%.0f m away now)" % looked, Loop.flat(body, game.player.position).length() < 0.2 and game.player.is_on_floor())
	await _tap(KEY_TAB)
	await _wait(1.2)
	_check("and you drop back into it", game.view.camera.global_position.distance_to(game.player.eye_transform().origin) < 0.05)


## Far out, everything is quietly brought back by whole laps.
func _check_coming_back() -> void:
	_stand(Vector2(30.0, 14.0) + Vector2(Loop.size * 2.0, 0))
	await _wait(0.3)
	var drone_way := game.drone.position - game.player.position
	var health := game.player.health
	game.player.position += Vector3(Loop.size, 0, 0)
	game.player.reset_physics_interpolation()
	var apart := 0.0
	for i: int in 20:
		await process_frame
		apart = maxf(apart, Loop.flat(game.view.camera.global_position, Vector3(30, 0, 14)).length())
	_check("the picture never leaves the spot (%.2f m)" % apart, apart < 0.3)
	_check("three laps out, it brings you back", absf(game.player.position.x) < half and Loop.flat(game.player.position, Vector3(30, 0, 14)).length() < 0.5)
	var way := game.drone.position - game.player.position
	_check("with everything where it was", Loop.flat(way, drone_way).length() < 1.0 and way.length() < Loop.size and _covered())
	_check("on your feet and unhurt", game.player.is_on_floor() and game.player.health == health)
