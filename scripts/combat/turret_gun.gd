class_name TurretGun
extends Node3D
## The turning top of a turret. Shoots the nearest raider it can see, by itself.

const HEIGHT: float = 2.05
const SHOT_COLOR := Color(1.0, 0.85, 0.45)

var target: Raider

var _tuning: Tuning
var _fight: Fight
var _base: CollisionObject3D
var _look_in: float = 0.0
var _next_shot: float = 0.0
var _kick: float = 0.0
var _model: MeshInstance3D


func setup(tuning: Tuning, fight: Fight, base: CollisionObject3D) -> void:
	_tuning = tuning
	_fight = fight
	_base = base


func _init() -> void:
	position.y = HEIGHT
	var kit := MeshKit.new()
	add_top(kit, Vector3.ZERO)
	_model = MeshKit.instance(kit.finish())
	add_child(_model)


static func add_top(kit: MeshKit, at: Vector3) -> void:
	kit.box(at + Vector3(0, 0, 0.1), Vector3(0.7, 0.5, 0.85), Building.HULL)
	kit.box(at + Vector3(0, 0.27, 0.1), Vector3(0.5, 0.08, 0.6), Building.TRIM)
	kit.ball(at + Vector3(0, 0.02, -0.34), Vector3.ONE * 0.22, Color(0.35, 0.95, 0.80), 1.0)
	for side: float in [-1.0, 1.0]:
		kit.post(at + Vector3(side * 0.24, -0.02, -0.7), 0.06, 0.07, 1.0, Building.DARK, 0.0, Basis(Vector3.RIGHT, PI * 0.5))


func _physics_process(delta: float) -> void:
	if _fight == null:
		return
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-14.0 * delta))
	_model.position = _model.basis * Vector3(0, 0, 0.12 * _kick)
	_next_shot -= delta
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.2
		target = _nearest_seen()
	if not is_instance_valid(target) or target.health <= 0.0 or target.leaving:
		target = null
		return
	var way := Loop.near(target.global_position, global_position) - global_position
	var wanted := Basis.looking_at(way.normalized(), Vector3.UP) if absf(way.normalized().y) < 0.99 else global_basis
	var turned := global_basis.get_rotation_quaternion().slerp(wanted.get_rotation_quaternion(), 1.0 - exp(-9.0 * delta))
	global_basis = Basis(turned)
	if _next_shot <= 0.0 and -global_basis.z.dot(way.normalized()) > 0.97:
		_next_shot = 1.0 / _tuning.turret_shots_per_second
		_kick = 1.0
		_fight.fire_turret(global_position - global_basis.z * 1.2, target)


func _nearest_seen() -> Raider:
	var best: Raider = null
	var nearest := _tuning.turret_range
	for raider: Raider in _fight.raiders:
		var away := Loop.near(raider.global_position, global_position).distance_to(global_position)
		if away < nearest and _sees(raider):
			nearest = away
			best = raider
	return best


func _sees(raider: Raider) -> bool:
	var line := PhysicsRayQueryParameters3D.create(global_position, Loop.near(raider.global_position, global_position), VerathPatch.LAYER_GROUND | VerathPatch.LAYER_SOLID, [_base.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(line).is_empty()
