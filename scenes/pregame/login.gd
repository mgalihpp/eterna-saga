class_name LoginScreen
extends PregameScreen
## "Masuk Akun": ID and password, Ingat ID akun (the ID only, never the password, in user://account.cfg), Masuk, Buat Akun, Keluar.
## States: normal (a green dot and the server line), error (red fields and a banner), connecting (all disabled, busy button).

## Tests point this somewhere else, like SaveGame.path.
static var account_cfg := "user://account.cfg"

var window: TitleDialog
var id_field: PgField
var pw_field: PgField
var remember: PgCheck
var status_row: Control
var status_dot: TextureRect
var status_text: Label
var banner: PgBanner
var login_button: PgButton
var register_button: PgButton
var quit_button: PgButton
var busy := false


func _init() -> void:
	super()
	name = "Login"
	veil_alpha = 0.28
	logo_rect = PregameKit.rect("login", "logo")
	key_hints = [["Tab", "Pindah"], ["Enter", "Masuk"], ["Esc", "Keluar"]]


func open(args := {}) -> void:
	var r := "login"
	var win := PregameKit.rect(r, "window")
	window = TitleDialog.new("Masuk Akun", win.size)
	window.position = win.position
	window.visible = true
	add_child(window)
	var b := window.body
	b.add_child(_label("ID Akun", "lab_id"))
	id_field = PgField.new().setup("user", "ID akun", false, 16)
	id_field.name = "IdField"
	PregameKit.place_in(id_field, PregameKit.rect(r, "id"), win)
	b.add_child(id_field)
	b.add_child(_label("Kata Sandi", "lab_pw"))
	pw_field = PgField.new().setup("lock", "Kata sandi", true, 64)
	pw_field.name = "PwField"
	PregameKit.place_in(pw_field, PregameKit.rect(r, "pw"), win)
	b.add_child(pw_field)
	remember = PgCheck.new().setup("Ingat ID akun")
	remember.name = "Remember"
	PregameKit.place_in(remember, PregameKit.rect(r, "remember"), win)
	b.add_child(remember)
	status_row = Control.new()
	status_row.name = "Status"
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PregameKit.place_in(status_row, PregameKit.rect(r, "status"), win)
	b.add_child(status_row)
	status_dot = PregameKit.image("frames/dot_online.png", Rect2(0, 13, 18, 18))
	status_row.add_child(status_dot)
	status_text = PregameKit.label("", 15, PregameKit.MUTED, 600)
	status_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_text.size = Vector2(496, 44)
	status_row.add_child(status_text)
	banner = PgBanner.new()
	banner.name = "Banner"
	banner.size = Vector2(496, 44)
	status_row.add_child(banner)
	login_button = PgButton.new().setup("Masuk", "primary", "play", PregameKit.rect(r, "login").size, 26)
	login_button.name = "LoginBtn"
	PregameKit.place_in(login_button, PregameKit.rect(r, "login"), win)
	login_button.pressed.connect(submit)
	b.add_child(login_button)
	register_button = PgButton.new().setup("Buat Akun", "normal", "plus", PregameKit.rect(r, "register").size, 24)
	register_button.name = "RegisterBtn"
	PregameKit.place_in(register_button, PregameKit.rect(r, "register"), win)
	register_button.pressed.connect(open_register)
	b.add_child(register_button)
	quit_button = PgButton.new().setup("Keluar", "normal", "", PregameKit.rect(r, "quit").size, 24)
	quit_button.name = "QuitBtn"
	PregameKit.place_in(quit_button, PregameKit.rect(r, "quit"), win)
	quit_button.pressed.connect(host.quit_game)
	b.add_child(quit_button)
	id_field.text_submitted.connect(func(_t: String) -> void: pw_field.grab_focus() if pw_field.text == "" else submit())
	pw_field.text_submitted.connect(func(_t: String) -> void: submit())
	id_field.text_changed.connect(func(_t: String) -> void: clear_errors())
	pw_field.text_changed.connect(func(_t: String) -> void: clear_errors())
	_setup_focus()
	var saved := _saved_id()
	remember.set_pressed_no_signal(saved != "")
	remember.refresh()
	id_field.text = saved
	_show_server_line()
	net.status_changed.connect(_on_net_status)
	if host.status_message != "":
		_show_banner(host.status_kind, host.status_message)
		host.status_message = ""
	(pw_field if saved != "" else id_field).grab_focus.call_deferred()


