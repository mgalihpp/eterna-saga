extends RefCounted
## The design-page UI: the skill plan (requirements, points, quest skills, Terapkan/Batal/Reset),
## the hotbar (drop, swap, sets, cooldown, save), potions, and equipment. `r` is run_tests.gd.

var r: Object


func run(runner: Object) -> void:
	r = runner
	r._delete_save()
	await r._new_map(r.GRASSLAND)
	_test_skill_plan()
	await _test_hotbar()
	_test_potions()
	await _test_equipment()
	_test_windows()
	await _test_buff_bar()
	r._delete_save()
	await load("res://tests/ui_contrast_tests.gd").new().run(r)
	r._delete_save()
	await load("res://tests/title_tests.gd").new().run(r)


func check(ok: bool, what: String) -> void:
	r.check(ok, what)


func _test_skill_plan() -> void:
	var p: Player = r.player
	p.skill_levels.clear()
	p.skill_points = 9
	p.job = "fledgling"
	var child := ""
	var pre := ""
	var need := 0
	p.job = "vanguard"
	p.skill_points = 30
	for id in SkillDB.ids_for_job("vanguard"):
		var s := SkillDB.get_skill(id)
		if not s.quest and s.requires.size() == 1 and s.requires_any.is_empty() and s.requires[0].level <= 3 and SkillDB.get_skill(s.requires[0].skill).requires.is_empty() and SkillDB.get_skill(s.requires[0].skill).job == "vanguard":
			child = id
			pre = s.requires[0].skill
			need = s.requires[0].level
			break
	check(child != "", "skill plan: found a fledgling skill with one prerequisite (%s)" % child)
	var plan := SkillPlan.new(p)
	check(not plan.add(child), "skill plan: a skill whose prerequisite is not met cannot be planned")
	for i in need:
		plan.add(pre)
	check(plan.add(child) and plan.level(child) == 1 and p.skill_level(child) == 0, "skill plan: with the prerequisite planned the skill can be planned, nothing learned yet")
	check(not plan.can_remove(pre) and plan.can_remove(child), "skill plan: a point a planned skill needs cannot be taken back")
	check(plan.points_left() == 30 - need - 1, "skill plan: points left count the plan")
	plan.cancel()
	check(plan.total() == 0 and p.skill_points == 30 and p.skill_level(pre) == 0, "skill plan: Batal drops everything and spends nothing")
	for i in need:
		plan.add(pre)
	plan.add(child)
	check(plan.apply() == need + 1 and p.skill_level(child) == 1 and p.skill_level(pre) == need and p.skill_points == 30 - need - 1, "skill plan: Terapkan learns the plan and spends the points")
	p.skill_points = 0
	check(not plan.add(pre) and p.learn_blocker(pre).contains("skill point"), "skill plan: no points, no plan")
	p.skill_points = 3
	check(p.reset_skills() == need + 1 and p.skill_points == 3 + need + 1 and p.skill_level(child) == 0, "skill plan: Reset gives every point back")
	var quest := ""
	for id in SkillDB.ids_for_job("fledgling"):
		if SkillDB.get_skill(id).quest:
			quest = id
	if quest == "":
		for id in SkillDB.ids_for_job("vanguard"):
			if SkillDB.get_skill(id).quest:
				quest = id
				p.job = "vanguard"
	check(quest != "" and not p.learn_skill(quest) and p.learn_blocker(quest).contains("quest"), "skill plan: a quest skill takes no skill point")
	p.job = "fledgling"
	p.skill_levels.clear()


