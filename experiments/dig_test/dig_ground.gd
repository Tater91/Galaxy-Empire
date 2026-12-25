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
## Rooms, halls and ramps are cut on the same 2 m squares the game builds on.
const SQUARE: float = 2.0
## Square cuts stop this far past the grid line, in grains. Marching cubes rounds a corner by whatever
## is left of the grain the wall sits in, so stopping just past a sample point keeps corners sharp.
const PAST: float = 0.05
## Square cuts are stored this much stronger than plain digging, because the add-on rounds every
## value to steps of 0.015 and a wall only depends on how the two values beside it compare.
const FIRM: float = 8.0
## Ground lying exactly on a grain reads 0 there: not solid, but it still shows. Only above this is
## a grain really dug.
const CLEAR: float = 0.005
## Walls and ceilings of a dug plan wander up to this much further out, in the same measure as PAST.
## Always outward, so the rock looks broken but never pokes into the square a building piece needs.
const ROUGH: float = 0.2
## The most a grain at the edge of a plan reads. Anything above is properly open.
const EDGE: float = (PAST + ROUGH) * FIRM + 0.02

## Says which grains just changed.
signal reshaped(corner: Vector3i, count: Vector3i)

## Size of one grain of ground in meters. Smaller is finer and slower.
var grain: float = 0.5
## How far around you the ground is drawn at full detail, in meters.
var sharp_reach: float = 48.0

var terrain: VoxelLodTerrain
## Ore pockets as x, y, z and radius.
var pockets: Array[Vector4] = []
var size: float
## Sharp outside corners for square cuts.
var corners: SharpCorners = SharpCorners.new()
## The base laid out here, if any. Its walls keep their edges even when dug beside freehand.
var plan: DigPlan = null
## Cubic meters the last change took out. Below zero if it put ground back.
var moved: float = 0.0

## Damage to ground that hasn't broken yet, by 1 m block: share of its health gone, and when it was hit.
var _worn: Dictionary[Vector3i, Vector2] = {}

var _tool: VoxelTool
var _hills: ZN_FastNoiseLite
## Makes bites and dug walls uneven.
var _lumps: FastNoiseLite = FastNoiseLite.new()
var _look: ShaderMaterial
var _unpaid: float = 0.0
var _pieces: int = 0
var _still_for: float = 0.0
var _heal_wait: float = 0.0
var _save_path: String


func build(new_size: float, world_seed: int, save_path: String) -> void:
	size = new_size
	_hills = ZN_FastNoiseLite.new()
	_hills.noise_type = ZN_FastNoiseLite.TYPE_OPEN_SIMPLEX_2S
	_hills.seed = world_seed
	_hills.period = 1.0 / 0.014
	_hills.fractal_octaves = 3
	_lumps.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_lumps.seed = world_seed
	_lumps.frequency = 0.55
	_lumps.fractal_octaves = 2
	_place_pockets(world_seed)
	_look = ShaderMaterial.new()
	_look.shader = preload("res://ground.gdshader")
	var tops := _picture_of_tops()
	_dress(_look, tops)
	terrain = VoxelLodTerrain.new()
	terrain.name = "Terrain"
	terrain.generator = _make_generator()
	terrain.mesher = VoxelMesherTransvoxel.new()
	terrain.streaming_system = VoxelLodTerrain.STREAMING_SYSTEM_CLIPBOX
	# The edges must line up with the biggest pieces, which are 128 m with 4 levels of detail.
	# Otherwise the add-on reports errors and never finishes loading.
	# The add-on's grain is always 1 unit. Its manual says to shrink the whole node evenly for finer ground.
	terrain.scale = Vector3.ONE * grain
	terrain.voxel_bounds = AABB(Vector3(-size * 0.5, -128, -size * 0.5) / grain, Vector3(size, 256, size) / grain)
	terrain.lod_count = 4 + roundi(log(1.0 / grain) / log(2.0))
	terrain.lod_distance = sharp_reach / grain
	terrain.secondary_lod_distance = 64.0
	terrain.view_distance = roundi(1024 / grain)
	terrain.collision_lod_count = 2
	terrain.collision_layer = LAYER_GROUND
	terrain.collision_mask = 0
	terrain.full_load_mode_enabled = true
	terrain.threaded_update_enabled = true
	terrain.material = _look
	add_child(terrain)
	var corner_look := ShaderMaterial.new()
	corner_look.shader = preload("res://corner.gdshader")
	_dress(corner_look, tops)
	corners.name = "SharpCorners"
	corners.setup(grain, corner_look)
	add_child(corners)
	_save_path = save_path
	if FileAccess.file_exists(_corner_path()):
		corners.restore(FileAccess.open(_corner_path(), FileAccess.READ).get_var())
	if not save_path.is_empty():
		var stream := VoxelStreamSQLite.new()
		stream.database_path = save_path
		terrain.stream = stream
	_tool = terrain.get_voxel_tool()
	_tool.channel = VoxelBuffer.CHANNEL_SDF


