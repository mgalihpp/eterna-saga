class_name TitleScreen
extends Control
## The main menu. Layout, sizes and motion come from res://ui/title/main_menu_spec.json (1920x1080 design):
## a 4-layer parallax meadow, the logo over turning sun rays, a card of five buttons, and the Kredit,
## Keluar, Mulai Baru and Pengaturan windows over a dimmed screen. The title music is AudioManager "title".

const DIR := "res://ui/title/"
## Used when project.godot has no application/config/version.
const VERSION := "0.1.0"
const GAME_SCENE := "res://scenes/test/grassland_test.tscn"
const DESIGN := Vector2(1920, 1080)
const BG := Vector2(2560, 1080)
## The background is a little larger than "cover" so the parallax never shows an edge.
const OVERSCAN := 1.05
const PARALLAX := {"Sky": 4.0, "Clouds": 6.0, "Far": 8.0, "Mid": 16.0, "Near": 28.0}
## [file, x, y, scale, speed px/s]
const CLOUDS := [["cloud_c", 520, 120, 1.0, 9.0], ["cloud_a", 1760, 80, 1.0, 12.0], ["cloud_b", 1180, 250, 0.9, 14.0],
	["cloud_b", 2240, 300, 0.75, 10.0], ["cloud_a", 120, 330, 0.7, 8.0]]
const ITEMS := [
	{"id": "new_game", "node": "NewGame", "label": "Mulai Baru", "icon": "sprout"},
	{"id": "continue", "node": "Continue", "label": "Lanjutkan", "icon": "book"},
	{"id": "settings", "node": "Settings", "label": "Pengaturan", "icon": "gear"},
	{"id": "credits", "node": "Credits", "label": "Kredit", "icon": "scroll"},
	{"id": "quit", "node": "Quit", "label": "Keluar", "icon": "door"},
]
const MAP_NAMES := {
	"res://scenes/test/grassland_test.tscn": "Padang Embun",
	"res://scenes/test/movement_test.tscn": "Lapangan Latihan",
}
const CARD_POS := Vector2(730, 430)
const CARD_PAD := 28.0
const BUTTON_STEP := 78.0
const CREDITS_SCROLL_SPEED := 24.0
const INK := Color("#2e1a24")
const CREAM := Color("#fff4dc")

## Tests set these to watch where the menu goes instead of changing scene or quitting.
var navigate := Callable()
var quit_action := Callable()

var background: Control
var layers: Dictionary = {}
var clouds: Array[Sprite2D] = []
var group: Control
var rays: TextureRect
var logo: TextureRect
var card: PanelContainer
var buttons: Array[TitleButton] = []
var new_button: TitleButton
var continue_button: TitleButton
var settings_button: TitleButton
var credits_button: TitleButton
var quit_button: TitleButton
var cursor: TextureRect
var version_label: Label
var hints: HBoxContainer
var overlay: Control
var dim: ColorRect
var fade: ColorRect
var exit_dialog: TitleDialog
var newgame_dialog: TitleDialog
var newgame_sub: Label
var credits_dialog: TitleDialog
var credits_scroll: ScrollContainer
var settings_window: TitleSettings
var motes: Array[CPUParticles2D] = []

## The window that is open over the menu (null = the menu itself).
var open_window: Control
var leaving := false
var ui_scale := 1.0
var bg_scale := 1.0
var parallax := Vector2.ZERO
var mouse_mode := false
var _credits_auto := true
var _credits_y := 0.0
var _return_focus: Control
var _intro_tween: Tween
var _cursor_tween: Tween
var _window_tween: Tween
var _dim_alpha := 1.0


func _ready() -> void:
	GameSettings.startup(get_window())
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_motes()
	_build_group()
	_build_corner_text()
	_build_overlay()
	get_viewport().size_changed.connect(_layout)
	_layout()
	refresh_save()
	AudioManager.title_screen()
	_intro()


# --- build -----------------------------------------------------------------------------------------

func _texture(path: String) -> Texture2D:
	return load(DIR + path)


