class_name VerathPatch
extends Node3D
## One small piece of Verath: ground, plants, light and the pod you landed in.

const LAYER_GROUND: int = 1
const LAYER_SOLID: int = 2
const LAYER_PLAYER: int = 4
const LAYER_RAIDER: int = 8
const CELL: float = 2.0
const CLEARING: float = 24.0
const POD_AT: Vector2 = Vector2(-9.0, -2.0)

const GREEN_DARK := Color(0.07, 0.24, 0.16)
const GREEN := Color(0.14, 0.38, 0.15)
const GREEN_BRIGHT := Color(0.36, 0.68, 0.28)
const PURPLE_DARK := Color(0.27, 0.12, 0.36)
const PURPLE := Color(0.45, 0.22, 0.60)
const PURPLE_BRIGHT := Color(0.80, 0.42, 0.95)

var half_size: float
## Things to steer around: x and z position, then radius.
var obstacles: Array[Vector3] = []

var _tuning: Tuning
var _heights: PackedFloat32Array = []
var _points: int
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _treetops: ShaderMaterial
var _trunks: ShaderMaterial
## Small plants and where each one stands, so buildings can clear them.
var _plants: Dictionary[MultiMesh, PackedVector2Array] = {}


func build(tuning: Tuning) -> void:
	_tuning = tuning
	half_size = tuning.patch_size * 0.5
	_random.seed = tuning.world_seed
	_make_heights()
	_make_ground()
	_make_walls()
	_make_pod()
	_make_trees()
	_make_small_plants()
	_make_sky()


## Ground height at a spot, matching the two triangles in each ground square.
func height_at(x: float, z: float) -> float:
	var gx := clampf((x + half_size) / CELL, 0.0, _points - 1.001)
	var gz := clampf((z + half_size) / CELL, 0.0, _points - 1.001)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - ix
	var fz := gz - iz
	var a := _heights[iz * _points + ix]
	var b := _heights[iz * _points + ix + 1]
	var c := _heights[(iz + 1) * _points + ix]
	var d := _heights[(iz + 1) * _points + ix + 1]
	if fx + fz <= 1.0:
		return a + (b - a) * fx + (c - a) * fz
	return d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)


func on_ground(x: float, z: float) -> Vector3:
	return Vector3(x, height_at(x, z), z)


## Keeps a spot inside the part of the patch you can walk on.
func keep_inside(spot: Vector3, margin: float = 16.0) -> Vector3:
	var limit := half_size - margin
	return on_ground(clampf(spot.x, -limit, limit), clampf(spot.z, -limit, limit))


## Nearest spot to the one asked for that isn't inside a tree or rock.
func clear_spot(spot: Vector3, clearance: float) -> Vector3:
	var result := spot
	for attempt: int in 6:
		var moved := false
		for thing: Vector3 in obstacles:
			var away := Vector2(result.x - thing.x, result.z - thing.y)
			var needed := thing.z + clearance
			if away.length() < needed:
				var direction := away.normalized() if away.length() > 0.01 else Vector2.RIGHT
				result.x = thing.x + direction.x * (needed + 0.05)
				result.z = thing.y + direction.y * (needed + 0.05)
				moved = true
		if not moved:
			break
	return keep_inside(result)


## Bends a path sideways around whatever is in the way. Takes and returns flat directions.
## Pass `things` to steer around only some of what is out there.
func steer(from: Vector3, direction: Vector3, distance: float, radius: float, things: Array[Vector3] = obstacles) -> Vector3:
	var result := Vector2(direction.x, direction.z)
	var forward := result
	for thing: Vector3 in things:
		var offset := Vector2(thing.x - from.x, thing.y - from.z)
		var gap := thing.z + radius + 0.4
		var along := offset.dot(forward)
		if along < 0.0 or along > minf(6.0, distance) + gap:
			continue
		var across := offset.dot(forward.orthogonal())
		if absf(across) >= gap:
			continue
		var side := -1.0 if across > 0.0 else 1.0
		var closeness := 1.0 - clampf((offset.length() - gap) / 6.0, 0.0, 1.0)
		result += forward.orthogonal() * side * closeness * 1.8
	result = result.normalized()
	return Vector3(result.x, 0, result.y)


