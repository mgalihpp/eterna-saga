extends SceneTree
## Headless behavior checks for the preview. Run from the project folder:
## godot --headless --path . -s res://tests/run_tests.gd
## Exit code = number of failed checks.

const SCENE := "res://scenes/test/movement_test.tscn"
const GRASSLAND := "res://scenes/test/grassland_test.tscn"
const PS := "vg_power_strike"
const TEST_SAVE := "user://test_save.json"

var _fails := 0
var map: MovementMap
var player: Player


func _initialize() -> void:
	_run()


func _run() -> void:
	SaveGame.path = TEST_SAVE
	_delete_save()
	await _new_map()
	_test_data_files()
	_test_job_and_skills()
	await _test_death_penalty()
	await _test_aggressive_chase()
	await _test_leash()
	_test_new_monster_data()
	await _test_sprite_monsters()
	await _test_attack_lands_on_hit_frame()
	await _test_monster_behaviors()
	await _test_stun_and_slow()
	await _test_mossback_skills()
	await _test_save_roundtrip()
	await _test_save_rejects_bad_data()
	await _test_grassland_map()
	await _test_save_is_per_map()
	await _test_grassland_spawns()
	_test_element_table()
	await _test_element_damage()
	await _test_element_data()
	await _test_ember_strike()
	_delete_save()
	print("%s: %d failed" % ["FAIL" if _fails > 0 else "OK", _fails])
	quit(_fails)


## Fresh map, the way the game boots it (including loading the save, if any).
## Random spawns would make most checks flaky, so the spawner is removed unless asked for.
func _new_map(scene := SCENE, keep_spawner := false) -> void:
	if map != null:
		map.free()
	map = load(scene).instantiate()
	if not keep_spawner:
		map.get_node("MonsterSpawner").free()
	root.add_child(map)
	await process_frame
	await process_frame
	player = map.player


