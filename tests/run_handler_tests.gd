extends SceneTree
## Runs only the skill handler and debug panel checks (tests/skill_handler_tests.gd), which the
## full suite (run_tests.gd) also runs. Run from the project folder:
## godot --headless --path . -s res://tests/run_handler_tests.gd
## Exit code = number of failed checks.

const SCENE := "res://scenes/test/movement_test.tscn"
const TEST_SAVE := "user://test_save_handlers.json"

var _fails := 0
var map: MovementMap
var player: Player


func _initialize() -> void:
	_run()


func _run() -> void:
	SaveGame.path = TEST_SAVE
	await _new_map()
	await load("res://tests/skill_handler_tests.gd").new().run(self)
	print("%s: %d failed" % ["FAIL" if _fails > 0 else "OK", _fails])
	quit(_fails)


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


func check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])
