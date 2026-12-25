class_name RealPatch
extends VerathPatch
## The game's own piece of Verath: same ground shape, same trees in the same places. Only the looks are new.

const GRASS_CELL: float = 10.0
const GRASS_FAR: float = 55.0
const GROUND: String = "res://assets/ground/"

## Bare ground: x and z position, then half the width and depth.
var bare: Array[Rect2] = []
var dusk: float = 0.0

var _patches: FastNoiseLite = FastNoiseLite.new()
var _sky: ShaderMaterial = ShaderMaterial.new()
var _air: Environment = Environment.new()
var _sun: DirectionalLight3D = DirectionalLight3D.new()


func build(tuning: Tuning) -> void:
	_patches.seed = tuning.world_seed + 1
	_patches.frequency = 0.03
	super(tuning)
	_make_grass()


## How grassy a spot is, from 0 to 1. The ground and the grass both use this.
func grassy_at(x: float, z: float) -> float:
	var result := smoothstep(-0.25, 0.30, _patches.get_noise_2d(x, z) + 0.05)
	for area: Rect2 in bare:
		var gap := maxf(absf(x - area.position.x) - area.size.x, absf(z - area.position.y) - area.size.y)
		result *= smoothstep(-0.5, 4.0, gap)
	return result


func _make_ground() -> void:
	var points: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var colors: PackedColorArray = []
	var order: PackedInt32Array = []
	for iz: int in _points:
		for ix: int in _points:
			var at := _grid_point(ix, iz)
			points.append(at)
			var slope_x := height_at(at.x + CELL, at.z) - height_at(at.x - CELL, at.z)
			var slope_z := height_at(at.x, at.z + CELL) - height_at(at.x, at.z - CELL)
			normals.append(Vector3(-slope_x, CELL * 2.0, -slope_z).normalized())
			colors.append(Color(grassy_at(at.x, at.z), 0, 0))
	for iz: int in _points - 1:
		for ix: int in _points - 1:
			var a := iz * _points + ix
			order.append_array([a, a + 1, a + _points, a + 1, a + _points + 1, a + _points])
	var parts := []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = points
	parts[Mesh.ARRAY_NORMAL] = normals
	parts[Mesh.ARRAY_COLOR] = colors
	parts[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	var look := ShaderMaterial.new()
	look.shader = preload("res://ground.gdshader")
	for layer: Array in [["soil", "red_laterite_soil_stones"], ["grass", "rocky_terrain_02"], ["rock", "rock_face_03"]]:
		for kind: String in ["color", "normal", "arm"]:
			look.set_shader_parameter("%s_%s" % [layer[0], kind], load("%s%s_%s.jpg" % [GROUND, layer[1], kind]))
	var blotches := NoiseTexture2D.new()
	blotches.width = 256
	blotches.height = 256
	blotches.seamless = true
	blotches.generate_mipmaps = true
	blotches.noise = FastNoiseLite.new()
	(blotches.noise as FastNoiseLite).frequency = 0.02
	look.set_shader_parameter(&"blotches", blotches)
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = mesh
	ground.material_override = look
	add_child(ground)
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	_solid_body("GroundBody", LAYER_GROUND).add_child(shape)


## The landing pod isn't part of this test.
func _make_pod() -> void:
	pass


func _make_grass() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 3
	var tuft := StylePieces.blades(9, 0.40, 0.024, 0.28, 3, Color(0.035, 0.07, 0.02), Color(0.15, 0.27, 0.065), 1)
	var look := _plant_look(0.10)
	var cells := int(half_size * 2.0 / GRASS_CELL)
	for iz: int in cells:
		for ix: int in cells:
			var corner := Vector2(ix, iz) * GRASS_CELL - Vector2.ONE * half_size
			var places: Array[Transform3D] = []
			var tints: Array[Color] = []
			for i: int in 1100:
				var x := corner.x + random.randf() * GRASS_CELL
				var z := corner.y + random.randf() * GRASS_CELL
				if grassy_at(x, z) < random.randf_range(0.35, 0.95):
					continue
				var size := random.randf_range(0.6, 1.35)
				places.append(Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3(size, size * random.randf_range(0.7, 1.2), size)), on_ground(x, z) - Vector3(0, 0.03, 0)))
				var purple := smoothstep(0.15, 0.45, _patches.get_noise_2d(x * 2.3 + 90.0, z * 2.3)) * random.randf_range(0.5, 1.0)
				tints.append(Color.WHITE.lerp(Color(1.7, 0.45, 2.8), purple) * random.randf_range(0.8, 1.15))
			if places.is_empty():
				continue
			var many := super._scatter("Grass", tuft, places, tints, look)
			var node := get_child(-1) as MultiMeshInstance3D
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = GRASS_FAR
			node.visibility_range_end_margin = 8.0
			node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			_plants[many] = PackedVector2Array(places.map(func(place: Transform3D) -> Vector2: return Vector2(place.origin.x, place.origin.z)))


