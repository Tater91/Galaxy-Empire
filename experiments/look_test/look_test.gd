extends Node3D
## Stands downloaded models next to what the game has now, on the game's own ground and in its own light.

## Each line: what it is, what the game has now, and one downloaded model from each maker.
## A downloaded one is [file, longest side in meters, lift off the ground, its own name if it is something else]. No file leaves a gap.
const LINES: Array[Dictionary] = [
	{"name": "Turret", "now": &"turret", "choices": [
		["", 0.0, 0.0], ["kenney/turret_double.glb", 2.3, 0.0], ["poly_haven/security_camera_01/security_camera_01.gltf", 1.6, 1.4, "Security camera"]]},
	{"name": "Machine", "now": &"smelter", "choices": [
		["", 0.0, 0.0], ["kenney/machine_barrelLarge.glb", 3.4, 0.0], ["poly_haven/portable_generator/portable_generator.gltf", 2.2, 0.0]]},
	{"name": "Cargo", "now": &"", "choices": [
		["quaternius/crate.glb", 1.6, 0.0], ["kenney/barrels.glb", 1.8, 0.0], ["poly_haven/old_military_crate/old_military_crate.gltf", 2.2, 0.0]]},
	{"name": "Ship", "now": &"", "choices": [
		["quaternius/spaceship.glb", 4.0, 0.6], ["kenney/craft_miner.glb", 4.0, 0.0], ["", 0.0, 0.0]]},
	{"name": "Person", "now": &"player", "choices": [
		["quaternius/astronaut.glb", 2.7, 0.0], ["kenney/astronautB.glb", 1.8, 0.0], ["", 0.0, 0.0]]},
	{"name": "Breaker", "now": &"breaker", "enemy": true, "choices": [
		["quaternius/mech.glb", 3.6, 0.0], ["", 0.0, 0.0], ["", 0.0, 0.0]]},
]
## Whose models stand in each place to the right of the game's own.
const MAKERS: Array[String] = ["Cartoon (Quaternius)", "Blocky (Kenney)", "Realistic (Poly Haven)"]
const RECOLOR: Shader = preload("res://recolor.gdshader")
const GAP: float = 4.6
const BACK: float = 6.0
const FIRST: float = 10.0

var player: Player
var view: ViewSwitch
var world: VerathPatch
## True while the cartoon and blocky models wear the game's own colors.
var recolored: bool = false
## Everything on show, in the order it was put out.
var stands: Array[Node3D] = []

var _tuning: Tuning = preload("res://data/tuning.tres")
var _help: Label
var _paints: Array[Array] = []


func _ready() -> void:
	Controls.register()
	var settings := Settings.new()
	settings.lift_time = _tuning.lift_time
	world = VerathPatch.new()
	add_child(world)
	world.build(_tuning)
	# The landing pod stands where the models go.
	world.get_node(^"LandingPod").queue_free()
	world.get_node(^"PodBody").queue_free()
	player = Player.new()
	add_child(player)
	player.setup(_tuning, settings)
	player.position = world.on_ground(0, FIRST + 7.0) + Vector3(0, 0.1, 0)
	player.reset_physics_interpolation()
	view = ViewSwitch.new()
	add_child(view)
	view.setup(_tuning, settings, player, world)
	view.view_changed.connect(_on_view_changed)
	for i: int in LINES.size():
		for x: int in [-9, -3, 3, 9]:
			world.clear_plants(world.on_ground(x, FIRST + 4.0 - i * BACK), 3.1)
		_fill(LINES[i], FIRST - i * BACK)
	_help = Label.new()
	_help.text = "On the left: the game now. Then cartoon, blocky and realistic.\nR: put them in our colors   Tab: look from above   W A S D: walk   Esc: quit"
	_help.position = Vector2(24, 20)
	_help.add_theme_font_size_override(&"font_size", 22)
	_help.add_theme_constant_override(&"outline_size", 8)
	_help.add_theme_color_override(&"font_outline_color", Color.BLACK)
	var layer := CanvasLayer.new()
	layer.add_child(_help)
	add_child(layer)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _fill(line: Dictionary, z: float) -> void:
	var left := -GAP * 1.5
	var ours := _ours(line.now)
	if ours != null:
		_stand(ours, Vector3(left, 0, z), 0.0, "%s\nIn the game now" % line.name)
	for i: int in MAKERS.size():
		var choice: Array = line.choices[i]
		if choice[0] == "":
			continue
		var model := _load_model("res://models/" + choice[0], choice[1])
		if model == null:
			continue
		_stand(model, Vector3(left + GAP * (i + 1), 0, z), choice[2], "%s\n%s" % [choice[3] if choice.size() > 3 else line.name, MAKERS[i]])
		# Kenney's face the other way.
		if choice[0].begins_with("kenney/"):
			model.rotation.y = PI
		if i < 2:
			_find_paint(model, line.get("enemy", false))


