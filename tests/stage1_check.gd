extends SceneTree
## Plays stage 1 with real key and mouse events and checks what happens.
## Run: godot --headless --path . --script res://tests/stage1_check.gd
## Add `-- --shots=/some/folder` (with a display) to save pictures along the way.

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
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Game
	game.save_path = "user://stage1_check.json"
	SaveFile.set_aside(game.save_path)
	game.land = 7
	root.size = Vector2i(1600, 900)
	root.add_child(game)
	await _wait(0.6)
	game.settings.lift_time = game.tuning.lift_time
	_check("starts in first person", game.view.blend == 0.0 and game.player.in_control)
	_check("player stands on the ground", game.player.is_on_floor())
	await _shot("1_first_person")

	var start := game.player.global_position
	await _hold(KEY_W, 1.6)
	_check("W walks forward", game.player.global_position.z < start.z - 5.0)
	_check("walking finishes the first task", game.step == Game.Step.LIFT)
	var pitch := game.player.look_pitch
	var slide := InputEventMouseMotion.new()
	slide.relative = Vector2(120, 60)
	slide.screen_relative = slide.relative
	_send(slide)
	await _wait(0.1)
	_check("mouse turns the view", game.player.look_pitch < pitch and game.player.look_yaw < 0.0)
	await _tap(KEY_SPACE)
	await _wait(0.12)
	_check("Space jumps", not game.player.is_on_floor())
	await _wait(1.0)

	await _tap(KEY_TAB)
	await _wait(0.4)
	_check("camera is partway up", game.view.blend > 0.1 and game.view.blend < 0.9)
	await _shot("2_lifting")
	await _tap(KEY_TAB)
	await _wait(0.8)
	_check("pressing Tab halfway turns it around", game.view.blend == 0.0 and game.player.in_control)
	_check("back to exactly your eyes", game.view.camera.global_position.distance_to(game.player.eye_transform().origin) < 0.02)
	await _tap(KEY_TAB)
	await _wait(1.2)
	_check("camera is overhead", game.view.blend == 1.0)
	await _shot("3_overhead")

	var body := game.player.global_position
	var camera_at := game.view.camera.global_position
	await _hold(KEY_D, 0.4)
	_check("D slides the camera, not your body", game.view.camera.global_position.distance_to(camera_at) > 3.0 and game.player.global_position.distance_to(body) < 0.05)
	await _tap(KEY_F)
	await _wait(0.2)

	_right_click(Vector2(800, 300))
	await _wait(0.1)
	_check("sending with nothing picked does nothing", not game.drone.has_order)
	_click(game.view.camera.unproject_position(game.drone.global_position), MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	_check("clicking the drone picks it", game.commander.chosen == game.drone and game.step == Game.Step.SEND)
	var drone_at := game.drone.global_position
	var goal := game.world.on_ground(-12.3, -9.2)
	_right_click(game.view.camera.unproject_position(goal))
	await _wait(0.5)
	_check("right-click sends it to that spot", game.drone.has_order and game.drone.order_spot.distance_to(goal) < 1.5)
	await _shot("4_drone_ordered")

	await _tap(KEY_TAB)
	await _wait(0.2)
	_check("the drone keeps going while you drop back in", game.drone.has_order and game.drone.global_position.distance_to(drone_at) > 1.0)
	await _wait(1.0)
	_check("back in first person with the camera tasks done", game.view.blend == 0.0 and game.step == Game.Step.SCAN)
	await _shot("5_back_in_body")
	await _wait_for_drone(10.0)
	_check("the drone arrives", _flat(game.drone.global_position, game.drone.order_spot) < 0.6)

	var spots := RandomNumberGenerator.new()
	spots.seed = 3
	var reached := 0
	Engine.time_scale = 4.0
	Engine.max_physics_steps_per_frame = 32
	for i: int in 12:
		var spot := game.world.on_ground(spots.randf_range(-95, 95), spots.randf_range(-95, 95))
		game.drone.order_move(spot)
		await _wait_for_drone(60.0)
		if _flat(game.drone.global_position, game.drone.order_spot) < 0.6:
			reached += 1
		else:
			print("   missed ", game.drone.order_spot, " stopped at ", game.drone.global_position)
	Engine.time_scale = 1.0
	_check("the drone gets through the jungle (%d of 12 trips)" % reached, reached == 12)

	await _tap(KEY_ESCAPE)
	_check("Esc pauses", paused)
	await _shot("6_menu")
	await _tap(KEY_ESCAPE)
	_check("Esc again carries on", not paused)

	print("%d of %d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)


func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
	print("%s  %s" % ["ok  " if passed else "FAIL", label])


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _wait_for_drone(limit: float) -> void:
	var waited := 0.0
	while game.drone.has_order and waited < limit:
		await _wait(0.25)
		waited += 0.25


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)


func _key(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = down
	_send(event)


func _tap(key: Key) -> void:
	_key(key, true)
	await _wait(0.05)
	_key(key, false)
	await _wait(0.05)


func _hold(key: Key, seconds: float) -> void:
	_key(key, true)
	await _wait(seconds)
	_key(key, false)
	await _wait(0.05)


func _click(spot: Vector2, button: MouseButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = root.get_final_transform() * spot
		event.global_position = event.position
		event.pressed = down
		_send(event)


func _right_click(spot: Vector2) -> void:
	_click(spot, MOUSE_BUTTON_RIGHT)


func _shot(label: String) -> void:
	if shots.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [shots, label])
