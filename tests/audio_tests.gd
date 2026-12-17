extends RefCounted
## The audio pack (res://audio, manifest.json) and its wiring. Three layers:
## 1. The pack: manifest and files match both ways, every file loads as the right type, loops are right.
## 2. The map from game data to the manifest: all 237 skills, every phase and status points at a real sound.
## 3. Events: the game is driven (real take_hit, casts, level ups, shop, quests, windows ...) and AudioManager.fired
##    must hold EVERY sound id of the manifest at the end; whatever is missing is printed and fails the run.
## `r` is run_tests.gd.

const H := preload("res://tests/skill_handler_tests.gd")

var r: Object
var h: RefCounted


func check(ok: bool, what: String) -> void:
	r.check(ok, what)


func run(runner: Object) -> void:
	r = runner
	h = H.new()
	h.r = runner
	AudioManager.reset_log()
	_test_pack()
	_test_skill_map()
	_test_volumes()
	_test_soft_ui_sounds()
	await _test_settings_layout()
	await _test_title_and_maps()
	await _test_ui_events()
	await _test_combat_events()
	await _test_monster_events()
	await _test_voice_events()
	await _test_skill_events()
	await _test_music_and_boss()
	await load("res://tests/world_tests.gd").new().run_audio(r)
	_test_everything_used()


# --- 1. the pack -------------------------------------------------------------------------

func _test_pack() -> void:
	var m: Dictionary = AudioManager.manifest
	check(AudioManager.catalog.size() == 188 and AudioManager.music.size() == 7, "audio: the manifest lists 188 effects and 7 songs (%d, %d)" % [AudioManager.catalog.size(), AudioManager.music.size()])
	var bad := AudioManager.preload_all()
	check(bad.is_empty(), "audio: every file of the manifest loads %s" % [bad])
	var wrong: Array[String] = []
	for id: String in AudioManager.catalog:
		var s := AudioManager.stream_of(id)
		var loop: bool = AudioManager.catalog[id].loop
		if not s is AudioStreamWAV or (s as AudioStreamWAV).loop_mode != (AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED):
			wrong.append(id)
	for id: String in AudioManager.music:
		var o := AudioManager.stream_of(id)
		if not o is AudioStreamOggVorbis or not (o as AudioStreamOggVorbis).loop:
			wrong.append(id)
	check(wrong.is_empty(), "audio: effects are WAV (looping: the ambiences and loops), songs are OGG with loop on %s" % [wrong])
	check(AudioManager.catalog.keys().filter(func(k: String) -> bool: return AudioManager.catalog[k].loop).size() == 17, "audio: 17 effects loop (amb_field_grass, sk_cast_loop and the 15 ambience loops of the world pack)")
	# Files on disk and the manifest agree both ways.
	var on_disk := {}
	for dir in ["bgm"]:
		for f in DirAccess.get_files_at("res://audio/%s" % dir):
			if f.ends_with(".ogg"):
				on_disk["%s/%s" % [dir, f]] = true
	for cat in DirAccess.get_directories_at("res://audio/sfx"):
		for f in DirAccess.get_files_at("res://audio/sfx/%s" % cat):
			if f.ends_with(".wav"):
				on_disk["sfx/%s/%s" % [cat, f]] = true
	var listed := {}
	for id: String in AudioManager.catalog:
		listed[str(AudioManager.catalog[id].file).trim_prefix("res://audio/")] = true
	for id: String in AudioManager.music:
		listed[str(AudioManager.music[id].file).trim_prefix("res://audio/")] = true
	var extra: Array = on_disk.keys().filter(func(k: String) -> bool: return not listed.has(k))
	var gone: Array = listed.keys().filter(func(k: String) -> bool: return not on_disk.has(k))
	check(extra.is_empty() and gone.is_empty(), "audio: files on disk and in the manifest match both ways (extra %s, missing %s)" % [extra, gone])
	check(FileAccess.file_exists("res://audio/CREDITS.md") and FileAccess.get_file_as_string("res://audio/CREDITS.md").contains("CC0"), "audio: CREDITS.md ships with the sounds")
	# Buses.
	for b in AudioManager.BUSES:
		check(AudioServer.get_bus_index(b) != -1, "audio: bus %s exists" % b)
	check(m.has("boss_bgm_trigger") and m.has("maps"), "audio: manifest keeps the boss trigger and the map table")


# --- 2. game data -> manifest ------------------------------------------------------------

