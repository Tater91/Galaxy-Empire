class_name MeshKit
extends RefCounted
## Builds simple models out of basic shapes. Color alpha is used as glow strength.

const SHADER: Shader = preload("res://scripts/world/verath.gdshader")

var _tool: SurfaceTool = SurfaceTool.new()


func _init() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)


func add(shape: PrimitiveMesh, at: Transform3D, color: Color, glow: float = 0.0) -> MeshKit:
	var arrays := shape.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normal_basis := at.basis.inverse().transposed()
	_tool.set_color(Color(color.r, color.g, color.b, glow))
	for i: int in indices:
		_tool.set_normal((normal_basis * normals[i]).normalized())
		_tool.add_vertex(at * points[i])
	return self


func ball(at: Vector3, size: Vector3, color: Color, glow: float = 0.0, sides: int = 8) -> MeshKit:
	var shape := SphereMesh.new()
	shape.radius = 0.5
	shape.height = 1.0
	shape.radial_segments = sides
	shape.rings = maxi(3, sides / 2)
	return add(shape, Transform3D(Basis.from_scale(size), at), color, glow)


func post(at: Vector3, bottom: float, top: float, height: float, color: Color, glow: float = 0.0, turn: Basis = Basis.IDENTITY) -> MeshKit:
	var shape := CylinderMesh.new()
	shape.bottom_radius = bottom
	shape.top_radius = top
	shape.height = height
	shape.radial_segments = 7
	shape.rings = 1
	return add(shape, Transform3D(turn, at), color, glow)


func box(at: Vector3, size: Vector3, color: Color, glow: float = 0.0, turn: Basis = Basis.IDENTITY) -> MeshKit:
	var shape := BoxMesh.new()
	shape.size = size
	return add(shape, Transform3D(turn, at), color, glow)


func finish() -> ArrayMesh:
	return _tool.commit()


static func material(sway: float = 0.0) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = SHADER
	result.set_shader_parameter(&"sway", sway)
	return result


static func instance(mesh: Mesh) -> MeshInstance3D:
	var result := MeshInstance3D.new()
	result.mesh = mesh
	result.material_override = material()
	return result
