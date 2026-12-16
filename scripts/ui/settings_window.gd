class_name SettingsWindow
extends UiWindow
## "Pengaturan": resolution, screen mode, VSync, FPS limit, UI scale and graphics quality. Every row is
## [<] value [>]; the choices only count after Terapkan. Kembalikan default applies the defaults at once.
## Applied values go to GameSettings, which saves them to user://settings.cfg.

const ROW_H := 28.0

var hud: Hud
## key -> {"options": Array of values, "labels": Array of text, "index": int, "value_label": Label, "prev": Button, "next": Button}
var rows: Dictionary = {}
var apply_button: Button
var default_button: Button
var _pending: Dictionary = {}
var _status: Label


func _init(h: Hud) -> void:
	super._init("Pengaturan", Vector2(372, 480))
	hud = h
	position = Vector2(454, 50)
	_add_row("resolution", "Resolusi", GameSettings.RESOLUTIONS, GameSettings.RESOLUTIONS.map(func(r: Vector2i) -> String: return "%dx%d" % [r.x, r.y]))
	_add_row("mode", "Mode layar", [0, 1, 2], GameSettings.MODES)
	_add_row("vsync", "VSync", [true, false], ["Nyala", "Mati"])
	_add_row("fps_cap", "Batas FPS", GameSettings.FPS_CAPS, GameSettings.FPS_CAPS.map(func(c: int) -> String: return "Tanpa batas" if c == 0 else str(c)))
	_add_row("ui_scale", "Skala UI", GameSettings.SCALES, GameSettings.SCALES.map(func(s: float) -> String: return "%d%%" % roundi(s * 100.0)))
	_add_row("smooth", "Filter tekstur", [true, false], ["Halus", "Tajam"])
	_add_row("skill_fx", "Efek skill", [true, false], ["Nyala", "Mati"])
	_add_row("shadows", "Bayangan", [true, false], ["Nyala", "Mati"])
	_add_row("show_fps", "Hitung FPS", [false, true], ["Mati", "Nyala"])
	var y := 8.0 + ROW_H * rows.size() + 6.0
	_status = UiKit.label(content, "", 10, "muted", Vector2(0, y))
	_status.size = Vector2(content.size.x, 14)
	apply_button = _button("Terapkan", "primary", Vector2(0, y + 20), Vector2(160, 30), apply_pending)
	default_button = _button("Kembalikan default", "normal", Vector2(168, y + 20), Vector2(172, 30), restore_defaults)
	_button("Reset posisi panel", "normal", Vector2(0, y + 58), Vector2(160, 30), reset_panels)
	_button("Ulangi tutorial", "normal", Vector2(168, y + 58), Vector2(172, 30), replay_tours)
	_button("Simpan game (F10)", "normal", Vector2(0, y + 96), Vector2(160, 30), func() -> void: hud.map.save_game(true))
	_button("Lanjut main", "normal", Vector2(168, y + 96), Vector2(172, 30), close)
	sync_from_settings()


func _button(text: String, kind: String, pos: Vector2, sz: Vector2, on_press: Callable) -> Button:
	var b := UiKit.button(content, text, kind, on_press)
	b.position = pos
	b.size = sz
	return b


func _add_row(key: String, text: String, options: Array, labels: Array) -> void:
	var y := 8.0 + ROW_H * rows.size()
	UiKit.label(content, text, 12, "text", Vector2(0, y + 4))
	var row := {"options": options, "labels": labels, "index": 0}
	row.prev = _button("‹", "normal", Vector2(142, y), Vector2(26, 24), step.bind(key, -1))
	row.value_label = UiKit.label(content, "", 12, "text", Vector2(170, y + 4))
	row.value_label.size = Vector2(132, 18)
	row.value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.next = _button("›", "normal", Vector2(304, y), Vector2(26, 24), step.bind(key, 1))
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
	var saved := GameSettings.save_file()
	_status.text = "Pengaturan diterapkan dan disimpan." if saved else "Diterapkan, tapi gagal menyimpan file pengaturan."
	sync_from_settings()
	_status.text = "Pengaturan diterapkan dan disimpan." if saved else "Diterapkan, tapi gagal menyimpan file pengaturan."


func restore_defaults() -> void:
	GameSettings.reset()
	GameSettings.apply(get_window())
	GameSettings.save_file()
	sync_from_settings()
	_status.text = "Pengaturan dikembalikan ke default."


## Every window goes back to where it first opened.
func reset_panels() -> void:
	GameSettings.reset_panels()
	get_tree().call_group("ui_windows", "reset_position")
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
