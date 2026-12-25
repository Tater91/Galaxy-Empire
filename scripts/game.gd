class_name Game
extends Node3D
## Ties everything together: input, the on-screen tasks, pausing and saving.
## Stage 1 is the camera switch. Stage 2 is mining, the smelter, building and saving.
## Stage 3 is The Remnant: guns, defense and their outpost across the map. Its mood and your
## fighting drones are not in yet.

enum Step { WALK, LIFT, PICK, SEND, DROP, SCAN, DIG, SMELTER, LOAD, DRILL, WALLS, GUNS, CALL, FIGHT, TURRET, NEIGHBOR, GLOBE, FAR, DONE }

## How far the Remnant outpost stays from you and your buildings when it first goes up.
const POST_KEEPS_OFF: float = 45.0

const TASKS: Dictionary[Step, String] = {
	Step.WALK: "Look around with the mouse and walk with W A S D",
	Step.LIFT: "Press Tab to lift the camera",
	Step.PICK: "Left-click the white drone",
	Step.SEND: "Right-click the ground to send it somewhere",
	Step.DROP: "Press Tab again to drop back into your body",
	Step.SCAN: "Press C to scan for ore",
	Step.DIG: "Follow an orange mark to an ore rock. Stand close and hold left-click to dig 20 ore",
	Step.SMELTER: "Press 1, aim at flat ground near an ore rock, and left-click to build a smelter",
	Step.LOAD: "Dig more ore. Press E at the smelter to load it, and again to take plates",
	Step.DRILL: "Get 12 plates, press 2, and put a drill on an ore rock near the smelter",
	Step.WALLS: "The drill does your digging now. Press Tab, then 3, and build 6 walls",
	Step.GUNS: "Time for the guns. On foot, press Q to swap the drill for your rifle",
	Step.CALL: "Press G to call in Remnant Scouts. Q again takes out the launcher",
	Step.FIGHT: "Shoot them down. Keep moving, use walls for cover, and watch behind you",
	Step.TURRET: "Put up a turret with 5 (15 plates) to watch your base",
	Step.NEIGHBOR: "A Remnant outpost stands under a red light. Bring its core down",
	Step.GLOBE: "That was only one corner of the planet. Press M to see all of it",
	Step.FAR: "The Remnant holds The Old Watch. Go there and bring down that core too",
	Step.DONE: "Keep growing your outpost. G calls a practice raid",
}
const WALLS_WANTED: int = 6
## Laps from the middle before everything is brought back.
const COME_BACK_AFTER: float = 3.0
const WALK_FAR_ENOUGH: float = 8.0

@export var tuning: Tuning
@export var save_path: String = "user://outpost.json"
## The number the planet's zones are laid out from. 0 picks a new one for each new game.
@export var land: int = 0

var step: Step = Step.WALK
var settings: Settings = Settings.new()

@onready var world: VerathPatch = $World
@onready var player: Player = $Player
@onready var view: ViewSwitch = $View
@onready var commander: Commander = $Commander
@onready var drone: Drone = $Drone
@onready var outpost: Outpost = $Outpost
@onready var builder: Builder = $Builder
@onready var hand_drill: HandDrill = $HandDrill
@onready var sounds: Sounds = $Sounds
@onready var fight: Fight = $Fight
@onready var raid: Raid = $Raid
@onready var post: RemnantPost = $RemnantPost
@onready var far_post: RemnantPost = $FarPost
@onready var posts: Array[RemnantPost] = [post, far_post]
@onready var arms: Arms = $Arms
@onready var fight_hud: FightHud = $Hud/FightHud
@onready var scanner: Scanner = $Scanner
@onready var scan_hud: ScanHud = $Hud/ScanHud
@onready var test_list: TestList = $Hud/TestList
@onready var mini_map: MiniMap = $Hud/MiniMap
@onready var globe: GlobeMap = $Hud/GlobeMap
@onready var hud: Hud = $Hud

var facts: MapFacts
## The zone you are in.
var zone: int = Zones.HOME

