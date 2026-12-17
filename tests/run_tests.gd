extends SceneTree
## Headless behavior checks for the preview. Run from the project folder:
## godot --headless --path . -s res://tests/run_tests.gd
## Exit code = number of failed checks.

const SCENE := "res://scenes/test/movement_test.tscn"
const GRASSLAND := "res://scenes/test/grassland_test.tscn"
## Ironfall Strike (Vanguard) took the place of the old Power Strike.
const PS := "vg_ironfall_strike"
const TEST_SAVE := "user://test_save.json"

var _fails := 0
var map: MovementMap
var player: Player


func _initialize() -> void:
	_run()


func _run() -> void:
	NetMode.offline = true  # the checks below run on FakeNetClient and save files; tests/net_tests.gd goes online on purpose
	SaveGame.path = TEST_SAVE
	GameSettings.path = "user://test_settings.cfg"
	# Tests never touch the player's own Auto Serang settings.
	AutoAttack.cfg_path = "user://test_auto_attack.cfg"
	_delete_save()
	await _new_map()
	if "world" in OS.get_cmdline_user_args():
		# godot --headless --path . -s res://tests/run_tests.gd -- world : only the world pack checks.
		await load("res://tests/world_tests.gd").new().run(self)
		_delete_save()
		print("%s: %d failed" % ["FAIL" if _fails > 0 else "OK", _fails])
		quit(_fails)
		return
	if "net" in OS.get_cmdline_user_args():
		# godot --headless --path . -s res://tests/run_tests.gd -- net : only the online layer checks (no server needed).
		await load("res://tests/net_tests.gd").new().run(self)
		print("%s: %d failed" % ["FAIL" if _fails > 0 else "OK", _fails])
		quit(_fails)
		return
	if "portraits" in OS.get_cmdline_user_args():
		# godot --headless --path . -s res://tests/run_tests.gd -- portraits : only the NPC portrait checks.
		await load("res://tests/npc_portrait_tests.gd").new().run(self)
		_delete_save()
		print("%s: %d failed" % ["FAIL" if _fails > 0 else "OK", _fails])
		quit(_fails)
		return
	if "audio" in OS.get_cmdline_user_args():
		# godot --headless --path . -s res://tests/run_tests.gd -- audio : only the audio checks.
		await load("res://tests/audio_tests.gd").new().run(self)
		_delete_save()
		print("%s: %d failed" % ["FAIL" if _fails > 0 else "OK", _fails])
		quit(_fails)
		return
	_test_data_files()
	_test_job_and_skills()
	await _test_death_penalty()
	await _test_aggressive_chase()
	await load("res://tests/ranged_attack_tests.gd").new().run(self, self)
	await load("res://tests/walk_click_tests.gd").new().run(self, self)
	await load("res://tests/ranged_shot_tests.gd").new().run(self, self)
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
	_test_holy_ghost()
	await _test_element_damage()
	await _test_element_data()
	await _test_ember_strike()
	_test_skill_data()
	_test_player_assets()
	_test_aoe_cells()
	await _test_job_change()
	await _test_learn_rules()
	await _test_skill_rules()
	await _test_skill_damage()
	await _test_skill_targeting()
	await _test_fx_nodes()
	await _test_hud_skills()
	await _test_save_job_and_migration()
	await _test_liora_placement()
	await _test_liora_talk()
	_test_liora_quest()
	await _test_liora_quest_clarity()
	await _test_liora_shop()
	await _test_keping_quest_save()
	await load("res://tests/npc_tests.gd").new().run(self)
	await load("res://tests/skill_handler_tests.gd").new().run(self)
	load("res://tests/skill_requirement_tests.gd").new().run(self)
	await load("res://tests/motion_tests.gd").new().run(self)
	await load("res://tests/ui_tests.gd").new().run(self)
	await load("res://tests/skill_flow_tests.gd").new().run(self)
	await load("res://tests/audio_tests.gd").new().run(self)
	await load("res://tests/auto_attack_tests.gd").new().run(self, self)
	await load("res://tests/pregame_tests.gd").new().run(self)
	await load("res://tests/net_tests.gd").new().run(self)
	await load("res://tests/world_tests.gd").new().run(self)
	await load("res://tests/npc_portrait_tests.gd").new().run(self)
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
	check(SkillDB.get_skill(PS).max_level == 10 and SkillDB.at_level(PS, 3).sp == 8 and SkillDB.at_level(PS, 6).sp == 15, "skills: Ironfall Strike lv3 = 8 SP, lv6 = 15 SP")


func _test_job_and_skills() -> void:
	check(player.job == "fledgling" and player.job_level == 1 and player.skill_points == 0, "fresh player is a Fledgling at job 1 with 0 skill points")
	check(player.skill_cast(PS).is_empty(), "Ironfall Strike is not learned at start")
	check(not player.learn_skill(PS), "cannot learn a skill without a skill point")
	player.gain_exp(0, player.job_exp_to_next())
	check(player.job_level == 2 and player.skill_points == 1, "job level up gives 1 skill point")
	check(not player.learn_skill(PS) and player.skill_points == 1, "a Fledgling cannot learn a Vanguard skill")
	player.job = "vanguard"  # The job change itself is tested in _test_job_change.
	check(player.learn_skill(PS), "learn Ironfall Strike with the point")
	var cast := player.skill_cast(PS)
	check(cast.level == 1 and cast.sp == 8 and cast.power == 130, "Ironfall Strike lv1 = 8 SP, 130%")
	player.gain_exp(0, 100000)
	check(player.job_level == Player.JOB_MAX_LEVEL and player.job_exp == 0, "job exp stops at job max")
	check(player.skill_points == Player.JOB_MAX_LEVEL - 2, "one skill point per job level")
	for i in 4:
		player.learn_skill(PS)
	cast = player.skill_cast(PS)
	check(player.skill_level(PS) == 5 and cast.sp == 8 and cast.power == 250, "Ironfall Strike lv5 = 8 SP, 250%")
	for i in 4:
		player.learn_skill(PS)
	cast = player.skill_cast(PS)
	check(player.skill_level(PS) == 9 and player.skill_points == 0 and not player.learn_skill(PS), "points run out at lv9")
	check(cast.sp == 15 and cast.power == 370, "Ironfall Strike lv9 = 15 SP, 370%")


func _test_death_penalty() -> void:
	player.exp_points = 50
	var expected := 50 - ceili(player.exp_to_next() * 0.01)
	player.take_hit(null, 999999, false, false)
	check(player.dead and player.exp_points == expected, "death costs 1%% of next level EXP (%d -> %d)" % [50, player.exp_points])
	await process_frame
	check(player.dead and map.hud.death_screen_visible(), "death: the death screen shows and the player stays down")
	map.hud.revive_button().pressed.emit()
	check(not player.dead and player.cell == player.spawn_cell and player.hp == player.max_hp, "death: the revive button brings the player back at the spawn cell")
	player.exp_points = 0
	player.take_hit(null, 999999, false, false)
	check(player.exp_points == 0, "death penalty never goes below 0 EXP")
	player.revive()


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
	player.job = "vanguard"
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
		"job": "vanguard", "skill_points": 1,
		"skills": {"no_such_skill": 3, PS: 99}, "inventory": {"no_such_item": 2, "blue_potion": 4},
		"cell": [12, 5]}))
	f.close()
	await _new_map()
	check(player.level == 3 and player.stat("str") == Player.MAX_STAT, "load clamps stats to the cap")
	check(player.skill_levels == {PS: 10}, "load drops unknown skills and clamps skill level")
	check(player.skill_points == 4, "load refunds the points of the unknown skill (1 + 3)")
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
	check(ItemDB.get_item("red_potion").icon is Texture2D, "items.json: the old potions use the design page icons")
	check(ItemDB.is_usable("red_tonic") and ItemDB.get_item("red_tonic").heal_hp == 25, "items.json: Tonik Merah heals 25")
	_test_item_icons()


