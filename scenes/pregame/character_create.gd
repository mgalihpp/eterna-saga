class_name CharacterCreateScreen
extends PregameScreen
## "Buat Karakter": the stage on the left (the character on a platform, turning through 8 facings) and the "Penampilan" window on
## the right: gender, 4 hair styles, 9 hair colours and the name. Every character starts as a Fledgling with the same stats.
## Switching gender keeps the colour and resets the style to the first of that gender.

const NAME_CHECK_DELAY := 0.4
const AUTO_IDLE_SEC := 4.0
const AUTO_STEP_SEC := 1.2
const DRAG_STEP_PX := 60.0

var slot := 0
var characters: Array = []
var gender := "f"
var hair_style := ""
var hair_color := CharacterLook.DEFAULT_COLOR
var dir := 0
var name_ok := false
var busy := false

var preview: CharacterPreview
var name_tag: Label
var dir_label: Label
var dir_dots: Array[TextureRect] = []
var rotate_left: TextureButton
var rotate_right: TextureButton
var window: TitleDialog
var segments: Dictionary = {}
var tiles: Array[PgHairTile] = []
var swatches: Array[TextureButton] = []
var swatch_badge: PgBadge
var style_name: Label
var color_name: Label
var name_counter: Label
var name_field: PgField
var name_hint: PgHint
var banner: PgBanner
var back_button: PgButton
var create_button: PgButton
var _tiles_gender := ""
var _name_timer: Timer
var _checked_name := ""
var _idle := 0.0
var _auto := 0.0
var _drag := 0.0
var _dragging := false


func _init() -> void:
	super()
	name = "CharacterCreate"
	veil_alpha = 0.28
	key_hints = [["←", ""], ["→", "Putar"], ["Tab", "Pindah"], ["Enter", "Buat"], ["Esc", "Kembali"]]


func open(args := {}) -> void:
	slot = int(args.get("slot", 0))
	characters = args.get("characters", [])
	var g := "create"
	var title := PregameKit.outlined(PregameKit.label("Buat Karakter", 46, PregameKit.CREAM, 0), 7)
	PregameKit.place(title, PregameKit.rect(g, "title"))
	add_child(title)
	_build_stage()
	_build_window()
	_name_timer = Timer.new()
	_name_timer.one_shot = true
	_name_timer.wait_time = NAME_CHECK_DELAY
	_name_timer.timeout.connect(check_name_now)
	add_child(_name_timer)
	gender = "f"
	hair_style = CharacterLook.default_style(gender)
	_apply_look()
	_update_name()
	name_field.grab_focus.call_deferred()


# --- stage -----------------------------------------------------------------------------------------

func _build_stage() -> void:
	var g := "create"
	var stage_rect := PregameKit.rect(g, "stage")
	var panel := PregameKit.card(stage_rect, true)
	panel.name = "Stage"
	add_child(panel)
	var inset := PregameKit.rect(g, "stage_inset")
	add_child(PregameKit.image("frames/stage_inset.png", Rect2(inset.position - Vector2.ONE, Vector2(654, 674))))
	var plat: Array = PregameKit.spec().rects.create.platform
	var pc := Vector2(float(plat[0]), float(plat[1]))
	add_child(PregameKit.image("frames/platform_big.png", Rect2(pc - Vector2(206, 52), Vector2(412, 160))))
	preview = CharacterPreview.new()
	preview.position = pc + Vector2(0, 4)
	preview.scale = Vector2.ONE * float(PregameKit.spec().rects.create.preview_scale[0])
	add_child(preview)
	name_tag = PregameKit.outlined(PregameKit.label("", 20, PregameKit.CREAM, 700), 5)
	name_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_tag.position = Vector2(pc.x - 250, 777)
	name_tag.size = Vector2(500, 28)
	add_child(name_tag)
	rotate_left = _rotate_button("left", "rot_left", -1)
	rotate_right = _rotate_button("right", "rot_right", 1)
	var dots: Array = PregameKit.spec().rects.create.dir_dots
	for i in 8:
		var d := TextureRect.new()
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		d.stretch_mode = TextureRect.STRETCH_SCALE
		d.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		d.position = Vector2(float(dots[0]) + (i - 3.5) * float(dots[3]) - 8.0, float(dots[1]) - 8.0)
		d.size = Vector2(16, 16)
		add_child(d)
		dir_dots.append(d)
	dir_label = PregameKit.label("", 15, PregameKit.MUTED, 600)
	dir_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dir_label.position = Vector2(pc.x - 150, 897)
	dir_label.size = Vector2(300, 22)
	add_child(dir_label)
	# dragging anywhere on the stage turns the character
	var drag_zone := Control.new()
	drag_zone.name = "DragZone"
	PregameKit.place(drag_zone, Rect2(inset.position, Vector2(652, 640)))
	drag_zone.gui_input.connect(_stage_input)
	add_child(drag_zone)