func _dress(look: ShaderMaterial, tops: ImageTexture) -> void:
	look.set_shader_parameter(&"pockets", pockets)
	look.set_shader_parameter(&"pocket_count", pockets.size())
	look.set_shader_parameter(&"tops", tops)
	look.set_shader_parameter(&"map_size", size)
	look.set_shader_parameter(&"dirt_deep", DigRules.DIRT_DEEP)
	look.set_shader_parameter(&"hard_deep", DigRules.HARD_DEEP)


## The untouched ground height as a picture, a meter to a dot, so the look can tell dirt from rock.
func _picture_of_tops() -> ImageTexture:
	var wide := int(size)
	var heights: PackedFloat32Array = []
	heights.resize(wide * wide)
	for z: int in wide:
		for x: int in wide:
			heights[z * wide + x] = natural_height(x + 0.5 - size * 0.5, z + 0.5 - size * 0.5)
	return ImageTexture.create_from_image(Image.create_from_data(wide, wide, false, Image.FORMAT_RF, heights.to_byte_array()))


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


## What this spot is made of. It goes by place, so rock you filled back in counts as what was there.
func material_at(spot: Vector3) -> int:
	for pocket: Vector4 in _pockets_near(spot, 0.0):
		if spot.distance_to(Vector3(pocket.x, pocket.y, pocket.z)) < pocket.w:
			return DigRules.ORE
	var deep := natural_height(spot.x, spot.z) - spot.y
	return DigRules.DIRT if deep < DigRules.DIRT_DEEP else DigRules.HARD if deep > DigRules.HARD_DEEP else DigRules.ROCK


## Adds up the health of everything a bite would take out, less the damage already done to it. With a
## plan, only what the plan lets go counts.
func survey(drill: int, spot: Vector3, radius: float, locked_to: DigPlan = null, keep_under: float = -INF) -> Dictionary:
	var reach := radius * (1.0 + DigRules.LUMPY)
	var corner := Vector3i(((spot - Vector3.ONE * reach) / grain).ceil())
	var count := Vector3i(((spot + Vector3.ONE * reach) / grain).floor()) - corner + Vector3i.ONE
	var now := copy(corner, count)
	var wanted: VoxelBuffer = null if locked_to == null else locked_to.values(corner, count)
	var near := _pockets_near(spot, reach)
	var tough: Array[float] = []
	for material: int in DigRules.MATERIALS.size():
		tough.append(DigRules.toughness(material, drill) * grain ** 3)
	var cells: Dictionary[Vector3i, int] = {}
	var health := 0.0
	var whole := 0.0
	for z: int in count.z:
		for x: int in count.x:
			var top := INF
			for y: int in count.y:
				if now.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF) >= CLEAR or (wanted != null and wanted.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF) <= 0.0):
					continue
				var flat := Vector3(corner + Vector3i(x, y, z)) * grain
				if flat.y < keep_under or radius - flat.distance_to(spot) + _lumps.get_noise_3dv(flat) * DigRules.LUMPY * radius <= 0.0:
					continue
				if top == INF:
					top = natural_height(flat.x, flat.z)
				var deep := top - flat.y
				var material := DigRules.DIRT if deep < DigRules.DIRT_DEEP else DigRules.HARD if deep > DigRules.HARD_DEEP else DigRules.ROCK
				for pocket: Vector4 in near:
					if flat.distance_squared_to(Vector3(pocket.x, pocket.y, pocket.z)) < pocket.w * pocket.w:
						material = DigRules.ORE
						break
				var cell := Vector3i((flat).floor())
				cells[cell] = cells.get(cell, 0) + 1
				whole += tough[material]
				health += tough[material] * (1.0 - _worn[cell].x) if _worn.has(cell) else tough[material]
	return {"cells": cells, "health": health, "whole": whole}


