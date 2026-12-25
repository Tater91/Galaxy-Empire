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
## Why the piece can't go where you are aiming. Empty when it can.
var problem: String = ""

var _tuning: Tuning
var _outpost: Outpost
var _view: ViewSwitch
var _ghost: MeshInstance3D
var _look: StandardMaterial3D
var _square: Vector2i
var _aimed: bool = false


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


## Picks a piece to build. Picking the same one again puts it away.
func choose(blueprint: Blueprint) -> void:
	chosen = null if blueprint == chosen else blueprint
	if chosen != null:
		_ghost.mesh = Building.model_of(chosen.kind, 0, [])
	_aim()
	choice_changed.emit(chosen)


func put_away() -> void:
	if chosen != null:
		choose(chosen)


func turn() -> void:
	turns = (turns + 1) % 4


## Builds at the spot being aimed at. Returns the reason if it can't.
func place() -> String:
	_aim()
	if not _aimed:
		return "Aim at the ground"
	if not problem.is_empty():
		return problem
	_outpost.build(chosen, _square, turns)
	built.emit()
	if not _outpost.state.can_afford(chosen):
		put_away()
	return ""


## The building under the crosshair or the mouse.
func building_aimed_at() -> Building:
	var hit := _cast(VerathPatch.LAYER_GROUND | VerathPatch.LAYER_SOLID, _tuning.build_reach)
	return hit.get("collider") as Building


func _process(_delta: float) -> void:
	_aim()


func _aim() -> void:
	_aimed = false
	_ghost.visible = false
	problem = ""
	if chosen == null or (_view.blend > 0.0 and _view.blend < 1.0):
		return
	# Aim at the ground, unless an ore rock is under the crosshair: a drill sits on top of it.
	var hit := _cast(VerathPatch.LAYER_GROUND | VerathPatch.LAYER_SOLID, _tuning.build_reach)
	var rock := hit.get("collider") as Deposit
	if rock == null:
		hit = _cast(VerathPatch.LAYER_GROUND, _tuning.build_reach)
	if hit.is_empty():
		return
	var spot: Vector3 = rock.global_position if rock != null else hit["position"]
	_aimed = true
	_square = _outpost.snap(chosen, Vector2(spot.x, spot.z))
	problem = _outpost.problem_with(chosen, _square)
	_look.albedo_color = FITS if problem.is_empty() else BLOCKED
	_ghost.visible = true
	_ghost.transform = Transform3D(Basis(Vector3.UP, -turns * PI * 0.5), _outpost.spot_for(chosen.center_of(_square)))


func _cast(layers: int, reach_on_foot: float) -> Dictionary:
	var camera := _view.camera
	var screen := get_viewport().get_mouse_position() if _view.overhead else get_viewport().get_visible_rect().size * 0.5
	var from := camera.project_ray_origin(screen)
	var reach := 500.0 if _view.overhead else reach_on_foot
	var query := PhysicsRayQueryParameters3D.create(from, from + camera.project_ray_normal(screen) * reach, layers)
	return get_world_3d().direct_space_state.intersect_ray(query)