func _image(path: String, rect: Rect2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = _texture(path)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.position = rect.position
	t.size = rect.size
	return t


func _build_background() -> void:
	background = Control.new()
	background.name = "Background"
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.size = BG
	add_child(background)
	for layer in ["Sky", "Clouds", "Far", "Mid", "Near"]:
		var n: CanvasItem
		if layer == "Clouds":
			n = Node2D.new()
		else:
			n = _image("bg/bg_%s@2x.png" % layer.to_lower(), Rect2(Vector2.ZERO, BG))
		n.name = layer
		background.add_child(n)
		layers[layer] = n
	for c: Array in CLOUDS:
		var s := Sprite2D.new()
		s.texture = _texture("bg/%s@2x.png" % c[0])
		s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		s.centered = false
		s.scale = Vector2.ONE * float(c[3]) * 0.5
		s.position = Vector2(c[1], c[2])
		layers["Clouds"].add_child(s)
		clouds.append(s)


func _build_motes() -> void:
	# 18 motes rise slowly, 6 seeds drift right. Both fade in and out over their life.
	motes.append(_particles("particles/mote.png", 18, 14.0, Vector2(0, -1), 15.0, Vector2(6, 12), Vector2(6, 14)))
	motes.append(_particles("particles/seed.png", 6, 40.0, Vector2(1, 0), 12.0, Vector2(20, 35), Vector2(10, 18)))


func _particles(tex: String, amount: int, life: float, dir: Vector2, spread: float, speed: Vector2, px: Vector2) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = tex.get_file().get_basename().capitalize() + "s"
	p.texture = _texture(tex)
	p.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(640, 360)
	p.direction = dir
	p.spread = spread
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.scale_amount_min = px.x / 32.0
	p.scale_amount_max = px.y / 32.0
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	p.color_ramp = g
	add_child(p)
	return p


func _build_group() -> void:
	group = Control.new()
	group.name = "Group"
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group.size = DESIGN
	add_child(group)
	var sun := Vector2(530.0 + 430.0, 54.0 + 135.9)
	rays = _image("logo/sunrays.png", Rect2(sun - Vector2(620, 620), Vector2(1240, 1240)))
	rays.name = "Rays"
	rays.pivot_offset = Vector2(620, 620)
	group.add_child(rays)
	logo = _image("logo/logo@2x.png", Rect2(530, 54, 860, 370))
	logo.name = "Logo"
	logo.pivot_offset = Vector2(430, 185)
	group.add_child(logo)
	card = PanelContainer.new()
	card.name = "Card"
	card.position = CARD_POS
	card.custom_minimum_size = Vector2(460, 436)
	var box := StyleBoxTexture.new()
	box.texture = _texture("frames/menu_card.png")
	box.texture_margin_left = 44
	box.texture_margin_top = 44
	box.texture_margin_right = 44
	box.texture_margin_bottom = 52
	box.expand_margin_left = 16
	box.expand_margin_top = 16
	box.expand_margin_right = 16
	box.expand_margin_bottom = 24
	box.content_margin_left = CARD_PAD
	box.content_margin_top = CARD_PAD
	box.content_margin_right = CARD_PAD
	box.content_margin_bottom = CARD_PAD
	card.add_theme_stylebox_override("panel", box)
	group.add_child(card)
	var list := VBoxContainer.new()
	list.name = "Buttons"
	list.add_theme_constant_override("separation", 10)
	card.add_child(list)
	for item: Dictionary in ITEMS:
		var b := TitleButton.new()
		b.name = item.node
		b.setup(item.label, "normal", item.icon)
		b.pressed.connect(_pressed.bind(item.id))
		b.focus_entered.connect(_move_cursor.bind(b))
		list.add_child(b)
		buttons.append(b)
	new_button = buttons[0]
	continue_button = buttons[1]
	settings_button = buttons[2]
	credits_button = buttons[3]
	quit_button = buttons[4]
	cursor = _image("icons/menu_cursor.png", Rect2(Vector2.ZERO, Vector2(30, 30)))
	cursor.name = "Cursor"
	group.add_child(cursor)


func _outlined(l: Label, size_px: int) -> void:
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", CREAM)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_corner_text() -> void:
	version_label = Label.new()
	version_label.name = "Version"
	version_label.text = version_text()
	_outlined(version_label, 15)
	add_child(version_label)
	hints = HBoxContainer.new()
	hints.name = "Hints"
	hints.add_theme_constant_override("separation", 8)
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hints)
	for h: Array in [["↑", ""], ["↓", "Pilih"], ["Enter", "Konfirmasi"], ["Esc", "Kembali"]]:
		hints.add_child(_keycap(h[0]))
		if h[1] != "":
			var l := Label.new()
			l.text = h[1]
			_outlined(l, 15)
			hints.add_child(l)
			if h[0] != "Esc":
				var gap := Control.new()
				gap.custom_minimum_size = Vector2(4, 0)
				gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
				hints.add_child(gap)


