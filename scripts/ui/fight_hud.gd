class_name FightHud
extends Control
## Drawn over the game: health, heat, reload, hit marks, and where you are being shot from.

const HURT_TIME: float = 1.4
const ARRIVE_TIME: float = 7.0
const ENDING_TIME: float = 7.0
const GOOD := Color(0.45, 1.0, 0.75)
const BAD := Color(1.0, 0.28, 0.20)
const BACK := Color(0.05, 0.08, 0.10, 0.72)

var _tuning: Tuning
var _player: Player
var _arms: Arms
var _fight: Fight
var _raid: Raid
var _posts: Array[RemnantPost]
var _view: ViewSwitch
## Where each recent hit came from, and how long ago.
var _hurts: Array[Dictionary] = []
var _since_hit: float = INF
var _hit_result: Raider.Result = Raider.Result.HIT
var _since_start: float = INF
var _flash: float = 0.0
var _since_ending: float = INF
var _ending_won: bool = false


func setup(tuning: Tuning, player: Player, arms: Arms, fight: Fight, raid: Raid, posts: Array[RemnantPost], view: ViewSwitch) -> void:
	_tuning = tuning
	_player = player
	_arms = arms
	_fight = fight
	_raid = raid
	_posts = posts
	_view = view
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	player.hurt.connect(func(from: Vector3) -> void:
		_hurts.append({"from": from, "age": 0.0})
		_flash = 1.0)
	player.woke_up.connect(_hurts.clear)
	fight.started.connect(func() -> void: _since_start = 0.0)
	raid.won.connect(_show_ending.bind(true))
	raid.lost.connect(func(_plates: int) -> void: _show_ending(false))
	fight.scored.connect(func(result: Raider.Result) -> void:
		_since_hit = 0.0
		_hit_result = result)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_since_hit += delta
	_since_start += delta
	_since_ending += delta
	_flash = maxf(0.0, _flash - delta * 2.5)
	for hurt: Dictionary in _hurts:
		hurt["age"] += delta
	_hurts = _hurts.filter(func(hurt: Dictionary) -> bool: return hurt["age"] < HURT_TIME)
	queue_redraw()


func _draw() -> void:
	var middle := size * 0.5
	_draw_edges()
	_draw_health()
	_draw_countdown()
	_draw_ending()
	if _view.blend <= 0.0 or _view.blend >= 1.0:
		_draw_breakers()
		for post: RemnantPost in _posts:
			_draw_post(post)
	if _player.down:
		_banner("You're down. You wake up at your base in %d" % ceili(maxf(_player.wakes_in, 0.0)), middle.y - 120.0, INF)
		return
	if _view.overhead:
		if not _hurts.is_empty():
			_banner("Your body is being shot! Press Tab to drop back in", 170.0, 9.0)
		return
	if _view.blend > 0.0:
		return
	if _since_start < ARRIVE_TIME and _fight.active:
		_arrow(middle, _fight.came_from, Color(1.0, 0.78, 0.30, 0.9 * (1.0 - _since_start / ARRIVE_TIME)))
	if _raid.counting():
		_arrow(middle, _raid.side, Color(1.0, 0.78, 0.30, 0.45))
	for hurt: Dictionary in _hurts:
		_arrow(middle, hurt["from"], Color(BAD, 0.9 * (1.0 - hurt["age"] / HURT_TIME)))
	_draw_hit_mark(middle)
	_draw_gun(middle)


func _show_ending(won: bool) -> void:
	_ending_won = won
	_since_ending = 0.0


## Won or lost, too big to miss, in either view.
func _draw_ending() -> void:
	if _since_ending > ENDING_TIME:
		return
	var y := size.y * 0.36
	var fade := clampf((ENDING_TIME - _since_ending) / 1.0, 0.0, 1.0)
	var color := Color(GOOD if _ending_won else BAD, fade)
	draw_rect(Rect2(0, y - 62, size.x, 84), Color(BACK, BACK.a * fade))
	draw_string(get_theme_default_font(), Vector2(0, y), "RAID WON" if _ending_won else "RAID LOST", HORIZONTAL_ALIGNMENT_CENTER, size.x, 60, color)


## A bent bar around the crosshair, pointing the way you would have to turn.
func _arrow(middle: Vector2, from: Vector3, color: Color) -> void:
	var away := Loop.flat(_player.global_position, from)
	var turn := wrapf(atan2(-away.x, -away.y) - _player.look_yaw, -PI, PI)
	var angle := -PI * 0.5 - turn
	draw_arc(middle, 150.0, angle - 0.22, angle + 0.22, 14, color, 9.0, true)


func _draw_hit_mark(middle: Vector2) -> void:
	var lasts := 0.3 if _hit_result == Raider.Result.WRECKED else 0.14
	if _since_hit > lasts:
		return
	var wrecked := _hit_result == Raider.Result.WRECKED
	var plain := Color(0.6, 0.6, 0.65) if _hit_result == Raider.Result.ARMOR else Color.WHITE
	var color := Color(BAD if wrecked else plain, 1.0 - _since_hit / lasts)
	for corner: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		draw_line(middle + corner * 7.0, middle + corner * (18.0 if wrecked else 13.0), color, 2.5, true)


