extends SceneTree
## Real network + real Valcrest scene (needs a running server):
## godot --headless --path . -s res://tests/two_players_shot.gd -- --server=127.0.0.1:8080
## Player A stands in the real WorldMap with OnlineWorld; B walks through the server; A must see B as a RemotePlayer.

var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _join(user: String, name_: String) -> Array:
	var c := OnlineClient.new(OnlineClient.resolve_url())
	await c.register(user, "password123")
	var r := await c.login(user, "password123")
	await c.enter_server(r.session_token, "fajar")
	var ch := await c.create_character("fajar", 0, name_, "f", "bob", "kayu")
	return [c, ch.character]


func _wait(secs: float) -> void:
	await create_timer(secs).timeout


func _run() -> void:
	var stamp := str(Time.get_ticks_msec() % 100000)
	var b: Array = await _join("wb%s" % stamp, "Wyn%s" % stamp)
	var a: Array = await _join("wa%s" % stamp, "Ana%s" % stamp)
	var ca: OnlineClient = a[0]
	var cb: OnlineClient = b[0]
	SaveGame.path = "user://test_online_smoke.json"
	var wb := await cb.enter_world("fajar", b[1].char_id)
	var wa := await ca.enter_world("fajar", a[1].char_id)
	CharacterSession.net = ca
	CharacterSession.begin_world(a[1])
	var map: MovementMap = load("res://scenes/world/valcrest.tscn").instantiate()
	map.get_node("MonsterSpawner").free()
	root.add_child(map)
	await _wait(0.5)
	var ow: OnlineWorld = map.get_node_or_null("OnlineWorld")
	cb.send_move(int(cb.world.x) + 3, int(cb.world.y) - 2, 1)
	var goal := map.player.cell + Vector2i(2, 1)
	if map.is_walkable(goal):
		map.player.walk_to(goal)
	await _wait(5.0)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("C:/Users/muham/AppData/Local/Temp/claude/s/117829219117/scratchpad/two_players.png")
	print("remotes: %d, saved %s" % [ow.remotes.size(), img.get_size()])
	cb.shutdown()
	ca.shutdown()
	await _wait(0.3)
	quit(0)
