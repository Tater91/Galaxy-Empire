class_name DigPlan
extends Node3D
## A base laid out before it is dug: rooms, halls and ramps that join into one zone. The drill can be
## locked to it, and then it can't cut anywhere else.
##
## Each part is the same shape DigGround.cut takes: start, way, rise, wide, long and tall. What the
## ground should read once the plan is dug is worked out ahead of time and kept in pieces, so a
## locked drill only has to look it up.

const PIECE: int = 16
## Reads as solid rock, well outside the plan.
const OUTSIDE: float = -DigGround.FIRM * 2.0
const EDGE_STEP: float = 1.0
const CORNERS: Array[Vector2] = [Vector2(-0.1, -0.1), Vector2(-0.1, 0.1), Vector2(0.1, -0.1), Vector2(0.1, 0.1)]

var parts: Array[Dictionary] = []
## True while any of the plan has a way in from open air or from ground already dug.
var reachable: bool = true

var _ground: DigGround
var _pieces: Dictionary[Vector3i, VoxelBuffer] = {}
## The grains to be dug in each piece, and how many of them are still rock.
var _wanted: Dictionary[Vector3i, Array] = {}
var _left: Dictionary[Vector3i, PackedVector3Array] = {}
var _to_bake: Array[Vector3i] = []
var _to_count: Array[Vector3i] = []
var _lines: Array[MeshInstance3D] = []
var _floors: MeshInstance3D = MeshInstance3D.new()
var _bits: MultiMeshInstance3D = MultiMeshInstance3D.new()


func setup(ground: DigGround) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_ground = ground
	ground.plan = self
	ground.reshaped.connect(ground_changed)
	# Twice: faint through the rock, and bright where nothing is in the way.
	for through: bool in [true, false]:
		var lines := _add_model(Color(0.35, 0.85, 1.0, 0.32 if through else 0.95), through)
		_lines.append(lines)
	_floors = _add_model(Color(0.35, 0.85, 1.0, 0.20), true)
	_bits = MultiMeshInstance3D.new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	var bit := BoxMesh.new()
	bit.size = Vector3.ONE * ground.grain * 0.45
	bit.material = _paint(Color(1.0, 0.62, 0.22, 0.6), true)
	many.mesh = bit
	many.instance_count = 1500
	many.visible_instance_count = 0
	_bits.multimesh = many
	_bits.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bits)


func add(part: Dictionary) -> void:
	parts.append(part)
	_changed(part)


func remove(index: int) -> void:
	var part := parts[index]
	parts.remove_at(index)
	_changed(part)


func restore(saved: Array) -> void:
	for part: Dictionary in saved:
		parts.append(part)
	for part: Dictionary in saved:
		_changed(part, false)
	_draw_plan()


## False for a moment after a change, while the zone is worked out. Never dig locked before that.
func is_ready() -> bool:
	return _to_bake.is_empty()


## The newest part a spot is inside, or -1.
func part_at(spot: Vector3) -> int:
	for i: int in range(parts.size() - 1, -1, -1):
		if _inside(parts[i], spot):
			return i
	return -1


## What the ground should read once the plan is dug, for a block of grains.
func values(corner: Vector3i, count: Vector3i) -> VoxelBuffer:
	var result := _blank(count)
	var first := Vector3i((Vector3(corner) / PIECE).floor())
	var last := Vector3i((Vector3(corner + count - Vector3i.ONE) / PIECE).floor())
	for x: int in range(first.x, last.x + 1):
		for y: int in range(first.y, last.y + 1):
			for z: int in range(first.z, last.z + 1):
				var at := Vector3i(x, y, z)
				if _pieces.has(at):
					var from := (corner - at * PIECE).max(Vector3i.ZERO)
					var to := (corner + count - at * PIECE).min(Vector3i.ONE * PIECE)
					result.copy_channel_from_area(_pieces[at], from, to, at * PIECE + from - corner, VoxelBuffer.CHANNEL_SDF)
	return result


