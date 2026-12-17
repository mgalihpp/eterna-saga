extends RefCounted
## The online layer: the Godot protobuf codec against bytes the Go server produced (tests/fixtures/wire_golden.json),
## the save conversion, and the world sync of remote players. Needs no server. tests/online_tests.gd talks to a real one.

var r: Object


func run(runner: Object) -> void:
	r = runner
	_test_schema()
	_test_golden()
	_test_roundtrip()
	_test_save_conversion()
	_test_client_entry()
	_test_url()


func check(ok: bool, what: String) -> void:
	r.check(ok, "net: " + what)


func _test_schema() -> void:
	var c := ProtoCodec.shared()
	check(c.messages.has("Packet") and c.messages.has("EnterWorldRes") and c.messages.has("Progress"), "the shared .proto parses (%d messages)" % c.messages.size())
	check(c.messages.Packet.oneofs.body.has("move_request") and c.messages.Packet.oneofs.body.has("login_req"), "Packet has its oneof members")
	check(c.messages.Packet.fields.entity_move.num == 44, "field numbers come from the file")
	var n := 0
	for name: String in c.messages:
		for f: Dictionary in c.messages[name].fields.values():
			if not f.type in ProtoCodec.SCALARS and not c.messages.has(f.type):
				n += 1
	check(n == 0, "every message type a field names exists")


func _golden() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/wire_golden.json"))


func _hex(h: String) -> PackedByteArray:
	return h.hex_decode()


func _test_golden() -> void:
	var c := ProtoCodec.shared()
	var g := _golden()
	check(g.size() >= 5, "the golden file has %d packets" % g.size())
	var lg := c.decode("Packet", _hex(g.login_req))
	check(int(lg.id) == 7 and lg.login_req.username == "galih_01" and lg.login_req.password == "rahasia123", "Go's LoginReq decodes")
	var ew := c.decode("Packet", _hex(g.enter_world_res))
	var b: Dictionary = ew.enter_world_res
	check(int(ew.id) == 9 and int(b.character.char_id) == 123456789012 and b.character.name == "Galih Satu" and b.character.hair_color == "kayu", "EnterWorldRes: character, with a 64-bit id")
	check(int(b.progress.int) == -5 and int(b.progress.zel) == 1 << 40 and b.progress.extra_json == '{"nama":"Zoë"}', "Progress: a negative int32, a big int64, UTF-8 text")
	check(b.progress.skills.size() == 2 and b.progress.skills[0].id == "fl_basic_training" and int(b.progress.skills[0].amount) == 2, "repeated messages decode")
	check(b.progress.items.size() == 2 and b.progress.items[1].equipped_slot == "tangan_kanan", "worn item decodes")
	check(int(b.entity_id) == 42 and int(b.tick_hz) == 20 and b.nearby.size() == 1 and b.nearby[0].path[0].x == 41, "nearby entity with its path")
	var mv = c.decode("Packet", _hex(g.entity_move)).entity_move
	check(int(mv.id) == 77 and mv.path.size() == 2 and int(mv.path[1].y) == 41 and int(mv.server_ms) == 4000000000, "EntityMove: path and a uint32 over 2^31")
	var lv := c.decode("Packet", _hex(g.leave_world_req))
	check(int(lv.id) == 3 and lv.has("leave_world_req") and lv.leave_world_req.is_empty(), "an empty message in the oneof is still there")
	var rj = c.decode("Packet", _hex(g.move_reject)).move_reject
	check(rj.reason == "blocked" and int(rj.x) == -1 and int(rj.y) == 4, "MoveReject: a negative int32 on the wire")
	check(int(c.decode("Packet", _hex(g.ping)).ping.client_ms) == 123456, "Ping")
	# What this client writes is byte for byte what Go wrote.
	var same := 0
	for name: String in g:
		var back := c.encode("Packet", c.decode("Packet", _hex(g[name])))
		if back.hex_encode() == g[name]:
			same += 1
		else:
			print("   golden mismatch %s\n   go  %s\n   gd  %s" % [name, g[name], back.hex_encode()])
	check(same == g.size(), "decode then encode gives Go's exact bytes for all %d packets (%d did)" % [g.size(), same])


func _test_roundtrip() -> void:
	var c := ProtoCodec.shared()
	var p := {"id": 5, "create_char_req": {"server_id": "embun", "slot": 3, "name": "Péngguna Satu", "gender": "f", "hair_style": "bob", "hair_color": "madu"}}
	var back := c.decode("Packet", c.encode("Packet", p))
	check(back.create_char_req.name == "Péngguna Satu" and int(back.create_char_req.slot) == 3 and int(back.id) == 5, "a request survives encode and decode")
	var neg = c.decode("Packet", c.encode("Packet", {"move_reject": {"seq": 1, "reason": "x", "x": -7, "y": -2147483648}})).move_reject
	check(int(neg.x) == -7 and int(neg.y) == -2147483648, "negative int32 round trip, down to the minimum")
	check(c.decode("Packet", PackedByteArray([0x0a, 0x7f])).has("_error"), "a cut packet is an error, not a crash")
	check(c.decode("Packet", PackedByteArray([0xf8, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x01])).has("_error"), "an over-long varint is an error")
	var unknown := PackedByteArray([0xa0, 0x38, 0x05])  # field 900, varint 5: a field this client does not know
	check(not c.decode("Packet", unknown).has("_error"), "an unknown field is skipped")