func _test_hotbar() -> void:
	var hud: Hud = r.map.hud
	var p: Player = r.player
	p.job = "vanguard"
	p.skill_levels["vg_ironfall_strike"] = 1
	check(hud.hotbar_drop(6, {"kind": "skill", "id": "vg_ironfall_strike"}) and hud.hotbar[6].skill == "vg_ironfall_strike", "hotbar: a learned active skill can be dropped on a slot")
	check(not hud.hotbar_drop(7, {"kind": "skill", "id": "ar_cinder_lance"}), "hotbar: a skill not learned is refused")
	check(not hud.hotbar_drop(7, {"kind": "item", "id": "bulbit_leaf"}) and hud.hotbar[7].is_empty(), "hotbar: an item that cannot be used is refused")
	check(hud.hotbar_drop(7, {"kind": "item", "id": "ramuan_hp_kecil"}) and hud.hotbar[7].item == "ramuan_hp_kecil", "hotbar: a potion can be dropped on a slot")
	check(hud.hotbar_drop(8, {"kind": "hotbar", "from": 7}) and hud.hotbar[8].item == "ramuan_hp_kecil" and hud.hotbar[7].is_empty(), "hotbar: dragging a slot onto another swaps them")
	hud.hotbar_clear(8)
	check(hud.hotbar[8].is_empty(), "hotbar: clearing a slot empties it")
	p.caster.cooldowns["vg_ironfall_strike"] = 1000.0
	var f := hud.cooldown_fraction("vg_ironfall_strike")
	check(f > 0.0 and f <= 1.0 and hud.cooldown_fraction("fl_basic_training") == 0.0, "hotbar: a skill on cooldown shows a fraction left, others none (%.2f)" % f)
	p.caster.cooldowns.clear()
	hud.select_hotbar_set(1)
	check(hud.set_index == 1 and hud.hotbar[0].is_empty(), "hotbar: set 2 starts empty")
	hud.hotbar_drop(0, {"kind": "item", "id": "ramuan_sp_kecil"})
	hud.next_hotbar_set()
	hud.select_hotbar_set(0)
	check(hud.hotbar[6].skill == "vg_ironfall_strike", "hotbar: switching back keeps set 1")
	p.hp = 1
	p.inventory.add("ramuan_hp_kecil", 2)
	hud.hotbar_drop(8, {"kind": "item", "id": "ramuan_hp_kecil"})
	var before: int = p.inventory.count("ramuan_hp_kecil")
	hud.hotbar_use(8)
	check(p.hp > 1 and p.inventory.count("ramuan_hp_kecil") == before - 1, "hotbar: using a potion slot drinks it")
	r.map.save_game()
	var saved := SaveGame.saved_hotbar()
	check(saved.size() == 4 and saved[0][6].get("skill", "") == "vg_ironfall_strike" and saved[1][0].get("item", "") == "ramuan_sp_kecil", "hotbar: all sets survive a save")
	await r._new_map(r.GRASSLAND)
	check(r.map.hud.hotbar_sets[1][0].get("item", "") == "ramuan_sp_kecil", "hotbar: and load again")
	r._delete_save()
	await r._new_map(r.GRASSLAND)


func _test_potions() -> void:
	var p: Player = r.player
	var cases := {"ramuan_hp_kecil": [50, 0], "ramuan_hp_sedang": [150, 0], "ramuan_hp_besar": [400, 0], "ramuan_sp_kecil": [0, 30], "ramuan_sp_sedang": [0, 80], "ramuan_sp_besar": [0, 200]}
	for id: String in cases:
		p.hp = 1
		p.sp = 0
		p.inventory.add(id)
		p.use_item(id)
		var want_hp := mini(1 + int(cases[id][0] * (1.0 + p.mod("potion_heal_pct") / 100.0)), p.max_hp)
		var want_sp := mini(cases[id][1], p.max_sp)
		check(p.hp == want_hp and p.sp == want_sp, "potion %s: HP %d (want %d), SP %d (want %d)" % [id, p.hp, want_hp, p.sp, want_sp])


