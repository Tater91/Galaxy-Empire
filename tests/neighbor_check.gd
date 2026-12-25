extends "res://tests/stage3_check.gd"
## Plays part 3 of stage 3: the Remnant outpost, its guards, destroying it and what comes after.
## Run: godot --headless --path . --script res://tests/neighbor_check.gd
## Add `-- --shots=/some/folder` (with a display) to save pictures along the way.

var post: RemnantPost


func _run() -> void:
	seed(11)
	save_at = "user://neighbor_check.json"
	root.size = Vector2i(1600, 900)
	Engine.max_physics_steps_per_frame = 40
	_clear_saves()
	await _start()
	_build_base()
	_check_place()
	await _check_calm()
	await _check_saving()
	await _check_coming_close()
	await _check_shooting_it()
	await _check_fall()
	await _check_old_raid_save()
	print("%d of %d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)


func _clear_saves() -> void:
	for ending: String in ["", ".backup", ".old"]:
		if FileAccess.file_exists(save_at + ending):
			DirAccess.remove_absolute(save_at + ending)


func _build_base() -> void:
	game.step = Game.Step.TURRET
	game.fight.fights_won = 1
	game.outpost.state.ore = 100
	game.outpost.state.plates = 100
	game.outpost.build(game.outpost.blueprints[0], Vector2i(6, 0), 0)
	post = game.post


func _check_place() -> void:
	var away := Vector2(post.position.x, post.position.z).length()
	_check("the game puts it well away from your start (%.0f m)" % away, post.standing and away > 70.0 and away < 85.0)
	_check("no tree grows through a building", post.parts.all(func(part: RemnantPart) -> bool:
		return not game.world.obstacles.touches(Vector2(part.global_position.x, part.global_position.z), part.body_radius, [Obstacles.Kind.NATURE, Obstacles.Kind.ORE])))
	var rich := game.outpost.deposits.filter(func(each: Deposit) -> bool: return each.rich and Loop.flat(each.position, post.position).length() < 40.0)
	_check("two rich ore rocks inside the guards' reach", rich.size() == 2 and rich.all(func(each: Deposit) -> bool: return each.position.distance_to(post.position) < game.tuning.post_guarded_within + 2.0))
	_check("they hold three times the ore", game.outpost.state.deposits[rich[0].index] == game.tuning.deposit_ore * 3 and game.outpost.state.deposits[0] == game.tuning.deposit_ore)
	var drill := game.outpost.blueprints.filter(func(each: Blueprint) -> bool: return each.kind == Blueprint.DRILL)[0] as Blueprint
	_stand(Vector2(0, 2))
	for rock: Deposit in [rich[0], game.outpost.deposits[3]]:
		var square := drill.square_at(Vector2(rock.position.x, rock.position.z))
		_check("a drill fits on it", game.outpost.problem_with(drill, square).is_empty())
		game.outpost.build(drill, square, 0)
	var built := game.outpost.state.buildings.slice(-2)
	var had: Array[float] = [built[0].ore + built[0].progress, built[1].ore + built[1].progress]
	game.outpost.state.tick(1.0)
	_check("and digs twice as fast there", built[0].rich and not built[1].rich and is_equal_approx(built[0].ore + built[0].progress - had[0], 2.0 * (built[1].ore + built[1].progress - had[1])))
	for each: BuildingState in built:
		game.outpost.remove(game.outpost.buildings[each])
	game.outpost.state.ore = 100
	game.outpost.state.plates = 100
	_check("you can't build through the core", game.outpost.problem_with_free(game.outpost.blueprints[4], Vector2(post.position.x, post.position.z), 0.0) == "The Remnant outpost is in the way")


func _way_out() -> Vector2:
	return -Vector2(post.position.x, post.position.z).normalized()


func _stand_off(far: float) -> void:
	_stand(Vector2(post.position.x, post.position.z) + _way_out() * far)


func _check_calm() -> void:
	_check("4 buildings, 5 Scouts and a Breaker", post.parts.size() == 4 and post.guards.size() == 6 and post.guards.filter(func(each: Raider) -> bool: return each is Breaker).size() == 1)
	_stand_off(40.0)
	_look_at(post.position + Vector3(0, 6, 0))
	await _wait(0.3)
	_check("you are told what it is", game.hud._note.text.contains("Remnant outpost"))
	await _shot("1_outpost")
	var turret := game.outpost.blueprints[4]
	var near := _open_square(turret, Vector2(post.position.x, post.position.z) + _way_out() * 20.0)
	game.outpost.build(turret, near, 0)
	_stand_off(35.0)
	Engine.time_scale = 3.0
	await _wait(12.0)
	Engine.time_scale = 1.0
	_check("they keep to their places and leave you alone", not post.angry and post.guards.size() == 6 and game.player.health == game.tuning.player_health and post.guards.all(func(each: Raider) -> bool: return each._flat_to(each.home).length() < 8.0))
	_check("it isn't a fight, so the game still saves", not game.fight.active and game.fight.raiders.is_empty())
	_check("a turret beside them holds its fire", post.guards.all(func(each: Raider) -> bool: return each.health == each.max_health))
	game.outpost.remove(game.outpost.buildings[game.outpost.state.buildings[-1]])


func _check_saving() -> void:
	post.parts[1].health = 100.0
	post.guards[0].health = 12.0
	var at := post.position
	game.save_game()
	await _start()
	post = game.post
	_check("the outpost comes back as it was", post.standing and post.position.distance_to(at) < 0.1 and post.parts.size() == 4 and post.parts[1].health == 100.0 and post.guards.size() == 6 and post.guards[0].health == 12.0)
	post.parts[1].health = post.parts[1].max_health
	post.guards[0].health = post.guards[0].max_health


func _check_coming_close() -> void:
	_stand_off(18.0)
	await _wait(0.3)
	_check("coming close turns them all on you", post.angry and game.fight.active and game.fight.raiders.size() == 6 and post.guards.all(func(each: Raider) -> bool: return not each.calm))
	var breaker := post.guards.filter(func(each: Raider) -> bool: return each is Breaker)[0] as Breaker
	_check("the Breaker too, and not your smelter", breaker.after_you and breaker._goal() == null)
	_look_at(post.position + Vector3(0, 2, 0))
	await _shot("2_angry")
	game.save_game()
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(save_at))
	_check("the save is from just before", (saved["post"]["guards"] as Array).size() == 6)
	_stand(Vector2(0, 2))
	Engine.time_scale = 4.0
	var waited := 0.0
	while waited < 60.0 and post.angry:
		await _wait(0.2)
		game.player.health = game.tuning.player_health
		waited += 0.2
	_check("far away, they give up after a while", not post.angry and not game.fight.active and post.guards.size() == 6)
	waited = 0.0
	while waited < 80.0 and not post.guards.all(func(each: Raider) -> bool: return each._flat_to(each.home).length() < 8.0):
		await _wait(0.5)
		waited += 0.5
	Engine.time_scale = 1.0
	_check("and every one gets home (%.0f s)" % waited, waited < 80.0)
	_check("nobody counts that as a win", game.fight.fights_won == 1)