func _delete_save() -> void:
	for f in [TEST_SAVE, TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func _test_data_files() -> void:
	var potion := ItemDB.get_item("red_potion")
	check(potion.heal_hp == 45 and typeof(potion.heal_hp) == TYPE_INT and ItemDB.is_usable("red_potion"), "items.json: red potion heals 45 (int), usable")
	check(not ItemDB.is_usable("jelloo_gel") and potion.color is Color, "items.json: etc type and hex color parsed")
	var hog := MonsterDB.get_monster("snarlhog")
	check(hog.shape == Monster.Shape.BOAR and hog.aggressive and hog.leash == 10, "monsters.json: snarlhog shape, aggro, leash")
	check(typeof(hog.hp) == TYPE_INT and hog.atk == [11, 15] and hog.drops[0] == ["snarlhog_tusk", 50.0, 1], "monsters.json: ints and drops parsed")
	var jelloo := MonsterDB.get_monster("jelloo")
	check(not jelloo.aggressive and jelloo.leash == 0, "monsters.json: missing aggro fields default to passive")
	check(SkillDB.get_skill(PS).max_level == 5 and SkillDB.at_level(PS, 3).sp == 11, "skills.json: power strike lv3 = 11 SP")


func _test_job_and_skills() -> void:
	check(player.job_level == 1 and player.skill_points == 0, "fresh player is job 1 with 0 skill points")
	check(player.skill_cast(PS).is_empty(), "power strike is not learned at start")
	check(not player.learn_skill(PS), "cannot learn a skill without a skill point")
	player.gain_exp(0, player.job_exp_to_next())
	check(player.job_level == 2 and player.skill_points == 1, "job level up gives 1 skill point")
	check(player.learn_skill(PS), "learn power strike with the point")
	var cast := player.skill_cast(PS)
	check(cast.level == 1 and cast.sp == 8 and cast.atk_pct == 130, "power strike lv1 = 8 SP, 130%")
	player.gain_exp(0, 100000)
	check(player.job_level == Player.JOB_MAX_LEVEL and player.job_exp == 0, "job exp stops at job max")
	check(player.skill_points == Player.JOB_MAX_LEVEL - 2, "one skill point per job level")
	for i in 4:
		player.learn_skill(PS)
	check(player.skill_level(PS) == 5 and not player.learn_skill(PS), "power strike caps at lv5")
	cast = player.skill_cast(PS)
	check(cast.sp == 14 and cast.atk_pct == 250, "power strike lv5 = 14 SP, 250%")


func _test_death_penalty() -> void:
	player.exp_points = 50
	var expected := 50 - ceili(player.exp_to_next() * 0.01)
	player.take_hit(null, 999999, false, false)
	check(player.dead and player.exp_points == expected, "death costs 1%% of next level EXP (%d -> %d)" % [50, player.exp_points])
	await create_timer(Player.RESPAWN_SEC + 0.3).timeout
	check(not player.dead and player.cell == player.spawn_cell, "player respawns at spawn cell")
	player.exp_points = 0
	player.take_hit(null, 999999, false, false)
	check(player.exp_points == 0, "death penalty never goes below 0 EXP")
	await create_timer(Player.RESPAWN_SEC + 0.3).timeout


func _spawn(id: String, at: Vector2i) -> Monster:
	var m := MonsterSpawner.make(id)
	m.home = at
	map.add_unit(m, at)
	return m


func _tiles(a: Vector2i, b: Vector2i) -> int:
	var d := (a - b).abs()
	return maxi(d.x, d.y)


func _test_aggressive_chase() -> void:
	var passive := _spawn("jelloo", player.cell + Vector2i(0, 3))
	var hog := _spawn("snarlhog", player.cell + Vector2i(4, 0))
	await create_timer(2.0).timeout
	check(passive.target == null, "passive monster ignores a nearby player")
	check(hog.target == player, "aggressive monster targets the player inside aggro range")
	check(_tiles(hog.cell, player.cell) <= 1, "aggressive monster walked next to the player (%d tiles)" % _tiles(hog.cell, player.cell))
	passive.free()
	hog.free()
	player.hp = player.max_hp


func _test_leash() -> void:
	var hog := _spawn("snarlhog", player.cell + Vector2i(5, 0))
	hog.leash = 2
	var gave_up := false
	var closest := 99
	for i in 120:
		await process_frame
		closest = mini(closest, _tiles(hog.cell, player.cell))
		gave_up = gave_up or (hog.target == null and hog._returning)
	check(gave_up, "aggressive monster gives up past its leash and walks home")
	check(closest >= 2, "leashed monster never reached the player (closest %d tiles)" % closest)
	hog.free()


func _test_save_roundtrip() -> void:
	player.level = 7
	player.exp_points = 33
	player.job_level = 4
	player.job_exp = 12
	player.stats["str"] = 20
	player.stat_points = 5
	player.skill_points = 1
	player.skill_levels[PS] = 2
	player.inventory.clear()
	player.inventory.add("jelloo_gel", 3)
	player.inventory.add("red_potion", 9)
	player.recalc()
	player.teleport_to(Vector2i(7, 6))
	check(SaveGame.write(player), "save writes")
	player.stats["str"] = 21
	check(SaveGame.write(player), "save overwrites an existing save")
	await _new_map()
	check(player.level == 7 and player.exp_points == 33, "load restores level and EXP")
	check(player.job_level == 4 and player.job_exp == 12, "load restores job level and job EXP")
	check(player.stat("str") == 21 and player.stat_points == 5, "load restores stats from the latest save")
	check(player.atk_max > 21 + 17 - 1, "load recalcs combat numbers from stats (ATK %d)" % player.atk_max)
	check(player.skill_level(PS) == 2 and player.skill_points == 1, "load restores skills")
	check(player.inventory.items == {"jelloo_gel": 3, "red_potion": 9}, "load restores inventory exactly (%s)" % player.inventory.items)
	check(player.cell == Vector2i(7, 6) and player.position == map.cell_to_world(Vector2i(7, 6)), "load restores position")


func _test_save_rejects_bad_data() -> void:
	var f := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "level": 3, "stats": {"str": 500},
		"skills": {"no_such_skill": 3, PS: 99}, "inventory": {"no_such_item": 2, "blue_potion": 4},
		"cell": [12, 5]}))
	f.close()
	await _new_map()
	check(player.level == 3 and player.stat("str") == Player.MAX_STAT, "load clamps stats to the cap")
	check(player.skill_levels == {PS: 5}, "load drops unknown skills and clamps skill level")
	check(player.inventory.items == {"blue_potion": 4}, "load drops unknown items")
	check(player.cell == MovementMap.START_CELL, "blocked saved position falls back to spawn")
	f = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	await _new_map()
	check(player.level == 1 and player.inventory.count("red_potion") == 5, "corrupt save starts a fresh player")


