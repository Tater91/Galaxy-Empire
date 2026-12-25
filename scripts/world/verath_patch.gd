class_name VerathPatch
extends Node3D
## Verath: the ground, the plants, the light and the pod you landed in.
##
## The planet is a flat map that wraps onto a globe (see Loop). It is cut into tiles, and each
## tile is kept at whichever copy of itself is closest to the camera, so walking east or west
## the ground never ends. Anything in the group LOOPS is moved along the same way. At the poles
## the ground carries on as bare ice, and whoever walks over one is turned to the other side.

const LAYER_GROUND: int = 1
const LAYER_SOLID: int = 2
const LAYER_PLAYER: int = 4
const LAYER_RAIDER: int = 8
## In this group, a thing always stands at the copy of its place closest to the camera. If it
## has a method called `looped`, that is told how far it was moved.
const LOOPS: StringName = &"loops"
## Whatever moves and is this close to you goes over the pole when you do. Farther off, or
## with you elsewhere, things go over by themselves.
const CROSS_WITHIN: float = 200.0
const ICE := Color(0.70, 0.70, 0.80)
const STORM := Color(0.76, 0.66, 0.78)
## Bare ice past each pole, for the ground you see ahead while walking up to one.
const PAST_POLE: float = 280.0
const PAST_POLE_WIDE: float = 1600.0
const CELL: float = 2.0
## Ground squares along one side of a tile. One lap has to be a whole number of tiles.
const TILE_CELLS: int = 40
const TILE: float = CELL * TILE_CELLS
## How far past the halfway point something gets before it is moved to the other side, so
## standing right there doesn't move it back and forth.
const LOOP_SLACK: float = 20.0
## Where the map meets itself east and west, two copies of the hills are blended into one over this many meters.
const BLEND: float = 160.0
## Home's ground is the same in every game out to here.
const OLD_LAND: float = 108.0
## How high the ridges along the borders are, how far they reach to each side, and how high
## the flat-topped rises are.
const RIDGE: float = 12.0
const RIDGE_WIDE: float = 32.0
const RISE: float = 6.0
## Meters up for each meter along, both east and north. A little less than you can walk up.
const STEEPEST: float = 0.75
## Tiles get something solid to stand on and bump into once the camera is this close.
const SOLID_WITHIN: float = 230.0
## Far ground is drawn up to this much lower than it is. See horizon.gdshaderinc.
const SINKS: float = 70.0
## Ferns, mushrooms and loose rocks.
const SMALL_SEEN_WITHIN: float = 190.0
const SOLID_AT_ONCE: float = 80.0
const CLEARING: float = 24.0
const POD_AT: Vector2 = Vector2(-9.0, -2.0)

const GREEN_DARK := Color(0.07, 0.24, 0.16)
const GREEN := Color(0.14, 0.38, 0.15)
const GREEN_BRIGHT := Color(0.36, 0.68, 0.28)
const PURPLE_DARK := Color(0.27, 0.12, 0.36)
const PURPLE := Color(0.45, 0.22, 0.60)
const PURPLE_BRIGHT := Color(0.80, 0.42, 0.95)

var half_size: float
## Things to steer around.
var obstacles: Obstacles = Obstacles.new()
## Where everything was last gathered around.
var center: Vector3 = Vector3.ZERO

var _tuning: Tuning
var _heights: PackedFloat32Array = []
## How purple the ground is at each point.
var _violet: PackedFloat32Array = []
## Ground points around the planet, and squares from pole to pole.
var _points: int
var _rows: int
var _past_poles: Array[Node3D] = []
var _air: Environment
var _sun: DirectionalLight3D
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _ground_look: ShaderMaterial
var _treetops: ShaderMaterial
var _trunks: ShaderMaterial
var _tiles: Dictionary[Vector2i, Tile] = {}


## One square piece of the ground and what grows on it.
class Tile:
	extends Node3D
	var trees: Array[Transform3D] = []
	var tints: Array[Color] = []
	## Small plants and where each one stands, so buildings can clear them.
	var plants: Dictionary[MultiMesh, PackedVector2Array] = {}
	var solid: bool = false


