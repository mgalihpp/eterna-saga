class_name SettingsWindow
extends UiWindow
## "Pengaturan": resolution, screen mode, VSync, FPS limit, UI scale and graphics quality. Every row is
## [<] value [>]; the choices only count after Terapkan. Kembalikan default applies the defaults at once.
## Applied values go to GameSettings, which saves them to user://settings.cfg.

## Layout, shared by every page: the page tabs, then rows ROW_H apart (controls are 24 high, so 8 px of air),
## then the footer buttons FOOT_H apart after the longest page.
const ROW_H := 36.0
const TOP := 40.0
const CTRL_H := 24.0
const LABEL_W := 150.0
const FOOT_H := 42.0
const BTN_H := 33.0
const MAX_ROWS := 11
const PAGES := ["Tampilan", "Efek", "Suara"]
## Volume page: setting key -> label (the sliders are 0..100 percent of that bus).
const VOLUMES := {"vol_master": "Master", "vol_bgm": "Musik (BGM)", "vol_sfx": "Efek (SFX)", "vol_ui": "Antarmuka (UI)", "vol_voice": "Suara karakter", "vol_ambience": "Suasana"}

var hud: Hud
## key -> {"options": Array of values, "labels": Array of text, "index": int, "value_label": Label, "prev": Button, "next": Button}
var rows: Dictionary = {}
var apply_button: Button
var default_button: Button
var page := 0
var page_buttons: Array[Button] = []
var _pending: Dictionary = {}
var _status: Label
## key -> {"slider": HSlider, "value": Label}
var sliders: Dictionary = {}


func _init(h: Hud) -> void:
	super._init("Pengaturan", Vector2(396, 662))
	hud = h
	position = Vector2(454, 20)
	for i in PAGES.size():
		var tb := UiKit.tab(content, PAGES[i], show_page.bind(i))
		tb.name = "Page%d" % i
		page_buttons.append(tb)
	UiKit.layout_tabs(page_buttons, Vector2.ZERO, content.size.x)
	_add_row(0, "resolution", "Resolusi", GameSettings.RESOLUTIONS, GameSettings.RESOLUTIONS.map(func(r: Vector2i) -> String: return "%dx%d" % [r.x, r.y]))
	_add_row(0, "mode", "Mode layar", [0, 1, 2], GameSettings.MODES)
	_add_row(0, "vsync", "VSync", [true, false], ["Nyala", "Mati"])
	_add_row(0, "fps_cap", "Batas FPS", GameSettings.FPS_CAPS, GameSettings.FPS_CAPS.map(func(c: int) -> String: return "Tanpa batas" if c == 0 else str(c)))
	_add_row(0, "ui_scale", "Skala UI", GameSettings.SCALES, GameSettings.SCALES.map(func(s: float) -> String: return "%d%%" % roundi(s * 100.0)))
	_add_row(0, "show_fps", "Hitung FPS", [false, true], ["Mati", "Nyala"])
	_add_row(1, "smooth", "Filter tekstur", [true, false], ["Halus", "Tajam"])
	_add_row(1, "skill_fx", "Efek skill", [true, false], ["Nyala", "Mati"])
	_add_row(1, "shadows", "Bayangan", [true, false], ["Nyala", "Mati"])
	_add_row(0, "occlusion", "Tembus pandang", [true, false], ["Nyala", "Mati"])
	_add_row(0, "cam_sens", "Kecepatan putar kamera", GameSettings.CAM_SENS, GameSettings.CAM_SENS.map(func(s: int) -> String: return "%d%%" % s))
	_add_row(0, "cam_invert", "Arah putar kamera", [false, true], ["Biasa", "Dibalik"])
	_add_row(0, "cam_reset", "Posisi kamera", [false, true], ["Biarkan", "Atur ulang"])
	_add_row(1, "bloom", "Cahaya efek skill", [true, false], ["Nyala", "Mati"])
	_add_row(1, "hitstop", "Jeda saat kena", [true, false], ["Nyala", "Mati"])
	_add_row(1, "shake", "Getar layar (crit)", [true, false], ["Nyala", "Mati"])
	_add_row(1, "smooth_cam", "Kamera halus", [true, false], ["Nyala", "Mati"])
	_add_row(1, "squash", "Sprite kenyal", [true, false], ["Nyala", "Mati"])
	_add_row(1, "grading", "Warna & siang-malam", [true, false], ["Nyala", "Mati"])
	_add_row(1, "particles", "Daun & debu", [true, false], ["Nyala", "Mati"])
	_add_row(1, "wind", "Pohon bergoyang", [true, false], ["Nyala", "Mati"])
	_add_row(2, "sound", "Suara & musik", [true, false], ["Nyala", "Mati"])  # Heads the Volume page, above the sliders.
	_add_volume_rows()
	var y := TOP + ROW_H * MAX_ROWS + 12.0
	_status = UiKit.label(content, "", 10, "muted", Vector2(0, y))
	_status.size = Vector2(content.size.x, 14)
	y += 22.0
	# Two equal columns across the content width, one gap apart.
	var col := (content.size.x - UiKit.GAP) / 2.0
	var x2 := col + UiKit.GAP
	apply_button = _button("Terapkan", "primary", Vector2(0, y), Vector2(col, BTN_H), apply_pending)
	default_button = _button("Kembalikan default", "normal", Vector2(x2, y), Vector2(col, BTN_H), restore_defaults)
	_button("Reset posisi panel", "normal", Vector2(0, y + FOOT_H), Vector2(col, BTN_H), reset_panels)
	_button("Ulangi tutorial", "normal", Vector2(x2, y + FOOT_H), Vector2(col, BTN_H), replay_tours)
	_button("Simpan game (F10)", "normal", Vector2(0, y + FOOT_H * 2.0), Vector2(col, BTN_H), func() -> void: hud.map.save_game(true))
	_button("Lanjut main", "normal", Vector2(x2, y + FOOT_H * 2.0), Vector2(col, BTN_H), close)
	UiKit.label(content, "Build " + GameSettings.BUILD, 10, "muted", Vector2(0, y + FOOT_H * 3.0 + 4.0))
	sync_from_settings()
	show_page(0)