## Every item shows an atlas icon (bag, shop, ground, hotbar), never the plain color box.
func _test_item_icons() -> void:
	var atlas: Image = (load("res://ui/icons/items/items_atlas_64.png") as Texture2D).get_image()
	check(atlas.get_size() == Vector2i(640, 640), "item icons: the atlas is 640x640 (97 icons)")
	var ids := ItemDB.all_ids()
	var missing: Array[String] = []
	var blank: Array[String] = []
	var rects := {}
	var dupes: Array[String] = []
	for id: String in ids:
		var tex := ItemDB.get_item(id).icon as AtlasTexture
		if tex == null:
			missing.append(id)
			continue
		var key := str(tex.region)
		if rects.has(key):
			dupes.append("%s=%s" % [id, rects[key]])
		rects[key] = id
		var img := atlas.get_region(Rect2i(tex.region))
		var seen := false
		for y in img.get_height():
			for x in img.get_width():
				if img.get_pixel(x, y).a > 0.1:
					seen = true
					break
			if seen:
				break
		if not seen:
			blank.append(id)
	check(ids.size() == 97, "item icons: 97 items (%d)" % ids.size())
	check(missing.is_empty(), "item icons: every item has an atlas icon, no color box (%s)" % [missing])
	check(blank.is_empty(), "item icons: no icon is an empty atlas cell (%s)" % [blank])
	check(dupes.is_empty(), "item icons: no two items share an icon (%s)" % [dupes])
	var spec_ok := true
	var raw: Dictionary = DataFile.read(ItemDB.PATH)
	for id: String in ids:
		var ui: Variant = raw[id].get("ui_icon", "")
		spec_ok = spec_ok and UiDB.spec().items.has(ui) and UiDB.spec().items[ui].atlas_64[2] == 64
	check(spec_ok, "item icons: every ui_icon is an entry in ui_spec items")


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
	# Up to 12 s of real time, not a frame count: headless runs well above 60 FPS,
	# so 720 frames was only ~5 s and the second skill could miss the window.
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 12000 and not (saw_decal and used.size() >= 2):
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


## Cinder Lance (Arcanist, fire) is the elemental skill now; the data says "fire", the game says "ember".
const EMBER := "ar_cinder_lance"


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


func _test_holy_ghost() -> void:
	check(ElementDB.has("holy") and ElementDB.has("ghost") and ElementDB.name_of("holy") == "Suci" and ElementDB.name_of("ghost") == "Hantu", "element: holy (Suci) and ghost (Hantu) exist")
	check(is_equal_approx(ElementDB.multiplier("holy", "ghost"), 1.4) and is_equal_approx(ElementDB.multiplier("ghost", "holy"), 1.4), "element: holy and ghost each hit the other for x1.4")
	check(is_equal_approx(ElementDB.multiplier("holy", "ghost", 4), 1.1) and ElementDB.multiplier("holy", "holy") == 1.0, "element: the bonus shrinks with the level and holy on holy is x1.0")
	var others := ["ember", "spora", "angin", "batu", "arus", "netral"]
	var untouched := true
	for o in others:
		untouched = untouched and ElementDB.multiplier("holy", o) == 1.0 and ElementDB.multiplier(o, "holy") == 1.0 and ElementDB.multiplier("ghost", o) == 1.0 and ElementDB.multiplier(o, "ghost") == 1.0
	check(untouched, "element: holy and ghost are neutral against the five-ring and neutral")
	check(is_equal_approx(ElementDB.multiplier("ember", "spora"), 1.4) and is_equal_approx(ElementDB.multiplier("spora", "ember"), 0.6) and is_equal_approx(ElementDB.multiplier("arus", "ember"), 1.4), "element: the five-element ring keeps its multipliers")
	var skill_ids_ok := true
	for id: String in SkillDB.all_ids():
		var e: Variant = SkillDB.get_skill(id).element
		if e != null and str(e) in ["holy", "ghost"]:
			skill_ids_ok = skill_ids_ok and SkillDB.element_id(e) == str(e)
	check(skill_ids_ok, "element: holy and ghost skills hit with their own element")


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


## Cinder Lance is an elemental skill: element and numbers come from skills_all.json.
func _test_ember_strike() -> void:
	_delete_save()
	await _new_map(GRASSLAND)
	check(SkillDB.has_skill(EMBER) and SkillDB.element_id(SkillDB.get_skill(EMBER).element) == "ember", "skill data: fire maps to the ember element")
	check(SkillDB.at_level(PS, 1).element == "", "skill data: Ironfall Strike (element weapon) uses the weapon element")
	check(SkillDB.element_id("water") == "arus" and SkillDB.element_id("wind") == "angin" and SkillDB.element_id("earth") == "batu" and SkillDB.element_id("poison") == "spora", "skill data: water/wind/earth/poison map to arus/angin/batu/spora")
	check(SkillDB.element_id("neutral") == "netral" and SkillDB.element_id("holy") == "holy" and SkillDB.element_id("ghost") == "ghost" and SkillDB.element_id(null) == "", "skill data: neutral stays neutral, holy and ghost are their own elements; null is the weapon's")
	player.job = "arcanist"
	player.gain_exp(0, player.job_exp_to_next())
	check(player.learn_skill(EMBER), "learn Cinder Lance with a skill point")
	var cast := player.skill_cast(EMBER)
	check(cast.element == "ember" and cast.sp == 6 and cast.power == 30 and cast.hits == 1, "Cinder Lance lv1: 6 SP, 30% x1 hit, ember")
	var m := _spawn("grubby", Vector2i(10, 10))
	m.def_element = "spora"
	m.def_element_level = 1
	player.atk_element = ElementDB.NEUTRAL
	check(Combat.elemental_damage(player, m, 24, cast.element) == 33, "Ember Strike on spora: 24 x1.4 = 33")
	check(Combat.elemental_damage(player, m, 24, "") == 24, "a neutral player's plain skill keeps 24")


# --- job sheets and the 237-skill system ----------------------------------------