## Leaves a bite part broken. The damage stays in those blocks, whatever tool hits them next.
func wear(bite: Dictionary, share: float) -> void:
	if share <= 0.0:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var full := roundi(1.0 / grain ** 3)
	var cells: Dictionary[Vector3i, int] = bite.cells
	for cell: Vector3i in cells:
		var was: float = _worn[cell].x if _worn.has(cell) else 0.0
		# Only part of the block may have been in the bite.
		_worn[cell] = Vector2(was + (1.0 - was) * minf(share, 1.0) * cells[cell] / full, now)


## Blocks that are damaged but not broken.
func worn_count() -> int:
	return _worn.size()


func _heal() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for cell: Vector3i in _worn.keys():
		if now - _worn[cell].y > DigRules.HEALS_AFTER:
			_worn.erase(cell)


## Forgets the damage where the ground just broke or was filled.
func mend(cells: Array) -> void:
	for cell: Vector3i in cells:
		_worn.erase(cell)


func _process(delta: float) -> void:
	_heal_wait += delta
	if _heal_wait > 10.0:
		_heal_wait = 0.0
		_heal()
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
	# Not the add-on's own raycast: with the ground shrunk for a finer grain it answers wrong.
	var at := Vector3i((spot / grain).round())
	var last := _tool.get_voxel_f(at)
	while at.y * grain > BEDROCK - 2.0:
		at.y -= 1
		var here := _tool.get_voxel_f(at)
		if here < 0.0:
			return (at.y + here / (here - maxf(last, 0.0))) * grain
		last = here
	return NAN


## True if this spot is inside solid ground.
func is_solid(spot: Vector3) -> bool:
	return _tool.get_voxel_f(Vector3i((spot / grain).round())) < 0.0


func can_edit(spot: Vector3, radius: float) -> bool:
	return _can_edit(AABB(spot - Vector3.ONE * radius, Vector3.ONE * radius * 2.0))


## True if an area is inside the map and above bedrock.
func fits(area: AABB) -> bool:
	var half := size * 0.5 - 4.0
	return area.position.y >= BEDROCK and maxf(absf(area.position.x), absf(area.end.x)) <= half and maxf(absf(area.position.z), absf(area.end.z)) <= half


func _can_edit(area: AABB) -> bool:
	if not is_ready() or not fits(area):
		return false
	return _tool.is_area_editable(AABB(area.position / grain, area.size / grain).grow(3.0))


## Digs a ball out of the ground. Returns the whole ore that came loose. Nothing below `keep_under`
## is touched, which gives a tunnel a flat floor.
func dig(spot: Vector3, radius: float, keep_under: float = -INF) -> int:
	if not can_edit(spot, radius):
		return 0
	var near := _pockets_near(spot, radius)
	var before := _solid_ore(spot, radius, near)
	_ball(spot, radius, VoxelTool.MODE_REMOVE, keep_under)
	return _pay(before - _solid_ore(spot, radius, near))


func raise(spot: Vector3, radius: float) -> void:
	if can_edit(spot, radius):
		_ball(spot, radius, VoxelTool.MODE_ADD)


func _ball(spot: Vector3, radius: float, mode: int, keep_under: float = -INF) -> void:
	var corner := Vector3i(((spot - Vector3.ONE * radius) / grain).floor()) - Vector3i.ONE * 3
	var count := Vector3i.ONE * (ceili(radius * 2.0 / grain) + 7)
	var old := copy(corner, count)
	var solid := _solid_grains(old)
	_tool.mode = mode
	_tool.do_sphere(spot / grain, radius / grain)
	var piece := copy(corner, count)
	var kept := keep_under > corner.y * grain
	if kept:
		_keep_floor(corner, old, piece, keep_under)
	if mode == VoxelTool.MODE_REMOVE and (_drop_crumbs(piece) or kept):
		_tool.paste(corner, piece, 1 << VoxelBuffer.CHANNEL_SDF)
	reshaped.emit(corner, count)
	moved = (solid - _solid_grains(piece)) * grain ** 3
	if corners.any_near(corner, corner + count):
		corners.refresh(corner, piece, plan)