func _check_shooting_it() -> void:
	_stand_off(30.0)
	await _wait(0.2)
	var core := post.core()
	var full := core.health
	var eye := game.player.eye_transform().origin
	game.fight.fire_rifle(eye, (core.global_position + Vector3(0, 4.6, 0) - eye).normalized())
	_check("a rifle shot chips the core and wakes the guards", core.health < full and core.health > full - game.tuning.rifle_damage and post.angry)
	full = core.health
	game.fight.blast(core.global_position + Vector3(0, 1, 2.4))
	_check("a shell does real damage", full - core.health > game.tuning.launcher_damage * 0.9)
	var shed := post.parts[1]
	var spot := shed.global_position
	while is_instance_valid(shed) and shed.health > 0.0:
		game.fight.blast(spot + Vector3(0, 1, 0))
	await _wait(0.1)
	_check("a shed can go by itself", post.parts.size() == 3 and post.standing)


func _check_fall() -> void:
	game.step = Game.Step.NEIGHBOR
	for guard: Raider in post.guards.duplicate():
		if guard is Scout and post.guards.size() > 3:
			guard.take_hit(1000.0)
	var left := post.guards.size()
	var breaker := game.fight.raiders.filter(func(each: Raider) -> bool: return each is Breaker)[0] as Breaker
	post.core().take_hit(10000.0)
	await _wait(0.2)
	_check("without its core the whole place comes down", post.fallen and not post.standing and post.parts.is_empty() and get_nodes_in_group(RemnantPart.GROUP).size() == game.far_post.parts.size())
	_check("the %d machines left come for you" % left, left == 3 and game.fight.active and game.fight.raiders.size() == 3 and game.raid.running())
	_check("and the Breaker goes for your smelter", not breaker.after_you and breaker._goal() != null)
	_check("the task is done, and the next is to look at the globe", game.step == Game.Step.GLOBE)
	await _shot("3_fallen")
	var far := breaker.position.distance_to(game.outpost.wake_spot())
	_stand(Vector2(0, 2))
	Engine.time_scale = 4.0
	await _wait(24.0)
	Engine.time_scale = 1.0
	game.player.health = game.tuning.player_health
	_check("it really walks to your base (%.0f m, then %.0f)" % [far, breaker.position.distance_to(game.outpost.wake_spot())], breaker.position.distance_to(game.outpost.wake_spot()) < far - 25.0)
	for raider: Raider in game.fight.raiders.duplicate():
		raider.take_hit(10000.0, Vector3.ZERO, Vector3.INF, true)
	await _wait(0.2)
	_check("beating them ends it", not game.raid.running() and not game.fight.active)
	await _start()
	post = game.post
	_check("it stays destroyed in the save", post.fallen and not post.standing and post.guards.is_empty())