## skills_all.json / index.json / fx.json / decals as a whole: counts, links and classification.
func _test_skill_data() -> void:
	var ids := SkillDB.all_ids()
	check(ids.size() == 237, "skills: 237 skills loaded (%d)" % ids.size())
	check(SkillDB.job_ids().size() == 19 and SkillDB.job_ids()[0] == "fledgling", "skills: 19 jobs, Fledgling first")
	check(SkillDB.job_chain("warden") == (["fledgling", "vanguard", "warden"] as Array[String]), "skills: warden grew out of fledgling > vanguard")
	check(SkillDB.children_of("fledgling").size() == 6, "skills: Fledgling has 6 first jobs")
	var handlers := {}
	var bad_links := []
	var bad_elem := []
	var bad_level := []
	for id: String in ids:
		var s := SkillDB.get_skill(id)
		handlers[s.handler] = true
		if not SkillDB.has_job(s.job):
			bad_links.append(id)
		for q: Dictionary in s.requires + s.requires_any:
			if not SkillDB.has_skill(q.skill) or q.level > SkillDB.get_skill(q.skill).max_level:
				bad_links.append(id + "->" + q.skill)
		if s.element != null and not SkillDB.ELEMENT_MAP.has(str(s.element)):
			bad_elem.append(id)
		var mapped := SkillDB.element_id(s.element)
		if mapped != "" and not ElementDB.has(mapped):
			bad_elem.append(id)
		for lv in range(1, s.max_level + 1):
			var c := SkillDB.at_level(id, lv)
			if c.sp < 0 or c.hits < 1 or c.cast_ms < 0.0 or c.delay_ms < 0.0:
				bad_level.append("%s lv%d" % [id, lv])
	check(bad_links.is_empty(), "skills: every job and prerequisite exists %s" % [bad_links])
	check(bad_elem.is_empty(), "skills: every element maps to a real ElementDB id %s" % [bad_elem])
	check(bad_level.is_empty(), "skills: at_level works at every level of every skill %s" % [bad_level])
	# Every handler in the data is either implemented, passive or on the unsupported list.
	var listed := {}
	for h in SkillCaster.IMPLEMENTED + SkillCaster.PASSIVE + SkillCaster.UNSUPPORTED:
		listed[h] = listed.get(h, 0) + 1
	var unclassified := []
	for h: String in handlers:
		if not listed.has(h):
			unclassified.append(h)
	var dead_names := []
	var twice := []
	for h: String in listed:
		if not handlers.has(h):
			dead_names.append(h)
		if listed[h] > 1:
			twice.append(h)
	check(unclassified.is_empty(), "skills: every handler is classified %s" % [unclassified])
	check(dead_names.is_empty() and twice.is_empty(), "skills: no handler listed twice or listed but unused %s %s" % [dead_names, twice])
	check(SkillCaster.support_of("magic_hit") == "active" and SkillCaster.support_of("passive_stat") == "passive" and SkillCaster.support_of("trap") == "active" and SkillCaster.support_of("nonsense") == "unsupported", "skills: support_of tells active, passive and unsupported apart")
	# Effects and decals: every skill points at sheets that exist and have the size fx.json says.
	check(SkillFx.all_ids().size() == 330, "fx: 330 effects in fx.json (%d)" % SkillFx.all_ids().size())
	var missing := []
	var wrong_size := []
	for id: String in ids:
		var s := SkillDB.get_skill(id)
		for f: Dictionary in s.anim.fx:
			if not SkillFx.has_fx(f.id):
				missing.append(f.id)
		var decal: Variant = s.anim.get("decal")
		if decal is Dictionary and not ResourceLoader.exists("res://assets/skills/decals/%s_%s.png" % [decal.shape, decal.style]):
			missing.append("decal " + str(decal.shape))
	for fid: String in SkillFx.all_ids():
		var m := SkillFx.meta(fid)
		var tex := load(SkillFx.DIR + fid + ".png") as Texture2D
		if tex == null:
			missing.append(fid + ".png")
			continue
		var want := Vector2i(int(m.cell[0]) * int(m.frames), int(m.cell[1]) * int(m.dirs))
		if Vector2i(tex.get_size()) != want:
			wrong_size.append(fid)
	check(missing.is_empty(), "fx: every effect and decal a skill names exists %s" % [missing.slice(0, 5)])
	check(wrong_size.is_empty(), "fx: every sheet is frames x dirs cells of the size in fx.json %s" % [wrong_size.slice(0, 5)])
	var decal_files := 0
	for f in DirAccess.get_files_at("res://assets/skills/decals"):
		if f.ends_with(".png"):
			decal_files += 1
	check(decal_files == 24, "decals: 24 textures (%d)" % decal_files)


## The job sheets: all 19 jobs x 2 genders x 4 animations load and match the cell sizes of frames.json.
func _test_player_assets() -> void:
	var frames := DataFile.read("res://assets/sprites/player/frames.json")
	var anims: Dictionary = frames.anims
	var bad := []
	var n := 0
	for job in SkillDB.job_ids():
		for g in ["m", "f"]:
			for anim: String in Player.ANIMS:
				var tex := load(Player.SPRITE_PATH % [job, job, g, anim]) as Texture2D
				n += 1
				var a: Dictionary = Player.ANIMS[anim]
				if tex == null or Vector2(tex.get_size()) != Vector2(a.cell.x * a.frames, a.cell.y * 8):
					bad.append("%s_%s_%s" % [job, g, anim])
	check(n == 152 and bad.is_empty(), "sprites: all %d job sheets load at frames x 8 rows of the cell size %s" % [n, bad.slice(0, 5)])
	var same := true
	for anim: String in Player.ANIMS:
		var a: Dictionary = Player.ANIMS[anim]
		var f: Dictionary = anims[anim]
		same = same and a.frames == f.frames and a.ms == f.ms and a.cell == Vector2(f.cell_s[0], f.cell_s[1]) and a.loop == f.loop
	check(same, "sprites: Player.ANIMS matches frames.json (frames, ms, sprite cell, loop)")


func _test_aoe_cells() -> void:
	var c := Vector2i(10, 10)
	var sq := SkillCaster.aoe_cells({"shape": "square", "size": 5}, c, c, Vector2i(1, 0))
	check(sq.size() == 25 and c + Vector2i(2, 2) in sq and not c + Vector2i(3, 0) in sq, "aoe: square 5 is 5x5 around the center")
	var ci := SkillCaster.aoe_cells({"shape": "circle", "size": 7}, c, c, Vector2i(1, 0))
	check(c + Vector2i(3, 0) in ci and not c + Vector2i(4, 0) in ci and not c + Vector2i(3, 3) in ci, "aoe: circle 7 reaches 3 tiles straight, not the corner")
	var ln := SkillCaster.aoe_cells({"shape": "line", "size": 4}, c, c, Vector2i(1, 0))
	check(ln == ([c + Vector2i(1, 0), c + Vector2i(2, 0), c + Vector2i(3, 0), c + Vector2i(4, 0)] as Array[Vector2i]), "aoe: line 4 runs 4 tiles from the caster")
	var cone := SkillCaster.aoe_cells({"shape": "cone", "size": 2}, c, c, Vector2i(1, 0))
	check(not c in cone and c + Vector2i(1, 0) in cone and c + Vector2i(2, 0) in cone and not c + Vector2i(-1, 0) in cone, "aoe: cone 2 opens in front of the caster only")
	var cross := SkillCaster.aoe_cells({"shape": "cross", "size": 5}, c, c, Vector2i(1, 0))
	check(cross.size() == 9 and c + Vector2i(0, -2) in cross and not c + Vector2i(1, 1) in cross, "aoe: cross 5 is a plus with arms of 2")


