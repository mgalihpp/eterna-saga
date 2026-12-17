class_name ServerSelectScreen
extends PregameScreen
## "Pilih Server": four rows (the last used one starts selected), a banner saying who is logged in and how many characters
## they have there, Keluar Akun and Masuk Server. A full server asks Coba Lagi / Pilih Lain; double click enters at once.

var window: TitleDialog
var rows: Array[PgServerRow] = []
var selected := 0
var banner: PgBanner
var logout_button: PgButton
var enter_button: PgButton
var busy := false


func _init() -> void:
	super()
	name = "ServerSelect"
	veil_alpha = 0.28
	logo_rect = PregameKit.rect("server", "logo")
	key_hints = [["↑", ""], ["↓", "Pilih"], ["Enter", "Masuk"], ["Esc", "Keluar Akun"]]


func open(_args := {}) -> void:
	var g := "server"
	var win := PregameKit.rect(g, "window")
	window = TitleDialog.new("Pilih Server", win.size)
	window.position = win.position
	window.visible = true
	add_child(window)
	var last := str(CharacterSession.server.get("id", ""))
	var list: Array = CharacterSession.servers
	for i in mini(list.size(), 4):
		var row := PgServerRow.new().setup(list[i], list[i].id == last, PregameKit.rect(g, "row%d" % i).size)
		PregameKit.place_in(row, PregameKit.rect(g, "row%d" % i), win)
		row.pressed.connect(select.bind(i))
		row.gui_input.connect(_row_input.bind(i))
		window.body.add_child(row)
		rows.append(row)
		if row.server.id == last and not row.disabled:
			selected = i
	banner = PgBanner.new()
	banner.name = "Banner"
	PregameKit.place_in(banner, PregameKit.rect(g, "status"), win)
	window.body.add_child(banner)
	logout_button = PgButton.new().setup("Keluar Akun", "normal", "back", PregameKit.rect(g, "logout").size, 24)
	logout_button.name = "LogoutBtn"
	PregameKit.place_in(logout_button, PregameKit.rect(g, "logout"), win)
	logout_button.pressed.connect(esc)
	window.body.add_child(logout_button)
	enter_button = PgButton.new().setup("Masuk Server", "primary", "globe", PregameKit.rect(g, "enter").size, 26)
	enter_button.name = "EnterBtn"
	PregameKit.place_in(enter_button, PregameKit.rect(g, "enter"), win)
	enter_button.pressed.connect(enter_selected)
	window.body.add_child(enter_button)
	select(selected)
	enter_button.grab_focus.call_deferred()


func select(i: int) -> void:
	if i < 0 or i >= rows.size() or rows[i].disabled:
		return
	selected = i
	for j in rows.size():
		rows[j].set_selected(j == i)
	var s: Dictionary = rows[i].server
	banner.show_banner("info", "Masuk sebagai %s · %d karakter di server %s" % [CharacterSession.account_id, int(s.char_count), s.name])


func _row_input(event: InputEvent, i: int) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.double_click and mb.button_index == MOUSE_BUTTON_LEFT and not rows[i].disabled:
		select(i)
		enter_selected()


func _unhandled_key_input(event: InputEvent) -> void:
	if busy or host.modal != null or not event.is_pressed():
		return
	var step := 0
	if event.is_action("ui_down"):
		step = 1
	elif event.is_action("ui_up"):
		step = -1
	if step == 0:
		return
	var i := selected
	for _n in rows.size():
		i = (i + step + rows.size()) % rows.size()
		if not rows[i].disabled:
			select(i)
			break
	get_viewport().set_input_as_handled()


func enter_selected() -> void:
	if busy or rows.is_empty():
		return
	busy = true
	var s: Dictionary = rows[selected].server
	enter_button.set_busy(true, "Menghubungkan…")
	logout_button.set_enabled(false)
	banner.show_banner("info", "Menghubungkan ke server %s…" % s.name)
	var res: Dictionary = await net.enter_server(CharacterSession.token, str(s.id))
	if not is_inside_tree():
		return
	busy = false
	enter_button.set_busy(false)
	logout_button.set_enabled(true)
	if res.ok:
		CharacterSession.server = s
		host.go("charselect", {"characters": res.characters})
		return
	select(selected)
	if res.error == "server_full":
		host.show_message("Server Penuh", "Server %s sedang penuh" % s.name, "Antrean sedang panjang. Coba lagi sebentar, atau pilih server lain.",
			[{"id": "other", "label": "Pilih Lain", "style": "normal"}, {"id": "retry", "label": "Coba Lagi", "style": "primary", "focus": true}],
			func(id: String) -> void:
				if id == "retry":
					enter_selected())
	else:
		banner.show_banner("err", NetClient.error_text(str(res.error)))


func esc() -> void:
	if busy:
		return
	net.logout()
	CharacterSession.token = ""
	CharacterSession.servers = []
	CharacterSession.account_id = ""
	host.go("login")