func _keycap(key: String) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxTexture.new()
	box.texture = _texture("frames/keycap.png")
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		box.set_texture_margin(side, 8)
		box.set_content_margin(side, 3 if side == SIDE_TOP or side == SIDE_BOTTOM else 8)
	pc.add_theme_stylebox_override("panel", box)
	var l := Label.new()
	l.text = key
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color("#3e2a22"))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(l)
	return pc


func _build_overlay() -> void:
	overlay = Control.new()
	overlay.name = "Overlay"
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	dim = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(INK, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.visible = false
	overlay.add_child(dim)
	_build_exit()
	_build_newgame()
	_build_credits()
	settings_window = TitleSettings.new()
	settings_window.closed.connect(_closed_window.bind(settings_window))
	overlay.add_child(settings_window)
	fade = ColorRect.new()
	fade.name = "Fade"
	fade.color = Color.BLACK
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.modulate.a = 0.0
	fade.visible = false
	overlay.add_child(fade)


func _build_exit() -> void:
	exit_dialog = TitleDialog.new("Keluar", Vector2(560, 262))
	exit_dialog.name = "ExitDialog"
	exit_dialog.line("Keluar dari Eterna Saga?", 98, 26, TitleDialog.PLUM, true)
	exit_dialog.line("Progres terakhir sudah tersimpan otomatis.", 134, 15, TitleDialog.MUTED)
	var row := exit_dialog.button_row([{"id": "cancel", "label": "Batal", "style": "normal", "focus": true},
		{"id": "quit", "label": "Keluar", "style": "danger"}], Vector2(220, 60), 164)
	row[0].pressed.connect(close_window)
	row[1].pressed.connect(_quit)
	exit_dialog.close_requested.connect(close_window)
	overlay.add_child(exit_dialog)


func _build_newgame() -> void:
	newgame_dialog = TitleDialog.new("Mulai Baru", Vector2(600, 280))
	newgame_dialog.name = "NewGameDialog"
	newgame_dialog.line("Mulai petualangan baru?", 98, 26, TitleDialog.PLUM, true)
	newgame_sub = newgame_dialog.line("", 142, 15, TitleDialog.MUTED, false, 520.0)
	var row := newgame_dialog.button_row([{"id": "cancel", "label": "Batal", "style": "normal", "focus": true},
		{"id": "confirm", "label": "Mulai Baru", "style": "danger"}], Vector2(230, 60), 182)
	row[0].pressed.connect(close_window)
	row[1].pressed.connect(_confirm_new_game)
	newgame_dialog.close_requested.connect(close_window)
	overlay.add_child(newgame_dialog)


func _build_credits() -> void:
	credits_dialog = TitleDialog.new("Kredit", Vector2(760, 720), true)
	credits_dialog.name = "CreditsWindow"
	var inset := Panel.new()
	inset.name = "Inset"
	inset.position = Vector2(24, 20)
	inset.size = Vector2(714, 540)
	inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxTexture.new()
	box.texture = _texture("frames/inset.png")
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		box.set_texture_margin(side, 14)
	inset.add_theme_stylebox_override("panel", box)
	credits_dialog.body.add_child(inset)
	credits_scroll = ScrollContainer.new()
	credits_scroll.name = "Scroll"
	credits_scroll.position = Vector2(8, 10)
	credits_scroll.size = Vector2(inset.size.x - 16.0, inset.size.y - 20.0)
	credits_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inset.add_child(credits_scroll)
	_style_scrollbar(credits_scroll.get_v_scroll_bar())
	credits_scroll.gui_input.connect(_credits_input)
	credits_scroll.get_v_scroll_bar().gui_input.connect(_credits_input)
	var list := VBoxContainer.new()
	list.name = "List"
	list.custom_minimum_size.x = credits_scroll.size.x - 20.0
	list.add_theme_constant_override("separation", 4)
	credits_scroll.add_child(list)
	fill_credits(list, list.custom_minimum_size.x - 24.0)
	var close := TitleButton.new()
	close.name = "Close"
	close.setup("Tutup", "primary", "", Vector2(220, 60), 0.0)
	close.position = Vector2(270, 623.0 - TitleDialog.HEADER)
	close.pressed.connect(close_window)
	credits_dialog.body.add_child(close)
	credits_dialog.default_focus = close
	credits_dialog.close_requested.connect(close_window)
	overlay.add_child(credits_dialog)


func _style_scrollbar(bar: VScrollBar) -> void:
	for slot in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]:
		var s := StyleBoxTexture.new()
		s.texture = _texture("frames/scroll_track.png" if slot == "scroll" else "frames/scroll_thumb.png")
		s.texture_margin_top = 6
		s.texture_margin_bottom = 6
		bar.add_theme_stylebox_override(slot, s)
	bar.custom_minimum_size.x = 12