func _rotate_button(side: String, key: String, step: int) -> TextureButton:
	var b := TextureButton.new()
	b.name = "Rotate" + side.capitalize()
	b.texture_normal = PregameKit.tex("frames/rotate_%s_normal.png" % side)
	b.texture_hover = PregameKit.tex("frames/rotate_%s_hover.png" % side)
	b.texture_pressed = PregameKit.tex("frames/rotate_%s_pressed.png" % side)
	b.texture_disabled = PregameKit.tex("frames/rotate_%s_disabled.png" % side)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	PregameKit.place(b, PregameKit.rect("create", key))
	b.pressed.connect(turn.bind(step))
	add_child(b)
	var arrow := PregameKit.image("icons/arrow_%s.png" % side, Rect2(20, 20, 24, 24), PregameKit.INK)
	b.add_child(arrow)
	return b


## One step round the 8 facings (+1 = clockwise on screen, as the arrow right).
func turn(step: int) -> void:
	dir = posmod(dir + step, 8)
	_idle = 0.0
	_auto = 0.0
	_show_dir()


func _show_dir() -> void:
	preview.set_dir(dir)
	for i in dir_dots.size():
		var on := i == dir
		dir_dots[i].texture = PregameKit.tex("frames/dir_dot_on.png" if on else "frames/dir_dot_off.png")
		var sz := 16.0 if on else 12.0
		dir_dots[i].size = Vector2(sz, sz)
		dir_dots[i].position = _dot_centre(i) - Vector2(sz, sz) * 0.5
	dir_label.text = "Arah: " + CharacterLook.DIR_LABELS[dir]


## Fixed centre of dot `i`; sizing a dot never moves it.
func _dot_centre(i: int) -> Vector2:
	var dots: Array = PregameKit.spec().rects.create.dir_dots
	return Vector2(float(dots[0]) + (i - 3.5) * float(dots[3]), float(dots[1]))


func _stage_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_dragging = mb.pressed
		_drag = 0.0
		_idle = 0.0
	elif event is InputEventMouseMotion and _dragging:
		_drag += (event as InputEventMouseMotion).relative.x
		_idle = 0.0
		while absf(_drag) >= DRAG_STEP_PX:
			turn(1 if _drag > 0.0 else -1)
			_drag -= signf(_drag) * DRAG_STEP_PX


func _process(delta: float) -> void:
	if busy or _dragging:
		return
	_idle += delta
	if _idle >= AUTO_IDLE_SEC:
		_auto += delta
		if _auto >= AUTO_STEP_SEC:
			_auto = 0.0
			dir = posmod(dir + 1, 8)
			_show_dir()


func _unhandled_key_input(event: InputEvent) -> void:
	if busy or host.modal != null or not event.is_pressed():
		return
	if event.is_action("ui_left"):
		turn(-1)
	elif event.is_action("ui_right"):
		turn(1)
	else:
		return
	get_viewport().set_input_as_handled()


# --- window ----------------------------------------------------------------------------------------

func _build_window() -> void:
	var g := "create"
	var win := PregameKit.rect(g, "window")
	window = TitleDialog.new("Penampilan", win.size)
	window.position = win.position
	window.visible = true
	add_child(window)
	var b := window.body
	b.add_child(_lab("Jenis Kelamin", "lab_gender", false))
	_build_gender(win)
	b.add_child(_lab("Gaya Rambut", "lab_hair", false))
	style_name = _lab("", "lab_hair", true)
	b.add_child(style_name)
	b.add_child(_lab("Warna Rambut", "lab_color", false))
	color_name = _lab("", "lab_color", true)
	b.add_child(color_name)
	b.add_child(_lab("Nama Karakter", "lab_name", false))
	name_counter = _lab("0/16", "lab_name", true)
	b.add_child(name_counter)
	_build_swatches(win)
	name_field = PgField.new().setup("", "Nama karakter", false, NetClient.NAME_MAX)
	name_field.name = "NameField"
	_put(name_field, "name", win)
	name_field.text_changed.connect(_name_changed)
	name_field.text_submitted.connect(func(_t: String) -> void: submit())
	name_hint = PgHint.new()
	_put(name_hint, "hint_name", win)
	banner = PgBanner.new()
	banner.name = "Banner"
	_put(banner, "status", win)
	back_button = PgButton.new().setup("Kembali", "normal", "back", PregameKit.rect(g, "back").size, 24)
	back_button.name = "BackBtn"
	_put(back_button, "back", win)
	back_button.pressed.connect(esc)
	create_button = PgButton.new().setup("Buat Karakter", "primary", "sparkle", PregameKit.rect(g, "create").size, 26)
	create_button.tint_icon = false
	create_button.refresh()
	create_button.name = "CreateBtn"
	_put(create_button, "create", win)
	create_button.pressed.connect(submit)
	create_button.set_enabled(false)


