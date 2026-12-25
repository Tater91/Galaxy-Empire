class_name MeshKit
extends RefCounted
## Stands in for the game's own MeshKit, with the same calls. Everything it builds gets beveled edges,
## rounder curves and the metal hull material. Color alpha is glow, as in the game.
## The second UV number says what a face is made of: see HULL to DECK.

const SHADER: Shader = preload("res://hull.gdshader")
const HULL: float = 0.0
const HAZARD: float = 1.0
const GLASS: float = 2.0
const DECK: float = 3.0

var _tool: SurfaceTool = SurfaceTool.new()


func _init() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)


## A box with beveled edges. `taper` is how big the top is next to the bottom, and `lean` slides the top sideways.
func block(at: Vector3, size: Vector3, color: Color, glow: float = 0.0, turn: Basis = Basis.IDENTITY, taper: Vector2 = Vector2.ONE, lean: Vector2 = Vector2.ZERO, kind: float = HULL, bevel: float = -1.0) -> MeshKit:
	var half := size * 0.5
	var cut := bevel if bevel >= 0.0 else clampf(minf(size.x, minf(size.y, size.z)) * 0.12, 0.004, 0.05)
	var points: Array[Vector3] = []
	for corner: int in 8:
		var side := Vector3(1.0 if corner & 1 else -1.0, 1.0 if corner & 2 else -1.0, 1.0 if corner & 4 else -1.0)
		for axis: int in 3:
			var point := side * (half - Vector3.ONE * cut)
			point[axis] = side[axis] * half[axis]
			var up := point.y / size.y + 0.5
			point.x = point.x * lerpf(1.0, taper.x, up) + lean.x * up
			point.z = point.z * lerpf(1.0, taper.y, up) + lean.y * up
			points.append(point)
	_tool.set_color(Color(color.r, color.g, color.b, glow))
	var place := Transform3D(turn, at)
	var middle := Vector3(lean.x, 0, lean.y) * 0.5
	for axis: int in 3:
		var one := 1 << ((axis + 1) % 3)
		var two := 1 << ((axis + 2) % 3)
		for sign: int in 2:
			var base := (1 << axis) * sign
			_quad([points[base * 3 + axis], points[(base | one) * 3 + axis], points[(base | one | two) * 3 + axis], points[(base | two) * 3 + axis]], place, middle, Vector2(0, kind))
		# The four long edges that run along this axis.
		for pair: int in 4:
			var base := (one if pair & 1 else 0) | (two if pair & 2 else 0)
			var far := base | (1 << axis)
			var a := (axis + 1) % 3
			var b := (axis + 2) % 3
			_quad([points[base * 3 + a], points[far * 3 + a], points[far * 3 + b], points[base * 3 + b]], place, middle, Vector2(1, kind))
	for corner: int in 8:
		_flat([points[corner * 3], points[corner * 3 + 1], points[corner * 3 + 2]], place, middle, Vector2(1, kind))
	return self


## A round post with beveled rims.
func tube(at: Vector3, bottom: float, top: float, height: float, color: Color, glow: float = 0.0, turn: Basis = Basis.IDENTITY, sides: int = 24, kind: float = HULL) -> MeshKit:
	var cut := minf(0.03, minf(maxf(bottom, top) * 0.15, height * 0.2))
	var rings: Array[Vector2] = [Vector2(0, -height * 0.5), Vector2(maxf(0.0, bottom - cut), -height * 0.5), Vector2(bottom, -height * 0.5 + cut), Vector2(top, height * 0.5 - cut), Vector2(maxf(0.0, top - cut), height * 0.5), Vector2(0, height * 0.5)]
	return turned(at, rings, color, glow, turn, sides, kind, sides >= 12)


