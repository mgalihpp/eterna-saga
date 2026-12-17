extends RefCounted
## Pre-game flow: fake server rules, screens in order, creating/saving/loading a character, hair on the player.
## Runs on FakeNetClient without latency and files under user://test_pregame. `r` is the runner (run_tests.gd).

const DIR := "user://test_pregame/"

var r: Object
var _log: Array = []
var _saved: Dictionary = {}


func run(runner: Object) -> void:
	r = runner
	_redirect()
	_test_data()
	await _test_net()
	await _test_flow()
	await _test_create()
	await _test_delete()
	await _test_layout()
	await _test_portrait()
	_test_window()
	_restore()


func check(ok: bool, what: String) -> void:
	r.check(ok, "pregame: " + what)


func _redirect() -> void:
	_saved = {"a": FakeNetClient.accounts_path, "c": FakeNetClient.characters_path, "s": CharacterSession.saves_dir,
		"l": CharacterSession.last_path, "cfg": LoginScreen.account_cfg, "save": SaveGame.path}
	DirAccess.make_dir_recursive_absolute(DIR + "saves")
	_wipe()
	FakeNetClient.accounts_path = DIR + "accounts.json"
	FakeNetClient.characters_path = DIR + "characters.json"
	CharacterSession.saves_dir = DIR + "saves/"
	CharacterSession.last_path = DIR + "last.cfg"
	LoginScreen.account_cfg = DIR + "account.cfg"
	CharacterSession.clear()


func _restore() -> void:
	_wipe()
	FakeNetClient.accounts_path = _saved.a
	FakeNetClient.characters_path = _saved.c
	CharacterSession.saves_dir = _saved.s
	CharacterSession.last_path = _saved.l
	LoginScreen.account_cfg = _saved.cfg
	SaveGame.path = _saved.save
	CharacterSession.clear()


func _wipe() -> void:
	for f in ["accounts.json", "characters.json", "last.cfg", "account.cfg"]:
		DirAccess.remove_absolute(DIR + f)
	var d := DirAccess.open(DIR + "saves/")
	if d != null:
		for f in d.get_files():
			DirAccess.remove_absolute(DIR + "saves/" + f)


func _net() -> FakeNetClient:
	var n := FakeNetClient.new()
	n.latency = 0.0
	return n


func _pregame() -> Pregame:
	_log.clear()
	var pg: Pregame = load("res://scenes/pregame/pregame.tscn").instantiate()
	pg.net = _net()
	pg.navigate = func(path: String) -> void: _log.append(path)
	pg.quit_action = func() -> void: _log.append("quit")
	r.root.add_child(pg)
	await r.process_frame
	await r.process_frame
	return pg


func _free(pg: Pregame) -> void:
	pg.free()
	CharacterSession.clear()


func _to_charselect(pg: Pregame) -> CharacterSelectScreen:
	await pg.net.register("seren_embun", "rahasia123")
	var s := pg.screen as LoginScreen
	s.id_field.text = "seren_embun"
	s.pw_field.text = "rahasia123"
	await s.submit()
	await (pg.screen as ServerSelectScreen).enter_selected()
	return pg.screen as CharacterSelectScreen