## Shows one page of settings ("Tampilan" or "Efek & Suara").
func show_page(i: int) -> void:
	page = i
	for key: String in rows:
		var row: Dictionary = rows[key]
		for c: Control in row.controls:
			c.visible = int(row.page) == i
	for key: String in sliders:
		for c: Control in sliders[key].controls:
			c.visible = i == 2
	for j in page_buttons.size():
		UiKit.set_tab_active(page_buttons[j], j == i)
	_refresh()


func _button(text: String, kind: String, pos: Vector2, sz: Vector2, on_press: Callable) -> Button:
	var b := UiKit.button(content, text, kind, on_press)
	if sz.y < 30.0:
		_compact(b)
	b.position = pos
	b.size = sz
	return b


## The framed buttons are 33 px tall by their 9-slice margins; the little row and tab buttons get slimmer
## copies of the frames so a CTRL_H row really is CTRL_H tall (and the rows do not overlap).
func _compact(b: Button) -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb := b.get_theme_stylebox(state).duplicate() as StyleBoxTexture
		sb.content_margin_top = 1.0
		sb.content_margin_bottom = 1.0
		sb.content_margin_left = 4.0
		sb.content_margin_right = 4.0
		b.add_theme_stylebox_override(state, sb)


func _add_row(pg: int, key: String, text: String, options: Array, labels: Array) -> void:
	var idx := 0
	for k: String in rows:
		if int(rows[k].page) == pg:
			idx += 1
	var y := TOP + ROW_H * idx
	var row := {"options": options, "labels": labels, "index": 0, "page": pg, "controls": []}
	var name_l := UiKit.label(content, text, 12, "text", Vector2(0, y + 4))
	# [<] value [>] ends flush with the content's right edge, like the tabs and footer buttons.
	var right := content.size.x
	row.prev = _button("‹", "normal", Vector2(right - 196, y), Vector2(28, CTRL_H), step.bind(key, -1))
	row.value_label = UiKit.label(content, "", 12, "text", Vector2(right - 164, y + 4))
	row.value_label.size = Vector2(132, 18)
	row.value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.next = _button("›", "normal", Vector2(right - 28, y), Vector2(28, CTRL_H), step.bind(key, 1))
	row.controls = [name_l, row.prev, row.value_label, row.next]
	rows[key] = row