func _keep_floor(corner: Vector3i, old: VoxelBuffer, piece: VoxelBuffer, level: float) -> void:
	var count := piece.get_size()
	for y: int in mini(count.y, ceili(level / grain) + 2 - corner.y):
		var up := corner.y + y - level / grain
		for z: int in count.z:
			for x: int in count.x:
				var was := old.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF)
				piece.set_voxel_f(maxf(was, minf(piece.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF), up)), x, y, z, VoxelBuffer.CHANNEL_SDF)


static func _solid_grains(piece: VoxelBuffer) -> int:
	var count := piece.get_size()
	var solid := 0
	for z: int in count.z:
		for x: int in count.x:
			for y: int in count.y:
				solid += int(piece.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF) < 0.0)
	return solid


## One bite of the drill: a rough lump, never a clean ball. Returns the whole ore that came loose.
## Nothing below `keep_under` is touched, which gives a freehand tunnel a floor to walk on.
##
## With a plan the drill is locked to it. Every grain ends up either untouched or exactly as the plan
## wants it, so the finished room fits no matter how sloppy the drill is. `patch` puts rock back
## outside the plan instead, up to its walls.
func chew(spot: Vector3, radius: float, locked_to: DigPlan = null, keep_under: float = -INF, patch: bool = false) -> int:
	moved = 0.0
	var reach := radius * (1.0 + DigRules.LUMPY) + grain
	if (locked_to != null and not locked_to.is_ready()) or not can_edit(spot, radius):
		return 0
	var near := _pockets_near(spot, reach)
	var before := _solid_ore(spot, reach, near)
	var corner := Vector3i(((spot - Vector3.ONE * reach) / grain).floor()) - Vector3i.ONE * 2
	var count := Vector3i.ONE * (ceili(reach * 2.0 / grain) + 6)
	var piece := copy(corner, count)
	var wanted: VoxelBuffer = null if locked_to == null else locked_to.values(corner, count)
	var solid := _solid_grains(piece)
	var channel := VoxelBuffer.CHANNEL_SDF
	var changed := false
	for z: int in count.z:
		for x: int in count.x:
			for y: int in count.y:
				var want := FIRM * 2.0 if wanted == null else wanted.get_voxel_f(x, y, z, channel)
				if want <= DigPlan.OUTSIDE + 0.1 and not patch:
					continue
				var at := Vector3(corner + Vector3i(x, y, z)) * grain
				var inside := (radius - at.distance_to(spot)) / grain
				# How far inside the bite, in grains.
				var bite := inside + _lumps.get_noise_3dv(at) * DigRules.LUMPY * radius / grain
				if bite < -3.0:
					continue
				if locked_to == null:
					want = minf(want, (at.y - keep_under) / grain)
				var old := piece.get_voxel_f(x, y, z, channel)
				var new := _patched(old, want, bite) if patch else _bitten(old, want, bite)
				if new != old:
					piece.set_voxel_f(new, x, y, z, channel)
					changed = true
	if not changed:
		return 0
	if patch:
		_close_cracks(piece, wanted)
	else:
		_drop_crumbs(piece, wanted)
	_tool.paste(corner, piece, 1 << channel)
	reshaped.emit(corner, piece.get_size())
	moved = (solid - _solid_grains(piece)) * grain ** 3
	corners.refresh(corner, piece, plan)
	return _pay(before - _solid_ore(spot, reach, near))


## One grain, dug. `want` is what the plan says it should read.
static func _bitten(old: float, want: float, bite: float) -> float:
	if want < 0.0:
		# The rock behind a wall. It never opens, but the wall's exact place depends on what it reads.
		# It is set from further off than the grain in front of it, so the two always agree.
		return maxf(old, want) if bite > -2.5 else old
	if want < FIRM * 1.5:
		# Next to a wall, floor or ceiling the bite reaches a grain further, so no crust is left.
		bite += 1.0
		if want <= EDGE:
			# All or nothing. A grain left half open here would put a dent in the wall.
			return want if bite > 0.0 else old
	var new := maxf(old, minf(bite, want))
	# Reading exactly nothing, a grain counts as open but still shows as a speck. Make it one or the other.
	return 0.06 if new != old and absf(new) < 0.06 else new


## One grain, filled by a locked drill. Rock only goes back outside the plan.
static func _patched(old: float, want: float, bite: float) -> float:
	if want >= 0.0:
		return minf(old, want) if want <= EDGE and bite > -1.0 else old
	if want > -FIRM - 0.5 and bite > 0.0:
		return minf(old, want)
	return minf(old, maxf(-bite, want))