func _put(c: Control, key: String, win: Rect2) -> void:
	PregameKit.place_in(c, PregameKit.rect("create", key), win)
	window.body.add_child(c)


## A section label; `right` = the value shown at the right end of the same line.
func _lab(text: String, key: String, right: bool) -> Label:
	var l := PregameKit.label(text, 16, PregameKit.INK if not right else PregameKit.INK, 600)
	PregameKit.place_in(l, PregameKit.rect("create", key), PregameKit.rect("create", "window"))
	if right:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.add_theme_color_override("font_color", PregameKit.INK)
	return l


func _build_gender(win: Rect2) -> void:
	var r := PregameKit.rect("create", "gender")
	var bg := Panel.new()
	bg.name = "Gender"
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_theme_stylebox_override("panel", PregameKit.box("frames/segmented_bg.png", 18))
	PregameKit.place_in(bg, r, win)
	window.body.add_child(bg)
	for i in 2:
		var gd: String = CharacterLook.GENDERS[i]
		var s := Button.new()
		s.name = "Seg_" + gd
		s.text = CharacterLook.GENDER_LABELS[gd]
		s.icon = PregameKit.tex("icons/%s.png" % ("male" if gd == "m" else "female"))
		s.expand_icon = true
		s.focus_mode = Control.FOCUS_NONE
		s.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		s.add_theme_font_override("font", PregameKit.title_font())
		s.add_theme_font_size_override("font_size", 22)
		s.add_theme_constant_override("icon_max_width", 26)
		s.add_theme_constant_override("h_separation", 10)
		s.position = Vector2(4 + i * 396, 4)
		s.size = Vector2(396, 56)
		s.pressed.connect(set_gender.bind(gd))
		bg.add_child(s)
		segments[gd] = s


