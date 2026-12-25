class_name Builder
extends Node3D
## Shows a see-through preview where you aim and puts the piece down.
## Works the same on foot and from above, because both aim through the one camera.

signal choice_changed(blueprint: Blueprint)
signal built

const FITS := Color(0.35, 1.0, 0.65, 0.45)
const BLOCKED := Color(1.0, 0.30, 0.25, 0.45)

var chosen: Blueprint
var turns: int = 0
## Off the grid: pieces go exactly where you aim, turned any way, and may touch.
var free: bool = false
var angle: float = 0.0
## Why the piece can't go where you are aiming. Empty when it can.
var problem: String = ""

var _tuning: Tuning
var _outpost: Outpost
var _view: ViewSwitch
var _ghost: MeshInstance3D
var _door_ghost: MeshInstance3D
var _look: StandardMaterial3D
var _square: Vector2i
var _spot: Vector2
var _aimed: bool = false
## Set while a freely placed wall piece is joined to the wall you aim at. R then swings it
## around that joint, or for a piece with more ends, changes which end meets it.
var _joined: bool = false
var _swing: float = 0.0
var _end: int = 0
var _facing: float = 0.0
## How the wall in hand goes on the grid square you aim at. Null for anything else.
var _plan: WallRun
## The square where you turned the piece yourself, so it stays the way you put it there.
var _turned_on := Vector2i(1 << 20, 0)
var _ghost_kind: StringName


func setup(tuning: Tuning, outpost: Outpost, view: ViewSwitch) -> void:
	_tuning = tuning
	_outpost = outpost
	_view = view
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_look = StandardMaterial3D.new()
	_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost = MeshInstance3D.new()
	_ghost.material_override = _look
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.visible = false
	add_child(_ghost)
	_door_ghost = MeshInstance3D.new()
	_door_ghost.mesh = Building.door_model()
	_door_ghost.material_override = _look
	_door_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.add_child(_door_ghost)


## Picks a piece to build. The same key again moves on to the next shape, if there are
## more shapes on it, or puts the piece away.
func choose(blueprint: Blueprint) -> void:
	if chosen != null and chosen in blueprint.shapes:
		blueprint = blueprint.shapes[(blueprint.shapes.find(chosen) + 1) % blueprint.shapes.size()]
	_pick(null if blueprint == chosen else blueprint)


## Moves to another shape of the piece in hand. False if it only comes in one.
func step_shape(steps: int) -> bool:
	for blueprint: Blueprint in _outpost.blueprints:
		if chosen != null and chosen in blueprint.shapes:
			_pick(blueprint.shapes[posmod(blueprint.shapes.find(chosen) + steps, blueprint.shapes.size())])
			return true
	return false


func _pick(blueprint: Blueprint) -> void:
	chosen = blueprint
	_swing = 0.0
	_end = 0
	_aim()
	choice_changed.emit(chosen)


func put_away() -> void:
	if chosen != null:
		_pick(null)


func turn() -> void:
	if _joined and Blueprint.ARMS[chosen.kind].size() > 2 or _joined and chosen.kind == Blueprint.WALL_CORNER:
		_end = (_end + 1) % Blueprint.ARMS[chosen.kind].size()
	elif _joined:
		_swing = wrapf(_swing + deg_to_rad(_tuning.free_turn_degrees), 0.0, TAU)
	elif free:
		angle = wrapf(angle + deg_to_rad(_tuning.free_turn_degrees), 0.0, TAU)
	else:
		# Carry on from the way it is shown. A corner filled in for you becomes a plain wall.
		if _plan != null and _plan.kind == chosen.kind:
			turns = _plan.turns
		turns = (turns + 1) % 4
		_turned_on = _square


## Swaps between the grid and free placing. The piece keeps facing the same way, or as near
## as the grid allows.
func toggle_free() -> void:
	free = not free
	if free:
		angle = turns * PI * 0.5
	else:
		turns = posmod(roundi(angle / (PI * 0.5)), 4)
	_aim()