var _since_save: float = 0.0
## For the line about speed in the log.
var _frames: int = 0
var _frames_for: float = 0.0
var _slowest: float = 0.0
var _repair_sound_in: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for part: Node in [world, player, view, commander, drone, outpost, builder, hand_drill, sounds, fight, raid, post, far_post, arms, scanner]:
		part.process_mode = Node.PROCESS_MODE_PAUSABLE
	Controls.register()
	settings.lift_time = tuning.lift_time
	settings.load_from_disk()
	_pick_land()
	world.build(tuning, land)
	player.setup(tuning, settings)
	player.position = world.on_ground(0, 12) + Vector3(0, 0.1, 0)
	player.reset_physics_interpolation()
	view.setup(tuning, settings, player, world)
	drone.setup(tuning, world, world.on_ground(5, -1))
	drone.reset_physics_interpolation()
	commander.setup(tuning, view)
	commander.add_unit(drone)
	outpost.setup(tuning, world, player, land)
	builder.setup(tuning, outpost, view)
	hand_drill.setup(tuning, outpost, view)
	sounds.setup()
	Sounds.set_volume(settings.volume)
	fight.setup(tuning, world, player, outpost, sounds)
	raid.setup(tuning, world, player, outpost, fight)
	for each: RemnantPost in posts:
		each.setup(tuning, world, player, outpost, fight)
	arms.setup(tuning, view, player, fight, hand_drill)
	scanner.setup(tuning)
	scanner.add_source(outpost.ore_finds)
	_load_game()
	_place_post(post, world.post_spots(false))
	_place_post(far_post, world.post_spots(true))
	world.gather(player.position)
	facts = MapFacts.new(world, player, view, outpost, fight, posts)
	mini_map.setup(facts, player, view, drone, scanner)
	globe.setup(facts, player)
	zone = Zones.at(Vector2(player.position.x, player.position.z))
	scan_hud.setup(scanner, player, view)
	test_list.setup()
	fight_hud.setup(tuning, player, arms, fight, raid, posts, view)
	hud.setup(settings, outpost.blueprints)
	hud.show_view(false)
	_show_task()
	view.view_changed.connect(_on_view_changed)
	commander.picked.connect(func(_drone: Drone) -> void: _finish_step(Step.PICK))
	commander.ordered.connect(func(_drone: Drone) -> void: _finish_step(Step.SEND))
	hud.resumed.connect(_set_paused.bind(false))
	hud.quit_asked.connect(_quit)
	hud.start_over_asked.connect(_start_over)
	player.hurt.connect(func(_from: Vector3) -> void: sounds.play(&"hurt", -2.0))
	player.went_down.connect(_let_go)
	player.woke_up.connect(func() -> void: player.wake_at(Loop.near(outpost.wake_spot(), world.center)))
	fight.cleared.connect(_on_fight_cleared)
	for each: RemnantPost in posts:
		each.seen.connect(_on_post_seen.bind(each))
		each.about_to_rouse.connect(save_game)
		each.roused.connect(_on_post_roused)
		each.calmed.connect(_on_post_calmed)
		each.fell.connect(_on_post_fell)
	raid.about_to_start.connect(save_game)
	raid.wave_started.connect(_on_wave_started)
	raid.wave_cleared.connect(_on_wave_cleared)
	raid.won.connect(_on_raid_won)
	raid.lost.connect(_on_raid_lost)
	scanner.finished.connect(_on_scan_finished)
	_update_mouse()


