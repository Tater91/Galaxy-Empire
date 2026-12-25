class_name GlobeMap
extends Control
## The whole planet as a globe, with its zones, who holds each one and what is in it.
## Every place is on it exactly once, as on a real globe. Drag to spin it. The game keeps running behind it.

const BALL: float = 660.0
## How far you can tip a pole toward you, in radians.
const TIP: float = 1.35
## The shader leaves this much room around the ball for its air.
const AIR: float = 1.12

var _facts: MapFacts
var _player: Player
var _look: ShaderMaterial
var _marks: Control
var _ball: ColorRect
var _rows: Array[Label] = []
## East and north of the spot that faces you, in radians.
var _middle: Vector2


func setup(facts: MapFacts, player: Player) -> void:
	_facts = facts
	_player = player
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back := ColorRect.new()
	back.color = Color(0.02, 0.02, 0.06, 0.95)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ball = ColorRect.new()
	_ball.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_look = ShaderMaterial.new()
	_look.shader = preload("res://scripts/map/globe_map.gdshader")
	_ball.material = _look
	add_child(_ball)
	_ball.set_anchors_preset(Control.PRESET_CENTER)
	var wide := BALL * AIR
	_ball.offset_left = -200 - wide * 0.5
	_ball.offset_right = -200 + wide * 0.5
	_ball.offset_top = -wide * 0.5
	_ball.offset_bottom = wide * 0.5
	_marks = Control.new()
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_marks)
	_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marks.draw.connect(_draw_marks)
	var list := VBoxContainer.new()
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_theme_constant_override(&"separation", 9)
	add_child(list)
	list.set_anchors_preset(Control.PRESET_CENTER)
	list.offset_left = 230
	list.offset_top = -340
	_row(list, 28).text = "Verath"
	for zone: int in Zones.ALL.size():
		_rows.append(_row(list, 18))
	_row(list, 16).text = "\nDrag to spin it.   M or Esc closes it."


func open() -> void:
	var here := _angles(Vector2(_player.position.x, _player.position.z))
	_middle = Vector2(here.x, clampf(here.y, -TIP, TIP))
	_update_words()
	move_to_front()
	visible = true
	_process(0.0)


func spin(motion: Vector2) -> void:
	var turn := motion / (BALL * 0.5)
	_middle = Vector2(wrapf(_middle.x - turn.x, -PI, PI), clampf(_middle.y + turn.y, -TIP, TIP))


func _process(_delta: float) -> void:
	if not visible:
		return
	_facts.dress(_look)
	_look.set_shader_parameter(&"turned", _turned())
	_marks.queue_redraw()


## Where a spot on the planet falls on the screen. Endless if it is around the back.
func place(spot: Vector2) -> Vector2:
	var drawn := Loop.on_globe(spot) * _turned()
	if drawn.z <= 0.0:
		return Vector2.INF
	return _ball.position + _ball.size * 0.5 + Vector2(drawn.x, -drawn.y) * BALL * 0.5


## How far east and north a spot is, in radians.
static func _angles(spot: Vector2) -> Vector2:
	var home := Loop.home_flat(spot)
	return Vector2(home.x / Loop.size * TAU, -home.y / Loop.pole * PI * 0.5)


## From the globe as drawn to the globe itself.
func _turned() -> Basis:
	return Basis(Vector3.UP, _middle.x) * Basis(Vector3.RIGHT, -_middle.y)


func _update_words() -> void:
	var here := Vector2(_player.position.x, _player.position.z)
	for zone: int in _rows.size():
		var holder := _facts.holders[zone]
		var where := "you are here" if Zones.at(here) == zone else "%d m away" % roundi(Loop.route(here, Zones.middle_of(zone)).length())
		_rows[zone].text = "%s   (%s)\n%s.  %s" % [Zones.name_of(zone), where, MapFacts.HOLDER_WORDS[holder], _facts.ore_words(zone)]
		_rows[zone].add_theme_color_override(&"font_color", MapFacts.HOLDER_COLORS[holder].lerp(Color.WHITE, 0.25))


func _row(list: Control, font_size: int) -> Label:
	var row := Label.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_font_size_override(&"font_size", font_size)
	row.add_theme_color_override(&"font_color", Hud.INK)
	row.add_theme_constant_override(&"line_spacing", 0)
	list.add_child(row)
	return row


func _draw_marks() -> void:
	for zone: int in Zones.ALL.size():
		var at := place(Zones.middle_of(zone))
		if at.is_finite():
			_say(Zones.name_of(zone), at - Vector2(0, 26), 17, MapFacts.HOLDER_COLORS[_facts.holders[zone]].lerp(Color.WHITE, 0.3))
	for post: RemnantPost in _facts.posts:
		var at := place(Vector2(post.position.x, post.position.z))
		if post.standing and post.found and at.is_finite():
			_marks.draw_rect(Rect2(at - Vector2(6, 6), Vector2(12, 12)), MapFacts.HOLDER_COLORS[MapFacts.Holder.REMNANT], false, 2.5)
	for raider: Raider in _facts.machines():
		var at := place(Vector2(raider.position.x, raider.position.z))
		if at.is_finite():
			_marks.draw_circle(at, 3.0, MapFacts.HOLDER_COLORS[MapFacts.Holder.REMNANT])
	var base := place(_facts.base())
	if base.is_finite():
		var color := MapFacts.HOLDER_COLORS[MapFacts.Holder.YOU]
		_marks.draw_rect(Rect2(base - Vector2(5, 5), Vector2(10, 10)), color)
		_say("Base", base + Vector2(0, 22), 14, color)
	var here := Vector2(_player.position.x, _player.position.z)
	var you := place(here)
	var ahead := place(here + Vector2.UP.rotated(-_player.look_yaw) * 2.0)
	if you.is_finite() and ahead.is_finite():
		var way := you.direction_to(ahead)
		_marks.draw_colored_polygon([you + way * 13.0, you - way * 8.0 + way.orthogonal() * 8.0, you - way * 3.0, you - way * 8.0 - way.orthogonal() * 8.0], Color.WHITE)


func _say(words: String, at: Vector2, font_size: int, color: Color) -> void:
	var font := get_theme_default_font()
	var from := at - Vector2(font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * 0.5, 0)
	_marks.draw_string_outline(font, from, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 8, Color(0, 0, 0, 0.75))
	_marks.draw_string(font, from, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