## The credits text from credits.json, then Godot's licence under Engine (the MIT notice has to ship).
func fill_credits(list: VBoxContainer, width: float) -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "credits.json"))
	if not data is Dictionary:
		data = {"title": "Eterna Saga", "sections": []}
	list.add_child(_credit_label(str(data.get("title", "Eterna Saga")), 34, TitleDialog.PLUM, true, width))
	if str(data.get("tagline", "")) != "":
		list.add_child(_credit_label(str(data.tagline), 15, TitleDialog.MUTED, false, width))
	for section: Dictionary in data.get("sections", []):
		list.add_child(_gap(14))
		list.add_child(_credit_label(str(section.get("heading", "")), 24, TitleDialog.PLUM, true, width))
		for ln: Dictionary in section.get("lines", []):
			list.add_child(_gap(4))
			if str(ln.get("role", "")) != "":
				list.add_child(_credit_label(str(ln.role).to_upper(), 13, TitleDialog.MUTED, false, width))
			list.add_child(_credit_label(str(ln.get("name", "")), 18, TitleDialog.INK, false, width))
			if str(ln.get("note", "")) != "":
				list.add_child(_credit_label(str(ln.note), 13, TitleDialog.MUTED, false, width))
		if section.get("heading", "") == "Engine":
			list.add_child(_gap(6))
			var lic := _credit_label(Engine.get_license_text().strip_edges(), 11, TitleDialog.MUTED, false, width)
			lic.name = "EngineLicense"
			lic.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			list.add_child(lic)
	list.add_child(_gap(20))


func _credit_label(text: String, size_px: int, color: Color, title_font: bool, width: float) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if title_font:
		l.add_theme_font_override("font", UiDB.title_font())
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	return l


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


# --- layout and motion -----------------------------------------------------------------------------

## Everything fits any window: the background covers it, the logo and card keep their 16:9 frame in the
## middle (scaled by the smaller side), the corner text and the windows are scaled the same way.
func _layout() -> void:
	var vs := get_viewport_rect().size
	ui_scale = minf(vs.x / DESIGN.x, vs.y / DESIGN.y)
	bg_scale = maxf(vs.x / BG.x, vs.y / BG.y) * OVERSCAN
	background.scale = Vector2.ONE * bg_scale
	background.position = (vs - BG * bg_scale) * 0.5
	group.scale = Vector2.ONE * ui_scale
	group.position = (vs - DESIGN * ui_scale) * 0.5
	for p in motes:
		p.position = vs * 0.5
		p.emission_rect_extents = vs * 0.5
	for d: TitleDialog in [exit_dialog, newgame_dialog, credits_dialog]:
		d.pivot_offset = d.size * 0.5
		d.position = (vs - d.size) * 0.5
		if d != open_window:
			d.scale = Vector2.ONE * ui_scale
	_place_settings()
	version_label.scale = Vector2.ONE * ui_scale
	version_label.position = Vector2(28.0 * ui_scale, vs.y - (28.0 + version_label.get_combined_minimum_size().y) * ui_scale)
	hints.size = hints.get_combined_minimum_size()
	hints.scale = Vector2.ONE * ui_scale
	hints.position = vs - (Vector2(28, 28) + hints.size) * ui_scale
	if not leaving and not buttons.is_empty():
		_place_cursor(_focused_button(), false)