const NEW_MONSTERS := ["bulbit", "fluffle", "pebbloc", "chirpkin", "mossback"]


func _floating_texts() -> int:
	var n := 0
	for c in map.get_children():
		if c is FloatingText:
			n += 1
	return n


func _test_new_monster_data() -> void:
	for id: String in NEW_MONSTERS:
		var anims := MonsterSprites.anims(id)
		var ok := anims.has_all(["idle", "walk", "atk", "hit", "die"])
		for anim: String in anims:
			var a: Dictionary = anims[anim]
			var want := Vector2(a.frames * a.cell.x, 8 * a.cell.y)
			ok = ok and Vector2(a.texture.get_size()) == want
		check(ok, "%s: 5 animations, every sheet is frames x 8 cells" % id)
	var cast: Dictionary = MonsterSprites.anims("mossback").sk2_cast
	check(cast.hit_frame == 2 and cast.frames == 6 and cast.cell == Vector2(157, 116), "frames.json: per-anim override merges with the shared anims")
	check(MonsterSprites.anims("bulbit").atk.hit_frame == 3 and MonsterSprites.anims("bulbit").die.hold_last, "frames.json: shared atk hit_frame and die hold_last")
	var boss := MonsterDB.get_monster("mossback")
	check(boss.level == 15 and boss.hp == 2400 and boss.boss and boss.respawn_sec == 600.0, "monsters.json: Mossback lv15, 2400 HP, boss, 10 min respawn")
	check(["red_tonic", 100.0, 3] in boss.drops, "monsters.json: Mossback drops 3 Tonik Merah")
	check(MonsterDB.get_monster("chirpkin").aggro_range == 3 and MonsterDB.get_monster("chirpkin").aggressive, "monsters.json: Chirpkin aggro at 3 tiles")
	var all_icons := true
	for item: String in ["bulbit_leaf", "fluffle_puff", "pebbloc_shell", "chirpkin_feather", "mossback_tusk", "moss_shroom", "red_tonic"]:
		all_icons = all_icons and ItemDB.get_item(item).icon is Texture2D
	check(all_icons, "items.json: the 7 new items load their icons")
	check(ItemDB.get_item("red_potion").icon == null, "items.json: old items still have no icon")
	check(ItemDB.is_usable("red_tonic") and ItemDB.get_item("red_tonic").heal_hp == 25, "items.json: Tonik Merah heals 25")


func _test_sprite_monsters() -> void:
	var mobs: Array[Monster] = []
	for i in NEW_MONSTERS.size():
		mobs.append(_spawn(NEW_MONSTERS[i], player.cell + Vector2i(8, i * 2 - 4)))
	await process_frame
	await process_frame
	var ok := true
	for m in mobs:
		ok = ok and m.has_sprite() and m.head_y < -20.0 and m._anim == "idle"
	check(ok, "the 5 new monsters spawn with sprites and stand idle")
	var boss := mobs[4]
	check(map.monster_at(boss.position + Vector2(0, -60)) == boss, "a click on Mossback's body picks it")
	var tonic := map.drop_item("red_tonic", player.cell + Vector2i(2, 0), 3)
	check(tonic.amount == 3, "drop_item keeps the amount (3 Tonik Merah)")
	tonic.free()
	for m in mobs:
		m.free()
	player.hp = player.max_hp