func _process(delta: float) -> void:
	if step == Step.WALK and player.walked > WALK_FAR_ENOUGH:
		_finish_step(Step.WALK)
	while step < Step.DONE and _outpost_step_done():
		_finish_step(step)
	var status := "Ore: %d\nPlates: %d\nIn hand: %s\nHelper drone: %s" % [outpost.state.ore, outpost.state.plates, Arms.NAMES[arms.tool], _drone_words()]
	if fight.active:
		status += "\nRaiders left: %d" % fight.raiders.size()
	hud.show_status(status)
	hud.show_choice(builder.chosen, outpost.state, builder.free, builder.dragging())
	hud.show_prompt(_prompt())
	var pricing := builder.run != null and view.overhead and not get_tree().paused
	hud.show_tag(builder.run.words() if pricing else "", view.aim_point())
	if get_tree().paused:
		return
	_frames += 1
	_frames_for += delta
	# Not the first moments, when everything is still loading.
	if _frames_for > 3.0:
		_slowest = maxf(_slowest, delta)
	facts.update(delta)
	_repair(delta)
	_travel()
	_since_save += delta
	if _since_save >= tuning.autosave_every:
		save_game()


## Leaves the frame rate in the log, so it can be read after playing.
func _log_speed() -> void:
	if _frames_for > 0.0:
		print("Frames: %.0f a second on average over %.0f s, longest %.0f ms" % [_frames / _frames_for, _frames_for, _slowest * 1000.0])


func _physics_process(_delta: float) -> void:
	world.cross_pole(player, view)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_released(&"dig"):
		_let_go()
		if builder.dragging():
			hud.show_note(builder.release())
	if event.is_action_released(&"turn_camera"):
		view.stop_turning()
	if globe.visible and _globe_input(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"menu"):
		_set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()
		return
	if get_tree().paused:
		return
	if event.is_action_pressed(&"switch_view"):
		view.toggle()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"globe"):
		_show_globe(true)
	elif event.is_action_pressed(&"test_list"):
		test_list.visible = not test_list.visible
	elif event.is_action_pressed(&"call_fight"):
		_call_fight()
	elif event.is_action_pressed(&"scan"):
		_scan()
	elif player.down and not view.overhead:
		_look_input(event)
	elif _building_input(event):
		get_viewport().set_input_as_handled()
	elif view.overhead:
		_overhead_input(event)
	elif event.is_action_pressed(&"dig"):
		hand_drill.digging = arms.tool == Arms.Tool.DRILL
		arms.firing = arms.tool != Arms.Tool.DRILL
	elif event.is_action_pressed(&"use"):
		_use()
	elif event.is_action_pressed(&"next_tool"):
		arms.swap(1)
	else:
		_look_input(event)


## The globe takes the mouse. Walking still works, so you can check it on the move.
## True if the event was used up.
func _globe_input(event: InputEvent) -> bool:
	if event.is_action_pressed(&"globe") or event.is_action_pressed(&"menu"):
		_show_globe(false)
	elif event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
			globe.spin((event as InputEventMouseMotion).relative)
	elif event.is_action_released(&"dig") or event.is_action_released(&"turn_camera"):
		return false
	return true


func _show_globe(on: bool) -> void:
	if on:
		_let_go()
		builder.stop_drag()
		view.stop_turning()
		globe.open()
		_finish_step(Step.GLOBE)
	else:
		globe.visible = false
	_update_mouse()


## Says which zone you walk into and when you have gone all the way around. Brings everything
## back toward the middle of the numbers now and then: far out, positions lose their precision.
func _travel() -> void:
	var here := Zones.at(Vector2(player.position.x, player.position.z))
	if here != zone:
		zone = here
		if not fight.active and not player.down:
			hud.show_note("%s\n%s" % [Zones.name_of(zone), MapFacts.HOLDER_WORDS[facts.holders[zone]]], 4.0)
	if maxf(absf(player.trip.x), absf(player.trip.y)) >= Loop.size:
		player.trip = Vector2.ZERO
		player.trip_turned = false
		sounds.play(&"found", -8.0)
		hud.show_note("You walked all the way around Verath", 7.0)
	var out := view.camera.global_position
	var laps := Vector3(roundf(out.x / Loop.size), 0, 0)
	if absf(laps.x) >= COME_BACK_AFTER and not fight.active and not raid.counting():
		come_back(-laps * Loop.size)


## Moves everything a whole number of laps at once, which looks like nothing at all.
func come_back(by: Vector3) -> void:
	player.position += by
	player.reset_physics_interpolation()
	view.shift(by)
	world.gather(view.camera.global_position)


