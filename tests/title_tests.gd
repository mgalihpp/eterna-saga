extends RefCounted
## The main menu (scenes/title/title_screen.tscn): buttons and their states with and without a save, the
## flows behind each button, the dialogs, Esc, the settings window without a HUD, the credits, and the
## layout at several window shapes. `r` is run_tests.gd.

const SCENE := "res://scenes/title/title_screen.tscn"
## Virtual viewport sizes (base 1280x720, stretch "expand") of 16:9, 4:3, 21:9 and 16:10 windows.
const SHAPES := [Vector2i(1280, 720), Vector2i(1280, 960), Vector2i(1707, 720), Vector2i(1280, 800), Vector2i(1920, 1080)]

var r: Object
var _log: Array = []
var _quits := 0


func run(runner: Object) -> void:
	r = runner
	r._delete_save()
	await _test_assets()
	await _test_without_save()
	await _test_with_save()
	await _test_unreadable_save()
	await _test_new_game_flow()
	await _test_esc_and_exit()
	await _test_settings()
	await _test_credits()
	await _test_motion()
	await _test_layouts()
	r._delete_save()


func check(ok: bool, what: String) -> void:
	r.check(ok, "title: " + what)


## A title screen added to the tree (in `parent`, the root by default), watched instead of changing scene.
func _title(parent: Node = null) -> TitleScreen:
	_log.clear()
	_quits = 0
	var t: TitleScreen = load(SCENE).instantiate()
	t.navigate = func(path: String) -> void: _log.append(path)
	t.quit_action = func() -> void: _quits += 1
	(parent if parent != null else r.root).add_child(t)
	await r.process_frame
	await r.process_frame
	t.finish_intro()
	return t


func _save_a_game() -> void:
	await r._new_map(r.GRASSLAND)
	r.player.level = 12
	SaveGame.write(r.player)


func _test_assets() -> void:
	var missing: Array[String] = []
	for icon in ["sprout", "book", "gear", "scroll", "door"]:
		for variant in ["", "_primary", "_danger", "_disabled"]:
			var p := "res://ui/title/icons/icon_%s%s.png" % [icon, variant]
			if not ResourceLoader.exists(p):
				missing.append(p)
	for kind in ["btn_", "btn_primary_", "btn_danger_"]:
		for state in ["normal", "hover", "pressed", "disabled"]:
			var p := "res://ui/title/frames/%s%s.png" % [kind, state]
			if not ResourceLoader.exists(p):
				missing.append(p)
	for f in ["bg/bg_sky@2x", "bg/bg_far@2x", "bg/bg_mid@2x", "bg/bg_near@2x", "bg/cloud_a@2x", "bg/cloud_b@2x", "bg/cloud_c@2x",
			"logo/logo@2x", "logo/sunrays", "frames/menu_card", "frames/window", "frames/inset", "frames/keycap", "frames/scroll_track",
			"frames/scroll_thumb", "frames/btn_close_normal", "frames/btn_close_hover", "frames/btn_close_pressed",
			"icons/menu_cursor", "particles/mote", "particles/seed"]:
		var p := "res://ui/title/%s.png" % f
		if not ResourceLoader.exists(p):
			missing.append(p)
	check(missing.is_empty(), "every image the menu uses is imported (missing: %s)" % str(missing))
	check(FileAccess.file_exists("res://ui/title/credits.json") and JSON.parse_string(FileAccess.get_file_as_string("res://ui/title/credits.json")) is Dictionary, "credits.json parses")
	check(ResourceLoader.exists("res://audio/bgm/bgm_title.ogg"), "the title music exists")