func _place_settings() -> void:
	var vs := get_viewport_rect().size
	settings_window.position = ((vs - settings_window.size) * 0.5).max(Vector2.ZERO)


func _process(delta: float) -> void:
	var vs := get_viewport_rect().size
	var target := Vector2.ZERO
	if mouse_mode:
		var m := get_local_mouse_position()
		target = -((m / vs) - Vector2(0.5, 0.5)).clampf(-0.5, 0.5) * 2.0
	parallax = parallax.lerp(target, 1.0 - exp(-6.0 * delta))
	for layer: String in PARALLAX:
		(layers[layer] as CanvasItem).set("position", parallax * float(PARALLAX[layer]) / bg_scale)
	for i in clouds.size():
		var c := clouds[i]
		c.position.x += float(CLOUDS[i][4]) * delta
		if c.position.x > BG.x:
			c.position.x = -c.texture.get_width() * c.scale.x
	rays.rotation_degrees += 2.0 * delta
	rays.self_modulate.a = 0.875 + 0.125 * sin(Time.get_ticks_msec() / 1000.0 * TAU / 6.0)
	if open_window == credits_dialog and _credits_auto:
		_credits_y += CREDITS_SCROLL_SPEED * delta
		credits_scroll.scroll_vertical = maxi(0, int(_credits_y))
		if _credits_y > credits_scroll.get_v_scroll_bar().max_value:
			_credits_auto = false