func _look_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		player.look((event as InputEventMouseMotion).screen_relative)
	var click := event as InputEventMouseButton
	if click != null and click.pressed and not player.down:
		if click.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			arms.swap(1)
		elif click.button_index == MOUSE_BUTTON_WHEEL_UP:
			arms.swap(-1)


## Stops digging and shooting.
func _let_go() -> void:
	hand_drill.digging = false
	arms.firing = false


## Before you have a turret, G is a practice fight. With one, it calls a raid, or skips the
## wait for the next wave. Saves first, so quitting halfway through puts you back to just before it.
func _call_fight() -> void:
	if fight.active:
		return
	if raid.counting():
		raid.skip_wait()
		return
	if outpost.state.count(Blueprint.TURRET) > 0:
		_call_raid()
		return
	save_game()
	fight.start(tuning.scouts_called, 0, fight.far_spot())
	sounds.play(&"alarm", -6.0)
	hud.show_note("%d Remnant Scouts are coming. The yellow mark shows where from" % tuning.scouts_called)


## From above, the drone you picked does the scanning. Otherwise it starts from your body.
func _scan() -> void:
	var by_drone := view.overhead and commander.chosen != null
	if player.down and not by_drone:
		return
	if scanner.scan(commander.chosen.global_position if by_drone else player.global_position):
		sounds.play(&"scan", -10.0)
	else:
		hud.show_note("The scanner is charging")


func _on_scan_finished(count: int, nearest: OreFind) -> void:
	facts.scanned(scanner.start, tuning.scan_range)
	if count == 0:
		hud.show_note("No ore within %d m. Move and scan again" % roundi(tuning.scan_range))
		return
	sounds.play(&"found", -10.0)
	var places := "1 place" if count == 1 else "%d places" % count
	hud.show_note("Ore in %s. The closest is %d m away" % [places, roundi(scanner.start.distance_to(nearest.spot))])


func _call_raid() -> void:
	if outpost.state.count(Blueprint.SMELTER) == 0:
		hud.show_note("Build a smelter first. It's what they come for")
		return
	raid.begin(tuning.raid_call_time)
	_show_task()
	sounds.play(&"horn", -3.0)
	hud.show_note("You called a raid. The red beam marks where they land", 5.0)


## Practice fights only. A raid has its own say about its waves.
func _on_fight_cleared() -> void:
	if raid.running() or raid.phase != Raid.Phase.QUIET:
		return
	sounds.play(&"clear", -6.0)
	hud.show_note("All clear")
	save_game()


func _on_post_seen(which: RemnantPost) -> void:
	if not which.angry:
		hud.show_note("A Remnant outpost. Its guards leave you alone\nuntil you come close or shoot", 6.0)


func _on_post_roused() -> void:
	sounds.play(&"alarm", -6.0)
	hud.show_note("The guards are after you. Get far away and they go home", 5.0)


func _on_post_calmed() -> void:
	hud.show_note("The guards gave up and went home", 4.0)
	save_game()


func _on_post_fell(machines_left: int) -> void:
	sounds.play(&"horn", -3.0)
	if machines_left == 0:
		hud.show_note("The outpost is gone, and so are its machines", 7.0)
		save_game()
		return
	raid.join_attack()
	var machines := "1 machine is" if machines_left == 1 else "%d machines are" % machines_left
	hud.show_note("The outpost is gone. %s left, with nothing to guard.\nThey are coming for you and your smelter" % machines, 9.0)


func _on_wave_started(number: int) -> void:
	sounds.play(&"alarm", -6.0)
	if tuning.raid_breakers[number - 1] > 0:
		hud.show_note("Wave %d, with a Breaker! Bullets bounce off it. Use the launcher,\nor get behind it and shoot the glowing core on its back" % number, 9.0)
	else:
		hud.show_note("Wave %d of %d is here" % [number, raid.waves()], 4.0)