func _draw_gun(middle: Vector2) -> void:
	var at := middle + Vector2(-60, 36)
	if _arms.tool == Arms.Tool.RIFLE and _arms.heat > 0.0:
		_bar(at, Vector2(120, 7), _arms.heat, BAD if _arms.overheated else Color(1.0, 0.78, 0.30))
		if _arms.overheated:
			_label("Too hot", at + Vector2(60, 28), 16, BAD)
	elif _arms.tool == Arms.Tool.LAUNCHER:
		if _arms.reload > 0.0:
			_bar(at, Vector2(120, 7), 1.0 - _arms.reload / _tuning.launcher_reload, Color(1.0, 0.78, 0.30))
		draw_arc(middle, 22.0, 0.0, TAU, 32, Color(1, 1, 1, 0.55), 1.5, true)


## How long until the next wave, up top where the task is.
func _draw_countdown() -> void:
	if not _raid.counting():
		return
	var seconds := ceili(_raid.left)
	var what := "Raid" if _raid.phase == Raid.Phase.COUNTDOWN else "Wave %d of %d" % [_raid.wave + 1, _raid.waves()]
	_banner("%s in %d:%02d      G: bring it on" % [what, seconds / 60, seconds % 60], size.y - 175.0, INF, 22)


## A bar over each Breaker, so you can tell what is hurting it.
func _draw_breakers() -> void:
	for raider: Raider in _fight.raiders:
		var head := raider.global_position + Vector3(0, 2.0, 0)
		if not raider is Breaker or _view.camera.is_position_behind(head):
			continue
		var at := _view.camera.unproject_position(head)
		_bar(at - Vector2(35, 0), Vector2(70, 7), raider.health / raider.max_health, BAD)


## The same over each damaged building of a Remnant outpost.
func _draw_post(post: RemnantPost) -> void:
	for part: RemnantPart in post.parts:
		var head := part.global_position + Vector3(0, 6.0 if part.kind == RemnantPart.Kind.CORE else 3.6, 0)
		var far := head.distance_to(_view.camera.global_position) > 70.0
		if part.health >= part.max_health or far or _view.camera.is_position_behind(head):
			continue
		var at := _view.camera.unproject_position(head)
		_bar(at - Vector2(45, 0), Vector2(90, 7), part.health / part.max_health, BAD)


func _draw_health() -> void:
	var share := _player.health / _tuning.player_health
	var at := Vector2(28, size.y - 96)
	_bar(at, Vector2(240, 16), share, BAD.lerp(GOOD, smoothstep(0.2, 0.7, share)))
	draw_string_outline(get_theme_default_font(), at + Vector2(0, -8), "Health", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 6, Color(0, 0, 0, 0.6))
	draw_string(get_theme_default_font(), at + Vector2(0, -8), "Health", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Hud.INK)


## Red creeping in from the sides when you are hit or nearly down.
func _draw_edges() -> void:
	var low := 1.0 - smoothstep(0.0, 0.4, _player.health / _tuning.player_health)
	var strength := clampf(_flash * 0.45 + low * 0.4, 0.0, 0.6)
	if strength <= 0.01:
		return
	var solid := Color(0.7, 0.03, 0.02, strength)
	var clear := Color(solid, 0.0)
	var deep := size.y * 0.22
	var a := Vector2.ZERO
	var b := Vector2(size.x, 0)
	var c := size
	var d := Vector2(0, size.y)
	var inner: Array[Vector2] = [a + Vector2(deep, deep), b + Vector2(-deep, deep), c - Vector2(deep, deep), d + Vector2(deep, -deep)]
	var outer: Array[Vector2] = [a, b, c, d]
	for i: int in 4:
		var next := (i + 1) % 4
		draw_polygon([outer[i], outer[next], inner[next], inner[i]], [solid, solid, clear, clear])


func _bar(at: Vector2, bar_size: Vector2, share: float, color: Color) -> void:
	draw_rect(Rect2(at - Vector2(3, 3), bar_size + Vector2(6, 6)), BACK)
	draw_rect(Rect2(at, Vector2(bar_size.x * clampf(share, 0.0, 1.0), bar_size.y)), color)


func _banner(text: String, height: float, blink: float, font_size: int = 30) -> void:
	var color := BAD
	if is_finite(blink):
		color = BAD.lerp(Color.WHITE, 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.001 * blink))
	var wide := get_theme_default_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_rect(Rect2(size.x * 0.5 - wide * 0.5 - 24, height - font_size * 1.2, wide + 48, font_size * 1.8), BACK)
	_label(text, Vector2(size.x * 0.5, height), font_size, color)


func _label(text: String, center: Vector2, font_size: int, color: Color) -> void:
	var font := get_theme_default_font()
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, center - Vector2(wide * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
