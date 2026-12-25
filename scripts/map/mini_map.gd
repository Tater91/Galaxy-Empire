class_name MiniMap
extends Control
## The round map in the corner. The top is the way you face. It shows your base, ore you have
## scanned, the edges of the zone, and machines you have noticed.

const WIDTH: float = 210.0
## Meters shown from the middle to the rim.
const REACH: float = 110.0
const ORE := Color(1.0, 0.62, 0.22)
const DRONE := Color(0.45, 0.9, 1.0)

var _facts: MapFacts
var _player: Player
var _view: ViewSwitch
var _drone: Drone
var _scanner: Scanner
var _look: ShaderMaterial
var _marks: Control
var _words: Label
## Asked for only now and then, because it goes through every rock on the planet.
var _ore: Array[OreFind] = []
var _ore_in: float = 0.0


func setup(facts: MapFacts, player: Player, view: ViewSwitch, drone: Drone, scanner: Scanner) -> void:
	_facts = facts
	_player = player
	_view = view
	_drone = drone
	_scanner = scanner
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -WIDTH - 28
	offset_right = -28
	offset_top = 24
	offset_bottom = 24 + WIDTH
	var disk := ColorRect.new()
	disk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_look = ShaderMaterial.new()
	_look.shader = preload("res://scripts/map/mini_map.gdshader")
	_look.set_shader_parameter(&"reach", REACH)
	disk.material = _look
	add_child(disk)
	disk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marks = Control.new()
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_marks)
	_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marks.draw.connect(_draw_marks)
	_words = Label.new()
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_words.add_theme_font_size_override(&"font_size", 17)
	_words.add_theme_color_override(&"font_color", Hud.INK)
	_words.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.7))
	_words.add_theme_constant_override(&"outline_size", 7)
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_words)
	_words.position = Vector2(-20, WIDTH + 2)
	_words.size.x = WIDTH + 40


func _process(delta: float) -> void:
	var middle := _middle()
	_facts.dress(_look)
	var home := Loop.home_flat(middle)
	_look.set_shader_parameter(&"middle", home)
	_look.set_shader_parameter(&"turned", -_heading())
	_ore_in -= delta
	if _ore_in <= 0.0:
		_ore_in = 0.3
		_ore = _scanner.known()
	var zone := Zones.at(middle)
	_words.text = "%s   (M: globe)" % Zones.name_of(zone)
	_words.modulate = Color.WHITE.lerp(MapFacts.HOLDER_COLORS[_facts.holders[zone]], 0.55)
	_marks.queue_redraw()


## From above it follows the camera, so it shows the ground you are looking at.
func _middle() -> Vector2:
	var spot := _view.looking_at() if _view.overhead else _player.global_position
	return Vector2(spot.x, spot.z)


func _heading() -> float:
	return _view.heading() if _view.overhead else _player.look_yaw


## Where a flat spot falls on the map, from its middle. The rim is at 1.
func place(spot: Vector2) -> Vector2:
	return Loop.route(_middle(), spot).rotated(_heading()) / REACH


func _draw_marks() -> void:
	var middle := _marks.size * 0.5
	var out := WIDTH * 0.5 * 0.955
	for find: OreFind in _ore:
		var at := place(Vector2(find.spot.x, find.spot.z))
		if at.length() < 0.96:
			var color := ORE if find.left > 0 else Color(0.7, 0.7, 0.72)
			_marks.draw_colored_polygon(ScanHud.diamond(middle + at * out, 5.0), color)
	for building: Building in _facts.buildings():
		var at := place(Vector2(building.position.x, building.position.z))
		if at.length() < 0.97:
			_marks.draw_rect(Rect2(middle + at * out - Vector2(1.5, 1.5), Vector2(3, 3)), MapFacts.HOLDER_COLORS[MapFacts.Holder.YOU])
	for post: RemnantPost in _facts.posts:
		var at := place(Vector2(post.position.x, post.position.z))
		if post.standing and post.found and at.length() < 0.96:
			_marks.draw_rect(Rect2(middle + at * out - Vector2(5, 5), Vector2(10, 10)), MapFacts.HOLDER_COLORS[MapFacts.Holder.REMNANT], false, 2.0)
	for raider: Raider in _facts.machines():
		var at := place(Vector2(raider.position.x, raider.position.z))
		if at.length() < 0.97:
			_marks.draw_circle(middle + at * out, 5.0 if raider is Breaker else 3.5, MapFacts.HOLDER_COLORS[MapFacts.Holder.REMNANT])
	var drone_at := place(Vector2(_drone.position.x, _drone.position.z))
	if drone_at.length() < 0.97:
		_marks.draw_circle(middle + drone_at * out, 3.0, DRONE)
	_draw_way_home(middle, out)
	_draw_north(middle, out)
	if _view.overhead:
		var you := place(Vector2(_player.position.x, _player.position.z))
		if you.length() < 0.97:
			_marks.draw_circle(middle + you * out, 4.0, Color(1.0, 0.55, 0.15))
	else:
		_marks.draw_colored_polygon([middle + Vector2(0, -8), middle + Vector2(5.5, 6), middle + Vector2(0, 3), middle + Vector2(-5.5, 6)], Color.WHITE)


## Once your base is off the map, an arrow on the rim points the short way back to it.
func _draw_way_home(middle: Vector2, out: float) -> void:
	var base := place(_facts.base())
	if base.length() < 0.96:
		return
	var way := base.normalized()
	var tip := middle + way * out * 0.93
	var color := MapFacts.HOLDER_COLORS[MapFacts.Holder.YOU]
	_marks.draw_colored_polygon([tip, tip - way * 13.0 + way.orthogonal() * 7.0, tip - way * 13.0 - way.orthogonal() * 7.0], color)
	var font := get_theme_default_font()
	var words := "%d m" % roundi(base.length() * REACH)
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var at := middle + way * out * 0.70 + Vector2(-wide * 0.5, 5)
	_marks.draw_string_outline(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 6, Color(0, 0, 0, 0.75))
	_marks.draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)


func _draw_north(middle: Vector2, out: float) -> void:
	var at := middle + Vector2.UP.rotated(_heading()) * out * 0.9 + Vector2(-5, 5)
	_marks.draw_string_outline(get_theme_default_font(), at, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 6, Color(0, 0, 0, 0.75))
	_marks.draw_string(get_theme_default_font(), at, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Hud.INK)