func _test_equipment() -> void:
	var p: Player = r.player
	var atk0 := p.weapon_atk
	var def0 := p.def
	p.inventory.add("pedang_pejuang")
	check(p.equip_item("pedang_pejuang") and p.weapon_type == "sword_1h" and p.weapon_atk == 28 and p.inventory.count("pedang_pejuang") == 0, "equip: a sword sets the weapon and leaves the bag")
	p.inventory.add("buckler_kayu")
	p.equip_item("buckler_kayu")
	check(p.has_gear("shield") and p.def == def0 + 3, "equip: a shield gives the gear flag and DEF")
	p.inventory.add("pedang_besar")
	check(not p.equip_item("pedang_besar") or p.equipment.get("tangan_kanan") == "pedang_besar", "equip: a two-hander is handled")
	if p.equipment.get("tangan_kanan") != "pedang_besar":
		p.unequip_slot("tangan_kiri")
		check(p.equip_item("pedang_besar") and p.inventory.count("pedang_pejuang") == 1, "equip: a two-hander replaces the weapon once the left hand is free")
		p.inventory.add("buckler_kayu")
		check(not p.equip_item("buckler_kayu"), "equip: no shield beside a two-hander")
	map_save_roundtrip(p)
	p.unequip_slot("tangan_kanan")
	check(p.weapon_atk == atk0 and p.weapon_type == "dagger", "equip: taking the weapon off brings the starter blade back")
	p.inventory.add("cincin_rubi", 2)
	p.equip_item("cincin_rubi")
	p.equip_item("cincin_rubi")
	check(p.equipment.get("aksesori_1") == "cincin_rubi" and p.equipment.get("aksesori_2") == "cincin_rubi", "equip: two accessory slots")
	await r.process_frame


func map_save_roundtrip(p: Player) -> void:
	var before := p.equipment.duplicate()
	r.map.save_game()
	SaveGame.load_into(p)
	check(p.equipment == before, "equip: worn gear survives a save")


func _test_windows() -> void:
	var hud: Hud = r.map.hud
	hud.toggle_inventory()
	hud.toggle_equipment()
	hud.toggle_status()
	hud.toggle_skills()
	check(hud.inventory_win.visible and hud.equipment_win.visible and hud.status_win.visible and hud.skill_win.visible, "windows: Alt+E / Q / A / S open the four windows")
	hud.inventory_win.set_tab("equip")
	hud.inventory_win.sync()
	hud.inventory_win.set_tab("item")
	var w: UiWindow = hud.status_win
	var start := w.global_position
	w.move_to_screen_pos(start + Vector2(40, 30))
	check(w.global_position.is_equal_approx(start + Vector2(40, 30)), "windows: a window moves where it is dragged")
	for win: UiWindow in [hud.inventory_win, hud.equipment_win, hud.status_win, hud.skill_win]:
		win.close()


# --- buff / debuff row ------------------------------------------------------------------------------

