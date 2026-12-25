class_name SharpCorners
extends Node3D
## Gives square cuts their sharp outside corners back.
##
## The ground is drawn by marching cubes, which slices the tip off every outside corner: half a
## meter of it at our grain. The missing tip has a known shape, so this finds each grain that lost
## one and draws and collides the little box that belongs there. It looks like the rock around it.

const PIECE: int = 16
const SIDES: Array[Vector3i] = [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.DOWN, Vector3i.UP, Vector3i.FORWARD, Vector3i.BACK]

## For each piece of the map, the grains with a corner, which sides of them are open, and in the bits
## above that how far back each open face sits, in 64ths of a grain.
var corners: Dictionary[Vector3i, Dictionary] = {}

var _grain: float
var _look: ShaderMaterial
var _shown: Dictionary[Vector3i, StaticBody3D] = {}
## What the grain on each side of a square cut can read, open side then solid side.
var _barely_open: Array[float] = []
var _just_solid: Array[float] = []


func setup(grain: float, look: ShaderMaterial) -> void:
	_grain = grain
	_look = look
	# Floors are stored weaker than walls. See DigGround.cut.
	for strength: float in [1.0, DigGround.PAST]:
		_barely_open.append(DigGround.PAST * DigGround.FIRM * strength)
		_just_solid.append((DigGround.PAST - 1.0) * DigGround.FIRM * strength)


## True if there are corners in or beside an area, in grains.
func any_near(from: Vector3i, to: Vector3i) -> bool:
	for piece: Vector3i in _pieces(from, to):
		if corners.has(piece):
			return true
	return false


## Looks again at an area that was just changed. `values` is a copy of it starting at `from`. The rough
## walls of a plan can read many things, so those only count where they read what the plan wants.
func refresh(from: Vector3i, values: VoxelBuffer, plan: DigPlan = null) -> void:
	var wanted: VoxelBuffer = null if plan == null else plan.values(from, values.get_size())
	var count := values.get_size()
	var changed: Dictionary[Vector3i, bool] = {}
	for z: int in range(1, count.z - 1):
		for x: int in range(1, count.x - 1):
			for y: int in range(1, count.y - 1):
				var open := 0
				if _matches(values.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF), _just_solid):
					open = _open_sides(values, wanted, x, y, z)
				var at := from + Vector3i(x, y, z)
				var piece := _piece_of(at)
				var known: Dictionary = corners.get(piece, {})
				if known.get(at, 0) == open:
					continue
				changed[piece] = true
				if open == 0:
					known.erase(at)
				else:
					known[at] = open
				corners[piece] = known
	for piece: Vector3i in changed:
		_show(piece)


## Puts back what a save remembered.
func restore(saved: Dictionary) -> void:
	for piece: Vector3i in saved:
		corners[piece] = saved[piece]
		_show(piece)


func count() -> int:
	return corners.values().reduce(func(total: int, known: Dictionary) -> int: return total + known.size(), 0)


## The open sides as bits, or 0 unless they are on two axes or more: a flat wall needs nothing.
func _open_sides(values: VoxelBuffer, wanted: VoxelBuffer, x: int, y: int, z: int) -> int:
	var open := 0
	var axes := 0
	for axis: int in 3:
		var found := 0
		for i: int in 2:
			var side := SIDES[axis * 2 + i]
			var value := values.get_voxel_f(x + side.x, y + side.y, z + side.z, VoxelBuffer.CHANNEL_SDF)
			var want := -1.0 if wanted == null else wanted.get_voxel_f(x + side.x, y + side.y, z + side.z, VoxelBuffer.CHANNEL_SDF)
			if _matches(value, _barely_open) or (want > 0.0 and want <= DigGround.EDGE and absf(value - want) < 0.02):
				var share := DigGround.PAST if value < 0.1 else value / (value - _just_solid[0])
				found |= 1 << (axis * 2 + i) | roundi(share * 64.0) << (6 + (axis * 2 + i) * 5)
		open |= found
		axes += int(found != 0)
	return open if axes >= 2 else 0


static func _matches(value: float, wanted: Array[float]) -> bool:
	# The add-on rounds what it stores to steps of about 0.015.
	return absf(value - wanted[0]) < 0.03 or absf(value - wanted[1]) < 0.016


func _show(piece: Vector3i) -> void:
	if _shown.has(piece):
		_shown[piece].queue_free()
		_shown.erase(piece)
	if corners[piece].is_empty():
		corners.erase(piece)
		return
	var points: PackedVector3Array = []
	var normals: PackedVector3Array = []
	for at: Vector3i in corners[piece]:
		_add_box(at, corners[piece][at], points, normals)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var model := MeshInstance3D.new()
	model.mesh = mesh
	model.material_override = _look
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(points)
	var solid := CollisionShape3D.new()
	solid.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = DigGround.LAYER_GROUND
	body.collision_mask = 0
	body.add_child(model)
	body.add_child(solid)
	add_child(body)
	_shown[piece] = body


## Only the open faces. The rest are inside the rock.
func _add_box(at: Vector3i, open: int, points: PackedVector3Array, normals: PackedVector3Array) -> void:
	var low := Vector3.ZERO
	var high := Vector3.ZERO
	for axis: int in 3:
		var sides := open >> (axis * 2) & 3
		# Reaches a little into the rock so no light gets through the joint, and a whole grain down
		# from a floor, where the ground may sag.
		var into := 1.0 if axis == 1 else DigGround.PAST
		low[axis] = -0.5 if sides == 0 else (_back(open, axis * 2) - 1.0 if sides & 1 else -into)
		high[axis] = 0.5 if sides == 0 else (1.0 - _back(open, axis * 2 + 1) if sides & 2 else into)
	for i: int in 6:
		if not open & 1 << i:
			continue
		var axis := i / 2
		var out := Vector3(SIDES[i])
		var u := Vector3.ZERO
		var v := Vector3.ZERO
		u[(axis + 1) % 3] = 1.0
		v[(axis + 2) % 3] = 1.0
		var corner := func(a: bool, b: bool) -> Vector3:
			var spot := low * (u * float(not a) + v * float(not b)) + high * (u * float(a) + v * float(b))
			spot[axis] = high[axis] if i % 2 == 1 else low[axis]
			return (Vector3(at) + spot) * _grain
		var four: Array[Vector3] = [corner.call(false, false), corner.call(true, false), corner.call(true, true), corner.call(false, true)]
		# Godot's front faces run clockwise.
		for k: int in ([0, 2, 1, 0, 3, 2] if i % 2 == 1 else [0, 1, 2, 0, 2, 3]):
			points.append(four[k])
			normals.append(out)


static func _back(open: int, side: int) -> float:
	return (open >> (6 + side * 5) & 31) / 64.0


static func _piece_of(at: Vector3i) -> Vector3i:
	return Vector3i((Vector3(at) / PIECE).floor())


static func _pieces(from: Vector3i, to: Vector3i) -> Array[Vector3i]:
	var result: Array[Vector3i] = []
	var first := _piece_of(from)
	var last := _piece_of(to)
	for x: int in range(first.x, last.x + 1):
		for y: int in range(first.y, last.y + 1):
			for z: int in range(first.z, last.z + 1):
				result.append(Vector3i(x, y, z))
	return result
