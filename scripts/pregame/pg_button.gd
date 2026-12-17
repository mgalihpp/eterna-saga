class_name PgButton
extends Button
## A pre-game button: the title pack's 9-slice faces (normal, gold primary, red danger), the label centred with an
## optional icon on its left (10 px gap, icon = font size + 4). The busy state shows a spinning dot instead of the icon.

const TINTS := {"normal": Color("#5e3a48"), "primary": Color("#2e1a24"), "danger": Color("#fff4dc")}

var kind := "normal"
var icon_file := ""
## Coloured icons (sparkle) keep their own colour.
var tint_icon := true
var idle_text := ""
var busy := false
var _spinner: TextureRect
var _font_px := 24


func setup(label: String, button_kind := "normal", icon_name := "", size_px := Vector2(240, 60), font_px := 24) -> PgButton:
	kind = button_kind
	idle_text = label
	text = label
	icon_file = icon_name
	_font_px = font_px
	custom_minimum_size = size_px
	size = size_px
	clip_text = false
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_theme_font_override("font", UiDB.title_font())
	add_theme_font_size_override("font_size", font_px)
	add_theme_constant_override("h_separation", 10)
	add_theme_constant_override("icon_max_width", font_px + 4)
	expand_icon = true
	icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	_spinner = TextureRect.new()
	_spinner.name = "Spinner"
	_spinner.texture = PregameKit.tex("frames/spinner_small.png")
	_spinner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spinner.size = Vector2(22, 22)
	_spinner.pivot_offset = Vector2(11, 11)
	_spinner.visible = false
	add_child(_spinner)
	gui_input.connect(_on_gui_input)
	refresh()
	return self


## Left margin that centres the icon + label group in the button.
func _group_margin() -> float:
	var w := get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_px).x
	if busy:
		w += 22.0 + 10.0
	elif icon_file != "":
		w += _font_px + 4.0 + 10.0
	return maxf((size.x - w) * 0.5, 12.0)


func refresh() -> void:
	var left := _group_margin()
	for state in ["normal", "hover", "pressed", "disabled"]:
		var b := TitleButton.face(kind, state, left)
		add_theme_stylebox_override(state, b)
		if state == "hover":
			add_theme_stylebox_override("focus", b)
	add_theme_stylebox_override("hover_pressed", TitleButton.face(kind, "pressed", left))
	var base := Color(TitleButton.TEXT[kind])
	var hov := Color(TitleButton.TEXT.hover) if kind == "normal" else base
	add_theme_color_override("font_color", base)
	add_theme_color_override("font_hover_color", hov)
	add_theme_color_override("font_pressed_color", hov)
	add_theme_color_override("font_hover_pressed_color", hov)
	add_theme_color_override("font_focus_color", hov)
	add_theme_color_override("font_disabled_color", Color(TitleButton.TEXT.disabled))
	var tint: Color = TINTS[kind] if tint_icon else Color.WHITE
	for s in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		add_theme_color_override("icon_%s_color" % s, tint)
	add_theme_color_override("icon_disabled_color", Color("#a8977f") if tint_icon else Color(1, 1, 1, 0.5))
	icon = PregameKit.tex("icons/%s.png" % icon_file) if icon_file != "" and not busy else null
	focus_mode = Control.FOCUS_NONE if disabled else Control.FOCUS_ALL


func set_enabled(on: bool) -> void:
	disabled = not on
	refresh()


## Busy: disabled face, the label says `busy_text` and a dot spins in front of it.
func set_busy(on: bool, busy_text := "") -> void:
	busy = on
	text = busy_text if on else idle_text
	disabled = on
	refresh()
	_spinner.visible = on
	if on:
		_spinner.position = Vector2(_group_margin(), (size.y - 5.0 - 22.0) * 0.5 + 5.0)


func _process(_delta: float) -> void:
	if busy:
		_spinner.rotation_degrees = float(int(Time.get_ticks_msec() / 80.0) % 10) * 36.0


## A click on a disabled button is answered with the error sound.
func _on_gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if disabled and not busy and mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		AudioManager.ui("ui_error")