func _test_job_change() -> void:
	_delete_save()
	await _new_map()
	check(not player.change_job("vanguard"), "job change: refused at job level 1")
	player.job_level = Player.JOB_MAX_LEVEL
	check(not player.change_job("vanguard") and player.job == "fledgling", "job change: refused without Basic Training 9")
	player.skill_levels[SkillDB.BASIC_TRAINING] = 9
	check(player.change_job_blocker("warden") != "" and player.change_job_blocker("nonsense") != "", "job change: only a direct child job is allowed")
	check(player.change_job("vanguard"), "job change: Fledgling to Vanguard with job 10 and Basic Training 9")
	check(player.job == "vanguard" and player.job_level == 1 and player.job_exp == 0, "job change: new job starts at job level 1")
	check(player._sheets["idle"].resource_path.ends_with("/vanguard/vanguard_m_idle.png"), "job change: the Vanguard sprite sheets are loaded")
	check(player.change_job_blocker("warden") != "", "job change: Warden needs job level 10 as a Vanguard")
	player.job_level = Player.JOB_MAX_LEVEL
	check(player.change_job("warden") and player.job == "warden", "job change: Vanguard to Warden (no Basic Training gate after the first job)")


func _test_learn_rules() -> void:
	_delete_save()
	await _new_map()
	player.job = "vanguard"
	player.skill_points = 30
	check(player.learn_blocker("vg_unbowed_stance").contains("Challenger"), "learn: Unbowed Stance needs Challenger's Glare first")
	for i in 5:
		player.learn_skill("vg_challengers_glare")
	check(player.learn_skill("vg_unbowed_stance"), "learn: Unbowed Stance after Challenger's Glare Lv 5")
	check(player.learn_blocker("ar_cinder_lance") != "", "learn: an Arcanist skill is blocked for a Vanguard")
	check(player.learn_blocker("fl_basic_training") == "", "learn: the first job's skills stay learnable")
	player.job = "troubadour"
	player.skill_levels["tb_echo_refrain"] = 1
	check(player.learn_blocker("tb_twinflame_overture") != "", "learn: either-or prerequisite blocks with neither training")
	player.skill_levels["tb_whirlstep_training"] = 10
	check(player.learn_blocker("tb_twinflame_overture") == "", "learn: either-or prerequisite passes with one of them")
	# Passive mastery: Blade Discipline adds flat ATK only with a sword_1h or dagger.
	player.job = "vanguard"
	player.skill_levels.clear()
	player.recalc()
	var base_max := player.atk_max
	player.skill_levels["vg_blade_discipline"] = 2
	player.recalc()
	check(player.atk_max == base_max + 8 and player.atk_min >= 8, "passive: Blade Discipline Lv2 adds 8 ATK with a dagger")
	player.equip_weapon("spear")
	player.recalc()
	check(player.atk_max == base_max, "passive: no bonus with a spear")
	check(not player.equip_weapon("laser") and player.weapon_type == "spear", "weapon: an unknown weapon type is refused")


## Weapon rules, gear, SP, cast time, cooldown and global delay, all through the real caster.
func _test_skill_rules() -> void:
	_delete_save()
	await _new_map(GRASSLAND)
	player.job = "vanguard"
	player.skill_levels["vg_longhaft_lunge"] = 1
	player.sp = player.max_sp
	check(player.caster.blocker("vg_longhaft_lunge").contains("tombak"), "rules: a spear skill refuses a dagger")
	player.equip_weapon("spear")
	check(player.caster.blocker("vg_longhaft_lunge") == "", "rules: the same skill is fine with a spear")
	player.job = "prowler"
	player.skill_levels["pw_viper_kiss"] = 1
	player.equip_weapon("bow")
	check(player.caster.blocker("pw_viper_kiss").contains("tidak bisa"), "rules: weapon_forbid blocks Viper Kiss with a bow")
	player.equip_weapon("dagger")
	check(player.caster.blocker("pw_viper_kiss") == "", "rules: Viper Kiss is fine with a dagger")
	player.job = "templar"
	player.skill_levels["tp_rampart_slam"] = 1
	check(player.caster.blocker("tp_rampart_slam").contains("perisai"), "rules: gear_req blocks Rampart Slam without a shield")
	player.set_gear("shield", true)
	check(player.caster.blocker("tp_rampart_slam") == "", "rules: Rampart Slam is fine with a shield")
	player.set_gear("shield", false)
	check(not player.has_gear("shield"), "rules: gear comes off")
	check(player.caster.blocker("vg_blade_discipline").contains("belum dipelajari") and player.caster.blocker("fl_basic_training") != "", "rules: unlearned and passive skills cannot be cast")
	player.skill_levels["fw_edgecraft"] = 1
	var sp_before := player.sp
	check(player.caster.blocker("fw_edgecraft").contains("pasif") and not player.caster.begin("fw_edgecraft") and player.sp == sp_before, "rules: a passive skill (even with an active handler) refuses and costs nothing")
	player.set_gear("shield", true)
	player.sp = 0
	check(player.caster.blocker("tp_rampart_slam").contains("SP"), "rules: no SP, no cast")
	player.set_gear("shield", false)
	# Cast time, SP paid at the end, cooldown and global delay: Needlewind Pierce (cast 600, cd 3000).
	const NW := "st_needlewind_pierce"
	player.job = "strider"
	player.skill_levels[NW] = 1
	player.equip_weapon("bow")
	player.set_gear("arrows", true)
	var m := _spawn("grubby", player.cell + Vector2i(3, 0))
	m.hp = 9999
	m.aggressive = false
	player.sp = player.max_sp
	var cost: int = SkillDB.at_level(NW, 1).sp
	var sp0 := player.sp
	check(player.caster.begin(NW, m) and player.caster.is_casting(), "cast: Needlewind Pierce starts a cast")
	check(player.sp == sp0 and player.caster.blocker(NW).contains("merapal"), "cast: SP is not paid while casting, no second cast")
	var total: float = player.caster.casting.total_ms
	check(is_equal_approx(total, 600.0 * (1.0 - player.stat("dex") / 150.0)), "cast: DEX shortens the cast (%.0f ms)" % total)
	check(await _wait_until(func() -> bool: return not player.caster.is_casting(), 3.0), "cast: the cast ends")
	check(player.sp == sp0 - cost, "cast: SP is paid when it ends (-%d)" % cost)
	check(player.caster.cooldown_left(NW) > 2500.0 and player.caster.global_ms > 0.0, "cast: cooldown and global delay start")
	player.sp = player.max_sp
	check(player.caster.blocker(NW).contains("delay"), "global delay: no skill during it")
	check(await _wait_until(func() -> bool: return player.caster.global_ms <= 0.0, 3.0), "global delay: it ends")
	check(player.caster.blocker(NW).contains("cooldown"), "cooldown: the skill's own cooldown outlasts the global delay")
	player.caster.cooldowns.clear()
	check(player.caster.blocker(NW) == "", "cooldown: usable again once it is over")
	# Interrupts: walking away or a hit cancels a cast, nothing is paid.
	_delete_save()
	await _new_map(GRASSLAND)
	player.job = "arcanist"
	player.skill_levels[EMBER] = 1
	player.sp = player.max_sp
	var foe := _spawn("grubby", player.cell + Vector2i(3, 0))
	foe.aggressive = false
	var sp1 := player.sp
	check(player.caster.begin(EMBER, foe) and player.caster.is_casting(), "interrupt: Cinder Lance starts casting")
	player.move_to(player.cell + Vector2i(0, 1))
	check(not player.caster.is_casting() and player.sp == sp1, "interrupt: walking away cancels the cast for free")
	check(player.caster.begin(EMBER, foe), "interrupt: it can start again")
	player.take_hit(foe, 1, false, false)
	check(not player.caster.is_casting() and player.sp == sp1, "interrupt: a hit cancels the cast for free")
	player.stats["dex"] = 99
	player.caster.begin(EMBER, foe)
	check(is_equal_approx(float(player.caster.casting.total_ms), 400.0 * (1.0 - 99.0 / 150.0)), "cast: DEX 99 cuts a 400 ms cast to 136 ms")
	player.caster.cancel()