## Call after anything changes the ground, so the count of what is left stays right.
func ground_changed(corner: Vector3i, count: Vector3i) -> void:
	for at: Vector3i in _wanted:
		var from := at * PIECE
		if from.x < corner.x + count.x and from.y < corner.y + count.y and from.z < corner.z + count.z \
				and from.x + PIECE > corner.x and from.y + PIECE > corner.y and from.z + PIECE > corner.z and not _to_count.has(at):
			_to_count.append(at)


## Share of the plan that is dug, from 0 to 1.
func done() -> float:
	var wanted := 0
	for grains: Array in _wanted.values():
		wanted += grains.size()
	return 1.0 if wanted == 0 else 1.0 - float(left()) / wanted


## Grains of rock still inside the plan.
func left() -> int:
	var total := 0
	for spots: PackedVector3Array in _left.values():
		total += spots.size()
	return total


func is_counted() -> bool:
	return _to_bake.is_empty() and _to_count.is_empty()


## A little work each step, so laying out a big base never stalls the game.
func work() -> void:
	if not _to_bake.is_empty():
		_bake(_to_bake.pop_back())
	elif not _to_count.is_empty():
		_count_left(_to_count.pop_back())
		if _to_count.is_empty():
			_show_bits()
			reachable = _find_way_in()


func show_lines(on: bool) -> void:
	for lines: MeshInstance3D in _lines:
		lines.visible = on


func show_from_above(on: bool) -> void:
	_floors.visible = on


static func area_of(part: Dictionary) -> AABB:
	var way: Vector3 = part.way
	var across: Vector3 = Vector3(-way.z, 0, way.x) * part.wide * 0.5
	var start: Vector3 = part.start
	return AABB(start - across, Vector3.ZERO).expand(start + across + way * part.long + Vector3(0, part.tall + maxf(part.rise, 0.0), 0)).expand(start + Vector3(0, minf(part.rise, 0.0), 0))


static func _inside(part: Dictionary, spot: Vector3) -> bool:
	var way: Vector3 = part.way
	var from: Vector3 = spot - part.start
	var along := from.dot(way)
	var up: float = from.y - part.rise * along / part.long
	return along > 0.0 and along < part.long and absf(from.dot(Vector3(-way.z, 0, way.x))) < part.wide * 0.5 and up > 0.0 and up < part.tall


func _changed(part: Dictionary, draw: bool = true) -> void:
	# A floor beside a drop is stored differently, so neighbors get worked out again too.
	var near := area_of(part).grow(1.0)
	var redo: Array[AABB] = [near]
	for other: Dictionary in parts:
		if area_of(other).intersects(near):
			redo.append(area_of(other).grow(1.0))
	for area: AABB in redo:
		var first := Vector3i((area.position / _ground.grain / PIECE).floor())
		var last := Vector3i((area.end / _ground.grain / PIECE).floor())
		for x: int in range(first.x, last.x + 1):
			for y: int in range(first.y, last.y + 1):
				for z: int in range(first.z, last.z + 1):
					if not _to_bake.has(Vector3i(x, y, z)):
						_to_bake.append(Vector3i(x, y, z))
	if draw:
		_draw_plan()


static func _blank(count: Vector3i) -> VoxelBuffer:
	var piece := VoxelBuffer.new()
	piece.create(count.x, count.y, count.z)
	piece.fill_f(OUTSIDE, VoxelBuffer.CHANNEL_SDF)
	return piece