func _on_wave_cleared(number: int) -> void:
	sounds.play(&"clear", -6.0)
	hud.show_note("Wave %d is done. Hold H at a damaged building to repair it, for ore or plates.\nThe next wave lands at the new red beam" % number, 7.0)


func _on_raid_won() -> void:
	sounds.play(&"clear", -3.0)
	hud.show_note("You held. The Remnant pulls back", 7.0)
	save_game()


func _on_raid_lost(plates_taken: int) -> void:
	sounds.play(&"horn", -3.0)
	hud.show_note("That was your last smelter. The Remnant took your %d plates and left.\nEverything still standing is yours. Build a new smelter to get going again" % plates_taken, 9.0)
	_show_task()
	save_game()


func _show_task() -> void:
	hud.show_task(TASKS[step])


## What the drone is up to, and how to give it something to do.
func _drone_words() -> String:
	if drone.has_order:
		return "on its way"
	if not view.overhead:
		return "waiting (Tab, then send it)"
	return "picked (right-click the ground)" if commander.chosen == drone else "waiting (left-click it)"


## Hold the key while looking at something damaged. On foot only.
func _repair(delta: float) -> void:
	_repair_sound_in -= delta
	if view.blend > 0.0 or player.down or not Input.is_action_pressed(&"repair"):
		return
	var building := hand_drill.looking_at(tuning.use_reach) as Building
	if building != null and outpost.repair(building, tuning.repair_per_second * delta) and _repair_sound_in <= 0.0:
		_repair_sound_in = 0.25
		sounds.play(&"repair", -12.0)


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_set_paused(true)
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()
		_log_speed()


## Writes the outpost to disk. The game keeps running either way. Not during a fight:
## the save from just before it is the one to come back to.
func save_game() -> void:
	_since_save = 0.0
	if fight.active or raid.running():
		return
	var result := SaveFile.write(save_path, {
		"step": Step.keys()[step],
		"planet": [Loop.size, Loop.pole],
		"land": land,
		"player": [Loop.home(player.position).x, player.position.y, Loop.home(player.position).z],
		"trip": [player.trip.x, player.trip.y],
		"trip_turned": player.trip_turned,
		"look": [player.look_yaw, player.look_pitch],
		"drone": [Loop.home(drone.position).x, Loop.home(drone.position).z],
		"drone_order": [Loop.home(drone.order_spot).x, Loop.home(drone.order_spot).z] if drone.has_order else [],
		"fights_won": fight.fights_won,
		"raid": raid.to_save(),
		"post": post.to_save(),
		"far_post": far_post.to_save(),
		"outpost": outpost.state.to_save(),
		"found": scanner.found.keys(),
	})
	if result != OK:
		push_warning("Could not save: %s" % error_string(result))
		hud.show_note("Could not save the game (%s)" % error_string(result))


## A saved game keeps its land. Saves from before that was a choice all get the same one.
func _pick_land() -> void:
	var data := SaveFile.read(save_path)
	if not data.is_empty():
		land = SaveFile.whole(data, "land") if data.has("land") else tuning.world_seed
	elif land == 0:
		land = randi_range(1, 999999)