## Builds at the spot being aimed at. Returns the reason if it can't.
func place() -> String:
	_aim()
	if not _aimed:
		return "Aim at the ground"
	if not problem.is_empty():
		return problem
	if free:
		_outpost.build_free(chosen, _spot, _facing)
		_swing = 0.0
		_end = 0
	elif _plan != null:
		_outpost.build_plan(_plan, _square)
	else:
		_outpost.build(chosen, _square, turns)
	built.emit()
	if not _outpost.state.can_afford(chosen):
		put_away()
	return ""


## The building under the crosshair or the mouse.
func building_aimed_at() -> Building:
	var hit := _cast(VerathPatch.LAYER_GROUND | VerathPatch.LAYER_SOLID, _tuning.build_reach)
	if hit.get("collider") is Building or hit.is_empty():
		return hit.get("collider") as Building
	return _outpost.gate_on(_view.camera.project_ray_origin(_view.aim_point()), hit["position"])


func _process(_delta: float) -> void:
	_aim()


func _aim() -> void:
	_plan = null
	_find_spot()
	_outpost.preview_plan(_plan if problem.is_empty() else null)
	if chosen == null:
		return
	var kind := _plan.kind if _plan != null else chosen.kind
	if kind != _ghost_kind:
		_ghost_kind = kind
		_ghost.mesh = Building.model_of(kind)
		_door_ghost.visible = kind == Blueprint.GATE


func _find_spot() -> void:
	_aimed = false
	_joined = false
	_ghost.visible = false
	problem = ""
	if chosen == null or (_view.blend > 0.0 and _view.blend < 1.0):
		return
	# Aim at the ground, unless an ore rock is under the crosshair: a drill sits on top of it.
	var hit := _cast(VerathPatch.LAYER_GROUND | VerathPatch.LAYER_SOLID, _tuning.build_reach)
	var rock := hit.get("collider") as Deposit
	# Placing freely, aiming at a building means "right up against it".
	var against := free and hit.get("collider") is Building
	if rock == null and not against:
		hit = _cast(VerathPatch.LAYER_GROUND, _tuning.build_reach)
	if hit.is_empty():
		return
	var spot: Vector3 = rock.global_position if rock != null else hit["position"]
	_aimed = true
	if free:
		_place_freely(Vector2(spot.x, spot.z), hit.get("collider") as Building)
		problem = _outpost.problem_with_free(chosen, _spot, _facing)
	else:
		_square = _outpost.snap(chosen, Vector2(spot.x, spot.z))
		_spot = chosen.center_of(_square)
		if chosen.is_wall():
			_plan = _outpost.plan_wall(chosen, _square, turns, _square == _turned_on)
			_facing = _plan.turns * PI * 0.5
			problem = _outpost.problem_with(_outpost.state.blueprint_for(_plan.kind), _square, _plan.turns)
			if problem.is_empty():
				problem = _outpost.problem_with_plan(_plan)
		else:
			_facing = turns * PI * 0.5
			problem = _outpost.problem_with(chosen, _square, turns)
	_look.albedo_color = FITS if problem.is_empty() else BLOCKED
	_ghost.visible = true
	_ghost.transform = Transform3D(Basis(Vector3.UP, -_facing), _outpost.spot_for(_spot))


## A wall piece joins the one end or side you aim at and nothing else. Anything else, or a
## wall out in the open, goes right where you aim.
func _place_freely(aim: Vector2, against: Building) -> void:
	_facing = angle
	if chosen.is_wall():
		var joint := _outpost.wall_joint(aim, against)
		if not joint.is_empty():
			_joined = true
			# The end that meets the joint has to point back the way it came.
			var arm := Vector2(Blueprint.ARMS[chosen.kind][_end])
			_facing = wrapf((-joint[1]).angle() - arm.angle() + _swing, 0.0, TAU)
			_spot = joint[0] - arm.rotated(_facing) * Blueprint.GRID * 0.5
			return
	_spot = _outpost.snug(chosen, aim, angle)


func _cast(layers: int, reach_on_foot: float) -> Dictionary:
	var camera := _view.camera
	var screen := _view.aim_point()
	var from := camera.project_ray_origin(screen)
	var reach := 500.0 if _view.overhead else reach_on_foot
	var query := PhysicsRayQueryParameters3D.create(from, from + camera.project_ray_normal(screen) * reach, layers)
	return get_world_3d().direct_space_state.intersect_ray(query)