## Clears lumps left hanging in the air. True if there were any. A lump that reaches the edge of the
## piece may be held up by something outside it, so it stays. `wanted` is a plan to stay flush with.
func _drop_crumbs(piece: VoxelBuffer, wanted: VoxelBuffer = null) -> bool:
	var count := piece.get_size()
	var solid: PackedByteArray = []
	solid.resize(count.x * count.y * count.z)
	var held: PackedInt32Array = []
	var steps: Array[int] = [1, -1, count.y, -count.y, count.y * count.x, -count.y * count.x]
	var i := 0
	var loose := 0
	for z: int in count.z:
		for x: int in count.x:
			for y: int in count.y:
				if piece.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF) < 0.0:
					if x == 0 or y == 0 or z == 0 or x == count.x - 1 or y == count.y - 1 or z == count.z - 1:
						held.append(i)
					else:
						solid[i] = 1
						loose += 1
				i += 1
	while not held.is_empty() and loose > 0:
		var at := held[-1]
		held.resize(held.size() - 1)
		for step: int in steps:
			var next := at + step
			if next >= 0 and next < solid.size() and solid[next] == 1:
				solid[next] = 0
				loose -= 1
				held.append(next)
	if loose == 0:
		return false
	for k: int in solid.size():
		if solid[k] == 1:
			var at := Vector3i(k / count.y % count.x, k % count.y, k / (count.y * count.x))
			var plan := 1.0 if wanted == null else wanted.get_voxel_f(at.x, at.y, at.z, VoxelBuffer.CHANNEL_SDF)
			piece.set_voxel_f(minf(1.0, plan) if plan > 0.0 else 1.0, at.x, at.y, at.z, VoxelBuffer.CHANNEL_SDF)
	return true


## How far a dug wall gives way here, from 0 to ROUGH, as the grain beside it should read.
func roughness(at: Vector3) -> float:
	return clampf(0.45 + _lumps.get_noise_3dv(at * 1.7) * 0.9, 0.0, 1.0) * ROUGH * FIRM


## Cuts and fills a round pad so its top is level with the given height.
func flatten(center: Vector3, radius: float, tall: float = 6.0) -> void:
	if not can_edit(center, maxf(radius, tall)):
		return
	var corner := Vector3i(((center - Vector3(radius, tall, radius)) / grain).floor())
	var piece := copy(corner, Vector3i(ceili(radius * 2.0 / grain) + 2, ceili(tall * 2.0 / grain) + 1, ceili(radius * 2.0 / grain) + 2))
	var count := piece.get_size()
	var solid := _solid_grains(piece)
	for z: int in count.z:
		for x: int in count.x:
			if Vector2((corner.x + x) * grain - center.x, (corner.z + z) * grain - center.z).length() > radius:
				continue
			for y: int in count.y:
				piece.set_voxel_f(clampf(corner.y + y - center.y / grain, -FIRM, FIRM), x, y, z, VoxelBuffer.CHANNEL_SDF)
	_tool.paste(corner, piece, 1 << VoxelBuffer.CHANNEL_SDF)
	reshaped.emit(corner, piece.get_size())
	moved = (solid - _solid_grains(piece)) * grain ** 3
	if corners.any_near(corner, corner + count):
		corners.refresh(corner, piece, plan)