func _test_data() -> void:
	check(CharacterLook.style_ids("m").size() == 4 and CharacterLook.style_ids("f").size() == 4, "4 hair styles per gender")
	check(CharacterLook.color_ids().size() == 9, "9 hair colours")
	check(CharacterLook.is_valid("f", "kuda", "sakura") and not CharacterLook.is_valid("m", "kuda", "sakura") and not CharacterLook.is_valid("f", "kuda", "neon"), "a style belongs to one gender, colours are a fixed list")
	var missing: Array[String] = []
	for g in CharacterLook.GENDERS:
		for st in CharacterLook.style_ids(g):
			for side in ["back", "front"]:
				for anim in ["idle", "walk", "atk", "die"]:
					if CharacterLook.ingame_sheet(g, st + "_" + side, anim) == null:
						missing.append("%s_%s_%s_%s" % [g, st, side, anim])
		for anim in ["idle", "walk", "atk", "die"]:
			if CharacterLook.ingame_sheet(g, "body", anim) == null:
				missing.append("%s_body_%s" % [g, anim])
	check(missing.is_empty(), "every in-game hair and body sheet loads (%s)" % str(missing.slice(0, 3)))
	var jmissing: Array[String] = []
	for jid: String in SkillDB.job_ids():
		for g in CharacterLook.GENDERS:
			for anim in ["idle", "walk", "atk", "die", "idle_pv"]:
				for part in ["body", "over"]:
					if not ResourceLoader.exists(CharacterLook.job_sheet_path(jid, g, anim, part)):
						jmissing.append("%s_%s_%s_%s" % [jid, g, anim, part])
				for st in CharacterLook.style_ids(g):
					for side in ["back", "front"]:
						if CharacterLook.hair_sheet(jid, g, st, side, anim) == null:
							jmissing.append("%s_%s_%s_%s_%s" % [jid, g, st, side, anim])
	check(jmissing.is_empty(), "every job has hair-free body, over and fitted hair sheets (%s)" % str(jmissing.slice(0, 3)))
	check(NetClient.name_problem("Seren") == "" and NetClient.name_problem("Se") != "" and NetClient.name_problem("Se!ren") != "", "name rules")
	check(NetClient.id_problem("seren_embun") == "" and NetClient.id_problem("ab") != "", "account id rules")
	check(NetClient.password_problem("rahasia123") == "" and NetClient.password_problem("pendek") != "", "password rules")


func _test_net() -> void:
	var n := _net()
	var res: Dictionary = await n.login("tidak_ada", "rahasia123")
	check(not res.ok and res.error == "bad_credentials", "login to an unknown account is refused")
	res = await n.register("seren_embun", "rahasia123")
	check(res.ok, "register works")
	check(not FileAccess.get_file_as_string(FakeNetClient.accounts_path).contains("rahasia123"), "the password is never stored as text")
	res = await n.register("seren_embun", "lainnya456")
	check(not res.ok and res.error == "taken_account", "a taken ID is refused")
	res = await n.login("seren_embun", "salah12345")
	check(not res.ok and res.error == "bad_credentials", "a wrong password is refused")
	res = await n.login("seren_embun", "rahasia123")
	check(res.ok and res.servers.size() == 4, "login gives 4 servers")
	var token: String = res.session_token
	res = await n.enter_server(token, "senja")
	check(not res.ok and res.error == "server_full", "a full server says so")
	res = await n.enter_server(token, "rembulan")
	check(not res.ok and res.error == "maintenance", "a server in maintenance says so")
	res = await n.enter_server(token, "embun")
	check(res.ok and res.characters.is_empty(), "a new account has no characters")
	res = await n.create_character("embun", 0, "Seren", "f", "kuda", "sakura")
	check(res.ok and res.character.hair_style == "kuda" and res.character.hair_color == "sakura" and res.character.gender == "f", "a character is created with its looks")
	var cid: String = str(res.character.char_id)
	res = await n.create_character("embun", 1, "seren", "m", "jabrik", "kayu")
	check(not res.ok and res.error == "taken_name", "names are unique per server, ignoring case")
	res = await n.create_character("embun", 0, "Bayu", "m", "jabrik", "kayu")
	check(not res.ok and res.error == "slot_used", "a used slot is refused")
	res = await n.create_character("embun", 1, "Bayu", "m", "kuda", "kayu")
	check(not res.ok, "a hair style of the other gender is refused")
	res = await n.create_character("embun", 1, "Bayu", "m", "jabrik", "neon")
	check(not res.ok, "an unknown hair colour is refused")
	var n2 := _net()
	res = await n2.login("seren_embun", "rahasia123")
	res = await n2.enter_server(res.session_token, "embun")
	check(res.characters.size() == 1 and res.characters[0].name == "Seren", "the character is still there after reconnecting")
	res = await n2.delete_character("embun", cid, "Sere")
	check(not res.ok and res.error == "name_mismatch", "deleting needs the exact name")
	res = await n2.delete_character("embun", cid, "Seren")
	check(res.ok, "deleting with the exact name works")


