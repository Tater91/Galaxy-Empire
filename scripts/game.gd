class_name Game
extends Node3D
## Stage 1: walk around Verath, lift the camera, send a drone, drop back in.

enum Step { WALK, LIFT, PICK, SEND, DROP, DONE }

const TASKS: Dictionary[Step, String] = {
	Step.WALK: "Look around with the mouse and walk with W A S D",
	Step.LIFT: "Press Tab to lift the camera",
	Step.PICK: "Left-click the white drone",
	Step.SEND: "Right-click the ground to send it somewhere",
	Step.DROP: "Press Tab again to drop back into your body",
	Step.DONE: "That's the whole test. Switch back and forth as much as you like.",
}
const WALK_FAR_ENOUGH: float = 8.0

@export var tuning: Tuning

var step: Step = Step.WALK
var settings: Settings = Settings.new()

@onready var world: VerathPatch = $World
@onready var player: Player = $Player
@onready var view: ViewSwitch = $View
@onready var commander: Commander = $Commander
@onready var drone: Drone = $Drone
@onready var hud: Hud = $Hud


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for part: Node in [world, player, view, commander, drone]:
		part.process_mode = Node.PROCESS_MODE_PAUSABLE
	Controls.register()
	settings.lift_time = tuning.lift_time
	settings.load_from_disk()
	world.build(tuning)
	player.setup(tuning, settings)
	player.position = world.on_ground(0, 12) + Vector3(0, 0.1, 0)
	player.reset_physics_interpolation()
	view.setup(tuning, settings, player, world)
	drone.setup(tuning, world, world.on_ground(5, -1))
	drone.reset_physics_interpolation()
	commander.setup(tuning, view)
	commander.add_unit(drone)
	hud.setup(settings)
	hud.show_view(false)
	hud.show_task(TASKS[step])
	view.view_changed.connect(_on_view_changed)
	commander.picked.connect(func(_drone: Drone) -> void: _finish_step(Step.PICK))
	commander.ordered.connect(func(_drone: Drone) -> void: _finish_step(Step.SEND))
	hud.resumed.connect(_set_paused.bind(false))
	hud.quit_asked.connect(func() -> void: get_tree().quit())
	_update_mouse()


func _process(_delta: float) -> void:
	if step == Step.WALK and player.walked > WALK_FAR_ENOUGH:
		_finish_step(Step.WALK)
	var doing := "on the move" if drone.has_order else "holding position"
	hud.show_status("Drone: %s" % doing)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"menu"):
		_set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()
		return
	if get_tree().paused:
		return
	if event.is_action_pressed(&"switch_view"):
		view.toggle()
		get_viewport().set_input_as_handled()
	elif view.overhead:
		_overhead_input(event)
	elif event is InputEventMouseMotion:
		player.look((event as InputEventMouseMotion).screen_relative)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		_set_paused(true)


func _overhead_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"find_me"):
		view.find_player()
		return
	var click := event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	match click.button_index:
		MOUSE_BUTTON_LEFT:
			commander.pick_at(click.position)
		MOUSE_BUTTON_RIGHT:
			commander.order_at(click.position)
		MOUSE_BUTTON_WHEEL_UP:
			view.zoom(-1.0)
		MOUSE_BUTTON_WHEEL_DOWN:
			view.zoom(1.0)


func _on_view_changed(overhead: bool) -> void:
	hud.show_view(overhead)
	drone.from_above = overhead
	_update_mouse()
	if overhead:
		_finish_step(Step.WALK)
	_finish_step(Step.LIFT if overhead else Step.DROP)


## Moves the on-screen task along, but only when it is the one being asked for.
func _finish_step(done: Step) -> void:
	if done != step:
		return
	step = (step + 1) as Step
	hud.show_task(TASKS[step])


func _set_paused(paused: bool) -> void:
	if get_tree().paused and not paused:
		settings.save_to_disk()
	get_tree().paused = paused
	hud.show_menu(paused)
	_update_mouse()


func _update_mouse() -> void:
	var free := get_tree().paused or view.overhead
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if free else Input.MOUSE_MODE_CAPTURED
