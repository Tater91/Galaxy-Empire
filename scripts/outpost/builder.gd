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
## The building you are aiming right at, when placing freely.
var _against: Building
var _swing: float = 0.0
var _end: int = 0
var _facing: float = 0.0
## How the wall in hand goes on the grid square you aim at. Null for anything else.
var _plan: WallRun
## The square where you turned the piece yourself, so it stays the way you put it there.
var _turned_on := Vector2i(1 << 20, 0)
var _ghost_kind: StringName
## The run being dragged out. Null until you have dragged past the first wall.
var run: WallDrag
var _dragging: bool = false
## Where the run starts and every corner locked since, on the grid or off it.
var _corners: Array[Vector2i] = []
var _corners_free: Array[Vector2] = []
var _drag_to: Vector2
var _run_ghosts: Array[MeshInstance3D] = []
var _blocked_look: StandardMaterial3D
## What the run was last worked out from, so it isn't done again every frame.
var _run_key: Array = []


func setup(tuning: Tuning, outpost: Outpost, view: ViewSwitch) -> void:
	_tuning = tuning
	_outpost = outpost
	_view = view
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_look = StandardMaterial3D.new()
	_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_blocked_look = _look.duplicate()
	_blocked_look.albedo_color = BLOCKED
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
	if _dragging:
		return true
	for blueprint: Blueprint in _outpost.blueprints:
		if chosen != null and chosen in blueprint.shapes:
			_pick(blueprint.shapes[posmod(blueprint.shapes.find(chosen) + steps, blueprint.shapes.size())])
			return true
	return false


func _pick(blueprint: Blueprint) -> void:
	stop_drag()
	chosen = blueprint
	_swing = 0.0
	_end = 0
	_aim()
	choice_changed.emit(chosen)


func put_away() -> void:
	if chosen != null:
		_pick(null)


func turn() -> void:
	if run != null:
		return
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
	stop_drag()
	free = not free
	if free:
		angle = turns * PI * 0.5
	else:
		turns = posmod(roundi(angle / (PI * 0.5)), 4)
	_aim()


## The button went down. A plain wall waits for you to let go, in case you drag out a run.
## Anything else goes in right away.
func press() -> String:
	_aim()
	if not _aimed or chosen.kind != Blueprint.WALL:
		return place()
	_dragging = true
	_corners = [_square]
	# Off the grid it starts at the wall end it joins, if there is one.
	_corners_free = [_outpost.wall_joint(_drag_to, _against)[0] if _joined else _spot]
	return ""


## The button came up. Returns the reason if nothing could be built.
func release() -> String:
	if not _dragging:
		return ""
	_run_key.clear()
	_aim()
	var finished := run
	stop_drag()
	if finished == null:
		return place()
	if finished.spots.is_empty():
		return finished.stopped
	_outpost.preview_plan(null)
	finished.build()
	built.emit()
	if not _outpost.state.can_afford(chosen):
		put_away()
	return ""


func dragging() -> bool:
	return _dragging


## Forgets the run without building it. False if there was none.
func stop_drag() -> bool:
	var was := _dragging
	_dragging = false
	run = null
	_run_key.clear()
	_show_run()
	return was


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
	# The button can come up without us hearing of it, such as when the window loses focus.
	if _dragging and not Input.is_action_pressed(&"dig") and not Input.is_action_just_released(&"dig"):
		stop_drag()
	if _dragging:
		_aim_run()
		if run != null:
			return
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


## Works out the run from where you pressed, through the locked corners, to where you aim.
func _aim_run() -> void:
	var hit := _cast(VerathPatch.LAYER_GROUND, _tuning.drag_reach)
	if not hit.is_empty():
		_drag_to = Vector2(hit["position"].x, hit["position"].z)
	var points: Array = []
	if free:
		points = _corners_free.duplicate()
		var end := _free_end()
		if end.distance_to(points[-1]) > Blueprint.GRID * 0.5:
			points.append(end)
	else:
		points = _corners.duplicate()
		var way := chosen.square_at(_drag_to) - _corners[-1]
		# Along whichever way of the grid you dragged furthest.
		way = Vector2i(way.x, 0) if absi(way.x) >= absi(way.y) else Vector2i(0, way.y)
		if way != Vector2i.ZERO:
			points.append(_corners[-1] + way)
	if points.size() < 2:
		if run != null:
			run = null
			_run_key.clear()
			_show_run()
		return
	var key: Array = [points, _outpost.state.plates, _outpost.buildings.size()]
	if key == _run_key:
		return
	_run_key = key
	run = WallDrag.new(_outpost, chosen)
	if free:
		run.anywhere(points, _tuning.drag_longest)
	else:
		run.on_grid(points, _tuning.drag_longest)
	_show_run()


## Where a stretch ends off the grid: on the start of the run or an open wall end if you
## aim close to one, otherwise where you aim, straightened if it is nearly on a 45.
func _free_end() -> Vector2:
	var last := _corners_free[-1]
	if _corners_free.size() > 2 and _drag_to.distance_to(_corners_free[0]) < _tuning.wall_end_reach:
		return _corners_free[0]
	var joint := _outpost.wall_joint(_drag_to, null)
	if not joint.is_empty() and joint[0].distance_to(last) > Blueprint.GRID * 0.5:
		return joint[0]
	var way := _drag_to - last
	var straight := snappedf(way.angle(), PI * 0.25)
	if absf(angle_difference(way.angle(), straight)) < deg_to_rad(_tuning.drag_straightens_within):
		return last + Vector2.from_angle(straight) * way.length()
	return _drag_to


## Locks the run where it ends now, and carries on from there in a new direction.
## Returns the reason if it can't.
func lock_corner() -> String:
	_aim()
	if run == null:
		return "Drag out a wall first"
	if not run.stopped.is_empty():
		return run.stopped
	var points: Array = _run_key[0]
	if free:
		_corners_free.assign(points)
	else:
		_corners.assign(points)
	return ""


## See-through walls for the whole run, and a red one where it has to end early.
func _show_run() -> void:
	var wanted := 0
	if run != null:
		_ghost.visible = false
		_outpost.preview_plan(run.bends)
		wanted = run.spots.size()
		for i: int in wanted:
			var kind := Blueprint.WALL if run.plans.is_empty() else run.plans[i].kind
			_place_ghost(i, kind, run.spots[i], run.angles[i], _look)
		_look.albedo_color = FITS
		if not run.stopped.is_empty():
			_place_ghost(wanted, Blueprint.WALL, run.stopped_at, run.stopped_angle, _blocked_look)
			wanted += 1
	for i: int in range(wanted, _run_ghosts.size()):
		_run_ghosts[i].visible = false


func _place_ghost(index: int, kind: StringName, spot: Vector2, facing: float, look: Material) -> void:
	if index == _run_ghosts.size():
		var ghost := MeshInstance3D.new()
		ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ghost)
		_run_ghosts.append(ghost)
	var each := _run_ghosts[index]
	if each.get_meta(&"kind", &"") != kind:
		each.set_meta(&"kind", kind)
		each.mesh = Building.model_of(kind)
	each.material_override = look
	each.visible = true
	each.transform = Transform3D(Basis(Vector3.UP, -facing), _outpost.spot_for(spot))


func _find_spot() -> void:
	_aimed = false
	_joined = false
	_against = null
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
	if not _dragging:
		_drag_to = Vector2(spot.x, spot.z)
	if free:
		_against = hit.get("collider") as Building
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
