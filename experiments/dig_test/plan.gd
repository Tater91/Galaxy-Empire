extends SceneTree
## Lays out a base from above with the real mouse, locks the drill to it, and mines it out sloppily
## to see that the walls still come out flush. With a folder as the last word it also takes pictures.

const SAVE: String = "user://plan_check.sqlite"

var _test: Node3D
var _failed: int = 0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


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
	click.position = root.get_final_transform() * at
	click.global_position = click.position
	Input.parse_input_event(click)
	Input.flush_buffered_events()


func _tap(which: Key) -> void:
	for down: bool in [true, false]:
		var press := InputEventKey.new()
		press.physical_keycode = which
		press.pressed = down
		Input.parse_input_event(press)
		Input.flush_buffered_events()


## Drags from one spot to another on the level being laid out.
func _drag(from: Vector3, to: Vector3) -> void:
	_test._focus = (from + to) * 0.5
	await _steps(3)
	_button(MOUSE_BUTTON_LEFT, true, _test.camera.unproject_position(from))
	await _steps(2)
	_button(MOUSE_BUTTON_LEFT, false, _test.camera.unproject_position(to))
	await _steps(2)


func _snap(name: String) -> void:
	if OS.get_cmdline_user_args().is_empty():
		return
	for i: int in 8:
		await process_frame
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(name + ".png"))


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, DigGround.LAYER_GROUND))


func _settle() -> void:
	while not _test.plan.is_counted():
		await physics_frame


func _open() -> void:
	_test = load("res://dig_test.tscn").instantiate()
	_test.save_path = SAVE
	root.add_child(_test)
	while not _test.ground.is_ready():
		await process_frame
	await _steps(30)


## The nearest and furthest any ray in a box of starting spots lands from where a face is planned.
## Below zero pokes into the room.
func _off(from: Vector3, u: Vector3, v: Vector3, toward: Vector3, reach: float) -> Vector2:
	var seen := Vector2(INF, -INF)
	for i: int in 41:
		for j: int in 41:
			var spot := from + u * (0.03 + 0.94 * i / 40.0) + v * (0.03 + 0.94 * j / 40.0) + Vector3(0.0013, 0.0017, 0.0011)
			var hit := _ray(spot, spot + toward * (reach + 2.0))
			var off: float = 9.0 if hit.is_empty() else hit.position.distance_to(spot) - reach
			seen = Vector2(minf(seen.x, off), maxf(seen.y, off))
	return seen


