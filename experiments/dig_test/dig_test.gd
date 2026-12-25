extends Node3D
## A small place to try digging. Not the real game: no trees, base or raid here.

enum Job { DIG, LEVEL, BLOCK, ROOM, RAMP }

const JOBS: Array[String] = ["Smooth dig", "Level the ground", "Block", "Room and hall", "Ramp"]
const REACH: float = 7.0
## Square cuts reach less far, so a hall stops where you mean it to.
const SQUARE_REACH: float = 4.5
const SAVE: String = "user://dig_test_blend.sqlite"
## What each drill can do: cubic meters a second, widest cut, biggest round brush.
const DRILLS: Array[Vector3] = [Vector3(14, 4, 2.0), Vector3(32, 6, 3.0), Vector3(75, 10, 4.0)]
## Shortest time between two bites, in seconds.
const QUICKEST: float = 0.1
## Look up or down more than this, in radians, and smooth digging leaves the level you are on.
const LEVEL_LOOK: float = 0.3
const HELP: String = "SMOOTH  1 Dig   2 Level        GRID  3 Block   4 Room and hall   5 Ramp        U: better drill\nHold left-click: dig   |   hold right-click: %s   |   Wheel: size%s\nW A S D walk, Shift run, Space jump   |   Tab: look from above   |   L: lamp   |   Esc: quit (your digging is saved)"
const HELP_ABOVE: String = "Drag with left-click: mark a room to be dug   |   right-click: stop digging it\nW A S D slide   |   hold the wheel and move the mouse: turn   |   wheel: zoom\nQ / E: cut deeper or shallower to see into the mine   |   Tab: back to your body"

var ground: DigGround = DigGround.new()
var walker: Walker = Walker.new()
var camera: Camera3D = Camera3D.new()
var job: Job = Job.DIG
var brush: float = 1.6
var drill: int = 0
## Rock you have dug and can fill with, in cubic meters.
var rock: float = 100.0
var side: float = 2.0
var feel: DigFeel = DigFeel.new()
var above: bool = false
var ore: int = 0
var save_path: String = SAVE
var cut: float = 0.0
## The size of a square cut, in meters. Its floor is always level with your feet.
var wide: float = 4.0
var tall: float = 3.0

var _brush_ball: MeshInstance3D = MeshInstance3D.new()
var _lamp: OmniLight3D = OmniLight3D.new()
var _sun: DirectionalLight3D = DirectionalLight3D.new()
var _words: Label = Label.new()
var _hut: MeshInstance3D = MeshInstance3D.new()
var _hut_fall: float = 0.0
var _focus: Vector3
var _yaw: float = 0.0
var _zoom: float = 45.0
var _wait: float = 0.0
var _level: float = NAN
var _worst: float = 0.0
var _worst_shown: float = 0.0
var _since: float = 0.0
var _outline: MeshInstance3D = MeshInstance3D.new()
## Set while a square cut is held down, so the floor and direction can't wander.
var _held_cut: Dictionary = {}
## How much of the rock in the outline has been worked through, and how much there is.
var _worked: float = 0.0
var _to_work: float = 0.0
var _working_on: Dictionary = {}
var _progress: MeshInstance3D = MeshInstance3D.new()
var _busy: bool = false
var _gained: float = 0.0
var _gained_ore: int = 0
var _gained_for: float = 0.0
## A room being marked from above, then the squares of it still to dig.
var _mark_from: Vector3 = Vector3.INF
var _mark_to: Vector3
var _marks: Array[Vector3] = []
var _marks_worked: float = 0.0
var _tiles: MultiMeshInstance3D = MultiMeshInstance3D.new()
var _blocks: Dictionary[Vector3i, StaticBody3D] = {}
var _frames: PackedFloat32Array = []
var _uses: int = 0
var _lamp_shown: bool = false
var _log_wait: float = 0.0


