extends RefCounted
## Auto Serang: settings and their defaults, the AUTO button, Ctrl+A, target picking per mode and range,
## the Mossback skip, every stop rule, the manual pause, the kill count, a melee and a Strider hunt.

var t: SceneTree
var suite
var map: MovementMap
var p: Player
var auto: AutoAttack


func run(tree: SceneTree, s) -> void:
	t = tree
	suite = s
	AutoAttack.cfg_path = "user://test_auto_attack.cfg"
	_delete_cfg()
	await suite._new_map(suite.GRASSLAND, true)
	map = suite.map
	p = suite.player
	auto = map.hud.auto
	_test_defaults()
	_test_hud_parts()
	await _test_keys()
	_test_dock_press()
	_clear_monsters()
	_test_target_modes()
	_test_range()
	await _test_mossback()
	_test_stops()
	await _test_pause()
	await _test_stop_button_held()
	await _test_basic_attack_off()
	await _test_melee_hunt()
	await _test_strider_hunt()
	await _test_leaving_map()
	await _test_settings_saved()
	auto.turn_off()
	_delete_cfg()


func _delete_cfg() -> void:
	if FileAccess.file_exists(AutoAttack.cfg_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(AutoAttack.cfg_path))


func _clear_monsters() -> void:
	var sp := map.get_node_or_null("MonsterSpawner")
	if sp != null:
		sp.process_mode = Node.PROCESS_MODE_DISABLED
	for m in auto.alive_monsters():
		m.free()


func _monster(id: String, at: Vector2i, hp := -1) -> Monster:
	var m := MonsterSpawner.make(id)
	m.leash = 0
	m.aggressive = false
	map.add_unit(m, at)
	m.home = m.cell
	m.process_mode = Node.PROCESS_MODE_DISABLED
	if hp > 0:
		m.max_hp = maxi(m.max_hp, hp)
		m.hp = hp
	return m


func _free_alive() -> void:
	for m in auto.alive_monsters():
		m.free()


func _chat() -> String:
	return "\n".join(map.hud._log)