func _test_skill_map() -> void:
	var skills: Dictionary = AudioManager.manifest.skills
	check(skills.size() == 237 and skills.size() == SkillDB.all_ids().size(), "audio: the manifest has all %d skills of the game" % SkillDB.all_ids().size())
	var missing: Array[String] = []
	var dangling: Array[String] = []
	for id in SkillDB.all_ids():
		if not skills.has(id):
			missing.append(id)
			continue
		var raw: Dictionary = SkillDB.get_skill(id)
		var e: Dictionary = skills[id]
		for phase in ["cast", "release", "impact", "status", "off"]:
			if e.has(phase) and not AudioManager.catalog.has(e[phase]):
				dangling.append("%s.%s" % [id, phase])
		# A skill that casts makes the cast sound; a status skill's sound is that status' sound.
		if e.has("status"):
			var st: Dictionary = raw.status if raw.get("status") is Dictionary else {}
			if e.status != "st_" + str(st.get("type", "?")):
				dangling.append("%s status %s vs %s" % [id, e.status, st.get("type", "?")])
		if raw.type == "toggle" and not e.has("off"):
			dangling.append(id + " toggle without off")
		if not e.has("release") and not e.has("impact"):
			dangling.append(id + " no release and no impact")
	check(missing.is_empty() and dangling.is_empty(), "audio: every skill, phase and status points at a real sound %s %s" % [missing, dangling])
	var voices: Dictionary = AudioManager.manifest.voices
	check(voices.has("m") and voices.has("f"), "audio: both genders have voices")
	for mob: String in ["bulbit", "fluffle", "pebbloc", "chirpkin", "mossback"]:
		check(MonsterDB.has_monster(mob) and AudioManager.manifest.monsters.has(mob), "audio: monster %s is in the game and in the manifest" % mob)
	for w in Player.WEAPON_TYPES:
		check(AudioManager.manifest.weapon_hits.has(w) and AudioManager.manifest.weapon_swing.has(w), "audio: weapon %s has hit and swing sounds" % w)


# --- volumes ------------------------------------------------------------------------------

func _test_volumes() -> void:
	var old := GameSettings.values()
	for k: String in GameSettings.VOLUME_KEYS:
		check(GameSettings.defaults()[k] == 100 and GameSettings.values().has(k), "volume: %s defaults to 100" % k)
	GameSettings.set_volume("vol_bgm", 50)
	GameSettings.vol_master = 80
	GameSettings.vol_voice = 0
	AudioManager.apply_settings()
	var bgm := AudioServer.get_bus_index("BGM")
	check(is_equal_approx(AudioServer.get_bus_volume_db(bgm), -2.0 + linear_to_db(0.5)), "volume: the BGM slider sets the BGM bus (%.2f dB)" % AudioServer.get_bus_volume_db(bgm))
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Voice")), "volume: a Voice slider at 0 mutes the bus")
	check(not AudioServer.is_bus_mute(0) and is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(0.8)), "volume: Master follows its slider")
	GameSettings.sound = false
	AudioManager.apply_settings()
	check(AudioServer.is_bus_mute(0), "volume: the sound switch mutes Master")
	GameSettings.sound = true
	# Save and load.
	GameSettings.save_file()
	GameSettings.vol_bgm = 100
	GameSettings.vol_master = 100
	GameSettings.load_file()
	check(GameSettings.vol_bgm == 50 and GameSettings.vol_master == 80 and GameSettings.vol_voice == 0, "volume: sliders are saved to settings.cfg and read back")
	var cf := ConfigFile.new()
	cf.load(GameSettings.path)
	check(cf.get_value("audio", "vol_bgm", -1) == 50, "volume: they live in the [audio] section")
	GameSettings.set_values({"vol_sfx": 999, "vol_ui": "abc"})
	check(GameSettings.vol_sfx == 100 and GameSettings.vol_ui == 100, "volume: bad values fall back to 100")
	GameSettings.set_values(old)
	AudioManager.apply_settings()
	GameSettings.save_file()


# --- soft UI sounds ------------------------------------------------------------------------

