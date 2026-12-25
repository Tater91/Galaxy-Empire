extends SceneTree
## Digs, builds up, flattens, walks a tunnel, saves and times it all.
## godot --headless --path experiments/dig_test --script res://check.gd -- shape
## Parts, which can run side by side: shape, speed, mine, save, room, big
## A second word sets the size of a grain of ground in meters. 0.5 if left out.

const SAVE: String = "user://dig_check.sqlite"

var _grain: float = 0.5
var _failed: int = 0
var _worst: float = 0.0
var _last: int = 0
var _watching: bool = false


func _initialize() -> void:
	process_frame.connect(_watch)
	_run()


## Longest gap between two frames while something is being measured.
func _watch() -> void:
	var now := Time.get_ticks_usec()
	if _watching:
		_worst = maxf(_worst, (now - _last) / 1000.0)
	_last = now


func _start_watch() -> void:
	_worst = 0.0
	_last = Time.get_ticks_usec()
	_watching = true


func _check(what: String, passed: bool, detail: String = "") -> void:
	print("%s  %s  %s" % ["PASS" if passed else "FAIL", what, detail])
	_failed += int(not passed)


func _say(what: String, detail: String) -> void:
	print("      %s: %s" % [what, detail])


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, DigGround.LAYER_GROUND))


func _viewer(at: Vector3, ground: DigGround, distance: int = 1024, seen: bool = true) -> Node3D:
	var eye := Node3D.new()
	eye.name = "Eye"
	ground.add_child(eye)
	eye.position = at
	ground.follow(eye, distance, seen)
	return eye


## Waits until the ground around a spot can be drawn and stood on. Returns the seconds it took.
func _settle(ground: DigGround, at: Vector3, reach: float) -> float:
	var began := Time.get_ticks_usec()
	var area := AABB(at - Vector3.ONE * reach, Vector3.ONE * reach * 2.0)
	while Time.get_ticks_usec() - began < 20_000_000:
		await physics_frame
		if ground.is_ready() and ground.terrain.is_area_meshed(AABB(area.position / ground.grain, area.size / ground.grain), 0) and not _ray(Vector3(at.x, 60, at.z), Vector3(at.x, -60, at.z)).is_empty():
			return (Time.get_ticks_usec() - began) / 1_000_000.0
	return INF


func _new_ground() -> DigGround:
	var ground := DigGround.new()
	ground.grain = _grain
	return ground


func _seconds(count: float) -> void:
	await create_timer(count).timeout


func _run() -> void:
	await process_frame
	var part := "" if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
	if OS.get_cmdline_user_args().size() > 1:
		_grain = OS.get_cmdline_user_args()[1].to_float()
	if part == "save":
		for old: String in [SAVE, SAVE + ".corners", SAVE + "-journal", SAVE + "-wal", SAVE + "-shm"]:
			if FileAccess.file_exists(old):
				DirAccess.remove_absolute(old)
	if part == "big":
		await _check_big()
	else:
		var ground := _new_ground()
		root.add_child(ground)
		ground.build(256.0, 7, SAVE if part == "save" else "")
		_viewer(Vector3(0, 2, 0), ground)
		var took := await _settle(ground, Vector3.ZERO, 32.0)
		_check("ground loads", took < INF, "%.2f s to solid ground 32 m around you" % took)
		match part:
			"shape":
				await _check_hills(ground)
				_check_ore(ground)
				await _check_raise_and_flatten(ground)
				await _check_building(ground)
				await _check_far_dig(ground)
			"speed":
				await _check_dig_speed(ground)
			"mine":
				await _check_tunnel(ground)
				await _check_paths(ground)
			"save":
				await _check_save(ground)
			"room":
				await _check_room(ground)
			_:
				_check("asked for a part to check", false, "shape, speed, mine, save, room or big")
	print("%s: %s" % [part, "ALL PASSED" if _failed == 0 else "%d FAILED" % _failed])
	quit(mini(_failed, 1))