## Not on the drill: this is for rooms the world makes, and for checks. Cuts a square stretch of hall, room or ramp, or fills it back in. It starts at the middle of the
## near edge of the floor and runs along `way`, a flat direction on the grid. `rise` tilts the floor
## and roof together. Returns the ore that came loose.
func cut(start: Vector3, way: Vector3, width: float, length: float, height: float, rise: float = 0.0, fill: bool = false) -> int:
	var side := Vector3(-way.z, 0, way.x)
	var area := AABB(start - side * width * 0.5, Vector3.ZERO).expand(start + side * width * 0.5 + way * length + Vector3(0, height + maxf(rise, 0.0), 0))
	area = area.expand(start + Vector3(0, minf(rise, 0.0), 0))
	if not _can_edit(area):
		return 0
	var middle := area.get_center()
	var reach := area.size.length() * 0.5
	var solid := minf(solid_in(area), width * length * height)
	# Counted before the cut. The grains on the edge belong to the rock next door too.
	moved = solid - width * length * height if fill else solid
	var near := _pockets_near(middle, reach)
	var before := _solid_ore(middle, reach, near)
	var weak_floor := rise != 0.0 or not _drops_off(start, way, width, length)
	_reshape(area, func(at: Vector3, old: float, under: float) -> float:
		var from := at - start
		var along := from.dot(way)
		var up := from.y - rise * along / length
		# How far inside the shape, in grains. Every side is moved out by a hair: see PAST.
		var across := minf(minf(along, length - along), width * 0.5 - absf(from.dot(side))) / grain + PAST
		var level := minf(up, height - up) / grain + PAST
		if fill:
			return minf(old, (PAST * 2.0 - minf(across, level)) * FIRM)
		# A tilted floor crosses between sample points. Weakening floors keeps the barely open edge
		# grains from pulling them up beside the walls, and lets ramps and halls meet without a lip.
		if weak_floor and absf(level) < 1.0 + PAST * 0.9 and (rise != 0.0 or up < height * 0.5):
			level *= PAST
			# Set the two grains the floor passes between together, so it lands at exactly this height.
			if across >= 0.0 and up < height * 0.5 and (old if level < 0.0 else under) < 0.0:
				return minf(across, level) * FIRM
		return maxf(old, minf(across, level) * FIRM), fill)
	return _pay(before - _solid_ore(middle, reach, near))


## True if the floor of a flat cut ends at a drop, like a niche in a wall. The wall below it has to
## stay firm there, or it would sag in under the edge.
func _drops_off(start: Vector3, way: Vector3, width: float, length: float) -> bool:
	var side := Vector3(-way.z, 0, way.x)
	var middle := start + way * length * 0.5 - Vector3(0, 0.75, 0)
	for out: Vector3 in [way * (length * 0.5 + grain), way * -(length * 0.5 + grain), side * (width * 0.5 + grain), side * -(width * 0.5 + grain)]:
		if not is_solid(middle + out):
			return true
	return false


## Cubic meters of solid ground in a box.
func solid_in(area: AABB) -> float:
	var corner := Vector3i((area.position / grain).ceil())
	var count := Vector3i((area.size / grain).round()).max(Vector3i.ONE)
	return _solid_grains(copy(corner, count)) * grain ** 3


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
	var file := FileAccess.open(_corner_path(), FileAccess.WRITE)
	file.store_var(corners.corners)
	file.close()
	return terrain.save_modified_blocks()


func _corner_path() -> String:
	return _save_path + ".corners"


## Runs `change(spot, old value, old value of the grain under it) -> new value` over every grain in an area. Below 0 is solid, in grains.
func _reshape(area: AABB, change: Callable, close_cracks: bool) -> void:
	var corner := Vector3i((area.position / grain).floor()) - Vector3i.ONE * 2
	var count := Vector3i((area.end / grain).ceil()) + Vector3i.ONE * 3 - corner
	var piece := copy(corner, count)
	for z: int in count.z:
		for x: int in count.x:
			var under := -1.0
			for y: int in count.y:
				var old := piece.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF)
				var new: float = change.call(Vector3(corner + Vector3i(x, y, z)) * grain, old, under)
				under = old
				if new != old:
					piece.set_voxel_f(clampf(new, -FIRM * 2.0, FIRM * 2.0), x, y, z, VoxelBuffer.CHANNEL_SDF)
	if close_cracks:
		_close_cracks(piece)
	_tool.paste(corner, piece, 1 << VoxelBuffer.CHANNEL_SDF)
	reshaped.emit(corner, piece.get_size())
	corners.refresh(corner, piece, plan)


## A copy of what the ground reads, in grains. Below 0 is solid.
func copy(corner: Vector3i, count: Vector3i) -> VoxelBuffer:
	var piece := VoxelBuffer.new()
	piece.create(count.x, count.y, count.z)
	_tool.copy(corner, piece, 1 << VoxelBuffer.CHANNEL_SDF)
	return piece


