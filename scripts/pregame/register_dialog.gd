class_name RegisterDialog
extends TitleDialog
## "Buat Akun Baru", a modal over the login screen: ID, password and the same again, each with a live hint
## (the ID is checked with the server 400 ms after the last key). Buat Akun stays off until all three are fine.

signal registered(id: String)

const CHECK_DELAY := 0.4

var id_field: PgField
var pw_field: PgField
var pw2_field: PgField
var id_hint: PgHint
var pw_hint: PgHint
var pw2_hint: PgHint
var banner: PgBanner
var back_button: PgButton
var create_button: PgButton
var id_ok := false
var pw_ok := false
var pw2_ok := false
var busy := false
var _net: NetClient
var _timer: Timer
var _checked_id := ""


func _init(net_client: NetClient = null) -> void:
	var r := PregameKit.rect("register", "window")
	super("Buat Akun Baru", r.size, true)
	name = "RegisterDialog"
	position = r.position
	visible = true
	_net = net_client
	var g := "register"
	var b := body
	b.add_child(_lab("ID Akun", "lab_id"))
	id_field = PgField.new().setup("user", "ID akun", false, 16)
	id_field.name = "IdField"
	_put(id_field, "id")
	id_hint = PgHint.new()
	_put(id_hint, "hint_id")
	b.add_child(_lab("Kata Sandi", "lab_pw"))
	pw_field = PgField.new().setup("lock", "Kata sandi", true, 64)
	pw_field.name = "PwField"
	_put(pw_field, "pw")
	pw_hint = PgHint.new()
	_put(pw_hint, "hint_pw")
	b.add_child(_lab("Ulangi Kata Sandi", "lab_pw2"))
	pw2_field = PgField.new().setup("lock", "Ulangi kata sandi", true, 64)
	pw2_field.name = "Pw2Field"
	_put(pw2_field, "pw2")
	pw2_hint = PgHint.new()
	_put(pw2_hint, "hint_pw2")
	banner = PgBanner.new()
	_put(banner, "status")
	back_button = PgButton.new().setup("Kembali", "normal", "back", PregameKit.rect(g, "back").size, 24)
	back_button.name = "BackBtn"
	_put(back_button, "back")
	back_button.pressed.connect(close_requested.emit)
	create_button = PgButton.new().setup("Buat Akun", "primary", "check", PregameKit.rect(g, "create").size, 24)
	create_button.name = "CreateBtn"
	_put(create_button, "create")
	create_button.pressed.connect(submit)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = CHECK_DELAY
	_timer.timeout.connect(check_id_now)
	add_child(_timer)
	id_field.text_changed.connect(_id_changed)
	pw_field.text_changed.connect(func(_t: String) -> void: _recheck())
	pw2_field.text_changed.connect(func(_t: String) -> void: _recheck())
	id_field.text_submitted.connect(func(_t: String) -> void: pw_field.grab_focus())
	pw_field.text_submitted.connect(func(_t: String) -> void: pw2_field.grab_focus())
	pw2_field.text_submitted.connect(func(_t: String) -> void: submit())
	default_focus = id_field
	_recheck()


func _put(c: Control, key: String) -> void:
	PregameKit.place_in(c, PregameKit.rect("register", key), PregameKit.rect("register", "window"))
	body.add_child(c)


func _lab(text: String, key: String) -> Label:
	var l := PregameKit.label(text, 16, PregameKit.INK, 600)
	PregameKit.place_in(l, PregameKit.rect("register", key), PregameKit.rect("register", "window"))
	return l


func _id_changed(_t: String) -> void:
	id_ok = false
	_checked_id = ""
	_timer.start()
	_recheck()


## Checks the ID now (the debounce timer calls this).
func check_id_now() -> void:
	_timer.stop()
	var id := id_field.text
	if id == "":
		return
	if NetClient.id_problem(id) != "":
		id_ok = false
		_checked_id = id
		_recheck()
		return
	var res: Dictionary = await _net.check_account_id(id)
	if not is_inside_tree() or id != id_field.text:
		return
	id_ok = bool(res.get("available", false))
	_checked_id = id
	id_hint.show_hint("ok" if id_ok else "err", "ID tersedia." if id_ok else NetClient.error_text(str(res.get("error", "taken_account"))))
	id_field.set_state("normal" if id_ok else "error")
	_recheck()


## Hints, red fields and the button follow what is typed so far.
func _recheck() -> void:
	var errors := 0
	var id := id_field.text
	if id == "":
		id_hint.show_hint("muted", "4–16 karakter: huruf kecil, angka, garis bawah.")
		id_field.set_state("normal")
	elif NetClient.id_problem(id) != "":
		id_hint.show_hint("err", NetClient.error_text("invalid_id"))
		id_field.set_state("error")
		errors += 1
	elif id != _checked_id:
		id_hint.show_hint("muted", "Memeriksa ID…")
		id_field.set_state("normal")
	elif not id_ok:
		errors += 1
	var pw := pw_field.text
	var why := NetClient.password_problem(pw)
	pw_ok = pw != "" and why == ""
	if pw == "":
		pw_hint.show_hint("muted", "Minimal 8 karakter dengan huruf dan angka.")
		pw_field.set_state("normal")
	elif why != "":
		pw_hint.show_hint("err", why)
		pw_field.set_state("error")
		errors += 1
	else:
		pw_hint.show_hint("ok", "Kata sandi cukup kuat.")
		pw_field.set_state("normal")
	var pw2 := pw2_field.text
	pw2_ok = pw_ok and pw2 == pw and pw2 != ""
	if pw2 == "":
		pw2_hint.show_hint("", "")
		pw2_field.set_state("normal")
	elif pw2 != pw:
		pw2_hint.show_hint("err", "Kata sandi tidak sama.")
		pw2_field.set_state("error")
		errors += 1
	else:
		pw2_hint.show_hint("ok", "Kata sandi cocok.")
		pw2_field.set_state("normal")
	if errors > 0:
		banner.show_banner("err", "Perbaiki %d isian yang ditandai merah." % errors)
	else:
		banner.show_banner("info", "Jenis kelamin dipilih per karakter, bukan per akun.")
	create_button.set_enabled(id_ok and pw_ok and pw2_ok and not busy)


func submit() -> void:
	if busy or not (id_ok and pw_ok and pw2_ok):
		return
	busy = true
	create_button.set_busy(true, "Membuat…")
	back_button.set_enabled(false)
	var res: Dictionary = await _net.register(id_field.text, pw_field.text)
	if not is_inside_tree():
		return
	busy = false
	back_button.set_enabled(true)
	create_button.set_busy(false)
	if res.ok:
		registered.emit(id_field.text)
		return
	banner.show_banner("err", NetClient.error_text(str(res.error)))
	if res.error == "taken_account":
		id_ok = false
		id_hint.show_hint("err", NetClient.error_text("taken_account"))
		id_field.set_state("error")
	create_button.set_enabled(false)