func _test_attack_lands_on_hit_frame() -> void:
	var bulbit := _spawn("bulbit", player.cell + Vector2i(1, 0))
	await process_frame
	var before := _floating_texts()
	bulbit._attack(player)
	var hit_ms: float = bulbit.anims.atk.hit_frame * bulbit.anims.atk.ms
	await create_timer(hit_ms / 1000.0 * 0.5).timeout
	check(_floating_texts() == before and bulbit.pending_target == player and bulbit._anim == "atk", "monster blow has not landed during the wind-up")
	await create_timer(hit_ms / 1000.0 * 0.5 + 0.1).timeout
	check(_floating_texts() > before and bulbit.pending_target == null, "monster blow lands on the atk hit_frame (%d ms)" % hit_ms)
	bulbit._attack(player)
	bulbit.take_hit(player, 999999, false, false)
	await create_timer(hit_ms / 1000.0 + 0.1).timeout
	check(bulbit.dead and bulbit.pending_target == null and bulbit._anim == "die", "a monster that dies mid-swing deals no blow and plays die")
	bulbit.free()
	player.hp = player.max_hp


func _test_monster_behaviors() -> void:
	var fluffle := _spawn("fluffle", player.cell + Vector2i(1, 0))
	fluffle.take_hit(player, 1, false, false)
	# The shove sets the cell at once; after it the Fluffle walks back in to retaliate.
	check(fluffle.cell == player.cell + Vector2i(2, 0) and fluffle.is_moving(), "Fluffle gets knocked back 1 tile when hit")
	await create_timer(1.0).timeout
	check(fluffle.target == player and _tiles(fluffle.cell, player.cell) <= 1, "knocked-back Fluffle comes back to fight")
	fluffle.free()
	var pebbloc := _spawn("pebbloc", player.cell + Vector2i(1, 0))
	var base_def := pebbloc.def
	pebbloc.take_hit(player, pebbloc.max_hp / 2, false, false)
	pebbloc.take_hit(player, 1, false, false)
	check(pebbloc.curled and pebbloc.def == base_def + 6, "Pebbloc curls up at half HP: DEF %d -> %d, once" % [base_def, pebbloc.def])
	pebbloc.free()
	var near := _spawn("chirpkin", player.cell + Vector2i(3, 0))
	var far := _spawn("chirpkin", player.cell + Vector2i(0, 6))
	await create_timer(0.3).timeout
	check(near.target == player and far.target == null, "Chirpkin aggroes at 3 tiles, not at 6")
	far.free()
	await create_timer(1.0).timeout
	near.hp = int(near.max_hp * 0.35)
	near.take_hit(player, int(near.max_hp * 0.1), false, false)
	check(near.target == null and near._calm > 0.0, "Chirpkin drops the fight at low HP")
	await create_timer(1.5).timeout
	check(_tiles(near.cell, player.cell) >= 3, "Chirpkin runs away (%d tiles)" % _tiles(near.cell, player.cell))
	near.free()
	player.hp = player.max_hp


func _test_stun_and_slow() -> void:
	var start := player.cell
	player.apply_stun(0.6)
	player.move_to(start + Vector2i(3, 0))
	await create_timer(0.4).timeout
	check(player.cell == start and player.is_stunned(), "a stunned player does not step")
	await create_timer(1.2).timeout
	check(player.cell == start + Vector2i(3, 0), "the walk resumes after the stun")
	player.apply_slow(0.3, 4.0)
	check(is_equal_approx(player.step_time_factor(), 1.0 / 0.7), "slow 30%% makes each step take 1/0.7 as long")
	player._slow_t = 0.0
	player.teleport_to(start)
	var moved := player.knockback(Vector2i(-1, 0), 2)
	await create_timer(0.3).timeout
	check(moved == 2 and player.cell == start + Vector2i(-2, 0) and not player.is_moving(), "knockback slides 2 tiles")
	player.teleport_to(start)


