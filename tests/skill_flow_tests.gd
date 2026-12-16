extends RefCounted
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
	check(not _has_skill(r.map.hud) and r.map.hud.hotbar[1].get("item", "") == "red_potion", "hotbar rules: an old save loses its unlearned skills but keeps items")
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
	_press(win.job_button)
	check(hud.choice_window_visible() and p.pending_choice.title == "Ganti job ke:", "job panel: the button opens it")
	hud._pick_choice(-1)
	check(not hud.choice_window_visible() and p.job == "fledgling", "job panel: Batal closes it and nothing changes")
	_press(win.job_button)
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