## A square cut leaves its edge grains barely open. Once the cut is filled, any of those with no
## real opening beside them would be left as a hairline crack.
func _close_cracks(piece: VoxelBuffer, wanted: VoxelBuffer = null) -> void:
	var cracks: Array[Vector3i] = []
	var count := piece.get_size()
	for z: int in range(1, count.z - 1):
		for x: int in range(1, count.x - 1):
			for y: int in range(1, count.y - 1):
				var here := piece.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF)
				# Inside a plan, a barely open grain is only where two bites met, and must stay open.
				if wanted != null and wanted.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF) >= 0.0:
					continue
				if here >= 0.0 and here <= EDGE and not _open_beside(piece, x, y, z):
					cracks.append(Vector3i(x, y, z))
	for at: Vector3i in cracks:
		piece.set_voxel_f((PAST - 1.0) * FIRM, at.x, at.y, at.z, VoxelBuffer.CHANNEL_SDF)


func _open_beside(piece: VoxelBuffer, x: int, y: int, z: int) -> bool:
	for i: int in 27:
		if piece.get_voxel_f(x + i % 3 - 1, y + i / 3 % 3 - 1, z + i / 9 - 1, VoxelBuffer.CHANNEL_SDF) > EDGE:
			return true
	return false


func _pay(cubes: float) -> int:
	_unpaid += maxf(cubes, 0.0) * ORE_PER_CUBE
	var ore := int(_unpaid)
	_unpaid -= ore
	return ore


func _pockets_near(spot: Vector3, radius: float) -> Array:
	return pockets.filter(func(pocket: Vector4) -> bool: return Vector3(pocket.x, pocket.y, pocket.z).distance_to(spot) < pocket.w + radius + 1.0)


## Cubic meters of ore still solid near a spot.
func _solid_ore(spot: Vector3, radius: float, near: Array) -> float:
	if near.is_empty():
		return 0.0
	var total := 0.0
	var reach := ceili(radius / grain) + 1
	var corner := Vector3i((spot / grain).floor()) - Vector3i.ONE * reach
	var piece := copy(corner, Vector3i(reach * 2 + 1, reach * 2 + 1, reach * 2 + 1))
	for z: int in piece.get_size().z:
		for x: int in piece.get_size().x:
			for y: int in piece.get_size().y:
				var at := Vector3(corner + Vector3i(x, y, z)) * grain
				for pocket: Vector4 in near:
					if at.distance_to(Vector3(pocket.x, pocket.y, pocket.z)) < pocket.w:
						total += clampf(0.5 - piece.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF), 0.0, 1.0)
						break
	return total * grain ** 3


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
	var x: int = add.call(VoxelGraphFunction.NODE_MULTIPLY, [add.call(VoxelGraphFunction.NODE_INPUT_X, []), grain])
	var y: int = add.call(VoxelGraphFunction.NODE_MULTIPLY, [add.call(VoxelGraphFunction.NODE_INPUT_Y, []), grain])
	var z: int = add.call(VoxelGraphFunction.NODE_MULTIPLY, [add.call(VoxelGraphFunction.NODE_INPUT_Z, []), grain])
	var rolling: int = add.call(VoxelGraphFunction.NODE_FAST_NOISE_2D, [x, z], {"noise": _hills})
	var away: int = add.call(VoxelGraphFunction.NODE_DISTANCE_2D, [x, z, 0.0, 0.0])
	var wild: int = add.call(VoxelGraphFunction.NODE_SMOOTHSTEP, [away], {"edge0": CLEARING * 0.8, "edge1": CLEARING * 2.2})
	var hills: int = add.call(VoxelGraphFunction.NODE_MULTIPLY, [add.call(VoxelGraphFunction.NODE_MULTIPLY, [rolling, wild]), 9.0])
	var far: int = add.call(VoxelGraphFunction.NODE_MAX, [add.call(VoxelGraphFunction.NODE_ABS, [x]), add.call(VoxelGraphFunction.NODE_ABS, [z])])
	var edge: int = add.call(VoxelGraphFunction.NODE_SMOOTHSTEP, [far], {"edge0": 0.4 * size, "edge1": 0.5 * size})
	var height: int = add.call(VoxelGraphFunction.NODE_ADD, [hills, add.call(VoxelGraphFunction.NODE_MULTIPLY, [edge, 24.0])])
	add.call(VoxelGraphFunction.NODE_OUTPUT_SDF, [add.call(VoxelGraphFunction.NODE_MULTIPLY, [add.call(VoxelGraphFunction.NODE_SUBTRACT, [y, height]), 1.0 / grain])])
	var result: Dictionary = generator.compile()
	assert(result.success, str(result))
	return generator
