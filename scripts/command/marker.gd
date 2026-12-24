class_name Marker
extends MeshInstance3D
## Shows where a unit was told to go.

var _age: float = 0.0


func _init() -> void:
	mesh = _ring_shape(0.7, 0.95)
	material_override = flat_look(Color(1.0, 0.82, 0.30))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func show_at(spot: Vector3) -> void:
	global_position = spot + Vector3(0, 0.3, 0)
	_age = 0.0
	visible = true


func _process(delta: float) -> void:
	_age += delta
	scale = Vector3.ONE * (1.0 + 0.8 * exp(-_age * 7.0) + sin(_age * 4.0) * 0.06)


static func ring(inner: float, outer: float, color: Color) -> MeshInstance3D:
	var result := MeshInstance3D.new()
	result.mesh = _ring_shape(inner, outer)
	result.material_override = flat_look(color)
	result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return result


static func _ring_shape(inner: float, outer: float) -> TorusMesh:
	var shape := TorusMesh.new()
	shape.inner_radius = inner
	shape.outer_radius = outer
	return shape


static func flat_look(color: Color) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_color = color
	look.no_depth_test = true
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.disable_fog = true
	return look
