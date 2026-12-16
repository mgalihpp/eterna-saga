extends RefCounted
## The four service NPCs: Kalaya (Lontar Uji, the old cheat panel's functions), Ratri (storage, save point, Pigeon Gate),
## Empu Dharu (refine) and Mbah Kumis (enchant). Placement, art, minimap, dialog, every window and every rule.
## `r` is run_tests.gd.

const STORAGE_TEST := "user://test_storage.json"
const NPC_SAVE := "user://test_npc_save.json"

var r: Object
var map: GrasslandMap
var p: Player
var hud: Hud


func run(runner: Object) -> void:
	r = runner
	Storage.path = STORAGE_TEST
	var old_save := SaveGame.path
	SaveGame.path = NPC_SAVE
	_clean()
	await _fresh()
	await _test_placement_and_art()
	await _test_release_hides_kalaya()
	await _test_cheat_panel_is_gone()
	_test_item_ids()
	await _test_dialogs()
	await _test_lontar_window()
	await _test_storage()
	await _test_save_point_and_gate()
	await _test_refine()
	await _test_enchant()
	await _test_windows_of_dharu_and_kumis()
	await _test_save_roundtrip()
	_clean()
	SaveGame.path = old_save
	r._delete_save()


func check(ok: bool, what: String) -> void:
	r.check(ok, what)


