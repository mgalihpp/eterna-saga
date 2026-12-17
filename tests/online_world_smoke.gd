extends SceneTree
## Real network + real Valcrest scene (needs a running server):
## godot --headless --path . -s res://tests/online_world_smoke.gd -- --server=127.0.0.1:8080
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
	_check(ow != null, "OnlineWorld attached to the Valcrest scene")
	if ow == null:
		quit(1)
		return
	_check(map.player.cell == Vector2i(int(ca.world.x), int(ca.world.y)), "player placed on the server's tile %s" % map.player.cell)
	_check(ow.remotes.size() == 1, "A sees one other player (%d)" % ow.remotes.size())
	if ow.remotes.size() == 1:
		var rp: RemotePlayer = ow.remotes.values()[0]
		_check(rp.display_name.begins_with("Wyn") and rp.gender == "f" and rp.hair_style == "bob" and rp.hair_color == "kayu", "B shows name %s, gender %s, hair %s/%s, job %s" % [rp.display_name, rp.gender, rp.hair_style, rp.hair_color, rp.job])
		var from := rp.cell
		cb.send_move(int(cb.world.x) + 4, int(cb.world.y), 1)
		await _wait(1.2)
		_check(rp.cell != from, "B's picture walked from %s to %s" % [from, rp.cell])
		await _wait(1.5)
		print("B picture at %s" % rp.cell)
	# A walks: the server must follow.
	var start := map.player.cell
	var goal := start
	for d: Vector2i in [Vector2i(0, 3), Vector2i(3, 0), Vector2i(-3, 0), Vector2i(0, -3), Vector2i(2, 2)]:
		if map.is_walkable(start + d) and not map.find_path(start, start + d).is_empty():
			goal = start + d
			break
	var ok := map.player.walk_to(goal)
	await _wait(2.5)
	_check(ok and map.player.cell == goal, "A walked %s -> %s" % [start, map.player.cell])
	cb.shutdown()
	ca.shutdown()
	await _wait(0.3)
	DirAccess.remove_absolute("user://test_online_smoke.json")
	print("%s: %d failed" % ["OK" if _fails == 0 else "FAIL", _fails])
	quit(_fails)