## `land` is the number this game's zones are laid out from.
func build(tuning: Tuning, land: int) -> void:
	_tuning = tuning
	Loop.size = tuning.planet_size
	Loop.pole = tuning.planet_pole
	Loop.ice = tuning.planet_ice
	half_size = tuning.planet_size * 0.5
	RenderingServer.global_shader_parameter_set(&"planet_pole", Vector2(Loop.pole, Loop.ice))
	Zones.lay_out(land)
	_random.seed = tuning.world_seed
	_make_heights(land)
	_make_tiles()
	_make_past_poles()
	_make_pod()
	_make_trees(land)
	_make_small_plants()
	_make_sky()
	gather(Vector3.ZERO)


## Moves the ground, and everything in the group LOOPS, to the copies closest to a place.
func gather(around: Vector3) -> void:
	center = around
	for tile: Tile in _tiles.values():
		var shift := _shift_for(tile.position + Vector3(TILE, 0, TILE) * 0.5)
		if shift != Vector3.ZERO:
			tile.position += shift
	for ground: Node3D in _past_poles:
		ground.position.x = roundf(around.x / TILE) * TILE
	_gather_things()
	for x: float in [-SOLID_AT_ONCE, 0.0, SOLID_AT_ONCE]:
		for z: float in [-SOLID_AT_ONCE, 0.0, SOLID_AT_ONCE]:
			_make_solid(_tile_at(Vector2(around.x + x, around.z + z)))


func _gather_things() -> void:
	for node: Node in get_tree().get_nodes_in_group(LOOPS):
		var thing := node as Node3D
		if absf(thing.position.z) > Loop.pole and thing.has_method(&"turned") and Vector2(thing.position.x - center.x, thing.position.z - center.z).length() > CROSS_WITHIN:
			_turn(thing, thing.position.x, signf(thing.position.z))
		var shift := _shift_for(thing.position)
		if shift == Vector3.ZERO:
			continue
		thing.position += shift
		# Or it would be drawn sliding across the whole planet for a moment.
		thing.reset_physics_interpolation()
		if thing.has_method(&"looped"):
			thing.call(&"looped", shift)


func _shift_for(spot: Vector3) -> Vector3:
	var limit := half_size + LOOP_SLACK
	var away := spot - center
	return Vector3.ZERO if absf(away.x) <= limit else Vector3(-roundf(away.x / Loop.size) * Loop.size, 0, 0)


## Takes you over the pole if you just walked past it, with everything that moves near you.
## Returns whether it did. All of it makes one half turn together, so nothing looks different.
func cross_pole(player: Player, view: ViewSwitch) -> bool:
	if absf(player.position.z) <= Loop.pole:
		return false
	var at_x := player.position.x
	var side := signf(player.position.z)
	var from := player.position
	for node: Node in get_tree().get_nodes_in_group(LOOPS):
		var thing := node as Node3D
		if thing == player or thing.has_method(&"turned") and Vector2(thing.position.x - from.x, thing.position.z - from.z).length() < CROSS_WITHIN:
			_turn(thing, at_x, side)
	view.cross_pole(at_x, side)
	gather(view.camera.global_position)
	return true


## A half turn around the spot on the pole where someone crosses it.
func _turn(thing: Node3D, at_x: float, side: float) -> void:
	var spot := Loop.over_pole(Vector2(thing.position.x, thing.position.z), at_x, side)
	thing.position = Vector3(spot.x, thing.position.y, spot.y)
	thing.rotation.y = wrapf(thing.rotation.y + PI, -PI, PI)
	thing.call(&"turned")
	thing.reset_physics_interpolation()


## Fits the air to where the camera is: in the storm at a pole there is no sun and no sky.
func weather(camera_z: float) -> void:
	var storm := smoothstep(0.05, 0.8, Loop.cold(camera_z))
	_sun.light_energy = lerpf(1.35, 0.0, storm)
	_air.fog_light_color = Color(0.42, 0.40, 0.55).lerp(STORM, storm)
	_air.fog_density = lerpf(0.0045, 0.05, storm)
	_air.fog_sky_affect = lerpf(0.25, 1.0, storm)
	_air.ambient_light_energy = lerpf(0.55, 0.8, storm)


