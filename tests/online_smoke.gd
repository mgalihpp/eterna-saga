extends SceneTree
## Real network check (needs a running server): godot --headless --path . -s res://tests/online_smoke.gd -- --server=127.0.0.1:8080
## Two OnlineClients register, create characters, walk on Valcrest and see each other; then one logs out and back in.

var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _next_push(c: OnlineClient, want: String, secs := 4.0) -> Dictionary:
	var t := 0.0
	while t < secs:
		for i in range(c.backlog.size()):
			if c.backlog[i][0] == want:
				var b: Dictionary = c.backlog[i][1]
				c.backlog.remove_at(i)
				return b
		await create_timer(0.05).timeout
		t += 0.05
	return {}


func _join(user: String, name_: String) -> Array:
	var c := OnlineClient.new(OnlineClient.resolve_url())
	var r := await c.register(user, "password123")
	_check(r.ok, "%s registers" % user)
	r = await c.login(user, "password123")
	_check(r.ok, "%s logs in" % user)
	var e := await c.enter_server(r.session_token, "fajar")
	_check(e.ok, "%s enters realm" % user)
	var ch := await c.create_character("fajar", 0, name_, "m", "mangkok", "arang")
	_check(ch.ok, "%s creates %s: %s" % [user, name_, ch.error])
	return [c, ch]


func _run() -> void:
	var stamp := str(Time.get_ticks_msec() % 100000)
	var a: Array = await _join("sa%s" % stamp, "Aria%s" % stamp)
	var b: Array = await _join("sb%s" % stamp, "Bron%s" % stamp)
	var ca: OnlineClient = a[0]
	var cb: OnlineClient = b[0]
	var wa := await ca.enter_world("fajar", a[1].character.char_id)
	_check(wa.ok, "A enters world")
	var wb := await cb.enter_world("fajar", b[1].character.char_id)
	_check(wb.ok, "B enters world: %s" % wb.get("error", ""))
	print("A at %s, world %s" % [wa.get("map_id"), ca.world])
	var seen := await _next_push(ca, "entity_appear")
	_check(not seen.is_empty(), "A is told B appeared: %s" % str(seen).left(200))
	if not seen.is_empty():
		var ent: Dictionary = seen.get("entity", seen)
		_check(str(ent.get("name", "")).begins_with("Bron"), "name of B visible")
		_check(str(ent.get("job_id", "")) != "", "job of B visible (%s)" % ent.get("job_id", ""))
		_check(str(ent.get("hair_style", "")) != "" and str(ent.get("hair_color", "")) != "", "hair of B visible")
	var bx := int(cb.world.x)
	var by := int(cb.world.y)
	cb.send_move(bx + 3, by, 1)
	var mv := await _next_push(ca, "entity_move")
	_check(not mv.is_empty(), "A sees B walk: %s" % str(mv).left(160))
	var stop := await _next_push(ca, "entity_stop", 6.0)
	_check(not stop.is_empty(), "A sees B stop")
	var wall := cb.world
	cb.send_move(0, 0, 2)
	var rej := await _next_push(cb, "move_reject")
	_check(not rej.is_empty(), "walking into a wall is refused")
	var end_x := int(stop.get("x", -1))
	var end_y := int(stop.get("y", -1))
	print("B stopped at %d,%d" % [end_x, end_y])
	cb.shutdown()
	var gone := await _next_push(ca, "entity_vanish")
	_check(not gone.is_empty(), "A is told B left")
	var cb2 := OnlineClient.new(OnlineClient.resolve_url())
	var r2 := await cb2.login("sb%s" % stamp, "password123")
	var e2 := await cb2.enter_server(r2.session_token, "fajar")
	var w2 := await cb2.enter_world("fajar", b[1].character.char_id)
	_check(w2.ok, "B logs in again")
	_check(int(cb2.world.x) == end_x and int(cb2.world.y) == end_y, "B returns to %d,%d (got %s,%s)" % [end_x, end_y, cb2.world.x, cb2.world.y])
	ca.shutdown()
	cb2.shutdown()
	print("%s: %d failed" % ["OK" if _fails == 0 else "FAIL", _fails])
	quit(_fails)