## The most open places far from the start, the best one first. The same on every visit.
## Trees may stand inside the reach given, but never in its middle.
func open_spots(reach: float) -> Array[Vector3]:
	var crowding: Dictionary[Vector3, float] = {}
	for ring: float in [74.0, 78.0, 82.0]:
		for i: int in 72:
			var way := Vector2.from_angle(i * TAU / 72.0) * ring
			var spot := on_ground(way.x, way.y)
			var score := 0.0
			for thing: Vector3 in obstacles:
				var gap := Vector2(thing.x - spot.x, thing.y - spot.z).length()
				if gap < thing.z + reach * 0.35:
					score = INF
				elif gap < reach + 2.0:
					score += 1.0
			for side: int in 8:
				var rim := Vector2.from_angle(side * TAU / 8.0) * reach
				score += absf(height_at(spot.x + rim.x, spot.z + rim.y) - spot.y) * 0.5
			if is_finite(score):
				crowding[spot] = score
	var result: Array[Vector3] = crowding.keys()
	result.sort_custom(func(a: Vector3, b: Vector3) -> bool: return crowding[a] < crowding[b])
	return result


## Removes ferns, mushrooms and loose rocks around a spot so they don't poke through a building.
func clear_plants(spot: Vector3, reach: float) -> void:
	for many: MultiMesh in _plants:
		var stands := _plants[many]
		for i: int in stands.size():
			if absf(stands[i].x - spot.x) < reach and absf(stands[i].y - spot.z) < reach:
				many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), spot))


func set_treetop_fade(amount: float) -> void:
	_treetops.set_shader_parameter(&"fade", amount)
	_trunks.set_shader_parameter(&"fade", amount * 0.6)


func _make_heights() -> void:
	_points = int(_tuning.patch_size / CELL) + 1
	_heights.resize(_points * _points)
	var hills := FastNoiseLite.new()
	hills.seed = _tuning.world_seed
	hills.frequency = 0.014
	hills.fractal_octaves = 3
	for iz: int in _points:
		for ix: int in _points:
			var x := ix * CELL - half_size
			var z := iz * CELL - half_size
			var rolling := hills.get_noise_2d(x, z) * 9.0
			var wild := smoothstep(CLEARING * 0.8, CLEARING * 2.2, Vector2(x, z).length())
			var edge := smoothstep(0.80, 1.0, maxf(absf(x), absf(z)) / half_size)
			_heights[iz * _points + ix] = rolling * wild + edge * 24.0


func _make_ground() -> void:
	var patches := FastNoiseLite.new()
	patches.seed = _tuning.world_seed + 1
	patches.frequency = 0.03
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_smooth_group(-1)
	for iz: int in _points - 1:
		for ix: int in _points - 1:
			var a := _grid_point(ix, iz)
			var b := _grid_point(ix + 1, iz)
			var c := _grid_point(ix, iz + 1)
			var d := _grid_point(ix + 1, iz + 1)
			for triangle: Array in [[a, b, c], [b, d, c]]:
				var middle: Vector3 = (triangle[0] + triangle[1] + triangle[2]) / 3.0
				var mix := smoothstep(-0.15, 0.35, patches.get_noise_2d(middle.x, middle.z))
				var color := GREEN.lerp(PURPLE_DARK, mix).lerp(GREEN_DARK, _random.randf() * 0.35)
				if Vector2(middle.x, middle.z).length() < CLEARING:
					color = color.lerp(GREEN_BRIGHT, 0.18)
				builder.set_color(color)
				for corner: Vector3 in triangle:
					builder.add_vertex(corner)
	builder.generate_normals()
	var mesh := builder.commit()
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.vertex_color_is_srgb = true
	look.roughness = 0.95
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = mesh
	ground.material_override = look
	add_child(ground)
	var body := _solid_body("GroundBody", LAYER_GROUND)
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)


func _grid_point(ix: int, iz: int) -> Vector3:
	return Vector3(ix * CELL - half_size, _heights[iz * _points + ix], iz * CELL - half_size)