func _test_without_save() -> void:
	var t := await _title()
	check(t.buttons.size() == 5, "five menu buttons")
	check(t.new_button.text == "Mulai Baru" and t.continue_button.text == "Lanjutkan" and t.settings_button.text == "Pengaturan" \
			and t.credits_button.text == "Kredit" and t.quit_button.text == "Keluar", "button labels in order")
	check(t.continue_button.disabled and t.continue_button.sub_text == "Belum ada simpanan", "Lanjutkan is off and says there is no save")
	check(t.continue_button.focus_mode == Control.FOCUS_NONE, "a disabled Lanjutkan cannot take focus")
	check(t.new_button.kind == "primary" and t.continue_button.kind == "normal", "Mulai Baru is the gold button with nothing to continue")
	check(t.get_viewport().gui_get_focus_owner() == t.new_button, "focus starts on Mulai Baru")
	check(t.new_button.get_node(t.new_button.focus_neighbor_bottom) == t.settings_button, "down from Mulai Baru skips the disabled Lanjutkan")
	check(t.new_button.get_node(t.new_button.focus_neighbor_top) == t.quit_button, "up from the first button wraps to Keluar")
	check(t.quit_button.get_node(t.quit_button.focus_neighbor_bottom) == t.new_button, "down from Keluar wraps to the first button")
	for b: TitleButton in t.buttons:
		check(b.size == Vector2(404, 68), "%s is 404x68" % b.text)
		check(b.get_theme_stylebox("hover") != null and b.get_theme_stylebox("pressed") != null and b.get_theme_stylebox("disabled") != null \
				and b.get_theme_stylebox("focus") == b.get_theme_stylebox("hover"), "%s has hover, pressed and disabled faces, and focus looks like hover" % b.text)
	var pressed_face: StyleBoxTexture = t.new_button.get_theme_stylebox("pressed")
	check(pressed_face.content_margin_top == TitleButton.LIP and (t.new_button.get_theme_stylebox("normal") as StyleBoxTexture).content_margin_top == 0.0, "the label drops onto the lip when pressed")
	check((t.continue_button.get_theme_stylebox("disabled") as StyleBoxTexture).texture.resource_path.ends_with("btn_disabled.png"), "disabled Lanjutkan uses the disabled face")
	AudioManager.reset_log()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	t.continue_button._input_while_disabled(click)
	check(AudioManager.was_fired("ui_error"), "a click on the disabled Lanjutkan plays ui_error")
	t.continue_button.pressed.emit()
	check(_log.is_empty() and t.open_window == null, "pressing the disabled Lanjutkan does nothing")
	check(AudioManager.current_music == "bgm_title", "the title music plays")
	check(t.version_label.text.begins_with("Eterna Saga v") and t.version_label.text.contains("Build"), "version text in the corner: %s" % t.version_label.text)
	t.new_button.pressed.emit()
	check(_log == [TitleScreen.PREGAME_SCENE] and t.open_window == null, "Mulai Baru with no save starts the pre-game flow (login first)")
	t.free()


func _test_with_save() -> void:
	await _save_a_game()
	var t := await _title()
	var info := TitleScreen.save_info()
	check(not t.continue_button.disabled and t.continue_button.kind == "primary" and t.new_button.kind == "normal", "with a save Lanjutkan is the gold button")
	check(t.continue_button.sub_text == info.summary and t.continue_button.sub_text.contains("Lv 12") and t.continue_button.sub_text.contains("Padang Embun"), "Lanjutkan shows the save summary: %s" % t.continue_button.sub_text)
	check(t.get_viewport().gui_get_focus_owner() == t.continue_button, "focus starts on Lanjutkan")
	check(t.continue_button.get_node("Deco/Sub").visible, "the sub line is visible")
	check(t.new_button.get_node(t.new_button.focus_neighbor_bottom) == t.continue_button, "down from Mulai Baru reaches Lanjutkan")
	t.continue_button.pressed.emit()
	check(_log == [r.GRASSLAND], "Lanjutkan loads the map the save was made on")
	t.free()
	var t2 := await _title()
	t2.credits_button.pressed.emit()
	check(t2.open_window == t2.credits_dialog, "Kredit opens its window")
	t2.continue_button.pressed.emit()
	check(_log.is_empty(), "menu buttons do nothing while a window is open")
	t2.free()


