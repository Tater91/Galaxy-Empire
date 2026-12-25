extends SceneTree
## Takes pictures of the look test. Needs a screen. Usage: --script res://shots.gd -- FOLDER


func _initialize() -> void:
	_run(OS.get_cmdline_user_args()[0])


func _run(out: String) -> void:
	var test: Node3D = load("res://look_test.tscn").instantiate()
	root.add_child(test)
	await process_frame
	var player: Player = test.player
	player.process_mode = Node.PROCESS_MODE_DISABLED
	for on: bool in [false, true]:
		test.recolor(on)
		for i: int in test.LINES.size():
			var z: float = test.FIRST - i * test.BACK
			for stand: Node3D in test.stands:
				stand.visible = absf(stand.position.z - z) < 1.0
			await _snap(test, out, "%s%s" % [test.LINES[i].name.to_lower(), "-our-colors" if on else ""], Vector3(0, 0, z + (6.2 if test.LINES[i].name in ["Cargo", "Person"] else 6.8)), 0.0, -0.06)
	for stand: Node3D in test.stands:
		stand.visible = true
	test.recolor(false)
	await _snap(test, out, "start", Vector3(0, 0, 17.0), 0.0, -0.05)
	test.view.toggle()
	test.view.blend = 1.0
	test.view._zoom = 34.0
	test.view._zoom_wanted = 34.0
	test.view._focus = Vector3(0, 0, -6.0)
	await _snap(test, out, "above", Vector3(0, 0, 17.0), 0.0, 0.0)
	quit()


func _snap(test: Node3D, out: String, label: String, at: Vector3, yaw: float, pitch: float) -> void:
	var player: Player = test.player
	player.position = test.world.on_ground(at.x, at.z)
	player.reset_physics_interpolation()
	player.look_yaw = yaw
	player.look_pitch = pitch
	for i: int in 6:
		await process_frame
	root.get_texture().get_image().save_png(out.path_join(label + ".png"))
