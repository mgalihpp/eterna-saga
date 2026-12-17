class_name Pregame
extends Control
## The pre-game flow: Login -> Server -> Character select -> Character create -> Loading -> the map.
## One persistent meadow background and veil, the title's logo and rays, a stage of 1920x1080 design units that holds the
## current screen, and a modal layer for the dialogs. Everything is scaled by the smaller side of the window, like the title.
## `net` is the NetClient every screen talks to: the OnlineClient of the real server, or the FakeNetClient of `--offline` and the tests.

const SCREENS := {
	"login": "res://scenes/pregame/login.tscn",
	"server": "res://scenes/pregame/server_select.tscn",
	"charselect": "res://scenes/pregame/character_select.tscn",
	"create": "res://scenes/pregame/character_create.tscn",
	"loading": "res://scenes/pregame/loading.tscn",
}
const TITLE_SCENE := "res://scenes/title/title_screen.tscn"
const DESIGN := Vector2(1920, 1080)
const SUN := Vector2(960.0, 190.0)
const LOGO_FULL := Vector2(560, 241)

## Tests set these to watch where the flow goes instead of changing scene or quitting.
var navigate := Callable()
var quit_action := Callable()

var net: NetClient
var backdrop: PregameBackdrop
var veil: ColorRect
var rays: TextureRect
var logo: TextureRect
var stage: Control
var screen_holder: Control
var dim: ColorRect
var modal_stage: Control
var version_label: Label
var hints: HBoxContainer
var fade: ColorRect
var screen: PregameScreen
var screen_name := ""
var modal: Control
var ui_scale := 1.0
## One line the next screen shows in its banner (e.g. "Koneksi terputus" after a lost connection).
var status_message := ""
var status_kind := "info"
## A line for the next Pregame to show (set before leaving the world, e.g. after the connection dropped).
static var next_status := ""
static var next_status_kind := "info"
var leaving := false
var _veil_tween: Tween
var _modal_return: Control


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if net == null:
		net = CharacterSession.net if CharacterSession.net != null else NetMode.make_client()
	CharacterSession.net = net
	net.warm_up()
	_build()
	get_viewport().size_changed.connect(_layout)
	_layout()
	AudioManager.title_screen()
	if next_status != "":
		status_message = next_status
		status_kind = next_status_kind
		next_status = ""
	if screen_name == "":
		go("login")