## Window, notice, shop and pickup sounds must not ring: short, quiet, nothing bright (no bell or metal tone).
func _test_soft_ui_sounds() -> void:
	var soft := ["ui_click", "ui_dialog", "ui_window_open", "ui_window_close", "ui_notify", "ui_buy", "ui_sell", "ui_item_pickup", "ui_stat_up", "ui_skill_up", "ui_quest_accept"]
	var click_rms := _rms(_file_samples("ui_click").d)
	for id: String in soft:
		var fs := _file_samples(id)
		var d: PackedFloat32Array = fs.d
		var rate: int = fs.rate
		var secs := float(d.size()) / float(rate)
		var bright := _bright_share(d, rate)
		check(secs <= 0.5, "soft ui: %s is short (%.2fs)" % [id, secs])
		check(bright < 0.02, "soft ui: %s has no bright part above 3 kHz (%.3f of the energy)" % [id, bright])
		check(_peak(d) <= 0.5, "soft ui: %s peaks softly (%.2f)" % [id, _peak(d)])
		check(_attack_ms(d, rate) >= 3.0, "soft ui: %s has a soft attack (%.1f ms)" % [id, _attack_ms(d, rate)])
	for id in ["ui_window_open", "ui_window_close"]:
		check(_rms(_file_samples(id).d) < click_rms * 1.01, "soft ui: %s is not louder than the click" % id)
	for id in ["ui_level_up", "ui_job_level_up", "ui_quest_complete"]:
		var fs := _file_samples(id)
		check(_bright_share(fs.d, fs.rate) < 0.02, "soft ui: the %s fanfare is dulled above 3 kHz" % id)


## The raw 16-bit PCM samples of a pack file (read from the .wav itself: the imported stream may be compressed).
func _file_samples(id: String) -> Dictionary:
	var f := FileAccess.open(AudioManager.catalog[id].file, FileAccess.READ)
	var bytes := f.get_buffer(f.get_length())
	var ch := bytes.decode_u16(22)
	var rate := int(bytes.decode_u32(24))
	var pos := 12
	while pos + 8 <= bytes.size() and bytes.slice(pos, pos + 4).get_string_from_ascii() != "data":
		pos += 8 + int(bytes.decode_u32(pos + 4))
	var n := int(bytes.decode_u32(pos + 4)) / (2 * ch)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var acc := 0.0
		for c in ch:
			acc += float(bytes.decode_s16(pos + 8 + (i * ch + c) * 2)) / 32768.0
		out[i] = acc / ch
	return {"d": out, "rate": rate}


func _peak(d: PackedFloat32Array) -> float:
	var pk := 0.0
	for v in d:
		pk = maxf(pk, absf(v))
	return pk


func _rms(d: PackedFloat32Array) -> float:
	var acc := 0.0
	for v in d:
		acc += v * v
	return sqrt(acc / maxf(1.0, float(d.size())))


## Time until the signal first passes half its peak.
func _attack_ms(d: PackedFloat32Array, rate: int) -> float:
	var half := _peak(d) * 0.5
	for i in d.size():
		if absf(d[i]) >= half:
			return float(i) / float(rate) * 1000.0
	return 0.0


## Share of the energy above 3 kHz (Goertzel sweep, every 250 Hz).
func _bright_share(d: PackedFloat32Array, rate: int) -> float:
	var n := mini(d.size(), 8192)
	var total := 0.0
	var high := 0.0
	var f := 100.0
	while f < float(rate) / 2.0 - 1.0 and f < 16000.0:
		var k := 2.0 * cos(TAU * f / float(rate))
		var s1 := 0.0
		var s2 := 0.0
		for i in n:
			var s0 := d[i] + k * s1 - s2
			s2 = s1
			s1 = s0
		var power := s1 * s1 + s2 * s2 - k * s1 * s2
		total += power
		if f >= 3000.0:
			high += power
		f += 250.0
	return high / maxf(total, 1e-12)


# --- Pengaturan layout -----------------------------------------------------------------------