func _ready() -> void:
	get_tree().auto_accept_quit = false
	add_child(ground)
	ground.build(256.0, 7, save_path)
	walker.position = Vector3(0, 3, 16)
	walker.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(walker)
	ground.follow(walker)
	camera.near = 0.06
	camera.far = 900.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	camera.make_current()
	_make_light()
	_make_hut()
	var ball := SphereMesh.new()
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(0.4, 1.0, 0.8, 0.16)
	_brush_ball.mesh = ball
	_brush_ball.material_override = look
	_brush_ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_brush_ball.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_brush_ball)
	_make_outline()
	_make_tiles()
	add_child(feel)
	var layer := CanvasLayer.new()
	add_child(layer)
	_words.position = Vector2(24, 18)
	_words.add_theme_font_size_override(&"font_size", 20)
	_words.add_theme_constant_override(&"outline_size", 6)
	_words.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.7))
	layer.add_child(_words)
	var cross := Label.new()
	cross.text = "+"
	cross.add_theme_font_size_override(&"font_size", 26)
	cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	layer.add_child(cross)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_and_quit()


func _unhandled_input(event: InputEvent) -> void:
	var move := event as InputEventMouseMotion
	if move != null:
		if above:
			if move.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
				_yaw -= move.screen_relative.x * 0.005
		else:
			walker.look_yaw -= move.screen_relative.x * 0.0022
			walker.look_pitch = clampf(walker.look_pitch - move.screen_relative.y * 0.0022, -1.5, 1.5)
		return
	var click := event as InputEventMouseButton
	if click != null and above and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed:
			_mark_from = floor_seen_at(click.position)
		else:
			_mark_to = floor_seen_at(click.position)
			mark_room(_mark_from, _mark_to)
			_mark_from = Vector3.INF
		return
	if click != null and above and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
		_marks.clear()
		return
	if click != null and click.pressed and click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var up := click.button_index == MOUSE_BUTTON_WHEEL_UP
		if above:
			_zoom = clampf(_zoom * (0.88 if up else 1.12), 14.0, 110.0)
		else:
			if job == Job.BLOCK:
				side = clampf(side * (2.0 if up else 0.5), 1.0, 4.0)
			elif job >= Job.ROOM:
				wide = clampf(wide + (2.0 if up else -2.0), 2.0, DRILLS[drill].y)
			else:
				brush = clampf(brush + (0.2 if up else -0.2), 0.6, DRILLS[drill].z)
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			job = (key.physical_keycode - KEY_1) as Job
			_held_cut = {}
		KEY_U:
			drill = (drill + 1) % DRILLS.size()
			wide = minf(wide, DRILLS[drill].y)
			brush = minf(brush, DRILLS[drill].z)
		KEY_R:
			tall = minf(tall + 0.5, 6.0)
		KEY_F:
			tall = maxf(tall - 0.5, 2.5)
		KEY_B:
			_toggle_block()
		KEY_TAB:
			look_from_above(not above)
		KEY_L:
			_lamp.visible = not _lamp.visible
		KEY_SPACE:
			walker.jump = not above
		KEY_ESCAPE:
			_save_and_quit()