## Things that move by themselves can cross the halfway point too. Also gets one more tile
## ready to stand on, well before anyone gets there.
func _physics_process(_delta: float) -> void:
	_gather_things()
	var nearest: Tile = null
	var closest := SOLID_WITHIN
	for tile: Tile in _tiles.values():
		if tile.solid:
			continue
		var away := Vector2(tile.position.x + TILE * 0.5 - center.x, tile.position.z + TILE * 0.5 - center.z).length()
		if away < closest:
			closest = away
			nearest = tile
	if nearest != null:
		_make_solid(nearest)


## Ground height at a spot, matching the two triangles in each ground square.
func height_at(x: float, z: float) -> float:
	if absf(z) >= Loop.pole:
		return 0.0
	var gx := fposmod((x + half_size) / CELL, _points)
	var gz := (z + Loop.pole) / CELL
	var ix := int(gx)
	var iz := mini(int(gz), _rows - 1)
	var fx := gx - ix
	var fz := gz - iz
	# A hair under a whole lap can round up to one.
	ix %= _points
	var right := (ix + 1) % _points
	var below := (iz + 1) * _points
	var b := _heights[iz * _points + right]
	var c := _heights[below + ix]
	if fx + fz <= 1.0:
		var a := _heights[iz * _points + ix]
		return a + (b - a) * fx + (c - a) * fz
	var d := _heights[below + right]
	return d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)


func on_ground(x: float, z: float) -> Vector3:
	return Vector3(x, height_at(x, z), z)


## Nearest spot to the one asked for that isn't inside a tree or rock.
func clear_spot(spot: Vector3, clearance: float) -> Vector3:
	var result := spot
	for attempt: int in 6:
		var moved := false
		for thing: Vector3 in obstacles.around(Vector2(result.x, result.z), clearance + 0.1):
			var away := Vector2(result.x - thing.x, result.z - thing.y)
			var needed := thing.z + clearance
			if away.length() < needed:
				var direction := away.normalized() if away.length() > 0.01 else Vector2.RIGHT
				result.x = thing.x + direction.x * (needed + 0.05)
				result.z = thing.y + direction.y * (needed + 0.05)
				moved = true
		if not moved:
			break
	return on_ground(result.x, result.z)


## Bends a path sideways around whatever is in the way. Takes and returns flat directions.
## Pass `kinds` to steer around only some of what is out there.
func steer(from: Vector3, direction: Vector3, distance: float, radius: float, kinds: Array[Obstacles.Kind] = Obstacles.EVERYTHING) -> Vector3:
	var result := Vector2(direction.x, direction.z)
	var forward := result
	for thing: Vector3 in obstacles.around(Vector2(from.x, from.z), minf(6.0, distance) + radius + 0.4 + Obstacles.WIDEST, kinds):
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


## Good places for a Remnant outpost: the one near home, or the one far off in its own zone.
func post_spots(far: bool) -> Array[Vector3]:
	if far:
		var rise := Zones.rises[Zones.REMNANT]
		return [on_ground(rise.x, rise.y)]
	return open_spots(RemnantPost.REACH)


## The most open places in rings around home, the best one first. The same on every visit.
## Trees may stand inside the reach given, but never in its middle.
func open_spots(reach: float) -> Array[Vector3]:
	var crowding: Dictionary[Vector3, float] = {}
	for ring: float in [74.0, 78.0, 82.0]:
		for i: int in 72:
			var way := Vector2.from_angle(i * TAU / 72.0) * ring
			var spot := on_ground(way.x, way.y)
			var score := 0.0
			for thing: Vector3 in obstacles.around(Vector2(way.x, way.y), reach + 2.0):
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
	var tiles: Dictionary[Tile, bool] = {}
	for x: float in [-reach, reach]:
		for z: float in [-reach, reach]:
			tiles[_tile_at(Vector2(spot.x + x, spot.z + z))] = true
	for tile: Tile in tiles:
		for many: MultiMesh in tile.plants:
			var stands := tile.plants[many]
			for i: int in stands.size():
				var away := Loop.apart(stands[i], Vector2(spot.x, spot.z)).abs()
				if away.x < reach and away.y < reach:
					many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))