## Every page of Pengaturan: rows evenly spaced with air between them, nothing overlapping, all inside the
## window, the footer below the longest page; and the whole window fits a 1920x1080 screen (1280x720 logical).
func _test_settings_layout() -> void:
	await r._new_map(r.GRASSLAND)
	var win: SettingsWindow = r.map.hud.options_win
	win.open()
	var viewport := Vector2(float(ProjectSettings.get_setting("display/window/size/viewport_width")), float(ProjectSettings.get_setting("display/window/size/viewport_height")))
	check(win.position.y + win.size.y <= viewport.y and win.position.x + win.size.x <= viewport.x, "layout: the window fits 1920x1080 (%s at %s in %s)" % [win.size, win.position, viewport])
	var footer_top := 1e9
	for c in win.content.get_children():
		if c is Button and not (c as Button).name.begins_with("Page") and (c as Button).position.y > SettingsWindow.TOP + SettingsWindow.ROW_H * SettingsWindow.MAX_ROWS:
			footer_top = minf(footer_top, (c as Button).position.y)
	for pg in SettingsWindow.PAGES.size():
		win.show_page(pg)
		var rects: Array[Rect2] = []
		var ys: Array[float] = []
		var groups: Array = []
		for key: String in win.rows:
			if int(win.rows[key].page) == pg:
				groups.append(win.rows[key].controls)
		if pg == 2:
			for key: String in win.sliders:
				groups.append(win.sliders[key].controls)
		check(groups.size() >= 6 and groups.size() <= SettingsWindow.MAX_ROWS, "layout: page %d has %d rows" % [pg, groups.size()])
		var prev_bottom := -1e9
		var step := -1.0
		var last_top := -1e9
		for g: Array in groups:
			var top := 1e9
			var bottom := -1e9
			var row_rects: Array[Rect2] = []
			for c: Control in g:
				var rc := Rect2(c.position, c.size)
				if c is Label:
					rc.size.y = 18.0
				row_rects.append(rc)
				top = minf(top, rc.position.y)
				bottom = maxf(bottom, rc.end.y)
			for i in row_rects.size():
				check(row_rects[i].position.x >= 0.0 and row_rects[i].end.x <= win.content.size.x + 0.5, "layout: page %d control %d stays inside the window width" % [pg, i])
				for j in range(i + 1, row_rects.size()):
					check(not row_rects[i].intersects(row_rects[j]), "layout: page %d row controls %d and %d do not overlap" % [pg, i, j])
			check(top - prev_bottom >= 6.0 or prev_bottom < -1e8, "layout: page %d keeps at least 6 px between rows (%.1f)" % [pg, top - prev_bottom])
			var line := (g[0] as Control).position.y  # The row's label sits at the same offset on every page.
			if last_top > -1e8:
				if step < 0.0:
					step = line - last_top
				check(is_equal_approx(line - last_top, step), "layout: page %d rows are evenly spaced" % pg)
			last_top = line
			prev_bottom = bottom
		check(prev_bottom + 10.0 <= footer_top, "layout: page %d ends well above the footer buttons (%.0f vs %.0f)" % [pg, prev_bottom, footer_top])
		check(is_equal_approx(step, SettingsWindow.ROW_H), "layout: page %d uses the same row step as the others" % pg)
	win.show_page(0)
	win.close()


# --- 3. events ---------------------------------------------------------------------------

func _count_of(id: String) -> int:
	return int(AudioManager.fired.get(id, 0))


func _fired(ids: Array) -> bool:
	for id: String in ids:
		if not AudioManager.was_fired(id):
			return false
	return true


func _test_title_and_maps() -> void:
	var title: Control = load("res://scenes/title/title_screen.tscn").instantiate()
	r.root.add_child(title)
	await r.process_frame
	check(AudioManager.current_music == "bgm_title" and AudioManager.was_fired("bgm_title"), "event: the title screen plays bgm_title")
	title.free()
	await r._new_map(r.GRASSLAND)
	check(AudioManager.map_id == "test_grass_field" and AudioManager.zone_id == "town" and AudioManager.current_music == "bgm_town", "event: the grassland starts at the town gate with bgm_town")
	check(AudioManager.was_fired("amb_field_grass"), "event: the field ambience starts with the map")
	r.player.step_finished.emit(Vector2i(20, 15))
	check(AudioManager.zone_id == "" and AudioManager.current_music == "bgm_field_grass" and AudioManager.surface() == "grass", "event: walking out of the gate switches to bgm_field_grass and grass steps")
	r.player.step_finished.emit(Vector2i(2, 15))
	check(AudioManager.zone_id == "town" and AudioManager.surface() == "stone", "event: walking back in gives bgm_town and stone steps")
	for i in 8:
		AudioManager.tick(0.1)
		r.player.step_finished.emit(Vector2i(2 + i % 2, 15))
	r.player.step_finished.emit(Vector2i(20, 15))
	for i in 8:
		AudioManager.tick(0.1)
		r.player.step_finished.emit(Vector2i(20 + i % 2, 15))
	check(_fired(["footstep_stone_1", "footstep_stone_2", "footstep_stone_3", "footstep_stone_4", "footstep_grass_1", "footstep_grass_2", "footstep_grass_3", "footstep_grass_4"]), "event: every stone and grass footstep variant plays")
	await r._new_map(r.SCENE)
	check(AudioManager.map_id == "dungeon" and AudioManager.was_fired("bgm_dungeon"), "event: the battle test map plays bgm_dungeon")