func _solid_body(label: String, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = layer
	body.collision_mask = 0
	add_child(body)
	return body


func _make_walls() -> void:
	var body := _solid_body("Edge", LAYER_SOLID)
	for side: int in 4:
		var plane := WorldBoundaryShape3D.new()
		var inward := Vector3.FORWARD.rotated(Vector3.UP, side * PI * 0.5)
		plane.plane = Plane(inward, -(half_size - 12.0))
		var shape := CollisionShape3D.new()
		shape.shape = plane
		body.add_child(shape)


func _make_pod() -> void:
	var hull := Color(0.62, 0.60, 0.66)
	var kit := MeshKit.new()
	kit.ball(Vector3(0, 1.3, 0), Vector3(3.6, 3.4, 4.6), hull, 0.0, 12)
	kit.ball(Vector3(0, 1.7, 1.55), Vector3(1.9, 1.4, 1.7), Color(0.35, 0.95, 0.75), 0.7, 10)
	kit.box(Vector3(0, 1.3, -0.4), Vector3(3.9, 0.35, 1.2), Color(0.85, 0.45, 0.20))
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 2.0, 0.8, -1.4), Vector3(1.2, 0.18, 1.6), hull.darkened(0.35), 0.0, Basis(Vector3.BACK, side * -0.5))
	var pod := MeshKit.instance(kit.finish())
	pod.name = "LandingPod"
	pod.position = on_ground(POD_AT.x, POD_AT.y) - Vector3(0, 0.35, 0)
	pod.rotation = Vector3(0.12, 0.7, 0.1)
	add_child(pod)
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 2.0
	shape.shape = ball
	shape.position = pod.position + Vector3(0, 1.2, 0)
	_solid_body("PodBody", LAYER_SOLID).add_child(shape)
	obstacles.append(Vector3(POD_AT.x, POD_AT.y, 2.4))


func _make_trees() -> void:
	var trunk := MeshKit.new()
	var bark := Color(0.24, 0.15, 0.26)
	trunk.post(Vector3(0, 2.8, 0), 0.55, 0.28, 6.4, bark)
	for i: int in 4:
		var angle := i * TAU / 4.0 + 0.4
		trunk.post(Vector3(cos(angle) * 0.55, 0.25, sin(angle) * 0.55), 0.22, 0.08, 1.3, bark.darkened(0.2), 0.0, Basis(Vector3(sin(angle), 0, -cos(angle)), -0.7))
	var tops := MeshKit.new()
	tops.ball(Vector3(0, 6.6, 0), Vector3(5.4, 2.5, 5.4), GREEN)
	tops.ball(Vector3(1.6, 5.5, 0.8), Vector3(3.4, 1.6, 3.4), GREEN_DARK.lightened(0.05))
	tops.ball(Vector3(-1.5, 5.7, -0.9), Vector3(3.2, 1.6, 3.2), GREEN.lerp(PURPLE, 0.35))
	tops.ball(Vector3(0.3, 7.8, -0.2), Vector3(3.0, 1.9, 3.0), GREEN_BRIGHT.darkened(0.15))
	var places: Array[Transform3D] = []
	var tints: Array[Color] = []
	var plain: Array[Color] = []
	var body := _solid_body("Trunks", LAYER_SOLID)
	var tries := 0
	while places.size() < _tuning.tree_count and tries < _tuning.tree_count * 30:
		tries += 1
		var spot := _random_spot(CLEARING + 3.0, 10.0)
		if not _has_room(spot, 4.2):
			continue
		var size := _random.randf_range(0.8, 1.45)
		var turn := Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3(size, size * _random.randf_range(0.9, 1.25), size))
		places.append(Transform3D(turn, on_ground(spot.x, spot.y) - Vector3(0, 0.2, 0)))
		tints.append(Color.WHITE.lerp(Color(2.6, 0.55, 2.6), _random.randf_range(0.5, 1.0) if _random.randf() < 0.35 else 0.0))
		plain.append(Color.WHITE)
		obstacles.append(Vector3(spot.x, spot.y, 0.6 * size))
		var post := CylinderShape3D.new()
		post.radius = 0.5 * size
		post.height = 7.0
		var shape := CollisionShape3D.new()
		shape.shape = post
		shape.position = on_ground(spot.x, spot.y) + Vector3(0, 3.0, 0)
		body.add_child(shape)
	_trunks = MeshKit.material()
	_scatter("TreeTrunks", trunk.finish(), places, plain, _trunks)
	_treetops = MeshKit.material(0.012)
	_scatter("Treetops", tops.finish(), places, tints, _treetops)