func _test_grassland_map() -> void:
	_delete_save()
	await _new_map(GRASSLAND)
	var g := map as GrasslandMap
	check(g != null and player.cell == GrasslandMap.START and player.spawn_cell == GrasslandMap.START, "grassland: player starts at the town gate")
	var walkable := 0
	for y in MovementMap.MAP_SIZE.y:
		for x in MovementMap.MAP_SIZE.x:
			if g.is_walkable(Vector2i(x, y)):
				walkable += 1
	# Flood fill from the start: every walkable tile must be reachable.
	var seen := {GrasslandMap.START: true}
	var todo: Array[Vector2i] = [GrasslandMap.START]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if g.is_walkable(c + d) and not seen.has(c + d):
				seen[c + d] = true
				todo.append(c + d)
	check(seen.size() == walkable and walkable > 400, "grassland: all %d walkable tiles connect to the gate (%d reached)" % [walkable, seen.size()])
	check(not g.find_path(GrasslandMap.START, GrasslandMap.CENTER).is_empty(), "grassland: a path leads from the gate to the boss clearing")
	var arena_clear := true
	for y in range(-GrasslandMap.ARENA_RADIUS, GrasslandMap.ARENA_RADIUS + 1):
		for x in range(-GrasslandMap.ARENA_RADIUS, GrasslandMap.ARENA_RADIUS + 1):
			arena_clear = arena_clear and g.is_walkable(GrasslandMap.CENTER + Vector2i(x, y))
	check(arena_clear, "grassland: the boss clearing is free of obstacles")
	var kinds := {}
	for u in g.units.get_children():
		if u.has_meta("prop"):
			kinds[u.get_meta("prop")] = true
	check(kinds.size() == 5, "grassland: all 5 prop kinds placed (%s)" % [kinds.keys()])
	var footprint := true
	for c: Vector2i in [Vector2i(6, 5), Vector2i(7, 5), Vector2i(6, 6), Vector2i(7, 6), Vector2i(4, 9), Vector2i(20, 8), Vector2i(22, 9), Vector2i(22, 8)]:
		footprint = footprint and not g.is_walkable(c)
	check(footprint, "grassland: round tree blocks 2x2, pine 1x1, boulder 3x2")
	check(g.is_walkable(Vector2i(3, 12)) and g.is_walkable(Vector2i(4, 14)), "grassland: bushes and small rocks are walkable")
	# Follow the dirt tiles from the gate: the road must reach the clearing without a gap.
	var road := {Vector2i(0, 15): true}
	var walk: Array[Vector2i] = [Vector2i(0, 15)]
	while not walk.is_empty():
		var c: Vector2i = walk.pop_back()
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if g.ground.get(c + d, "") == "dirt" and not road.has(c + d):
				road[c + d] = true
				walk.append(c + d)
	check(g.ground.get(Vector2i(0, 15), "") == "dirt" and road.has(GrasslandMap.CENTER), "grassland: the dirt road runs unbroken from the gate to the center")
	check(g.texture_repeat == CanvasItem.TEXTURE_REPEAT_ENABLED, "grassland: ground textures repeat")


## A save made on another map keeps progress but not the position.
func _test_save_is_per_map() -> void:
	_delete_save()
	await _new_map()
	player.level = 5
	player.teleport_to(Vector2i(7, 6))
	check(SaveGame.write(player), "save on the movement test map")
	await _new_map(GRASSLAND)
	check(player.level == 5 and player.cell == GrasslandMap.START, "grassland ignores a position saved on another map (at %s)" % player.cell)
	player.teleport_to(Vector2i(5, 16))
	SaveGame.write(player)
	await _new_map(GRASSLAND)
	check(player.cell == Vector2i(5, 16), "grassland restores its own saved position")


func _test_grassland_spawns() -> void:
	_delete_save()
	await _new_map(GRASSLAND, true)
	await process_frame
	await process_frame
	var count := {}
	var boss: Monster = null
	for u in map.units.get_children():
		var m := u as Monster
		if m != null:
			count[m.id] = count.get(m.id, 0) + 1
			if m.id == "mossback":
				boss = m
	check(count == {"bulbit": 6, "fluffle": 5, "pebbloc": 4, "chirpkin": 4, "mossback": 1}, "grassland: spawner fills the map (%s)" % count)
	check(boss != null and boss.cell == GrasslandMap.CENTER and boss.home == GrasslandMap.CENTER, "grassland: Mossback spawns in the center")
	# Let the field run for a while: monsters wander, animate and draw.
	await create_timer(3.0).timeout
	check(player.hp > 0, "grassland: the field runs for 3 s without errors")
	# Stand next to the boss and survive: it should open with a skill and paint its decal.
	player.max_hp = 999999
	player.hp = player.max_hp
	boss.hp = boss.max_hp / 2 - 1
	player.teleport_to(boss.cell + Vector2i(-1, 0))
	var saw_decal := false
	var used := {}
	for i in 60 * 12:
		await process_frame
		saw_decal = saw_decal or map.decals.get_child_count() > 0
		if boss.skill != Mossback.Skill.NONE:
			used[boss.skill] = true
		if player.cell != boss.cell + Vector2i(-1, 0) and not player.is_moving():
			player.teleport_to(boss.cell + Vector2i(-1, 0))
	check(saw_decal and used.size() >= 2, "grassland: Mossback uses its skills on its own with decals (%d kinds)" % used.size())