## Elements fade in one after another; the buttons come in a beat apart.
func _intro() -> void:
	var items: Array[CanvasItem] = [background, rays, logo, card, version_label, hints, cursor]
	for n in items + buttons:
		n.modulate.a = 0.0
	for p in motes:
		p.modulate.a = 0.0
	logo.scale = Vector2.ONE * 0.94
	card.position.y = CARD_POS.y + 12.0
	_intro_tween = create_tween().set_parallel(true)
	var t := _intro_tween
	t.tween_property(background, "modulate:a", 1.0, 0.8)
	for p in motes:
		t.tween_property(p, "modulate:a", 1.0, 0.8)
	t.tween_property(rays, "modulate:a", 1.0, 0.8)
	t.tween_property(logo, "modulate:a", 1.0, 0.7).set_delay(0.3)
	t.tween_property(logo, "scale", Vector2.ONE, 0.7).set_delay(0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(card, "modulate:a", 1.0, 0.4).set_delay(0.6)
	t.tween_property(card, "position:y", CARD_POS.y, 0.4).set_delay(0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for i in buttons.size():
		t.tween_property(buttons[i], "modulate:a", 1.0, 0.25).set_delay(0.7 + 0.06 * i)
	t.tween_property(cursor, "modulate:a", 1.0, 0.3).set_delay(1.0)
	t.tween_property(version_label, "modulate:a", 1.0, 0.4).set_delay(1.1)
	t.tween_property(hints, "modulate:a", 1.0, 0.4).set_delay(1.1)


## Jumps to the end of the intro (tests, and nobody needs to wait for it twice).
func finish_intro() -> void:
	if _intro_tween != null and _intro_tween.is_valid():
		_intro_tween.kill()
	var items: Array[CanvasItem] = [background, rays, logo, card, version_label, hints, cursor]
	for n in items + buttons:
		n.modulate.a = 1.0
	for p in motes:
		p.modulate.a = 1.0
	logo.scale = Vector2.ONE
	card.position.y = CARD_POS.y


func _focused_button() -> TitleButton:
	var f := get_viewport().gui_get_focus_owner()
	return f as TitleButton if f in buttons else _default_button()


func _place_cursor(b: TitleButton, animate := true) -> void:
	if b == null:
		return
	var i := buttons.find(b)
	var to := Vector2(CARD_POS.x + CARD_PAD - 6.0 - 15.0, CARD_POS.y + CARD_PAD + BUTTON_STEP * i + (68.0 - TitleButton.LIP) * 0.5 - 15.0)
	if _cursor_tween != null and _cursor_tween.is_valid():
		_cursor_tween.kill()
	if animate and cursor.modulate.a > 0.0:
		_cursor_tween = create_tween()
		_cursor_tween.tween_property(cursor, "position", to, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		cursor.position = to


func _move_cursor(b: TitleButton) -> void:
	_place_cursor(b)


# --- save and buttons ------------------------------------------------------------------------------

static func version_text() -> String:
	var v := str(ProjectSettings.get_setting("application/config/version", ""))
	return "Eterna Saga v%s · Build %s" % [v if v != "" else VERSION, GameSettings.BUILD]


## What the save file says about the character: {} with no (readable) save, else job, level, map and a one-line summary.
static func save_info() -> Dictionary:
	if not SaveGame.exists():
		return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.path))
	if not d is Dictionary:
		return {}
	var job := str(d.get("job", "fledgling"))
	var job_name := str(SkillDB.job_info(job).name) if SkillDB.has_job(job) else job.capitalize()
	var level := clampi(int(d.get("level", 1)), 1, 999)
	var map_path := str(d.get("map", SaveGame.FIRST_MAP))
	if not (map_path.begins_with("res://") and map_path.ends_with(".tscn") and ResourceLoader.exists(map_path)):
		map_path = GAME_SCENE
	var place := map_name(map_path)
	return {"job": job_name, "level": level, "map": map_path, "place": place, "summary": "%s Lv %d · %s" % [job_name, level, place]}


static func map_name(path: String) -> String:
	return str(MAP_NAMES.get(path, path.get_file().get_basename().capitalize()))


## Re-reads the save: Lanjutkan is on and gold with a save, off with "Belum ada simpanan" without one;
## Mulai Baru is the gold one when there is nothing to continue.
func refresh_save() -> void:
	var has := SaveGame.exists()
	var info := save_info()
	continue_button.sub_text = str(info.get("summary", "Simpanan ditemukan")) if has else "Belum ada simpanan"
	continue_button.kind = "primary" if has else "normal"
	continue_button.set_enabled(has)
	new_button.kind = "normal" if has else "primary"
	new_button.refresh()
	var live: Array[TitleButton] = []
	for b in buttons:
		if not b.disabled:
			live.append(b)
	for i in live.size():
		var prev := live[(i - 1 + live.size()) % live.size()]
		var next := live[(i + 1) % live.size()]
		live[i].focus_neighbor_top = live[i].get_path_to(prev)
		live[i].focus_neighbor_bottom = live[i].get_path_to(next)
		live[i].focus_previous = live[i].get_path_to(prev)
		live[i].focus_next = live[i].get_path_to(next)
	if open_window == null and not leaving:
		var d := _default_button()
		d.grab_focus()
		_place_cursor(d, false)


func _default_button() -> TitleButton:
	return continue_button if not continue_button.disabled else new_button


func _pressed(id: String) -> void:
	if leaving or open_window != null:
		return
	match id:
		"new_game":
			if SaveGame.exists():
				newgame_sub.text = "Simpanan lama (%s) akan diganti. Ini tidak bisa dibatalkan." % str(save_info().get("summary", "tanpa rincian"))
				open_dialog(newgame_dialog)
			else:
				_begin(GAME_SCENE)
		"continue":
			if continue_button.disabled:
				return
			_begin(str(save_info().get("map", GAME_SCENE)))
		"settings":
			open_settings()
		"credits":
			_credits_auto = true
			_credits_y = -CREDITS_SCROLL_SPEED * 1.5
			credits_scroll.scroll_vertical = 0
			open_dialog(credits_dialog)
		"quit":
			open_dialog(exit_dialog)


func _confirm_new_game() -> void:
	if SaveGame.exists():
		DirAccess.remove_absolute(SaveGame.path)
	_begin(GAME_SCENE)


## Into the game: the screen fades to black, then the map scene loads (which loads the save, if any).
func _begin(scene_path: String) -> void:
	if leaving:
		return
	leaving = true
	if navigate.is_valid():
		navigate.call(scene_path)
		return
	await _fade_out()
	get_tree().change_scene_to_file(scene_path)


func _quit() -> void:
	if leaving:
		return
	leaving = true
	if quit_action.is_valid():
		quit_action.call()
		return
	AudioManager.play_music("")
	await _fade_out()
	get_tree().quit()


func _fade_out() -> void:
	fade.visible = true
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var t := create_tween()
	t.tween_property(fade, "modulate:a", 1.0, 0.5)
	await t.finished


# --- windows ---------------------------------------------------------------------------------------

func _set_menu_focus(on: bool) -> void:
	for b in buttons:
		b.focus_mode = Control.FOCUS_ALL if on and not b.disabled else Control.FOCUS_NONE


## Shows one of the dialogs over the dimmed menu: a short fade and grow, the open sound, focus on its default button.
func open_dialog(d: TitleDialog) -> void:
	if open_window != null:
		return
	_return_focus = get_viewport().gui_get_focus_owner()
	open_window = d
	_set_menu_focus(false)
	AudioManager.ui("ui_window_open")
	_dim(true)
	d.visible = true
	d.modulate.a = 0.0
	d.scale = Vector2.ONE * ui_scale * 0.96
	_kill_window_tween()
	_window_tween = create_tween().set_parallel(true)
	_window_tween.tween_property(d, "modulate:a", 1.0, 0.15)
	_window_tween.tween_property(d, "scale", Vector2.ONE * ui_scale, 0.15)
	if d.default_focus != null:
		d.default_focus.grab_focus()


func open_settings() -> void:
	if open_window != null:
		return
	_return_focus = get_viewport().gui_get_focus_owner()
	open_window = settings_window
	_set_menu_focus(false)
	_dim(true)
	settings_window.open()
	_place_settings()


## Esc and the X: closes whatever is open (the window shrinks away in 0.12 s).
func close_window() -> void:
	var d := open_window
	if d == null:
		return
	if d == settings_window:
		settings_window.close()
		return
	AudioManager.ui("ui_window_close")
	open_window = null
	_kill_window_tween()
	_window_tween = create_tween().set_parallel(true)
	_window_tween.tween_property(d, "modulate:a", 0.0, 0.12)
	_window_tween.tween_property(dim, "modulate:a", 0.0, 0.12)
	_window_tween.chain().tween_callback(_hide_window.bind(d))
	_restore_focus()


func _closed_window(w: Control) -> void:
	if open_window == w:
		open_window = null
		_hide_window(w)
		_restore_focus()


func _hide_window(d: Control) -> void:
	d.visible = false
	if open_window == null:
		dim.visible = false


func _dim(on: bool) -> void:
	dim.visible = on
	dim.modulate.a = 0.0
	_kill_window_tween()
	_window_tween = create_tween()
	_window_tween.tween_property(dim, "modulate:a", 1.0, 0.15)


func _kill_window_tween() -> void:
	if _window_tween != null and _window_tween.is_valid():
		_window_tween.kill()


func _restore_focus() -> void:
	_set_menu_focus(true)
	var f := _return_focus if _return_focus in buttons and not (_return_focus as TitleButton).disabled else _default_button()
	f.grab_focus()
	_place_cursor(f as TitleButton, false)


# --- input -----------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		mouse_mode = true
		hints.visible = false
	elif event is InputEventKey or event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5):
		mouse_mode = false
		hints.visible = true
		if open_window == credits_dialog and event is InputEventKey and (event as InputEventKey).pressed and not event.is_action("ui_cancel"):
			_credits_auto = false


func _unhandled_input(event: InputEvent) -> void:
	if leaving or not event.is_action_pressed("ui_cancel"):
		return
	if open_window != null:
		close_window()
	else:
		open_dialog(exit_dialog)
	get_viewport().set_input_as_handled()


func _credits_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed or event is InputEventScreenDrag:
		_credits_auto = false