func _clean() -> void:
	for f in [STORAGE_TEST, STORAGE_TEST + ".tmp", NPC_SAVE, NPC_SAVE + ".tmp"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func _fresh() -> void:
	_clean()
	await r._new_map(r.GRASSLAND)
	map = r.map
	p = r.player
	hud = map.hud
	r.root.size = Vector2i(1280, 720)
	await r.process_frame


func _npc(id: String) -> Npc:
	for u in map.units.get_children():
		if u is Npc and (u as Npc).id == id:
			return u
	return null


func _frames(n := 2) -> void:
	for i in n:
		await r.process_frame


## Stands the player next to the NPC and opens its dialog.
func _talk(id: String) -> NpcDialog:
	var n := _npc(id)
	p.dead = false
	p.teleport_to(Gate.respawn_cell_next_to(map, n))
	hud.open_npc(n)
	return hud.npc_dialog()


func _option_texts(d: NpcDialog) -> Array[String]:
	var out: Array[String] = []
	for row in d.service_options():
		out.append(row.text)
	return out


# --- placement, art, minimap ----------------------------------------------------------------

func _test_placement_and_art() -> void:
	var ids := ["kalaya", "ratri", "dharu", "kumis"]
	var cells := {}
	for id: String in ids:
		var n := _npc(id)
		check(n != null, "npc %s: stands on the grassland map" % id)
		if n == null:
			continue
		check(not cells.has(n.cell) and not map.is_walkable(n.cell), "npc %s: has its own blocked tile %s" % [id, n.cell])
		cells[n.cell] = true
		check(n.cell.x <= 8 and n.cell.y >= 12 and n.cell.y <= 22, "npc %s: stands in the town gate zone (%s)" % [id, n.cell])
		p.teleport_to(map.start_cell())
		var spot := Gate.respawn_cell_next_to(map, n)
		check(map.is_walkable(spot) and maxi(absi(spot.x - n.cell.x), absi(spot.y - n.cell.y)) == 1, "npc %s: has a free tile next to it (%s)" % [id, spot])
		check(not map.find_path(map.start_cell(), spot).is_empty(), "npc %s: the player can walk up to it" % id)
		var sprite := n.sprite
		check(sprite != null and sprite.sprite_frames != null, "npc %s: has a sprite sheet" % id)
		var anims_ok := true
		for dir in Unit.DIR_NAMES:
			var a := "idle_" + dir
			anims_ok = anims_ok and sprite.sprite_frames.has_animation(a) and sprite.sprite_frames.get_frame_count(a) == 4 and is_equal_approx(sprite.sprite_frames.get_animation_speed(a), 1000.0 / 300.0) and sprite.sprite_frames.get_animation_loop(a)
		check(anims_ok, "npc %s: 8 facings of 4 idle frames, 300 ms, looping" % id)
		var f0 := (sprite.sprite_frames.get_frame_texture("idle_S", 0) as AtlasTexture).region
		var f7 := (sprite.sprite_frames.get_frame_texture("idle_SE", 3) as AtlasTexture).region
		check(f0 == Rect2(0, 0, 65, 96) and f7 == Rect2(195, 672, 65, 96), "npc %s: frames are cut from the sheet cells (65x96, rows S..SE)" % id)
		check(is_equal_approx(-sprite.offset.x, 32.5) and is_equal_approx(-sprite.offset.y, 96.0 * 0.952), "npc %s: the feet point sits on the tile" % id)
		check(NpcDB.cut_in(id) != null and NpcDB.portrait(id).get_width() == 128 and NpcDB.minimap_head(id).get_width() == 32, "npc %s: has its cut-in, portrait and bare minimap head" % id)
		check(n.role != "", "npc %s: has a role (%s)" % [id, n.role])
	check(_npc("kalaya").cell.distance_to(Vector2(_npc("liora").cell)) <= 3.0, "kalaya: stands next to Liora")
	var n := _npc("ratri")
	n.face(2)
	check(n.sprite.animation == "idle_W", "npc: face() switches to that facing's animation")
	n.look_at_cell(map, n.cell + Vector2i(3, 0))
	check(n.facing == n.facing_toward(map, n.cell + Vector2i(3, 0)) and n.sprite.is_playing(), "npc: looks toward a tile and keeps animating")
	n.face(0)
	# Minimap: bare head, no frame, listed with name and title.
	var mm: Minimap = null
	for c in hud.find_children("*", "Control", true, false):
		if c is Minimap:
			mm = c
	check(mm != null, "minimap: the HUD has one")
	p.teleport_to(Vector2i(4, 17))
	await _frames()
	mm.queue_redraw()
	await _frames()
	var found := 0
	var names := ""
	for d in mm._markers:
		if d.kind == "npc":
			names += d.name + "; "
			if str(d.name).begins_with("Ratri"):
				found += 1
				check(d.tex == NpcDB.minimap_head("ratri"), "minimap: Ratri is drawn as her bare head (no frame, no portrait crop)")
	check(found == 1, "minimap: Ratri is on the minimap (%d)" % found)
	for want in ["Kalaya, Juru Lontar", "Ratri, Serikat Merpati", "Empu Dharu, Pandai tempa", "Mbah Kumis, Juru pesona"]:
		check(names.contains(want), "minimap: lists %s (%s)" % [want, names])


func _test_release_hides_kalaya() -> void:
	check(Lontar.available(), "kalaya: available in a debug build")
	Lontar.simulate_release = true
	check(not Lontar.available() and not NpcDB.is_present("kalaya") and NpcDB.is_present("ratri"), "kalaya: hidden in a release build without the tester setting")
	await r._new_map(r.GRASSLAND)
	map = r.map
	p = r.player
	hud = map.hud
	check(_npc("kalaya") == null and _npc("ratri") != null and _npc("dharu") != null and _npc("kumis") != null, "kalaya: not on the map in release, the other three are")
	ProjectSettings.set_setting(Lontar.SETTING, true)
	check(Lontar.available(), "kalaya: the tester setting brings her back in a release build")
	ProjectSettings.set_setting(Lontar.SETTING, false)
	Lontar.simulate_release = false
	await _fresh()
	check(_npc("kalaya") != null, "kalaya: back on the map in a debug build")


func _test_cheat_panel_is_gone() -> void:
	check(not DirAccess.dir_exists_absolute("res://scripts/debug"), "cheat panel: scripts/debug is deleted")
	check(not map.has_method("toggle_debug_panel") and not map.has_method("debug_panel"), "cheat panel: the map has no panel toggle")
	var src := FileAccess.get_file_as_string("res://scenes/test/movement_map.gd")
	check(not src.contains("debug_panel") and not src.contains("DEBUG_PANEL") and not src.contains("KEY_QUOTELEFT: toggle"), "cheat panel: no shortcut or loader left in the map")
	var key := InputEventKey.new()
	key.keycode = KEY_QUOTELEFT
	key.pressed = true
	var kids := hud.get_child_count()
	map._unhandled_input(key)
	check(hud.get_child_count() == kids, "cheat panel: the backtick opens nothing any more")
	var preset := FileAccess.get_file_as_string("res://export_presets.cfg")
	check(not preset.contains("scripts/debug"), "cheat panel: the export preset has no debug folder rule")
	var needles := ["debug_panel", "DebugPanel", "scripts/debug", "cheats.gd", "Cheats."]
	var leftovers: Array[String] = []
	for dir in ["res://scripts/", "res://tests/", "res://scenes/"]:
		_scan_for(dir, needles, leftovers)
	leftovers = leftovers.filter(func(f: String) -> bool: return not f.ends_with("npc_tests.gd"))
	check(leftovers.is_empty(), "cheat panel: nothing in scripts, scenes or tests names it any more %s" % [leftovers])


func _scan_for(dir: String, needles: Array, found: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") or f.ends_with(".tscn"):
			var text := FileAccess.get_file_as_string(dir + f)
			for n: String in needles:
				if text.contains(n):
					found.append(dir + f)
					break
	for d in DirAccess.get_directories_at(dir):
		_scan_for(dir + d + "/", needles, found)


# --- item ids -----------------------------------------------------------------------------

func _test_item_ids() -> void:
	var id := ItemDB.make_id("pedang_besar", 3, ["int2", "hp3"])
	check(id == "pedang_besar+3#int2.hp3" and ItemDB.base_id(id) == "pedang_besar" and ItemDB.refine_of(id) == 3 and ItemDB.enchants_of(id) == ["int2", "hp3"], "item id: make_id and its readers agree (%s)" % id)
	check(ItemDB.has_item(id) and ItemDB.has_item("zirah_ringan+2") and not ItemDB.has_item("zirah_ringan+x") and not ItemDB.has_item("nope+1") and not ItemDB.has_item("zirah_ringan#zz9"), "item id: a valid instance id is an item, a malformed one is not")
	var base := ItemDB.get_item("zirah_ringan")
	var d := ItemDB.get_item("zirah_ringan+4")
	check(d.def == base.def + 4 and d.name == "Zirah Ringan +4" and d.slot == "badan", "item id: +4 armor has +4 DEF and +4 in its name")
	var w := ItemDB.get_item("pedang_besar+2")
	check(w.atk == ItemDB.get_item("pedang_besar").atk + 2 * Refine.atk_per_level("pedang_besar"), "item id: a refined weapon has more ATK")
	var e := ItemDB.get_item("zirah_ringan#str2.hp3.aspd1")
	check(e.bonus.str == 2 and e.bonus.maxhp_pct == 3 and e.bonus.aspd == 1 and e.desc.contains("STR +2") and e.desc.contains("MaxHP +3%"), "item id: enchant tokens become bonuses and show in the description")
	check(ItemDB.get_item("zirah_ringan").bonus.is_empty(), "item id: building an instance never changes the base item")
	check(ItemDB.tab("zirah_ringan+4") == "equip" and ItemDB.is_equipment("zirah_ringan+4"), "item id: an instance keeps the bag tab and type")
	var tip := InventoryWindow.item_tip("zirah_ringan#hp3")
	check(str(tip.rows).contains("MaxHP"), "item id: the tooltip names a MaxHP bonus")


# --- dialogs ------------------------------------------------------------------------------

func _test_dialogs() -> void:
	for id in ["kalaya", "ratri", "dharu", "kumis"]:
		var d := _talk(id)
		await _frames()
		check(d.is_open() and d.npc.id == id, "dialog %s: opens" % id)
		var n := _npc(id)
		var spec: Array = NpcSpec.npc(id).options
		var texts := _option_texts(d)
		check(texts.size() >= spec.size() and texts[texts.size() - 1].begins_with("Udah"), "dialog %s: offers the spec options and ends with Udah, makasih (%s)" % [id, texts])
		check(d._options.size() == texts.size() and d._options[0].text == texts[0], "dialog %s: shows %d numbered options" % [id, texts.size()])
		check(not "".join(texts).contains("Zel"), "dialog %s: money is called Keping" % id)
		check(d._portrait.texture == NpcDB.portrait(id) and d._cut_in.visible and d._cut_in.texture != null, "dialog %s: portrait in the window and the cut-in bottom right" % id)
		var screen := Rect2(Vector2.ZERO, d.get_viewport_rect().size)
		check(screen.encloses(Rect2(d._cut_in.global_position, d._cut_in.size).grow(-4.0)), "dialog %s: the cut-in sits on screen" % id)
		check(NpcDB.get_npc(id).lines.greet == NpcSpec.npc(id).greeting, "dialog %s: says the greeting of the spec" % id)
		check(d.pick(texts.size()) and not d.is_open() and not d._cut_in.visible, "dialog %s: the last option closes it" % id)
		check(n.facing == 0, "dialog %s: the NPC turns back to the south when it closes" % id)
	# The NPC looks at you while you talk.
	var kum := _npc("kumis")
	p.teleport_to(kum.cell + Vector2i(1, 0))
	hud.open_npc(kum)
	check(kum.facing == kum.facing_toward(map, p.cell) and kum.facing != 0, "dialog: the NPC faces the player while talking (%d)" % kum.facing)
	hud.close_npc()
	# Number keys.
	var d := _talk("dharu")
	var k := InputEventKey.new()
	k.keycode = KEY_2
	k.pressed = true
	map._unhandled_input(k)
	await _frames()
	check(hud.services().window("rules").visible, "dharu: key 2 opens the rules of the forge")
	hud.services().close_all()
	hud.close_npc()
	# Esc: dialog first, then windows.
	d = _talk("dharu")
	d.pick(1)
	check(hud.services().window("forge").visible, "dharu: option 1 opens the forge")
	hud.escape()
	check(not d.is_open() and hud.services().window("forge").visible, "dharu: Esc closes the dialog first")
	hud.escape()
	check(not hud.services().window("forge").visible, "dharu: Esc again closes the forge")
	# Walking away closes the service windows.
	d = _talk("kumis")
	d.pick(1)
	await _frames()
	check(hud.services().window("enchant").visible, "kumis: option 1 opens the enchanter")
	p.teleport_to(_npc("kumis").cell + Vector2i(8, 0))
	await _frames()
	check(not hud.services().window("enchant").visible and not d.is_open(), "kumis: walking away closes his windows")
	d = _talk("kumis")
	d.pick(3)
	check(d._info.contains("STR +1 sampai +3: 18%") and d._info.contains("Langka"), "kumis: option 3 tells the bonuses that can come out")
	check(d._options.size() == 4, "kumis: the options stay after the answer")
	hud.close_npc()
	# A click on an NPC walks up to it.
	for id in ["kalaya", "ratri", "dharu", "kumis"]:
		var n := _npc(id)
		p.teleport_to(map.start_cell())
		map.get_viewport().get_camera_2d().reset_smoothing()
		await r.process_frame
		var result: String = r._click_map(n.position + n.pick_offset())
		check(result == "ok" and p.talk_target == n, "click %s: walking up to the NPC starts a talk (%s)" % [id, result])
		p.talk_target = null
		p.path.clear()


# --- Kalaya: Lontar Uji ----------------------------------------------------------------------

func _press(w: LontarWindow, key: String) -> void:
	check(w.buttons.has(key), "lontar window: has the button %s" % key)
	if w.buttons.has(key):
		(w.buttons[key] as Button).pressed.emit()


func _test_lontar_window() -> void:
	await _fresh()
	var d := _talk("kalaya")
	var texts := _option_texts(d)
	check(texts.size() == 8 and texts[0] == "Ganti job" and texts[5] == "Pulihkan HP dan SP" and texts[6].begins_with("Dunia"), "kalaya: the dialog lists every function (%s)" % [texts])
	d.pick(3)
	await _frames()
	var w: LontarWindow = hud.services().window("lontar")
	check(w.visible and w.page == 2 and w.pages[2].visible and not w.pages[0].visible, "kalaya: option 3 opens the Stat tab of the Lontar Uji")
	check(w.get_global_rect().size.x > 300 and Rect2(Vector2.ZERO, w.get_viewport_rect().size).encloses(w.get_global_rect()), "lontar window: sits on screen")
	check(hud.over_ui(w.get_global_rect().get_center()), "lontar window: clicks over it never reach the world")
	d.pick(2)
	check(w.page == 1, "kalaya: option 2 opens the Level tab")
	# Job.
	w.set_page(0)
	check((w.labels.job_now as Label).text.contains("Fledgling"), "lontar job: shows the current job")
	for job: String in SkillDB.job_ids():
		check(w.buttons.has("job:" + job), "lontar job: has a button for %s" % job)
	_press(w, "job:arcanist")
	check(w.selected_job == "arcanist" and (w.buttons["job:apply"] as Button).text == "Ganti ke Arcanist", "lontar job: picking a job names it on the button")
	_press(w, "job:apply")
	check(p.job == "arcanist" and p.job_level == 1 and (w.labels.job_now as Label).text.contains("Arcanist"), "lontar job: any job is taken with no conditions (Fledgling -> Arcanist)")
	_press(w, "job:vanguard")
	_press(w, "job:apply")
	check(p.job == "vanguard", "lontar job: and from any job to any other")
	# Level.
	w.set_page(1)
	Lontar.set_base_level(p, 1)
	var pts := p.stat_points
	_press(w, "base:+10")
	check(p.level == 11 and (w.labels["base:value"] as Label).text == "11" and p.stat_points > pts, "lontar level: +10 raises the base level, pays points, shows it")
	_press(w, "base:-1")
	check(p.level == 10, "lontar level: - lowers it")
	_press(w, "base:-10")
	_press(w, "base:-10")
	check(p.level == 1, "lontar level: never below 1")
	_press(w, "jump:99")
	check(p.level == 99, "lontar level: Lv 99 jumps to 99")
	_press(w, "base:+10")
	check(p.level == 99, "lontar level: never above 99")
	var sp0 := p.skill_points
	_press(w, "joblv:+10")
	check(p.job_level == Player.JOB_MAX_LEVEL and p.skill_points == sp0 + Player.JOB_MAX_LEVEL - 1, "lontar level: job level up to the cap pays skill points")
	_press(w, "joblv:-10")
	check(p.job_level == 1, "lontar level: job level goes down to 1")
	_press(w, "jump:jobmax")
	check(p.job_level == Player.JOB_MAX_LEVEL, "lontar level: Job max")
	_press(w, "exp:50")
	check(p.exp_points == p.exp_to_next() / 2, "lontar level: EXP 50%")
	_press(w, "exp:0")
	check(p.exp_points == 0, "lontar level: EXP 0%")
	_press(w, "exp:99")
	check(p.exp_points == p.exp_to_next() * 99 / 100, "lontar level: EXP 99%")
	# Stat.
	w.set_page(2)
	Lontar.set_base_level(p, 1)
	var stat0 := p.base_stat("str")
	_press(w, "stat:str:+10")
	check(p.base_stat("str") == stat0 + 10 and (w.labels["stat:str:value"] as Label).text == str(stat0 + 10), "lontar stat: STR +10")
	_press(w, "stat:agi:-10")
	check(p.base_stat("agi") == 1, "lontar stat: never below 1")
	_press(w, "stat:luk:+1")
	check(p.base_stat("luk") == p.start_stats.luk + 1, "lontar stat: LUK +1")
	var pool := p.stat_points
	_press(w, "stat_points:+100")
	check(p.stat_points == pool + 100 and (w.labels.stat_points as Label).text == str(pool + 100), "lontar stat: +100 status points")
	_press(w, "stats:max")
	check(Player.STAT_NAMES.all(func(n: String) -> bool: return p.base_stat(n) == 99), "lontar stat: Semua 99")
	_press(w, "stat:vit:+10")
	check(p.base_stat("vit") == 99, "lontar stat: never above 99")
	pool = p.stat_points
	_press(w, "stats:reset")
	check(Player.STAT_NAMES.all(func(n: String) -> bool: return p.base_stat(n) == p.start_stats[n]) and p.stat_points > pool, "lontar stat: Reset stat refunds the points")
	# Skill.
	w.set_page(3)
	sp0 = p.skill_points
	_press(w, "skill_points:+1")
	_press(w, "skill_points:+10")
	_press(w, "skill_points:+50")
	check(p.skill_points == sp0 + 61 and (w.labels.skill_points as Label).text == str(sp0 + 61), "lontar skill: +1, +10, +50 skill points")
	_press(w, "skills:max")
	check(p.skill_level("vg_ironfall_strike") == SkillDB.get_skill("vg_ironfall_strike").max_level, "lontar skill: every skill of the job to max")
	_press(w, "skills:reset")
	check(p.skill_level("vg_ironfall_strike") == 0 and p.skill_points > sp0 + 61, "lontar skill: Reset skill refunds the points")
	_press(w, "skills:quest")
	check(p.quest_skills_open, "lontar skill: Buka skill quest")
	p.caster.cooldowns["x"] = 5000.0
	_press(w, "cooldowns")
	check(p.caster.cooldowns.is_empty(), "lontar skill: Hapus jeda skill")
	p.hp = 1
	p.sp = 0
	_press(w, "heal")
	check(p.hp == p.max_hp and p.sp == p.max_sp, "lontar skill: Pulihkan HP dan SP")
	p.hp = 1
	_talk("kalaya").pick(6)
	check(p.hp == p.max_hp, "kalaya: option 6 heals at once")
	# Barang.
	w.set_page(4)
	p.keping = 0
	_press(w, "keping:+10000")
	_press(w, "keping:+100000")
	_press(w, "keping:+1000000")
	check(p.keping == 1110000 and (w.labels.keping as Label).text.begins_with("1.110.000"), "lontar items: +10rb, +100rb, +1jt Keping")
	_press(w, "keping:zero")
	check(p.keping == 0, "lontar items: Jadi 0")
	w.search.text = "ramuan"
	w.search.text_changed.emit("ramuan")
	check(w.item_slots.size() > 0 and w.item_slots.size() < ItemDB.all_ids().size() and w.item_slots.all(func(s: UiSlot) -> bool: return s.ref.contains("ramuan") or str(ItemDB.get_item(s.ref).name).to_lower().contains("ramuan")), "lontar items: the search box filters (%d)" % w.item_slots.size())
	w.select_item("ramuan_hp_besar")
	w.amount.value = 100
	var had := p.inventory.count("ramuan_hp_besar")
	_press(w, "item:give")
	check(p.inventory.count("ramuan_hp_besar") == had + 100, "lontar items: Ambil gives the chosen item and amount")
	w.search.text = ""
	w.search.text_changed.emit("")
	check(w.item_slots.size() == ItemDB.all_ids().size(), "lontar items: with no search, every item is listed (%d)" % w.item_slots.size())
	# Dunia.
	w.set_page(5)
	w.weapon_pick.select(Player.WEAPON_TYPES.find("spear"))
	_press(w, "weapon:set")
	check(p.weapon_type == "spear", "lontar world: Pasang senjata")
	(w.gear_checks["falcon"] as CheckBox).button_pressed = true
	check(p.has_gear("falcon"), "lontar world: gear checkbox switches the gear on")
	(w.gear_checks["falcon"] as CheckBox).button_pressed = false
	check(not p.has_gear("falcon"), "lontar world: and off")
	w.monster_pick.select(MonsterDB.ids().find("jelloo"))
	var count0 := map.units.get_child_count()
	_press(w, "spawn:monster")
	check(map.units.get_child_count() == count0 + 1, "lontar world: Spawn monster")
	_press(w, "spawn:ally")
	_press(w, "spawn:troubadour_instrument")
	_press(w, "spawn:troubadour_whip")
	check(map.allies().size() == 3, "lontar world: three kinds of friend spawn (%d)" % map.allies().size())
	w.tp_x.value = 12
	w.tp_y.value = 15
	_press(w, "teleport")
	check(p.cell == Vector2i(12, 15), "lontar world: Teleport moves the player")
	w.tp_x.value = 0
	w.tp_y.value = 0
	check(not w.teleport(), "lontar world: Teleport to a blocked tile is refused")
	for a in map.allies():
		a.free()
	w.close()
	hud.close_npc()


# --- Ratri: storage ----------------------------------------------------------------------------

func _test_storage() -> void:
	await _fresh()
	Storage.path = STORAGE_TEST
	_clean()
	var d := _talk("ratri")
	var texts := _option_texts(d)
	check(texts == ["Buka gudang (40 Keping)", "Simpan titik kembali di sini", "Gerbang Merpati (pindah tempat)", "Udah, makasih"], "ratri: the dialog lists storage, save point, gate (%s)" % [texts])
	p.keping = 39
	d.pick(1)
	check(not hud.services().window("storage").visible and p.keping == 39, "ratri: the storage will not open for 39 Keping")
	p.keping = 100
	d.pick(1)
	await _frames()
	var w: StorageWindow = hud.services().window("storage")
	check(w.visible and p.keping == 60, "ratri: opening the storage costs 40 Keping")
	check(Storage.SLOTS == 300 and Storage.open_fee() == 40 and StorageWindow.TABS.size() == 3, "ratri: 300 slots, 40 Keping, three tabs")
	check(w.count_label.text.begins_with("0 / 300"), "ratri: the counter says 0 / 300")
	p.inventory.add("iron_ore", 20)
	p.inventory.add("zirah_ringan", 1)
	w.set_tab("etc")
	check(w.deposit("iron_ore", 5), "ratri: depositing works")
	check(w.storage.count("iron_ore") == 5 and p.inventory.count("iron_ore") == 15, "ratri: five Iron Ore are in the storage, fifteen in the bag")
	check(w.store_slots.size() >= 20 and w.store_slots[0].ref == "iron_ore" and w.store_slots[0].qty == 5, "ratri: the Lain-lain tab shows the ore with its count")
	w.set_tab("equip")
	check(w.deposit("zirah_ringan", 1) and w.storage.count("zirah_ringan") == 1, "ratri: gear can be stored too")
	check(not w.deposit("iron_ore", 999) and not w.deposit("no_such", 1), "ratri: cannot store what the bag does not hold")
	# A click on a bag slot stores one, a right click the stack.
	w.set_tab("etc")
	check(w.bag_slots[0].ref == "iron_ore", "ratri: the bag list shows the ore")
	w.bag_slots[0].pressed.emit(MOUSE_BUTTON_LEFT, false)
	check(w.storage.count("iron_ore") == 6, "ratri: a click stores one")
	w.bag_slots[0].pressed.emit(MOUSE_BUTTON_RIGHT, false)
	check(w.storage.count("iron_ore") == 20 and p.inventory.count("iron_ore") == 0, "ratri: a right click stores the whole stack")
	# The file is account wide: another character sees it.
	var other := Player.new()
	var seen := Storage.load_account()
	check(seen.count("iron_ore") == 20 and seen.count("zirah_ringan") == 1, "ratri: the storage is in its own file, a second character sees what the first stored")
	check(seen.withdraw(other, "iron_ore", 12) and other.inventory.count("iron_ore") == 12 and seen.count("iron_ore") == 8, "ratri: the second character can take it out")
	check(Storage.load_account().count("iron_ore") == 8, "ratri: and the file shows what is left for the first")
	other.free()
	w.storage = Storage.load_account()
	w.set_tab("etc")
	check(w.withdraw("iron_ore", 8) and p.inventory.count("iron_ore") == 8, "ratri: the open window withdraws (%d)" % p.inventory.count("iron_ore"))
	# Full storage.
	var full := Storage.new()
	for i in Storage.SLOTS:
		full.bag.items["slot_%d" % i] = 1
	check(full.used_slots() == Storage.SLOTS and full.deposit_blocker(p, "iron_ore", 1) == "gudang penuh", "ratri: a full storage refuses new items")
	# A full bag refuses a withdrawal.
	var tidy := Storage.new()
	tidy.bag.add("jelloo_gel", 3)
	var bag_full := Player.new()
	for i in Inventory.MAX_SLOTS:
		bag_full.inventory.items["bag_%d" % i] = 1
	check(tidy.withdraw_blocker(bag_full, "jelloo_gel", 1) == "tas penuh", "ratri: a full bag cannot take an item out")
	bag_full.free()
	# Drag from the bag onto the storage.
	w.set_tab("etc")
	p.inventory.add("jelloo_gel", 4)
	w.refresh()
	var slot0 := w.store_slots[0]
	check(slot0.can_drop_cb.call(slot0, {"kind": "item", "id": "jelloo_gel"}), "ratri: the storage accepts a dragged bag item")
	slot0.drop_cb.call(slot0, {"kind": "item", "id": "jelloo_gel"})
	check(w.storage.count("jelloo_gel") == 4 and p.inventory.count("jelloo_gel") == 0, "ratri: dropping a bag item stores the whole stack")
	w.close()
	check(w.storage == null, "ratri: closing the window lets go of the storage")
	hud.close_npc()


# --- Ratri: save point and gate ------------------------------------------------------------------

func _test_save_point_and_gate() -> void:
	await _fresh()
	var n := _npc("ratri")
	var d := _talk("ratri")
	check(p.spawn_cell == map.start_cell() and p.respawn_map == "", "save point: starts at the map start")
	d.pick(2)
	await _frames()
	var sw: SavePointWindow = hud.services().window("save")
	check(sw.visible and sw.question.text.contains("Ratri"), "save point: option 2 asks for a confirmation")
	sw.close()
	check(p.spawn_cell == map.start_cell(), "save point: cancelling changes nothing")
	d = _talk("ratri")
	d.pick(2)
	await _frames()
	var keping := p.keping
	var cell := sw.confirm()
	check(cell == Gate.respawn_cell_next_to(map, n) and p.spawn_cell == cell and p.save_point == cell and p.keping == keping, "save point: the respawn point moves next to Ratri and costs nothing")
	check(map.is_walkable(cell) and maxi(absi(cell.x - n.cell.x), absi(cell.y - n.cell.y)) == 1, "save point: it is a free tile beside her")
	p.teleport_to(map.start_cell() + Vector2i(0, 1))
	p.dead = true
	p.revive()
	check(p.cell == cell and p.hp == p.max_hp, "save point: after fainting, the player gets up at Ratri's spot")
	# Saved with the game.
	p.teleport_to(map.start_cell())
	SaveGame.write(p)
	await r._new_map(r.GRASSLAND)
	map = r.map
	p = r.player
	hud = map.hud
	check(p.spawn_cell == cell and p.respawn_map == map.scene_file_path, "save point: the next session respawns at Ratri's spot")
	# Gate.
	var dests := Gate.destinations(p)
	check(dests.size() == 4 and dests[0].name == "Padang Embun" and dests[1].name == "Hutan Lumut" and dests[2].name == "Pelabuhan" and dests[3].name == "Kota Tambang", "gate: lists the four destinations of the spec")
	check(dests[0].ready and dests[0].visited and dests[0].here and dests[0].cost == 0, "gate: Padang Embun is here, visited and free")
	check(not dests[1].ready and dests[1].cost == 600 and dests[2].cost == 1200 and dests[3].cost == 1800, "gate: the other three are placeholders with the spec prices")
	for i in [1, 2, 3]:
		p.keping = 99999
		check(Gate.blocker(p, dests[i]) == "belum ada petanya" and not Gate.travel(p, dests[i]).ok and p.keping == 99999, "gate: %s cannot be picked yet and costs nothing" % dests[i].name)
	check("res://scenes/test/grassland_test.tscn" in p.visited_maps, "gate: the map the player stands on counts as visited")
	var fake := {"name": "Padang Embun", "cost": 25, "map": "res://scenes/test/grassland_test.tscn", "visited": false, "here": true, "ready": true}
	check(Gate.blocker(p, fake) == "belum pernah ke sana", "gate: a map never visited cannot be picked")
	fake.visited = true
	p.keping = 24
	check(Gate.blocker(p, fake).begins_with("Keping kurang"), "gate: too little Keping is refused")
	p.keping = 100
	var out := Gate.travel(p, fake)
	check(out.ok and p.keping == 75 and out.scene == "" and p.cell == GrasslandMap.START, "gate: flying within the map pays the price and puts you at the start")
	# The window.
	d = _talk("ratri")
	d.pick(3)
	await _frames()
	var gw: GateWindow = hud.services().window("gate")
	check(gw.visible and gw.rows.size() == 4 and gw.fly_button.disabled, "gate window: lists four rows, Berangkat waits for a pick")
	gw.select(1)
	check(gw.fly_button.disabled, "gate window: a placeholder cannot be flown to")
	gw.select_name("Padang Embun")
	check(not gw.fly_button.disabled, "gate window: Padang Embun can")
	var res := gw.depart()
	check(res.ok and not gw.visible and p.cell == GrasslandMap.START, "gate window: Berangkat flies to Padang Embun and closes (%s)" % p.cell)
	hud.close_npc()


# --- Empu Dharu: refine --------------------------------------------------------------------------

func _test_refine() -> void:
	await _fresh()
	var spec: Dictionary = NpcSpec.functions("dharu").refine
	check(Refine.max_level() == 10 and Refine.material() == "bijih_bintang", "refine: max +10, Bijih Bintang as material")
	var kinds := {"belati_kuningan": "weapon_tier_1", "pedang_pejuang": "weapon_tier_2", "kapak_tukang": "weapon_tier_3", "pedang_besar": "weapon_tier_3", "palu_tempa": "weapon_tier_4", "lance_ksatria": "weapon_tier_4", "zirah_ringan": "armor", "perisai_matahari": "armor", "cincin_rubi": "armor", "sepatu_kulit": "armor", "red_potion": "", "iron_ore": ""}
	for id: String in kinds:
		check(Refine.kind(id) == kinds[id], "refine: %s is %s (%s)" % [id, kinds[id] if kinds[id] != "" else "not refinable", Refine.kind(id)])
	for k: String in spec.safe_limit:
		check(Refine.safe_limit(k) == int(spec.safe_limit[k]) and Refine.cost(k) == int(spec.cost_zel[k]), "refine: %s safe +%d, %d Keping (from the spec)" % [k, Refine.safe_limit(k), Refine.cost(k)])
		var ok := true
		for lv in Refine.max_level():
			var want := 100 if lv < Refine.safe_limit(k) else int(spec.chance_over_safe_percent[k][lv])
			ok = ok and Refine.chance(k, lv) == want
		check(ok, "refine: %s odds follow the spec table" % k)
		check(Refine.chance(k, Refine.safe_limit(k) - 1) == 100 and Refine.chance(k, Refine.safe_limit(k)) < 100, "refine: %s is certain up to the limit and a risk after" % k)
	# Under the limit: always works, even on the worst dice.
	p.keping = 100000
	p.inventory.add("bijih_bintang", 40)
	p.inventory.add("belati_kuningan", 1)
	var id := "belati_kuningan"
	for lv in Refine.safe_limit("weapon_tier_1"):
		var out := Refine.attempt(p, id, "", 99.99)
		id = out.id
		check(out.ok and out.result == "success" and ItemDB.refine_of(id) == lv + 1, "refine: +%d -> +%d is sure at the worst roll" % [lv, lv + 1])
	check(id == "belati_kuningan+7" and p.inventory.count(id) == 1 and p.inventory.count("belati_kuningan") == 0, "refine: the bag holds the +7 dagger and no plain one")
	check(ItemDB.get_item(id).atk == 20 + 7 * 2, "refine: tier 1 gives +2 ATK per level (%d)" % ItemDB.get_item(id).atk)
	check(p.inventory.count("bijih_bintang") == 40 - 7 and p.keping == 100000 - 7 * 50, "refine: ore and Keping are spent on each step (%d ore, %d Keping)" % [p.inventory.count("bijih_bintang"), p.keping])
	check(not Refine.risky("belati_kuningan+6") and Refine.risky(id), "refine: past +7 is risky")
	# Over the limit: failure destroys the piece, spends the material and the Keping.
	var ore := p.inventory.count("bijih_bintang")
	var money := p.keping
	var fail := Refine.attempt(p, id, "", 99.99)
	check(fail.result == "fail" and not fail.ok and p.inventory.count(id) == 0, "refine: a failure past the limit destroys the piece")
	check(p.inventory.count("bijih_bintang") == ore - 1 and p.keping == money - 50, "refine: and the ore and Keping are still spent")
	# Over the limit with a lucky roll.
	p.inventory.add("belati_kuningan+7", 1)
	var win := Refine.attempt(p, "belati_kuningan+7", "", 0.0)
	check(win.ok and win.id == "belati_kuningan+8" and p.inventory.count("belati_kuningan+8") == 1, "refine: a good roll past the limit makes +8")
	# The exact edge of the odds: 60% means a roll of 59.99 wins and 60.0 loses.
	p.inventory.add("belati_kuningan+7", 2)
	check(Refine.attempt(p, "belati_kuningan+7", "", 59.99).ok and not Refine.attempt(p, "belati_kuningan+7", "", 60.0).ok, "refine: the odds are exact (60% at +7 tier 1)")
	# Seeded dice: the same seed gives the same outcome.
	p.inventory.add("belati_kuningan+8", 2)
	seed(7)
	var s1 := Refine.attempt(p, "belati_kuningan+8")
	seed(7)
	var s2 := Refine.attempt(p, "belati_kuningan+8")
	check(s1.result == s2.result, "refine: a fixed seed repeats the outcome (%s)" % s1.result)
	# Blockers.
	p.inventory.remove("bijih_bintang", p.inventory.count("bijih_bintang"))
	p.inventory.add("zirah_ringan", 1)
	check(Refine.blocker(p, "zirah_ringan", "") != "" and Refine.attempt(p, "zirah_ringan").result == "blocked", "refine: no ore, no forging")
	p.inventory.add("bijih_bintang", 1)
	p.keping = 100
	check(Refine.blocker(p, "zirah_ringan").begins_with("Keping kurang") and p.keping == 100 and p.inventory.count("bijih_bintang") == 1, "refine: too little Keping, and nothing is spent")
	p.keping = 5000
	check(Refine.blocker(p, "red_potion") == "bukan senjata atau zirah", "refine: a potion cannot be forged")
	p.inventory.add("zirah_ringan+10", 1)
	check(Refine.blocker(p, "zirah_ringan+10").begins_with("sudah +10"), "refine: +10 is the top")
	check(Refine.blocker(p, "iron_bar") != "", "refine: other items are refused")
	# Armor: +1 DEF per level, sure to +4, risky after.
	p.inventory.add("bijih_bintang", 9)
	p.keping = 100000
	var armor := "zirah_ringan"
	for lv in 4:
		armor = Refine.attempt(p, armor, "", 99.99).id
	check(armor == "zirah_ringan+4" and ItemDB.get_item(armor).def == 8 + 4, "refine: armor +4 is sure and gives +1 DEF per level (%d)" % ItemDB.get_item(armor).def)
	check(Refine.risky(armor) and Refine.chance("armor", 4) == 60, "refine: armor past +4 is a 60% risk")
	# A piece being worn.
	await _fresh()
	p.keping = 100000
	p.inventory.add("bijih_bintang", 20)
	p.inventory.add("palu_tempa", 1)
	p.equip_item("palu_tempa")
	var atk0 := p.weapon_atk
	var worn := Refine.attempt(p, "palu_tempa", "tangan_kanan", 99.99)
	check(worn.ok and p.equipment.tangan_kanan == "palu_tempa+1" and p.weapon_atk == atk0 + 7 and p.inventory.count("palu_tempa") == 0, "refine: a worn weapon is refined in place and hits harder (+7 ATK, tier 4)")
	check(Refine.attempt(p, "palu_tempa+1", "", 99.99).result == "blocked", "refine: a piece that is not in the bag cannot be refined from the bag")
	for lv in 3:
		var o := Refine.attempt(p, p.equipment.tangan_kanan, "tangan_kanan", 99.99)
		check(o.ok, "refine: worn palu +%d" % (lv + 2))
	check(p.equipment.tangan_kanan == "palu_tempa+4" and not Refine.attempt(p, "palu_tempa+4", "tangan_kanan", 99.99).ok, "refine: tier 4 stops being sure after +4")
	check(not p.equipment.has("tangan_kanan") and p.weapon_type == "dagger", "refine: a worn weapon that breaks leaves the hand empty and the starting blade back")
	# Worn armor stays on after a success, and DEF follows.
	p.keping = 100000
	p.inventory.add("zirah_ringan", 1)
	p.equip_item("zirah_ringan")
	var def0 := p.equip_def
	Refine.attempt(p, "zirah_ringan", "badan", 99.99)
	check(p.equipment.badan == "zirah_ringan+1" and p.equip_def == def0 + 1, "refine: worn armor +1 adds a point of DEF")


# --- Mbah Kumis: enchant ---------------------------------------------------------------------------

func _test_enchant() -> void:
	await _fresh()
	check(Enchant.slots() == 3 and Enchant.gem() == "permata_hijau" and Enchant.cost() == 15000 and Enchant.success_percent() == 85 and Enchant.remove_cost() == 5000, "enchant: 3 slots, Green Gem + 15.000, 85%, remove 5.000 (spec)")
	var total := 0
	for row: Array in Enchant.table():
		total += int(row[1])
	check(total == 100, "enchant: the bonus table adds up to 100%% (%d)" % total)
	for id in ["zirah_ringan", "mantel_merah", "sepatu_kulit", "cincin_rubi", "kalung_perlindungan"]:
		check(Enchant.can_enchant(id), "enchant: %s can be enchanted" % id)
	for id in ["belati_kuningan", "topi_kelana", "perisai_matahari", "red_potion"]:
		check(not Enchant.can_enchant(id), "enchant: %s cannot" % id)
	# Rolls follow the table.
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var seen := {}
	var values := {1: 0, 2: 0, 3: 0}
	var rare := 0
	for i in 20000:
		var t := Enchant.roll_token(rng)
		var key := t.rstrip("0123456789")
		seen[key] = int(seen.get(key, 0)) + 1
		if key in ItemDB.ENCHANT_STATS:
			values[int(t.substr(key.length()))] += 1
		else:
			rare += 1
	for stat in ["str", "agi", "vit", "int", "dex"]:
		check(absf(float(seen[stat]) / 200.0 - 18.0) < 1.5, "enchant: %s comes out about 18%% (%.1f)" % [stat, float(seen[stat]) / 200.0])
	check(absf(float(seen.luk) / 200.0 - 5.0) < 1.0, "enchant: LUK comes out about 5%% (%.1f)" % [float(seen.luk) / 200.0])
	check(absf(rare / 200.0 - 5.0) < 1.0 and seen.has("hp") and seen.has("aspd"), "enchant: the rare MaxHP or ASPD comes out about 5%% (%.1f)" % [rare / 200.0])
	var stat_total := float(values[1] + values[2] + values[3])
	check(absf(values[1] / stat_total - 0.6) < 0.03 and absf(values[2] / stat_total - 0.3) < 0.03 and absf(values[3] / stat_total - 0.1) < 0.03, "enchant: values are +1 60%%, +2 30%%, +3 10%% (%d/%d/%d)" % [values[1], values[2], values[3]])
	# Tries until the three slots are full.
	p.keping = 1000000
	p.inventory.add("permata_hijau", 30)
	p.inventory.add("zirah_ringan", 1)
	var id := "zirah_ringan"
	var dice := RandomNumberGenerator.new()
	dice.seed = 99
	var tries := 0
	var gems0 := p.inventory.count("permata_hijau")
	var keping0 := p.keping
	while Enchant.used(id).size() < 3 and tries < 30:
		var before := Enchant.used(id).size()
		var gems := p.inventory.count("permata_hijau")
		var out := Enchant.attempt(p, id, "", dice)
		tries += 1
		check(p.inventory.count("permata_hijau") == gems - 1, "enchant: every try uses one gem")
		if out.ok:
			id = out.id
			check(Enchant.used(id).size() == before + 1 and p.inventory.count(id) == 1 and p.inventory.count("zirah_ringan") == 0, "enchant: a success adds one bonus to the piece in the bag (%s)" % id)
		else:
			check(out.result == "fail" and Enchant.used(id).size() == before and p.inventory.count(id) == 1, "enchant: a failure loses the gem and keeps the piece and its bonuses")
	check(Enchant.used(id).size() == 3, "enchant: three slots fill up (%s after %d tries)" % [id, tries])
	check(p.keping == keping0 - tries * 15000 and p.inventory.count("permata_hijau") == gems0 - tries, "enchant: every try, won or lost, costs the gem and 15.000 Keping")
	var full := Enchant.attempt(p, id, "", dice)
	check(full.result == "blocked" and Enchant.blocker(p, id) == "semua slot pesona sudah terisi" and p.inventory.count("permata_hijau") == gems0 - tries, "enchant: a full item refuses a new enchant and spends nothing")
	# The bonuses are real.
	var forced := "mantel_merah#str2.hp3.aspd1"
	p.inventory.add(forced, 1)
	p.equip_item(forced)
	check(p.equipment.jubah == forced, "enchant: the enchanted cloak is worn")
	var str_worn := p.stat("str")
	var hp_worn := p.max_hp
	var asp_worn := p.aspd
	p.unequip_slot("jubah")
	check(p.stat("str") == str_worn - 2 and p.max_hp < hp_worn, "enchant: STR +2 and MaxHP +3% really apply while worn")
	check(is_equal_approx(p.aspd, asp_worn - 1.0), "enchant: ASPD +1 raises the attack speed (%.1f -> %.1f)" % [p.aspd, asp_worn])
	# A failed try keeps everything.
	var failing := RandomNumberGenerator.new()
	for sd in 400:
		var t := RandomNumberGenerator.new()
		t.seed = sd
		if t.randf() * 100.0 >= 85.0:
			failing.seed = sd
			break
	p.inventory.add("mantel_merah#vit1", 1)
	var before_gems := p.inventory.count("permata_hijau")
	var lost := Enchant.attempt(p, "mantel_merah#vit1", "", failing)
	check(lost.result == "fail" and p.inventory.count("mantel_merah#vit1") == 1 and p.inventory.count("permata_hijau") == before_gems - 1, "enchant: on a failed try the gem is lost but the item and old bonus stay")
	# Refine and old bonuses stay when one is added.
	p.inventory.add("zirah_ringan+3#dex1", 1)
	var wins := RandomNumberGenerator.new()
	for sd in 400:
		var t := RandomNumberGenerator.new()
		t.seed = sd
		if t.randf() * 100.0 < 85.0:
			wins.seed = sd
			break
	var kept := Enchant.attempt(p, "zirah_ringan+3#dex1", "", wins)
	check(kept.ok and ItemDB.refine_of(kept.id) == 3 and Enchant.used(kept.id).size() == 2 and Enchant.used(kept.id)[0] == "dex1", "enchant: refine and old bonuses stay when one is added (%s)" % kept.id)
	# Remove.
	p.keping = 4999
	check(Enchant.remove_blocker(p, kept.id).begins_with("Keping kurang"), "enchant: removing needs 5.000 Keping")
	p.keping = 20000
	var removed := Enchant.remove_all(p, kept.id)
	check(removed.ok and removed.id == "zirah_ringan+3" and p.keping == 15000 and p.inventory.count("zirah_ringan+3") == 1 and Enchant.used(removed.id).is_empty(), "enchant: removing clears every slot, keeps the refine and costs 5.000")
	check(not Enchant.remove_all(p, "zirah_ringan+3").ok and p.keping == 15000, "enchant: nothing to remove, nothing charged")
	# A worn piece.
	await _fresh()
	p.keping = 100000
	p.inventory.add("permata_hijau", 5)
	p.inventory.add("kalung_perlindungan", 1)
	p.equip_item("kalung_perlindungan")
	var o := Enchant.attempt(p, "kalung_perlindungan", "aksesori_1", wins)
	check(o.ok and p.equipment["aksesori_1"] == o.id and p.inventory.count("kalung_perlindungan") == 0, "enchant: a worn accessory is enchanted where it hangs (%s)" % p.equipment["aksesori_1"])
	check(Enchant.attempt(p, "kalung_perlindungan", "aksesori_1", wins).result == "blocked", "enchant: a stale id for a worn slot is refused")


# --- the windows of Dharu and Kumis ----------------------------------------------------------------

func _test_windows_of_dharu_and_kumis() -> void:
	await _fresh()
	p.keping = 200000
	p.inventory.add("bijih_bintang", 30)
	p.inventory.add("permata_hijau", 30)
	p.inventory.add("palu_tempa", 1)
	p.inventory.add("zirah_ringan+4", 1)
	p.inventory.add("belati_kuningan+7", 1)
	p.inventory.add("mantel_merah", 1)
	p.inventory.add("red_potion", 2)
	var d := _talk("dharu")
	d.pick(1)
	await _frames()
	var fw: ForgeWindow = hud.services().window("forge")
	check(fw.visible and Rect2(Vector2.ZERO, fw.get_viewport_rect().size).encloses(fw.get_global_rect()), "forge window: opens on screen")
	var ids: Array[String] = []
	for e in fw.picker.entries:
		ids.append(e.id)
	check("palu_tempa" in ids and "zirah_ringan+4" in ids and "belati_kuningan+7" in ids and not "red_potion" in ids, "forge window: lists the gear of the bag, no potions (%s)" % [ids])
	check(fw.forge_button.disabled and fw.name_label.text.begins_with("Pilih"), "forge window: Tempa waits for a pick")
	check(fw.select_id("belati_kuningan+7"), "forge window: a piece can be picked")
	check(fw.step_label.text == "+7  >  +8" and fw.chance_label.text == "60%" and fw.warning_box.visible and not fw.forge_button.disabled, "forge window: +7 > +8, 60%%, red warning past the safe limit (%s / %s)" % [fw.step_label.text, fw.chance_label.text])
	check(fw.warning_label.text.contains("hancur") and fw.cost_label.text.begins_with("50 Keping") and fw.material_label.text.contains("Bijih Bintang x1 (punya 30)"), "forge window: warns, shows 50 Keping and the ore")
	fw.select_id("zirah_ringan+4")
	check(fw.step_label.text == "+4  >  +5" and fw.chance_label.text == "60%" and fw.cost_label.text.begins_with("2.000"), "forge window: armor +4 > +5 at 60%, 2.000 Keping")
	fw.select_id("palu_tempa")
	check(fw.step_label.text == "+0  >  +1" and fw.chance_label.text == "100%" and not fw.warning_box.visible, "forge window: under the limit there is no warning and the odds are 100%")
	var out := fw.forge(99.9)
	check(out.ok and fw.picker.selected_entry.id == "palu_tempa+1" and fw.step_label.text == "+1  >  +2" and fw.result_label.text.begins_with("Berhasil"), "forge window: Tempa works and the window moves on to +2")
	fw.select_id("zirah_ringan+4")
	out = fw.forge(99.9)
	check(out.result == "fail" and fw.picker.selected_entry.is_empty() and fw.result_label.text.begins_with("Gagal") and p.inventory.count("zirah_ringan+4") == 0, "forge window: a failure past the limit breaks the piece and says so")
	fw.close()
	d = _talk("dharu")
	d.pick(2)
	var rw: RulesWindow = hud.services().window("rules")
	check(rw.visible and rw.lines.size() == 5, "rules window: shows the five lines of the spec")
	check(rw.lines[0].text == "Senjata tingkat 1" and rw.lines[4].text == "Zirah dan aksesori", "rules window: names the tiers")
	rw.close()
	hud.close_npc()
	# Kumis.
	d = _talk("kumis")
	d.pick(1)
	await _frames()
	var ew: EnchantWindow = hud.services().window("enchant")
	check(ew.visible and Rect2(Vector2.ZERO, ew.get_viewport_rect().size).encloses(ew.get_global_rect()), "enchant window: opens on screen")
	ids.clear()
	for e in ew.picker.entries:
		ids.append(e.id)
	check("mantel_merah" in ids and not "palu_tempa" in ids and not "red_potion" in ids, "enchant window: lists only body, cloak, shoe and accessory pieces (%s)" % [ids])
	check(ew.enchant_button.disabled and ew.remove_button.disabled, "enchant window: buttons wait for a pick")
	ew.select_id("mantel_merah")
	check(ew.slots_label.text == "Slot pesona: 0 dari 3 terisi" and ew.chip_labels.all(func(l: Label) -> bool: return l.text == "kosong") and not ew.enchant_button.disabled and ew.remove_button.disabled, "enchant window: three empty slots, Pesona ready, Hapus not (%s)" % ew.slots_label.text)
	check(ew.cost_label.text.contains("Permata Hijau x1 + 15.000 Keping") and ew.odds_label.text.contains("85%"), "enchant window: shows the cost and the 85% odds")
	var rows := 0
	for c in ew.get_children():
		if c is Label and c.name.begins_with("Row"):
			rows += 1
	check(rows == 7, "enchant window: lists the 7 rows of the bonus table (%d)" % rows)
	var win := RandomNumberGenerator.new()
	for sd in 400:
		var t := RandomNumberGenerator.new()
		t.seed = sd
		if t.randf() * 100.0 < 85.0:
			win.seed = sd
			break
	ew.rng = win
	var res := ew.enchant()
	check(res.ok and ew.slots_label.text == "Slot pesona: 1 dari 3 terisi" and ew.chip_labels[0].text != "kosong" and not ew.remove_button.disabled, "enchant window: a success fills a slot chip (%s)" % ew.chip_labels[0].text)
	for i in 40:
		if Enchant.used(ew.picker.selected_entry.id).size() < 3:
			ew.enchant()
	check(Enchant.used(ew.picker.selected_entry.id).size() == 3 and ew.enchant_button.disabled, "enchant window: with three slots filled, Pesona is off")
	var before := p.keping
	var rem := ew.remove_all()
	check(rem.ok and Enchant.used(ew.picker.selected_entry.id).is_empty() and p.keping == before - 5000 and ew.slots_label.text.begins_with("Slot pesona: 0"), "enchant window: Hapus pesona clears every slot for 5.000 Keping")
	ew.close()
	hud.close_npc()


# --- saves ------------------------------------------------------------------------------------

func _test_save_roundtrip() -> void:
	await _fresh()
	p.inventory.add("belati_kuningan+3#str2.hp3", 1)
	p.inventory.add("zirah_ringan+5", 1)
	p.equipment["jubah"] = "mantel_merah#int1.aspd1"
	p._apply_equipment()
	p.visited_maps.append("res://scenes/test/grassland_test.tscn")
	p.quest_skills_open = true
	var int_before := p.stat("int")
	SaveGame.write(p)
	await r._new_map(r.GRASSLAND)
	var q: Player = r.player
	check(q.inventory.count("belati_kuningan+3#str2.hp3") == 1 and q.inventory.count("zirah_ringan+5") == 1, "save: refined and enchanted items come back from a save")
	check(q.equipment.get("jubah", "") == "mantel_merah#int1.aspd1" and q.stat("int") == int_before, "save: a worn enchanted cloak comes back with its bonuses")
	check(q.quest_skills_open and "res://scenes/test/grassland_test.tscn" in q.visited_maps, "save: the opened quest skills and visited maps are kept")
	# A hand-edited save with a broken id loses just that item.
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.path))
	raw.inventory["zirah_ringan+zz"] = 1
	raw.inventory["nope+3"] = 2
	raw.inventory["zirah_ringan#zz9"] = 1
	var f := FileAccess.open(SaveGame.path, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	await r._new_map(r.GRASSLAND)
	q = r.player
	check(not q.inventory.items.has("zirah_ringan+zz") and not q.inventory.items.has("nope+3") and not q.inventory.items.has("zirah_ringan#zz9") and q.inventory.count("zirah_ringan+5") == 1, "save: broken item ids are dropped, good ones stay")
	# The storage file survives a bad file.
	var bad := FileAccess.open(STORAGE_TEST, FileAccess.WRITE)
	bad.store_string("{not json")
	bad.close()
	check(Storage.load_account().used_slots() == 0, "storage: a broken file loads as an empty storage")