func _check_hills(ground: DigGround) -> void:
	await _seconds(2.0)
	var off := 0.0
	for i: int in 400:
		var at := Vector2.from_angle(i * 2.4) * sqrt(i) * 3.0
		var hit := _ray(Vector3(at.x, 60, at.y), Vector3(at.x, -60, at.y))
		off = maxf(off, INF if hit.is_empty() else absf(hit.position.y - ground.natural_height(at.x, at.y)))
	_check("ground matches the seed's hills", off < 0.6, "worst gap %.2f m over 400 spots" % off)
	var game_hills := FastNoiseLite.new()
	game_hills.seed = 7
	game_hills.frequency = 0.014
	game_hills.fractal_octaves = 3
	var apart := 0.0
	for i: int in 400:
		var at := Vector2.from_angle(i * 2.4) * sqrt(i) * 5.0
		apart = maxf(apart, absf(game_hills.get_noise_2d(at.x, at.y) - ground._hills.get_noise_2d(at.x, at.y)))
	_check("the hills are the ones in the real game", apart < 0.01, "biggest difference %.3f" % (apart * 9.0))


func _check_dig_speed(ground: DigGround) -> void:
	var at := Vector3(-14, ground.natural_height(-14, 14), 14)
	var began := Time.get_ticks_usec()
	ground.dig(at, 1.6)
	var call_ms := (Time.get_ticks_usec() - began) / 1000.0
	while true:
		await physics_frame
		var hit := _ray(at + Vector3(0, 5, 0), at - Vector3(0, 10, 0))
		if (not hit.is_empty() and hit.position.y < at.y - 0.8) or Time.get_ticks_usec() - began > 5_000_000:
			break
	var solid_ms := (Time.get_ticks_usec() - began) / 1000.0
	_check("a hole can be dug", solid_ms < 1000.0, "dig call %.2f ms, new hole can be stood in after %.0f ms" % [call_ms, solid_ms])
	var slowest := 0.0
	var total := 0.0
	_start_watch()
	for i: int in 200:
		var spot := Vector3(-60 + (i % 20) * 1.5, 0, 20 + (i / 20) * 1.5)
		spot.y = ground.natural_height(spot.x, spot.z)
		var start := Time.get_ticks_usec()
		ground.dig(spot, 1.6)
		var ms := (Time.get_ticks_usec() - start) / 1000.0
		slowest = maxf(slowest, ms)
		total += ms
		await physics_frame
	_watching = false
	_say("ground pieces", "%d drawn, engine memory %d MB" % [ground.terrain.debug_get_mesh_block_count(), OS.get_static_memory_usage() / 1048576])
	_say("200 digs in a row, one per physics step", "average %.2f ms, slowest %.2f ms, longest frame %.1f ms (screen steps are 16.7 ms)" % [total / 200.0, slowest, _worst])


func _dig_tunnel(ground: DigGround) -> int:
	var points: Array[Vector3] = [Vector3(0, 1.2, 16), Vector3(0, -12.0, -12), Vector3(0, -13.0, -22)]
	var digs := 0
	for leg: int in points.size() - 1:
		var steps := ceili(points[leg].distance_to(points[leg + 1]))
		for i: int in steps + 1:
			ground.dig(points[leg].lerp(points[leg + 1], float(i) / steps), 2.2)
			digs += 1
	await _seconds(2.0)
	return digs


## Ramps down from the clearing to a pocket 14 m under the surface, then walks there and back.
func _check_tunnel(ground: DigGround) -> void:
	var digs := await _dig_tunnel(ground)
	var walker := Walker.new()
	ground.add_child(walker)
	walker.position = Vector3(0, 1.0, 18)
	walker.wish = Vector2(0, -1)
	for i: int in 60 * 14:
		await physics_frame
		if walker.position.z < -20.0:
			break
	var there := walker.position
	var roof := _ray(there + Vector3(0, 1, 0), there + Vector3(0, 30, 0))
	_check("you can walk down a tunnel", there.z < -20.0 and there.y < -10.0, "ended at %s after %d digs" % [there, digs])
	_check("there is a roof overhead", not roof.is_empty() and ground.is_solid(Vector3(there.x, -4, there.z)), "%.1f m of rock above" % (0.0 if roof.is_empty() else ground.natural_height(there.x, there.z) - roof.position.y))
	walker.wish = Vector2(0, 1)
	for i: int in 60 * 14:
		await physics_frame
		if walker.position.z > 17.0:
			break
	_check("you can walk back out", walker.position.z > 17.0 and walker.position.y > -1.0, "at height %.1f" % walker.position.y)
	walker.queue_free()


