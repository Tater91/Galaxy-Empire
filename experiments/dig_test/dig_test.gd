extends Node3D
## A small place to try digging. Not the real game: no trees, base or raid here.

enum Job { DIG, LEVEL }

const JOBS: Array[String] = ["Drill", "Level the ground"]
const REACH: float = 5.0
const SAVE: String = "user://dig_test_rough.sqlite"
## Shortest time between two bites, in seconds.
const QUICKEST: float = 0.1
## How often a held drill checks where it is pointed, in seconds.
const LOOK_AGAIN: float = 0.1
## Look up or down more than this, in radians, and smooth digging leaves the level you are on.
const LEVEL_LOOK: float = 0.3
const HELP: String = "1 Drill   2 Level the ground   |   U: change drill   |   Wheel: size of the bite\nHold left-click: dig   |   hold right-click: %s\nW A S D walk, Shift run, Space jump   |   Tab: lay out a base from above   |   Z: %s   |   L: lamp\nB: put down or pick up a 2 m test block   |   Esc: quit (your digging is saved)"
const HELP_ABOVE: String = "LAY OUT YOUR BASE    1 Room and hall   2 Ramp%s\nDrag with left-click: lay it out   |   right-click a piece: take it off the plan   |   R / F: taller or lower\nQ / E: work deeper or shallower   |   W A S D slide   |   hold the wheel and move the mouse: turn   |   wheel: zoom\nTab: back to your body, then Z locks the drill to the plan"
## Above this the overhead view is at the surface, with nothing cut away.
const SURFACE: float = 34.0
const LONGEST: float = 30.0

var ground: DigGround = DigGround.new()
var walker: Walker = Walker.new()
var camera: Camera3D = Camera3D.new()
var job: Job = Job.DIG
var brush: float = 1.0
var drill: int = 0
## Rock you have dug and can fill with, in cubic meters.
var rock: float = 100.0
var feel: DigFeel = DigFeel.new()
var above: bool = false
var ore: int = 0
var save_path: String = SAVE
var cut: float = 0.0
## Ceiling height of the rooms and ramps you lay out.
var tall: float = 3.0

var _brush_paint: StandardMaterial3D = StandardMaterial3D.new()
var _ring: MeshInstance3D = MeshInstance3D.new()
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
## The bite being worked on: where it is, the blocks in it and their health. Then the health taken off
## it so far, and how long since the drill last looked where it is pointed.
var _bite: Dictionary = {}
var _dealt: float = 0.0
var _sprayed: float = 0.0
var _broke: Color = DigRules.MATERIALS[DigRules.ROCK].color
var _looked: float = 0.0
var _busy: bool = false
var _gained: float = 0.0
var _gained_ore: int = 0
var _gained_for: float = 0.0
## The base laid out from above, and whether the drill is held to it.
var plan: DigPlan = DigPlan.new()
var locked: bool = false
## The floor height you are laying out on.
var level: float = SURFACE
var ramp_up: bool = false
var laying_ramp: bool = false

