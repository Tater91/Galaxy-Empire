class_name ScanHud
extends Control
## Marks on the screen for ore the scanner found. On foot they fade a while after a scan.
## From above they stay up, so the view doubles as your ore map.

const ORE := Color(1.0, 0.62, 0.22)
const EMPTY := Color(0.70, 0.70, 0.72)
const BACK := Color(0.05, 0.08, 0.10, 0.72)
const FADE_TIME: float = 2.0
## Room left at the screen edges. More at the top and bottom, where the words are.
const EDGE := Vector2(70, 150)

var _scanner: Scanner
var _player: Player
var _view: ViewSwitch


func setup(scanner: Scanner, player: Player, view: ViewSwitch) -> void:
	_scanner = scanner
	_player = player
	_view = view
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var on_foot := _view.blend <= 0.0
	if not on_foot and _view.blend < 1.0:
		return
	var strength := clampf(_scanner.marks_left / FADE_TIME, 0.0, 1.0) if on_foot else 0.9
	if strength <= 0.0:
		return
	for find: OreFind in _scanner.known():
		_draw_mark(find, on_foot, strength)


func _draw_mark(find: OreFind, on_foot: bool, strength: float) -> void:
	var camera := _view.camera
	var over := find.spot + Vector3(0, 1.9, 0)
	var local := camera.global_transform.affine_inverse() * over
	var middle := size * 0.5
	var inside := Rect2(EDGE, size - EDGE * 2.0) if on_foot else Rect2(Vector2.ZERO, size)
	var spot := camera.unproject_position(over)
	var seen := local.z < 0.0 and inside.has_point(spot)
	if not seen:
		# From above, only what is on the screen. On foot, point the way at the screen edge.
		if not on_foot:
			return
		var way := Vector2(local.x, -local.y)
		if local.z >= 0.0:
			# Behind you: always point to the side you would turn to.
			way = Vector2(1.0 if local.x >= 0.0 else -1.0, 0.0)
		way = way.normalized()
		var room := inside.size * 0.5
		spot = middle + way * minf(room.x / maxf(absf(way.x), 0.001), room.y / maxf(absf(way.y), 0.001))
		draw_colored_polygon([spot + way * 26.0, spot + way * 15.0 + way.orthogonal() * 9.0, spot + way * 15.0 - way.orthogonal() * 9.0], Color(ORE, strength))
	var color := Color(ORE if find.left > 0 else EMPTY, strength)
	draw_colored_polygon(_diamond(spot, 11.0), Color(BACK, strength * 0.8))
	draw_colored_polygon(_diamond(spot, 7.0), color)
	if seen:
		var words := words_for(find, _player.global_position if on_foot else Vector3.INF)
		var font := get_theme_default_font()
		var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		var at := spot + Vector2(-wide * 0.5, -18)
		draw_string_outline(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 7, Color(0, 0, 0, 0.7 * strength))
		draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, color)


## "120 ore, 34 m", with how far down it is if it is buried. Leaves out the distance from above.
static func words_for(find: OreFind, from: Vector3) -> String:
	var words := "%d ore" % find.left if find.left > 0 else "Dug out"
	if from.is_finite():
		words += ", %d m" % roundi(from.distance_to(find.spot))
	if find.depth >= 1.0:
		words += ", %d m down" % roundi(find.depth)
	return words


static func _diamond(at: Vector2, reach: float) -> PackedVector2Array:
	return [at + Vector2(0, -reach), at + Vector2(reach, 0), at + Vector2(0, reach), at + Vector2(-reach, 0)]