## The same sums as DigGround.cut, for every part that touches this piece. Where parts overlap, the
## more open one wins.
func _bake(at: Vector3i) -> void:
	var grain := _ground.grain
	var here := AABB(Vector3(at * PIECE) * grain, Vector3.ONE * PIECE * grain)
	var piece := _blank(Vector3i.ONE * PIECE)
	var wanted := {}
	for part: Dictionary in parts:
		var area := area_of(part).grow(grain * 2.0)
		if not area.intersects(here):
			continue
		var way: Vector3 = part.way
		var side := Vector3(-way.z, 0, way.x)
		var start: Vector3 = part.start
		var slope: float = part.rise / part.long
		var weak := slope != 0.0 or not _drops_off(part)
		var low := Vector3i(((area.position - here.position) / grain).floor()).max(Vector3i.ZERO)
		var high := Vector3i(((area.end - here.position) / grain).ceil()).min(Vector3i.ONE * (PIECE - 1))
		for z: int in range(low.z, high.z + 1):
			for x: int in range(low.x, high.x + 1):
				var from := here.position + Vector3(x, 0, z) * grain - start
				var along := from.dot(way)
				var across := minf(minf(along, part.long - along), part.wide * 0.5 - absf(from.dot(side))) / grain + DigGround.PAST
				for y: int in range(low.y, high.y + 1):
					var up := from.y + y * grain - slope * along
					var level: float = minf(up, part.tall - up) / grain + DigGround.PAST
					if weak and absf(level) < 1.0 + DigGround.PAST * 0.9 and (slope != 0.0 or up < part.tall * 0.5):
						level *= DigGround.PAST
					# Broken rock on walls and ceilings. The floor stays flat, to walk and build on.
					var rough := _ground.roughness(here.position + Vector3(x, y, z) * grain) if absf(across) < 0.5 or absf(level) < 0.5 else 0.0
					var wall := across * DigGround.FIRM + (rough if across > 0.0 and across < 0.5 else 0.0)
					var roof := level * DigGround.FIRM + (rough if level > 0.0 and level < 0.5 and up > part.tall * 0.5 else 0.0)
					var value := minf(wall, roof)
					if value > piece.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF):
						piece.set_voxel_f(minf(value, -OUTSIDE), x, y, z, VoxelBuffer.CHANNEL_SDF)
					if value > 0.0:
						wanted[Vector3i(x, y, z)] = true
	if wanted.is_empty():
		_pieces.erase(at)
		_wanted.erase(at)
		_left.erase(at)
		# Grains just outside a wall can sit in a piece with nothing to dig. They still count as wall.
		if piece.get_channel_compression(VoxelBuffer.CHANNEL_SDF) != VoxelBuffer.COMPRESSION_UNIFORM:
			_pieces[at] = piece
		if _to_bake.is_empty() and _to_count.is_empty():
			_show_bits()
			reachable = _find_way_in()
		return
	_pieces[at] = piece
	_wanted[at] = wanted.keys()
	if not _to_count.has(at):
		_to_count.append(at)


func _count_left(at: Vector3i) -> void:
	var solid: PackedVector3Array = []
	if _wanted.has(at):
		var now := _ground.copy(at * PIECE, Vector3i.ONE * PIECE)
		for grain: Vector3i in _wanted[at]:
			if now.get_voxel_f(grain.x, grain.y, grain.z, VoxelBuffer.CHANNEL_SDF) < DigGround.CLEAR:
				solid.append(Vector3(at * PIECE + grain) * _ground.grain)
	_left[at] = solid


## When most of a plan is dug, dots show the last bits, so you never hunt for them.
func _show_bits() -> void:
	var spots: PackedVector3Array = []
	if done() > 0.85:
		for some: PackedVector3Array in _left.values():
			spots.append_array(some)
	var many := _bits.multimesh
	many.visible_instance_count = mini(spots.size(), many.instance_count)
	for i: int in many.visible_instance_count:
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, spots[i]))


## True if the floor of a flat part ends above another part. See DigGround.cut.
func _drops_off(part: Dictionary) -> bool:
	var way: Vector3 = part.way
	var side := Vector3(-way.z, 0, way.x)
	for i: int in ceili(part.long) + 1:
		for j: int in ceili(part.wide) + 1:
			var edge: bool = i == 0 or j == 0 or i == ceili(part.long) or j == ceili(part.wide)
			if not edge:
				continue
			var out: Vector3 = way * (part.long * 0.5 + 0.5) * (i / part.long * 2.0 - 1.0) + side * (part.wide * 0.5 + 0.5) * (j / part.wide * 2.0 - 1.0)
			if part_at(part.start + way * part.long * 0.5 + out - Vector3(0, 0.75, 0)) >= 0:
				return true
	return false


