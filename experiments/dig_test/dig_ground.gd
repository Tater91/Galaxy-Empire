class_name DigGround
extends Node3D
## Ground you can dig anywhere. The hills use the same noise as the real game, but the
## ground is solid all the way down instead of being a sheet.

const LAYER_GROUND: int = 1
## Nothing can be dug below this height.
const BEDROCK: float = -40.0
const CLEARING: float = 24.0
## Ore in one cubic meter of an ore pocket.
const ORE_PER_CUBE: float = 4.0

var terrain: VoxelLodTerrain
## Ore pockets as x, y, z and radius.
var pockets: Array[Vector4] = []
var size: float

var _tool: VoxelTool
var _hills: ZN_FastNoiseLite
var _look: ShaderMaterial
var _unpaid: float = 0.0
var _pieces: int = 0
var _still_for: float = 0.0


func build(new_size: float, world_seed: int, save_path: String) -> void:
	size = new_size
	_hills = ZN_FastNoiseLite.new()
	_hills.noise_type = ZN_FastNoiseLite.TYPE_OPEN_SIMPLEX_2S
	_hills.seed = world_seed
	_hills.period = 1.0 / 0.014
	_hills.fractal_octaves = 3
	_place_pockets(world_seed)
	_look = ShaderMaterial.new()
	_look.shader = preload("res://ground.gdshader")
	_look.set_shader_parameter(&"pockets", pockets)
	_look.set_shader_parameter(&"pocket_count", pockets.size())
	terrain = VoxelLodTerrain.new()
	terrain.name = "Terrain"
	terrain.generator = _make_generator()
	terrain.mesher = VoxelMesherTransvoxel.new()
	terrain.streaming_system = VoxelLodTerrain.STREAMING_SYSTEM_CLIPBOX
	# The edges must line up with the biggest pieces, which are 128 m with 4 levels of detail.
	# Otherwise the add-on reports errors and never finishes loading.
	terrain.voxel_bounds = AABB(Vector3(-size * 0.5, -128, -size * 0.5), Vector3(size, 256, size))
	terrain.lod_count = 4
	terrain.lod_distance = 64.0
	terrain.secondary_lod_distance = 64.0
	terrain.view_distance = 1024
	terrain.collision_lod_count = 2
	terrain.collision_layer = LAYER_GROUND
	terrain.collision_mask = 0
	terrain.full_load_mode_enabled = true
	terrain.threaded_update_enabled = true
	terrain.material = _look
	add_child(terrain)
	if not save_path.is_empty():
		var stream := VoxelStreamSQLite.new()
		stream.database_path = save_path
		terrain.stream = stream
	_tool = terrain.get_voxel_tool()
	_tool.channel = VoxelBuffer.CHANNEL_SDF


## Loads the ground around something. It has to wait for saved digging to come back first:
## the add-on never draws the ground for a viewer that was there before the save finished loading.
func follow(thing: Node3D, distance: int = 1024, seen: bool = true) -> void:
	while not _tool.is_area_editable(AABB(Vector3.ZERO, Vector3.ONE)):
		await get_tree().process_frame
	var viewer := VoxelViewer.new()
	viewer.view_distance = distance
	viewer.requires_visuals = seen
	thing.add_child(viewer)


## Digging waits for this. The add-on remembers a hole dug while the ground is still
## loading, but doesn't show it or let you into it until the same spot is dug again.
func is_ready() -> bool:
	return _pieces > 0 and _still_for > 0.5


func _process(delta: float) -> void:
	if is_ready():
		return
	var now := terrain.debug_get_mesh_block_count()
	_still_for = _still_for + delta if now == _pieces else 0.0
	_pieces = now


## The untouched ground height, worked out from the seed alone.
func natural_height(x: float, z: float) -> float:
	var wild := smoothstep(CLEARING * 0.8, CLEARING * 2.2, Vector2(x, z).length())
	var edge := smoothstep(0.80, 1.0, maxf(absf(x), absf(z)) / (size * 0.5))
	return _hills.get_noise_2d(x, z) * 9.0 * wild + edge * 24.0


## First ground at or below a spot. Unlike the game's height_at, it works inside a mine.
func floor_below(spot: Vector3) -> float:
	var hit := _tool.raycast(spot, Vector3.DOWN, 120.0)
	return NAN if hit == null else spot.y - hit.distance


## True if this spot is inside solid ground.
func is_solid(spot: Vector3) -> bool:
	return _tool.get_voxel_f(Vector3i(spot.round())) < 0.0


func can_edit(spot: Vector3, radius: float) -> bool:
	var reach := Vector3.ONE * (radius + 2.0)
	var half := size * 0.5 - radius - 4.0
	return is_ready() and spot.y - radius > BEDROCK and absf(spot.x) < half and absf(spot.z) < half and _tool.is_area_editable(AABB(spot - reach, reach * 2.0))


## Digs a ball out of the ground. Returns the whole ore that came loose.
func dig(spot: Vector3, radius: float) -> int:
	if not can_edit(spot, radius):
		return 0
	var near := pockets.filter(func(pocket: Vector4) -> bool: return Vector3(pocket.x, pocket.y, pocket.z).distance_to(spot) < pocket.w + radius + 1.0)
	var before := _solid_ore(spot, radius, near)
	_tool.mode = VoxelTool.MODE_REMOVE
	_tool.do_sphere(spot, radius)
	_unpaid += maxf(before - _solid_ore(spot, radius, near), 0.0) * ORE_PER_CUBE
	var ore := int(_unpaid)
	_unpaid -= ore
	return ore


func raise(spot: Vector3, radius: float) -> void:
	if can_edit(spot, radius):
		_tool.mode = VoxelTool.MODE_ADD
		_tool.do_sphere(spot, radius)