func _make_small_plants() -> void:
	var fern := MeshKit.new()
	for i: int in 6:
		var angle := i * TAU / 6.0
		var leaf := PrismMesh.new()
		leaf.size = Vector3(0.28, 1.0, 0.03)
		var turn := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, 0.75)
		fern.add(leaf, Transform3D(turn, turn * Vector3(0, 0.5, 0)), GREEN_BRIGHT if i % 2 == 0 else GREEN)
	_scatter_random("Ferns", fern.finish(), _tuning.fern_count, 5.0, 0.6, 1.7, 0.10)

	var mushroom := MeshKit.new()
	mushroom.post(Vector3(0, 0.4, 0), 0.09, 0.06, 0.9, Color(0.75, 0.68, 0.85))
	mushroom.ball(Vector3(0, 0.88, 0), Vector3(0.8, 0.42, 0.8), PURPLE_BRIGHT, 0.55)
	mushroom.post(Vector3(0.35, 0.2, 0.15), 0.06, 0.04, 0.5, Color(0.75, 0.68, 0.85))
	mushroom.ball(Vector3(0.35, 0.47, 0.15), Vector3(0.45, 0.25, 0.45), PURPLE_BRIGHT, 0.55)
	_scatter_random("Mushrooms", mushroom.finish(), _tuning.mushroom_count, 12.0, 0.7, 2.1, 0.0)

	var rock := MeshKit.new()
	rock.ball(Vector3(0, 0.2, 0), Vector3(1.6, 1.0, 1.2), Color(0.30, 0.28, 0.36), 0.0, 6)
	rock.ball(Vector3(0.6, 0.1, 0.3), Vector3(0.9, 0.7, 0.9), Color(0.25, 0.24, 0.31), 0.0, 5)
	_scatter_random("Rocks", rock.finish(), _tuning.rock_count, 14.0, 0.5, 1.1, 0.0)


func _random_spot(inner: float, margin: float) -> Vector2:
	var limit := half_size - margin
	while true:
		var spot := Vector2(_random.randf_range(-limit, limit), _random.randf_range(-limit, limit))
		if spot.length() >= inner:
			return spot
	return Vector2.ZERO


func _has_room(spot: Vector2, gap: float) -> bool:
	for thing: Vector3 in obstacles:
		if spot.distance_squared_to(Vector2(thing.x, thing.y)) < gap * gap:
			return false
	return true


func _scatter_random(label: String, mesh: Mesh, count: int, inner: float, small: float, big: float, sway: float) -> void:
	var places: Array[Transform3D] = []
	var tints: Array[Color] = []
	for i: int in count:
		var spot := _random_spot(inner, 4.0)
		var size := _random.randf_range(small, big)
		places.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3.ONE * size), on_ground(spot.x, spot.y) - Vector3(0, 0.05, 0)))
		tints.append(Color.WHITE.lerp(Color(1.15, 0.7, 1.3), _random.randf() * 0.7))
	var stands: PackedVector2Array = []
	for place: Transform3D in places:
		stands.append(Vector2(place.origin.x, place.origin.z))
	_plants[_scatter(label, mesh, places, tints, MeshKit.material(sway))] = stands


func _scatter(label: String, mesh: Mesh, places: Array[Transform3D], tints: Array[Color], look: Material) -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = mesh
	many.instance_count = places.size()
	for i: int in places.size():
		many.set_instance_transform(i, places[i])
		many.set_instance_color(i, tints[i])
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = many
	node.material_override = look
	add_child(node)
	return many


func _make_sky() -> void:
	var sky_look := ProceduralSkyMaterial.new()
	sky_look.sky_top_color = Color(0.16, 0.10, 0.34)
	sky_look.sky_horizon_color = Color(0.72, 0.50, 0.68)
	sky_look.ground_horizon_color = Color(0.55, 0.40, 0.55)
	sky_look.ground_bottom_color = Color(0.10, 0.14, 0.16)
	sky_look.sun_angle_max = 8.0
	var sky := Sky.new()
	sky.sky_material = sky_look
	var air := Environment.new()
	air.background_mode = Environment.BG_SKY
	air.sky = sky
	air.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	air.ambient_light_energy = 0.55
	air.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	air.fog_enabled = true
	air.fog_light_color = Color(0.42, 0.40, 0.55)
	air.fog_density = 0.0045
	air.fog_sky_affect = 0.25
	air.glow_enabled = true
	air.glow_intensity = 0.5
	var environment := WorldEnvironment.new()
	environment.environment = air
	add_child(environment)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_color = Color(1.0, 0.92, 0.80)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)