var _drag_from: Vector3 = Vector3.INF
var _missing_for: float = 0.0
## Shows where you stand, and the build squares on the level you are laying out.
var _here: MeshInstance3D = MeshInstance3D.new()
var _squares: MeshInstance3D = MeshInstance3D.new()
var _sign: Label = Label.new()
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
	var ring := TorusMesh.new()
	ring.inner_radius = 0.985
	ring.outer_radius = 1.0
	_brush_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_brush_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring.mesh = ring
	_ring.material_override = _brush_paint
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_ring)
	_make_outline()
	add_child(plan)
	plan.setup(ground)
	_make_marks()
	plan.show_from_above(false)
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
	_sign.add_theme_font_size_override(&"font_size", 30)
	_sign.add_theme_constant_override(&"outline_size", 8)
	_sign.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.8))
	_sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sign.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 40)
	_sign.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_sign.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.add_child(_sign)
	if FileAccess.file_exists(save_path + ".plan"):
		var saved: Dictionary = FileAccess.open(save_path + ".plan", FileAccess.READ).get_var()
		locked = saved.locked
		_restore_plan(saved.parts)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _restore_plan(parts: Array) -> void:
	# Counting what is left needs the ground, which takes a moment to load.
	while not ground.is_ready():
		await get_tree().process_frame
	plan.restore(parts)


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
			_drag_from = spot_seen_at(click.position)
		elif _drag_from.is_finite():
			lay_out(_drag_from, spot_seen_at(click.position))
			_drag_from = Vector3.INF
		return
	if click != null and above and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
		if _drag_from.is_finite():
			_drag_from = Vector3.INF
		else:
			var spot := spot_seen_at(click.position)
			for up: float in [0.5, 1.5, -0.5]:
				var part := plan.part_at(spot + Vector3(0, up, 0))
				if part >= 0:
					plan.remove(part)
					break
		return
	if click != null and click.pressed and click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var up := click.button_index == MOUSE_BUTTON_WHEEL_UP
		if above:
			_zoom = clampf(_zoom * (0.88 if up else 1.12), 14.0, 110.0)
		else:
			brush = clampf(brush + (0.1 if up else -0.1), 0.6, DigRules.DRILLS[drill].brush)
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or (key.echo and key.physical_keycode not in [KEY_Q, KEY_E]):
		return
	match key.physical_keycode:
		KEY_1, KEY_2:
			var second := key.physical_keycode == KEY_2
			if above:
				ramp_up = second and laying_ramp and not ramp_up
				laying_ramp = second
			else:
				_stop_work()
				job = Job.LEVEL if second else Job.DIG
		KEY_Z:
			lock_drill(not locked)
		KEY_Q, KEY_E:
			if above:
				change_level(-1.0 if key.physical_keycode == KEY_Q else 1.0)
		KEY_U:
			_stop_work()
			drill = (drill + 1) % DigRules.DRILLS.size()
			brush = minf(brush, DigRules.DRILLS[drill].brush)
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
	_drag_from = Vector3.INF
	plan.show_from_above(on)
	if on:
		_focus = walker.position
		_yaw = walker.look_yaw
		var under := walker.position.y < ground.natural_height(walker.position.x, walker.position.z) - 3.0
		level = roundf(walker.position.y / ground.grain) * ground.grain if under else SURFACE
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED
	_set_cut()


## Hides everything above the level you are laying out on.
func _set_cut() -> void:
	cut = 1000.0 if not above or level >= SURFACE else level + 2.2
	ground.slice_at(cut)


func change_level(by: float) -> void:
	# The first step down from the surface goes just under the ground you are looking at.
	if level >= SURFACE:
		if by > 0.0:
			return
		level = floorf(ground.natural_height(_focus.x, _focus.z)) - 3.0
	else:
		level = maxf(level + by, DigGround.BEDROCK + 1.0)
		if level > ground.natural_height(_focus.x, _focus.z) - 2.0:
			level = SURFACE
	_set_cut()


## Holds the drill to the plan, or lets it go.
func lock_drill(on: bool) -> void:
	locked = on and not plan.parts.is_empty()
	_stop_work()
	_missing_for = 0.0
	feel.play(&"ore" if locked else &"crunch", -14.0)


## Where the pointer meets the level you are laying out on, or the ground when you are at the surface.
func spot_seen_at(screen: Vector2) -> Vector3:
	var from := camera.project_ray_origin(screen)
	var way := camera.project_ray_normal(screen)
	var height := level
	if level >= SURFACE:
		if _drag_from.is_finite():
			height = _drag_from.y
		else:
			var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * 500.0, DigGround.LAYER_GROUND))
			return Vector3.INF if hit.is_empty() else hit.position
	return Vector3.INF if way.y > -0.05 else from + way * (from.y - height) / -way.y