func _key(code: Key, ctrl := false, shift := false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	ev.ctrl_pressed = ctrl
	ev.shift_pressed = shift
	map._unhandled_input(ev)


func _test_defaults() -> void:
	var st := auto.settings
	suite.check(st.target_mode == "Terdekat" and auto.range_label() == "Seluruh peta" and st.center == "Titik mulai auto", "auto: defaults Terdekat, Seluruh peta, centre Titik mulai auto")
	suite.check(int(st.stop_hp) == 20 and int(st.hp_potion) == 50 and int(st.sp_potion) == 30 and st.skip_boss and st.stop_on_mvp and st.stop_on_weight and st.stop_on_ammo, "auto: Aman defaults (potions 50/30, stop below 20%, every stop rule on)")
	suite.check(st.basic_attack and int(st.skill_set) == 2 and st.min_sp_on and int(st.min_sp) == 20 and st.rebuff and st.switch_target, "auto: Skill defaults (basic attack on, set 2, SP above 20%, rebuff, switch target)")
	suite.check(st.loot_mode == "Semua" and st.stop_loot_weight and st.rare_first, "auto: Loot defaults (Semua, stop at 80%, rare first)")
	var ids := auto.map_monster_ids()
	suite.check(ids.has("bulbit") and ids.has("mossback") and ids.size() >= 5, "auto: the list holds every monster of Padang Embun %s" % [ids])
	suite.check(not auto.hunted("mossback") and auto.hunted("bulbit") and auto.hunted("chirpkin"), "auto: Mossback (mini boss) is unchecked by default, the rest checked")
	suite.check(auto.state == "off" and auto.chip_parts().is_empty(), "auto: starts off with no chip")


func _test_hud_parts() -> void:
	var hud := map.hud
	var dock := hud.auto_dock
	suite.check(dock.is_visible_in_tree() and dock.size == Vector2(62, 62), "auto: the AUTO button is on the HUD, 62x62")
	suite.check(is_equal_approx(dock.position.x, hud._hotbar_panel.position.x + 452 + 6) and is_equal_approx(dock.position.y, hud._hotbar_panel.position.y), "auto: the AUTO button sits 6 px right of the hotbar, same top")
	suite.check(hud.over_ui(dock.get_global_rect().get_center()), "auto: a click on the AUTO button belongs to the UI")
	var win := hud.auto_win
	suite.check(win.tabs.size() == 5 and (win.tabs[0] as AutoWindow.AutoTab).title == "Target" and (win.tabs[4] as AutoWindow.AutoTab).title == "Loot", "auto: the window has the five tabs Target, Jangkauan, Skill, Aman, Loot")
	suite.check(win.size == Vector2(360, 420), "auto: the window is 360x420")
	for i in 5:
		win.select_tab(i)
		suite.check(win.page.get_child_count() > 3, "auto: tab %d builds its page" % i)
	win.select_tab(0)


## The AUTO button acts on the press: a release that never arrives must not eat the click.
func _test_dock_press() -> void:
	var dock := map.hud.auto_dock
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = Vector2(31, 31)
	dock._gui_input(ev)
	suite.check(auto.state == "on", "auto: a press on the AUTO button turns it on, no release needed")
	dock._gui_input(ev)
	suite.check(auto.state == "off", "auto: a second press on the AUTO button turns it off")
	ev.position = dock._gear_rect().get_center()
	dock._gui_input(ev)
	suite.check(map.hud.auto_win.visible and auto.state == "off", "auto: a press on the gear opens the window and leaves auto as it is")
	map.hud.auto_win.close()
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	dock._gui_input(right)
	suite.check(map.hud.auto_win.visible, "auto: a right click on the AUTO button opens the window")
	map.hud.auto_win.close()


func _test_keys() -> void:
	map.hud._log.clear()
	_key(KEY_A, true)
	suite.check(auto.state == "on", "auto: Ctrl+A turns Auto Serang on")
	suite.check(_chat().contains("Auto Serang nyala: Terdekat, seluruh peta."), "auto: chat says Auto Serang nyala: Terdekat, seluruh peta.")
	var parts := auto.chip_parts()
	suite.check(parts.size() == 5 and parts[0] == "Auto" and parts[1] == "Terdekat" and parts[2] == "Seluruh peta" and parts[3] == "0 kill" and parts[4] == "00:00", "auto: chip shows Auto, Terdekat, Seluruh peta, 0 kill, 00:00 %s" % [parts])
	suite.check(map.hud.auto_dock.face_state() == "on" and map.hud.auto_dock._spinner.visible, "auto: the button shows the on face with the turning ring")
	suite.check(not map.hud.status_win.visible, "auto: Ctrl+A does not open the status window (plain A does)")
	_key(KEY_A, true)
	suite.check(auto.state == "off" and _chat().contains("Auto Serang mati."), "auto: Ctrl+A again turns it off: Auto Serang mati.")
	_key(KEY_A, true, true)
	suite.check(map.hud.auto_win.visible, "auto: Ctrl+Shift+A opens the Auto Serang window")
	map.hud.escape()
	suite.check(not map.hud.auto_win.visible, "auto: Esc closes the window")
	await t.process_frame


func _test_target_modes() -> void:
	p.teleport_to(Vector2i(10, 10))
	var near := _monster("bulbit", Vector2i(12, 10), 40)
	var weak := _monster("fluffle", Vector2i(15, 10), 5)
	var high := _monster("pebbloc", Vector2i(16, 12), 200)
	auto.settings.target_mode = "Terdekat"
	suite.check(auto.pick_target() == near, "auto: Terdekat picks the nearest monster")
	auto.settings.target_mode = "HP terkecil"
	suite.check(auto.pick_target() == weak, "auto: HP terkecil picks the one with the least HP")
	auto.settings.target_mode = "Level tertinggi"
	suite.check(auto.pick_target() == high, "auto: Level tertinggi picks the highest level")
	auto.settings.target_mode = "Terdekat"
	auto.monsters["bulbit"] = false
	suite.check(auto.pick_target() == weak and auto.skip_reason(near) == "gak dicentang", "auto: an unchecked monster is left alone")
	auto.monsters["bulbit"] = true
	# A monster hitting the player comes first.
	high.target = p
	suite.check(auto.pick_target() == high, "auto: the monster attacking you comes first (Dahulukan monster yang nyerang lo)")
	auto.settings.retaliate_first = false
	suite.check(auto.pick_target() == near, "auto: with retaliate off the nearest comes first again")
	auto.settings.retaliate_first = true
	high.target = null
	_free_alive()


func _test_range() -> void:
	p.teleport_to(Vector2i(10, 10))
	auto.start()
	auto.center = Vector2i(10, 10)
	auto.settings.range = 0
	var out := _monster("bulbit", Vector2i(17, 10))
	suite.check(auto.range_chip_text() == "5 petak dari titik mulai", "auto: chip range text 5 petak dari titik mulai")
	suite.check(auto.pick_target() == null, "auto: a monster 7 tiles away is outside a 5 tile range")
	var inside := _monster("fluffle", Vector2i(13, 12))
	suite.check(auto.pick_target() == inside, "auto: a monster 3.6 tiles away is inside a 5 tile range")
	auto.settings.range = 1
	suite.check(auto.pick_target() == inside and auto.in_hunt_range(out.cell), "auto: 10 tiles reaches both")
	# Centre = the player: the range moves along.
	auto.settings.center = "Ikut karakter"
	p.teleport_to(Vector2i(20, 10))
	suite.check(auto.range_center() == Vector2i(20, 10) and auto.range_chip_text() == "10 petak dari karakter", "auto: Ikut karakter moves the range with the player")
	auto.settings.center = "Titik mulai auto"
	auto.settings.range = 5
	suite.check(auto.in_hunt_range(Vector2i(29, 29)) and auto.range_chip_text() == "Seluruh peta", "auto: Seluruh peta reaches every tile")
	auto.turn_off()
	_free_alive()


func _test_mossback() -> void:
	p.teleport_to(Vector2i(10, 10))
	var boss := _monster("mossback", Vector2i(11, 10))
	var other := _monster("bulbit", Vector2i(16, 10))
	suite.check(auto.skip_reason(boss) == "bos kecil" and auto.pick_target() == other, "auto: Mossback is skipped (bos kecil) even when it is the nearest")
	boss.target = p
	suite.check(auto.pick_target() == boss, "auto: a Mossback hitting you is fought back (Bales dulu), though Lewati bos is on")
	auto.settings.retaliate_first = false
	suite.check(auto.pick_target() == other, "auto: without Bales dulu a hitting Mossback is still skipped")
	auto.settings.retaliate_first = true
	boss.target = null
	auto.monsters["mossback"] = true
	suite.check(auto.skip_reason(boss) == "" and auto.pick_target() == boss, "auto: ticking Mossback by hand beats Lewati bos")
	auto.monsters["mossback"] = false
	suite.check(not AutoAttack.is_mvp(boss) and auto.stop_check().key == "", "auto: Mossback is no MVP: it does not stop auto")
	auto.settings.skip_boss = false
	auto.monsters["mossback"] = true
	suite.check(auto.pick_target() == boss, "auto: with Lewati bos off and Mossback checked it is hunted")
	auto.settings.skip_boss = true
	auto.monsters["mossback"] = false
	map.hud._log.clear()
	auto.start()
	# The camera follows the player a frame later; only monsters on screen are announced.
	for i in 3:
		await t.process_frame
	auto._announce_skips()
	suite.check(_chat().contains("Mossback dilewati auto (bos kecil)."), "auto: chat says Mossback dilewati auto (bos kecil).")
	# Clicking the boss while auto runs makes it the target at once, with no skip message.
	map.hud._log.clear()
	auto._announced.clear()
	auto.focus_on(boss)
	suite.check(auto.state == "on" and auto.target == boss and auto.pick_target() == boss and auto.skip_reason(boss) == "", "auto: clicking Mossback while auto runs focuses it, even unchecked")
	auto._announce_skips()
	suite.check(not _chat().contains("Mossback dilewati"), "auto: a focused Mossback is not announced as skipped")
	auto.manual_input()
	suite.check(auto.focus == null and auto.skip_reason(boss) == "bos kecil", "auto: a click elsewhere drops the focus")
	# A boss ticked by hand is not announced as skipped.
	auto.monsters["mossback"] = true
	auto._announced.clear()
	map.hud._log.clear()
	auto._announce_skips()
	suite.check(not _chat().contains("dilewati"), "auto: a ticked Mossback is not announced as skipped")
	auto.monsters["mossback"] = false
	auto.turn_off()
	_free_alive()


func _test_stops() -> void:
	p.teleport_to(Vector2i(10, 10))
	p.inventory.items = {}
	p.hp = p.max_hp
	auto.start()
	# HP below 20% with no potion.
	p.hp = int(p.max_hp * 0.15)
	map.hud._log.clear()
	auto._process(0.016)
	suite.check(auto.state == "stopped" and auto.reason == "HP di bawah 20%", "auto: HP below 20%% with no potion stops auto (%s)" % auto.reason)
	suite.check(_chat().contains("Auto Serang berhenti: HP di bawah 20%."), "auto: chat says Auto Serang berhenti: HP di bawah 20%.")
	suite.check(auto.chip_parts() == ["Auto berhenti", "HP di bawah 20%", "klik AUTO buat lanjut"], "auto: the chip shows the stop reason %s" % [auto.chip_parts()])
	suite.check(map.hud.auto_dock.face_state() == "stopped", "auto: the button shows the stopped face")
	# With potions it drinks instead.
	p.inventory.add("red_potion", 3)
	auto.start()
	auto._process(0.016)
	suite.check(auto.state == "on" and p.inventory.count("red_potion") == 2, "auto: with red potions it drinks one and keeps going")
	auto.turn_off()
	p.hp = p.max_hp
	# Weight 90% or more.
	p.inventory.items = {}
	auto.start()
	var heavy := ""
	for id: String in ItemDB.all_ids():
		if int(ItemDB.get_item(id).get("weight", 0)) >= 10 and str(ItemDB.get_item(id).get("type", "")) != "card":
			heavy = id
			break
	var tries := 0
	while auto.weight_pct() < 90 and heavy != "" and tries < 500:
		p.inventory.add(heavy, 10)
		tries += 1
	var w := auto.weight_pct()
	auto._process(0.016)
	suite.check(auto.state == "stopped" and auto.reason == "Berat udah %d%%" % w, "auto: weight %d%% stops auto (%s)" % [w, auto.reason])
	p.inventory.items = {}
	# Ammo: a Strider with a bow and no arrows.
	p.job = "strider"
	p.equipment = {}
	p.equip_job_weapon()
	auto.start()
	auto._process(0.016)
	suite.check(auto.uses_arrows() and auto.state == "stopped" and auto.reason == "Panah atau peluru habis", "auto: a Strider with no arrows stops (%s)" % auto.reason)
	p.inventory.add("arrow", 50)
	auto.start()
	auto._process(0.016)
	suite.check(auto.state == "on", "auto: with arrows in the bag the Strider keeps going")
	auto.settings.stop_on_ammo = false
	p.inventory.remove("arrow", 50)
	auto._process(0.016)
	suite.check(auto.state == "on", "auto: with the ammo rule off it keeps going")
	auto.settings.stop_on_ammo = true
	auto.turn_off()
	p.job = "vanguard"
	p.equipment = {}
	p.equip_job_weapon()
	p.inventory.items = {}


func _test_pause() -> void:
	p.hp = p.max_hp
	auto.start()
	auto.manual_input()
	suite.check(auto.state == "paused" and auto.chip_parts()[0] == "Jeda" and auto.chip_parts()[2] == "lanjut lagi 3 detik", "auto: a manual click pauses auto with a 3 s countdown %s" % [auto.chip_parts()])
	suite.check(map.hud.auto_dock.face_state() == "paused", "auto: the button shows the paused face")
	auto._process(1.5)
	auto._process(1.6)
	suite.check(auto.state == "on", "auto: auto goes on again after 3 s")
	# A real click on the ground pauses it too.
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = map.get_global_transform_with_canvas() * map.cell_to_world(p.cell + Vector2i(1, 0))
	map._unhandled_input(ev)
	var up := ev.duplicate() as InputEventMouseButton
	up.pressed = false
	map._unhandled_input(up)
	suite.check(auto.state == "paused", "auto: a click on the ground pauses auto")
	auto.turn_off()
	await t.process_frame


## Stop Auto keeps working when the window changes under a held click (a potion drunk in a fight).
func _test_stop_button_held() -> void:
	var win := map.hud.auto_win
	win.open()
	p.inventory.add("red_potion", 5)
	auto.start()
	await t.process_frame
	var b := win._main_btn
	suite.check(win._main_label.text == "Stop Auto", "auto: the window's main button reads Stop Auto while on")
	var at := b.get_global_rect().get_center() * t.root.get_final_transform().get_scale()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		if down:
			# Something on the page changes while the button is held.
			p.inventory.remove("red_potion", 1)
			auto.changed.emit()
			for i in 3:
				await t.process_frame
			suite.check(is_instance_valid(b) and win._main_btn == b, "auto: the Stop Auto button is not rebuilt while it is held")
	await t.process_frame
	suite.check(auto.state == "off" and win._main_label.text == "Mulai Auto", "auto: Stop Auto stops it even when the bag changed mid-click")
	await t.process_frame
	suite.check(win.page.get_child_count() > 3, "auto: the page is rebuilt after the click")
	win.close()
	p.inventory.items = {}


func _test_basic_attack_off() -> void:
	p.teleport_to(Vector2i(10, 10))
	var m := _monster("bulbit", Vector2i(11, 10), 9999)
	auto.settings.basic_attack = false
	auto.start()
	for i in 30:
		await t.process_frame
	suite.check(not p.can_swing() and m.hp == 9999, "auto: with Serangan biasa off the player does not swing")
	auto.settings.basic_attack = true
	auto.turn_off()
	suite.check(p.can_swing(), "auto: turning auto off gives the swing back")
	_free_alive()


## Lets auto run until the monster dies (or time runs out).
func _hunt_until_dead(m: Monster, seconds: float) -> bool:
	var left := seconds
	while left > 0.0 and is_instance_valid(m) and not m.dead:
		await t.process_frame
		left -= t.root.get_process_delta_time() if t.root.get_process_delta_time() > 0.0 else 0.016
	return not is_instance_valid(m) or m.dead


func _test_melee_hunt() -> void:
	p.hp = p.max_hp
	p.teleport_to(Vector2i(10, 10))
	var m := _monster("bulbit", Vector2i(14, 11), 30)
	m.process_mode = Node.PROCESS_MODE_INHERIT
	auto.start()
	var dead := await _hunt_until_dead(m, 20.0)
	suite.check(dead, "auto: a Vanguard walks up and kills the bulbit on its own")
	for i in 3:
		await t.process_frame
	suite.check(auto.kills == 1 and auto.chip_parts()[3] == "1 kill", "auto: the kill count goes up (%s)" % [auto.chip_parts()])
	auto.turn_off()
	_free_alive()


func _test_strider_hunt() -> void:
	p.hp = p.max_hp
	p.job = "strider"
	p.equipment = {}
	p.equip_job_weapon()
	p.inventory.add("arrow", 30)
	p.teleport_to(Vector2i(10, 10))
	# The bulbit stands still (it would walk up when hit): the check is how far the Strider itself goes.
	var m := _monster("bulbit", Vector2i(21, 10), 30)
	auto.start()
	var closest := 99.0
	var left := 20.0
	while left > 0.0 and is_instance_valid(m) and not m.dead:
		await t.process_frame
		left -= 0.016
		if is_instance_valid(m):
			closest = minf(closest, Vector2(m.cell - p.cell).length())
	suite.check(not is_instance_valid(m) or m.dead, "auto: a Strider kills the bulbit with the bow")
	suite.check(closest >= 5.0, "auto: the Strider walks in only to bow range and shoots from there (closest %.1f tiles)" % closest)
	suite.check(p.inventory.count("arrow") > 0 and auto.state == "on", "auto: arrows in the bag keep the Strider hunting")
	auto.turn_off()
	p.job = "vanguard"
	p.equipment = {}
	p.equip_job_weapon()
	p.inventory.items = {}
	_free_alive()


func _test_leaving_map() -> void:
	auto.start()
	auto.leaving_map()
	suite.check(AutoAttack.carried_stop == "map_change", "auto: leaving the map with auto on remembers why")
	var next := AutoAttack.new()
	map.add_child(next)
	next.setup(map)
	suite.check(next.state == "stopped" and next.reason == "Pindah map" and AutoAttack.carried_stop == "", "auto: on the next map auto shows stopped: Pindah map")
	next.free()
	auto.turn_off()
	await t.process_frame


func _test_settings_saved() -> void:
	auto.set_value("target_mode", "Level tertinggi")
	auto.set_value("range", 1)
	auto.set_hunted("bulbit", false)
	var again := AutoAttack.new()
	map.add_child(again)
	again.setup(map)
	suite.check(again.settings.target_mode == "Level tertinggi" and again.range_label() == "10 petak" and not again.hunted("bulbit"), "auto: settings and the monster list are kept")
	again.reset()
	suite.check(again.settings.target_mode == "Terdekat" and again.hunted("bulbit") and not again.hunted("mossback"), "auto: Atur ulang brings back every default")
	again.free()
	auto.reset()
	await t.process_frame