func _test_unreadable_save() -> void:
	var f := FileAccess.open(SaveGame.path, FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	var t := await _title()
	check(not t.continue_button.disabled and TitleScreen.save_info().is_empty(), "a damaged save still enables Lanjutkan, without details")
	t.continue_button.pressed.emit()
	check(_log == [TitleScreen.GAME_SCENE], "a damaged save continues on the first map (the game then starts fresh)")
	t.free()
	var odd := FileAccess.open(SaveGame.path, FileAccess.WRITE)
	odd.store_string(JSON.stringify({"version": 1, "level": 5, "job": "no_such_job", "map": "res://../../etc/passwd.tscn"}))
	odd.close()
	var info := TitleScreen.save_info()
	check(info.map == TitleScreen.GAME_SCENE and info.job == "No Such Job" and info.level == 5, "an unknown job and a bad map path fall back safely")
	r._delete_save()


func _test_new_game_flow() -> void:
	await _save_a_game()
	var t := await _title()
	t.new_button.pressed.emit()
	check(_log == [TitleScreen.PREGAME_SCENE] and t.open_window == null, "Mulai Baru with a save goes to the pre-game flow without asking")
	check(SaveGame.exists(), "Mulai Baru leaves the old save alone (a new character has a save of its own)")
	t.free()
	# Lanjutkan goes back to the character played last, but only while the save path is still the default.
	var cfg_dir := "user://test_pregame/"
	var old_saves := CharacterSession.saves_dir
	var old_last := CharacterSession.last_path
	CharacterSession.saves_dir = cfg_dir + "saves/"
	CharacterSession.last_path = cfg_dir + "last.cfg"
	DirAccess.make_dir_recursive_absolute(CharacterSession.saves_dir)
	var f := FileAccess.open(CharacterSession.save_path("c1"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": SaveGame.VERSION, "level": 4, "job": "fledgling"}))
	f.close()
	var cfg := ConfigFile.new()
	cfg.set_value("last", "char_id", "c1")
	cfg.save(CharacterSession.last_path)
	check(not CharacterSession.restore_last() and SaveGame.path == r.TEST_SAVE, "a test (or any custom save path) is never redirected")
	var keep := SaveGame.path
	SaveGame.path = SaveGame.DEFAULT_PATH
	check(CharacterSession.restore_last() and SaveGame.path == CharacterSession.save_path("c1"), "Lanjutkan follows the character played last")
	SaveGame.path = keep
	DirAccess.remove_absolute(CharacterSession.save_path("c1"))
	DirAccess.remove_absolute(CharacterSession.last_path)
	CharacterSession.saves_dir = old_saves
	CharacterSession.last_path = old_last
	r._delete_save()


func _test_esc_and_exit() -> void:
	var t := await _title()
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	t._unhandled_input(esc)
	check(t.open_window == t.exit_dialog and t.exit_dialog.visible, "Esc on the menu opens the exit confirm")
	check((t.exit_dialog.default_focus as Button).text == "Batal" and t.get_viewport().gui_get_focus_owner() == t.exit_dialog.default_focus, "Batal has the focus in the exit confirm")
	var quit_btn: Button = t.exit_dialog.body.get_node("Quit")
	check(quit_btn.text == "Keluar" and (quit_btn as TitleButton).kind == "danger", "the exit button is the red one")
	t._unhandled_input(esc)
	await r.create_timer(0.3).timeout
	check(t.open_window == null and not t.exit_dialog.visible and _quits == 0, "Esc again closes it without quitting")
	t.quit_button.pressed.emit()
	check(t.open_window == t.exit_dialog, "Keluar opens the same confirm")
	(t.exit_dialog.body.get_node("Cancel") as Button).pressed.emit()
	await r.create_timer(0.3).timeout
	check(t.open_window == null and _quits == 0, "Batal closes it")
	t.quit_button.pressed.emit()
	quit_btn.pressed.emit()
	check(_quits == 1 and t.leaving, "Keluar in the confirm quits")
	t.free()


func _test_settings() -> void:
	var t := await _title()
	t.settings_button.grab_focus()
	t.settings_button.pressed.emit()
	check(t.open_window == t.settings_window and t.settings_window.visible and t.dim.visible, "Pengaturan opens the settings window")
	var texts: Array[String] = []
	var hidden_save := true
	for c in t.settings_window.content.get_children():
		if c is Button:
			texts.append((c as Button).text)
			if (c as Button).text.begins_with("Simpan game") and c.visible:
				hidden_save = false
	check(texts.has("Terapkan") and texts.has("Kembalikan default"), "it has the normal Terapkan / Kembalikan default buttons")
	check(hidden_save, "the in-game save button is hidden on the menu")
	t.settings_window.step("show_fps", 1)
	t.settings_window.apply_pending()
	check(GameSettings.show_fps, "Terapkan works without a HUD")
	t.settings_window.restore_defaults()
	t.settings_window.reset_panels()
	t.settings_window.replay_tours()
	check(not GameSettings.show_fps, "Kembalikan default, Reset posisi panel and Ulangi tutorial work without a HUD")
	var win_rect := Rect2(t.settings_window.position, t.settings_window.size)
	check(Rect2(Vector2.ZERO, t.get_viewport_rect().size).encloses(win_rect), "the settings window fits the screen: %s" % str(win_rect))
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	t._unhandled_input(esc)
	check(t.open_window == null and not t.settings_window.visible and not t.dim.visible, "Esc closes the settings window and the dim")
	check(t.get_viewport().gui_get_focus_owner() == t.settings_button, "focus returns to Pengaturan")
	t.settings_button.pressed.emit()
	t.settings_window.close()
	check(t.open_window == null and not t.dim.visible, "the window's own X closes it too")
	GameSettings.reset()
	t.free()


func _test_credits() -> void:
	var t := await _title()
	t.credits_button.pressed.emit()
	await r.process_frame
	var all := ""
	var engine_license := ""
	for l in t.credits_scroll.get_child(0).get_children():
		if l is Label:
			all += (l as Label).text + "\n"
			if l.name == "EngineLicense":
				engine_license = (l as Label).text
	for want in ["Eterna Saga", "Pembuat", "Seni & Audio", "Suara (CC0)", "Font", "Engine", "Terima kasih", "Godot Engine"]:
		check(all.contains(want), "credits mention " + want)
	check(engine_license.length() > 100 and engine_license.contains("MIT"), "Godot's licence text sits under Engine")
	check(t.credits_dialog.default_focus is TitleButton and (t.credits_dialog.default_focus as TitleButton).kind == "primary" and (t.credits_dialog.default_focus as TitleButton).text == "Tutup", "Tutup is the gold default button")
	check(t.credits_dialog.has_node("CloseX"), "the credits window has an X")
	t._process(3.0)
	check(t._credits_auto, "the credits scroll by themselves")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	t._credits_input(wheel)
	check(not t._credits_auto, "any scroll input stops the automatic scroll")
	(t.credits_dialog.default_focus as Button).pressed.emit()
	await r.create_timer(0.3).timeout
	check(t.open_window == null and not t.credits_dialog.visible, "Tutup closes the credits")
	t.free()


func _test_motion() -> void:
	var t := await _title()
	check(t.layers.size() == 5, "five background layers")
	check(t.clouds.size() == 5, "five drifting clouds")
	t.parallax = Vector2(1, 0.5)
	t._process(0.0)
	var sky: float = (t.layers.Sky as Control).position.x
	var far: float = (t.layers.Far as Control).position.x
	var near: float = (t.layers.Near as Control).position.x
	check(sky < far and far < near and is_equal_approx(near * t.bg_scale, 28.0), "parallax moves the near layer most (28 px) and the sky least")
	t.clouds[0].position.x = TitleScreen.BG.x + 1.0
	t._process(0.01)
	check(t.clouds[0].position.x < 0.0, "a cloud that drifts off the right edge wraps to the left")
	var before := t.rays.rotation_degrees
	t._process(1.0)
	check(is_equal_approx(t.rays.rotation_degrees - before, 2.0), "the sun rays turn 2 degrees a second")
	check(t.motes.size() == 2 and t.motes[0].amount == 18 and t.motes[1].amount == 6, "18 motes and 6 seeds")
	t.parallax = Vector2.ZERO
	t.mouse_mode = false
	var key := InputEventKey.new()
	key.keycode = KEY_DOWN
	key.pressed = true
	t._input(key)
	check(t.hints.visible, "keyboard input shows the key hints")
	var motion := InputEventMouseMotion.new()
	t._input(motion)
	check(not t.hints.visible and t.mouse_mode, "mouse input hides them")
	t.free()


func _test_layouts() -> void:
	var failures: Array[String] = []
	for shape: Vector2i in SHAPES:
		var sv := SubViewport.new()
		sv.size = shape
		sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
		r.root.add_child(sv)
		var t := await _title(sv)
		var vs := Vector2(shape)
		var screen := Rect2(Vector2.ZERO, vs)
		var bg := Rect2(t.background.position, TitleScreen.BG * t.bg_scale)
		if bg.position.x > 0.5 or bg.position.y > 0.5 or bg.end.x < vs.x - 0.5 or bg.end.y < vs.y - 0.5:
			failures.append("%s: background %s does not cover the screen" % [shape, bg])
		for part: Control in [t.logo, t.card, t.cursor]:
			var rect := part.get_global_rect()
			if not screen.encloses(rect):
				failures.append("%s: %s %s leaves the screen" % [shape, part.name, rect])
		var card_rect := t.card.get_global_rect()
		for b: TitleButton in t.buttons:
			var br := b.get_global_rect()
			if not card_rect.encloses(br):
				failures.append("%s: %s %s is outside the card" % [shape, b.text, br])
		for d: TitleDialog in [t.exit_dialog, t.credits_dialog]:
			var dr := d.get_global_rect()
			if not screen.encloses(dr):
				failures.append("%s: %s %s leaves the screen" % [shape, d.name, dr])
			if absf(dr.get_center().x - vs.x * 0.5) > 1.0 or absf(dr.get_center().y - vs.y * 0.5) > 1.0:
				failures.append("%s: %s is not centred (%s)" % [shape, d.name, dr.get_center()])
		t.settings_button.pressed.emit()
		var sr := t.settings_window.get_global_rect()
		if not screen.encloses(sr):
			failures.append("%s: settings window %s leaves the screen" % [shape, sr])
		t.close_window()
		var corner := t.version_label.get_global_rect()
		var hr := t.hints.get_global_rect()
		if not screen.encloses(corner) or not screen.encloses(hr) or corner.intersects(hr):
			failures.append("%s: corner text %s / %s" % [shape, corner, hr])
		var centre := t.group.get_global_rect().get_center()
		if centre.distance_to(vs * 0.5) > 1.0:
			failures.append("%s: the menu group is off-centre %s" % [shape, centre])
		sv.free()
	check(failures.is_empty(), "layout fits every window shape" + ("" if failures.is_empty() else ": " + "; ".join(failures)))
