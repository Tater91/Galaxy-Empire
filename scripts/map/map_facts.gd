class_name MapFacts
extends RefCounted
## What you know about the planet. Both maps draw from this, so they always agree.

enum Holder { NOBODY, YOU, REMNANT }

const HOLDER_WORDS: Dictionary[Holder, String] = {Holder.NOBODY: "Held by nobody", Holder.YOU: "Yours", Holder.REMNANT: "Held by the Remnant"}
const HOLDER_COLORS: Dictionary[Holder, Color] = {
	Holder.NOBODY: Color(0.75, 0.80, 0.78),
	Holder.YOU: Color(0.35, 1.0, 0.75),
	Holder.REMNANT: Color(1.0, 0.28, 0.20),
}
## Meters of ground for each dot of the ground picture.
const DOT: float = 5.0
## As far from a border as the maps need to know. The same as in planet_map.gdshaderinc.
const BORDER: float = 50.0
const LOOK_EVERY: float = 0.2
## You notice a quiet machine if it is this close, near the middle of your view, and in the open.
const NOTICE_WITHIN: float = 75.0
const NOTICE_VIEW: float = 0.72

var ground: ImageTexture
var _zones: ImageTexture
var _borders: ImageTexture
var holders: Array[Holder] = []
var posts: Array[RemnantPost] = []

var _world: VerathPatch
var _player: Player
var _view: ViewSwitch
var _outpost: Outpost
var _fight: Fight
var _look_in: float = 0.0


func _init(world: VerathPatch, player: Player, view: ViewSwitch, outpost: Outpost, fight: Fight, new_posts: Array[RemnantPost]) -> void:
	_world = world
	_player = player
	_view = view
	_outpost = outpost
	_fight = fight
	posts = new_posts
	_picture()
	_find_holders()


func update(delta: float) -> void:
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = LOOK_EVERY
	_find_holders()
	if _view.blend <= 0.0 and not _player.down:
		_notice()


## A scan gives away the machines it passes over.
func scanned(from: Vector3, reach: float) -> void:
	for raider: Raider in _fight.calm:
		if Loop.flat(from, raider.position).length() < reach:
			raider.spotted = true


## Machines worth a dot: any that are after you, and quiet ones you have noticed.
func machines() -> Array[Raider]:
	var result := _fight.raiders.duplicate()
	result.append_array(_fight.calm.filter(func(raider: Raider) -> bool: return raider.spotted))
	return result


func buildings() -> Array[Building]:
	return _outpost.buildings.values()


## Your first smelter, or the pod.
func base() -> Vector2:
	for building: BuildingState in _outpost.state.buildings:
		if building.kind == Blueprint.SMELTER:
			return _outpost.state.center_of(building)
	return VerathPatch.POD_AT


## "5 ore rocks, 2 rich"
func ore_words(zone: int) -> String:
	var count := 0
	var rich := 0
	for deposit: Deposit in _outpost.deposits:
		if Zones.at(Vector2(deposit.position.x, deposit.position.z)) == zone:
			count += 1
			rich += int(deposit.rich)
	return "%d ore rocks%s" % [count, ", %d rich" % rich if rich > 0 else ""]


## Dresses up a map's shader with what never changes and with who holds what.
func dress(look: ShaderMaterial) -> void:
	look.set_shader_parameter(&"ground", ground)
	look.set_shader_parameter(&"zones", _zones)
	look.set_shader_parameter(&"borders", _borders)
	look.set_shader_parameter(&"planet", Vector2(Loop.size, Loop.pole * 2.0))
	var tints: Array[Color] = []
	for holder: Holder in holders:
		tints.append(Color(HOLDER_COLORS[holder], 0.0 if holder == Holder.NOBODY else 0.26))
	look.set_shader_parameter(&"owners", PackedColorArray(tints))


## Zones can't be claimed yet. For now home is yours, and so is any other you build in.
func _find_holders() -> void:
	holders.resize(Zones.ALL.size())
	holders.fill(Holder.NOBODY)
	for post: RemnantPost in posts:
		if post.standing:
			holders[Zones.at(Vector2(post.position.x, post.position.z))] = Holder.REMNANT
	for building: BuildingState in _outpost.state.buildings:
		holders[Zones.at(_outpost.state.center_of(building))] = Holder.YOU
	holders[Zones.HOME] = Holder.YOU


func _notice() -> void:
	var eye := _player.eye_transform()
	for raider: Raider in _fight.calm:
		if raider.spotted:
			continue
		var way := raider.position - eye.origin
		if way.length() > NOTICE_WITHIN or way.normalized().dot(-eye.basis.z) < NOTICE_VIEW:
			continue
		var line := PhysicsRayQueryParameters3D.create(eye.origin, raider.position, VerathPatch.LAYER_GROUND | VerathPatch.LAYER_SOLID)
		if _world.get_world_3d().direct_space_state.intersect_ray(line).is_empty():
			raider.spotted = true


func _picture() -> void:
	var dots := Vector2i((Vector2(Loop.size, Loop.pole * 2.0) / DOT).round())
	var image := Image.create_empty(dots.x, dots.y, false, Image.FORMAT_RGB8)
	var zones := Image.create_empty(dots.x, dots.y, false, Image.FORMAT_R8)
	var borders := Image.create_empty(dots.x, dots.y, false, Image.FORMAT_R8)
	for z: int in dots.y:
		for x: int in dots.x:
			var spot := Vector2(x, z) * DOT - Vector2(Loop.size * 0.5, Loop.pole)
			zones.set_pixel(x, z, Color(Zones.at(spot) / 255.0, 0, 0))
			borders.set_pixel(x, z, Color(clampf(Zones.to_border(spot) / BORDER, 0.0, 1.0), 0, 0))
			# Mostly the zone's own color, so they can be told apart. Woods make it darker.
			var tone := VerathPatch.GREEN.lerp(VerathPatch.PURPLE_DARK, Zones.mix(&"violet", spot)) * (1.35 - Zones.mix(&"trees", spot) * 0.3)
			var color := _world.color_at(spot.x, spot.y).lerp(tone, 0.72 * (1.0 - smoothstep(Loop.ice - 45.0, Loop.ice, absf(spot.y))))
			# Lit from one side, so the hills can be made out.
			var slope := _world.height_at(spot.x, spot.y) - _world.height_at(spot.x + DOT, spot.y + DOT)
			image.set_pixel(x, z, (color * clampf(1.45 - slope * 0.22, 0.7, 2.2)).clamp())
	ground = ImageTexture.create_from_image(image)
	_zones = ImageTexture.create_from_image(zones)
	_borders = ImageTexture.create_from_image(borders)