func _test_skill_damage() -> void:
	_delete_save()
	await _new_map(GRASSLAND)
	player.job = "arcanist"
	player.max_sp = 200  # The level 1 pool is too small for a 25 SP skill.
	player.sp = player.max_sp
	# Magic with an area: Ember Comet hits everything within 2 tiles of the target and nothing farther.
	player.skill_levels["ar_ember_comet"] = 1
	var a := _spawn("grubby", Vector2i(10, 10))
	var b := _spawn("grubby", Vector2i(11, 12))
	var far := _spawn("grubby", Vector2i(15, 10))
	for u in [a, b, far]:
		u.hp = 500
		u.aggressive = false
		u._think = 9999.0  # Stand still: a wanderer could step out of the blast.
	player.teleport_to(Vector2i(8, 10))
	var sp0 := player.sp
	check(player.caster.begin("ar_ember_comet", a), "damage: Ember Comet starts")
	var warn_seen := false
	for d in map.decals.get_children():
		warn_seen = warn_seen or (d is SkillDecal and d.style == "warn")
	check(warn_seen, "damage: the warning decal shows while it casts")
	await _wait_until(func() -> bool: return not player.caster.is_casting(), 3.0)
	check(a.hp < 500 and b.hp < 500 and far.hp == 500, "damage: the 5x5 blast hit the two near monsters, not the far one (%d %d %d)" % [a.hp, b.hp, far.hp])
	check(player.sp == sp0 - 25, "damage: Ember Comet cost 25 SP")
	await process_frame
	var warn_left := false
	for d in map.decals.get_children():
		warn_left = warn_left or (d is SkillDecal and not d.is_queued_for_deletion())
	check(not warn_left, "damage: the warning decal is gone after the cast")
	var fx_count := 0
	for u in map.units.get_children():
		if u is SkillFx:
			fx_count += 1
	check(fx_count > 0, "damage: effect sprites played (%d)" % fx_count)
	# Multi-hit: Cinder Lance Lv3 hits 3 times.
	_delete_save()
	await _new_map(GRASSLAND)
	player.job = "arcanist"
	player.sp = player.max_sp
	player.skill_levels[EMBER] = 3
	var m := _spawn("grubby", Vector2i(8, 8))
	m.hp = 500
	m.aggressive = false
	var hits := [0]
	m.hp_changed.connect(func(_u: Unit) -> void: hits[0] += 1)
	player.caster.begin(EMBER, m)
	await _wait_until(func() -> bool: return hits[0] >= 3, 4.0)
	check(hits[0] == 3 and m.hp < 500, "damage: Cinder Lance Lv3 lands 3 hits (%d)" % hits[0])
	# Physical: Ironfall Strike, retried a few times because a physical hit can miss.
	player.job = "vanguard"
	player.skill_levels[PS] = 1
	player.hit = 999
	m.flee = 0
	m.hp = 500
	var landed := false
	for i in 6:
		player.caster.global_ms = 0.0
		player.caster.cooldowns.clear()
		player.sp = player.max_sp
		player.caster.begin(PS, m)
		await process_frame
		if m.hp < 500:
			landed = true
			break
	check(landed, "damage: Ironfall Strike hurts an adjacent monster")
	# Heal on self.
	player.job = "fledgling"
	player.skill_levels["fl_field_dressing"] = 1
	player.caster.global_ms = 0.0
	player.hp = 10
	player.sp = player.max_sp
	var sp1 := player.sp
	check(player.caster.begin("fl_field_dressing") and player.hp == 18 and player.sp == sp1 - 3, "heal: Field Dressing heals 8 HP for 3 SP at once")


## Targeting by skill type through the map: self at once, enemy needs a target, ground needs a click.
func _test_skill_targeting() -> void:
	_delete_save()
	await _new_map(GRASSLAND)
	player.job = "vanguard"
	player.skill_levels[PS] = 1
	player.skill_levels["fl_field_dressing"] = 1
	player.skill_levels["vg_unbowed_stance"] = 1
	player.max_sp = 200
	player.sp = player.max_sp
	player.hp = 10
	map.request_skill("fl_field_dressing")
	check(player.hp > 10 and not map.skill_targeting, "targeting: a self skill casts at once")
	player.caster.global_ms = 0.0
	map.request_skill(PS)
	check(map.skill_targeting and map.pending_skill().id == PS, "targeting: an enemy skill without a target waits for a click")
	map.skill_targeting = false
	var m := _spawn("grubby", player.cell + Vector2i(1, 0))
	m.aggressive = false
	player.attack(m)
	map.request_skill(PS)
	check(not map.skill_targeting and player.queued_skill.get("id", "") == PS, "targeting: with a target it queues at once")
	player.queued_skill = {}
	player.target = null
	player.job = "arcanist"
	player.skill_levels["ar_squall_crown"] = 1
	map.request_skill("ar_squall_crown")
	check(map.skill_targeting and map.pending_skill().target == "ground", "targeting: a ground skill waits for a ground click")
	var spot := player.cell + Vector2i(2, 0)
	check(player.use_skill(map.pending_skill(), spot) and player.queued_skill.cell == spot, "targeting: a ground click queues the skill on that cell")
	map.skill_targeting = false
	await _wait_until(func() -> bool: return player.queued_skill.is_empty(), 6.0)
	check(player.queued_skill.is_empty() and (player.caster.is_casting() or player.caster.global_ms > 0.0), "targeting: the player walked into range and cast it")
	player.caster.cancel()
	var sp := player.sp
	map.request_skill("fw_edgecraft")
	check(player.sp == sp and not player.caster.is_casting(), "targeting: a passive skill does nothing")


