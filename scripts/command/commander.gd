class_name Commander
extends Node3D
## Overhead clicks: left picks a unit, right tells it where to go.

signal picked(drone: Drone)
signal ordered(drone: Drone)

var units: Array[Drone] = []
var chosen: Drone

var _tuning: Tuning
var _view: ViewSwitch
var _marker: Marker


func setup(tuning: Tuning, view: ViewSwitch) -> void:
	_tuning = tuning
	_view = view
	_marker = Marker.new()
	_marker.add_to_group(VerathPatch.LOOPS)
	add_child(_marker)


func add_unit(drone: Drone) -> void:
	units.append(drone)
	drone.arrived.connect(func() -> void:
		if chosen == drone:
			_marker.visible = false)


func pick_at(screen_spot: Vector2) -> void:
	var best: Drone = null
	var best_distance := _tuning.pick_radius
	for drone: Drone in units:
		if _view.camera.is_position_behind(drone.global_position):
			continue
		var distance := _view.camera.unproject_position(drone.global_position).distance_to(screen_spot)
		if distance < best_distance:
			best = drone
			best_distance = distance
	_choose(best)


func order_at(screen_spot: Vector2) -> void:
	if chosen == null:
		return
	var from := _view.camera.project_ray_origin(screen_spot)
	var toward := from + _view.camera.project_ray_normal(screen_spot) * 500.0
	var query := PhysicsRayQueryParameters3D.create(from, toward, VerathPatch.LAYER_GROUND)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	_marker.show_at(chosen.order_move(hit["position"]))
	ordered.emit(chosen)


func _choose(drone: Drone) -> void:
	if chosen != null:
		chosen.selected = false
	chosen = drone
	_marker.visible = false
	if drone == null:
		return
	drone.selected = true
	if drone.has_order:
		_marker.show_at(drone.order_spot)
	picked.emit(drone)