func _label(text: String, key: String) -> Label:
	var l := PregameKit.label(text, 16, PregameKit.INK, 600)
	PregameKit.place_in(l, PregameKit.rect("login", key), PregameKit.rect("login", "window"))
	return l


func _setup_focus() -> void:
	var order: Array[Control] = [id_field, pw_field, remember, login_button, register_button, quit_button]
	for i in order.size():
		order[i].focus_next = order[i].get_path_to(order[(i + 1) % order.size()])
		order[i].focus_previous = order[i].get_path_to(order[(i - 1 + order.size()) % order.size()])


func _saved_id() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(account_cfg) != OK:
		return ""
	return str(cfg.get_value("account", "id", ""))


func _remember_id(id: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(account_cfg)
	if remember.button_pressed:
		cfg.set_value("account", "id", id)
	elif cfg.has_section_key("account", "id"):
		cfg.erase_section_key("account", "id")
	cfg.save(account_cfg)


func _show_server_line() -> void:
	var st := net.status()
	banner.show_banner("", "")
	status_dot.visible = true
	status_text.visible = true
	status_text.position.x = 0
	status_dot.position.x = 0
	if bool(st.get("online", false)):
		status_text.text = "Server login online · %d server aktif" % int(st.servers)
		status_dot.texture = PregameKit.tex("frames/dot_online.png")
	else:
		status_text.text = "Server login tidak terjangkau"
		status_dot.texture = PregameKit.tex("frames/dot_full.png")
	# dot and text read as one centred group
	var w := status_text.get_theme_font("font").get_string_size(status_text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var total := 18.0 + 8.0 + w
	status_dot.position.x = (496.0 - total) * 0.5
	status_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	status_text.position.x = status_dot.position.x + 26.0


func _on_net_status() -> void:
	if not busy and banner.kind != "err" and banner.kind != "ok":
		_show_server_line()


func _show_banner(kind: String, text: String) -> void:
	status_dot.visible = false
	status_text.visible = false
	banner.show_banner(kind, text)


func clear_errors() -> void:
	if busy:
		return
	id_field.set_state("normal")
	pw_field.set_state("normal")
	if banner.kind == "err":
		_show_server_line()


func _set_busy(on: bool) -> void:
	busy = on
	id_field.set_editable_look(not on)
	pw_field.set_editable_look(not on)
	remember.disabled = on
	register_button.set_enabled(not on)
	quit_button.set_enabled(not on)
	login_button.set_busy(on, "Menghubungkan…")
	if on:
		_show_banner("info", "Menghubungkan ke server…")


func submit() -> void:
	if busy:
		return
	var id := id_field.text.strip_edges()
	var pw := pw_field.text
	if id == "" or pw == "":
		id_field.set_state("error" if id == "" else "normal")
		pw_field.set_state("error" if pw == "" else "normal")
		_show_banner("err", "Isi ID akun dan kata sandi dulu.")
		(id_field if id == "" else pw_field).grab_focus()
		return
	_set_busy(true)
	var res: Dictionary = await net.login(id, pw)
	if not is_inside_tree():
		return
	_set_busy(false)
	if not res.ok:
		id_field.set_state("error")
		pw_field.set_state("error")
		_show_banner("err", NetClient.error_text(str(res.error)))
		pw_field.grab_focus()
		return
	_remember_id(id)
	CharacterSession.account_id = str(res.account_id)
	CharacterSession.token = str(res.session_token)
	CharacterSession.servers = res.servers
	CharacterSession.server = {"id": str(res.last_server_id)}
	host.go("server")


func open_register() -> void:
	if busy:
		return
	var d := RegisterDialog.new(net)
	d.registered.connect(_registered)
	d.close_requested.connect(host.close_modal)
	host.open_modal(d)


func _registered(id: String) -> void:
	host.close_modal()
	id_field.text = id
	pw_field.text = ""
	_show_banner("ok", "Akun dibuat. Silakan masuk.")
	pw_field.grab_focus()


func esc() -> void:
	host.quit_game()
