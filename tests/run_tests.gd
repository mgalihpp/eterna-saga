extends SceneTree
## Headless behavior checks for the preview. Run from the project folder:
## godot --headless --path . -s res://tests/run_tests.gd
## Exit code = number of failed checks.

const SCENE := "res://scenes/test/movement_test.tscn"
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
	await _test_save_roundtrip()
	await _test_save_rejects_bad_data()
	_delete_save()
	print("%s: %d failed" % ["FAIL" if _fails > 0 else "OK", _fails])
	quit(_fails)


## Fresh map, the way the game boots it (including loading the save, if any).
func _new_map() -> void:
	if map != null:
		map.free()
	map = load(SCENE).instantiate()
	# Random spawns would make the checks flaky; tests place their own monsters.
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
	check(typeof(hog.hp) == TYPE_INT and hog.atk == [11, 15] and hog.drops[0] == ["snarlhog_tusk", 50.0], "monsters.json: ints and drops parsed")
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
	var m := Monster.new()
	m.setup(MonsterDB.get_monster(id))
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
