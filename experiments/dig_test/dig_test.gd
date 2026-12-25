extends Node3D
## A small place to try digging. Not the real game: no trees, base or raid here.

enum Job { DIG, RAISE, FLATTEN }

const JOBS: Array[String] = ["Dig", "Build up", "Flatten"]
const REACH: float = 7.0
const SAVE: String = "user://dig_test.sqlite"
const HELP: String = "1 Dig   2 Build up   3 Flatten   |   hold left-click: use it   |   wheel: size\nW A S D walk, Shift run, Space jump   |   Tab: look from above   |   L: lamp   |   Esc: quit (your digging is saved)"
const HELP_ABOVE: String = "W A S D slide   |   hold the wheel and move the mouse: turn   |   wheel: zoom\nQ / E: cut deeper or shallower to see into the mine   |   Tab: back to your body"

var ground: DigGround = DigGround.new()
var walker: Walker = Walker.new()
var camera: Camera3D = Camera3D.new()
var job: Job = Job.DIG
var brush: float = 1.8
var above: bool = false
var ore: int = 0
var cut: float = 0.0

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


func _ready() -> void:
	get_tree().auto_accept_quit = false
	add_child(ground)
	ground.build(256.0, 7, SAVE)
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
	if click != null and click.pressed and click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var up := click.button_index == MOUSE_BUTTON_WHEEL_UP
		if above:
			_zoom = clampf(_zoom * (0.88 if up else 1.12), 14.0, 110.0)
		else:
			brush = clampf(brush + (0.3 if up else -0.3), 1.2, 4.0)
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_1, KEY_2, KEY_3:
			job = (key.physical_keycode - KEY_1) as Job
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
	if not above and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		if _wait <= 0.0:
			_wait = 0.12
			use_tool()
	else:
		_level = NAN
	_drop_hut(delta)


func use_tool() -> void:
	var hit := _aim()
	if hit.is_empty():
		return
	var spot: Vector3 = hit.position
	match job:
		Job.DIG:
			ore += ground.dig(spot - hit.normal * brush * 0.35, brush)
		Job.RAISE:
			if spot.distance_to(walker.position + Vector3(0, 0.9, 0)) > brush + 1.0:
				ground.raise(spot - hit.normal * brush * 0.45, brush)
		Job.FLATTEN:
			if is_nan(_level):
				_level = walker.position.y
			ground.flatten(Vector3(spot.x, _level, spot.z), brush * 1.5, 4)


func _process(delta: float) -> void:
	if ground.is_ready():
		_worst = maxf(_worst, delta * 1000.0)
	_since += delta
	if _since > 2.0:
		_worst_shown = _worst
		_worst = 0.0
		_since = 0.0
	var hit := {} if above else _aim()
	_brush_ball.visible = not hit.is_empty()
	if not hit.is_empty():
		_brush_ball.position = hit.position
		_brush_ball.scale = Vector3.ONE * brush * 2.0
	if above:
		var tilt := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, deg_to_rad(-62))
		camera.transform = Transform3D(tilt, _focus + tilt.z * _zoom)
	else:
		var facing := Basis(Vector3.UP, walker.look_yaw) * Basis(Vector3.RIGHT, walker.look_pitch)
		camera.transform = Transform3D(facing, walker.get_global_transform_interpolated().origin + Vector3(0, Walker.EYE_HEIGHT, 0))
	camera.fov = 50.0 if above else 78.0
	_lamp.transform = camera.transform
	_hut.visible = not above or _hut.position.y < cut
	# Sunlight would stop at the hidden ground, so the cut view is lit from straight above without shadows.
	_sun.shadow_enabled = not (above and cut < 34.0)
	var deep := ground.natural_height(walker.position.x, walker.position.z) - walker.position.y
	_words.text = "DIG TEST   %s   size %.1f m   ore %d   %s\n%d fps, slowest frame in the last 2 s: %.0f ms\n%s" % [
		JOBS[job], brush, ore, "%.0f m under the surface" % deep if deep > 2.0 else "on the surface",
		Engine.get_frames_per_second(), _worst_shown, HELP_ABOVE if above else HELP]


func _aim() -> Dictionary:
	var from := walker.position + Vector3(0, Walker.EYE_HEIGHT, 0)
	var facing := Basis(Vector3.UP, walker.look_yaw) * Basis(Vector3.RIGHT, walker.look_pitch)
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - facing.z * REACH, DigGround.LAYER_GROUND))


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
	var saving := ground.save()
	while not saving.is_complete() and not saving.is_aborted():
		await get_tree().process_frame
	ground.terrain.stream.flush()
	get_tree().quit()


static func _held(key: Key) -> float:
	return float(Input.is_physical_key_pressed(key))