func _test_fx_nodes() -> void:
	_delete_save()
	await _new_map(GRASSLAND)
	var fx := map.add_skill_fx("vg_ironfall_strike_release", player.position, 3)
	check(fx.get_parent() == map.units and fx.facing == 3 and fx.z_index == 1, "fx node: placed with the facing row, over the body")
	check(SkillFx.meta("vg_ironfall_strike_release").dirs == 8 and SkillFx.facing_of(Vector2.DOWN) == 0 and SkillFx.facing_of(Vector2.LEFT) == 2 and SkillFx.facing_of(Vector2.UP) == 4, "fx node: 8-direction rows follow S, SW, W, NW, N")
	var under := map.add_skill_fx("ar_cinder_lance_sigil", player.position, 0, 0.3)
	check(under.z_index == -1 and under._info.loop, "fx node: a looping effect on the under layer")
	var from := player.position
	var to := player.position + Vector2(200, 100)
	var proj := map.add_skill_fx("ar_ember_comet_ball", from, 0, 0.0, to)
	check(proj.flies and proj.facing == SkillFx.facing_of(to - from), "fx node: a projectile faces the way it flies")
	var ms := SkillFx.play_ms("vg_ironfall_strike_release")
	# Holders, not captures: a lambda that captured a node errors once the node is freed.
	var gone := func(h: Array) -> bool: return not is_instance_valid(h[0]) or h[0].is_queued_for_deletion()
	var fx_h := [fx]
	var under_h := [under]
	var proj_h := [proj]
	await _wait_until(gone.bind(fx_h), ms / 1000.0 + 1.0)
	check(gone.call(fx_h), "fx node: a one-shot effect frees itself after %.0f ms" % ms)
	check(await _wait_until(gone.bind(under_h), 2.0), "fx node: a looping effect ends after its life time")
	await _wait_until(gone.bind(proj_h), 3.0)
	check(gone.call(proj_h), "fx node: the projectile ends at its target")
	# Decals.
	var cone := map.add_skill_decal({"shape": "cone", "size": 3, "color": "#ff7a1a", "style": "warn"}, player.position, Vector2.DOWN, 0.3)
	var zone := map.add_skill_decal({"shape": "circle", "size": 3, "color": "#9fe8ff", "style": "zone"}, player.position, Vector2.DOWN, 0.0)
	check(cone.get_parent() == map.decals and SkillDecal.texture_for("cone", "warn") != null and is_equal_approx(cone.color.r, 1.0), "decal node: tinted with the skill color, under the units")
	await create_timer(0.15).timeout
	check(cone.progress() > 0.3 and cone.progress() < 1.0, "decal node: a warning fills while the cast runs (%.2f)" % cone.progress())
	await create_timer(0.3).timeout
	check(not is_instance_valid(cone) or cone.is_queued_for_deletion(), "decal node: a warning ends with the cast")
	check(is_instance_valid(zone) and not zone.is_queued_for_deletion(), "decal node: a zone stays until removed")
	zone.queue_free()


func _test_hud_skills() -> void:
	_delete_save()
	await _new_map(GRASSLAND)
	var hud := map.hud
	check(hud.hotbar[0].item == "red_potion" and hud.hotbar[1].item == "blue_potion" and hud.hotbar[2].is_empty() and hud.hotbar[3].is_empty(), "hud: a new game starts with potions only, no unlearned skill on the bar")
	check(hud.hotbar.size() == 9 and hud.hotbar[8].is_empty(), "hud: nine hotbar slots, the last empty")
	player.skill_levels["fl_field_dressing"] = 1
	check(hud.pin_skill("fl_field_dressing") == 2 and hud.hotbar[2].skill == "fl_field_dressing", "hud: pin puts a skill in the first free slot")
	check(hud._skill_rows.has("fl_basic_training") and not hud._skill_rows.has(PS), "hud: a Fledgling's skill window lists only Fledgling skills")
	player.job = "vanguard"
	await process_frame
	await process_frame
	check(hud._skill_rows.has(PS) and hud._skill_rows.has("fl_basic_training") and not hud._skill_rows.has("ar_cinder_lance"), "hud: after a job change it lists the whole job line")
	player.hp = 5
	hud.hotbar_use(2)
	check(player.hp > 5, "hud: key 5 casts the pinned skill")
	hud.hotbar[5] = {"skill": "ar_cinder_lance"}
	check(hud._slot_text(5).contains("belum belajar") and hud._slot_text(8) == "F9", "hud: unlearned and empty slots read right")
	hud.hotbar[5] = {}


func _test_save_job_and_migration() -> void:
	_delete_save()
	await _new_map()
	player.job = "templar"
	player.equip_weapon("sword_1h")
	player.set_gear("shield", true)
	player.skill_levels["tp_rampart_slam"] = 2
	check(SaveGame.write(player), "save: writes job, weapon and gear")
	await _new_map()
	check(player.job == "templar" and player.weapon_type == "sword_1h" and player.has_gear("shield") and player.skill_level("tp_rampart_slam") == 2, "save: job, weapon, gear and skills round-trip")
	check(player._sheets["idle"].resource_path.ends_with("/templar/templar_m_idle.png"), "save: the saved job's sprite sheets load")
	# A save from before jobs: old skill ids give their points back, other-job skills too.
	var f := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "level": 5, "skill_points": 2,
		"skills": {"vg_power_strike": 3, "vg_ember_strike": 2, "fl_basic_training": 4, "vg_ironfall_strike": 1}}))
	f.close()
	await _new_map()
	check(player.job == "fledgling" and player.weapon_type == "dagger" and player.gear.is_empty(), "migrate: an old save is a Fledgling with a dagger and no gear")
	check(player.skill_levels == {"fl_basic_training": 4}, "migrate: only skills of the Fledgling line stay (%s)" % [player.skill_levels])
	check(player.skill_points == 2 + 3 + 2 + 1, "migrate: the points of the dropped skills come back (%d)" % player.skill_points)
	f = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "job": "nonsense", "weapon": "laser", "gear": ["shield", "jetpack"]}))
	f.close()
	await _new_map()
	check(player.job == "fledgling" and player.weapon_type == "dagger" and player.has_gear("shield") and not player.has_gear("jetpack"), "migrate: unknown job, weapon and gear fall back or drop")
	_delete_save()


const QUEST := "bulbit_leaves"


func _liora() -> Npc:
	for u in map.units.get_children():
		if u is Npc and (u as Npc).id == "liora":
			return u
	return null


func _find_button(node: Node, text: String) -> Button:
	for c in node.get_children():
		if c is Button and (c as Button).text == text:
			return c
		var deeper := _find_button(c, text)
		if deeper != null:
			return deeper
	return null


func _wait_until(cond: Callable, sec: float) -> bool:
	var t := 0.0
	while t < sec:
		if cond.call():
			return true
		await create_timer(0.05).timeout
		t += 0.05
	return cond.call()