func look_from_above(on: bool) -> void:
	above = on
	_mark_from = Vector3.INF
	if on:
		_focus = walker.position
		_yaw = walker.look_yaw
		# Start the cut just above your head if you are underground.
		var under := walker.position.y < ground.natural_height(walker.position.x, walker.position.z) - 3.0
		cut = walker.position.y + 2.2 if under else 40.0
	ground.slice_at(cut if on else 1000.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if not ground.is_ready():
		return
	walker.process_mode = Node.PROCESS_MODE_INHERIT
	var wish := Vector2(_held(KEY_D) - _held(KEY_A), _held(KEY_S) - _held(KEY_W)).limit_length()
	walker.wish = Vector2.ZERO if above else wish
	walker.speed = 9.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 5.5
	if above:
		_focus += Basis(Vector3.UP, _yaw) * Vector3(wish.x, 0, wish.y) * _zoom * delta
		var deeper := _held(KEY_E) - _held(KEY_Q)
		if deeper != 0.0:
			cut = clampf(minf(cut, 34.0) + deeper * 9.0 * delta, DigGround.BEDROCK, 40.0)
			ground.slice_at(cut)
	_wait -= delta
	_dig_marks(delta)
	var filling := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	_busy = not above and (filling or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	if _busy:
		if job >= Job.BLOCK:
			work_square(filling, delta)
		elif _wait <= 0.0:
			use_tool(filling)
	else:
		_level = NAN
		_held_cut = {}
		_working_on = {}
	_drop_hut(delta)


func use_tool(filling: bool = false) -> void:
	_wait = QUICKEST
	var hit := _aim()
	if hit.is_empty() or (filling and rock <= 0.0):
		return
	_uses += 1
	var spot: Vector3 = hit.position
	var found := 0
	if job == Job.LEVEL:
		if is_nan(_level):
			_level = walker.position.y
		ground.flatten(Vector3(spot.x, _level, spot.z), brush * 1.5, 3.0)
	elif filling:
		if spot.distance_to(walker.position + Vector3(0, 0.9, 0)) <= brush + 1.0:
			return
		ground.raise(spot - hit.normal * brush * 0.45, brush)
	else:
		# Along the way you look, not into the surface. That is what lets you tunnel where you aim.
		var facing := Basis(Vector3.UP, walker.look_yaw) * Basis(Vector3.RIGHT, walker.look_pitch) * Vector3.FORWARD
		var middle := spot + facing * brush * 0.3
		if absf(walker.look_pitch) > LEVEL_LOOK:
			_level = NAN
			found = ground.dig(middle, brush)
		else:
			# Looking about level, the tunnel keeps the floor you started from, so you never climb or sink.
			if is_nan(_level):
				_level = walker.position.y
			middle.y = minf(middle.y, _level + brush * 0.75)
			found = ground.dig(middle, brush, _level)
	# A big bite takes longer to chew, so a big brush is wider but not faster.
	_wait = maxf(QUICKEST, absf(ground.moved) / DRILLS[drill].x)
	_took(found, spot, Vector3.ONE * brush * 0.6)


## Works through the outlined rock while the button is held, then takes it out in one piece.
func work_square(fill: bool, delta: float) -> void:
	var plan := square_plan(fill)
	if plan.is_empty():
		_working_on = {}
		return
	if _held_cut.is_empty():
		_held_cut = plan
	if _working_on.get("start", Vector3.INF) != plan.start:
		_working_on = plan
		_worked = 0.0
		var solid := ground.solid_in(_area_of(plan))
		_to_work = plan.wide * plan.long * plan.tall - solid if fill else solid
	_worked += DRILLS[drill].x * delta
	if _worked >= maxf(_to_work, DRILLS[drill].x * QUICKEST):
		_uses += 1
		cut_square(fill)
		_working_on = {}


func cut_square(fill: bool) -> void:
	var plan := square_plan(fill)
	if plan.is_empty():
		return
	if _held_cut.is_empty():
		_held_cut = plan
	if fill and (rock <= 0.0 or _walker_inside(plan)):
		return
	var found := ground.cut(plan.start, plan.way, plan.wide, plan.long, plan.tall, plan.rise, fill)
	var area := _area_of(plan)
	_took(found, area.get_center(), area.size * 0.5)


## Counts what came loose, and lets you hear and see it.
func _took(found: int, middle: Vector3, half: Vector3) -> void:
	var cubes := ground.moved
	if absf(cubes) < 0.05:
		return
	ore += found
	rock = maxf(0.0, rock + cubes)
	if _gained_for <= 0.0:
		_gained = 0.0
		_gained_ore = 0
	_gained += cubes
	_gained_ore += found
	_gained_for = 1.5
	if cubes < 0.0:
		feel.play(&"fill", -9.0)
		return
	feel.play(&"break" if cubes > 6.0 else &"crunch", -7.0)
	feel.burst(middle, half, cubes, found > cubes)
	if found > 0:
		feel.play(&"ore", -13.0)


static func _area_of(plan: Dictionary) -> AABB:
	var way: Vector3 = plan.way
	var across: Vector3 = Vector3(-way.z, 0, way.x) * plan.wide * 0.5
	var start: Vector3 = plan.start
	return AABB(start - across, Vector3.ZERO).expand(start + across + way * plan.long + Vector3(0, plan.tall + maxf(plan.rise, 0.0), 0)).expand(start + Vector3(0, minf(plan.rise, 0.0), 0))


## Works out the grid squares you are pointing at. Empty if nothing is in reach.
func square_plan(fill: bool = false) -> Dictionary:
	var hit := _aim()
	if hit.is_empty():
		return {}
	if job == Job.BLOCK:
		return _block_plan(hit, fill)
	# Part way down a ramp, wait for the end wall. A hall started on the slope would leave a step.
	if job == Job.ROOM and walker.is_on_floor() and walker.get_floor_normal().y < 0.95 and absf(hit.normal.y) > 0.85:
		return {}
	var facing := Basis(Vector3.UP, walker.look_yaw) * Vector3.FORWARD
	var way := Vector3(signf(facing.x), 0, 0) if absf(facing.x) > absf(facing.z) else Vector3(0, 0, signf(facing.z))
	var rise := 0.0
	if job == Job.RAMP:
		rise = -1.0 if walker.look_pitch < 0.0 else 1.0
	if not _held_cut.is_empty():
		way = _held_cut.way
		rise = _held_cut.rise
	var beside := Vector3(-way.z, 0, way.x)
	# The square the hit is in, counting from a hair past the wall.
	var spot: Vector3 = hit.position + way * 0.1
	var near := floorf(spot.dot(way) / DigGround.SQUARE) * DigGround.SQUARE
	var odd := 0.0 if roundi(wide / DigGround.SQUARE) % 2 == 0 else DigGround.SQUARE * 0.5
	var across := roundf((spot.dot(beside) - odd) / DigGround.SQUARE) * DigGround.SQUARE + odd
	var level: float
	if _held_cut.is_empty():
		# Standing on a ramp, the floor at the square's edge is higher or lower than your feet.
		var lean := walker.get_floor_normal() if walker.is_on_floor() else Vector3.UP
		var slope := -lean.dot(way) / lean.y
		level = roundf((walker.position.y + slope * (near - walker.position.dot(way))) / ground.grain) * ground.grain
	else:
		var start: Vector3 = _held_cut.start
		level = start.y + rise * (near - start.dot(way)) / DigGround.SQUARE
	return {"start": way * near + beside * across + Vector3(0, level, 0), "way": way, "rise": rise, "wide": wide, "long": DigGround.SQUARE, "tall": tall}


## The one block you are pointing at, or the empty one in front of it when filling. Blocks line up
## with the build grid, and up and down with the floor you stood on when you pressed the button.
func _block_plan(hit: Dictionary, fill: bool) -> Dictionary:
	var spot: Vector3 = hit.position + hit.normal * (0.1 if fill else -0.1)
	var level: float = roundf(walker.position.y / ground.grain) * ground.grain if _held_cut.is_empty() else _held_cut.level
	var low := (spot / side).floor() * side
	low.y = level + floorf((spot.y - level) / side) * side
	return {"start": low + Vector3(side * 0.5, 0, side), "way": Vector3.FORWARD, "rise": 0.0, "wide": side, "long": side, "tall": side, "level": level}


func _walker_inside(plan: Dictionary) -> bool:
	var way: Vector3 = plan.way
	var from: Vector3 = walker.position - plan.start
	var along := from.dot(way)
	return along > -0.5 and along < plan.long + 0.5 and absf(from.dot(Vector3(-way.z, 0, way.x))) < plan.wide * 0.5 + 0.5 and from.y > -1.9 and from.y < plan.tall


## The ground under the pointer from above, looking past everything the cut hides.
func floor_seen_at(screen: Vector2) -> Vector3:
	var from := camera.project_ray_origin(screen)
	var way := camera.project_ray_normal(screen)
	if from.y > cut and way.y < 0.0:
		from += way * (from.y - cut) / -way.y
		if ground.is_solid(from):
			return Vector3.INF if _mark_from == Vector3.INF else from + way * (from.y - _mark_from.y) / -way.y
	if _mark_from != Vector3.INF:
		# Once started, the mark stays on the level it began on, right through the rock.
		return from + way * (from.y - _mark_from.y) / -way.y
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * 500.0, DigGround.LAYER_GROUND))
	return Vector3.INF if hit.is_empty() else hit.position