func _check_old_raid_save() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(save_at))
	data.erase("post")
	data["step"] = "HOLD"
	# From before there were rich rocks, and with a base right where the outpost likes to stand.
	(data["outpost"]["deposits"] as Array).resize(16)
	var liked := game.world.open_spots(RemnantPost.REACH)[0]
	data["outpost"]["buildings"] = [{"kind": "smelter", "free": true, "square": [0, 0], "at": [liked.x, liked.z], "angle": 0.0}]
	data["raid"] = {"won": 2, "noticed": true, "left": 0.0, "side": [40.0, 30.0]}
	_clear_saves()
	var file := FileAccess.open(save_at, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	await _start()
	await _wait(0.5)
	_check("a save from the middle of a countdown still loads", game.raid.raids_won == 2 and game.outpost.state.buildings.size() == 1 and not game.fight.active and game.raid.phase == Raid.Phase.QUIET)
	_check("the outpost goes up, but not on top of your base (%.0f m)" % game.outpost.nearest_building(game.post.position), game.post.standing and game.outpost.nearest_building(game.post.position) > 45.0)
	_check("and the new rich rocks are full", game.outpost.state.deposits[-1] == game.tuning.deposit_ore * 3)
	_check("and moves on to the outpost task", game.step == Game.Step.TURRET or game.step == Game.Step.NEIGHBOR)


func _open_square(blueprint: Blueprint, near: Vector2) -> Vector2i:
	for ring: int in range(0, 9):
		for x: int in range(-ring, ring + 1):
			for z: int in range(-ring, ring + 1):
				var square := blueprint.square_at(near) + Vector2i(x, z)
				if game.outpost.problem_with(blueprint, square).is_empty():
					return square
	return Vector2i.ZERO