func _load_game() -> void:
	var data := SaveFile.read(save_path)
	if data.is_empty():
		return
	# The land away from home was laid out differently before the planet became a true globe.
	var planet := SaveFile.numbers(data, "planet")
	var same_land := planet.size() == 2 and planet[0] == Loop.size and planet[1] == Loop.pole
	var step_name := str(data.get("step"))
	# The task that was here before the Remnant had an outpost.
	step = Step.NEIGHBOR if step_name == "HOLD" else maxi(0, Step.keys().find(step_name)) as Step
	fight.fights_won = SaveFile.whole(data, "fights_won")
	# Saves from before the guns existed had finished every task there was.
	if step == Step.DONE and fight.fights_won == 0:
		step = Step.GUNS
	var at := SaveFile.numbers(data, "player")
	if at.size() == 3:
		var ground := world.on_ground(at[0], at[2])
		if not same_land:
			ground = world.clear_spot(Vector3(at[0], 0, clampf(at[2], -Loop.ice, Loop.ice)), Player.RADIUS)
		player.position = Vector3(ground.x, maxf(at[1], ground.y) + 0.05, ground.z)
		player.reset_physics_interpolation()
	var trip := SaveFile.numbers(data, "trip")
	if trip.size() == 2:
		player.trip = Vector2(trip[0], trip[1])
		player.trip_turned = data.get("trip_turned") == true
	var look := SaveFile.numbers(data, "look")
	if look.size() == 2:
		player.look_yaw = look[0]
		player.look_pitch = clampf(look[1], -Player.LOOK_LIMIT, Player.LOOK_LIMIT)
	# Before the outpost, or the turrets coming back would count as the first one ever built.
	var raid_data: Variant = data.get("raid")
	if raid_data is Dictionary:
		raid.load_save(raid_data as Dictionary)
	var saved: Variant = data.get("outpost")
	if saved is Dictionary:
		if not same_land:
			# Home's rocks are where they were. The others are new ones.
			var rocks := SaveFile.numbers(saved as Dictionary, "deposits")
			(saved as Dictionary)["deposits"] = rocks.slice(0, outpost.home_deposits)
		outpost.load_save(saved as Dictionary)
	# After your buildings, so its guards find room around them.
	for key: String in ["post", "far_post"]:
		var post_data: Variant = data.get(key)
		if post_data is Dictionary:
			if key == "far_post" and not same_land:
				(post_data as Dictionary).erase("at")
			(post if key == "post" else far_post).load_save(post_data as Dictionary)
	# Saves from before there was one, or before there were two, had finished every task.
	if step == Step.DONE and not post.fallen:
		step = Step.TURRET
	elif step == Step.DONE and not far_post.fallen:
		step = Step.GLOBE
	var found: Variant = data.get("found")
	if found is Array:
		for id: Variant in found as Array:
			scanner.found[str(id)] = true
	var drone_at := SaveFile.numbers(data, "drone")
	if drone_at.size() == 2:
		drone.position = world.on_ground(drone_at[0], drone_at[1]) + Vector3(0, tuning.drone_hover_height, 0)
		drone.reset_physics_interpolation()
	var order := SaveFile.numbers(data, "drone_order")
	if order.size() == 2:
		drone.order_move(world.on_ground(order[0], order[1]))


## Finds a Remnant outpost its place the first time, well away from you and what you built.
func _place_post(which: RemnantPost, spots: Array[Vector3]) -> void:
	if which.standing or which.fallen:
		return
	if spots.is_empty():
		push_warning("No room for the Remnant outpost")
		return
	for spot: Vector3 in spots:
		if Loop.flat(spot, player.position).length() > POST_KEEPS_OFF and outpost.nearest_building(spot) > POST_KEEPS_OFF:
			which.stand(spot)
			return
	which.stand(spots[0])


func _start_over() -> void:
	var result := SaveFile.set_aside(save_path)
	if result != OK:
		hud.show_note("Could not start over (%s)" % error_string(result))
		return
	get_tree().paused = false
	get_tree().reload_current_scene()


func _quit() -> void:
	settings.save_to_disk()
	save_game()
	_log_speed()
	get_tree().quit()


## Number keys, turning, placing and taking down work the same in both views.
## True if the event was used up.
func _building_input(event: InputEvent) -> bool:
	for i: int in outpost.blueprints.size():
		if event.is_action_pressed(StringName("build_%d" % (i + 1))):
			_let_go()
			builder.choose(outpost.blueprints[i])
			return true
	if event.is_action_pressed(&"remove_piece"):
		var building := builder.building_aimed_at()
		if building != null:
			_take_down(building)
		return true
	if builder.chosen == null:
		return false
	if event.is_action_pressed(&"free_place"):
		builder.toggle_free()
		return true
	# While dragging, the turn key locks a corner instead.
	if builder.dragging() and event.is_action(&"rotate_piece"):
		if event.is_pressed() and not event.is_echo():
			var trouble := builder.lock_corner()
			hud.show_note(trouble)
			if trouble.is_empty():
				sounds.play(&"swap", -8.0)
		return true
	# Placing freely, holding the key keeps it turning.
	if event.is_action_pressed(&"rotate_piece", builder.free):
		builder.turn()
		return true
	var click := event as InputEventMouseButton
	if click == null or not click.pressed:
		return false
	if click.button_index == MOUSE_BUTTON_LEFT:
		hud.show_note(builder.press())
		return true
	if click.button_index == MOUSE_BUTTON_RIGHT:
		# During a drag it only drops the run, and the wall stays in hand.
		if not builder.stop_drag():
			builder.put_away()
		return true
	return _wheel_shape(click)