## Marks a room to be dug by itself. In the cut view it goes on the level of the floor it was drawn
## from. On the surface it goes down from there, as an open pit for a cellar.
func mark_room(from: Vector3, to: Vector3) -> void:
	if not from.is_finite() or not to.is_finite():
		return
	var level := roundf(from.y / ground.grain) * ground.grain
	if cut > 34.0:
		level -= tall
	var low := (from.min(to) / DigGround.SQUARE).floor()
	var high := (from.max(to) / DigGround.SQUARE).floor()
	for x: int in range(low.x, mini(int(high.x), int(low.x) + 14) + 1):
		for z: int in range(low.z, mini(int(high.z), int(low.z) + 14) + 1):
			var start := Vector3(x + 0.5, 0, z + 1) * DigGround.SQUARE + Vector3(0, level, 0)
			if not _marks.has(start):
				_marks.append(start)
	_marks.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(from) < b.distance_squared_to(from))


func _dig_marks(delta: float) -> void:
	_tiles.visible = above
	_tiles.multimesh.visible_instance_count = mini(_marks.size(), _tiles.multimesh.instance_count)
	if _marks.is_empty():
		_marks_worked = 0.0
		return
	for i: int in _tiles.multimesh.visible_instance_count:
		_tiles.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, _marks[i] + Vector3(0, minf(tall, cut - _marks[i].y) - 0.05, -DigGround.SQUARE * 0.5)))
	_marks_worked += DRILLS[drill].x * delta
	var start := _marks[0]
	var plan := {"start": start, "way": Vector3.FORWARD, "rise": 0.0, "wide": DigGround.SQUARE, "long": DigGround.SQUARE, "tall": tall}
	var area := _area_of(plan)
	if _marks_worked < maxf(ground.solid_in(area), DRILLS[drill].x * QUICKEST):
		return
	_marks_worked = 0.0
	_marks.remove_at(0)
	_took(ground.cut(start, Vector3.FORWARD, DigGround.SQUARE, DigGround.SQUARE, tall), area.get_center(), area.size * 0.5)


