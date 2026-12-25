extends "res://tests/stage3_check.gd"
## Walks over the poles, alone and chased, and checks that the globe has every place on it once.
## Run: godot --headless --path . --script res://tests/pole_check.gd

var pole: float


func _run() -> void:
	seed(8)
	save_at = "user://pole_check.json"
	root.size = Vector2i(1600, 900)
	Engine.max_physics_steps_per_frame = 40
	for ending: String in ["", ".backup", ".old"]:
		if FileAccess.file_exists(save_at + ending):
			DirAccess.remove_absolute(save_at + ending)
	await _start()
	pole = Loop.pole
	game.step = Game.Step.DONE
	_check_shape()
	await _check_crossing(-1.0)
	await _check_crossing(1.0)
	await _check_chase()
	await _check_drone()
	await _check_from_above()
	_check_globe()
	print("%d of %d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)


func _speed_up(times: float) -> void:
	Engine.time_scale = times
	Engine.physics_ticks_per_second = roundi(60.0 * times)


func _check_shape() -> void:
	_check("a pole is a quarter of a lap from the equator, as on a globe", is_equal_approx(pole * 4.0, Loop.size))
	var bare := true
	for i: int in 400:
		for side: float in [-1.0, 1.0]:
			var z := side * randf_range(Loop.ice, pole + 100.0)
			var x := randf_range(-2000, 2000)
			bare = bare and is_zero_approx(game.world.height_at(x, z)) and game.world.obstacles.around(Vector2(x, z), 0.0).all(func(thing: Vector3) -> bool: return absf(thing.y) < Loop.ice)
	_check("the ice is flat and bare on both sides of the poles", bare)
	var good := true
	for i: int in 400:
		var one := Vector2(randf_range(-800, 800), randf_range(-pole, pole))
		var other := Vector2(randf_range(-800, 800), randf_range(-pole, pole))
		var way := Loop.route(one, other)
		var there := one + way
		good = good and Loop.apart(Loop.home_flat(other), Loop.home_flat(there)).length() < 0.01 or absf(there.y) > pole
		good = good and is_equal_approx(way.length(), Loop.route(other, one).length()) and way.length() <= Loop.apart(one, other).length() + 0.01
	_check("the way somewhere is as long as the way back, and never longer than going around", good)
	_check("up north, the way to the far side goes over the pole", Loop.route(Vector2(0, -390), Vector2(790, -390)).distance_to(Vector2(10, -20)) < 0.01)
	_check("you can't build in the ice", game.outpost.problem_with(game.outpost.blueprints[2], Vector2i(0, 180)).contains("ice"))


## What you see: things near you, measured from your eyes and turned the way you look.
func _seen(thing: Node3D) -> Vector3:
	return thing.global_position * game.view.camera.global_transform


func _check_crossing(side: float) -> void:
	var name_of := "north" if side < 0.0 else "south"
	_stand(Vector2(100, side * (pole - 20.0)))
	game.player.look_yaw = 0.3 if side < 0.0 else PI + 0.3
	game.drone.position = game.player.position + Vector3(4, 2, side * 3.0)
	game.drone.has_order = false
	await _wait(0.3)
	var place := Loop.on_globe(Vector2(game.player.position.x, game.player.position.z))
	_press(KEY_W, true)
	_press(KEY_SHIFT, true)
	var before := game.player.position
	var way := Vector2.ZERO
	var biggest := 0.0
	var globe_step := 0.0
	var turned := 0
	var sway := 0.0
	var seen := _seen(game.drone)
	var in_air := 0
	for i: int in 300:
		await physics_frame
		await process_frame
		var here := game.player.position
		var on_globe := Loop.on_globe(Vector2(here.x, here.z))
		globe_step = maxf(globe_step, on_globe.distance_to(place))
		place = on_globe
		if here.distance_to(before) > 100.0:
			turned += 1
		else:
			biggest = maxf(biggest, here.distance_to(before))
		before = here
		in_air += 0 if game.player.is_on_floor() else 1
		var now := _seen(game.drone)
		sway = maxf(sway, now.distance_to(seen))
		seen = now
	_press(KEY_W, false)
	_press(KEY_SHIFT, false)
	var end := game.player.position
	_check("walking %s over the pole brings you down the other side" % name_of, turned == 1 and absf(Loop.apart(Vector2(end.x, end.z), Vector2(100 + Loop.size * 0.5, end.z)).x) < 45.0 and absf(end.z) < pole - 5.0)
	_check("in one smooth walk (longest step %.2f m, %d ticks off the ground)" % [biggest, in_air], biggest < 0.4 and in_air == 0)
	_check("what flies beside you never jumps in your view (%.2f m)" % sway, sway < 0.6)
	_check("your spot on the globe doesn't jump either (%.3f)" % globe_step, globe_step < 0.03)


func _press(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = down
	Input.parse_input_event(event)


func _check_chase() -> void:
	_stand(Vector2(-300, -(Loop.ice - 40.0)))
	await _wait(0.3)
	await _tap(KEY_G)
	await _wait(0.2)
	var pack := game.fight.raiders.duplicate()
	_speed_up(4.0)
	await _wait(6.0)
	var farthest := 0.0
	var shots := 0
	var biggest := 0.0
	var left: Dictionary[Raider, int] = {}
	var seen: Dictionary[Raider, Vector3] = {}
	game.player.look_yaw = 0.0
	_press(KEY_W, true)
	for i: int in 60 * 38:
		await physics_frame
		game.player.health = game.tuning.player_health
		for raider: Raider in pack:
			var away := raider.position - game.player.position
			away = away.rotated(Vector3.UP, -game.player.look_yaw)
			farthest = maxf(farthest, away.length())
			if seen.has(raider):
				biggest = maxf(biggest, away.distance_to(seen[raider]))
			seen[raider] = away
			if (raider as Scout)._shots_left < left.get(raider, 0):
				shots += 1
			left[raider] = (raider as Scout)._shots_left
	_press(KEY_W, false)
	_check("chased over the pole, you come down on the far side", absf(game.player.position.z) < Loop.ice + 10.0 and absf(Loop.apart(Vector2(-300, 0), Vector2(game.player.position.x, 0)).x) > 600.0)
	_check("every Scout stayed on you (never over %.0f m off)" % farthest, farthest < 60.0)
	_check("without a jump (longest step beside you %.2f m)" % biggest, biggest < 0.8)
	_check("shooting all the way (%d shots)" % shots, shots > 10)
	for raider: Raider in pack:
		raider.take_hit(1000.0)
	_speed_up(1.0)
	await _wait(0.2)
	# One left behind on the far side finds its own way over.
	_stand(Vector2(0, -(Loop.ice - 30.0)))
	await _wait(0.2)
	game.fight.start(1, 0, game.world.on_ground(Loop.size * 0.5, -(Loop.ice - 60.0)))
	var late := game.fight.raiders[0]
	_speed_up(4.0)
	var waited := 0.0
	while waited < 60.0 and late.position.distance_to(game.player.position) > 25.0:
		await _wait(0.5)
		waited += 0.5
		game.player.health = game.tuning.player_health
	_speed_up(1.0)
	_check("a Scout on the far side comes over by itself (%.0f s)" % waited, waited < 45.0)
	late.take_hit(1000.0)
	await _wait(0.2)


func _check_drone() -> void:
	_stand(Vector2(0, 14))
	game.drone.position = game.world.on_ground(200, Loop.ice - 10.0) + Vector3(0, 2, 0)
	game.drone.order_move(game.world.on_ground(Loop.size * -0.5 + 200, Loop.ice - 10.0))
	_speed_up(4.0)
	var waited := 0.0
	while game.drone.has_order and waited < 60.0:
		await _wait(0.5)
		waited += 0.5
	_speed_up(1.0)
	_check("the drone goes over a pole by itself (%.0f s)" % waited, waited < 30.0 and Loop.flat(game.drone.position, game.drone.order_spot).length() < 1.0 and absf(game.drone.position.z) < pole)


func _check_from_above() -> void:
	_stand(Vector2(0, Loop.ice - 60.0))
	game.player.look_yaw = 0.0
	await _wait(0.2)
	await _tap(KEY_TAB)
	await _wait(1.0)
	_speed_up(4.0)
	_press(KEY_S, true)
	await _wait(8.0)
	_press(KEY_S, false)
	_speed_up(1.0)
	_check("from above the view stops where the ice begins", is_equal_approx(game.view.looking_at().z, Loop.ice))
	await _tap(KEY_TAB)
	await _wait(1.2)
	_check("and you drop back into your body", game.view.camera.global_position.distance_to(game.player.eye_transform().origin) < 0.05)


## Turns the globe every way and counts how often each place shows up.
func _check_globe() -> void:
	game.globe.open()
	var once := true
	var in_view := true
	for i: int in 300:
		var spot := Vector2(randf_range(-790, 790), randf_range(-390, 390))
		var point := Loop.on_globe(spot)
		var back := Vector2(atan2(point.x, point.z) / TAU * Loop.size, -asin(point.y) / PI * Loop.pole * 2.0)
		once = once and back.distance_to(spot) < 0.5
		game.globe._middle = Vector2(randf_range(-PI, PI), randf_range(-1.3, 1.3))
		var here := game.globe.place(spot)
		var behind := game.globe.place(Vector2(spot.x + Loop.size * 0.5, -spot.y))
		in_view = in_view and here.is_finite() != behind.is_finite()
	_check("each spot on the globe is one place, and each place one spot", once)
	_check("you see one half of the planet at a time, never a place twice", in_view)
	game.globe.visible = false