## Liora stands near the gate on her own blocked tile, drawn with the asset set's sprite.
func _test_liora_placement() -> void:
	_delete_save()
	await _new_map(GRASSLAND)
	var g := map as GrasslandMap
	var npc := _liora()
	check(npc != null and npc.cell == NpcDB.get_npc("liora").cell, "liora: stands on her tile from npcs.json")
	check(NpcDB.ids_on(SCENE).is_empty(), "liora: only on the grassland map")
	check(not g.is_walkable(npc.cell), "liora: her tile is blocked")
	check(npc.cell != GrasslandMap.START and g.ground.get(npc.cell, "grass") != "dirt", "liora: off the start tile and off the dirt road")
	check(_tiles(npc.cell, GrasslandMap.START) <= 5, "liora: near the town gate (%d tiles)" % _tiles(npc.cell, GrasslandMap.START))
	var sprite := npc.get_child(0) as Sprite2D
	check(sprite != null and sprite.texture != null, "liora: sprite loaded from assets/sprites/npc/liora.svg")
	var h := sprite.texture.get_height() * sprite.scale.y
	check(absf(h - 96.0) < 1.0, "liora: drawn 96 px tall like the Fledgling (%.1f)" % h)
	check(map.npc_at(npc.position + npc.pick_offset()) == npc, "liora: a click on her body picks her")
	check(map.npc_at(map.cell_to_world(GrasslandMap.START)) == null, "liora: a click at the gate does not pick her")
	check(ItemDB.get_item("bulbit_leaf").icon != null and ItemDB.get_item("red_tonic").icon != null, "liora: quest item and shop tonic show their icons")


## HUD window that would catch a mouse click at this screen point, or null.
func _hud_blocker(screen_pos: Vector2) -> Control:
	for c: Control in map.hud.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and c.mouse_filter != Control.MOUSE_FILTER_IGNORE and c.get_global_rect().has_point(screen_pos):
			return c
	return null


## Clicks a point of the map like the player would. The HUD sees clicks first, so a click on
## a spot a HUD window covers never reaches the map: that case is reported as blocked.
## (Headless runs do not deliver pushed mouse events, so the map gets the event directly.)
func _click_map(world: Vector2) -> String:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = map.get_global_transform_with_canvas() * world
	var blocker := _hud_blocker(ev.position)
	if blocker != null:
		return "blocked by %s" % blocker.get_path()
	map._unhandled_input(ev)
	return "ok"


## A click on Liora walks the player next to her and opens her dialog; Esc and walking away close it.
## The window is the game's own size, so a HUD window covering her would fail this.
func _test_liora_talk() -> void:
	root.size = Vector2i(1152, 648)
	await process_frame
	await process_frame
	var npc := _liora()
	var d := map.hud.npc_dialog()
	for spot in [["head", Vector2(0, -88)], ["body", npc.pick_offset()], ["feet", Vector2(0, -2)], ["tile", Vector2(0, 8)]]:
		player.teleport_to(GrasslandMap.START)
		map.get_viewport().get_camera_2d().reset_smoothing()  # Where the camera settles in play.
		await process_frame
		var result := _click_map(npc.position + spot[1])
		check(result == "ok" and player.talk_target == npc, "liora: a click on her %s from the gate reaches her (%s)" % [spot[0], result])
	var opened: bool = await _wait_until(func() -> bool: return d.is_open(), 5.0)
	check(opened and d.npc == npc, "liora: the dialog opens when the player arrives")
	check(_tiles(player.cell, npc.cell) <= 1 and not player.is_moving(), "liora: the player stops next to her")
	var screen := Rect2(Vector2.ZERO, d.get_viewport_rect().size)
	check(screen.encloses(d.get_global_rect()) and d.size.y > 100.0, "liora: the dialog sits fully on screen (%s)" % d.get_global_rect())
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	map._unhandled_input(esc)
	await process_frame
	await process_frame
	check(not d.is_open(), "liora: Esc closes the dialog")
	map.hud.open_npc(npc)
	check(d.is_open(), "liora: the dialog stays open while the player is next to her")
	player.teleport_to(npc.cell + Vector2i(5, 2))
	# process_frame fires before nodes process, so give the dialog one full frame.
	await process_frame
	await process_frame
	check(not d.is_open(), "liora: walking away closes the dialog")
	player.talk_to(npc)
	player.move_to(GrasslandMap.START + Vector2i(0, 1))
	check(player.talk_target == null, "liora: a ground click cancels the walk to her")
	player.teleport_to(GrasslandMap.START)


## Accept, collect and hand in the Bulbit leaf quest.
func _test_liora_quest() -> void:
	var q: Dictionary = _liora().quest
	check(q.id == QUEST and q.need.bulbit_leaf == 5, "quest: Liora asks for 5 Daun Bulbit")
	check(not player.turn_in_quest(q), "quest: cannot hand in before accepting")
	check(player.accept_quest(q) and player.quest_state(QUEST) == Player.QUEST_ACCEPTED, "quest: accepted")
	check(not player.accept_quest(q), "quest: cannot accept twice")
	player.inventory.add("bulbit_leaf", 4)
	var k0 := player.keping
	check(not player.turn_in_quest(q) and player.inventory.count("bulbit_leaf") == 4 and player.keping == k0, "quest: 4 leaves are not enough and nothing is taken")
	player.inventory.add("bulbit_leaf", 2)
	var exp0 := player.exp_points
	var lv0 := player.level
	var tonic0 := player.inventory.count("red_tonic")
	check(player.turn_in_quest(q), "quest: handed in with 6 leaves")
	check(player.inventory.count("bulbit_leaf") == 1 and player.inventory.count("red_tonic") == tonic0 + 2, "quest: takes exactly 5 leaves, gives 2 Tonik Merah")
	check(player.keping == k0 + 120 and (player.exp_points > exp0 or player.level > lv0), "quest: pays 120 Keping and EXP")
	check(player.quest_state(QUEST) == Player.QUEST_DONE and not player.turn_in_quest(q) and not player.accept_quest(q), "quest: done for good")
	# A full bag must not swallow the leaves when the reward has no room.
	player.quests.erase(QUEST)
	player.accept_quest(q)
	var real := player.inventory
	var full := Inventory.new()
	full.items["bulbit_leaf"] = 6
	for i in Inventory.MAX_SLOTS - 1:
		full.items["filler_%d" % i] = 1
	player.inventory = full
	var k1 := player.keping
	check(not player.turn_in_quest(q) and full.count("bulbit_leaf") == 6 and player.keping == k1 and player.quest_state(QUEST) == Player.QUEST_ACCEPTED, "quest: full bag keeps the leaves and the quest open")
	player.inventory = real
	player.quests.erase(QUEST)


func _all_text(node: Node) -> String:
	var out := ""
	for c in node.get_children():
		if c is Label:
			out += (c as Label).text + "\n"
		elif c is Button:
			out += (c as Button).text + "\n"
		out += _all_text(c)
	return out


