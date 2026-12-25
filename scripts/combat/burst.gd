class_name Burst
extends Node3D
## A quick flash and a spray of bits that cleans itself up.

var _flash: MeshInstance3D
var _look: StandardMaterial3D
var _light: OmniLight3D
var _size: float
var _age: float = 0.0
var _life: float


func setup(spot: Vector3, size: float, color: Color, bits: int, life: float = 0.35) -> void:
	position = spot
	add_to_group(VerathPatch.LOOPS)
	_size = size
	_life = life
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_look = _glow(color)
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 14
	ball.rings = 7
	_flash = MeshInstance3D.new()
	_flash.mesh = ball
	_flash.material_override = _look
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flash)
	if size > 1.0:
		_light = OmniLight3D.new()
		_light.light_color = color
		_light.omni_range = size * 3.0
		add_child(_light)
	var spray := CPUParticles3D.new()
	var chip := BoxMesh.new()
	chip.size = Vector3.ONE * (0.04 + size * 0.035)
	chip.material = _glow(color.lightened(0.2))
	spray.mesh = chip
	spray.amount = bits
	spray.one_shot = true
	spray.explosiveness = 1.0
	spray.lifetime = 0.7
	spray.direction = Vector3.UP
	spray.spread = 100.0
	spray.initial_velocity_min = 2.0 + size
	spray.initial_velocity_max = 4.0 + size * 2.5
	add_child(spray)
	spray.emitting = true
	_process(0.0)


func _process(delta: float) -> void:
	_age += delta
	var share := clampf(_age / _life, 0.0, 1.0)
	_flash.scale = Vector3.ONE * maxf(0.01, _size * (1.0 - pow(1.0 - share, 3.0)))
	_look.albedo_color.a = 0.6 * (1.0 - share)
	if _light != null:
		_light.light_energy = 5.0 * (1.0 - share)
	if _age > 0.9:
		queue_free()


static func _glow(color: Color) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = color
	return look


## It went over a pole, where everything makes a half turn.
func turned() -> void:
	pass