func _boss_at(offset: Vector2i) -> Mossback:
	var boss := _spawn("mossback", player.cell + offset) as Mossback
	boss.aggressive = false  # Tests start every skill by hand.
	boss._gap = 999.0
	return boss


func _decal_count() -> int:
	var n := 0
	for d in map.decals.get_children():
		if d is GroundDecal and not d.is_queued_for_deletion() and d.style != "burst":
			n += 1
	return n


## Starts skill s at the player; if dodge_to is set, the player steps there during the wind-up.
## Returns [HP lost, player cell right after the blow].
func _cast_boss_skill(boss: Mossback, s: Mossback.Skill, dodge_to := MovementMap.NO_CELL) -> Array:
	var start := player.cell
	player.hp = player.max_hp
	player._stun_t = 0.0
	player._slow_t = 0.0
	boss.start_skill(s, player)
	await process_frame
	var tell: float = Mossback.SKILLS[s].tell
	if dodge_to != MovementMap.NO_CELL:
		player.teleport_to(dodge_to)
	var hp_before := player.hp
	var land := tell
	if s != Mossback.Skill.CHARGE:
		var act: Dictionary = boss.anims[Mossback.SKILLS[s].act_anim]
		land += act.hit_frame * act.ms / 1000.0
	await create_timer(land + 0.12).timeout
	var result := [hp_before - player.hp, player.cell]
	await create_timer(1.0).timeout
	player.teleport_to(start)
	return result