## The wheel changes the shape of the wall in hand. From above it would zoom, so there Ctrl
## and the wheel still does, and so does the wheel while it is held in to turn the camera.
func _wheel_shape(click: InputEventMouseButton) -> bool:
	if view.turning or (view.overhead and click.ctrl_pressed):
		return false
	if click.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		return builder.step_shape(1)
	if click.button_index == MOUSE_BUTTON_WHEEL_UP:
		return builder.step_shape(-1)
	return false


func _take_down(building: Building) -> void:
	var state := outpost.state
	if raid.running() and building.state.kind == Blueprint.SMELTER and state.count(Blueprint.SMELTER) == 1:
		hud.show_note("Not your last smelter, not in the middle of a raid")
		return
	var damaged := state.soundness(building.state) < 1.0
	outpost.remove(building)
	hud.show_note("Taken down. You got back less because it was damaged" if damaged else "Taken down. You got everything back")


func _use() -> void:
	var building := hand_drill.looking_at(tuning.use_reach) as Building
	if building == null:
		return
	if building.state.kind == Blueprint.GATE:
		_set_gate(building)
	elif not outpost.state.use(building.state):
		hud.show_note("Nothing to move yet")


## Works on foot and from above.
func _set_gate(gate: Building) -> void:
	outpost.state.use(gate.state)
	sounds.play(&"swap", -8.0)
	hud.show_note("This gate now stays shut" if gate.state.stays_shut else "This gate now opens by itself")


## Words for whatever you are aiming at, or why a piece won't fit.
func _prompt() -> String:
	if get_tree().paused:
		return ""
	if builder.chosen != null:
		if builder.run == null:
			return builder.problem
		return "" if view.overhead else builder.run.words()
	if view.overhead:
		var pointed := builder.building_aimed_at()
		return _building_words(pointed.state) if pointed != null and pointed.state.kind == Blueprint.GATE else ""
	if player.down:
		return ""
	var thing := hand_drill.looking_at(tuning.use_reach)
	if thing is Deposit:
		var left := outpost.state.deposits[(thing as Deposit).index]
		if arms.tool != Arms.Tool.DRILL:
			return "Press Q until you hold the drill to dig here"
		return "%sold left-click to dig   (%d left)" % ["Rich ore. H" if (thing as Deposit).rich else "H", left] if left > 0 else "Dug out. A drill can still reach the ore below"
	if not thing is Building:
		return ""
	var words := _building_words((thing as Building).state)
	var sound := outpost.state.soundness((thing as Building).state)
	if sound < 1.0:
		words = ("%s\n%s   (%d%%)" % [words, _repair_words((thing as Building).state), ceili(sound * 100.0)]).strip_edges()
	return words


## The price is shown before you hold the key.
func _repair_words(state: BuildingState) -> String:
	var cost := outpost.state.repair_cost(state)
	var what := outpost.state.repair_pays_in(state)
	var have := outpost.state.ore if what == "ore" else outpost.state.plates
	var price := "%d %s" % [cost, "plate" if cost == 1 and what == "plates" else what]
	if cost > 0 and have == 0:
		return "Repair needs %s. You have none" % price
	return "Hold H to repair" if cost == 0 else "Hold H to repair: %s" % price