## A plain block exactly one build square wide, to see how well things fit against the rock.
func _toggle_block() -> void:
	var from := walker.position + Vector3(0, Walker.EYE_HEIGHT, 0)
	var facing := Basis(Vector3.UP, walker.look_yaw) * Basis(Vector3.RIGHT, walker.look_pitch)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - facing.z * REACH, DigGround.LAYER_GROUND | Walker.LAYER_BLOCK))
	if hit.is_empty():
		return
	for square: Vector3i in _blocks:
		if _blocks[square] == hit.collider:
			_blocks[square].queue_free()
			_blocks.erase(square)
			return
	var spot: Vector3 = hit.position + hit.normal * 0.1
	var square := Vector3i(floori(spot.x / 2.0), roundi(walker.position.y / ground.grain), floori(spot.z / 2.0))
	var center := Vector3(square.x * 2 + 1, square.y * ground.grain + 1.0, square.z * 2 + 1)
	if _blocks.has(square) or (absf(center.x - walker.position.x) < 1.5 and absf(center.z - walker.position.z) < 1.5):
		return
	var block := StaticBody3D.new()
	block.collision_layer = Walker.LAYER_BLOCK
	block.position = center
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3.ONE * 2.0
	block.add_child(shape)
	var model := MeshInstance3D.new()
	model.mesh = BoxMesh.new()
	(model.mesh as BoxMesh).size = Vector3.ONE * 2.0
	model.material_override = _hut.material_override
	block.add_child(model)
	add_child(block)
	_blocks[square] = block