func _check_ore(ground: DigGround) -> void:
	var top := ground.pockets[0]
	var deep := ground.pockets[1]
	var above := ground.dig(Vector3(top.x, top.y + 0.6, top.z), 1.6)
	var below := ground.dig(Vector3(deep.x, deep.y, deep.z - 2.0), 1.6)
	var plain := ground.dig(Vector3(30, ground.natural_height(30, 30), 30), 1.6)
	_check("ore on top and ore deep down", above > 0 and below > 0, "%d ore from one surface dig, %d from one deep dig" % [above, below])
	_check("plain dirt gives no ore", plain == 0)


func _check_raise_and_flatten(ground: DigGround) -> void:
	var hill := Vector3(-30, ground.natural_height(-30, -30), -30)
	for i: int in 5:
		ground.raise(hill + Vector3(0, i, 0), 2.5)
	await _seconds(1.0)
	var top := _ray(hill + Vector3(0, 40, 0), hill - Vector3(0, 20, 0))
	_check("ground can be raised", not top.is_empty() and top.position.y > hill.y + 4.0, "%.1f m higher" % (top.position.y - hill.y))
	var pad := Vector3(50, ground.natural_height(50, -40), -40)
	var before := _roughness(pad, 5.0)
	var began := Time.get_ticks_usec()
	ground.flatten(pad, 8.0)
	var ms := (Time.get_ticks_usec() - began) / 1000.0
	await _seconds(1.0)
	var after := _roughness(pad, 5.0)
	_check("ground can be flattened", after < 0.1, "height difference %.2f m before, %.2f m after, in %.1f ms" % [before, after, ms])


## A drone digging where you aren't: the hole has to be there when you arrive.
func _check_far_dig(ground: DigGround) -> void:
	var at := Vector3(-104, ground.natural_height(-104, -60), -60)
	ground.dig(at, 2.2)
	await _seconds(0.5)
	ground.get_node("Eye").position = at
	await _seconds(1.5)
	var hit := _ray(at + Vector3(0, 20, 0), at - Vector3(0, 20, 0))
	_check("a hole dug far away is there when you arrive", not hit.is_empty() and hit.position.y < at.y - 1.5, "%.1f m deep, dug from %.0f m off" % [0.0 if hit.is_empty() else at.y - hit.position.y, at.length()])


func _roughness(center: Vector3, half: float) -> float:
	var low := INF
	var high := -INF
	for x: int in 9:
		for z: int in 9:
			var at := center + Vector3((x - 4) * half / 4.0, 0, (z - 4) * half / 4.0)
			var hit := _ray(at + Vector3(0, 30, 0), at - Vector3(0, 30, 0))
			if hit.is_empty():
				return INF
			low = minf(low, hit.position.y)
			high = maxf(high, hit.position.y)
	return high - low


func _check_building(ground: DigGround) -> void:
	var spot := Vector3(-10, ground.natural_height(-10, -10), -10)
	var before := ground.support_under(spot, 2.0)
	for x: int in 3:
		for z: int in 3:
			ground.dig(spot + Vector3((x - 1) * 2, -2, (z - 1) * 2), 2.0)
	var after := ground.support_under(spot, 2.0)
	_check("the game can tell a building was dug out", before == 1.0 and after < 0.2, "%d%% held up before, %d%% after" % [before * 100, after * 100])