## Remembers how to give a model the game's own colors, for the R key.
func _find_paint(node: Node, enemy: bool) -> void:
	var drawn := node as MeshInstance3D
	if drawn != null:
		for i: int in drawn.mesh.get_surface_count():
			var was := drawn.mesh.surface_get_material(i) as BaseMaterial3D
			var paint := ShaderMaterial.new()
			paint.shader = RECOLOR
			paint.set_shader_parameter(&"paint", was.albedo_color)
			if was.albedo_texture != null:
				paint.set_shader_parameter(&"picture", was.albedo_texture)
			paint.set_shader_parameter(&"dark", Color(0.13, 0.12, 0.16) if enemy else Building.DARK)
			paint.set_shader_parameter(&"light", Color(0.42, 0.41, 0.47) if enemy else Building.HULL)
			paint.set_shader_parameter(&"accent", Color(0.72, 0.10, 0.12) if enemy else Building.TRIM)
			_paints.append([drawn, i, paint])
	for child: Node in node.get_children():
		_find_paint(child, enemy)


func recolor(on: bool) -> void:
	recolored = on
	for each: Array in _paints:
		(each[0] as MeshInstance3D).set_surface_override_material(each[1], each[2] if on else null)


func _stand(model: Node3D, at: Vector3, lift: float, words: String) -> void:
	var holder := Node3D.new()
	holder.position = world.on_ground(at.x, at.z) + Vector3(0, lift, 0)
	holder.add_child(model)
	add_child(holder)
	stands.append(holder)
	world.clear_plants(holder.position, 3.4)
	var bounds := _bounds(model)
	var sign := Label3D.new()
	sign.text = words
	sign.position = Vector3(0, bounds.end.y + 0.45, 0)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.pixel_size = 0.005
	sign.font_size = 44
	sign.outline_size = 14
	holder.add_child(sign)
	var box := BoxShape3D.new()
	box.size = bounds.size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = holder.position + bounds.get_center()
	var body := StaticBody3D.new()
	body.collision_layer = VerathPatch.LAYER_SOLID
	body.add_child(shape)
	add_child(body)


## Brings a model in at a real size, standing on the ground and centered.
func _load_model(path: String, longest: float) -> Node3D:
	if not ResourceLoader.exists(path):
		push_warning("Missing model: %s" % path)
		return null
	var inner: Node3D = (load(path) as PackedScene).instantiate()
	var result := Node3D.new()
	result.add_child(inner)
	var bounds := _bounds(result)
	var size := longest / bounds.get_longest_axis_size()
	inner.transform = Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3(-bounds.get_center().x, -bounds.position.y, -bounds.get_center().z) * size) * inner.transform
	for moving: AnimationPlayer in inner.find_children("*", "AnimationPlayer", true, false):
		for name: String in moving.get_animation_list():
			if name.ends_with("Idle"):
				moving.get_animation(name).loop_mode = Animation.LOOP_LINEAR
				moving.play(name)
				break
	return result


## The box around everything drawn under a node, measured from that node.
static func _bounds(node: Node3D) -> AABB:
	var found: Array[AABB] = []
	_gather(node, Transform3D.IDENTITY, found)
	var result := found[0]
	for each: AABB in found:
		result = result.merge(each)
	return result


static func _gather(node: Node, so_far: Transform3D, found: Array[AABB]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		found.append(so_far * (node as MeshInstance3D).mesh.get_aabb())
	for child: Node in node.get_children():
		_gather(child, so_far * (child as Node3D).transform if child is Node3D else so_far, found)


func _ours(kind: StringName) -> Node3D:
	if kind == &"":
		return null
	if kind != &"player" and kind != &"breaker":
		var building := MeshKit.instance(Building.model_of(kind, 0, []))
		building.rotation.y = PI if kind == &"turret" else 0.0
		return building
	var maker: Node = Player.new() if kind == &"player" else Breaker.new()
	var model := MeshKit.instance(maker.call(&"_build_model"))
	maker.free()
	# These face away from you otherwise.
	model.rotation.y = PI
	return model


func _on_view_changed(overhead: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if overhead else Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"menu"):
		get_tree().quit()
	elif event.is_action_pressed(&"rotate_piece"):
		recolor(not recolored)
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