func _process(delta: float) -> void:
	if ground.is_ready():
		_worst = maxf(_worst, delta * 1000.0)
		_frames.append(delta * 1000.0)
		_log_wait += delta
		if _log_wait > 20.0:
			_log_speed()
	_since += delta
	if _since > 2.0:
		_worst_shown = _worst
		_worst = 0.0
		_since = 0.0
	_gained_for -= delta
	var hit := {} if above else _aim()
	_brush_ball.visible = not hit.is_empty() and job < Job.BLOCK
	var filling := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	var plan := square_plan(filling) if job >= Job.BLOCK and not above else {}
	if above and _mark_from != Vector3.INF:
		plan = _mark_outline()
	_outline.visible = not plan.is_empty()
	_progress.visible = _outline.visible and not _working_on.is_empty()
	if not plan.is_empty():
		var way: Vector3 = plan.way
		var along: Vector3 = way * plan.long + Vector3(0, plan.rise, 0)
		var up := Vector3(0, plan.tall, 0)
		_outline.transform = Transform3D(Basis(Vector3(-way.z, 0, way.x) * plan.wide, up, along), plan.start + (along + up) * 0.5)
		# A sheet that sweeps through the rock as you work: you always see how long is left.
		var share := clampf(_worked / maxf(_to_work, 0.01), 0.0, 1.0)
		_progress.transform = Transform3D(_outline.basis * Basis.from_scale(Vector3(1.002, 1.002, maxf(share, 0.01))), plan.start + up * 0.5 + along * share * 0.5)
	if not hit.is_empty():
		_brush_ball.position = hit.position
		_brush_ball.scale = Vector3.ONE * brush * 2.0
	var biting := _busy and not hit.is_empty() and (job < Job.BLOCK or not _working_on.is_empty())
	feel.hum(_busy or not _marks.is_empty(), 1.0 if biting or not _marks.is_empty() else 0.0, delta)
	if above:
		var tilt := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, deg_to_rad(-62))
		camera.transform = Transform3D(tilt, _focus + tilt.z * _zoom)
	else:
		var facing := Basis(Vector3.UP, walker.look_yaw) * Basis(Vector3.RIGHT, walker.look_pitch)
		camera.transform = Transform3D(facing, walker.get_global_transform_interpolated().origin + Vector3(0, Walker.EYE_HEIGHT, 0))
		if biting:
			camera.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.006
	camera.fov = 50.0 if above else 78.0
	_lamp.transform = camera.transform
	_hut.visible = not above or _hut.position.y < cut
	# Sunlight would stop at the hidden ground, so the cut view is lit from straight above without shadows.
	_sun.shadow_enabled = not (above and cut < 34.0)
	var deep := ground.natural_height(walker.position.x, walker.position.z) - walker.position.y
	if deep > 3.0 and not _lamp_shown:
		_lamp_shown = true
		_lamp.visible = true
	var help := HELP % ["fill it back in" if job >= Job.BLOCK else "build up", "   |   R / F: taller or lower" if job >= Job.ROOM else ""]
	if job == Job.RAMP:
		help += "\nLook down to ramp down, look up to ramp up"
	if job >= Job.BLOCK:
		help += "\nB: put down or pick up a 2 m test block"
	var size := "ball, %.1f m across" % (brush * 2.0)
	if job == Job.BLOCK:
		size = "%.0f m cube" % side
	elif job >= Job.ROOM:
		size = "%.0f m wide, %.1f m tall" % [wide, tall]
	elif job == Job.LEVEL:
		size = "%.1f m across, level with your feet" % (brush * 3.0)
	var gained := ""
	if _gained_for > 0.0:
		gained = "   (%+.0f rock%s)" % [_gained, ", %+d ORE" % _gained_ore if _gained_ore > 0 else ""]
	_words.text = "DIG TEST   %s: %s   |   Drill %d of 3   |   %s\nOre %d   Rock %.0f%s\n%d fps, slowest frame in the last 2 s: %.0f ms\n%s" % [
		JOBS[job], size, drill + 1, "%.0f m under the surface" % deep if deep > 2.0 else "on the surface", ore, rock, gained,
		Engine.get_frames_per_second(), _worst_shown, HELP_ABOVE if above else help]


func _aim() -> Dictionary:
	var from := walker.position + Vector3(0, Walker.EYE_HEIGHT, 0)
	var facing := Basis(Vector3.UP, walker.look_yaw) * Basis(Vector3.RIGHT, walker.look_pitch)
	var toward := -facing.z * (SQUARE_REACH if job >= Job.BLOCK else REACH)
	var hit := {}
	# A ray can slip through the exact line where two triangles meet, so look a hair to the side too.
	for aside: Vector3 in [Vector3.ZERO, facing.x * 0.011 + facing.y * 0.007]:
		hit = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from + aside, from + aside + toward, DigGround.LAYER_GROUND))
		if not hit.is_empty():
			break
	return hit


## Writes how smoothly it ran to the log, so it can be read after playing.
func _log_speed() -> void:
	if _frames.is_empty():
		return
	var total := 0.0
	var late := 0
	for ms: float in _frames:
		total += ms
		late += int(ms > 16.7)
	_frames.sort()
	print("speed: %.0f fps average, slowest frame %.1f ms, 99 in 100 under %.1f ms, %d of %d frames over 16.7 ms, %d tool uses, depth %.0f m" % [
		_frames.size() * 1000.0 / total, _frames[-1], _frames[int(_frames.size() * 0.99)], late, _frames.size(), _uses,
		ground.natural_height(walker.position.x, walker.position.z) - walker.position.y])
	_frames.clear()
	_uses = 0
	_log_wait = 0.0


## The gray block stands in for a building. Dig out most of what is under it and it drops.
func _drop_hut(delta: float) -> void:
	var foot := _hut.position - Vector3(0, 1.5, 0)
	if ground.support_under(foot, 1.8) >= 0.34 or foot.y < DigGround.BEDROCK:
		_hut_fall = 0.0
		return
	_hut_fall += 19.0 * delta
	_hut.position.y -= _hut_fall * delta