## The ground color at a place, for the maps.
func color_at(x: float, z: float) -> Color:
	var ix := posmod(roundi((x + half_size) / CELL), _points)
	var iz := clampi(roundi((z + Loop.pole) / CELL), 0, _rows)
	return _ground_color(_violet[iz * _points + ix], 0.5, Loop.home_flat(Vector2(x, z)).length(), z)


func set_treetop_fade(amount: float) -> void:
	_treetops.set_shader_parameter(&"fade", amount)
	_trunks.set_shader_parameter(&"fade", amount * 0.6)


## Rolling hills that meet themselves east and west and run out into flat ice at the poles. Around home they are the same hills as
## before the planet looped, so an old base still sits right on its ground. Everything else is
## new land in each game: hills, ridges along the borders with passes in them, and a flat-topped
## rise in every zone.
func _make_heights(land: int) -> void:
	_points = roundi(Loop.size / CELL)
	_rows = roundi(Loop.pole * 2.0 / CELL)
	var hills := FastNoiseLite.new()
	hills.seed = _tuning.world_seed
	hills.frequency = 0.014
	hills.fractal_octaves = 3
	var patches := FastNoiseLite.new()
	patches.seed = _tuning.world_seed + 1
	patches.frequency = 0.03
	var new_hills := hills.duplicate() as FastNoiseLite
	new_hills.seed = land + 100
	var new_patches := patches.duplicate() as FastNoiseLite
	new_patches.seed = land + 101
	var passes := FastNoiseLite.new()
	passes.seed = land + 102
	passes.frequency = 0.008
	var tops: PackedFloat32Array = []
	for rise: Vector2 in Zones.rises:
		tops.append(new_hills.get_noise_2d(rise.x, rise.y) * 4.0 + RISE)
	var height_rows: Array[PackedFloat32Array] = []
	var violet_rows: Array[PackedFloat32Array] = []
	height_rows.resize(_rows + 1)
	violet_rows.resize(_rows + 1)
	var work := func(iz: int) -> void:
		var row: PackedFloat32Array = []
		var violet_row: PackedFloat32Array = []
		row.resize(_points)
		violet_row.resize(_points)
		var z := iz * CELL - Loop.pole
		var level := 1.0 - smoothstep(Loop.ice - 60.0, Loop.ice, absf(z))
		for ix: int in _points:
			var x := ix * CELL - half_size
			var spot := Vector2(x, z)
			var wild := smoothstep(CLEARING * 0.8, CLEARING * 2.2, spot.length())
			var old := 1.0 - smoothstep(OLD_LAND, OLD_LAND + 45.0, spot.length())
			var hill := hills.get_noise_2d(x, z) if old > 0.0 else 0.0
			var patch := patches.get_noise_2d(x, z) if old > 0.0 else 0.0
			var ridge := 0.0
			if old < 1.0:
				hill = _blend(_looped_noise(new_hills, x, z), hill, old)
				patch = lerpf(_looped_noise(new_patches, x, z), patch, old)
				ridge = 1.0 - smoothstep(0.0, RIDGE_WIDE, Zones.to_border(spot))
				if ridge > 0.0:
					ridge *= smoothstep(-0.22, 0.0, _looped_noise(passes, x, z)) * (1.0 - old)
			var height := (hill * 9.0 * wild * lerpf(Zones.mix(&"hills", spot), 1.0, old) * (1.0 - ridge * 0.8) + ridge * RIDGE) * level
			for zone: int in Zones.rises.size():
				var away := Loop.apart(Zones.rises[zone], spot).length()
				if away < Zones.RISE_FOOT and zone != Zones.HOME:
					height = lerpf(tops[zone], height, smoothstep(Zones.RISE_TOP, Zones.RISE_FOOT, away))
			row[ix] = height
			patch = smoothstep(-0.15, 0.35, patch)
			var lean := (Zones.mix(&"violet", spot) - 0.35) * (1.0 - old)
			violet_row[ix] = lerpf(patch, 1.0 if lean > 0.0 else 0.0, absf(lean) * 0.9)
		height_rows[iz] = row
		violet_rows[iz] = violet_row
	_share_out(work, _rows + 1)
	for iz: int in _rows + 1:
		_heights.append_array(height_rows[iz])
		_violet.append_array(violet_rows[iz])
	_soften_slopes()