## The room or ramp a drag would lay out, on whole build squares. Empty if there is no room for it.
func dragged_part(from: Vector3, to: Vector3) -> Dictionary:
	if not from.is_finite() or not to.is_finite():
		return {}
	var step := DigGround.SQUARE
	to = Vector3(clampf(to.x, from.x - LONGEST + step, from.x + LONGEST - step), 0, clampf(to.z, from.z - LONGEST + step, from.z + LONGEST - step))
	var low := (from.min(to) / step).floor() * step
	var high := ((from.max(to) / step).floor() + Vector3.ONE) * step
	var floor_at := roundf(from.y / ground.grain) * ground.grain
	if not laying_ramp:
		# At the surface a room goes down from the grass, as an open pit.
		if level >= SURFACE:
			floor_at -= tall
		return {"start": Vector3((low.x + high.x) * 0.5, floor_at, high.z), "way": Vector3.FORWARD, "rise": 0.0, "wide": high.x - low.x, "long": high.z - low.z, "tall": tall}
	var drag := to - from
	var way := Vector3(signf(drag.x), 0, 0) if absf(drag.x) > absf(drag.z) else Vector3(0, 0, signf(drag.z))
	if way == Vector3.ZERO:
		way = Vector3.FORWARD
	var middle := (low + high) * 0.5
	var long := absf((high - low).dot(way))
	var wide_now := absf((high - low).dot(Vector3(-way.z, 0, way.x)))
	var start := Vector3(middle.x, floor_at, middle.z) - way * long * 0.5
	return {"start": start, "way": way, "rise": long / step * (1.0 if ramp_up else -1.0), "wide": wide_now, "long": long, "tall": tall}


func lay_out(from: Vector3, to: Vector3) -> void:
	var part := dragged_part(from, to)
	if part.is_empty() or not ground.fits(DigPlan.area_of(part)):
		feel.play(&"break", -14.0)
		return
	plan.add(part)
	feel.play(&"fill", -14.0)
	if part.rise != 0.0:
		# Carry on from the far end of the ramp.
		level = part.start.y + part.rise
		if level > ground.natural_height(part.start.x, part.start.z) - 2.0:
			level = SURFACE
		_set_cut()