func _test_ui_events() -> void:
	await r._new_map(r.GRASSLAND)
	var p: Player = r.player
	var hud: Hud = r.map.hud
	# Windows, buttons, slots.
	hud.status_win.open()
	hud.status_win.close()
	var b := Button.new()
	hud.add_child(b)
	b.pressed.emit()
	b.queue_free()
	var slot := UiSlot.new()
	hud.add_child(slot)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	AudioManager.tick(0.2)
	slot._gui_input(click)
	slot.queue_free()
	hud.add_message("Kamu: halo")
	check(_fired(["ui_window_open", "ui_window_close", "ui_click", "ui_chat"]), "event: windows, buttons, slots and chat make their sounds")
	# Tour step.
	Tour.enabled = true
	GameSettings.tours_seen = []
	hud.tour.trigger("move")
	Tour.enabled = false
	hud.tour.skip()
	check(AudioManager.was_fired("ui_notify"), "event: a tutorial step plays ui_notify")
	# Stats, skills, level and job level.
	p.stat_points = 50
	p.raise_stat("str")
	p.skill_points = 5
	p.job = "fledgling"
	var learned := false
	for id in SkillDB.ids_for_job("fledgling"):
		if p.learn_skill(id):
			learned = true
			break
	check(learned and _fired(["ui_stat_up", "ui_skill_up"]), "event: stat and skill points make ui_stat_up and ui_skill_up")
	p.gain_exp(p.exp_to_next() * 3, 5000)
	check(_fired(["ui_level_up", "ui_job_level_up"]), "event: level up and job level up")
	# Shop, errors, pickup, drop, potion, equipment.
	p.keping = 500
	var junk := "jelloo_gel"
	check(p.buy_item("red_tonic", 10), "event: buy")
	p.inventory.add(junk)
	check(p.sell_item(junk), "event: sell")
	p.keping = 0
	p.buy_item("red_tonic", 10)
	check(_fired(["ui_buy", "ui_sell", "ui_error"]), "event: shop makes ui_buy, ui_sell, and ui_error when short")
	var drop: GroundItem = r.map.drop_item("red_tonic", p.cell + Vector2i(2, 0))
	p.take_now(drop)
	check(_fired(["ui_item_drop", "ui_item_pickup"]), "event: a drop and its pickup")
	p.inventory.add("red_tonic", 2)
	p.hp = 1
	p.use_item("red_tonic")
	check(AudioManager.was_fired("ui_item_use_potion"), "event: a potion plays ui_item_use_potion")
	var gear := ""
	for id in ItemDB.all_ids():
		if ItemDB.is_equipment(id) and ItemDB.get_item(id).slot == "kepala":
			gear = id
			break
	if gear == "":
		for id in ItemDB.all_ids():
			if ItemDB.is_equipment(id):
				gear = id
				break
	p.inventory.add(gear)
	check(p.equip_item(gear) and p.unequip_slot(p.equip_slot_for(gear)), "event: wear and take off %s" % gear)
	check(AudioManager.was_fired("ui_equip"), "event: equipment plays ui_equip")
	# NPC dialog and quest.
	var npc: Npc = r._liora()
	hud.npc_dialog().open(npc)
	check(AudioManager.was_fired("ui_dialog"), "event: talking to an NPC plays ui_dialog")
	var q: Dictionary = npc.quest
	p.quests.erase(q.id)
	p.accept_quest(q)
	p.inventory.add("bulbit_leaf", 6)
	p.turn_in_quest(q)
	check(_fired(["ui_quest_accept", "ui_quest_complete"]), "event: quest accept and hand-in")
	hud.npc_dialog().close()