## Wears down every slope away from home that is too steep to walk up, so there is no pit you
## can't climb out of. Sweeps there and back do it, twice because the planet goes around.
func _soften_slopes() -> void:
	var most := STEEPEST * CELL
	var last := _heights.size() - 1
	var home_rows := ceili(OLD_LAND / CELL)
	var middle := _rows / 2
	for sweep: int in 4:
		var step := 1 if sweep % 2 == 0 else -1
		for k: int in _heights.size():
			var i := k if step > 0 else last - k
			var iz := i / _points
			var ix := i % _points
			var beside := i - step
			if step > 0 and ix == 0:
				beside += _points
			elif step < 0 and ix == _points - 1:
				beside -= _points
			var top := _heights[beside] + most
			var behind := i - step * _points
			if behind >= 0 and behind <= last:
				top = minf(top, _heights[behind] + most)
			if _heights[i] > top and (absi(iz - middle) > home_rows or absi(ix - _points / 2) > home_rows):
				_heights[i] = top


## Noise that carries on unbroken all the way around the planet.
func _looped_noise(noise: FastNoiseLite, x: float, z: float) -> float:
	var share_x := smoothstep(half_size - BLEND, half_size, x)
	var value := noise.get_noise_2d(x, z)
	if share_x > 0.0:
		value = _blend(value, noise.get_noise_2d(x - Loop.size, z), share_x)
	return value


## Plain mixing would flatten the hills halfway. This keeps them as high as the rest.
static func _blend(one: float, other: float, share: float) -> float:
	return lerpf(one, other, share) / sqrt(share * share + (1.0 - share) * (1.0 - share))


## Runs a piece of work for each number, on as many processor cores as there are.
static func _share_out(work: Callable, count: int) -> void:
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(work, count, -1, true))


static func _ground_color(violet: float, shade: float, from_home: float, z: float) -> Color:
	var color := GREEN.lerp(PURPLE_DARK, violet).lerp(GREEN_DARK, shade * 0.35)
	if from_home < CLEARING:
		return color.lerp(GREEN_BRIGHT, 0.18)
	# Patchy frost first, then solid ice.
	var frost := smoothstep(Loop.ice - 45.0, Loop.ice, absf(z) + (shade - 0.5) * 30.0)
	return color.lerp(ICE.darkened(shade * 0.06 * (1.0 - minf(Loop.cold(z) * 1.5, 1.0))), frost)


func _make_tiles() -> void:
	_ground_look = ShaderMaterial.new()
	_ground_look.shader = preload("res://scripts/world/ground.gdshader")
	var side := _points / TILE_CELLS
	var count := side * (_rows / TILE_CELLS)
	var meshes: Array[Array] = []
	meshes.resize(count)
	_share_out(func(i: int) -> void: meshes[i] = _tile_arrays(i % side, i / side), count)
	for i: int in count:
		var tile := Tile.new()
		var place := Vector2i(i % side, i / side)
		tile.name = "Tile_%d_%d" % [place.x, place.y]
		tile.position = Vector3(place.x * TILE - half_size, 0, place.y * TILE - Loop.pole)
		tile.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(tile)
		_tiles[place] = tile
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, meshes[i])
		var ground := MeshInstance3D.new()
		ground.name = "Ground"
		ground.mesh = mesh
		ground.material_override = _ground_look
		ground.extra_cull_margin = SINKS
		tile.add_child(ground)