## Page 3: one slider per audio bus. Moving a slider changes the volume at once and is saved when let go.
func _add_volume_rows() -> void:
	var i := 1  # Row 0 of this page is the sound switch.
	for key: String in VOLUMES:
		var y := TOP + ROW_H * i
		var name_l := UiKit.label(content, VOLUMES[key], 12, "text", Vector2(0, y + 4))
		var sl := HSlider.new()
		sl.min_value = 0
		sl.max_value = 100
		sl.step = 1
		sl.position = Vector2(LABEL_W, y + 3)
		sl.size = Vector2(content.size.x - LABEL_W - 56, 18)
		sl.value_changed.connect(_on_volume.bind(key))
		sl.drag_ended.connect(_on_volume_saved)
		content.add_child(sl)
		var val := UiKit.label(content, "100%", 12, "text", Vector2(content.size.x - 48, y + 4))
		val.size = Vector2(48, 18)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		sliders[key] = {"slider": sl, "value": val, "controls": [name_l, sl, val]}
		i += 1


func _on_volume(v: float, key: String) -> void:
	_pending[key] = int(v)
	GameSettings.set_volume(key, int(v))
	(sliders[key].value as Label).text = "%d%%" % int(v)
	AudioManager.apply_settings()


func _on_volume_saved(_changed: bool) -> void:
	GameSettings.save_file()
	AudioManager.play_ui("ui_click")


## Moves a row to its previous / next choice (wraps around).
func step(key: String, dir: int) -> void:
	var row: Dictionary = rows[key]
	row.index = posmod(int(row.index) + dir, row.options.size())
	_pending[key] = row.options[row.index]
	_refresh()


func choose(key: String, value: Variant) -> void:
	var row: Dictionary = rows[key]
	var i: int = row.options.find(value)
	if i >= 0:
		row.index = i
		_pending[key] = value
		_refresh()


func value_text(key: String) -> String:
	var row: Dictionary = rows[key]
	return str(row.labels[row.index])


## The rows show what is applied now, dropping any unapplied choice.
func sync_from_settings() -> void:
	_pending = GameSettings.values()
	for key: String in sliders:
		(sliders[key].slider as HSlider).set_value_no_signal(float(_pending[key]))
		(sliders[key].value as Label).text = "%d%%" % int(_pending[key])
	for key: String in rows:
		var row: Dictionary = rows[key]
		row.index = maxi(row.options.find(_pending[key]), 0)
	_refresh()
	_status.text = ""


func _refresh() -> void:
	for key: String in rows:
		var row: Dictionary = rows[key]
		(row.value_label as Label).text = str(row.labels[row.index])
	# The resolution only matters while windowed.
	var windowed: bool = _pending.get("mode", 0) == 0
	var r: Dictionary = rows.resolution
	(r.prev as Button).disabled = not windowed
	(r.next as Button).disabled = not windowed
	(r.value_label as Label).modulate.a = 1.0 if windowed else 0.5


func apply_pending() -> void:
	var reset_cam: bool = bool(_pending.get("cam_reset", false))
	GameSettings.set_values(_pending)
	if reset_cam and hud.map.camera_rig != null:
		hud.map.camera_rig.reset()
	GameSettings.apply(get_window())
	_apply_feel()
	var saved := GameSettings.save_file()
	_status.text = "Pengaturan diterapkan dan disimpan." if saved else "Diterapkan, tapi gagal menyimpan file pengaturan."
	sync_from_settings()
	_status.text = "Pengaturan diterapkan dan disimpan." if saved else "Diterapkan, tapi gagal menyimpan file pengaturan."


func restore_defaults() -> void:
	GameSettings.reset()
	GameSettings.apply(get_window())
	_apply_feel()
	GameSettings.save_file()
	sync_from_settings()
	_status.text = "Pengaturan dikembalikan ke default."


func _apply_feel() -> void:
	if hud.map.feel != null:
		hud.map.feel.apply_settings()


## Every window goes back to where it first opened.
func reset_panels() -> void:
	GameSettings.reset_panels()
	get_tree().call_group("ui_windows", "reset_position")
	hud.reset_minimap()
	GameSettings.save_file()
	_status.text = "Posisi panel dikembalikan."


## Forget the seen tours and show the first one again.
func replay_tours() -> void:
	GameSettings.reset_tours()
	GameSettings.save_file()
	hud.tour.queue.clear()
	hud.tour.skip()
	close()
	hud.tour.trigger("move")


func open() -> void:
	sync_from_settings()
	super.open()