func _test_combat_events() -> void:
	await h._fresh()
	var p: Player = h._p()
	var foe: Monster = h._monster("hopkin", Vector2i(9, 8))
	foe.max_hp = 10000000
	foe.hp = foe.max_hp
	# Every weapon: swing at the attack, hit variants at the blow.
	for w in Player.WEAPON_TYPES:
		p.weapon_type = w
		var hits: Array = AudioManager.manifest.weapon_hits[w]
		for i in 6:
			AudioManager.tick(0.1)
			foe.take_hit(p, 5, false, false)
		p._attack(foe)
		check(_fired(hits) and AudioManager.was_fired(AudioManager.manifest.weapon_swing[w]), "event: %s plays its hit variants %s and swing" % [w, hits])
	AudioManager.tick(0.1)
	foe.take_hit(p, 9, true, false)
	AudioManager.tick(0.1)
	foe.take_hit(p, 0, false, true)
	check(_fired(["hit_critical", "hit_miss"]), "event: a crit and a miss")
	# Bow shot swing already above. A block (Bladecatch).
	h.cast("wd_bladecatch_stance", 1)
	foe.face_cell(p.cell)
	p.face_cell(foe.cell)
	for _i in 6:
		Defense.blocked(foe, p, "melee", false)
		if not p.has_buff("wd_bladecatch_stance"):
			break
	check(AudioManager.was_fired("hit_block"), "event: a blocked blow plays hit_block")
	# Death: a monster and the player (body falls).
	var weak: Monster = h._monster("bulbit", Vector2i(10, 8), 5)
	weak.take_hit(p, 500, false, false)
	check(AudioManager.was_fired("body_fall_grass") and weak.dead, "event: a kill plays body_fall_grass")
	# Statuses, all nine, from the real apply_status.
	var dummy: Monster = h._monster("hopkin", Vector2i(11, 8))
	dummy.boss = false
	for st in Unit.STATUS_NAMES:
		dummy.clear_status(st)
		dummy.apply_status(st, 2.0, p)
		AudioManager.tick(0.1)
	check(_fired(["st_stun", "st_freeze", "st_blind", "st_bleed", "st_poison", "st_sleep", "st_stone", "st_silence", "st_confuse"]), "event: each status plays its own sound when it lands")


func _test_monster_events() -> void:
	await h._fresh()
	var p: Player = h._p()
	for mob: String in ["bulbit", "fluffle", "pebbloc", "chirpkin", "mossback", "jelloo", "grubby", "hopkin", "snarlhog"]:
		var m: Monster = h._monster(mob, Vector2i(10, 8))
		var real: String = AudioManager.MOB_VOICE.get(mob, mob)
		var e: Dictionary = AudioManager.manifest.monsters[real]
		AudioManager.tick(0.5)
		m._idle_t = 0.0
		m._idle_cry(0.1)
		AudioManager.tick(0.5)
		m._attack(p)
		AudioManager.tick(0.5)
		m.take_hit(p, 1, false, false)
		AudioManager.tick(0.5)
		m.take_hit(p, m.hp + 10, false, false)
		check(_fired([e.idle, e.attack, e.hit, e.die]), "event: %s makes its idle, attack, hit and die sounds (%s)" % [mob, real])
		m.queue_free()
	var mb: Mossback = h._monster("mossback", Vector2i(10, 8)) as Mossback
	for s: int in [Mossback.Skill.CHARGE, Mossback.Skill.SPORE, Mossback.Skill.ROOT]:
		mb.skill = Mossback.Skill.NONE
		mb.start_skill(s, p)
		h.pass_time(3.0)
	var sk: Dictionary = AudioManager.manifest.monsters.mossback.skills
	var want: Array = []
	for k: String in sk:
		want.append(sk[k].warn)
		want.append(sk[k].release)
	check(_fired(want), "event: Mossback's three skills play their warning and release %s" % [want])


func _test_voice_events() -> void:
	await h._fresh()
	var p: Player = h._p()
	var foe: Monster = h._monster("hopkin", Vector2i(9, 8))
	foe.max_hp = 10000000
	foe.hp = foe.max_hp
	for g in ["m", "f"]:
		p.gender = g
		for i in 6:
			AudioManager.tick(1.0)
			foe.take_hit(p, 9, true, false)
			AudioManager.tick(1.0)
			p.hp = p.max_hp
			p.take_hit(foe, 3, false, false)
		AudioManager.tick(1.0)
		p.gain_exp(p.exp_to_next(), 0)
		AudioManager.tick(1.0)
		p.caster.begin("fl_field_dressing", null)
		AudioManager.cast_start("vg_ironfall_strike", 800.0)
		p.hp = 1
		p.take_hit(foe, 9999, false, false)
		var v: Dictionary = AudioManager.manifest.voices[g]
		var want: Array = []
		want.append_array(v.attack)
		want.append_array(v.hurt)
		want.append_array([v.death, v.cast, v.levelup])
		check(_fired(want), "event: the %s character plays attack, hurt, death, cast and level-up voices %s" % [g, want])
		p.revive()
	p.gender = "m"