func _test_mossback_skills() -> void:
	var p0 := player.cell
	var boss := _boss_at(Vector2i(3, 0))
	await process_frame
	boss.start_skill(Mossback.Skill.CHARGE, player)
	await process_frame
	var decal := map.decals.get_child(0) as GroundDecal
	check(decal != null and decal.cells == boss.skill_cells and p0 in boss.skill_cells, "Seruduk Lumut: the decal covers exactly the 4-tile charge line")
	check(boss.skill_cells.size() == 4 and boss._anim == "sk1_tell", "Seruduk Lumut: 4 tiles, tell animation")
	check(not boss.start_skill(Mossback.Skill.SPORE, player), "Mossback runs only one skill at a time")
	await create_timer(Mossback.SKILLS[Mossback.Skill.CHARGE].tell + 0.6).timeout
	check(_decal_count() == 0 and boss.skill == Mossback.Skill.NONE and boss.cooldowns[Mossback.Skill.CHARGE] > 10.0, "Seruduk Lumut: decal gone and 12 s cooldown after it lands")
	boss.free()
	player.teleport_to(p0)

	boss = _boss_at(Vector2i(3, 0))
	var r := await _cast_boss_skill(boss, Mossback.Skill.CHARGE)
	check(r[0] > 0 and r[1] == p0 + Vector2i(-2, 0), "Seruduk Lumut hits inside the line and knocks back 2 tiles (-%d HP)" % r[0])
	boss.free()
	boss = _boss_at(Vector2i(3, 0))
	r = await _cast_boss_skill(boss, Mossback.Skill.CHARGE, p0 + Vector2i(0, 2))
	check(r[0] <= 0, "Seruduk Lumut misses a player who stepped off the line")
	boss.free()

	boss = _boss_at(Vector2i(1, 0))
	r = await _cast_boss_skill(boss, Mossback.Skill.SPORE)
	check(r[0] > 0 and player.is_slowed(), "Awan Spora hits inside the cloud (-%d HP)" % r[0])
	boss.free()
	boss = _boss_at(Vector2i(1, 0))
	player.hp = player.max_hp
	boss.start_skill(Mossback.Skill.SPORE, player)
	await create_timer(0.8 + 0.24 + 0.12).timeout
	check(player.is_slowed() and player.step_time_factor() > 1.4, "Awan Spora slows 30%")
	await create_timer(1.0).timeout
	boss.free()
	player._slow_t = 0.0
	boss = _boss_at(Vector2i(1, 0))
	r = await _cast_boss_skill(boss, Mossback.Skill.SPORE, p0 + Vector2i(-3, 0))
	check(r[0] <= 0 and not player.is_slowed(), "Awan Spora misses outside its 2-tile radius")
	boss.free()

	boss = _boss_at(Vector2i(1, 0))
	check(boss.choose_skill(player) == Mossback.Skill.SPORE, "Mossback picks Awan Spora when the player is close")
	boss.hp = boss.max_hp / 2 - 1
	check(boss.choose_skill(player) == Mossback.Skill.ROOT, "below half HP it opens with Hentak Akar")
	boss.cooldowns[Mossback.Skill.SPORE] = 5.0
	boss.hp = boss.max_hp
	check(boss.choose_skill(player) == Mossback.Skill.NONE, "Hentak Akar is never used above half HP")
	player.hp = player.max_hp
	boss.start_skill(Mossback.Skill.ROOT, player)
	await process_frame
	check(p0 in boss.skill_cells and not (p0 + Vector2i(2, 0)) in boss.skill_cells and boss.skill_cells.size() >= 9, "Hentak Akar: cone of %d tiles in front only" % boss.skill_cells.size())
	await create_timer(1.2 + 0.12).timeout
	check(player.hp < player.max_hp and player.is_stunned(), "Hentak Akar hits inside the cone and stuns")
	await create_timer(1.2).timeout
	check(not player.is_stunned(), "the stun wears off after 1 s")
	boss.free()
	boss = _boss_at(Vector2i(1, 0))
	r = await _cast_boss_skill(boss, Mossback.Skill.ROOT, p0 + Vector2i(3, 0))
	check(r[0] <= 0 and not player.is_stunned(), "Hentak Akar misses behind the boss")
	boss.free()

	boss = _boss_at(Vector2i(3, 0))
	check(boss.choose_skill(player) == Mossback.Skill.CHARGE, "Mossback charges a player 3 tiles away in a line")
	boss.start_skill(Mossback.Skill.CHARGE, player)
	await create_timer(0.3).timeout
	boss.take_hit(player, 999999, false, false)
	await process_frame
	check(_decal_count() == 0 and boss.skill == Mossback.Skill.NONE, "a dying Mossback clears its decal")
	await create_timer(1.0).timeout
	check(player.hp == player.max_hp, "a dead Mossback's skill never lands")
	boss.free()
	player.teleport_to(p0)
	player.hp = player.max_hp


const EMBER := "vg_ember_strike"


## Element table: exact factors, the level step, neutral and same-element hits.
func _test_element_table() -> void:
	check(is_equal_approx(ElementDB.multiplier("ember", "spora"), 1.4), "element: ember hits spora x1.4")
	check(is_equal_approx(ElementDB.multiplier("spora", "ember"), 0.6), "element: spora hits ember x0.6")
	check(is_equal_approx(ElementDB.multiplier("arus", "ember"), 1.4) and is_equal_approx(ElementDB.multiplier("ember", "arus"), 0.6), "element: the ring wraps (arus beats ember)")
	check(ElementDB.multiplier("ember", "ember") == 1.0 and ElementDB.multiplier("ember", "angin") == 1.0, "element: same element and unrelated elements are x1.0")
	check(ElementDB.multiplier("netral", "spora") == 1.0 and ElementDB.multiplier("ember", "netral") == 1.0, "element: neutral never gains or loses")
	check(is_equal_approx(ElementDB.multiplier("ember", "spora", 4), 1.1) and is_equal_approx(ElementDB.multiplier("spora", "ember", 4), 0.9), "element: defender level 4 shrinks the bonus and the penalty to 10%")
	check(is_equal_approx(ElementDB.multiplier("ember", "spora", 9), 1.1), "element: level above the max is clamped")
	var beaten := {}
	var ring_ok := true
	for id in ElementDB.all_ids():
		if id == ElementDB.NEUTRAL:
			continue
		for other in ElementDB.all_ids():
			if ElementDB.beats(id, other):
				beaten[other] = beaten.get(other, 0) + 1
	for id in ElementDB.all_ids():
		if id != ElementDB.NEUTRAL and beaten.get(id, 0) != 1:
			ring_ok = false
	check(ring_ok and beaten.size() == ElementDB.all_ids().size() - 1, "element: every non-neutral element is beaten by exactly one element")


