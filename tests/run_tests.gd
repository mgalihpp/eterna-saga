extends SceneTree
## Headless behavior checks for the preview. Run from the project folder:
## godot --headless --path . -s res://tests/run_tests.gd
## Exit code = number of failed checks.

const SCENE := "res://scenes/test/movement_test.tscn"
const PS := "vg_power_strike"

var _fails := 0
var map: MovementMap
var player: Player


func _initialize() -> void:
	_run()


func _run() -> void:
	map = load(SCENE).instantiate()
	# Random spawns would make the checks flaky; tests place their own monsters.
	map.get_node("MonsterSpawner").free()
	root.add_child(map)
	await process_frame
	await process_frame
	player = map.player
	_test_data_files()
	_test_job_and_skills()
	await _test_death_penalty()
	await _test_aggressive_chase()
	await _test_leash()
	print("%s: %d failed" % ["FAIL" if _fails > 0 else "OK", _fails])
	quit(_fails)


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