func _building_words(state: BuildingState) -> String:
	if state.kind == Blueprint.DRILL:
		return ("Rich ore: feeding the smelter twice as fast" if state.rich else "Feeding the smelter") if state.feeds != null else "E: take %d ore   (no smelter close enough to feed)" % state.ore
	if state.kind == Blueprint.SMELTER:
		var offers: Array[String] = []
		if state.plates > 0:
			offers.append("take %d plates" % state.plates)
		if outpost.state.room_for_ore(state) > 0:
			offers.append("put in %d ore" % outpost.state.room_for_ore(state))
		var inside := "%d ore, %d plates inside" % [state.ore, state.plates]
		return inside if offers.is_empty() else "%s\nE: %s" % [inside, ", ".join(offers)]
	if state.kind == Blueprint.GATE:
		return "Stays shut\nE: let it open by itself" if state.stays_shut else "Opens by itself\nE: keep it shut"
	return ""


## Whether the current stage 2 task is already done, in whatever order you did things.
func _outpost_step_done() -> bool:
	var state := outpost.state
	match step:
		Step.SCAN:
			return not scanner.found.is_empty() or state.ore > 0 or state.count(Blueprint.SMELTER) > 0
		Step.DIG:
			return state.ore >= tuning.smelter_ore or state.count(Blueprint.SMELTER) > 0
		Step.SMELTER:
			return state.count(Blueprint.SMELTER) > 0
		Step.LOAD:
			return state.plates_taken > 0
		Step.DRILL:
			return state.count(Blueprint.DRILL) > 0
		Step.WALLS:
			return state.count_walls() >= WALLS_WANTED
		Step.GUNS:
			return arms.tool != Arms.Tool.DRILL
		Step.CALL:
			return fight.active or fight.fights_won > 0
		Step.FIGHT:
			return fight.fights_won > 0
		Step.TURRET:
			return outpost.state.count(Blueprint.TURRET) > 0 or post.fallen
		Step.NEIGHBOR:
			return post.fallen
		Step.FAR:
			return far_post.fallen
	return false


func _overhead_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"find_me"):
		view.find_player()
		return
	if event.is_action_pressed(&"use"):
		var building := builder.building_aimed_at()
		if building != null and building.state.kind == Blueprint.GATE:
			_set_gate(building)
		return
	if event.is_action_pressed(&"turn_camera"):
		view.start_turning()
		return
	if event is InputEventMouseMotion and view.turning:
		view.turn((event as InputEventMouseMotion).screen_relative)
		return
	var click := event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	var spot := view.aim_point() if view.turning else click.position
	match click.button_index:
		MOUSE_BUTTON_LEFT:
			commander.pick_at(spot)
		MOUSE_BUTTON_RIGHT:
			commander.order_at(spot)
		MOUSE_BUTTON_WHEEL_UP:
			view.zoom(-1.0)
		MOUSE_BUTTON_WHEEL_DOWN:
			view.zoom(1.0)


func _on_view_changed(overhead: bool) -> void:
	hud.show_view(overhead)
	drone.from_above = overhead
	outpost.show_from_above(overhead)
	fight.show_from_above(overhead)
	_let_go()
	builder.stop_drag()
	_update_mouse()
	if overhead:
		_finish_step(Step.WALK)
	_finish_step(Step.LIFT if overhead else Step.DROP)


## Moves the on-screen task along, but only when it is the one being asked for.
func _finish_step(done: Step) -> void:
	if done != step:
		return
	step = (step + 1) as Step
	_show_task()


func _set_paused(paused: bool) -> void:
	if get_tree().paused and not paused:
		settings.save_to_disk()
	elif paused and not get_tree().paused:
		globe.visible = false
		_let_go()
		builder.stop_drag()
		view.stop_turning()
		save_game()
	get_tree().paused = paused
	hud.show_menu(paused, fight.active or raid.running())
	_update_mouse()


func _update_mouse() -> void:
	var free := get_tree().paused or view.overhead or globe.visible
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if free else Input.MOUSE_MODE_CAPTURED
