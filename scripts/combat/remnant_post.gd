class_name RemnantPost
extends Node3D
## A small Remnant outpost and the machines that guard it. They leave you alone until you
## come close or shoot. Take out the core and it falls, and what is left comes after you.

## You came near enough to be told what this is.
signal seen
## The last quiet moment before the guards turn on you.
signal about_to_rouse
signal roused
signal calmed
signal fell(machines_left: int)

## Where each building goes, seen from the middle, and which way it is turned.
const PLAN: Array[Dictionary] = [
	{"kind": RemnantPart.Kind.CORE, "at": Vector2(0, 0), "turn": 0.0},
	{"kind": RemnantPart.Kind.SHED, "at": Vector2(-7.5, 2.5), "turn": 0.9},
	{"kind": RemnantPart.Kind.SHED, "at": Vector2(6.5, 5.0), "turn": -0.7},
	{"kind": RemnantPart.Kind.GENERATOR, "at": Vector2(3.0, -7.0), "turn": 0.4},
]
## Ground it needs, from the middle.
const REACH: float = 13.0

var standing: bool = false
## True once you have destroyed it.
var fallen: bool = false
var angry: bool = false
## You have been close enough to know it is here, so the maps show it.
var found: bool = false
var parts: Array[RemnantPart] = []
var guards: Array[Raider] = []

var _tuning: Tuning
var _world: VerathPatch
var _player: Player
var _outpost: Outpost
var _fight: Fight
var _things: Dictionary[RemnantPart, Vector3] = {}
var _was_near: bool = false
var _quiet_for: float = 0.0


func setup(tuning: Tuning, world: VerathPatch, player: Player, outpost: Outpost, fight: Fight) -> void:
	_tuning = tuning
	_world = world
	_player = player
	_outpost = outpost
	_fight = fight
	add_to_group(VerathPatch.LOOPS)


## Puts it on the ground here, as new or as a save left it.
func stand(spot: Vector3, saved: Dictionary = {}) -> void:
	spot = Loop.near(spot, _world.center)
	position = _world.on_ground(spot.x, spot.z)
	standing = true
	var healths := SaveFile.numbers(saved, "parts")
	for i: int in PLAN.size():
		var toughness := _toughness(PLAN[i]["kind"])
		var left := clampf(healths[i], 0.0, toughness) if healths.size() == PLAN.size() else toughness
		if left > 0.0:
			_add_part(PLAN[i], toughness, left)
	var machines: Variant = saved.get("guards")
	if machines is Array:
		for machine: Variant in machines as Array:
			if machine is Dictionary:
				_add_guard((machine as Dictionary).get("breaker") == true, SaveFile.number(machine as Dictionary, "health", INF))
	else:
		for i: int in _tuning.post_scouts + _tuning.post_breakers:
			_add_guard(i >= _tuning.post_scouts, INF)


func to_save() -> Dictionary:
	if not standing:
		return {"fallen": fallen}
	var healths: Array[float] = []
	healths.resize(PLAN.size())
	healths.fill(0.0)
	for part: RemnantPart in parts:
		healths[int(part.get_meta(&"number"))] = part.health
	return {
		"at": [Loop.home(position).x, Loop.home(position).z],
		"found": found,
		"parts": healths,
		"guards": guards.map(func(guard: Raider) -> Dictionary: return {"breaker": guard is Breaker, "health": guard.health}),
	}


func load_save(data: Dictionary) -> void:
	fallen = data.get("fallen") == true
	found = data.get("found") == true
	var at := SaveFile.numbers(data, "at")
	if at.size() == 2 and not fallen:
		stand(Vector3(at[0], 0, at[1]), data)


func core() -> RemnantPart:
	for part: RemnantPart in parts:
		if part.kind == RemnantPart.Kind.CORE:
			return part
	return null


func _physics_process(delta: float) -> void:
	if not standing:
		return
	var away := Loop.route_flat(position, _player.position).length()
	if away < _tuning.post_seen_within and not _was_near:
		_was_near = true
		found = true
		seen.emit()
	elif away > _tuning.post_seen_within * 1.3:
		_was_near = false
	if not angry:
		if away < _tuning.post_guarded_within and not _player.down:
			_rouse()
		return
	if away < _tuning.post_guarded_within and not _player.down:
		_quiet_for = 0.0
	elif _player.down or away > _tuning.post_chase_within:
		_quiet_for += delta
	if _quiet_for > _tuning.post_calms_after and _fight.raiders.all(func(raider: Raider) -> bool: return raider.on_duty):
		_calm_down()


func _rouse() -> void:
	_quiet_for = 0.0
	if angry or not standing:
		return
	about_to_rouse.emit()
	angry = true
	for guard: Raider in guards:
		_fight.rouse(guard)
	roused.emit()


func _calm_down() -> void:
	angry = false
	_quiet_for = 0.0
	for guard: Raider in guards:
		_fight.settle(guard)
	calmed.emit()


func _toughness(kind: RemnantPart.Kind) -> float:
	match kind:
		RemnantPart.Kind.CORE:
			return _tuning.post_core_health
		RemnantPart.Kind.SHED:
			return _tuning.post_shed_health
	return _tuning.post_generator_health


func _add_part(plan: Dictionary, toughness: float, left: float) -> void:
	var part := RemnantPart.new()
	part.setup(plan["kind"], toughness)
	part.health = left
	part.set_meta(&"number", PLAN.find(plan))
	add_child(part)
	var at := plan["at"] as Vector2
	part.global_position = _world.on_ground(position.x + at.x, position.z + at.y)
	part.rotation.y = plan["turn"]
	part.struck.connect(_rouse)
	part.wrecked.connect(_on_part_wrecked)
	_world.clear_plants(part.global_position, part.body_radius + 0.6)
	var thing := Vector3(part.global_position.x, part.global_position.z, part.body_radius)
	_things[part] = thing
	_world.obstacles.add(thing, Obstacles.Kind.REMNANT)
	parts.append(part)


func _add_guard(heavy: bool, health: float) -> void:
	var number := guards.size()
	var around := Vector2.from_angle(number * TAU / (_tuning.post_scouts + _tuning.post_breakers) + 0.5) * (REACH - 2.0)
	var home := _world.clear_spot(position + Vector3(around.x, 0, around.y), Breaker.BODY_RADIUS if heavy else Scout.BODY_RADIUS)
	var guard: Raider = _fight.add_guard(heavy, number, home)
	guard.health = clampf(health, 1.0, guard.max_health)
	guard.struck.connect(_rouse)
	guard.wrecked.connect(func(raider: Raider) -> void: guards.erase(raider))
	guards.append(guard)


func _on_part_wrecked(part: RemnantPart) -> void:
	parts.erase(part)
	_world.obstacles.remove(_things[part], Obstacles.Kind.REMNANT)
	_things.erase(part)
	_fight.crumble(part.global_position, part.body_radius)
	part.queue_free()
	if part.kind == RemnantPart.Kind.CORE and standing:
		_fall()


## With the core gone, the rest comes down too and the machines have nothing left to guard.
func _fall() -> void:
	standing = false
	fallen = true
	angry = false
	for part: RemnantPart in parts.duplicate():
		part.health = 0.0
		_on_part_wrecked(part)
	var left := guards.size()
	for guard: Raider in guards:
		guard.hunt()
	guards.clear()
	fell.emit(left)
