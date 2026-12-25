extends SceneTree
## Uses the blended tool with real mouse buttons: wearing rock down, tunneling, and filling. With a folder as the last word it also takes pictures.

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

	# Damage: how long a bite takes, that it stays, and that it goes by material and drill.
	walker.position = Vector3(3, -9.9, -24)
	await _steps(10)
	var began := _test._uses as int
	_button(MOUSE_BUTTON_LEFT, true)
	await _steps(16)
	_button(MOUSE_BUTTON_LEFT, false)
	await _steps(3)
	_check("letting go early leaves the rock damaged, not broken", _test._uses == began and ground.worn_count() > 0, "%d damaged blocks" % ground.worn_count())
	_button(MOUSE_BUTTON_LEFT, true)
	await _steps(4)
	var left: float = _test._bite.health / _test._bite.whole
	_check("the damage is still there when you come back", left < 0.85 and left > 0.2, "%.0f%% of its health left" % (left * 100))
	var steps := 0
	while _test._uses == began and steps < 300:
		steps += 1
		await physics_frame
	_button(MOUSE_BUTTON_LEFT, false)
	_check("then it breaks, and pays rock", _test._uses == began + 1 and _test.rock > 100.0, "%.1f cubic meters" % (_test.rock - 100.0))
	await _steps(20)
	await _snap("one-bite")
	_button(MOUSE_BUTTON_LEFT, true)
	await _steps(20)
	await _snap("drilling")
	_button(MOUSE_BUTTON_LEFT, false)
	var speeds := {}
	for drill: int in DigRules.DRILLS.size():
		for spot: Vector3 in [Vector3(30, ground.natural_height(30, 30) - 1.2, 30), Vector3(30, -12, 30), Vector3(30, -30, 30)]:
			var bite := ground.survey(drill, spot, 0.8)
			var name := "%s in %s" % [DigRules.DRILLS[drill].name, DigRules.MATERIALS[ground.material_at(spot)].name.to_lower()]
			speeds[name] = bite.health / DigRules.DRILLS[drill].power
	print("      seconds for a 1.6 m bite: ", speeds)
	_check("harder ground takes longer and better drills are faster", speeds["Hand drill in dirt"] < speeds["Hand drill in rock"] and speeds["Hand drill in rock"] < speeds["Hand drill in hard rock"] and speeds["Diamond drill in hard rock"] < speeds["Hand drill in hard rock"] / 8.0)

	# A freehand tunnel.
	_test.drill = 1
	_test.brush = 1.25
	var from := walker.position
	walker.speed = 1.2
	_button(MOUSE_BUTTON_LEFT, true)
	for i: int in 60 * 25:
		walker.look_yaw = sin(i * 0.05) * 0.35
		walker.look_pitch = sin(i * 0.031) * 0.28
		if i == 0:
			_key(KEY_W, true)
		await physics_frame
	_key(KEY_W, false)
	_button(MOUSE_BUTTON_LEFT, false)
	walker.look_yaw = 0.2
	walker.look_pitch = 0.0
	_check("a freehand tunnel stays level", absf(walker.position.y - from.y) < 0.4 and from.z - walker.position.z > 4.0, "%.1f m forward, %.1f m up or down" % [from.z - walker.position.z, walker.position.y - from.y])
	await _steps(20)
	await _snap("freehand-tunnel")

	# Looking at each material.
	for at: Array in [["dirt", Vector3(40, ground.natural_height(40, -10) - 1.6, -10)], ["hard", Vector3(40, -30, -10)], ["ore", Vector3(0, -14, -18.5)]]:
		var room: Vector3 = at[1]
		ground.cut(room + Vector3(0, -1.5, 3), Vector3.FORWARD, 4.0, 6.0, 3.0)
		await _steps(40)
		for i: int in 14:
			ground.chew(room + Vector3(sin(i * 2.4) * 1.6, cos(i * 1.7) * 1.0, -3.2), 1.0)
		walker.position = Vector3(3, -9.9, -21)
		await _steps(150)
		walker.position = room + Vector3(0, -1.4, 0)
		walker.velocity = Vector3.ZERO
		walker.look_yaw = 0.0
		walker.look_pitch = 0.0
		await _steps(20)
		await _snap("wall-" + at[0])
	var had: int = _test.ore
	_test.drill = 0
	_button(MOUSE_BUTTON_LEFT, true)
	await _steps(48)
	await _snap("drilling-ore")
	await _steps(150)
	_button(MOUSE_BUTTON_LEFT, false)
	_check("drilling ore pays ore", _test.ore > had, "%d ore" % (_test.ore - had))
	_check("filling uses up rock", _fills(), "")

	# Lumps left in the air.
	var lump := Vector3(-30, -20, 30)
	for x: int in 2:
		for y: int in 2:
			for z: int in 2:
				ground.dig(lump + Vector3(x * 2 - 1, y * 2 - 1, z * 2 - 1) * 1.45, 1.6)
	for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]:
		ground.dig(lump + way * 2.1, 1.4)
	_check("no lumps are left hanging in the air", not ground.is_solid(lump), "")

	print("feel: %s" % ("ALL PASSED" if _failed == 0 else "%d FAILED" % _failed))
	quit(mini(_failed, 1))


func _fills() -> bool:
	var before: float = _test.rock
	_test.ground.raise(Vector3(40, -29, -9), 1.0)
	_test._took(0, Vector3.ZERO, Vector3.ONE)
	return _test.rock < before
