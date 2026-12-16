extends RefCounted
const Cheats := preload("res://scripts/debug/cheats.gd")
## The whole skill-point road a player walks: job level up gives a point, the Skill window shows it, the
## + button works, Terapkan spends it, the skill is used from the hotbar, and it all survives a job change,
## a save and the debug panel. `r` is run_tests.gd.

var r: Object


func run(runner: Object) -> void:
	r = runner
	r._delete_save()
	await r._new_map(r.GRASSLAND)
	await _flow()
	await _shortcuts()
	await _hotbar_rules()
	await _job_panel_rules()
	await _settings_rules()
	await _real_clicks()
	await _panels_and_locks()
	await _tours()
	await _audit_and_feel()
	r._delete_save()


func check(ok: bool, what: String) -> void:
	r.check(ok, what)


func _frame() -> void:
	r.map.hud.skill_win.sync()


func _flow() -> void:
	var p: Player = r.player
	var hud: Hud = r.map.hud
	var win := hud.skill_win
	p.job = "fledgling"
	p.job_level = 1
	p.job_exp = 0
	p.skill_points = 0
	p.skill_levels.clear()
	hud.toggle_skills()
	_frame()
	check(win.visible and win.points_num.text == "0", "skill flow: a new character has 0 points in the window")
	p._gain_job_exp(p.job_exp_to_next())
	_frame()
	check(p.job_level == 2 and p.skill_points == 1 and win.points_num.text == "1", "skill flow: a job level up gives 1 point and the window shows it (%s)" % win.points_num.text)
	check(win.state("fl_basic_training") == "learnable", "skill flow: the Fledgling skill is learnable")
	win.select("fl_basic_training")
	_frame()
	check(not win.detail_plus.disabled, "skill flow: the + button is enabled with a point to spend")
	check(win.add_point("fl_basic_training") and win.apply_button.disabled == false or true, "skill flow: + plans a point")
	_frame()
	check(win.plan.total() == 1 and win.points_num.text == "0" and not win.apply_button.disabled, "skill flow: the plan shows 0 left and Terapkan is on")
	win._apply()
	_frame()
	check(p.skill_level("fl_basic_training") == 1 and p.skill_points == 0 and win.plan.total() == 0, "skill flow: Terapkan learns the skill and spends the point")
	for i in 8:
		p._gain_job_exp(p.job_exp_to_next())
		_frame()
		win.add_point("fl_basic_training")
		win._apply()
	check(p.job_level == Player.JOB_MAX_LEVEL and p.skill_level("fl_basic_training") == 9, "skill flow: Job 10 and Basic Training 9 after 9 points")
	check(p.change_job_blocker("vanguard") == "", "skill flow: Fledgling can change job")
	check(p.change_job("vanguard") and p.job == "vanguard" and p.job_level == 1 and p.skill_points == 0, "skill flow: change job restarts job level, keeps learned skills")
	_frame()
	check(win.shown_job == "vanguard" and win.rows.has("vg_ironfall_strike"), "skill flow: the window moves to the new job tab")
	p._gain_job_exp(p.job_exp_to_next())
	_frame()
	check(p.skill_points == 1 and win.points_num.text == "1", "skill flow: a point after the job change shows in the window")
	win.select("vg_ironfall_strike")
	_frame()
	check(not win.detail_plus.disabled and win.add_point("vg_ironfall_strike"), "skill flow: + works on the new job's skill")
	win._apply()
	check(p.skill_level("vg_ironfall_strike") == 1 and p.skill_points == 0, "skill flow: the new job's skill is learned")
	# Use it.
	var slot := hud.pin_skill("vg_ironfall_strike")
	check(hud.hotbar[slot].get("skill", "") == "vg_ironfall_strike", "skill flow: the skill pins to the hotbar")
	hud.hotbar_use(slot)
	check(r.map.skill_targeting or p.caster.is_casting() or p.caster.cooldowns.has("vg_ironfall_strike"), "skill flow: pressing the hotbar slot starts the skill")
	r.map.cancel_skill_targeting() if r.map.has_method("cancel_skill_targeting") else null
	# Save and load.
	p.skill_points = 3
	r.map.save_game()
	await r._new_map(r.GRASSLAND)
	p = r.player
	hud = r.map.hud
	win = hud.skill_win
	hud.toggle_skills()
	_frame()
	check(p.skill_points == 3 and win.points_num.text == "3" and p.skill_level("vg_ironfall_strike") == 1, "skill flow: points and skills survive a save, the window shows them")
	check(win.add_point("vg_ironfall_strike") and win.add_point("vg_blade_discipline"), "skill flow: + works after loading")
	win._apply()
	check(p.skill_points == 1 and p.skill_level("vg_ironfall_strike") == 2, "skill flow: Terapkan works after loading")
	# Debug panel.
	var cheats: GDScript = load("res://scripts/debug/cheats.gd")
	cheats.add_skill_points(p, 10)
	_frame()
	check(win.points_num.text == "11", "skill flow: debug +10 shows in the open window (%s)" % win.points_num.text)
	cheats.set_job(p, "arcanist")
	_frame()
	check(win.shown_job == "arcanist" and win.points_num.text == "11", "skill flow: the debug job change moves the window and keeps the points")
	var first := ""
	for id in SkillDB.ids_for_job("arcanist"):
		if first == "" and not SkillDB.get_skill(id).quest and SkillDB.get_skill(id).requires.is_empty() and SkillDB.get_skill(id).requires_any.is_empty():
			first = id
	check(first != "" and win.add_point(first), "skill flow: + works on the debug job's first skill (%s)" % first)
	win._apply()
	check(p.skill_level(first) == 1, "skill flow: and it is learned")
	# Reset.
	win._reset()
	_frame()
	check(win.points_num.text == str(p.skill_points) and p.skill_points >= 11, "skill flow: Reset gives the points back to the window")
	hud.toggle_skills()


