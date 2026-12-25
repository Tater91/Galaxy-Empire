extends SceneTree
## Uses the blended tool with real mouse buttons: single blocks, smooth digging, filling, and a room
## marked from above. With a folder as the last word it also takes pictures.

var _test: Node3D
var _failed: int = 0


func _initialize() -> void:
	_run()


func _check(what: String, passed: bool, detail: String = "") -> void:
	print("%s  %s  %s" % ["PASS" if passed else "FAIL", what, detail])
	_failed += int(not passed)


func _steps(count: int) -> void:
	for i: int in count:
		await physics_frame


func _button(which: MouseButton, down: bool, at: Vector2 = Vector2(800, 450)) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = which
	click.pressed = down
	# Without a screen the window is tiny, so go through the same stretch a real click does.
	click.position = root.get_final_transform() * at
	click.global_position = click.position
	Input.parse_input_event(click)
	Input.flush_buffered_events()


func _key(which: Key, down: bool) -> void:
	var press := InputEventKey.new()
	press.physical_keycode = which
	press.pressed = down
	Input.parse_input_event(press)
	Input.flush_buffered_events()


func _snap(name: String) -> void:
	if OS.get_cmdline_user_args().is_empty():
		return
	for i: int in 8:
		await process_frame
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(name + ".png"))


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, DigGround.LAYER_GROUND))