func _build() -> void:
	backdrop = PregameBackdrop.new()
	add_child(backdrop)
	rays = TextureRect.new()
	rays.name = "Rays"
	rays.texture = load("res://ui/title/logo/sunrays.png")
	rays.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rays.stretch_mode = TextureRect.STRETCH_SCALE
	rays.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rays.size = Vector2(1240, 1240)
	rays.pivot_offset = Vector2(620, 620)
	veil = ColorRect.new()
	veil.name = "Veil"
	veil.color = Color(PregameKit.INK, 0.28)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	stage = Control.new()
	stage.name = "Stage"
	stage.size = DESIGN
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)
	stage.add_child(rays)
	logo = TextureRect.new()
	logo.name = "Logo"
	logo.texture = load("res://ui/title/logo/logo@2x.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_SCALE
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(logo)
	screen_holder = Control.new()
	screen_holder.name = "Screen"
	screen_holder.size = DESIGN
	screen_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(screen_holder)
	version_label = PregameKit.outlined(PregameKit.label(TitleScreen.version_text(), 15, PregameKit.CREAM, 600), 4)
	version_label.name = "Version"
	add_child(version_label)
	hints = HBoxContainer.new()
	hints.name = "Hints"
	hints.add_theme_constant_override("separation", 8)
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hints)
	dim = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(PregameKit.INK, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.visible = false
	add_child(dim)
	modal_stage = Control.new()
	modal_stage.name = "Modal"
	modal_stage.size = DESIGN
	modal_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(modal_stage)
	fade = ColorRect.new()
	fade.name = "Fade"
	fade.color = Color.BLACK
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.modulate.a = 0.0
	fade.visible = false
	add_child(fade)


# --- layout ----------------------------------------------------------------------------------------

func _layout() -> void:
	var vs := get_viewport_rect().size
	ui_scale = minf(vs.x / DESIGN.x, vs.y / DESIGN.y)
	backdrop.fit(vs)
	for s: Control in [stage, modal_stage]:
		s.scale = Vector2.ONE * ui_scale
		s.position = (vs - DESIGN * ui_scale) * 0.5
	version_label.scale = Vector2.ONE * ui_scale
	version_label.position = Vector2(28.0 * ui_scale, vs.y - (28.0 + version_label.get_combined_minimum_size().y) * ui_scale)
	_layout_hints()


func _layout_hints() -> void:
	var vs := get_viewport_rect().size
	hints.size = hints.get_combined_minimum_size()
	hints.scale = Vector2.ONE * ui_scale
	hints.position = vs - (Vector2(28, 28) + hints.size) * ui_scale


func _process(delta: float) -> void:
	if rays.visible:
		rays.rotation_degrees += 2.0 * delta
		rays.self_modulate.a = 0.875 + 0.125 * sin(Time.get_ticks_msec() / 1000.0 * TAU / 6.0)


## Where the logo and its sun rays sit for this screen; an empty rect hides them.
func set_logo(r: Rect2) -> void:
	logo.visible = r.size != Vector2.ZERO
	rays.visible = logo.visible
	if logo.visible:
		logo.position = r.position
		logo.size = r.size
		rays.position = Vector2(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.565) - rays.size * 0.5 * (r.size.x / LOGO_FULL.x)
		rays.scale = Vector2.ONE * (r.size.x / LOGO_FULL.x)


func set_hints(list: Array) -> void:
	for c in hints.get_children():
		hints.remove_child(c)
		c.queue_free()
	for h: Array in list:
		hints.add_child(_keycap(str(h[0])))
		var l := PregameKit.outlined(PregameKit.label(str(h[1]), 15, PregameKit.CREAM, 600), 4)
		hints.add_child(l)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(4, 0)
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hints.add_child(gap)
	_layout_hints()


func _keycap(key: String) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxTexture.new()
	box.texture = load("res://ui/title/frames/keycap.png")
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


# --- screens ---------------------------------------------------------------------------------------

## Swaps the current screen for `name` ("login", "server", "charselect", "create", "loading").
func go(name_of: String, args := {}) -> void:
	assert(SCREENS.has(name_of), "unknown pre-game screen " + name_of)
	close_modal()
	if screen != null:
		screen_holder.remove_child(screen)
		screen.queue_free()
	screen_name = name_of
	screen = (load(SCREENS[name_of]) as PackedScene).instantiate() as PregameScreen
	screen.host = self
	screen_holder.add_child(screen)
	set_logo(screen.logo_rect)
	set_hints(screen.key_hints)
	_set_veil(screen.veil_alpha)
	screen.open(args)


func _set_veil(alpha: float) -> void:
	if _veil_tween != null and _veil_tween.is_valid():
		_veil_tween.kill()
	_veil_tween = create_tween()
	_veil_tween.tween_property(veil, "color:a", alpha, 0.2)


## Shows `m` (a window at its spec rect) over the dimmed screen. One modal at a time.
func open_modal(m: Control) -> void:
	close_modal()
	modal = m
	_modal_return = get_viewport().gui_get_focus_owner()
	AudioManager.ui("ui_window_open")
	dim.visible = true
	modal_stage.add_child(m)
	if m is TitleDialog and (m as TitleDialog).default_focus != null:
		(m as TitleDialog).default_focus.grab_focus()


func close_modal() -> void:
	if modal == null:
		return
	var m := modal
	modal = null
	dim.visible = false
	modal_stage.remove_child(m)
	m.queue_free()
	if _modal_return != null and is_instance_valid(_modal_return) and _modal_return.is_visible_in_tree():
		_modal_return.grab_focus()
	_modal_return = null


## A two-button message window; `done(id)` is called with the id pressed ("close" for Esc and the X).
func show_message(window_title: String, headline: String, text: String, specs: Array, done: Callable, extra_lines := 0) -> MessageDialog:
	var d := MessageDialog.new(window_title, headline, text, specs, extra_lines)
	d.chosen.connect(func(id: String) -> void:
		close_modal()
		done.call(id))
	open_modal(d)
	return d


## "Koneksi Terputus": back to the title, or try again.
func connection_lost(retry: Callable) -> void:
	show_message("Koneksi Terputus", "Koneksi ke server terputus", "Periksa jaringanmu, lalu coba sambung lagi.",
		[{"id": "title", "label": "Ke Layar Judul", "style": "normal"}, {"id": "retry", "label": "Sambung Lagi", "style": "primary", "focus": true}],
		func(id: String) -> void:
			if id == "title":
				to_title()
			elif id == "retry":
				retry.call())


func to_title() -> void:
	_leave(TITLE_SCENE)


## Into the game: `scene_path` is the map; the screen fades out first.
func start_world(scene_path: String) -> void:
	_leave(scene_path)


func _leave(scene_path: String) -> void:
	if leaving:
		return
	leaving = true
	if navigate.is_valid():
		navigate.call(scene_path)
		return
	fade.visible = true
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var t := create_tween()
	t.tween_property(fade, "modulate:a", 1.0, 0.4)
	await t.finished
	if scene_path == TITLE_SCENE:
		CharacterSession.clear()
	get_tree().change_scene_to_file(scene_path)


func quit_game() -> void:
	if leaving:
		return
	leaving = true
	if quit_action.is_valid():
		quit_action.call()
		return
	AudioManager.play_music("")
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if leaving or not event.is_action_pressed("ui_cancel"):
		return
	if modal != null:
		if modal is TitleDialog:
			(modal as TitleDialog).close_requested.emit()
		else:
			close_modal()
	elif screen != null:
		screen.esc()
	get_viewport().set_input_as_handled()
