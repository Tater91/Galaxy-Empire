extends SceneTree
## Takes pictures of the dig test. Needs a screen: see README.md.

var _out: String


func _initialize() -> void:
	_out = OS.get_cmdline_user_args()[0]
	_run()


func _snap(name: String) -> void:
	for i: int in 6:
		await process_frame
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))


func _run() -> void:
	var test: Node3D = load("res://dig_test.tscn").instantiate()
	root.add_child(test)
	var ground: DigGround = test.ground
	while not ground.is_ready():
		await process_frame
	test.set_physics_process(false)
	var legs: Array[Vector3] = [Vector3(0, 1.2, 16), Vector3(0, -12, -12), Vector3(0, -13, -22), Vector3(14, -13, -26)]
	for i: int in legs.size() - 1:
		for step: int in 31:
			ground.dig(legs[i].lerp(legs[i + 1], step / 30.0), 2.2)
	ground.dig(Vector3(0, -13, -23), 3.5)
	ground.dig(Vector3(14, ground.natural_height(14, 2), 2), 1.7)
	for i: int in 5:
		ground.raise(Vector3(10 + i, i * 0.8, 8), 2.0)
	ground.flatten(Vector3(-20, 0.5, -6), 6.0)
	await create_timer(1.0).timeout
	var walker: Walker = test.walker
	walker.process_mode = Node.PROCESS_MODE_DISABLED
	walker.position = Vector3(3, 1.0, 22)
	walker.look_yaw = 0.05
	walker.look_pitch = -0.22
	await _snap("surface")
	walker.position = Vector3(0, -14.9, -17)
	walker.look_yaw = -0.15
	walker.look_pitch = -0.05
	test._lamp.visible = true
	await _snap("mine")
	test.look_from_above(true)
	test._focus = Vector3(2, -12, -8)
	test._yaw = 0.5
	await _snap("mine-from-above")
	ground.slice_at(1000.0)
	test.cut = 40.0
	await _snap("above-uncut")
	quit()