## Cuts and fills a round pad so its top is level with the given height.
func flatten(center: Vector3, radius: float, tall: int = 6) -> void:
	if not can_edit(center, maxf(radius, tall)):
		return
	var reach := ceili(radius) + 1
	var corner := Vector3i(floori(center.x) - reach, floori(center.y) - tall, floori(center.z) - reach)
	var piece := VoxelBuffer.new()
	piece.create(reach * 2 + 1, tall * 2, reach * 2 + 1)
	_tool.copy(corner, piece, 1 << VoxelBuffer.CHANNEL_SDF)
	for z: int in piece.get_size().z:
		for x: int in piece.get_size().x:
			var away := Vector2(corner.x + x - center.x, corner.z + z - center.z).length()
			if away > radius:
				continue
			for y: int in tall * 2:
				piece.set_voxel_f(clampf(corner.y + y - center.y, -1.0, 1.0), x, y, z, VoxelBuffer.CHANNEL_SDF)
	_tool.paste(corner, piece, 1 << VoxelBuffer.CHANNEL_SDF)


## How much of a building's footprint still has ground right under it, from 0 to 1.
func support_under(center: Vector3, half: float) -> float:
	var held := 0
	for x: float in [-half, 0.0, half]:
		for z: float in [-half, 0.0, half]:
			held += int(is_solid(center + Vector3(x, -1.0, z)))
	return held / 9.0


func slice_at(height: float) -> void:
	RenderingServer.global_shader_parameter_set(&"slice_height", height)


func save() -> VoxelSaveCompletionTracker:
	return terrain.save_modified_blocks()


## Cubic meters of ore still solid near a spot.
func _solid_ore(spot: Vector3, radius: float, near: Array) -> float:
	if near.is_empty():
		return 0.0
	var total := 0.0
	var reach := ceili(radius) + 1
	var corner := Vector3i(spot.floor()) - Vector3i.ONE * reach
	var piece := VoxelBuffer.new()
	piece.create(reach * 2 + 1, reach * 2 + 1, reach * 2 + 1)
	_tool.copy(corner, piece, 1 << VoxelBuffer.CHANNEL_SDF)
	for z: int in piece.get_size().z:
		for x: int in piece.get_size().x:
			for y: int in piece.get_size().y:
				var at := Vector3(corner + Vector3i(x, y, z))
				for pocket: Vector4 in near:
					if at.distance_to(Vector3(pocket.x, pocket.y, pocket.z)) < pocket.w:
						total += clampf(0.5 - piece.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF), 0.0, 1.0)
						break
	return total


## Some pockets break the surface. The rest are 8 to 30 meters down, and bigger the deeper they are.
func _place_pockets(world_seed: int) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = world_seed + 2
	pockets.append(Vector4(14, natural_height(14, 2) - 0.6, 2, 2.2))
	pockets.append(Vector4(0, -14, -22, 4.0))
	for i: int in 46:
		var at := Vector2(random.randf_range(-100, 100), random.randf_range(-100, 100))
		var top := natural_height(at.x, at.y)
		if i < 12:
			pockets.append(Vector4(at.x, top - 0.6, at.y, 2.2))
		else:
			var deep := random.randf_range(8.0, 30.0)
			pockets.append(Vector4(at.x, maxf(top - deep, BEDROCK + 6.0), at.y, lerpf(2.5, 5.0, deep / 30.0)))


func _make_generator() -> VoxelGeneratorGraph:
	var generator := VoxelGeneratorGraph.new()
	var graph := generator.get_main_function()
	var add := func(kind: int, inputs: Array, params: Dictionary = {}) -> int:
		var node := graph.create_node(kind, Vector2.ZERO)
		# Otherwise a plain number on an x or z input is quietly swapped for the position.
		graph.set_node_default_inputs_autoconnect(node, false)
		for i: int in inputs.size():
			if inputs[i] is int:
				graph.add_connection(inputs[i], 0, node, i)
			else:
				graph.set_node_default_input(node, i, inputs[i])
		for key: String in params:
			graph.set_node_param_by_name(node, key, params[key])
		return node
	var x: int = add.call(VoxelGraphFunction.NODE_INPUT_X, [])
	var y: int = add.call(VoxelGraphFunction.NODE_INPUT_Y, [])
	var z: int = add.call(VoxelGraphFunction.NODE_INPUT_Z, [])
	var rolling: int = add.call(VoxelGraphFunction.NODE_FAST_NOISE_2D, [x, z], {"noise": _hills})
	var away: int = add.call(VoxelGraphFunction.NODE_DISTANCE_2D, [x, z, 0.0, 0.0])
	var wild: int = add.call(VoxelGraphFunction.NODE_SMOOTHSTEP, [away], {"edge0": CLEARING * 0.8, "edge1": CLEARING * 2.2})
	var hills: int = add.call(VoxelGraphFunction.NODE_MULTIPLY, [add.call(VoxelGraphFunction.NODE_MULTIPLY, [rolling, wild]), 9.0])
	var far: int = add.call(VoxelGraphFunction.NODE_MAX, [add.call(VoxelGraphFunction.NODE_ABS, [x]), add.call(VoxelGraphFunction.NODE_ABS, [z])])
	var edge: int = add.call(VoxelGraphFunction.NODE_SMOOTHSTEP, [far], {"edge0": 0.4 * size, "edge1": 0.5 * size})
	var height: int = add.call(VoxelGraphFunction.NODE_ADD, [hills, add.call(VoxelGraphFunction.NODE_MULTIPLY, [edge, 24.0])])
	add.call(VoxelGraphFunction.NODE_OUTPUT_SDF, [add.call(VoxelGraphFunction.NODE_SUBTRACT, [y, height])])
	var result: Dictionary = generator.compile()
	assert(result.success, str(result))
	return generator