func _test_buff_bar() -> void:
	var hud: Hud = r.map.hud
	var p: Player = r.player
	var bar: BuffBar = hud._buff_row
	p.buffs.clear()
	p.statuses.clear()
	p.pearls = 0
	hud._update_buffs()
	check(bar.visible_count() == 0 and bar.chip() == null, "buffs: nothing on, nothing shown")
	check(bar.global_position.x < 40.0 and bar.global_position.y > 80.0 and bar.global_position.y < 150.0, "buffs: the row sits under the portrait ring, top left (%s)" % bar.global_position)

	p.statuses["poison"] = 7.0
	p.add_buff(Buff.make("t_curse_atk", "Senjata rusak", {"atk_pct": -25.0}, 15.0, p, "debuff"))
	p.add_buff(Buff.make("t_haste", "Percepat", {"aspd_pct": 12.0, "move_pct": 8.0}, 42.0, p, "buff"))
	hud._update_buffs()
	check(bar.visible_count() == 3, "buffs: buff, debuff and ailment share one row")
	check(bar.cell(0).has_node("GreenMark") and bar.cell(1).has_node("RedMark") and bar.cell(2).has_node("RedMark"), "buffs: the buff comes first with a green mark, debuffs and ailments follow with a red one")
	var same_row := bar.cell(0).position.y == bar.cell(1).position.y and bar.cell(1).position.y == bar.cell(2).position.y
	check(same_row and bar.cell(1).position.x > bar.cell(0).position.x, "buffs: all icons sit on one line")
	var gc := ((bar.cell(0) as Panel).get_theme_stylebox("panel") as StyleBoxFlat).border_color
	var rc := ((bar.cell(1) as Panel).get_theme_stylebox("panel") as StyleBoxFlat).border_color
	check(gc.g > gc.r and rc.r > rc.g, "buffs: green frame for a buff, red frame for a debuff")
	check((bar.cell(0).get_node("Timer") as Label).text == "42s" and (bar.cell(2).get_node("Timer") as Label).text == "7s", "buffs: every icon shows its seconds left")
	check(bar.cell(2).get_node("Icon").texture != null, "buffs: the ailment uses a status icon")

	var shown: Array = []
	bar.tip_requested.connect(func(d: Dictionary, _o: Object) -> void: shown.append(d))
	bar.cell(0).mouse_entered.emit()
	var d0: Dictionary = shown.back()
	check(d0.title == "Percepat" and d0.body.contains("ASPD +12%") and d0.body.contains("Gerak +8%"), "buffs: the tooltip names the buff and its effect")
	check(str(d0.rows[0][1]) == "42 dtk", "buffs: the tooltip shows the time left (%s)" % str(d0.rows[0]))
	p.buffs["t_haste"].left = 41.0
	hud._update_buffs()
	check(str(shown.back().rows[0][1]) == "41 dtk", "buffs: an open tooltip follows the clock")
	bar.cell(0).mouse_exited.emit()

	# A pile: 14 buffs, 13 debuffs and all 10 ailments at once.
	p.buffs.clear()
	p.statuses.clear()
	for i in 14:
		p.add_buff(Buff.make("t_b%d" % i, "Buff %d" % i, {"atk_pct": float(i + 1)}, 20.0 + i, p, "buff"))
	for i in 13:
		p.add_buff(Buff.make("t_d%d" % i, "Debuff %d" % i, {"def_pct": -float(i + 1)}, 30.0 + i, p, "debuff"))
	for st in ["poison", "stun", "freeze", "stone", "sleep", "curse", "silence", "blind", "confuse", "bleed"]:
		p.statuses[st] = 9.0
	hud._update_buffs()
	check(bar.visible_count() == 10 and bar.overflow_count() == 27, "buffs: 37 effects show 10 icons and fold 27 into +27")
	check((bar.chip().get_node("Text") as Label).text == "+27", "buffs: the chip reads +N")
	var inside := true
	var overlap := false
	var rects: Array[Rect2] = []
	for i in bar.visible_count():
		rects.append(Rect2(bar.cell(i).position, bar.cell(i).size))
	rects.append(Rect2(bar.chip().position, bar.chip().size))
	for a in rects.size():
		inside = inside and rects[a].end.x <= bar.size.x + 0.01 and rects[a].end.y <= bar.size.y
		for b in range(a + 1, rects.size()):
			overlap = overlap or rects[a].intersects(rects[b])
	check(inside and not overlap, "buffs: a full pile stays inside its box and no icon overlaps another")
	shown.clear()
	bar.chip().mouse_entered.emit()
	var dm: Dictionary = shown.back()
	check(dm.title == "+27 lainnya" and dm.rows.size() == 27, "buffs: hovering +27 lists the 27 folded effects")
	check(str(dm.rows[0][0]).begins_with("Buff") and str(dm.rows.back()[0]).contains("debuff"), "buffs: the folded list keeps buffs before debuffs and marks debuffs")
	bar.chip().mouse_exited.emit()

	# 10 buffs and 12 debuffs: all the buffs show, the debuffs fold.
	p.buffs.clear()
	p.statuses.clear()
	for i in 10:
		p.add_buff(Buff.make("t_b%d" % i, "Buff %d" % i, {"atk_pct": 1.0}, 20.0, p, "buff"))
	for i in 12:
		p.add_buff(Buff.make("t_d%d" % i, "Debuff %d" % i, {"def_pct": -1.0}, 20.0, p, "debuff"))
	hud._update_buffs()
	check(bar.visible_count() == 10 and bar.overflow_count() == 12 and bar.cell(9).has_node("GreenMark"), "buffs: buffs take the visible slots first")

	# The pile shrinks: the fold disappears again.
	p.buffs.clear()
	p.add_buff(Buff.make("t_one", "Satu", {"atk_pct": 1.0}, 5.0, p, "buff"))
	hud._update_buffs()
	check(bar.visible_count() == 1 and bar.chip() == null, "buffs: the row shrinks back when effects end")
	p.buffs.clear()
	hud._update_buffs()
	await r.process_frame