## The quest says what to bring, how many, where it drops, and shows progress in the dialog, the tracker and the log.
func _test_liora_quest_clarity() -> void:
	player.quests.erase(QUEST)
	if player.inventory.count("bulbit_leaf") > 0:
		player.inventory.remove("bulbit_leaf", player.inventory.count("bulbit_leaf"))
	var npc := _liora()
	var q: Dictionary = npc.quest
	check(q.from == (["bulbit"] as Array[String]) and MonsterDB.get_monster("bulbit").drops[0][0] == "bulbit_leaf", "quest clarity: the leaf comes from Bulbit and Bulbit really drops it")
	check(NpcDB.source_text(q) == "Dari Bulbit (jatuh 50%)", "quest clarity: source text names the monster and the chance (%s)" % NpcDB.source_text(q))
	check(npc.lines.hint.contains("Bulbit") and npc.lines.hint.contains("5") and not npc.lines.offer.contains("Serahkan"), "quest clarity: the hint line names Bulbit and the amount")
	check(not npc.lines.offer.contains("Bawakan") and not npc.lines.greet.contains("Selamat datang di padang rumput"), "quest clarity: the stiff wording is gone")
	check(FileAccess.get_file_as_string(GRASSLAND).contains('["bulbit", '), "quest clarity: the grassland scene spawns Bulbits")
	var d := map.hud.npc_dialog()
	player.teleport_to(npc.cell + Vector2i(1, 0))
	map.hud.open_npc(npc)
	var text := _all_text(d)
	check(text.contains("Kumpulkan Daun Bulbit 0/5") and text.contains("Dari Bulbit (jatuh 50%)") and text.contains(npc.lines.hint), "quest clarity: the offer shows item, amount, source and hint")
	check(not map.hud._quest_win.visible, "quest clarity: no tracker before accepting")
	_find_button(d, "Terima quest: Daun untuk Ramuan").pressed.emit()
	player.inventory.add("bulbit_leaf", 2)
	await process_frame
	await process_frame
	text = _all_text(d)
	check(text.contains("Daun Bulbit 2/5") and text.contains("Dari Bulbit"), "quest clarity: the dialog shows progress 2/5 and the source")
	check(map.hud._quest_win.visible and map.hud._quest_win.plain_text.contains("Daun Bulbit 2/5") and map.hud._quest_win.plain_text.contains("Dari Bulbit"), "quest clarity: the HUD tracker shows 2/5 and the source")
	var log := []
	var grab := func(t: String) -> void: log.append(t)
	player.message.connect(grab)
	var leaf := map.drop_item("bulbit_leaf", player.cell + Vector2i(0, 1))
	player._take(leaf)
	player.message.disconnect(grab)
	check(log.any(func(t: String) -> bool: return t.contains("Daun Bulbit 3/5")), "quest clarity: picking up a leaf logs the new count (%s)" % [log])
	player.inventory.add("bulbit_leaf", 2)
	await process_frame
	await process_frame
	check(map.hud._quest_win.plain_text.contains("Lengkap") and _all_text(d).contains("Serahkan Daun untuk Ramuan"), "quest clarity: a full count says to hand in")
	_find_button(d, "Serahkan Daun untuk Ramuan").pressed.emit()
	await process_frame
	await process_frame
	check(not map.hud._quest_win.visible and _all_text(d).contains(npc.lines.done), "quest clarity: the tracker clears once handed in")
	map.hud.close_npc()
	player.quests.erase(QUEST)


## Buying and selling at Liora's shop, including the no-money and full-bag cases.
func _test_liora_shop() -> void:
	var npc := _liora()
	check(npc.shop.size() >= 3 and npc.shop[0].item == "red_tonic" and npc.shop[0].price == 40, "shop: Liora sells Tonik Merah for 40")
	var c0 := player.inventory.count("red_tonic")
	player.keping = 39
	check(not player.buy_item("red_tonic", 40) and player.keping == 39 and player.inventory.count("red_tonic") == c0, "shop: 39 Keping cannot buy a 40 tonic")
	player.keping = 100
	check(player.buy_item("red_tonic", 40) and player.keping == 60 and player.inventory.count("red_tonic") == c0 + 1, "shop: buying takes 40 Keping and adds 1 tonic")
	var real := player.inventory
	var full := Inventory.new()
	for i in Inventory.MAX_SLOTS:
		full.items["filler_%d" % i] = 1
	player.inventory = full
	check(not player.buy_item("red_tonic", 40) and player.keping == 60 and not full.items.has("red_tonic"), "shop: a full bag buys nothing and charges nothing")
	player.inventory = real
	player.inventory.add("jelloo_gel", 2)
	check(player.sell_item("jelloo_gel") and player.keping == 64 and player.inventory.count("jelloo_gel") == 1, "shop: selling 1 Lendir Jelloo pays 4")
	player.inventory.add("bulbit_leaf", 1)
	var leaves := player.inventory.count("bulbit_leaf")
	check(not player.sell_item("bulbit_leaf") and player.inventory.count("bulbit_leaf") == leaves, "shop: the quest leaf cannot be sold")
	check(not player.sell_item("red_tonic") and not player.sell_item("hopkin_horn") and player.keping == 64, "shop: potions and missing items cannot be sold")
	# The same through the dialog buttons.
	var d := map.hud.npc_dialog()
	player.teleport_to(npc.cell + Vector2i(1, 0))
	map.hud.open_npc(npc)
	_find_button(d, "Toko").pressed.emit()
	var buy := _find_button(d, "Beli")
	check(buy != null and d.shop_open(), "shop dialog: lists items to buy")
	d.cart_add("red_tonic")
	await process_frame
	await process_frame
	check(Rect2(Vector2.ZERO, d.get_viewport_rect().size).encloses(d._shop_win.get_global_rect()) and Rect2(Vector2.ZERO, d.get_viewport_rect().size).encloses(d._win.get_global_rect()), "shop dialog: the dialog and the shop sit fully on screen (%s, %s)" % [d._win.get_global_rect(), d._shop_win.get_global_rect()])
	var c1 := player.inventory.count("red_tonic")
	buy.pressed.emit()
	check(player.keping == 24 and player.inventory.count("red_tonic") == c1 + 1, "shop dialog: the Beli button buys the first item")
	check(d._shop_win.get_index() > d._win.get_index(), "shop dialog: buying keeps the shop in front of the NPC dialog")
	d.set_shop_tab("sell")
	var sellable := ""
	for id: String in player.inventory.items:
		if sellable == "" and ItemDB.get_item(id).sell > 0:
			sellable = id
	check(sellable != "" and d.cart_add(sellable), "shop dialog: lists sellable items")
	var sell := _find_button(d, "Jual")
	check(sell != null, "shop dialog: the Jual button shows on the sell tab")
	sell.pressed.emit()
	check(player.keping > 24, "shop dialog: the Jual button sells")
	check(_find_button(d, "Terima quest: Daun untuk Ramuan") != null, "quest dialog: offers the quest")
	_find_button(d, "Terima quest: Daun untuk Ramuan").pressed.emit()
	check(player.quest_state(QUEST) == Player.QUEST_ACCEPTED, "quest dialog: the button accepts the quest")
	map.hud.close_npc()


## Keping and quest state survive a save; old saves without them still load.
func _test_keping_quest_save() -> void:
	player.keping = 345
	player.quests[QUEST] = Player.QUEST_DONE
	map.save_game()
	await _new_map(GRASSLAND)
	check(player.keping == 345 and player.quest_state(QUEST) == Player.QUEST_DONE, "save: keping and quest state round-trip")
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.path))
	d.erase("keping")
	d.erase("quests")
	var lv: int = int(d.level)
	var f := FileAccess.open(SaveGame.path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	await _new_map(GRASSLAND)
	check(player.level == lv and player.keping == 0 and player.quests.is_empty(), "save: an old save without keping/quests loads with none")
	d.keping = -50
	d.quests = {"no_such_quest": "done", QUEST: "weird"}
	f = FileAccess.open(SaveGame.path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	await _new_map(GRASSLAND)
	check(player.keping == 0 and player.quests.is_empty(), "save: negative keping and unknown quests are dropped")
	_delete_save()