func _run() -> void:
	root.size = Vector2i(1600, 900)
	for old: String in ["", ".corners", "-journal", "-wal", "-shm"]:
		DirAccess.remove_absolute("user://feel_check.sqlite" + old)
	_test = load("res://dig_test.tscn").instantiate()
	_test.save_path = "user://feel_check.sqlite"
	root.add_child(_test)
	var walker: Walker = _test.walker
	var ground: DigGround = _test.ground
	while not ground.is_ready():
		await process_frame
	await _steps(30)
	# A start room to work from, 10 m down: x 0 to 6, z -26 to -20.
	for i: int in 3:
		ground.cut(Vector3(3, -10, -20 - i * 2), Vector3.FORWARD, 6.0, 2.0, 4.0)
	await _steps(60)
	walker.position = Vector3(3, -9.9, -22)
	walker.velocity = Vector3.ZERO
	walker.look_yaw = 0.0
	walker.look_pitch = -0.1
	_test._lamp.visible = true
	await _steps(60)

	walker.position.x = 1.5
	await _steps(10)
	_test.job = 2
	_test.side = 1.0
	var rock: float = _test.rock
	_button(MOUSE_BUTTON_LEFT, true)
	await _steps(8)
	_button(MOUSE_BUTTON_LEFT, false)
	await _steps(30)
	_check("one click takes one 1 m block", absf(_test.rock - rock - 1.0) < 0.6 and _test._uses == 1, "%.2f cubic meters, %d cuts" % [_test.rock - rock, _test._uses])
	await _snap("one-block")
	_test.side = 2.0
	walker.position.x = 5.0
	await _steps(10)
	_button(MOUSE_BUTTON_LEFT, true)
	await _steps(20)
	await _snap("cutting")
	await _steps(200)
	_button(MOUSE_BUTTON_LEFT, false)
	await _steps(30)
	var sharp := 0.0
	for i: int in 60:
		# Down the open edge of the 2 m niche, from inside the room.
		var from := Vector3(4.0 - 0.01 - i * 0.01, -9.3, -24)
		var hit := _ray(from, from + Vector3(0, 0, -4))
		if hit.is_empty() or absf(hit.position.z + 26.0) > 0.06:
			sharp = 0.01 + i * 0.01
	_check("a niche cut from blocks has sharp sides", sharp <= 0.06 and ground.corners.count() > 0, "off by %.0f cm, %d corner pieces" % [sharp * 100, ground.corners.count()])
	var dent := 0.0
	for i: int in 40:
		for j: int in 8:
			var spot := Vector3(0.3 + i * 0.09, -9.93 + j * 0.11, -24)
			var wall := _ray(spot, spot + Vector3(0, 0, -4))
			dent = maxf(dent, INF if wall.is_empty() else absf(wall.position.z + 26.0))
	_check("the wall under a niche stays flat", dent < 0.06, "off by %.1f cm at most" % (dent * 100))
	await _snap("niche")
	rock = _test.rock
	walker.position.z = -25.0
	await _steps(10)
	_button(MOUSE_BUTTON_RIGHT, true)
	await _steps(60)
	_button(MOUSE_BUTTON_RIGHT, false)
	_check("filling uses up rock", _test.rock < rock, "%.0f before, %.0f after" % [rock, _test.rock])

	_test.job = 0
	_test.brush = 1.6
	walker.position = Vector3(1, -9.9, -21.5)
	walker.look_yaw = PI
	walker.look_pitch = 0.0
	await _steps(20)
	var corners: int = ground.corners.count()
	walker.speed = 1.6
	var began := walker.position
	for i: int in 60 * 8:
		if i == 0:
			_button(MOUSE_BUTTON_LEFT, true)
			_key(KEY_W, true)
		await physics_frame
	_key(KEY_W, false)
	_button(MOUSE_BUTTON_LEFT, false)
	_check("smooth digging goes where you look", absf(walker.position.y - began.y) < 0.3 and walker.position.z - began.z > 6.0, "%.1f m forward, %.1f m up or down, corner pieces %d then %d" % [walker.position.z - began.z, walker.position.y - began.y, corners, ground.corners.count()])
	await _snap("smooth-tunnel")

	# Into the ore 14 m down, with a hall that ends in it.
	var vein: Vector4 = ground.pockets[1]
	for i: int in 4:
		ground.cut(Vector3(-1, -16, -12 - i * 2), Vector3.FORWARD, 4.0, 2.0, 4.0)
	await _steps(60)
	walker.position = Vector3(-1, -15.9, -17.5)
	walker.velocity = Vector3.ZERO
	walker.look_yaw = 0.25
	walker.look_pitch = 0.0
	_test.job = 2
	await _steps(30)
	var had: int = _test.ore
	_button(MOUSE_BUTTON_LEFT, true)
	await _steps(75)
	await _snap("ore")
	_button(MOUSE_BUTTON_LEFT, false)
	_check("cutting a block out of ore pays", _test.ore > had, "%d ore, vein %s" % [_test.ore - had, vein])

	# Lumps left in the air.
	var lump := Vector3(-30, -20, 30)
	for x: int in 2:
		for y: int in 2:
			for z: int in 2:
				ground.dig(lump + Vector3(x * 2 - 1, y * 2 - 1, z * 2 - 1) * 1.45, 1.6)
	for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]:
		ground.dig(lump + way * 2.1, 1.4)
	_check("no lumps are left hanging in the air", not ground.is_solid(lump), "")

	# From above.
	walker.position = Vector3(3, -9.9, -22)
	await _steps(20)
	walker.look_yaw = 0.0
	_test.look_from_above(true)
	_test._zoom = 34.0
	_test.tall = 3.0
	_test.drill = 1
	await _steps(5)
	var cam: Camera3D = _test.camera
	var a := cam.unproject_position(Vector3(5, -10, -22))
	var b := cam.unproject_position(Vector3(12.5, -10, -28))
	_button(MOUSE_BUTTON_LEFT, true, a)
	await _steps(2)
	_button(MOUSE_BUTTON_LEFT, false, b)
	var marked: int = _test._marks.size()
	await _steps(15)
	await _snap("marked-from-above")
	var before := Time.get_ticks_msec()
	while not _test._marks.is_empty() and Time.get_ticks_msec() - before < 20000:
		await physics_frame
	await _steps(30)
	_check("a room marked from above gets dug", marked == 20 and not ground.is_solid(Vector3(11, -8.5, -27)) and ground.is_solid(Vector3(14.6, -8.5, -27)), "%d squares in %.1f s" % [marked, (Time.get_ticks_msec() - before) / 1000.0])
	await _snap("dug-from-above")
	print("feel: %s" % ("ALL PASSED" if _failed == 0 else "%d FAILED" % _failed))
	quit(mini(_failed, 1))