func _style_segments() -> void:
	for gd: String in segments:
		var s: Button = segments[gd]
		var on := gd == gender
		if on:
			var f := TitleButton.face("primary", "normal", 12.0)
			for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
				s.add_theme_stylebox_override(st, f)
			for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
				s.add_theme_color_override(c, PregameKit.INK)
			for c in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
				s.add_theme_color_override(c, PregameKit.INK)
		else:
			s.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
			var h := PregameKit.box("frames/segment_hover.png", 14)
			for st in ["hover", "pressed", "hover_pressed", "focus"]:
				s.add_theme_stylebox_override(st, h)
			s.add_theme_color_override("font_color", PregameKit.MUTED)
			for c in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
				s.add_theme_color_override(c, PregameKit.PLUM)
			s.add_theme_color_override("icon_normal_color", PregameKit.MUTED)
			for c in ["icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
				s.add_theme_color_override(c, PregameKit.PLUM)


func _build_swatches(win: Rect2) -> void:
	for i in 9:
		var c: Dictionary = CharacterLook.colors()[i]
		var t := TextureButton.new()
		t.name = "Swatch_" + str(c.id)
		t.ignore_texture_size = true
		t.stretch_mode = TextureButton.STRETCH_SCALE
		t.focus_mode = Control.FOCUS_ALL
		t.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		t.set_meta("color_id", str(c.id))
		PregameKit.place_in(t, PregameKit.rect("create", "color%d" % i), win)
		t.pressed.connect(set_color.bind(str(c.id)))
		t.focus_entered.connect(_style_swatches)
		t.focus_exited.connect(_style_swatches)
		window.body.add_child(t)
		swatches.append(t)
	swatch_badge = PgBadge.new(11.0)
	window.body.add_child(swatch_badge)


func _style_swatches() -> void:
	for t in swatches:
		var id := str(t.get_meta("color_id"))
		var on := id == hair_color
		t.texture_normal = PregameKit.tex("frames/swatch/swatch_%s_%s.png" % [id, "selected" if on else "normal"])
		t.texture_hover = PregameKit.tex("frames/swatch/swatch_%s_%s.png" % [id, "selected" if on else "hover"])
		t.texture_pressed = t.texture_hover
		t.texture_focused = PregameKit.tex("frames/swatch/swatch_%s_hover.png" % id) if not on else t.texture_normal
		if on:
			swatch_badge.position = t.position + Vector2(76.0 - 26.0, 2.0)
	swatch_badge.visible = true


func _rebuild_tiles() -> void:
	for t in tiles:
		window.body.remove_child(t)
		t.queue_free()
	tiles.clear()
	var win := PregameKit.rect("create", "window")
	var list := CharacterLook.styles(gender)
	for i in list.size():
		var t := PgHairTile.new().setup(gender, str(list[i].id), str(list[i].label), hair_color)
		PregameKit.place_in(t, PregameKit.rect("create", "hair%d" % i), win)
		t.pressed.connect(set_style.bind(str(list[i].id)))
		window.body.add_child(t)
		tiles.append(t)
	_tiles_gender = gender


# --- choices ---------------------------------------------------------------------------------------

func set_gender(g: String) -> void:
	if busy or (g == gender and not tiles.is_empty()):
		return
	gender = g
	hair_style = CharacterLook.default_style(g)
	_apply_look()


func set_style(id: String) -> void:
	if busy or id == hair_style:
		return
	hair_style = id
	_apply_look()


func set_color(id: String) -> void:
	if busy or id == hair_color:
		return
	hair_color = id
	_apply_look()


func _apply_look() -> void:
	if _tiles_gender != gender:
		_rebuild_tiles()
	for t in tiles:
		t.set_color(hair_color)
		t.set_selected(t.style_id == hair_style)
	preview.set_look(gender, hair_style, hair_color)
	_show_dir()
	_style_segments()
	_style_swatches()
	style_name.text = CharacterLook.style_label(gender, hair_style)
	color_name.text = CharacterLook.color_label(hair_color)
	_idle = 0.0


# --- name ------------------------------------------------------------------------------------------

func _name_changed(_t: String) -> void:
	name_ok = false
	_checked_name = ""
	_name_timer.start()
	_update_name()


## Counter, tag, hint and button follow what is typed so far; the server check follows 400 ms after the last key.
func _update_name() -> void:
	var n := name_field.text
	name_counter.text = "%d/%d" % [n.length(), NetClient.NAME_MAX]
	name_tag.text = n
	var bad := NetClient.name_problem(n)
	if n == "":
		name_hint.show_hint("muted", "4–16 karakter: huruf, angka, dan satu spasi di antara kata.")
		name_field.set_state("normal")
		banner.show_banner("info", "Semua karakter mulai sebagai Fledgling dengan status dasar yang sama.")
	elif bad != "":
		name_hint.show_hint("err" if n.length() >= NetClient.NAME_MIN or n.length() > NetClient.NAME_MAX or bad.begins_with("Hanya") else "muted", bad)
		name_field.set_state("error" if bad.begins_with("Hanya") else "normal")
		banner.show_banner("info", "Semua karakter mulai sebagai Fledgling dengan status dasar yang sama.")
	elif n != _checked_name:
		name_hint.show_hint("muted", "Memeriksa nama…")
		name_field.set_state("normal")
		banner.show_banner("info", "Semua karakter mulai sebagai Fledgling dengan status dasar yang sama.")
	create_button.set_enabled(name_ok and not busy)


func check_name_now() -> void:
	_name_timer.stop()
	var n := name_field.text
	if NetClient.name_problem(n) != "":
		return
	var res: Dictionary = await net.check_name(str(CharacterSession.server.id), n)
	if not is_inside_tree() or n != name_field.text:
		return
	_checked_name = n
	name_ok = bool(res.get("available", false))
	if name_ok:
		name_hint.show_hint("ok", "Nama tersedia.")
		name_field.set_state("normal")
		banner.show_banner("info", "Semua karakter mulai sebagai Fledgling dengan status dasar yang sama.")
	else:
		var why := NetClient.error_text(str(res.error), n)
		name_hint.show_hint("err", why)
		name_field.set_state("error")
		banner.show_banner("err", why)
	create_button.set_enabled(name_ok and not busy)


func submit() -> void:
	if busy:
		return
	if not name_ok:
		check_name_now()
		return
	busy = true
	create_button.set_busy(true, "Membuat…")
	back_button.set_enabled(false)
	name_field.set_editable_look(false)
	var res: Dictionary = await net.create_character(str(CharacterSession.server.id), slot, name_field.text, gender, hair_style, hair_color)
	if not is_inside_tree():
		return
	busy = false
	back_button.set_enabled(true)
	name_field.set_editable_look(true)
	create_button.set_busy(false)
	if res.ok:
		var list: Array = characters.duplicate()
		list.append(res.character)
		host.go("charselect", {"characters": list, "select_slot": slot})
		return
	name_ok = false
	var why := NetClient.error_text(str(res.error), name_field.text)
	banner.show_banner("err", why)
	if res.error == "taken_name":
		name_hint.show_hint("err", why)
		name_field.set_state("error")
	create_button.set_enabled(false)


func esc() -> void:
	if busy:
		return
	host.go("charselect", {"characters": characters, "select_slot": slot})