## Spins an outline (distance out, height) around the up axis.
func turned(at: Vector3, outline: Array[Vector2], color: Color, glow: float = 0.0, turn: Basis = Basis.IDENTITY, sides: int = 24, kind: float = HULL, smooth: bool = true) -> MeshKit:
	_tool.set_color(Color(color.r, color.g, color.b, glow))
	for i: int in outline.size() - 1:
		var low := outline[i]
		var high := outline[i + 1]
		var slope := (high - low).normalized()
		var rim := 1.0 if (high - low).length() < 0.05 and i > 0 and i < outline.size() - 2 else 0.0
		_tool.set_uv(Vector2(rim, kind))
		for side: int in sides:
			var a := side * TAU / sides
			var b := (side + 1) * TAU / sides
			var c := (a + b) * 0.5
			var na := _out(slope, a if smooth else c)
			var nb := _out(slope, b if smooth else c)
			var quad: Array[Vector3] = [Vector3(cos(a) * low.x, low.y, sin(a) * low.x), Vector3(cos(a) * high.x, high.y, sin(a) * high.x), Vector3(cos(b) * high.x, high.y, sin(b) * high.x), Vector3(cos(b) * low.x, low.y, sin(b) * low.x)]
			for pick: int in [0, 2, 1, 0, 3, 2]:
				_tool.set_normal((turn * (na if pick < 2 else nb)).normalized())
				_tool.add_vertex(at + turn * quad[pick])
	return self


static func _out(slope: Vector2, angle: float) -> Vector3:
	return Vector3(cos(angle) * slope.y, -slope.x, sin(angle) * slope.y)


func box(at: Vector3, size: Vector3, color: Color, glow: float = 0.0, turn: Basis = Basis.IDENTITY) -> MeshKit:
	return block(at, size, color, glow, turn)


func post(at: Vector3, bottom: float, top: float, height: float, color: Color, glow: float = 0.0, turn: Basis = Basis.IDENTITY) -> MeshKit:
	return tube(at, bottom, top, height, color, glow, turn)


func ball(at: Vector3, size: Vector3, color: Color, glow: float = 0.0, _sides: int = 8) -> MeshKit:
	var shape := SphereMesh.new()
	shape.radius = 0.5
	shape.height = 1.0
	shape.radial_segments = 24
	shape.rings = 12
	return add(shape, Transform3D(Basis.from_scale(size), at), color, glow)


func add(shape: PrimitiveMesh, at: Transform3D, color: Color, glow: float = 0.0) -> MeshKit:
	var arrays := shape.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var normal_basis := at.basis.inverse().transposed()
	_tool.set_color(Color(color.r, color.g, color.b, glow))
	_tool.set_uv(Vector2.ZERO)
	for i: int in (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array):
		_tool.set_normal((normal_basis * normals[i]).normalized())
		_tool.add_vertex(at * points[i])
	return self


func finish() -> ArrayMesh:
	return _tool.commit()


func _quad(corners: Array[Vector3], place: Transform3D, middle: Vector3, uv: Vector2) -> void:
	_flat([corners[0], corners[1], corners[2]], place, middle, uv)
	_flat([corners[0], corners[2], corners[3]], place, middle, uv)


## One flat triangle, turned to face away from the middle.
func _flat(corners: Array[Vector3], place: Transform3D, middle: Vector3, uv: Vector2) -> void:
	var normal := (corners[2] - corners[0]).cross(corners[1] - corners[0])
	if normal.dot((corners[0] + corners[1] + corners[2]) / 3.0 - middle) < 0.0:
		corners = [corners[0], corners[2], corners[1]]
		normal = -normal
	_tool.set_uv(uv)
	_tool.set_normal((place.basis * normal).normalized())
	for corner: Vector3 in corners:
		_tool.add_vertex(place * corner)


static func material(_sway: float = 0.0) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = SHADER
	result.set_shader_parameter(&"panels", preload("res://assets/hull_normal.png"))
	result.set_shader_parameter(&"masks", preload("res://assets/hull_mask.png"))
	return result


static func instance(mesh: Mesh) -> MeshInstance3D:
	var result := MeshInstance3D.new()
	result.mesh = mesh
	result.material_override = material()
	return result