func _physics_process(delta: float) -> void:
	if not ground.is_ready():
		return
	walker.process_mode = Node.PROCESS_MODE_INHERIT
	var wish := Vector2(_held(KEY_D) - _held(KEY_A), _held(KEY_S) - _held(KEY_W)).limit_length()
	walker.wish = Vector2.ZERO if above else wish
	walker.speed = 9.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 5.5
	if above:
		_focus += Basis(Vector3.UP, _yaw) * Vector3(wish.x, 0, wish.y) * _zoom * delta
	_wait -= delta
	_missing_for -= delta
	plan.work()
	var filling := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	_busy = not above and (filling or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	if _busy:
		if job == Job.DIG and not filling:
			drill_rock(delta)
		elif _wait <= 0.0:
			use_tool(filling)
	else:
		_level = NAN
		_stop_work()
	_drop_hut(delta)


## Wears down the ground where you point until a chunk of it breaks out. Swing the drill about and the
## damage stays where you left it, so sweeping is as good as holding still.
func drill_rock(delta: float) -> void:
	_looked += delta
	var hit := {}
	if _bite.is_empty() or _looked > LOOK_AGAIN:
		_looked = 0.0
		hit = _aim()
		if hit.is_empty():
			_stop_work()
			return
		if _bite.is_empty() or (_bite.spot as Vector3).distance_to(hit.position) > 0.1:
			_stop_work()
			_bite = _find_bite(hit.position)
			# Working out the health and breaking the ground never share a step.
			return
	if _bite.health <= 0.0:
		_missing_for = 0.4
		return
	_missing_for = 0.0
	_spray(delta)
	_dealt += DigRules.DRILLS[drill].power * delta
	if _dealt < _bite.health or _wait > 0.0:
		return
	_uses += 1
	_wait = QUICKEST
	var found := ground.chew(_bite.middle, brush, plan if locked else null, _bite.keep)
	_break(found, _bite.spot, Vector3.ONE * brush * 0.6)


func _find_bite(spot: Vector3) -> Dictionary:
	# Along the way you look, not into the surface. That is what lets you tunnel where you aim.
	var facing := Basis(Vector3.UP, walker.look_yaw) * Basis(Vector3.RIGHT, walker.look_pitch) * Vector3.FORWARD
	var middle := spot + facing * brush * 0.3
	var keep := -INF
	if locked:
		# The plan's own floors keep you level.
		_level = NAN
	elif absf(walker.look_pitch) > LEVEL_LOOK:
		_level = NAN
	else:
		# Looking about level, the tunnel keeps the floor you started from, so you never climb or sink.
		if is_nan(_level):
			_level = walker.position.y
		middle.y = minf(middle.y, _level + brush * 0.75)
		keep = _level
	var bite := ground.survey(drill, middle, brush, plan if locked else null, keep)
	bite.merge({"material": ground.material_at(spot + facing * 0.3), "spot": spot, "middle": middle, "keep": keep})
	return bite


## Chips fly the whole time you drill, not only when a chunk lets go.
func _spray(delta: float) -> void:
	_sprayed += delta
	if _sprayed > 0.12:
		_sprayed = 0.0
		feel.chip(_bite.spot, DigRules.MATERIALS[_bite.material].color, _struggle())


## The ground gave way. Whatever strength was left over goes into the next bite.
func _break(found: int, middle: Vector3, half: Vector3) -> void:
	ground.mend(_bite.cells.keys())
	_broke = DigRules.MATERIALS[_bite.material].color
	_dealt = clampf(_dealt - _bite.health, 0.0, DigRules.DRILLS[drill].power * QUICKEST)
	_bite = {}
	_took(found, middle, half)


## Lets go of a bite. What was done to it stays in the ground.
func _stop_work() -> void:
	if not _bite.is_empty() and _bite.health > 0.0:
		ground.wear(_bite, _dealt / _bite.health)
	_bite = {}
	_dealt = 0.0


## Leveling and building up.
func use_tool(filling: bool = false) -> void:
	_wait = QUICKEST
	var hit := _aim()
	if hit.is_empty() or (filling and rock <= 0.0):
		return
	_uses += 1
	var spot: Vector3 = hit.position
	if job == Job.LEVEL:
		if locked:
			return
		if is_nan(_level):
			_level = walker.position.y
		ground.flatten(Vector3(spot.x, _level, spot.z), brush * 1.5, 3.0)
	else:
		if spot.distance_to(walker.position + Vector3(0, 0.9, 0)) <= brush + 1.0:
			return
		var middle: Vector3 = spot - hit.normal * brush * 0.45
		if locked:
			ground.chew(middle, brush, plan, -INF, true)
			_note_miss()
		else:
			ground.raise(middle, brush)
	# Leveling mostly shaves dirt, so it goes by the health of what is under the drill.
	var speed := DigRules.fill_speed(drill)
	if ground.moved > 0.0:
		speed = DigRules.DRILLS[drill].power / DigRules.toughness(ground.material_at(spot), drill)
	_wait = maxf(QUICKEST, absf(ground.moved) / speed)
	_took(0, spot, Vector3.ONE * brush * 0.6)


## Says so when a locked drill is pointed at rock it may not touch.
func _note_miss() -> void:
	if absf(ground.moved) > 0.01:
		_missing_for = 0.0
	else:
		_missing_for = 0.4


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
	feel.play(&"break" if cubes > 3.5 else &"crunch", -7.0)
	feel.burst(middle, half, cubes, _broke)
	if found > 0:
		feel.play(&"ore", -13.0)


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
	# Only a thin ring to show the size of the bite while you aim.
	_ring.visible = not hit.is_empty() and not _busy
	var part := dragged_part(_drag_from, spot_seen_at(get_viewport().get_mouse_position())) if above and _drag_from.is_finite() else {}
	_outline.visible = not part.is_empty()
	if not part.is_empty():
		var way: Vector3 = part.way
		var along: Vector3 = way * part.long + Vector3(0, part.rise, 0)
		var up := Vector3(0, part.tall, 0)
		_outline.transform = Transform3D(Basis(Vector3(-way.z, 0, way.x) * part.wide, up, along), part.start + (along + up) * 0.5)
	if not hit.is_empty():
		var out: Vector3 = hit.normal
		var across := out.cross(Vector3.RIGHT if absf(out.x) < 0.7 else Vector3.UP).normalized()
		_ring.transform = Transform3D(Basis(across, out, across.cross(out)).scaled(Vector3.ONE * brush * 0.9), hit.position + out * 0.04)
	var biting := _busy and not hit.is_empty() and (job != Job.DIG or not _bite.is_empty())
	var missing := locked and _missing_for > 0.0
	feel.hum(_busy, 1.0 if biting and not missing else 0.0, _struggle(), delta)
	_brush_paint.albedo_color = Color(1.0, 0.25, 0.2, 0.7) if missing else Color(0.35, 0.85, 1.0, 0.6) if locked else Color(0.4, 1.0, 0.8, 0.6)
	if above:
		var tilt := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, deg_to_rad(-62))
		camera.transform = Transform3D(tilt, _focus + tilt.z * _zoom)
	else:
		var facing := Basis(Vector3.UP, walker.look_yaw) * Basis(Vector3.RIGHT, walker.look_pitch)
		camera.transform = Transform3D(facing, walker.get_global_transform_interpolated().origin + Vector3(0, Walker.EYE_HEIGHT, 0))
		if biting and not missing:
			camera.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.006
	camera.fov = 50.0 if above else 78.0
	_lamp.transform = camera.transform
	_hut.visible = not above or _hut.position.y < cut
	# Sunlight would stop at the hidden ground, so the cut view is lit from straight above without shadows.
	_sun.shadow_enabled = not (above and cut < SURFACE)
	var deep := ground.natural_height(walker.position.x, walker.position.z) - walker.position.y
	if deep > 3.0 and not _lamp_shown:
		_lamp_shown = true
		_lamp.visible = true
	var help := HELP % ["patch a wall you cut past" if locked else "build up", "unlock the drill" if locked else "lock the drill to it"]
	var doing := "%s: bites %.1f m across" % [JOBS[job], brush * 2.0]
	if job == Job.LEVEL:
		doing = "%s: %.1f m across, level with your feet" % [JOBS[job], brush * 3.0]
	if above:
		doing = ("Ramp going %s" % ("up" if ramp_up else "down") if laying_ramp else "Room and hall") + ", %.1f m tall" % tall
	_show_sign()
	_show_cracks()
	plan.show_lines(above or plan.left() > 0 or not plan.is_counted())
	_here.visible = above
	_here.position = walker.position + Vector3(0, 1.0, 0)
	_squares.visible = above and level < SURFACE
	_squares.position = Vector3(_focus.x, level + 0.02, _focus.z)
	var gained := ""
	if _gained_for > 0.0:
		gained = "   (%+.0f rock%s)" % [_gained, ", %+d ORE" % _gained_ore if _gained_ore > 0 else ""]
	_words.text = "DIG TEST   %s   |   %s   |   %s\nOre %d   Rock %.0f%s\n%d fps, slowest frame in the last 2 s: %.0f ms\n%s" % [
		doing, DigRules.DRILLS[drill].name, "%.0f m under the surface" % deep if deep > 2.0 else "on the surface", ore, rock, gained,
		Engine.get_frames_per_second(), _worst_shown, (HELP_ABOVE % ("   (press 2 again for a ramp going %s)" % ("down" if ramp_up else "up") if laying_ramp else "")) if above else help]


