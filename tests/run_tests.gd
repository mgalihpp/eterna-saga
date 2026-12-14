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
	root.add_child(map)
	await process_frame
	await process_frame
	player = map.player
	_test_job_and_skills()
	await _test_death_penalty()
	print("%s: %d failed" % ["FAIL" if _fails > 0 else "OK", _fails])
	quit(_fails)


func check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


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