## Damage through the real Combat code: exact numbers with ATK fixed at 20 and DEF 0.
func _test_element_damage() -> void:
	_delete_save()
	await _new_map(GRASSLAND)
	var m := _spawn("grubby", Vector2i(10, 10))
	m.def = 0
	m.def_element = "spora"
	m.def_element_level = 1
	player.atk_min = 20
	player.atk_max = 20
	player.atk_element = "ember"
	m.hp = 200
	Combat.area(player, m, 1.0)
	check(m.hp == 200 - 28, "element: ember on spora deals 28 (20 x1.4)")
	m.def_element_level = 4
	m.hp = 200
	Combat.area(player, m, 1.0)
	check(m.hp == 200 - 22, "element: the same hit on a level 4 spora deals 22 (20 x1.1)")
	m.def_element = "ember"
	m.def_element_level = 1
	player.atk_element = "spora"
	m.hp = 200
	Combat.area(player, m, 1.0)
	check(m.hp == 200 - 12, "element: spora on ember deals 12 (20 x0.6)")
	player.atk_element = ElementDB.NEUTRAL
	m.hp = 200
	Combat.area(player, m, 1.0)
	check(m.hp == 200 - 20, "element: neutral hits deal the plain 20")
	m.hp = 200
	player.atk_element = "spora"
	m.def_element = "ember"
	Combat.area(player, m, 0.0)
	check(m.hp == 199, "element: damage never drops below 1")


## Monsters carry their elements from monsters.json; the player's blows follow the weapon.
func _test_element_data() -> void:
	check(MonsterDB.get_monster("grubby").def_element == "spora" and MonsterDB.get_monster("grubby").atk_element == ElementDB.NEUTRAL, "monster data: Grubby is spora, neutral blows")
	var snar := MonsterDB.get_monster("snarlhog")
	check(snar.def_element == "batu" and snar.def_element_level == 2, "monster data: Snarlhog is batu at element level 2")
	check(MonsterDB.get_monster("mossback").atk_element == "spora", "monster data: Mossback blows are spora")
	var m := _spawn("pebbloc", Vector2i(12, 8))
	check(m.def_element == "batu" and m.def_element_level == 3, "monster: Pebbloc gets batu level 3 from its data")
	player.weapon_element = "ember"
	player.recalc()
	check(player.atk_element == "ember", "player: the weapon element becomes the attack element")
	player.weapon_element = ElementDB.NEUTRAL
	player.recalc()
	check(player.atk_element == ElementDB.NEUTRAL, "player: back to neutral with the starting blade")


## Ember Strike is an elemental skill: element and numbers come from skills.json.
func _test_ember_strike() -> void:
	_delete_save()
	await _new_map(GRASSLAND)
	check(SkillDB.has_skill(EMBER) and SkillDB.get_skill(EMBER).element == "ember", "skill data: Ember Strike is an ember skill")
	check(SkillDB.get_skill(PS).element == "", "skill data: Power Strike uses the weapon element")
	player.gain_exp(0, player.job_exp_to_next())
	check(player.learn_skill(EMBER), "learn Ember Strike with a skill point")
	var cast := player.skill_cast(EMBER)
	check(cast.element == "ember" and cast.sp == 7 and cast.atk_pct == 120, "Ember Strike lv1: 7 SP, 120%, ember")
	var m := _spawn("grubby", Vector2i(10, 10))
	m.def_element = "spora"
	m.def_element_level = 1
	player.atk_element = ElementDB.NEUTRAL
	check(Combat.elemental_damage(player, m, 24, cast.element) == 33, "Ember Strike on spora: 24 x1.4 = 33")
	check(Combat.elemental_damage(player, m, 24, "") == 24, "a neutral player's plain skill keeps 24")