func _make_hut() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(4, 3, 4)
	var look := StandardMaterial3D.new()
	look.albedo_color = Color(0.55, 0.56, 0.62)
	_hut.mesh = box
	_hut.material_override = look
	_hut.position = Vector3(-9, ground.natural_height(-9, 4) + 1.5, 4)
	add_child(_hut)


## A box one unit across, stretched to whatever is about to be cut.
func _make_outline() -> void:
	var lines := ImmediateMesh.new()
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_color = Color(0.4, 1.0, 0.8)
	look.no_depth_test = true
	lines.surface_begin(Mesh.PRIMITIVE_LINES, look)
	for i: int in 4:
		var a := 0.5 if i & 1 else -0.5
		var b := 0.5 if i & 2 else -0.5
		for ends: Array in [[Vector3(-0.5, a, b), Vector3(0.5, a, b)], [Vector3(a, -0.5, b), Vector3(a, 0.5, b)], [Vector3(a, b, -0.5), Vector3(a, b, 0.5)]]:
			lines.surface_add_vertex(ends[0])
			lines.surface_add_vertex(ends[1])
	lines.surface_end()
	_outline.mesh = lines
	_outline.visible = false
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_outline.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_outline)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow.no_depth_test = true
	glow.albedo_color = Color(1.0, 0.62, 0.22, 0.16)
	_progress.mesh = BoxMesh.new()
	_progress.material_override = glow
	_progress.visible = false
	_progress.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_progress.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_progress)


## The room being dragged out from above, on whole build squares.
func _mark_outline() -> Dictionary:
	var to := floor_seen_at(get_viewport().get_mouse_position())
	if not to.is_finite():
		return {}
	var low := (_mark_from.min(to) / DigGround.SQUARE).floor() * DigGround.SQUARE
	var high := ((_mark_from.max(to) / DigGround.SQUARE).floor() + Vector3.ONE) * DigGround.SQUARE
	var level := _mark_from.y - (tall if cut > 34.0 else 0.0)
	return {"start": Vector3((low.x + high.x) * 0.5, level, high.z), "way": Vector3.FORWARD, "rise": 0.0, "wide": high.x - low.x, "long": high.z - low.z, "tall": tall}


func _make_tiles() -> void:
	var tile := BoxMesh.new()
	tile.size = Vector3(1.8, 0.05, 1.8)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.no_depth_test = true
	look.albedo_color = Color(1.0, 0.62, 0.22, 0.45)
	tile.material = look
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = tile
	many.instance_count = 400
	many.visible_instance_count = 0
	_tiles.multimesh = many
	_tiles.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_tiles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tiles)


func _make_light() -> void:
	var sky_look := ProceduralSkyMaterial.new()
	sky_look.sky_top_color = Color(0.16, 0.10, 0.34)
	sky_look.sky_horizon_color = Color(0.72, 0.50, 0.68)
	sky_look.ground_horizon_color = Color(0.55, 0.40, 0.55)
	sky_look.ground_bottom_color = Color(0.10, 0.14, 0.16)
	var sky := Sky.new()
	sky.sky_material = sky_look
	var air := Environment.new()
	air.background_mode = Environment.BG_SKY
	air.sky = sky
	air.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	air.ambient_light_energy = 0.55
	air.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var environment := WorldEnvironment.new()
	environment.environment = air
	add_child(environment)
	_sun.rotation_degrees = Vector3(-48, 35, 0)
	_sun.light_color = Color(1.0, 0.92, 0.80)
	_sun.light_energy = 1.35
	_sun.directional_shadow_max_distance = 120.0
	add_child(_sun)
	_lamp.omni_range = 18.0
	_lamp.light_energy = 2.5
	_lamp.light_color = Color(1.0, 0.95, 0.85)
	_lamp.visible = false
	_lamp.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_lamp)


func _save_and_quit() -> void:
	_log_speed()
	var saving := ground.save()
	while not saving.is_complete() and not saving.is_aborted():
		await get_tree().process_frame
	ground.terrain.stream.flush()
	get_tree().quit()


static func _held(key: Key) -> float:
	return float(Input.is_physical_key_pressed(key))