## Bakes a walking map around the tunnel in the background and asks for a path to the bottom.
func _check_paths(ground: DigGround) -> void:
	var corner := Vector3i(Vector3(-24, -20, -32) / ground.grain)
	var box := Vector3i(Vector3(48, 28, 56) / ground.grain)
	var piece := VoxelBuffer.new()
	piece.create(box.x, box.y, box.z)
	var tool := ground.terrain.get_voxel_tool()
	tool.copy(corner, piece, 1 << VoxelBuffer.CHANNEL_SDF)
	var began := Time.get_ticks_usec()
	var shape: Mesh = ground.terrain.mesher.build_mesh(piece, [], {})
	var mesh_ms := (Time.get_ticks_usec() - began) / 1000.0
	var source := NavigationMeshSourceGeometryData3D.new()
	# The mesher leaves a border of one voxel, so its corner sits one in.
	source.add_faces(shape.get_faces(), Transform3D(Basis.from_scale(Vector3.ONE * ground.grain), (Vector3(corner) + Vector3.ONE) * ground.grain))
	var walk := NavigationMesh.new()
	walk.cell_size = 0.25
	walk.cell_height = 0.25
	walk.agent_radius = 0.75
	walk.agent_height = 1.75
	walk.agent_max_climb = 0.5
	walk.agent_max_slope = 50.0
	var done := [false]
	began = Time.get_ticks_usec()
	_start_watch()
	NavigationServer3D.bake_from_source_geometry_data_async(walk, source, func() -> void: done[0] = true)
	while not done[0]:
		await process_frame
	_watching = false
	var bake_ms := (Time.get_ticks_usec() - began) / 1000.0
	var map := NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(map, 0.25)
	NavigationServer3D.map_set_cell_height(map, 0.25)
	NavigationServer3D.map_set_active(map, true)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(region, map)
	NavigationServer3D.region_set_navigation_mesh(region, walk)
	for i: int in 5:
		await physics_frame
	var goal := Vector3(0, -15, -21)
	var path := NavigationServer3D.map_get_path(map, Vector3(8, 0, 20), goal, true)
	var gap := INF if path.is_empty() else path[-1].distance_to(goal)
	_check("walkers can find a way into the mine", gap < 2.0, "path of %d points ends %.1f m from the goal" % [path.size(), gap])
	NavigationServer3D.free_rid(region)
	NavigationServer3D.free_rid(map)
	_say("walking map for %.0f x %.0f m" % [box.x * ground.grain, box.z * ground.grain], "shape %.0f ms, baked in the background in %.0f ms, longest frame %.1f ms" % [mesh_ms, bake_ms, _worst])


func _check_save(ground: DigGround) -> void:
	await _dig_tunnel(ground)
	var hill := Vector3(-30, ground.natural_height(-30, -30), -30)
	for i: int in 5:
		ground.raise(hill + Vector3(0, i, 0), 2.5)
	var began := Time.get_ticks_usec()
	var tracker := ground.save()
	while not tracker.is_complete() and not tracker.is_aborted():
		await process_frame
	var ms := (Time.get_ticks_usec() - began) / 1000.0
	var probe := Vector3(0, -12, -14)
	var empty_before := not ground.is_solid(probe)
	ground.terrain.stream.flush()
	ground.queue_free()
	await _seconds(1.0)
	_say("saving", "%.0f ms in the background, file is %.0f KB" % [ms, FileAccess.get_file_as_bytes(SAVE).size() / 1024.0])
	var again := _new_ground()
	root.add_child(again)
	again.build(256.0, 7, SAVE)
	_viewer(Vector3(0, 2, 0), again)
	await _settle(again, Vector3(20, 0, 20), 16.0)
	await _seconds(3.0)
	var top := _ray(Vector3(-30, 40, -30), Vector3(-30, -20, -30))
	_check("the tunnel and hill are there after loading", empty_before and not again.is_solid(probe) and not top.is_empty() and top.position.y > again.natural_height(-30, -30) + 4.0)
	again.queue_free()
	await _seconds(0.5)


## A full planet piece, 2 km across, moving through it faster than sprinting.
func _check_big() -> void:
	var memory := OS.get_static_memory_usage()
	var ground := _new_ground()
	root.add_child(ground)
	ground.build(2048.0, 7, "")
	# Off the line where pieces meet, because a ray straight down a seam can slip between them.
	var viewer := _viewer(Vector3(0, 10, 7.3), ground)
	var took := await _settle(ground, Vector3.ZERO, 32.0)
	await _seconds(3.0)
	_check("a 2 km piece loads", took < INF, "%.2f s to solid ground around you, %d pieces drawn, engine memory +%d MB" % [took, ground.terrain.debug_get_mesh_block_count(), (OS.get_static_memory_usage() - memory) / 1048576])
	for speed: float in [9.0, 30.0]:
		_start_watch()
		var missed := 0
		var slipped := 0
		for i: int in 60 * 8:
			viewer.position += Vector3(speed / 60.0, 0, 0)
			await physics_frame
			if _no_ground(viewer.position):
				# A ray can slip through the exact line where two triangles meet, so look a hair to the side too.
				slipped += 1
				missed += int(_no_ground(viewer.position + Vector3(0.01, 0, 0.007)))
		_watching = false
		_check("ground stays solid while crossing it at %d m/s" % speed, missed == 0, "%d of 480 steps without ground, %d rays slipped between triangles, longest frame %.1f ms" % [missed, slipped, _worst])
	# A body, not a ray, sprinting right along a seam: does it ever fall through?
	var walker := Walker.new()
	ground.add_child(walker)
	walker.position = Vector3(viewer.position.x, ground.natural_height(viewer.position.x, 0) + 0.5, 0)
	walker.wish = Vector2(1, 0)
	walker.speed = 9.0
	var lowest := INF
	var began_at := walker.position.x
	for i: int in 60 * 8:
		viewer.position = walker.position
		await physics_frame
		lowest = minf(lowest, walker.position.y - ground.natural_height(walker.position.x, walker.position.z))
	_check("sprinting along a seam never falls through", lowest > -0.5, "%.0f m run, lowest %.2f m against the ground" % [walker.position.x - began_at, lowest])
	_viewer(Vector3(-700, 5, -700), ground, 64, false)
	took = await _settle_solid(Vector3(-700, 0, -700))
	_check("ground also turns solid around a far-off drone", took < INF, "%.2f s" % took)
	ground.queue_free()
	await _seconds(0.5)