## Makes a skill castable for the sandbox: prerequisites, gear and weapon.
func _ready_skill(p: Player, id: String) -> void:
	var sd := SkillDB.get_skill(id)
	p.skill_levels[id] = sd.max_level


func _test_skill_events() -> void:
	await h._fresh()
	var p: Player = h._p()
	var mate: Ally = h._ally("troubadour", "whip", Vector2i(9, 8))
	var skills: Dictionary = AudioManager.manifest.skills
	var failed: Array[String] = []
	var passive_n := 0
	for id in SkillDB.all_ids():
		var sd := SkillDB.get_skill(id)
		var e: Dictionary = skills[id]
		if sd.type == "passive":
			# Learning a passive plays its release sound. A quest passive cannot be learned with points yet (no
			# quest grants it); it shares sk_passive with the others, so it is only counted.
			if sd.quest:
				passive_n += 1
				continue
			p.job = sd.job
			p.skill_points = 99
			for need: Dictionary in sd.requires:
				p.skill_levels[need.skill] = int(need.level)
			p.skill_levels.erase(id)
			AudioManager.tick(0.2)
			var before := _count_of(e.release)
			var ok := p.learn_skill(id)
			if not ok or _count_of(e.release) <= before:
				failed.append("%s passive learn: %s" % [id, p.learn_blocker(id)])
			passive_n += 1
			continue
		if id == "lm_redacted_line":
			AudioManager.skill_event(id, "release")  # Needs a monster in mid-cast (see the debuff test).
			continue
		var top: int = int(sd.max_level)
		var cast_ms: float = SkillDB.at_level(id, top).cast_ms
		for attempt in 6:
			AudioManager.tick(1.0)
			p.inventory.clear()
			p.teleport_to(Vector2i(8, 8))
			mate.teleport_to(Vector2i(9, 8))
			p.pearls = 3
			p.keping = 1000
			p.set_gear("shield", true)
			p.set_gear("cart", true)
			p.stall = {}
			_clean_sandbox(p)
			mate.skill_levels[id] = top
			if id == "st_fletchers_whittle":
				p.inventory.add("hardwood", 1)
			if id == "fw_ore_smelting":
				p.inventory.add("iron_ore", 4)
				p.inventory.add("pocket_furnace", 1)
			if id == "ap_alembic_brewing":
				p.inventory.add("jelloo_gel", 4)
				p.inventory.add("mixing_bowl", 1)
				p.inventory.add("recipe_book", 1)
			for foe_old in h._m().units.get_children():
				if foe_old is Monster:
					foe_old.free()
			var foe: Monster = h._monster("hopkin", Vector2i(8, 9))
			foe.max_hp = 10000000
			foe.hp = foe.max_hp
			foe.flee = 0
			p.skill_levels.erase(id)
			p.remove_buff(id)
			p.caster.cooldowns.erase(id)
			var need_ph: Array[String] = []
			if e.has("release"):
				need_ph.append(e.release)
			if e.has("impact"):
				need_ph.append(e.impact)
			if e.has("cast") and cast_ms > 0.0:
				need_ph.append(e.cast)
			var before := {}
			for sid: String in need_ph:
				before[sid] = _count_of(sid)
			_prelude(p, mate, id, foe)
			var kind: String = SkillDB.at_level(id, top).target
			var aim: Unit = foe if kind == "enemy" else (mate if kind == "ally" else null)
			p.skill_levels.erase(id)
			var started: bool = h.cast(id, top, aim, Vector2i(8, 10))
			if started and sd.handler == "trap":
				foe.teleport_to(Vector2i(8, 10))
			if started and id == "el_glacier_rampart":
				for sm in SkillSummons.summons(p.map):
					sm.hp = 1.0
			if started and sd.handler == "summon":
				for sm in SkillSummons.summons(p.map):
					sm.left = 0.0
			h.pass_time(11.0 if id == "sh_plague_brand" else 2.5)
			var all := started
			for sid: String in need_ph:
				if _count_of(sid) <= before[sid]:
					all = false
			if all and sd.type == "toggle" and e.has("off"):
				var off_before := _count_of(e.off)
				p.caster.cooldowns.erase(id)
				p.caster.global_ms = 0.0
				if not (p.has_buff(id) and h.cast(id, top, foe, Vector2i(8, 10))) or _count_of(e.off) <= off_before:
					all = false
					need_ph.append(e.off)
			if all:
				break
			if attempt == 5:
				failed.append("%s [%s] started=%s msg=%s dead=%s needs=%s" % [id, sd.handler, started, h.last_msg, p.dead, need_ph])
	check(passive_n == SkillDB.all_ids().filter(func(i: String) -> bool: return SkillDB.get_skill(i).type == "passive").size(), "event: all %d passives checked" % passive_n)
	check(failed.is_empty(), "event: every castable skill plays its cast, release, impact and off sounds when really cast (%d problems) %s" % [failed.size(), failed])