## Flat ice past both poles. It never holds anything, and it follows you east and west.
func _make_past_poles() -> void:
	for side: float in [-1.0, 1.0]:
		var ground := Node3D.new()
		ground.name = "PastNorthPole" if side < 0.0 else "PastSouthPole"
		ground.position.z = side * (Loop.pole + PAST_POLE * 0.5)
		ground.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(ground)
		_past_poles.append(ground)
		var plane := PlaneMesh.new()
		plane.size = Vector2(PAST_POLE_WIDE, PAST_POLE)
		plane.subdivide_width = 79
		plane.subdivide_depth = 13
		var arrays := plane.get_mesh_arrays()
		var colors: PackedColorArray = []
		colors.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		colors.fill(ICE)
		arrays[Mesh.ARRAY_COLOR] = colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var shown := MeshInstance3D.new()
		shown.mesh = mesh
		shown.material_override = _ground_look
		shown.extra_cull_margin = SINKS
		ground.add_child(shown)
		var box := BoxShape3D.new()
		box.size = Vector3(PAST_POLE_WIDE, 4.0, PAST_POLE)
		var shape := CollisionShape3D.new()
		shape.shape = box
		shape.position.y = -2.0
		_solid_body("GroundBody", LAYER_GROUND, ground).add_child(shape)


## The triangles of one tile, each with its own shade.
func _tile_arrays(tile_x: int, tile_z: int) -> Array:
	var points: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var colors: PackedColorArray = []
	var count := TILE_CELLS * TILE_CELLS * 6
	points.resize(count)
	normals.resize(count)
	colors.resize(count)
	var random := RandomNumberGenerator.new()
	random.seed = _tuning.world_seed * 7919 + tile_z * 1009 + tile_x
	var n := 0
	for z: int in TILE_CELLS:
		var iz := tile_z * TILE_CELLS + z
		var row := iz * _points
		var below := (iz + 1) * _points
		var middle_z := iz * CELL - Loop.pole + 1.0
		for x: int in TILE_CELLS:
			var ix := tile_x * TILE_CELLS + x
			var right := (ix + 1) % _points
			var a := Vector3(x * CELL, _heights[row + ix], z * CELL)
			var b := Vector3((x + 1) * CELL, _heights[row + right], z * CELL)
			var c := Vector3(x * CELL, _heights[below + ix], (z + 1) * CELL)
			var d := Vector3((x + 1) * CELL, _heights[below + right], (z + 1) * CELL)
			var violet := (_violet[row + right] + _violet[below + ix]) * 0.5
			var from_home := Vector2(ix * CELL - half_size + 1.0, middle_z).length()
			var color := _ground_color(violet, random.randf(), from_home, middle_z)
			var normal := (c - a).cross(b - a).normalized()
			points[n] = a
			points[n + 1] = b
			points[n + 2] = c
			for k: int in 3:
				normals[n + k] = normal
				colors[n + k] = color
			color = _ground_color(violet, random.randf(), from_home, middle_z)
			normal = (c - b).cross(d - b).normalized()
			points[n + 3] = b
			points[n + 4] = d
			points[n + 5] = c
			for k: int in range(3, 6):
				normals[n + k] = normal
				colors[n + k] = color
			n += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	return arrays


func _tile_at(spot: Vector2) -> Tile:
	var place := Vector2i(((spot + Vector2(half_size, Loop.pole)) / TILE).floor())
	return _tiles[Vector2i(posmod(place.x, _points / TILE_CELLS), clampi(place.y, 0, _rows / TILE_CELLS - 1))]


## Ground to stand on and trunks to bump into. Only made for tiles you get near.
func _make_solid(tile: Tile) -> void:
	if tile.solid:
		return
	tile.solid = true
	var ground := _solid_body("GroundBody", LAYER_GROUND, tile)
	var shape := CollisionShape3D.new()
	shape.shape = (tile.get_node(^"Ground") as MeshInstance3D).mesh.create_trimesh_shape()
	ground.add_child(shape)
	var trunks := _solid_body("Trunks", LAYER_SOLID, tile)
	for tree: Transform3D in tile.trees:
		var post := CylinderShape3D.new()
		post.radius = 0.5 * tree.basis.x.length()
		post.height = 7.0
		var trunk := CollisionShape3D.new()
		trunk.shape = post
		trunk.position = tree.origin + Vector3(0, 3.2, 0)
		trunks.add_child(trunk)


