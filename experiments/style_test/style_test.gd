extends Node3D
## One finished-looking corner of Verath, to pick a style from. Same ground, sizes and camera as the game.

const LOG_EVERY: float = 10.0

var player: Player
var view: ViewSwitch
var world: RealPatch
## The pieces that set the style, by name, for pictures.
var pieces: Dictionary[String, Node3D] = {}

var _tuning: Tuning = preload("res://data/tuning.tres")
var _bit: Node3D
var _door: Node3D
var _guns: Array[Node3D] = []
var _scouts: Array[Node3D] = []
var _lamps: Array[Light3D] = []
var _age: float = 0.0
var _speed: Label
var _frames: Array[float] = []
var _since_log: float = 0.0


func _ready() -> void:
	Controls.register()
	var settings := Settings.new()
	settings.lift_time = _tuning.lift_time
	world = RealPatch.new()
	world.bare = [Rect2(0, -7, 8.0, 7.0), Rect2(0, 5, 11.0, 0.5), Rect2(0, 3, 2.0, 7.0)]
	add_child(world)
	world.build(_tuning)
	_build_outpost()
	player = Player.new()
	add_child(player)
	player.setup(_tuning, settings)
	player.position = world.on_ground(2.0, 15) + Vector3(0, 0.1, 0)
	player.look_yaw = 0.12
	player.reset_physics_interpolation()
	view = ViewSwitch.new()
	add_child(view)
	view.setup(_tuning, settings, player, world)
	view.view_changed.connect(func(overhead: bool) -> void: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if overhead else Input.MOUSE_MODE_CAPTURED)
	_add_words()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _build_outpost() -> void:
	_put("post", StylePieces.command_post(), Vector3(0, 0, -7), 0.0, [[Vector3(10.4, 6.2, 8.4), Vector3(0, 3.1, 0)], [Vector3(2.0, 3.6, 4.6), Vector3(-6.0, 1.8, -0.5)]])
	for x: int in range(-10, 11, 2):
		if x == 0:
			continue
		_put("wall", StylePieces.wall(), Vector3(x, 0, 5), 0.0, [[Vector3(2.0, 1.5, 0.52), Vector3(0, 0.75, 0)]])
	for z: int in range(4, -6, -2):
		for side: float in [-11.0, 11.0]:
			_put("side wall", StylePieces.wall(), Vector3(side, 0, z), PI * 0.5, [[Vector3(2.0, 1.5, 0.52), Vector3(0, 0.75, 0)]])
	var gate := _put("gate", StylePieces.gate_posts(), Vector3(0, 0, 5), 0.0, [[Vector3(0.32, 1.8, 0.6), Vector3(-0.84, 0.9, 0)], [Vector3(0.32, 1.8, 0.6), Vector3(0.84, 0.9, 0)]])
	_door = MeshKit.instance(StylePieces.gate_door())
	gate.add_child(_door)
	for x: float in [-7.0, 7.0]:
		var turret := _put("turret", StylePieces.turret_base(), Vector3(x, 0, 2.5), 0.0, [[Vector3(1.0, 2.3, 1.0), Vector3(0, 1.15, 0)]])
		var top := MeshKit.instance(StylePieces.turret_top())
		top.position.y = TurretGun.HEIGHT
		top.rotation.y = -0.4 * signf(x)
		turret.add_child(top)
		_guns.append(top)
	var drill := _put("drill", StylePieces.drill_frame(), Vector3(8.5, 0, -2.5), 0.3, [[Vector3(2.6, 3.0, 2.6), Vector3(0, 1.5, 0)]])
	_bit = MeshKit.instance(StylePieces.drill_bit())
	drill.add_child(_bit)
	for at: Vector3 in [Vector3(-5.0, 2.3, 9.0), Vector3(-7.6, 3.0, 12.0)]:
		var scout := MeshKit.instance(StylePieces.scout())
		scout.position = world.on_ground(at.x, at.z) + Vector3(0, at.y, 0)
		scout.rotation.y = -2.5
		add_child(scout)
		_scouts.append(scout)
	pieces["scout"] = _scouts[0]
	var drone := Drone.new()
	var helper := MeshKit.instance(drone._build_model())
	drone.free()
	helper.position = Vector3(4.0, 1.9, 1.0)
	add_child(helper)
	for x: float in [-3.0, 3.0]:
		_lamp(Vector3(x, 2.4, -0.9), Color(1.0, 0.80, 0.50), 9.0)
	_lamp(Vector3(0, 2.6, -1.0), Color(0.45, 1.0, 0.90), 7.0)
	_lamp(Vector3(0, 1.6, 6.0), Color(0.45, 1.0, 0.90), 5.0)
	for x: float in [-8.0, 8.0]:
		_lamp(Vector3(x, 1.2, 5.8), Color(1.0, 0.75, 0.42), 6.0)
	# A patch of ground that shows the rock and the plants up close.
	var kinds := RealPatch.rocks_from("res://assets/namaqualand_boulder_04/namaqualand_boulder_04.gltf")
	# The photographed boulder is bright orange. Tone it down to sit in our soil.
	var calmer := kinds[0].mesh.surface_get_material(0).duplicate() as StandardMaterial3D
	calmer.albedo_color = Color(0.62, 0.66, 0.86)
	for each: Array in [[Vector3(-3.6, -0.25, 9.6), 1.0, 0.4], [Vector3(12.5, -0.4, 8.0), 1.5, 2.0]]:
		var rock := kinds[0].duplicate() as MeshInstance3D
		rock.material_override = calmer
		rock.position = world.on_ground(each[0].x, each[0].z) + Vector3(0, each[0].y, 0)
		rock.scale = Vector3.ONE * each[1]
		rock.rotation.y = each[2]
		add_child(rock)
		if not pieces.has("rock"):
			pieces["rock"] = rock
	var cliffs := RealPatch.rocks_from("res://assets/rock_face_01/rock_face_01.gltf")
	for each: Array in [[Vector2(-24, -30), 2.0, 0.3], [Vector2(30, -26), 1.7, -0.9], [Vector2(-34, 6), 1.8, 1.4]]:
		var cliff := cliffs[0].duplicate() as MeshInstance3D
		cliff.position = world.on_ground(each[0].x, each[0].y) - Vector3(0, 1.2, 0)
		cliff.scale = Vector3.ONE * each[1]
		cliff.rotation.y = each[2]
		add_child(cliff)
	for spare: MeshInstance3D in kinds + cliffs:
		spare.free()