func _test_save_conversion() -> void:
	var save := {"version": 1, "level": 7, "exp": 420, "job": "vanguard", "job_level": 3, "job_exp": 12, "max_hp": 150, "max_sp": 40, "hp": 80, "sp": 20,
		"stats": {"str": 5, "agi": 4, "vit": 3, "int": 2, "dex": 6, "luk": 1}, "stat_points": 9, "skill_points": 2, "keping": 1500,
		"skills": {"vg_blade_discipline": 3, "fl_basic_training": 0}, "inventory": {"red_potion": 12}, "equipment": {"tangan_kanan": "dagger"},
		"quests": {"q1": "done"}, "visited": ["res://scenes/world/valcrest.tscn"], "hotbar": [[{}]], "weapon": "dagger", "gear": ["arrows"],
		"respawn_map": "res://scenes/world/valcrest.tscn", "respawn": [32, 34], "map": "res://scenes/world/valcrest.tscn", "cell": [40, 40]}
	var p := OnlineSave.to_progress(save)
	check(p.base_level == 7 and p.job_id == "vanguard" and p.zel == 1500 and p.int == 2 and p.hp_max == 150, "save -> progress: numbers")
	check(p.skills.size() == 1 and p.skills[0].id == "vg_blade_discipline", "a skill at 0 is not stored")
	check(p.items.size() == 2 and p.save_map == "valcrest" and p.save_x == 32, "bag, worn gear and save point")
	check(not p.has("cell") and not str(p.extra_json).contains("cell"), "the position is never sent: the server owns it")
	var c := ProtoCodec.shared()
	var wire = c.decode("Packet", c.encode("Packet", {"save_req": {"progress": p}})).save_req.progress
	var ch := {"gender": "f", "hair_style": "bob", "hair_color": "madu", "map": "res://scenes/world/padang_embun.tscn", "x": 35, "y": 4}
	var back := OnlineSave.to_save(wire, ch)
	check(back.level == 7 and back.job == "vanguard" and back.keping == 1500 and back.stats.dex == 6 and back.skills.vg_blade_discipline == 3, "progress -> save through the wire")
	check(back.inventory.red_potion == 12 and back.equipment.tangan_kanan == "dagger" and back.quests.q1 == "done" and back.gear == ["arrows"], "bag, gear, and the extras come back")
	check(back.map == ch.map and back.cell == [35, 4] and back.hair_color == "madu", "the place and look come from the server's character")
	var fresh := OnlineSave.to_save({}, ch)
	check(fresh.get("fresh", false) and fresh.cell == [35, 4] and not fresh.has("level"), "a new character: only place and look, flagged fresh")


func _test_client_entry() -> void:
	var e := OnlineClient.entry({"slot": 1, "char_id": 123456789012, "name": "Galih Satu", "gender": "m", "hair_style": "jabrik", "hair_color": "kayu",
		"job_id": "fledgling", "base_level": 5, "job_level": 2, "hp": 100, "hp_max": 120, "sp": 20, "sp_max": 24, "map": "valcrest", "x": 36, "y": 36, "last_played": 100})
	check(e.char_id == "123456789012" and e.map == "res://scenes/world/valcrest.tscn" and e.job == "Fledgling" and e.map_name == "Valcrest", "a server character becomes a select-screen entry")
	check(OnlineClient.error_text("unreachable") != "" and not NetClient.error_text("unreachable").begins_with("Terjadi kesalahan"), "the unreachable error has Indonesian text")


func _test_url() -> void:
	var saved := OnlineClient.config_path
	OnlineClient.config_path = "user://test_net.cfg"
	DirAccess.remove_absolute("user://test_net.cfg")
	check(OnlineClient.resolve_url() == OnlineClient.DEFAULT_URL, "default server is local")
	var cfg := ConfigFile.new()
	cfg.set_value("server", "url", "game.example.com:9000")
	cfg.save("user://test_net.cfg")
	check(OnlineClient.resolve_url() == "ws://game.example.com:9000/ws", "a host:port in the config becomes a ws:// URL")
	var oc := OnlineClient.new("wss://eterna.example.com/ws")
	check(oc.host_text() == "eterna.example.com", "host_text")
	DirAccess.remove_absolute("user://test_net.cfg")
	OnlineClient.config_path = saved