func _solid_body(label: String, layer: int, parent: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = layer
	body.collision_mask = 0
	parent.add_child(body)
	return body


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
	var tile := _tile_at(POD_AT)
	pod.position = on_ground(POD_AT.x, POD_AT.y) - Vector3(0, 0.35, 0) - tile.position
	pod.rotation = Vector3(0.12, 0.7, 0.1)
	tile.add_child(pod)
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 2.0
	shape.shape = ball
	shape.position = pod.position + Vector3(0, 1.2, 0)
	_solid_body("PodBody", LAYER_SOLID, tile).add_child(shape)
	obstacles.add(Vector3(POD_AT.x, POD_AT.y, 2.4), Obstacles.Kind.NATURE)


func _make_trees(land: int) -> void:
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
	# The first ones stand where they always have, so nobody finds a tree in their old base.
	# Coloring the ground used to draw this many numbers first.
	var old := _tuning.patch_size
	for i: int in 2 * int(old / CELL) * int(old / CELL):
		_random.randf()
	var limit := old * 0.5 - 10.0
	var grown := 0
	var tries := 0
	while grown < _tuning.tree_count and tries < _tuning.tree_count * 30:
		tries += 1
		var spot := Vector2(_random.randf_range(-limit, limit), _random.randf_range(-limit, limit))
		while spot.length() < CLEARING + 3.0:
			spot = Vector2(_random.randf_range(-limit, limit), _random.randf_range(-limit, limit))
		if _has_room(spot, 4.2):
			_grow_tree(spot, _random, 0.35)
			grown += 1
	_random.seed = land
	# The rest of the planet, as thick as each zone calls for.
	var usual := _tuning.tree_count / (4.0 * limit * limit) * TILE * TILE
	for place: Vector2i in _tiles:
		var corner := Vector2(_tiles[place].position.x, _tiles[place].position.z)
		for i: int in roundi(usual * 1.7):
			var spot := corner + Vector2(_random.randf(), _random.randf()) * TILE
			if maxf(absf(spot.x), absf(spot.y)) < limit + 2.0 or _random.randf() * 1.6 > Zones.mix(&"trees", spot) or absf(spot.y) > Loop.ice - 25.0 or _on_rise(spot):
				continue
			if _has_room(spot, 4.2):
				_grow_tree(spot, _random, Zones.mix(&"violet", spot))
	_trunks = MeshKit.material()
	_treetops = MeshKit.material(0.012)
	var trunk_mesh := trunk.finish()
	var tops_mesh := tops.finish()
	for tile: Tile in _tiles.values():
		var plain: Array[Color] = []
		plain.resize(tile.trees.size())
		plain.fill(Color.WHITE)
		_scatter("TreeTrunks", trunk_mesh, tile.trees, plain, _trunks, tile)
		_scatter("Treetops", tops_mesh, tile.trees, tile.tints, _treetops, tile)


## The flat tops stay clear, for whoever builds there.
func _on_rise(spot: Vector2) -> bool:
	return Zones.rises.any(func(rise: Vector2) -> bool: return rise != Vector2.ZERO and Loop.apart(rise, spot).length() < Zones.RISE_TOP)


func _grow_tree(spot: Vector2, random: RandomNumberGenerator, violet: float) -> void:
	var tile := _tile_at(spot)
	var size := random.randf_range(0.8, 1.45)
	var turn := Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3(size, size * random.randf_range(0.9, 1.25), size))
	tile.trees.append(Transform3D(turn, on_ground(spot.x, spot.y) - Vector3(0, 0.2, 0) - tile.position))
	tile.tints.append(Color.WHITE.lerp(Color(2.6, 0.55, 2.6), random.randf_range(0.5, 1.0) if random.randf() < violet else 0.0))
	obstacles.add(Vector3(spot.x, spot.y, 0.6 * size), Obstacles.Kind.NATURE)