## How much of the bite's health is gone, from 0 to 1, damage from earlier included.
func _broken_share() -> float:
	return 0.0 if _bite.is_empty() or _bite.whole <= 0.0 else clampf(1.0 - (_bite.health - _dealt) / _bite.whole, 0.0, 1.0)


## The ground itself shows how a bite is coming along: cracks spread where you drill as it weakens.
func _show_cracks() -> void:
	var shown: bool = _busy and not _bite.is_empty() and _bite.whole > 0.0
	RenderingServer.global_shader_parameter_set(&"crack_share", _broken_share() if shown else 0.0)
	if shown:
		var spot: Vector3 = _bite.spot
		RenderingServer.global_shader_parameter_set(&"crack_at", Vector4(spot.x, spot.y, spot.z, brush * 1.1))


## How much this drill struggles with the ground it is in, from 0 to 1.
func _struggle() -> float:
	if _bite.is_empty():
		return 0.0
	var seconds := DigRules.toughness(_bite.material, drill) / (DigRules.DRILLS[drill].power as float)
	return clampf(inverse_lerp(log(0.03), log(2.0), log(seconds)), 0.0, 1.0)


## The big line at the bottom: is the drill locked, and how is the plan coming along?
func _show_sign() -> void:
	var words := ""
	var color := Color(0.45, 0.88, 1.0)
	if above:
		words = "Laying out at the surface" if level >= SURFACE else "Laying out %.1f m down" % (ground.natural_height(_focus.x, _focus.z) - level)
		if not plan.reachable:
			words += "\nPart of the plan has no way in yet. Join it up, or add a ramp from the surface"
			color = Color(1.0, 0.72, 0.3)
	elif plan.parts.is_empty():
		words = ""
	elif not locked:
		words = "DRILL UNLOCKED: it digs anywhere.  Z locks it to your plan"
		color = Color(0.85, 0.85, 0.85)
	else:
		words = "DRILL LOCKED TO YOUR PLAN   %d%% dug" % floori(plan.done() * 100.0)
		if plan.left() == 0 and plan.is_counted():
			words = "PLAN FINISHED.  Z unlocks the drill"
			color = Color(0.5, 1.0, 0.6)
		elif _missing_for > 0.0:
			words += "\nThat rock is outside the plan"
			color = Color(1.0, 0.45, 0.4)
		elif job == Job.LEVEL:
			words += "\nLevel is off while locked. The plan keeps the floors flat"
		elif not plan.reachable:
			words += "\nPart of the plan has no way in. Unlock to dig your way there"
			color = Color(1.0, 0.72, 0.3)
	_sign.text = words
	_sign.modulate = color