func _test_flow() -> void:
	_wipe()
	var pg := await _pregame()
	check(pg.screen is LoginScreen, "the flow opens on the login screen")
	var s := pg.screen as LoginScreen
	await pg.net.register("seren_embun", "rahasia123")
	s.id_field.text = "seren_embun"
	s.pw_field.text = "salah12345"
	await s.submit()
	check(pg.screen is LoginScreen, "a wrong password stays on login")
	s.pw_field.text = "rahasia123"
	await s.submit()
	check(pg.screen is ServerSelectScreen, "login goes on to the server screen")
	var sv := pg.screen as ServerSelectScreen
	sv.select(0)
	await sv.enter_selected()
	var cs := pg.screen as CharacterSelectScreen
	check(cs != null and cs.slots.size() == 5, "entering a server opens character select with 5 slots")
	cs.select(1)
	cs.create_here()
	var cr := pg.screen as CharacterCreateScreen
	check(cr != null, "an empty slot opens character creation")
	cr.set_color("sakura")
	cr.set_style("bob")
	cr.name_field.text = "Seren"
	cr._name_changed("Seren")
	await cr.check_name_now()
	await cr.submit()
	cs = pg.screen as CharacterSelectScreen
	check(cs != null, "after creating we are back at character select")
	var made: Dictionary = cs.current()
	check(made.name == "Seren" and made.gender == "f" and made.hair_style == "bob" and made.hair_color == "sakura", "the new character keeps gender, hair style and colour")
	_free(pg)
	# a restart: the character is in the list
	pg = await _pregame()
	s = pg.screen as LoginScreen
	s.id_field.text = "seren_embun"
	s.pw_field.text = "rahasia123"
	await s.submit()
	await (pg.screen as ServerSelectScreen).enter_selected()
	cs = pg.screen as CharacterSelectScreen
	var found := false
	for c in cs.characters:
		if c != null and c.name == "Seren" and c.hair_style == "bob":
			found = true
	check(found, "after a restart the saved character shows in character select")
	cs.select(1)
	cs.play()
	check(pg.screen is LoadingScreen, "Main opens the loading screen")
	for i in 90:
		await r.process_frame
		if not _log.is_empty():
			break
	check(_log == [TitleScreen.GAME_SCENE] and SaveGame.path == CharacterSession.save_path(str(made.char_id)), "loading enters the map with the character's own save file")
	_free(pg)
	SaveGame.path = _saved.save


func _test_create() -> void:
	_wipe()
	var pg := await _pregame()
	var cs := await _to_charselect(pg)
	cs.select(0)
	cs.create_here()
	var cr := pg.screen as CharacterCreateScreen
	cr.set_color("senja")
	cr.set_style("kuncirdua")
	cr.set_gender("m")
	check(cr.gender == "m" and cr.hair_style == "jabrik" and cr.hair_color == "senja", "switching gender keeps the colour and resets the style")
	var bad := 0
	for g in CharacterLook.GENDERS:
		cr.set_gender(g)
		for st in CharacterLook.style_ids(g):
			cr.set_style(st)
			for col in CharacterLook.color_ids():
				cr.set_color(col)
				var pv := cr.preview
				if not (pv.gender == g and pv.hair_style == st and pv.hair_color == col and pv.front.visible):
					bad += 1
	check(bad == 0, "all 8 styles in all 9 colours show on the preview")
	cr.dir = 0
	cr.turn(-1)
	check(cr.dir == 7 and cr.preview.dir == 7, "rotating left wraps round to the 8th facing")
	var c0: Array = []
	for d in cr.dir_dots:
		c0.append(d.position + d.size * 0.5)
	for i in 9:
		cr.turn(1)
	var same := true
	for i in cr.dir_dots.size():
		same = same and (cr.dir_dots[i].position + cr.dir_dots[i].size * 0.5).is_equal_approx(c0[i])
	check(same, "the direction dots keep their centres however often you turn")
	cr.name_field.text = "Se"
	cr._name_changed("Se")
	check(cr.create_button.disabled, "a short name keeps Buat Karakter off")
	cr.esc()
	check(pg.screen is CharacterSelectScreen, "Esc on creation goes back to character select")
	_free(pg)