func _make_small_plants() -> void:
	var fern := MeshKit.new()
	for i: int in 6:
		var angle := i * TAU / 6.0
		var leaf := PrismMesh.new()
		leaf.size = Vector3(0.28, 1.0, 0.03)
		var turn := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, 0.75)
		fern.add(leaf, Transform3D(turn, turn * Vector3(0, 0.5, 0)), GREEN_BRIGHT if i % 2 == 0 else GREEN)
	_scatter_random("Ferns", fern.finish(), _tuning.fern_count, &"ferns", 5.0, 0.6, 1.7, 0.10)

	var mushroom := MeshKit.new()
	mushroom.post(Vector3(0, 0.4, 0), 0.09, 0.06, 0.9, Color(0.75, 0.68, 0.85))
	mushroom.ball(Vector3(0, 0.88, 0), Vector3(0.8, 0.42, 0.8), PURPLE_BRIGHT, 0.55)
	mushroom.post(Vector3(0.35, 0.2, 0.15), 0.06, 0.04, 0.5, Color(0.75, 0.68, 0.85))
	mushroom.ball(Vector3(0.35, 0.47, 0.15), Vector3(0.45, 0.25, 0.45), PURPLE_BRIGHT, 0.55)
	_scatter_random("Mushrooms", mushroom.finish(), _tuning.mushroom_count, &"caps", 12.0, 0.7, 2.1, 0.0)

	var rock := MeshKit.new()
	rock.ball(Vector3(0, 0.2, 0), Vector3(1.6, 1.0, 1.2), Color(0.30, 0.28, 0.36), 0.0, 6)
	rock.ball(Vector3(0.6, 0.1, 0.3), Vector3(0.9, 0.7, 0.9), Color(0.25, 0.24, 0.31), 0.0, 5)
	_scatter_random("Rocks", rock.finish(), _tuning.rock_count, &"rocks", 14.0, 0.5, 1.1, 0.0)


func _has_room(spot: Vector2, gap: float) -> bool:
	for thing: Vector3 in obstacles.around(spot, gap):
		if spot.distance_squared_to(Vector2(thing.x, thing.y)) < gap * gap:
			return false
	return true


## Small plants all over. `usual` is how many of them the ground around home has.
func _scatter_random(label: String, mesh: Mesh, usual: int, what: StringName, inner: float, small: float, big: float, sway: float) -> void:
	var look := MeshKit.material(sway)
	for tile: Tile in _tiles.values():
		var corner := Vector2(tile.position.x, tile.position.z)
		var share := Zones.mix(what, corner + Vector2.ONE * TILE * 0.5)
		var places: Array[Transform3D] = []
		var tints: Array[Color] = []
		var stands: PackedVector2Array = []
		for i: int in roundi(usual * share * TILE * TILE / (_tuning.patch_size * _tuning.patch_size)):
			var spot := corner + Vector2(_random.randf(), _random.randf()) * TILE
			if spot.length() < inner or absf(spot.y) > Loop.ice - 10.0:
				continue
			var size := _random.randf_range(small, big)
			places.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3.ONE * size), on_ground(spot.x, spot.y) - Vector3(0, 0.05, 0) - tile.position))
			tints.append(Color.WHITE.lerp(Color(1.15, 0.7, 1.3), _random.randf() * 0.7))
			stands.append(spot)
		var node := _scatter(label, mesh, places, tints, look, tile)
		# Too small to see from farther off than this.
		node.visibility_range_end = SMALL_SEEN_WITHIN
		tile.plants[node.multimesh] = stands


func _scatter(label: String, mesh: Mesh, places: Array[Transform3D], tints: Array[Color], look: Material, parent: Node3D) -> MultiMeshInstance3D:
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
	node.extra_cull_margin = SINKS
	parent.add_child(node)
	return node


func _make_sky() -> void:
	var sky_look := ProceduralSkyMaterial.new()
	sky_look.sky_top_color = Color(0.16, 0.10, 0.34)
	sky_look.sky_horizon_color = Color(0.72, 0.50, 0.68)
	# The same as the sky above it, a good way down: from overhead you can see past the haze.
	sky_look.ground_horizon_color = sky_look.sky_horizon_color
	sky_look.ground_curve = 1.0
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
	_air = air

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_color = Color(1.0, 0.92, 0.80)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)
	_sun = sun