func _aim() -> Dictionary:
	var from := walker.position + Vector3(0, Walker.EYE_HEIGHT, 0)
	var facing := Basis(Vector3.UP, walker.look_yaw) * Basis(Vector3.RIGHT, walker.look_pitch)
	var toward := -facing.z * REACH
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


## A box one unit across, stretched to the part being dragged out.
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


func _make_marks() -> void:
	var body := CylinderMesh.new()
	body.top_radius = 0.0
	body.bottom_radius = 0.7
	body.height = 2.0
	var bright := StandardMaterial3D.new()
	bright.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bright.albedo_color = Color(1.0, 0.62, 0.22)
	bright.no_depth_test = true
	_here.mesh = body
	_here.material_override = bright
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE * 160.0
	var lines := ShaderMaterial.new()
	lines.shader = preload("res://squares.gdshader")
	_squares.mesh = sheet
	_squares.material_override = lines
	for mark: MeshInstance3D in [_here, _squares]:
		mark.visible = false
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(mark)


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
	var file := FileAccess.open(save_path + ".plan", FileAccess.WRITE)
	file.store_var({"parts": plan.parts, "locked": locked})
	file.close()
	var saving := ground.save()
	while not saving.is_complete() and not saving.is_aborted():
		await get_tree().process_frame
	ground.terrain.stream.flush()
	get_tree().quit()


static func _held(key: Key) -> float:
	return float(Input.is_physical_key_pressed(key))
