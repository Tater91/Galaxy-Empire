extends SceneTree
## Takes pictures of the style test. Needs a screen. Usage: --script res://shots.gd -- FOLDER [names...]

## Name: where the camera is, what it looks at, how wide it sees, and whether it is dusk.
const SHOTS: Dictionary[String, Array] = {
	"arrive": [Vector3(5.5, 1.7, 14.5), Vector3(-0.8, 2.0, 0), 74.0, false],
	"dusk": [Vector3(5.5, 1.7, 14.5), Vector3(-0.8, 2.0, 0), 74.0, true],
	"above": [Vector3(2.0, 24.0, 22.0), Vector3(0, 0, -1.5), 50.0, false],
	"gate": [Vector3(2.6, 1.6, 9.0), Vector3(0.4, 0.85, 5), 50.0, false],
	"turret": [Vector3(-4.8, 1.7, 0.0), Vector3(-7.0, 1.4, 2.5), 60.0, false],
	"drill": [Vector3(5.4, 1.7, 1.6), Vector3(8.5, 1.8, -2.5), 60.0, false],
	"tanks": [Vector3(-10.5, 2.2, -3.0), Vector3(-6.0, 1.8, -7.6), 60.0, false],
	"scout": [Vector3(-3.3, 1.9, 11.0), Vector3(-5.0, 2.25, 9.0), 55.0, false],
	"ground": [Vector3(-1.6, 1.5, 12.2), Vector3(-3.8, 0.4, 9.4), 60.0, false],
}


func _initialize() -> void:
	_run(OS.get_cmdline_user_args())


func _run(words: PackedStringArray) -> void:
	var test: Node3D = load("res://style_test.tscn").instantiate()
	root.add_child(test)
	await process_frame
	test.get_node(^"Words").visible = false
	test.player.process_mode = Node.PROCESS_MODE_DISABLED
	test.view.process_mode = Node.PROCESS_MODE_DISABLED
	var camera: Camera3D = test.view.camera
	for label: String in SHOTS:
		if words.size() > 1 and not label in words:
			continue
		var shot := SHOTS[label]
		test.set_dusk(shot[3])
		camera.look_at_from_position(shot[0], shot[1])
		camera.fov = shot[2]
		for i: int in 4:
			await process_frame
		var picture := root.get_texture().get_image()
		picture.save_png(words[0].path_join(label + ".png"))
		var server := RenderingServer
		print("%s: %d draws, %.2f million triangles, %d MB" % [label, server.get_rendering_info(server.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), server.get_rendering_info(server.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, server.get_rendering_info(server.RENDERING_INFO_VIDEO_MEM_USED) / 1048576])
	test.free()
	quit()