func _run() -> void:
	root.size = Vector2i(1600, 900)
	_random.seed = 4
	for old: String in ["", ".corners", ".plan", "-journal", "-wal", "-shm"]:
		DirAccess.remove_absolute(SAVE + old)
	await _open()
	var walker: Walker = _test.walker
	var ground: DigGround = _test.ground
	var plan: DigPlan = _test.plan
	walker.position = Vector3(1, 0.5, 14)
	walker.look_yaw = 0.0
	await _steps(20)

	_tap(KEY_TAB)
	_test._zoom = 60.0
	_test._yaw = 0.0
	await _steps(5)
	_tap(KEY_2)
	await _drag(Vector3(0.5, 0, 9.5), Vector3(3.5, 0, -8.5))
	var top: float = plan.parts[0].start.y if plan.parts.size() == 1 else NAN
	_check("a drag lays out a ramp", plan.parts.size() == 1 and plan.parts[0].long == 20.0 and plan.parts[0].wide == 4.0, str(plan.parts))
	_check("work moves to the foot of the ramp", absf(_test.level - (top - 10.0)) < 0.01, "%.1f" % _test.level)
	var deep: float = _test.level
	_tap(KEY_1)
	await _drag(Vector3(0.5, deep, -10.5), Vector3(3.5, deep, -13.5))
	await _drag(Vector3(-3.5, deep, -14.5), Vector3(7.5, deep, -23.5))
	await _drag(Vector3(8.5, deep, -18.5), Vector3(13.5, deep, -19.5))
	await _drag(Vector3(20.5, deep, 5.5), Vector3(23.5, deep, 8.5))
	var baking := Time.get_ticks_msec()
	await _settle()
	_check("rooms and halls join the plan", plan.parts.size() == 5, "%d parts, worked out in %d ms, floor at %.1f" % [plan.parts.size(), Time.get_ticks_msec() - baking, deep])
	_check("a room with no way in is noticed", not plan.reachable)
	await _snap("layout-no-way-in")
	_test._focus = Vector3(22, deep, 7)
	await _steps(3)
	_button(MOUSE_BUTTON_RIGHT, true, _test.camera.unproject_position(Vector3(22, deep, 7)))
	_button(MOUSE_BUTTON_RIGHT, false)
	await _settle()
	await _steps(5)
	_check("right-click takes a piece off, and the rest can be reached", plan.parts.size() == 4 and plan.reachable)
	_test._focus = Vector3(3, deep, -12)
	await _snap("layout")
	_tap(KEY_TAB)
	await _steps(5)

	_tap(KEY_Z)
	_check("Z locks the drill", _test.locked)
	walker.position = Vector3(8, 0.5, 8)
	walker.look_pitch = -0.9
	await _steps(30)
	_button(MOUSE_BUTTON_LEFT, true)
	await _steps(60)
	await _snap("locked-outside")
	_button(MOUSE_BUTTON_LEFT, false)
	_check("a locked drill won't touch rock outside", _test.rock == 100.0, "%.1f rock" % _test.rock)

	# Down the ramp by hand, sweeping the drill about.
	walker.position = Vector3(2, 0.5, 11)
	walker.look_yaw = 0.0
	_test.brush = 1.5
	_test.drill = 2
	var steps := 0
	while walker.position.z > -6.0 and steps < 60 * 150:
		if steps == 0:
			_button(MOUSE_BUTTON_LEFT, true)
		var t := steps / 60.0
		walker.look_yaw = sin(t * 4.0) * 0.5
		walker.look_pitch = -0.55 + sin(t * 2.7) * 0.6
		walker.wish = Vector2.ZERO
		_test.set_physics_process(true)
		if steps % 3 == 0:
			walker.position += Vector3(0, 0, -0.05) if _ray(walker.position + Vector3(0, 1.0, 0), walker.position + Vector3(0, 1.0, -1.0)).is_empty() else Vector3.ZERO
		steps += 1
		await physics_frame
	await _snap("digging-the-ramp")
	_button(MOUSE_BUTTON_LEFT, false)
	_check("the ramp can be mined on foot with the lock on", walker.position.z <= -6.0 and walker.position.y < -6.0, "at %s after %.0f s" % [walker.position, steps / 60.0])

	# The rest with sloppy bites, always aimed at some rock that is left.
	var bites := 0
	var slowest := 0.0
	var total := 0.0
	while true:
		await _settle()
		if plan.left() == 0 or bites > 1500:
			break
		var piece: PackedVector3Array = plan._left.values().filter(func(some: PackedVector3Array) -> bool: return not some.is_empty())[0]
		for i: int in 3:
			var spot := piece[_random.randi() % piece.size()] + Vector3(_random.randf_range(-1, 1), _random.randf_range(-1, 1), _random.randf_range(-1, 1)) * 0.8
			var began := Time.get_ticks_usec()
			ground.chew(spot, 1.5, plan)
			var ms := (Time.get_ticks_usec() - began) / 1000.0
			slowest = maxf(slowest, ms)
			total += ms
			bites += 1
			await physics_frame
	await _steps(60)
	_check("the whole plan can be dug out", plan.left() == 0 and plan.done() == 1.0, "%d bites, %.1f ms usual, %.1f ms slowest" % [bites, total / bites, slowest])
	var x := Vector3.RIGHT
	var y := Vector3.UP
	var z := Vector3.BACK
	var tall: float = _test.tall
	var faces := {
		"big room floor": _off(Vector3(-4, deep + 1, -24), x * 12, z * 10, Vector3.DOWN, 1.0),
		"big room ceiling": _off(Vector3(-4, deep + 1, -24), x * 12, z * 10, y, tall - 1.0),
		"back wall": _off(Vector3(-4, deep, -22), x * 12, y * tall, Vector3.FORWARD, 2.0),
		"left wall": _off(Vector3(-2, deep, -24), z * 10, y * tall, Vector3.LEFT, 2.0),
		"side hall end": _off(Vector3(12, deep, -20), z * 2, y * tall, x, 2.0),
		"side hall wall": _off(Vector3(8, deep, -19), x * 6, y * tall, Vector3.FORWARD, 1.0),
	}
	for face: String in faces:
		var off: Vector2 = faces[face]
		var flat: bool = "floor" in face
		_check("%s %s" % [face, "is flat" if flat else "is rough, and never pokes in"], off.x > (-0.04 if flat else -0.01) and off.y < (0.04 if flat else 0.13) and (flat or off.y - off.x > 0.03), "from %.1f to %.1f cm outside the plan" % [off.x * 100, off.y * 100])
	var block := PhysicsShapeQueryParameters3D.new()
	block.shape = BoxShape3D.new()
	(block.shape as BoxShape3D).size = Vector3(2, tall, 2) - Vector3.ONE * 0.08
	block.collision_mask = DigGround.LAYER_GROUND
	var blocked := 0
	for i: int in 6:
		for j: int in 5:
			block.transform.origin = Vector3(-3 + i * 2, deep + tall * 0.5, -23 + j * 2)
			blocked += int(not root.world_3d.direct_space_state.intersect_shape(block, 1).is_empty())
	_check("a full block fits every build square", blocked == 0, "%d of 30 touch rock" % blocked)
	var slant := 0.0
	for i: int in 60:
		for j: int in 20:
			var along := 0.05 + 19.9 * i / 59.0
			var spot := Vector3(0.03 + 3.94 * j / 19.0, top - along * 0.5 + 1.0, 10.0 - along)
			var hit := _ray(spot, spot + Vector3(0, -3, 0))
			slant = maxf(slant, 9.0 if hit.is_empty() else absf(hit.position.y - spot.y + 1.0))
	_check("the ramp is smooth", slant < 0.12, "off by %.1f cm at most" % (slant * 100))
	var sharp := 0.0
	for i: int in 60:
		# The doorway from the big room into the side hall.
		var from := Vector3(6.0, deep + 1.0, -20.0 - 0.01 - i * 0.01)
		var hit := _ray(from, from + Vector3(4, 0, 0))
		if hit.is_empty() or absf(hit.position.x - 8.0) > 0.13:
			sharp = 0.01 + i * 0.01
	_check("doorway edges stay put", sharp <= 0.13, "off by %.0f cm" % (sharp * 100))
	walker.position = Vector3(2, deep + 0.1, -16)
	walker.velocity = Vector3.ZERO
	walker.look_yaw = -1.0
	walker.look_pitch = -0.05
	await _steps(30)
	await _snap("finished")

	# A hole dug freehand past the wall, then patched back.
	_tap(KEY_Z)
	ground.dig(Vector3(2, deep + 1.5, -24.5), 1.6)
	await _steps(30)
	var hole := _off(Vector3(0, deep, -22), x * 4, y * tall, Vector3.FORWARD, 2.0)
	_tap(KEY_Z)
	walker.position = Vector3(2, deep + 0.1, -21.5)
	walker.look_yaw = 0.0
	walker.look_pitch = 0.0
	_test.brush = 1.5
	for i: int in 40:
		walker.look_yaw = [-0.6, -0.2, 0.0, 0.2, 0.6][i % 5]
		walker.look_pitch = [-0.2, 0.0, 0.15, 0.05][i / 5 % 4]
		await _steps(2)
		_button(MOUSE_BUTTON_RIGHT, true)
		await _steps(20)
		_button(MOUSE_BUTTON_RIGHT, false)
	await _steps(40)
	var patched := _off(Vector3(0, deep, -22), x * 4, y * tall, Vector3.FORWARD, 2.0)
	_check("right-click patches a wall flush", hole.y > 0.5 and patched.x > -0.01 and patched.y < 0.13, "%.0f cm deep before, %.1f cm after" % [hole.y * 100, patched.y * 100])
	await _snap("patched")

	_check("unlocking lets it dig again", _unlocked_digs(), "")

	var saving: Object = ground.save()
	var file := FileAccess.open(SAVE + ".plan", FileAccess.WRITE)
	file.store_var({"parts": plan.parts, "locked": true})
	file.close()
	while not saving.is_complete():
		await process_frame
	ground.terrain.stream.flush()
	_test.queue_free()
	await _steps(10)
	await _open()
	await _steps(20)
	await _settle()
	_check("the plan and the lock come back after loading", _test.plan.parts.size() == 4 and _test.locked and _test.plan.done() > 0.98, "%.0f%% dug" % (_test.plan.done() * 100))
	print("plan: %s" % ("ALL PASSED" if _failed == 0 else "%d FAILED" % _failed))
	quit(mini(_failed, 1))


func _unlocked_digs() -> bool:
	_tap(KEY_Z)
	return not _test.locked and _test.ground.dig(Vector3(30, -10, 30), 1.6) >= 0 and _test.ground.moved > 5.0