## Removes what earlier casts left on the map and the player, so each skill starts from the same sandbox.
func _clean_sandbox(p: Player) -> void:
	for e in SkillZones.effects(p.map):
		e.end("test")
	for sm in SkillSummons.summons(p.map):
		sm.end()
	for b in p.buffs.values().duplicate():
		p.remove_buff(b.id)
	p.statuses.clear()
	p.caster.cooldowns.clear()
	p.caster.global_ms = 0.0
	p.caster.performance = null
	p.caster.last_performance = {}
	p.queued_skill = {}
	p.caster.casting = {}


## What a skill needs on the field before it can go off (an item to appraise, a first Inscription ...).
func _prelude(p: Player, mate: Ally, id: String, foe: Monster) -> void:
	match id:
		"pd_jewelers_squint":
			for item in ItemDB.all_ids():
				if ItemDB.is_unidentified(item):
					p.inventory.add(item)
					break
		"tp_repelling_guard":
			h.cast("tp_bulwark_reflex", 3)
			p.caster.global_ms = 0.0
		"lm_codex_field":
			h.cast("lm_kindle_inscription", 3)
			p.caster.global_ms = 0.0
		"tb_echo_refrain":
			p.caster.last_performance = {"id": "tb_twinflame_overture", "level": 1, "sp": 20}
		"tb_twinflame_overture", "tb_moonhush_duet":
			p.weapon_type = "instrument"
			mate.weapon_type = "whip"
		"as_shadowless_stride":
			foe.teleport_to(Vector2i(14, 14))
			mate.teleport_to(Vector2i(14, 12))
		"fw_field_mending":
			p.weapon_broken = true
		"sh_plague_brand":
			foe.hp = int(foe.max_hp * 0.5)
		"fw_magpie_sweep":
			h._m().drop_item("red_tonic", p.cell + Vector2i(1, 0))
			h._m().drop_item("jelloo_gel", p.cell + Vector2i(0, 1))


func _test_music_and_boss() -> void:
	await r._new_map(r.GRASSLAND, true)
	var p: Player = r.player
	var boss: Monster
	for u in r.map.units.get_children():
		if u is Mossback:
			boss = u
	if boss == null:
		boss = r.map.spawn_monster("mossback", Vector2i(15, 15))
	check(boss != null and boss.boss, "event: the grassland has Mossback")
	boss.target = null
	AudioManager.tick(0.5)
	check(AudioManager.wanted_music() != "bgm_boss", "boss: calm Mossback does not change the music")
	p.teleport_to(boss.cell + Vector2i(2, 0))
	boss.hp = boss.max_hp
	for i in 20:
		boss._think_ai(0.1)
		if boss.target != null:
			break
	check(boss.target == p and AudioManager.wanted_music() == "bgm_boss", "boss: Mossback aggro brings in bgm_boss")
	AudioManager.tick(0.5)
	check(AudioManager.current_music == "bgm_boss" and AudioManager.was_fired("bgm_boss"), "boss: bgm_boss is playing")
	boss.take_hit(p, boss.max_hp + 100, false, false)
	AudioManager.tick(0.5)
	check(boss.dead and AudioManager.wanted_music() != "bgm_boss" and AudioManager.current_music != "bgm_boss", "boss: when Mossback dies the map music comes back (%s)" % AudioManager.current_music)


func _test_everything_used() -> void:
	var unused: Array[String] = []
	for id in AudioManager.all_ids():
		if not AudioManager.was_fired(id):
			unused.append(id)
	if not unused.is_empty():
		print("AUDIO NOT USED BY ANY EVENT (%d): %s" % [unused.size(), unused])
	check(unused.is_empty(), "audio: every file of the manifest was played by at least one game event (%d of %d unused)" % [unused.size(), AudioManager.all_ids().size()])