func _put(label: String, mesh: Mesh, at: Vector3, turn: float, solids: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = VerathPatch.LAYER_SOLID
	body.position = world.on_ground(at.x, at.z)
	body.rotation.y = turn
	body.add_child(MeshKit.instance(mesh))
	for solid: Array in solids:
		var box := BoxShape3D.new()
		box.size = solid[0]
		var shape := CollisionShape3D.new()
		shape.shape = box
		shape.position = solid[1]
		body.add_child(shape)
	add_child(body)
	world.clear_plants(body.position, 1.6 if label != "post" else 7.5)
	if not pieces.has(label):
		pieces[label] = body
	return body


func _lamp(at: Vector3, color: Color, reach: float) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = color
	light.omni_range = reach
	light.light_specular = 0.1
	add_child(light)
	_lamps.append(light)


func _add_words() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Words"
	add_child(layer)
	_speed = Label.new()
	_speed.position = Vector2(24, 20)
	_speed.add_theme_font_size_override(&"font_size", 20)
	_speed.add_theme_constant_override(&"outline_size", 8)
	_speed.add_theme_color_override(&"font_outline_color", Color.BLACK)
	layer.add_child(_speed)


func set_dusk(on: bool) -> void:
	world.set_dusk(1.0 if on else 0.0)
	var post := pieces["post"].get_child(0) as MeshInstance3D
	(post.material_override as ShaderMaterial).set_shader_parameter(&"lit_rooms", 0.35 if on else 0.005)


func _process(delta: float) -> void:
	_age += delta
	_bit.rotation.y += delta * 3.0
	for i: int in _scouts.size():
		_scouts[i].position.y += cos(_age * 1.6 + i * 2.0) * 0.12 * delta
		_scouts[i].rotation.z = sin(_age * 0.9 + i) * 0.08
	for i: int in _guns.size():
		_guns[i].rotation.y = sin(_age * 0.4 + i * 2.0) * 0.6
	# The door drops into the ground when you walk up, as in the game.
	var near := Vector2(player.position.x, player.position.z - 5.0).length() < 3.2
	_door.position.y = move_toward(_door.position.y, -1.45 if near else 0.0, delta * 3.0)
	for light: Light3D in _lamps:
		light.light_energy = lerpf(0.6, 3.0, world.dusk)
	_frames.append(delta * 1000.0)
	_since_log += delta
	if _since_log >= LOG_EVERY:
		_log_speed()


func _log_speed() -> void:
	_since_log = 0.0
	_frames.sort()
	var server := RenderingServer
	print("speed: %d fps, 99 in 100 frames under %.1f ms, slowest %.1f ms, %d draws, %.2f million triangles, %d MB of graphics memory, %s" % [Engine.get_frames_per_second(), _frames[int(_frames.size() * 0.99)], _frames[-1], server.get_rendering_info(server.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), server.get_rendering_info(server.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, server.get_rendering_info(server.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, "overhead" if view.overhead else "on foot"])
	_frames.clear()
	_speed.text = "W A S D walk   Tab look from above, wheel zooms   R dusk   Esc quit\n%d frames a second" % Engine.get_frames_per_second()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"menu"):
		get_tree().quit()
	elif event.is_action_pressed(&"rotate_piece"):
		set_dusk(world.dusk < 0.5)
	elif event.is_action_pressed(&"switch_view"):
		view.toggle()
	elif event is InputEventMouseMotion and not view.overhead:
		player.look((event as InputEventMouseMotion).screen_relative)
	elif view.overhead and event is InputEventMouseButton and event.is_pressed():
		var button := (event as InputEventMouseButton).button_index
		if button == MOUSE_BUTTON_WHEEL_UP:
			view.zoom(-1.0)
		elif button == MOUSE_BUTTON_WHEEL_DOWN:
			view.zoom(1.0)