func _test_delete() -> void:
	_wipe()
	var pg := await _pregame()
	var cs := await _to_charselect(pg)
	cs.select(0)
	cs.create_here()
	var cr := pg.screen as CharacterCreateScreen
	cr.name_field.text = "Hero One"
	cr._name_changed("x")
	await cr.check_name_now()
	await cr.submit()
	cs = pg.screen as CharacterSelectScreen
	cs.select(0)
	cs.ask_delete()
	var dd := pg.modal as DeleteDialog
	check(dd != null and dd.delete_button.disabled, "Hapus asks for the name and starts off")
	await cs._delete("Hero One", cs.current())
	cs = pg.screen as CharacterSelectScreen
	check(cs.slots[0].is_empty(), "the deleted character's slot is empty again")
	_free(pg)


func _test_layout() -> void:
	_wipe()
	var pg := await _pregame()
	var s := pg.screen as LoginScreen
	var before := _rects(s)
	s.submit()
	var after := _rects(s)
	var moved := ""
	for k: String in before:
		if after.has(k) and not (before[k] as Rect2).is_equal_approx(after[k]) and not k.contains("Banner"):
			moved = k
	check(moved == "", "login: an error state moves no field or button (%s)" % moved)
	var cs := await _to_charselect(pg)
	check(cs.slots.size() == 5, "character select has 5 slots")
	var stage := Rect2(pg.stage.global_position, PregameKit.DESIGN * pg.ui_scale).grow(40.0 * pg.ui_scale)
	var out := 0
	for k: String in _rects(cs):
		if not stage.encloses(_rects(cs)[k]):
			out += 1
	check(out == 0, "character select keeps every control inside the stage")
	_free(pg)


## The HUD portrait must show the hair, not the bald body.
func _test_portrait() -> void:
	SaveGame.path = r.TEST_SAVE
	r._delete_save()
	await r._new_map(r.GRASSLAND)
	var p: Player = r.player
	p.set_look("f", "kuda", "sakura")
	var tex := Minimap.player_portrait(p)
	var bald := Minimap.player_portrait(p)
	p.set_look("f", "kuda", "anggur")
	await r.process_frame
	await r.process_frame
	check(tex != null and p.portrait_texture() != p._sheets["idle"], "with a hair style the portrait is the body and hair composed, not the bare body sheet")
	check(Minimap.player_portrait(p) != bald, "changing the hair colour gives the portrait its own texture")
	p.job = "elementalist"
	p.set_look("m", "ikat", "perak")
	check(p.has_hair_layer() and p._hair_nodes.size() == 3 and p._hair_nodes[2].visible and p._hair_nodes[2].material == null, "a job other than Fledgling gets hair layers too, with the hat layer on top uncoloured")
	check(p._sheets["idle"].resource_path.ends_with("elementalist_m_idle_body.png"), "the job body without hair is drawn under the hair")
	# The chosen hair style and colour follow the character through every job, both genders.
	var kept := true
	var why := ""
	for g in ["m", "f"]:
		var style: String = CharacterLook.style_ids(g)[1]
		for jid in SkillDB.job_ids():
			p.job = jid
			p.set_look(g, style, "senja")
			p._load_sheets()
			var back: Sprite2D = p._hair_nodes[0]
			var ok: bool = p.has_hair_layer() and p.hair_style == style and p.hair_color == "senja" and back.visible and back.material != null and p._sheets["idle"].resource_path.ends_with("%s_%s_idle_body.png" % [jid, g]) and p.portrait_texture() != null
			if not ok:
				kept = false
				why = "%s %s" % [jid, g]
	check(kept, "hair style and colour stay on the character in all 19 jobs, both genders, and in the portrait (%s)" % why)
	r._delete_save()
	await r._new_map(r.GRASSLAND)


func _rects(n: Node) -> Dictionary:
	var d := {}
	_collect(n, n, d)
	return d


func _collect(n: Node, root: Node, into: Dictionary) -> void:
	if n is Control and n != root and (n as Control).is_visible_in_tree():
		into[str(root.get_path_to(n))] = (n as Control).get_global_rect()
	for c in n.get_children():
		_collect(c, root, into)


func _test_window() -> void:
	check(int(ProjectSettings.get_setting("display/window/size/window_width_override")) == 1920 and int(ProjectSettings.get_setting("display/window/size/window_height_override")) == 1080, "the window is 1920x1080")
	check(int(ProjectSettings.get_setting("display/window/size/mode", 0)) == 0, "windowed, not fullscreen")
