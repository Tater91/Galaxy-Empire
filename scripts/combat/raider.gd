class_name Raider
extends CharacterBody3D
## Anything The Remnant sends. Holds what they all share: health, being hit, and leaving.

signal wrecked(raider: Raider)
## About to be hurt. Comes before the damage.
signal struck

enum Result { HIT, ARMOR, WRECKED }

const LEAVE_TIME: float = 5.0

var health: float
var max_health: float
var body_radius: float = 0.7
var leaving: bool = false
## Guarding, and not bothered by you.
var calm: bool = false
## Belongs to a Remnant outpost that still stands, so it goes home in the end.
var on_duty: bool = false
## You have noticed it, so the maps show it.
var spotted: bool = false
var home: Vector3

var _tuning: Tuning
var _world: VerathPatch
var _player: Player
var _fight: Fight
var _leave_way: Vector3
var _leave_left: float = LEAVE_TIME
var _ring: MeshInstance3D


func _prepare(tuning: Tuning, world: VerathPatch, player: Player, fight: Fight, toughness: float, radius: float) -> void:
	_tuning = tuning
	_world = world
	_player = player
	_fight = fight
	health = toughness
	max_health = toughness
	body_radius = radius
	add_to_group(VerathPatch.LOOPS)
	collision_layer = VerathPatch.LAYER_RAIDER
	collision_mask = VerathPatch.LAYER_SOLID
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var ball := SphereShape3D.new()
	ball.radius = radius
	var shape := CollisionShape3D.new()
	shape.shape = ball
	add_child(shape)
	_ring = Marker.ring(radius + 0.55, radius + 0.8, Color(1.0, 0.2, 0.15, 0.9))
	_ring.visible = false
	add_child(_ring)


func show_from_above(on: bool) -> void:
	_ring.visible = on


## `spot` is where it was hit. `blast` is true for explosions, which armor can't stop.
func take_hit(amount: float, push: Vector3 = Vector3.ZERO, spot: Vector3 = Vector3.INF, blast: bool = false) -> Result:
	if health <= 0.0 or leaving:
		return Result.HIT
	struck.emit()
	var share := _share_taken(spot, blast)
	health -= amount * share
	_pushed(push)
	if health <= 0.0:
		collision_layer = 0
		wrecked.emit(self)
		queue_free()
		return Result.WRECKED
	return Result.HIT if share >= 1.0 else Result.ARMOR


## Stands watch around a spot and ignores you.
func guard(spot: Vector3) -> void:
	home = spot
	calm = true
	on_duty = true
	_on_mood()


## Turns on you.
func rouse() -> void:
	calm = false
	spotted = true
	_on_mood()


## With no home left to guard, it is free to go for anything of yours.
func hunt() -> void:
	on_duty = false
	rouse()


## Heads away from a spot and is gone a few seconds later.
func leave(from: Vector3) -> void:
	leaving = true
	collision_layer = 0
	collision_mask = 0
	var way := -_flat_to(from).normalized()
	_leave_way = Vector3(way.x, 0, way.y)


func _physics_process(delta: float) -> void:
	if leaving:
		_leave_left -= delta
		var gone := position + _leave_way * 9.0 * delta
		position = Vector3(gone.x, maxf(position.y, _world.height_at(gone.x, gone.z) + 1.0) + delta * 1.5, gone.z)
		if _leave_left <= 0.0:
			queue_free()
		return
	if calm:
		_keep_watch(delta)
	else:
		_act(delta)
	_ring.global_position = _world.on_ground(position.x, position.z) + Vector3(0, 0.25, 0)


func _act(_delta: float) -> void:
	pass


func _keep_watch(_delta: float) -> void:
	pass


func _on_mood() -> void:
	pass


## How much of a hit gets through. 1 is all of it.
func _share_taken(_spot: Vector3, _blast: bool) -> float:
	return 1.0


func _pushed(_push: Vector3) -> void:
	pass


func _flat_to(spot: Vector3) -> Vector2:
	return Loop.route_flat(position, spot)


## It went over a pole, where everything makes a half turn.
func turned() -> void:
	velocity = Vector3(-velocity.x, velocity.y, -velocity.z)
	_leave_way = -_leave_way
