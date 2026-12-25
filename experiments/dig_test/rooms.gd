extends SceneTree
## Plays the dig test's room and ramp tools the way a person would: aim, hold, walk forward.
## With a folder as the last word it also takes pictures. Needs a screen for those: see README.md.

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


## Cuts and walks forward together until it has gone far enough.
func _push(job: int, pitch: float, meters: float, fill: bool = false) -> void:
	var walker: Walker = _test.walker
	_test.job = job
	walker.look_pitch = pitch
	var from := walker.position
	for i: int in 400:
		if i % 12 == 0:
			_test.cut_square(fill)
		walker.wish = Vector2(0, -1)
		await physics_frame
		if Vector2(walker.position.x - from.x, walker.position.z - from.z).length() > meters:
			break
	walker.wish = Vector2.ZERO
	_test._held_cut = {}
	await _steps(30)


func _snap(name: String) -> void:
	if OS.get_cmdline_user_args().is_empty():
		return
	for i: int in 8:
		await process_frame
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(name + ".png"))


func _run() -> void:
	for old: String in ["", "-journal", "-wal", "-shm"]:
		DirAccess.remove_absolute("user://rooms_check.sqlite" + old)
	_test = load("res://dig_test.tscn").instantiate()
	_test.save_path = "user://rooms_check.sqlite"
	root.add_child(_test)
	var walker: Walker = _test.walker
	while not _test.ground.is_ready():
		await process_frame
	await _steps(30)
	_test.set_physics_process(false)
	walker.process_mode = Node.PROCESS_MODE_INHERIT
	walker.speed = 4.0
	walker.position = Vector3(1, 0.1, 15)
	await _steps(30)
	_test.wide = 2.0
	await _push(4, -0.5, 18.0)
	var bottom := walker.position
	_check("holding the ramp tool and walking takes you down", bottom.y < -7.0, "at %s" % bottom)
	await _snap("ramp")
	await _push(3, -0.05, 10.0)
	_check("a hall from the foot of a ramp starts level with it", absf(walker.position.y - roundf(walker.position.y * 2.0) / 2.0) < 0.06, "at %s" % walker.position)
	_test.wide = 6.0
	_test.tall = 3.5
	await _push(3, -0.05, 8.0)
	_test.wide = 4.0
	walker.look_yaw = -PI / 2
	await _push(3, -0.05, 5.0)
	var level := walker.position.y
	_test._lamp.visible = true
	walker.look_yaw = PI * 0.75
	walker.look_pitch = -0.1
	await _snap("room")
	walker.look_yaw = PI * 0.5
	walker.look_pitch = -0.45
	_test._toggle_block()
	_check("a test block goes down on the grid", _test._blocks.size() == 1)
	walker.look_pitch = -0.1
	_test.job = 3
	await _snap("room-with-block")
	_check("the floor is one level", absf(walker.position.y - level) < 0.02)
	_test.look_from_above(true)
	_test._zoom = 38.0
	_test._focus = walker.position + Vector3(-4, 0, 4)
	_test._yaw = 0.4
	await _snap("from-above")
	print("rooms: %s" % ("ALL PASSED" if _failed == 0 else "%d FAILED" % _failed))
	quit(mini(_failed, 1))