## The game asks for its simple shapes by name here. Each one is swapped for a detailed one in the same place.
func _scatter(label: String, mesh: Mesh, places: Array[Transform3D], tints: Array[Color], look: Material) -> MultiMesh:
	var asked := look as ShaderMaterial
	match label:
		"TreeTrunks":
			asked.shader = preload("res://bark.gdshader")
			for kind: String in ["color", "normal", "arm"]:
				asked.set_shader_parameter("%s_map" % kind, load("%spine_bark_%s.jpg" % [GROUND, kind]))
			return super(label, StylePieces.trunk(), places, tints, asked)
		"Treetops":
			asked.shader = preload("res://plant.gdshader")
			asked.set_shader_parameter(&"picture", preload("res://assets/leaves.png"))
			asked.set_shader_parameter(&"cutout", 0.4)
			asked.set_shader_parameter(&"sway", 0.06)
			var softer: Array[Color] = []
			for tint: Color in tints:
				softer.append(Color(1.0, 1.05, 0.95).lerp(Color(1.9, 0.42, 4.2), 1.0 - clampf((tint.g - 0.55) / 0.45, 0.0, 1.0)))
			return super(label, StylePieces.canopy(), places, softer, asked)
		"Ferns":
			return super(label, StylePieces.blades(20, 0.95, 0.10, 0.95, 5, Color(0.03, 0.08, 0.035), Color(0.12, 0.30, 0.10), 4), places, tints, _plant_look(0.05))
		"Mushrooms":
			return super(label, _mushroom(), places, tints, MeshKit.material())
		"Rocks":
			_make_rocks(places)
			return super(label, ArrayMesh.new(), places, tints, look)
	return super(label, mesh, places, tints, look)


func _mushroom() -> ArrayMesh:
	var stem := Color(0.62, 0.55, 0.66)
	var cap := Color(0.62, 0.25, 0.80)
	var kit := MeshKit.new()
	for each: Array in [[Vector3.ZERO, 1.0], [Vector3(0.36, 0, 0.16), 0.55], [Vector3(-0.22, 0, 0.30), 0.38]]:
		var at: Vector3 = each[0]
		var s: float = each[1]
		kit.turned(at, [Vector2(0.13 * s, -0.1), Vector2(0.075 * s, 0.25 * s), Vector2(0.06 * s, 0.86 * s)], stem)
		kit.turned(at + Vector3(0, 0.84 * s, 0), [Vector2(0.05 * s, 0.0), Vector2(0.36 * s, -0.04 * s)], Color(0.95, 0.55, 1.0), 0.55)
		var dome: Array[Vector2] = [Vector2(0.36 * s, -0.04 * s)]
		for step: int in 8:
			var bend := step * PI / 14.0
			dome.append(Vector2(0.40 * cos(bend), 0.01 + 0.26 * sin(bend)) * s)
		kit.turned(at + Vector3(0, 0.84 * s, 0), dome, cap, 0.06, Basis.IDENTITY, 16)
	return kit.finish()


func _make_rocks(places: Array[Transform3D]) -> void:
	var kinds := rocks_from("res://assets/rock_moss_set_01/rock_moss_set_01.gltf")
	for i: int in places.size():
		if grassy_at(places[i].origin.x, places[i].origin.z) <= 0.0 and not bare.is_empty():
			continue
		var rock := kinds[i % kinds.size()].duplicate() as MeshInstance3D
		var bounds := rock.mesh.get_aabb()
		var size := places[i].basis.get_scale().x * 1.7 / bounds.get_longest_axis_size()
		rock.transform = Transform3D(places[i].basis.orthonormalized().scaled(Vector3.ONE * size), places[i].origin)
		rock.translate_object_local(-Vector3(bounds.get_center().x, bounds.position.y + bounds.size.y * 0.15, bounds.get_center().z))
		add_child(rock)
	for kind: MeshInstance3D in kinds:
		kind.free()


## Every separate rock in a downloaded file.
static func rocks_from(path: String) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	var scene := (load(path) as PackedScene).instantiate()
	for each: Node in scene.find_children("*", "MeshInstance3D", true, false):
		var rock := MeshInstance3D.new()
		rock.mesh = (each as MeshInstance3D).mesh
		result.append(rock)
	scene.free()
	return result


func _plant_look(sway: float) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = preload("res://plant.gdshader")
	result.set_shader_parameter(&"sway", sway)
	return result


func _make_sky() -> void:
	_sky.shader = preload("res://sky.gdshader")
	_sky.set_shader_parameter(&"clouds", preload("res://assets/sky.jpg"))
	var sky := Sky.new()
	sky.sky_material = _sky
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	_air.background_mode = Environment.BG_SKY
	_air.sky = sky
	_air.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_air.tonemap_mode = Environment.TONE_MAPPER_AGX
	_air.ssao_enabled = true
	_air.ssao_radius = 1.2
	_air.ssao_intensity = 2.5
	_air.fog_enabled = true
	_air.fog_density = 0.0024
	_air.fog_aerial_perspective = 0.55
	_air.fog_sky_affect = 0.0
	_air.glow_enabled = true
	_air.glow_intensity = 0.55
	_air.glow_bloom = 0.03
	_air.adjustment_enabled = true
	_air.adjustment_contrast = 1.16
	_air.adjustment_saturation = 1.18
	var environment := WorldEnvironment.new()
	environment.environment = _air
	add_child(environment)
	_sun.name = "Sun"
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 140.0
	_sun.directional_shadow_blend_splits = true
	_sun.light_angular_distance = 0.5
	add_child(_sun)
	set_dusk(0.0)


## 0 is afternoon, 1 is dusk.
func set_dusk(amount: float) -> void:
	dusk = amount
	_sky.set_shader_parameter(&"dusk", amount)
	_sun.rotation_degrees = Vector3(lerpf(-40.0, -9.0, amount), 38, 0)
	_sun.light_color = Color(1.0, 0.90, 0.78).lerp(Color(1.0, 0.45, 0.25), amount)
	_sun.light_energy = lerpf(2.6, 0.75, amount)
	_air.ambient_light_energy = lerpf(0.8, 0.85, amount)
	_air.fog_light_color = Color(0.60, 0.46, 0.60).lerp(Color(0.30, 0.13, 0.17), amount)
	_air.tonemap_exposure = lerpf(1.0, 1.15, amount)