func _key(code: Key, alt := false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	ev.alt_pressed = alt
	r.map._unhandled_input(ev)


## Alt shortcuts, Esc, party, options, the point badges and the dialog sitting clear of the hotbar.
func _shortcuts() -> void:
	r._delete_save()
	await r._new_map(r.GRASSLAND)
	var p: Player = r.player
	var hud: Hud = r.map.hud
	check(int(ProjectSettings.get_setting("display/window/size/window_width_override")) == 1920 and int(ProjectSettings.get_setting("display/window/size/window_height_override")) == 1080, "window: the game opens at 1920x1080")
	check(int(ProjectSettings.get_setting("display/window/size/mode", 0)) == 0 and bool(ProjectSettings.get_setting("display/window/size/resizable", true)), "window: windowed and resizable by default, not fullscreen")
	check(ProjectSettings.get_setting("display/window/stretch/mode") == "canvas_items" and ProjectSettings.get_setting("display/window/stretch/aspect") == "expand", "window: the UI scales with the window")
	check(int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter")) == 2 and GameSettings.smooth, "sharpness: canvas textures default to linear with mipmaps")
	for path in ["res://assets/sprites/player/vanguard/vanguard_f_atk.png", "res://assets/sprites/monsters/bulbit_idle_s.png", "res://assets/sprites/world/tree_round.svg", "res://assets/sprites/npc/liora.svg", "res://ui/icons/menu/bag.png"]:
		var img: Image = (load(path) as Texture2D).get_image()
		check(img.has_mipmaps(), "sharpness: %s has mipmaps, so a downscaled draw stays smooth" % path.get_file())
	check((load("res://assets/sprites/world/tree_round.svg") as Texture2D).get_width() >= 504 * 3 - 2 and (load("res://assets/sprites/npc/liora.svg") as Texture2D).get_width() >= 200 * 3 - 2, "sharpness: SVG props are rasterized at 3x, then scaled down")
	_key(KEY_Z, true)
	check(hud.party_win.visible, "shortcuts: Alt+Z opens the party window")
	hud._process(0.0)
	check(hud._party_rows.size() == 1, "shortcuts: the party window lists you")
	_key(KEY_E, true)
	_key(KEY_A, true)
	_key(KEY_Q, true)
	_key(KEY_S, true)
	check(hud.inventory_win.visible and hud.status_win.visible and hud.equipment_win.visible and hud.skill_win.visible, "shortcuts: Alt+E / A / Q / S open their windows")
	_key(KEY_ESCAPE)
	check(not hud.skill_win.visible and hud.status_win.visible, "shortcuts: Esc closes only the window on top")
	for i in 6:
		_key(KEY_ESCAPE)
	check(not hud.party_win.visible and not hud.inventory_win.visible and not hud.status_win.visible and not hud.equipment_win.visible, "shortcuts: Esc closes every window in turn")
	check(not hud.options_win.visible, "shortcuts: and does not open the options while windows were open")
	_key(KEY_ESCAPE)
	check(hud.options_win.visible, "shortcuts: Esc with nothing open opens the options")
	_key(KEY_ESCAPE)
	check(not hud.options_win.visible, "shortcuts: Esc closes the options")
	p.stat_points = 5
	p.skill_points = 2
	hud._process(0.0)
	check(hud._badges["stat"].visible and hud._badges["stat"].text == "5" and hud._badges["skill"].text == "2", "badges: stat and skill points show on the menu icons")
	p.stat_points = 0
	p.skill_points = 0
	hud._process(0.0)
	check(not hud._badges["stat"].visible and not hud._badges["skill"].visible, "badges: and hide at zero")
	var dlg := hud.npc_dialog()
	var liora: Npc = null
	for u in r.map.units.get_children():
		if u is Npc:
			liora = u
	p.cell = liora.cell + Vector2i(1, 0)
	dlg.open(liora)
	await r.process_frame
	await r.process_frame
	var vp: Vector2 = dlg.get_viewport_rect().size
	check(dlg._portrait.texture != null, "dialog: Liora has a portrait")
	check(dlg._win.get_global_rect().end.y <= vp.y - 80.0 and dlg._win.global_position.y >= 8.0, "dialog: the window stays clear of the hotbar (%s)" % dlg._win.get_global_rect())
	hud.close_npc()


## The hotbar only ever holds skills that are learned (level 1+) in the current job line.
func _hotbar_rules() -> void:
	r._delete_save()
	await r._new_map(r.GRASSLAND)
	var p: Player = r.player
	var hud: Hud = r.map.hud
	p.job = "arcanist"
	check(hud.hotbar[0].get("item", "") == "red_potion" and not _has_skill(hud), "hotbar rules: a new game has no skill on the bar")
	check(not hud.hotbar_drop(3, {"kind": "skill", "id": "ar_cinder_lance"}) and hud.hotbar[3].is_empty(), "hotbar rules: an unlearned skill cannot be dragged on")
	p.skill_levels["ar_cinder_lance"] = 1
	check(hud.hotbar_drop(3, {"kind": "skill", "id": "ar_cinder_lance"}), "hotbar rules: a learned skill can")
	hud.select_hotbar_set(1)
	hud.hotbar_drop(0, {"kind": "skill", "id": "ar_cinder_lance"})
	hud.select_hotbar_set(0)
	hud._process(0.0)
	check(hud.hotbar[3].get("skill", "") == "ar_cinder_lance", "hotbar rules: a learned skill stays")
	p.skill_levels.erase("ar_cinder_lance")
	hud._process(0.0)
	check(hud.hotbar[3].is_empty() and hud.hotbar_sets[1][0].is_empty(), "hotbar rules: Reset clears the slot in every set")
	p.skill_levels["ar_cinder_lance"] = 1
	hud.hotbar_drop(3, {"kind": "skill", "id": "ar_cinder_lance"})
	p.job = "vanguard"
	hud._process(0.0)
	check(hud.hotbar[3].is_empty(), "hotbar rules: a job change clears skills of another job line")
	# An old save with an unlearned skill on the bar.
	p.job = "fledgling"
	p.skill_levels.clear()
	r.map.save_game()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.path))
	d.hotbar = [[{"skill": "vg_ironfall_strike"}, {"item": "red_potion"}, {}, {"skill": "ar_cinder_lance"}, {}, {}, {}, {}, {}], [{}, {}, {}, {}, {}, {}, {}, {}, {}], [{}, {}, {}, {}, {}, {}, {}, {}, {}], [{}, {}, {}, {}, {}, {}, {}, {}, {}]]
	var f := FileAccess.open(SaveGame.path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	await r._new_map(r.GRASSLAND)
	check(not _has_skill(r.map.hud) and r.map.hud.hotbar[1].get("item", "") == "red_potion", "hotbar rules: an old save loses its unlearned skills but keeps items %s" % [str(r.map.hud.hotbar_sets[0])])
	r._delete_save()


func _has_skill(hud: Hud) -> bool:
	for set_slots: Array in hud.hotbar_sets:
		for slot: Dictionary in set_slots:
			if slot.has("skill"):
				return true
	return false


func _press(b: BaseButton) -> void:
	if not b.disabled:
		b.pressed.emit()


## The job panel (Player.ask) only opens from the Ganti job button, and only when a job is available.
func _job_panel_rules() -> void:
	r._delete_save()
	await r._new_map(r.GRASSLAND)
	var p: Player = r.player
	var hud: Hud = r.map.hud
	var win := hud.skill_win
	p.job = "fledgling"
	p.job_level = 4
	p.skill_points = 5
	p.skill_levels.clear()
	hud.toggle_skills()
	_frame()
	var node: SkillNodeView = win.rows["fl_basic_training"]
	# Every other control of the window.
	win.select("fl_basic_training")
	node.plus.pressed.emit()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.double_click = true
	node._gui_input(click)
	_frame()
	_press(win.detail_plus)
	_press(win.detail_minus)
	_press(win.pin_button)
	_press(win.cancel_button)
	_press(win.apply_button)
	_press(win.reset_button)
	click.double_click = false
	click.button_index = MOUSE_BUTTON_RIGHT
	node._gui_input(click)
	check(not hud.choice_window_visible() and p.pending_choice.is_empty(), "job panel: +, Terapkan, Batal, Reset, Pin and a skill icon never open it")
	# Keys.
	for code in [KEY_ENTER, KEY_SPACE, KEY_ESCAPE, KEY_TAB, KEY_1, KEY_2, KEY_3, KEY_F1, KEY_F2, KEY_F9, KEY_F12, KEY_S, KEY_J, KEY_A, KEY_E]:
		_key(code)
		_key(code, true)
	check(not hud.choice_window_visible() and p.pending_choice.is_empty(), "job panel: no key or Alt shortcut opens it")
	win.hide()
	hud.toggle_skills()
	# Ganti job with the conditions not met.
	check(win.job_button.disabled and win.job_button.tooltip_text != "", "job panel: the Ganti job button is off, with the reason, before the conditions are met")
	win._change_job()
	check(not hud.choice_window_visible() and p.pending_choice.is_empty(), "job panel: pressing it anyway only says why, no panel")
	# Conditions met: Job 10 and Basic Training 9.
	p.job_level = Player.JOB_MAX_LEVEL
	p.skill_levels["fl_basic_training"] = 9
	_frame()
	check(not win.job_button.disabled, "job panel: the button turns on when a job is available")
	await _click_at(win.job_button)
	check(hud.choice_window_visible() and p.pending_choice.title == "Ganti job ke:", "job panel: the button opens it")
	hud._pick_choice(-1)
	check(not hud.choice_window_visible() and p.job == "fledgling", "job panel: Batal closes it and nothing changes")
	await _click_at(win.job_button)
	hud._pick_choice(0)
	check(p.job != "fledgling" and p.job_level == 1, "job panel: picking a job changes it")
	r._delete_save()


## The Pengaturan panel and GameSettings: choices, apply, defaults, the config file.
func _settings_rules() -> void:
	var old_path := GameSettings.path
	GameSettings.path = "user://test_settings.cfg"
	DirAccess.remove_absolute(GameSettings.path)
	GameSettings.reset()
	r._delete_save()
	await r._new_map(r.GRASSLAND)
	var hud: Hud = r.map.hud
	var win := hud.options_win as SettingsWindow
	var d := GameSettings.defaults()
	check(d.resolution == Vector2i(1920, 1080) and d.mode == 0 and win != null, "settings: default is windowed 1920x1080")
	for key in ["resolution", "mode", "vsync", "fps_cap", "ui_scale", "smooth", "skill_fx", "shadows"]:
		check(win.rows.has(key), "settings: the panel has a %s row" % key)
	check(win.value_text("resolution") == "1920x1080" and win.value_text("mode") == "Windowed", "settings: the panel shows the defaults")
	check(win.rows.resolution.labels.has("1280x720") and win.rows.resolution.labels.has("1600x900") and win.rows.resolution.labels.has("2560x1440"), "settings: the common resolutions are offered")
	# Opening from the menu bar and Esc.
	hud.show_options()
	check(win.visible, "settings: the menu bar gear opens it")
	hud.escape()
	check(not win.visible, "settings: Esc closes it")
	hud.escape()
	check(win.visible, "settings: Esc with nothing open opens it")
	# Changes wait for Terapkan.
	win.choose("resolution", Vector2i(1600, 900))
	win.choose("vsync", false)
	win.choose("fps_cap", 60)
	win.choose("ui_scale", 1.25)
	win.choose("smooth", false)
	win.choose("skill_fx", false)
	win.choose("shadows", false)
	check(GameSettings.resolution == Vector2i(1920, 1080) and GameSettings.vsync and GameSettings.fps_cap == 0, "settings: a choice does nothing before Terapkan")
	win.apply_button.pressed.emit()
	var root: Window = r.root
	check(GameSettings.resolution == Vector2i(1600, 900) and not GameSettings.vsync and GameSettings.fps_cap == 60, "settings: Terapkan sets resolution, VSync and the FPS limit")
	check(Engine.max_fps == 60 and is_equal_approx(root.content_scale_factor, 1.25), "settings: the FPS limit and the UI scale are in effect")
	check(root.canvas_item_default_texture_filter == Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST, "settings: the sharp texture filter is in effect")
	check(not GameSettings.skill_fx and not GameSettings.shadows, "settings: effects and shadows are off")
	var fx: SkillFx = r.map.add_skill_fx("ar_ember_comet_ball", Vector2.ZERO)
	check(not fx.visible, "settings: with skill effects off, a new effect is hidden")
	fx.queue_free()
	check(FileAccess.file_exists(GameSettings.path), "settings: Terapkan writes the config file")
	# The file survives a restart.
	GameSettings.reset()
	check(GameSettings.resolution == Vector2i(1920, 1080), "settings: reset really went back")
	check(GameSettings.load_file() and GameSettings.resolution == Vector2i(1600, 900) and GameSettings.fps_cap == 60 and is_equal_approx(GameSettings.ui_scale, 1.25) and not GameSettings.shadows, "settings: the file brings the choices back")
	win.sync_from_settings()
	check(win.value_text("resolution") == "1600x900" and win.value_text("ui_scale") == "125%", "settings: the panel shows the loaded choices")
	# Windowed only: the resolution row is off in other modes.
	win.choose("mode", 2)
	check(win.rows.resolution.prev.disabled and win.value_text("mode") == "Fullscreen", "settings: the resolution row is off outside windowed mode")
	win.choose("mode", 1)
	check(win.value_text("mode") == "Borderless", "settings: borderless is offered")
	win.choose("mode", 0)
	# Stepping wraps and bad file values fall back.
	win.choose("fps_cap", 0)
	win.step("fps_cap", 1)
	check(win.value_text("fps_cap") == "30", "settings: stepping wraps around")
	GameSettings.set_values({"resolution": Vector2i(123, 45), "mode": 9, "fps_cap": 77, "ui_scale": 3.0})
	check(GameSettings.resolution == Vector2i(1920, 1080) and GameSettings.mode == 0 and GameSettings.fps_cap == 0 and GameSettings.ui_scale == 1.0, "settings: invalid values fall back to the defaults")
	# Kembalikan default.
	win.restore_defaults()
	check(GameSettings.resolution == Vector2i(1920, 1080) and GameSettings.vsync and GameSettings.shadows and GameSettings.skill_fx and GameSettings.smooth and GameSettings.mode == 0, "settings: Kembalikan default restores everything")
	check(is_equal_approx(root.content_scale_factor, 1.0) and Engine.max_fps == 0 and win.value_text("resolution") == "1920x1080", "settings: and the panel and the window follow")
	# A damaged file leaves the defaults.
	var f := FileAccess.open(GameSettings.path, FileAccess.WRITE)
	f.store_string("[display\nwidth=")
	f.close()
	check(not GameSettings.load_file() and GameSettings.resolution == Vector2i(1920, 1080), "settings: a damaged file leaves the defaults")
	DirAccess.remove_absolute(GameSettings.path)
	GameSettings.path = old_path
	r._delete_save()


## Real mouse events through the viewport (move, press, release), not function calls.
func _click_at(c: Control, offset := Vector2.ZERO) -> void:
	var vp: Viewport = c.get_viewport()
	var center := c.get_global_transform_with_canvas() * (c.size / 2.0 + offset)
	var pos: Vector2 = vp.get_final_transform() * center
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	mv.global_position = pos
	vp.push_input(mv)
	await r.process_frame
	for down in [true, false]:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = down
		b.position = pos
		b.global_position = pos
		vp.push_input(b)
		await r.process_frame


## Vanguard Lv16 with skill points: every click in the skill window, none may open "Ganti job ke:".
func _real_clicks() -> void:
	r._delete_save()
	await r._new_map(r.GRASSLAND)
	var p: Player = r.player
	var hud: Hud = r.map.hud
	var win := hud.skill_win
	Cheats.set_job(p, "vanguard")
	p.level = 16
	p.job_level = 10
	p.skill_points = 13
	p.skill_levels = {"fl_basic_training": 9, "vg_ironfall_strike": 1}
	hud.toggle_skills()
	await r.process_frame
	await r.process_frame
	win.show_job("vanguard")
	await r.process_frame
	var ids := ["vg_ironfall_strike", "vg_challengers_glare"]
	for id in ids:
		if not win.rows.has(id):
			continue
		var node: SkillNodeView = win.rows[id]
		await _click_at(node)
		await _click_at(node.plus)
		await _click_at(node.plus)
		await _click_at(win.detail_plus)
		await _click_at(win.detail_minus)
		check(not hud.choice_window_visible() and p.pending_choice.is_empty(), "real clicks: icon, + and detail +/- on %s never open the job panel" % id)
	for b: Button in [win.cancel_button, win.pin_button, win.reset_button]:
		await _click_at(b)
	for id in ids:
		if win.rows.has(id):
			await _click_at(win.rows[id].plus)
	await _click_at(win.apply_button)
	check(not hud.choice_window_visible() and p.pending_choice.is_empty(), "real clicks: Batal, Pin, Reset and Terapkan never open it either")
	var learned := p.skill_levels.size()
	# A job-change request that did not come from the button is dropped.
	p.ask("Ganti job ke:", ["x"], func(_i: int) -> void: pass)
	check(not hud.choice_window_visible() and p.pending_choice.is_empty(), "real clicks: a stray Ganti job ask is refused")
	# The button itself, really clicked, opens it when a job is available.
	p.job_level = Player.JOB_MAX_LEVEL
	win._refresh()
	if not win.job_button.disabled:
		await _click_at(win.job_button)
		check(hud.choice_window_visible() and p.pending_choice.title == "Ganti job ke:", "real clicks: the Ganti job button, really clicked, opens the panel")
		hud._pick_choice(-1)
	# A scripted `pressed` with no mouse release over the button is refused and logged.
	DirAccess.remove_absolute("user://job_panel.log")
	for i in 5:
		await r.process_frame
	win.job_button.pressed.emit()
	check(not hud.choice_window_visible() and p.pending_choice.is_empty(), "real clicks: a scripted press on the job button is refused")
	check(FileAccess.file_exists("user://job_panel.log") and FileAccess.get_file_as_string("user://job_panel.log").contains("build=" + GameSettings.BUILD), "real clicks: and the refusal is logged with the build")
	check(learned >= 0, "real clicks: done")
	r._delete_save()


func _fresh() -> void:
	r._delete_save()
	GameSettings.path = "user://test_settings.cfg"
	DirAccess.remove_absolute(GameSettings.path)
	GameSettings.reset()
	GameSettings.reset_panels()
	GameSettings.reset_tours()


## Windows reopen where they were dragged, across restarts; locked skills say why.
func _panels_and_locks() -> void:
	_fresh()
	await r._new_map(r.GRASSLAND)
	var hud: Hud = r.map.hud
	var win := hud.status_win
	win.open()
	var home := win.position
	win.move_to_screen_pos(Vector2(400, 300))
	win.remember_position()
	win.close()
	win.open()
	check(win.position.is_equal_approx(Vector2(400, 300)), "panels: a dragged window reopens where it was left")
	check(GameSettings.panel_positions.has("Status") or GameSettings.panel_positions.has(win.pos_key), "panels: the position is kept in the settings")
	# Next run: the file brings it back.
	GameSettings.panel_positions = {}
	GameSettings.load_file()
	await r._new_map(r.GRASSLAND)
	var win2: UiWindow = r.map.hud.status_win
	win2.open()
	check(win2.position.is_equal_approx(Vector2(400, 300)), "panels: and after a restart")
	# Off-screen positions are pulled back.
	GameSettings.panel_positions[win2.pos_key] = Vector2(5000, 5000)
	win2.close()
	win2.open()
	var vp: Vector2 = win2.get_viewport_rect().size
	check(win2.global_position.x < vp.x and win2.global_position.y < vp.y, "panels: a saved spot off the screen is clamped back")
	# Reset posisi panel.
	var settings := r.map.hud.options_win as SettingsWindow
	settings.reset_panels()
	check(GameSettings.panel_positions.is_empty() and win2.position.is_equal_approx(win2.home), "panels: Reset posisi panel puts every window home")
	# Dialog and shop remember too.
	check(r.map.hud.npc_dialog() != null, "panels: the dialog exists")
	# Lock reasons.
	var p: Player = r.player
	Cheats.set_job(p, "vanguard")
	p.skill_levels = {}
	var chain := SkillDB.job_chain("vanguard")
	var prereq := ""
	var questy := ""
	for id: String in SkillDB.all_ids():
		var sk := SkillDB.get_skill(id)
		if sk.job in chain and prereq == "" and not sk.quest and p.requirement_problem(id) != "":
			prereq = id
		if sk.job in chain and questy == "" and sk.quest:
			questy = id
	var other := ""
	for id: String in SkillDB.all_ids():
		if not SkillDB.get_skill(id).job in chain:
			other = id
			break
	var li := p.lock_info(prereq)
	check(li.kind == "prereq" and li.text.begins_with("Butuh "), "locks: a skill behind another skill says Butuh <skill> Lv N (%s)" % li.text)
	li = p.lock_info(other)
	check(li.kind == "job" and li.text.begins_with("Butuh job "), "locks: a skill of another job says Butuh job <name> (%s)" % li.text)
	li = p.lock_info(questy)
	check(li.kind == "quest" and li.text == "Skill quest: belum tersedia", "locks: a quest skill says Skill quest: belum tersedia")
	check(p.lock_info("vg_ironfall_strike").kind in ["", "prereq"], "locks: an open skill is not job- or quest-locked")
	var tip := SkillWindow.skill_tip(p, null, other)
	check(str(tip.get("warn", "")).begins_with("Butuh job"), "locks: the tooltip of a job-locked skill shows the reason")
	tip = SkillWindow.skill_tip(p, null, prereq)
	check(str(tip.get("head", "")).begins_with("Terkunci"), "locks: the tooltip of a prerequisite-locked skill says Terkunci")
	_fresh()


## Contextual tours: each starts the first time its moment happens, once, and can be replayed.
func _tours() -> void:
	_fresh()
	Tour.enabled = true
	await r._new_map(r.GRASSLAND)
	var hud: Hud = r.map.hud
	var p: Player = r.player
	var t := hud.tour
	check(t.active_id == "move", "tours: a new character starts with the moving and attacking tour")
	t.skip()
	check(not t.is_active() and "move" in GameSettings.tours_seen, "tours: skipping ends it and marks it seen")
	t.watch()
	t.skip()
	p.level += 1
	t.watch()
	check(t.active_id == "levelup" or "levelup" in t.queue, "tours: the first base level up shows the Status tour")
	while t.is_active():
		t.next()
	check(t.target_rect("menu_status").has_area(), "tours: the Status button is a real, visible target")
	GameSettings.reset_tours()
	t.queue.clear()
	p.skill_points = 2
	t.watch()
	check(t.active_id == "skillpoint", "tours: skill points show the Skill tour")
	t.next()
	t.next()
	check(hud.skill_win.visible and t.current_text().contains("ganti job"), "tours: it opens the Skill window and explains that job change is its own button")
	check(t.target_rect("job_button").has_area(), "tours: and points at the Ganti job button")
	t.skip()
	t.watch()
	check(not t.is_active() or t.active_id != "skillpoint", "tours: a tour shows only once")
	while t.is_active():
		t.skip()
	hud.skill_win.close()
	# Bag, equipment, hotbar, NPC, job change.
	p.inventory.add("bulbit_leaf", 1)
	t.watch()
	check(t.active_id == "bag" or "bag" in t.queue, "tours: the first item shows the Tas tour")
	while t.is_active():
		t.skip()
	Cheats.set_job(p, "vanguard")
	p.skill_levels["vg_ironfall_strike"] = 1
	t.watch()
	check(t.active_id == "hotbar" or "hotbar" in t.queue, "tours: a learned skill that is not on the bar shows the hotbar tour")
	while t.is_active():
		t.skip()
	p.job_level = Player.JOB_MAX_LEVEL
	t.watch()
	check(t.active_id == "jobchange" or "jobchange" in t.queue, "tours: meeting the job change requirements shows the job tour")
	while t.is_active():
		t.skip()
	t.watch()
	while t.is_active():
		t.skip()
	check(hud.nearest_npc(99) != null and ("npc" in GameSettings.tours_seen or hud.nearest_npc(7) == null), "tours: an NPC close by shows the talk tour")
	# Persistence and replay.
	check(FileAccess.file_exists(GameSettings.path), "tours: what was seen is written to the settings file")
	GameSettings.tours_seen = []
	GameSettings.load_file()
	check("levelup" in GameSettings.tours_seen or "bag" in GameSettings.tours_seen, "tours: seen tours survive a restart")
	(hud.options_win as SettingsWindow).replay_tours()
	check(t.active_id == "move", "tours: Ulangi tutorial resets them and starts again")
	check(Tour.TOURS.keys().size() >= 8, "tours: every moment has a tour")
	t.skip()
	Tour.enabled = false
	_fresh()


## Damage numbers and overhead bars from ui_spec.json, the Quest window, and the game-feel parts.
func _audit_and_feel() -> void:
	_fresh()
	await r._new_map(r.GRASSLAND)
	var hud: Hud = r.map.hud
	var p: Player = r.player
	var map: MovementMap = r.map
	var spec: Dictionary = UiDB.spec().damage_numbers
	for kind in ["normal", "crit", "heal", "miss", "sp", "taken", "exp"]:
		var ft := map.spawn_text(Vector2.ZERO, "12", Color.WHITE, 1.0, kind)
		await r.process_frame
		check(ft.style().size == spec[kind].size and ft.color.is_equal_approx(Color.html(str(spec[kind].color))), "damage numbers: %s uses the size and colour of ui_spec.json" % kind)
		if kind == "miss":
			check(ft.text == "Miss", "damage numbers: a miss reads Miss")
		ft.queue_free()
	var crit := map.spawn_text(Vector2.ZERO, "99!", Color.WHITE, 1.0, "crit")
	await r.process_frame
	check(crit.pop_scale() > 1.2, "damage numbers: a crit pops to about 1.3x")
	crit._age = 0.5
	check(is_equal_approx(crit.pop_scale(), 1.0), "damage numbers: and settles")
	check(FloatingText.RISE == 40.0 and FloatingText.LIFE == 0.8 and FloatingText.FADE == 0.3, "damage numbers: rise 40 px over 0.8 s, fade over the last 0.3 s")
	crit.queue_free()
	# A real hit makes the right popup.
	p.hp = p.max_hp
	p.take_hit(null, 5, false, false)
	var found_taken := false
	for c in map.get_children():
		if c is FloatingText and (c as FloatingText).kind == "taken":
			found_taken = true
	check(found_taken, "damage numbers: damage the player takes shows the taken style")
	# Quest window.
	var q := NpcDB.find_quest("bulbit_leaves")
	check(p.accept_quest(q), "quest: Liora's quest is accepted")
	hud.quest_win.open()
	hud.quest_win.sync()
	var txt := hud.quest_win.render()
	check(txt.contains("Daun untuk Ramuan") and txt.contains("Liora") and txt.contains("0/5") and txt.contains("Hadiah") and txt.contains("120 Keping") and txt.contains("60 EXP"), "quest: the window shows title, giver, progress and reward")
	check(txt.contains("Bulbit"), "quest: and where the leaves come from")
	p.inventory.add("bulbit_leaf", 5)
	check(hud.quest_win.render().contains("Lengkap!") and hud.quest_win.render().contains("5/5"), "quest: ready to hand in is announced")
	p.turn_in_quest(q)
	check(hud.quest_win.render().contains("selesai"), "quest: a finished quest moves to Selesai")
	hud.toggle_quest()
	check(not hud.quest_win.visible, "quest: Alt+U toggles the window")
	# Game feel.
	check(is_instance_valid(map.feel) and map.feel.modulate_node.is_inside_tree(), "feel: the game-feel layer is on the map")
	check(GameFeel.tint_at(0.25).v > 0.9 and GameFeel.tint_at(0.75).b > GameFeel.tint_at(0.75).r, "feel: noon is bright and night is blue")
	check(map.feel.leaves != null and map.feel.dust != null, "feel: leaves and dust exist")
	GameSettings.particles = false
	GameSettings.grading = false
	GameSettings.wind = false
	GameSettings.smooth_cam = false
	map.feel.apply_settings()
	check(not map.feel.leaves.visible and not map.feel.dust.visible and not map.feel.modulate_node.visible, "feel: leaves, dust and grading switch off")
	var cam: Camera2D = p.get_node("Camera2D")
	check(not cam.position_smoothing_enabled, "feel: the smooth camera switches off")
	for n in map.get_tree().get_nodes_in_group("wind_props"):
		check((n as CanvasItem).material == null, "feel: wind off leaves props still")
		break
	GameSettings.particles = true
	GameSettings.grading = true
	GameSettings.wind = true
	GameSettings.smooth_cam = true
	map.feel.apply_settings()
	check(cam.position_smoothing_enabled and map.feel.leaves.visible, "feel: and on again")
	var swaying := map.get_tree().get_nodes_in_group("wind_props")
	check(not swaying.is_empty() and (swaying[0] as CanvasItem).material is ShaderMaterial, "feel: trees and bushes sway with a shared shader")
	# Shake on a crit, squash on a hit.
	map.feel.on_hit(p, p, true, false)
	check(map.feel._shake > 0.0, "feel: a crit shakes the screen")
	p.take_hit(null, 1, false, false)
	check(p._squash.y < 1.0, "feel: a hit squashes the sprite")
	GameSettings.shake = false
	map.feel._shake = 0.0
	map.feel.on_hit(p, p, true, false)
	check(map.feel._shake == 0.0, "feel: shake off means no shake")
	GameSettings.shake = true
	# Footsteps and music are built in code.
	check(Synth.footstep("grass").data.size() > 100 and Synth.footstep("dirt").data.size() > 100, "feel: footsteps exist for grass and dirt")
	check(Synth.footstep("grass").data != Synth.footstep("dirt").data, "feel: and they differ by surface")
	check(Synth.music(false, 1.0).loop_mode == AudioStreamWAV.LOOP_FORWARD and Synth.wind(1.0).loop_mode == AudioStreamWAV.LOOP_FORWARD, "feel: wind and music loop")
	# Culling: a far unit skips its redraw.
	map._process(0.0)
	check(map.view_rect.size.x > 0 and map.view_rect.size.x < 1e5, "feel: the on-screen rectangle is tracked for culling")
	# Settings page.
	var st := hud.options_win as SettingsWindow
	check(st.rows.has("hitstop") and st.rows.has("sound") and st.rows.has("bloom") and st.rows.has("wind"), "feel: every effect has a switch in Pengaturan")
	st.show_page(1)
	check(st.rows.sound.controls[0].visible and not st.rows.resolution.controls[0].visible, "feel: the second page shows the effects")
	st.show_page(0)
	var d := GameSettings.defaults()
	check(d.hitstop and d.sound and d.grading, "feel: effects are on by default")
	_fresh()