func _no_ground(at: Vector3) -> bool:
	return _ray(at + Vector3(0, 60, 0), at - Vector3(0, 60, 0)).is_empty()


func _settle_solid(at: Vector3) -> float:
	var began := Time.get_ticks_usec()
	while Time.get_ticks_usec() - began < 20_000_000:
		await physics_frame
		if not _ray(at + Vector3(0, 60, 0), at - Vector3(0, 60, 0)).is_empty():
			return (Time.get_ticks_usec() - began) / 1_000_000.0
	return INF


## A ramp down, a hall, a doorway and a room, cut on the build grid 12 m under the surface.
func _check_room(ground: DigGround) -> void:
	var ahead := Vector3(0, 0, -1)
	var began := Time.get_ticks_usec()
	var cuts := 0
	var slowest := 0.0
	_start_watch()
	for i: int in 12:
		ground.cut(Vector3(1, -i, 14 - i * 2), ahead, 2.0, 2.0, 3.0, -1.0)
		cuts += 1
		await physics_frame
	for i: int in 3:
		ground.cut(Vector3(1, -12, -10 - i * 2), ahead, 2.0, 2.0, 3.0)
		cuts += 1
		await physics_frame
	for i: int in 4:
		var start := Time.get_ticks_usec()
		ground.cut(Vector3(0, -12, -16 - i * 2), ahead, 8.0, 2.0, 4.0)
		slowest = maxf(slowest, (Time.get_ticks_usec() - start) / 1000.0)
		cuts += 1
		await physics_frame
	_watching = false
	var block_ms := 0.0
	for i: int in 40:
		var start := Time.get_ticks_usec()
		ground.cut(Vector3(-30 + (i % 8) * 2, -12 - (i / 8) * 3, 30), ahead, 2.0, 2.0, 2.0)
		block_ms = maxf(block_ms, (Time.get_ticks_usec() - start) / 1000.0)
		await physics_frame
	_say("one 2 m block", "takes up to %.1f ms" % block_ms)
	_say("cutting it", "%d cuts, one 8 x 2 x 4 m bite takes up to %.1f ms, longest frame %.1f ms" % [cuts, slowest, _worst])
	await _seconds(2.0)
	# The room is x -4 to 4, z -24 to -16, floor -12, roof -8.
	var floor_off := 0.0
	var wall_off := 0.0
	for i: int in 40:
		var across := lerpf(-3.9, 3.9, i / 39.0) + 0.003
		for j: int in 40:
			var deep := lerpf(-23.9, -16.1, j / 39.0) + 0.004
			floor_off = maxf(floor_off, _off(Vector3(across, -10, deep), Vector3.DOWN, 2.0))
			floor_off = maxf(floor_off, _off(Vector3(across, -10, deep), Vector3.UP, 2.0))
		for j: int in 20:
			var high := lerpf(-11.9, -8.1, j / 19.0) + 0.002
			wall_off = maxf(wall_off, _off(Vector3(0, high, -20 + across), Vector3.LEFT, 4.0))
			wall_off = maxf(wall_off, _off(Vector3(0, high, -20 + across), Vector3.RIGHT, 4.0))
			wall_off = maxf(wall_off, _off(Vector3(across, high, -20), Vector3.FORWARD, 4.0))
	_check("floor and roof are flat right into the corners", floor_off < 0.06, "off by %.1f cm at most over 3200 spots" % (floor_off * 100))
	# The ramp drops 1 m every 2 m from z 14, so its floor is known everywhere.
	var ramp_off := 0.0
	for i: int in 21:
		for j: int in 100:
			var across := lerpf(0.06, 1.94, i / 20.0) + 0.003
			var deep := lerpf(13.0, -9.0, j / 99.0) + 0.004
			ramp_off = maxf(ramp_off, _off(Vector3(across, (deep - 14.0) * 0.5 + 1.5, deep), Vector3.DOWN, 1.5))
	_check("the ramp is smooth right up to the walls", ramp_off < 0.06, "off by %.1f cm at most over 2100 spots" % (ramp_off * 100))
	_check("walls are straight right into the corners", wall_off < 0.06, "off by %.1f cm at most over 2400 spots" % (wall_off * 100))
	_check("the game can find the floor from inside", absf(ground.floor_below(Vector3(0.3, -10, -20.3)) + 12.0) < 0.06, "%.3f" % ground.floor_below(Vector3(0.3, -10, -20.3)))
	# Every build square takes a full 2 m block, 4 m tall, without touching rock.
	var block := BoxShape3D.new()
	block.size = Vector3(2, 4, 2)
	var asked := PhysicsShapeQueryParameters3D.new()
	asked.shape = block
	asked.collision_mask = DigGround.LAYER_GROUND
	var stuck := 0
	for x: int in 4:
		for z: int in 4:
			asked.transform = Transform3D(Basis.IDENTITY, Vector3(x * 2 - 3, -10, z * 2 - 23))
			stuck += int(not root.world_3d.direct_space_state.intersect_shape(asked, 1).is_empty())
	_check("a full block fits every build square", stuck == 0, "%d of 16 touch rock" % stuck)
	# Where the hall meets the room, the outside corner can't be perfectly sharp.
	var bevel := 0.0
	for i: int in 200:
		var from := 2.0 + i * 0.01 + 0.003
		var hit := _ray(Vector3(from, -10.3, -18), Vector3(from, -10.3, -12))
		if hit.is_empty() or hit.position.z > -16.0 + 0.06:
			bevel = from - 2.0
	_check("doorway corners are sharp", bevel <= 0.06, "cut off by %.0f cm" % (bevel * 100))
	var walker := Walker.new()
	ground.add_child(walker)
	walker.position = Vector3(1, 0.6, 15.5)
	walker.wish = Vector2(0, -1)
	for i: int in 60 * 14:
		await physics_frame
		if walker.position.z < -22.0:
			break
	_check("you can walk down the ramp into the room", walker.position.z < -22.0 and absf(walker.position.y + 12.0) < 0.15, "ended at %s" % walker.position)
	walker.wish = Vector2(0, 1)
	for i: int in 60 * 14:
		await physics_frame
		if walker.position.z > 15.0:
			break
	_check("and back up", walker.position.z > 15.0 and walker.position.y > -0.5, "at height %.1f" % walker.position.y)
	walker.queue_free()
	# Wall the hall off again, then see that the room side is flat like it was never cut.
	ground.cut(Vector3(1, -12, -14), ahead, 2.0, 2.0, 3.0, 0.0, true)
	await _seconds(1.0)
	var patch_off := 0.0
	for i: int in 30:
		for j: int in 20:
			patch_off = maxf(patch_off, _off(Vector3(lerpf(-3.9, 3.9, i / 29.0) + 0.003, lerpf(-11.9, -8.1, j / 19.0) + 0.002, -20), Vector3.BACK, 4.0))
	_check("a wrong cut can be filled back flat", patch_off < 0.06, "off by %.1f cm at most" % (patch_off * 100))


## How far the ground is from where it should be, looking one way from inside a room.
func _off(from: Vector3, way: Vector3, expected: float) -> float:
	var hit := _ray(from, from + way * (expected + 4.0))
	if hit.is_empty():
		hit = _ray(from + Vector3(0.011, 0.007, 0.009), from + Vector3(0.011, 0.007, 0.009) + way * (expected + 4.0))
	return INF if hit.is_empty() else absf((hit.position - from).dot(way) - expected)
