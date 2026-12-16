class_name SettingsWindow
extends UiWindow
## "Pengaturan": resolution, screen mode, VSync, FPS limit, UI scale and graphics quality. Every row is
## [<] value [>]; the choices only count after Terapkan. Kembalikan default applies the defaults at once.
## Applied values go to GameSettings, which saves them to user://settings.cfg.

const ROW_H := 26.0
const PAGES := ["Tampilan", "Efek & Suara"]

var hud: Hud
## key -> {"options": Array of values, "labels": Array of text, "index": int, "value_label": Label, "prev": Button, "next": Button}
var rows: Dictionary = {}
var apply_button: Button
var default_button: Button
var page := 0
var page_buttons: Array[Button] = []
var _pending: Dictionary = {}
var _status: Label


func _init(h: Hud) -> void:
	super._init("Pengaturan", Vector2(396, 556))
	hud = h
	position = Vector2(454, 30)
	for i in PAGES.size():
		var tb := _button(PAGES[i], "normal", Vector2(i * 188.0, 0), Vector2(184, 24), show_page.bind(i))
		tb.name = "Page%d" % i
		page_buttons.append(tb)
	_add_row(0, "resolution", "Resolusi", GameSettings.RESOLUTIONS, GameSettings.RESOLUTIONS.map(func(r: Vector2i) -> String: return "%dx%d" % [r.x, r.y]))
	_add_row(0, "mode", "Mode layar", [0, 1, 2], GameSettings.MODES)
	_add_row(0, "vsync", "VSync", [true, false], ["Nyala", "Mati"])
	_add_row(0, "fps_cap", "Batas FPS", GameSettings.FPS_CAPS, GameSettings.FPS_CAPS.map(func(c: int) -> String: return "Tanpa batas" if c == 0 else str(c)))
	_add_row(0, "ui_scale", "Skala UI", GameSettings.SCALES, GameSettings.SCALES.map(func(s: float) -> String: return "%d%%" % roundi(s * 100.0)))
	_add_row(0, "show_fps", "Hitung FPS", [false, true], ["Mati", "Nyala"])
	_add_row(1, "smooth", "Filter tekstur", [true, false], ["Halus", "Tajam"])
	_add_row(1, "skill_fx", "Efek skill", [true, false], ["Nyala", "Mati"])
	_add_row(1, "shadows", "Bayangan", [true, false], ["Nyala", "Mati"])
	_add_row(1, "bloom", "Cahaya efek skill", [true, false], ["Nyala", "Mati"])
	_add_row(1, "hitstop", "Jeda saat kena", [true, false], ["Nyala", "Mati"])
	_add_row(1, "shake", "Getar layar (crit)", [true, false], ["Nyala", "Mati"])
	_add_row(1, "smooth_cam", "Kamera halus", [true, false], ["Nyala", "Mati"])
	_add_row(1, "squash", "Sprite kenyal", [true, false], ["Nyala", "Mati"])
	_add_row(1, "grading", "Warna & siang-malam", [true, false], ["Nyala", "Mati"])
	_add_row(1, "particles", "Daun & debu", [true, false], ["Nyala", "Mati"])
	_add_row(1, "wind", "Pohon bergoyang", [true, false], ["Nyala", "Mati"])
	_add_row(1, "sound", "Suara & musik", [true, false], ["Nyala", "Mati"])
	var y := 36.0 + ROW_H * 12.0 + 6.0
	_status = UiKit.label(content, "", 10, "muted", Vector2(0, y))
	_status.size = Vector2(content.size.x, 14)
	apply_button = _button("Terapkan", "primary", Vector2(0, y + 20), Vector2(160, 30), apply_pending)
	default_button = _button("Kembalikan default", "normal", Vector2(168, y + 20), Vector2(172, 30), restore_defaults)
	_button("Reset posisi panel", "normal", Vector2(0, y + 58), Vector2(160, 30), reset_panels)
	_button("Ulangi tutorial", "normal", Vector2(168, y + 58), Vector2(172, 30), replay_tours)
	_button("Simpan game (F10)", "normal", Vector2(0, y + 96), Vector2(160, 30), func() -> void: hud.map.save_game(true))
	_button("Lanjut main", "normal", Vector2(168, y + 96), Vector2(172, 30), close)
	UiKit.label(content, "Build " + GameSettings.BUILD, 10, "muted", Vector2(0, y + 134))
	sync_from_settings()
	show_page(0)


## Shows one page of settings ("Tampilan" or "Efek & Suara").
func show_page(i: int) -> void:
	page = i
	for key: String in rows:
		var row: Dictionary = rows[key]
		for c: Control in row.controls:
			c.visible = int(row.page) == i
	_refresh()


func _button(text: String, kind: String, pos: Vector2, sz: Vector2, on_press: Callable) -> Button:
	var b := UiKit.button(content, text, kind, on_press)
	b.position = pos
	b.size = sz
	return b


func _add_row(pg: int, key: String, text: String, options: Array, labels: Array) -> void:
	var idx := 0
	for k: String in rows:
		if int(rows[k].page) == pg:
			idx += 1
	var y := 36.0 + ROW_H * idx
	var row := {"options": options, "labels": labels, "index": 0, "page": pg, "controls": []}
	var name_l := UiKit.label(content, text, 12, "text", Vector2(0, y + 4))
	row.prev = _button("‹", "normal", Vector2(172, y), Vector2(26, 22), step.bind(key, -1))
	row.value_label = UiKit.label(content, "", 12, "text", Vector2(200, y + 3))
	row.value_label.size = Vector2(132, 18)
	row.value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.next = _button("›", "normal", Vector2(334, y), Vector2(26, 22), step.bind(key, 1))
	row.controls = [name_l, row.prev, row.value_label, row.next]
	rows[key] = row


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
	GameSettings.set_values(_pending)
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