## True if every part can be walked to from open air or dug ground, going part to part.
func _find_way_in() -> bool:
	var found: Array[int] = []
	for i: int in parts.size():
		if _has_open_air(parts[i]):
			found.append(i)
	var at := 0
	while at < found.size():
		var area := area_of(parts[found[at]]).grow(0.1)
		for i: int in parts.size():
			if not found.has(i) and area_of(parts[i]).intersects(area):
				found.append(i)
		at += 1
	return found.size() == parts.size()


func _has_open_air(part: Dictionary) -> bool:
	var way: Vector3 = part.way
	var side := Vector3(-way.z, 0, way.x)
	for i: int in ceili(part.long) + 1:
		for j: int in ceili(part.wide) + 1:
			var along: float = minf(i, part.long)
			var spot: Vector3 = part.start + way * along + side * (minf(j, part.wide) - part.wide * 0.5)
			for up: float in [1.0, part.tall]:
				if not _ground.is_solid(spot + Vector3(0, part.rise * along / part.long + up, 0)):
					return true
	return false


## Draws only the real edges: where rooms and halls join, the line between them is left out.
func _draw_plan() -> void:
	var beams: PackedVector3Array = []
	var floors: PackedVector3Array = []
	for part: Dictionary in parts:
		var way: Vector3 = part.way
		var side := Vector3(-way.z, 0, way.x)
		var up := Vector3.UP
		var run: Vector3 = way * part.long + up * part.rise
		var near: Array[Dictionary] = []
		var area := area_of(part).grow(0.3)
		for other: Dictionary in parts:
			if area_of(other).intersects(area):
				near.append(other)
		var corner: Vector3 = part.start - side * part.wide * 0.5
		var across: Vector3 = side * part.wide
		var high: Vector3 = up * part.tall
		for k: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			_add_edge(beams, corner + across * k.x + high * k.y, run, side, up, near)
			_add_edge(beams, corner + run * k.x + high * k.y, across, way, up, near)
			_add_edge(beams, corner + run * k.x + across * k.y, high, way, side, near)
		var lift := up * 0.05
		for k: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			floors.append(corner + across * k.x + run * k.y + lift)
	for lines: MeshInstance3D in _lines:
		lines.mesh = _mesh_of(beams)
	_floors.mesh = _mesh_of(floors)


## One edge of a part, a meter at a time. Around a real corner, one or three of the four quarters
## are inside the plan. Two or four mean the wall just carries on.
static func _add_edge(beams: PackedVector3Array, from: Vector3, run: Vector3, a: Vector3, b: Vector3, near: Array[Dictionary]) -> void:
	var count := maxi(1, roundi(run.length() / EDGE_STEP))
	for i: int in count:
		var middle := from + run * (i + 0.5) / count
		var quarters := 0
		for corner: Vector2 in CORNERS:
			var spot := middle + a * corner.x + b * corner.y
			quarters += int(near.any(func(part: Dictionary) -> bool: return _inside(part, spot)))
		if quarters % 2 == 1:
			_add_beam(beams, from + run * i / count, from + run * (i + 1) / count, a * 0.025, b * 0.025)


static func _add_beam(beams: PackedVector3Array, from: Vector3, to: Vector3, a: Vector3, b: Vector3) -> void:
	var ring: Array[Vector3] = [a + b, a - b, -a - b, -a + b]
	for i: int in 4:
		var one := ring[i]
		var two := ring[(i + 1) % 4]
		for point: Vector3 in [from + one, to + one, to + two, from + one, to + two, from + two]:
			beams.append(point)


static func _mesh_of(points: PackedVector3Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if points.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _add_model(color: Color, through: bool) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.material_override = _paint(color, through)
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(model)
	return model


static func _paint(color: Color, through: bool) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.no_depth_test = through
	look.albedo_color = color
	return look
