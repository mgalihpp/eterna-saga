class_name CharacterSelectScreen
extends PregameScreen
## "Pilih Karakter": five slots, the info of the chosen one, Main, Hapus and Ganti Server. A double click on a card plays it,
## a click on an empty card creates a character there. Hapus asks for the exact name first.

var characters: Array = []
var slots: Array[PgSlotCard] = []
var selected := 0
var title_label: Label
var chip: Panel
var chip_label: Label
var info: Control
var info_labels: Dictionary = {}
## Everything of the info panel that only makes sense with a character (hidden for an empty slot).
var _filled_nodes: Array[Control] = []
var hp_fill: Panel
var sp_fill: Panel
var job_pill: Panel
var job_label: Label
var empty_head: Label
var empty_sub: Label
var play_button: PgButton
var delete_button: PgButton
var change_button: PgButton
var banner: PgBanner
var busy := false


func _init() -> void:
	super()
	name = "CharacterSelect"
	veil_alpha = 0.28
	key_hints = [["←", ""], ["→", "Pilih"], ["Enter", "Main"], ["Del", "Hapus"], ["Esc", "Ganti Server"]]


func open(args := {}) -> void:
	characters = args.get("characters", [])
	for sv: Dictionary in CharacterSession.servers:
		if sv.id == CharacterSession.server.get("id", ""):
			sv["char_count"] = characters.size()
	var g := "charselect"
	title_label = PregameKit.outlined(PregameKit.label("Pilih Karakter", 46, PregameKit.CREAM, 0), 7)
	PregameKit.place(title_label, PregameKit.rect(g, "title"))
	add_child(title_label)
	chip = Panel.new()
	chip.name = "ServerChip"
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_stylebox_override("panel", PregameKit.box("frames/pill.png", 19))
	add_child(chip)
	chip_label = PregameKit.label("", 16, PregameKit.PLUM, 700)
	chip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.add_child(chip_label)
	for i in NetClient.SLOTS:
		var c := _character_in(i)
		var card := PgSlotCard.new().setup(i, c)
		PregameKit.place(card, PregameKit.rect(g, "slot%d" % i))
		card.pressed.connect(_clicked.bind(i))
		card.gui_input.connect(_card_input.bind(i))
		add_child(card)
		slots.append(card)
	var panel := PregameKit.card(PregameKit.rect(g, "info"), false)
	panel.name = "Info"
	add_child(panel)
	info = panel
	_build_info()
	play_button = PgButton.new().setup("Main", "primary", "play", PregameKit.rect(g, "play").size, 30)
	play_button.name = "PlayBtn"
	PregameKit.place(play_button, PregameKit.rect(g, "play"))
	play_button.pressed.connect(play)
	add_child(play_button)
	delete_button = PgButton.new().setup("Hapus", "danger", "trash", PregameKit.rect(g, "delete").size, 24)
	delete_button.name = "DeleteBtn"
	PregameKit.place(delete_button, PregameKit.rect(g, "delete"))
	delete_button.pressed.connect(ask_delete)
	add_child(delete_button)
	change_button = PgButton.new().setup("Ganti Server", "normal", "globe", PregameKit.rect(g, "change_server").size, 24)
	change_button.name = "ChangeServerBtn"
	PregameKit.place(change_button, PregameKit.rect(g, "change_server"))
	change_button.pressed.connect(esc)
	add_child(change_button)
	banner = PgBanner.new()
	banner.name = "Banner"
	PregameKit.place(banner, PregameKit.rect(g, "status"))
	add_child(banner)
	var first := 0
	var last := str(CharacterSession.character.get("char_id", ""))
	for i in slots.size():
		if not slots[i].is_empty() and (last == "" or slots[i].character.char_id == last):
			first = i
			break
	if args.has("select_slot"):
		first = int(args.select_slot)
	select(first)
	_update_chip()
	play_button.grab_focus.call_deferred()


func _character_in(slot: int) -> Dictionary:
	for c: Dictionary in characters:
		if int(c.slot) == slot:
			return c
	return {}


func _build_info() -> void:
	var r := PregameKit.rect("charselect", "info")
	var name_l := PregameKit.label("", 32, PregameKit.INK, 0)
	name_l.position = Vector2(32, 18)
	name_l.size = Vector2(300, 44)
	info.add_child(name_l)
	_filled_nodes.append(name_l)
	info_labels["name"] = name_l
	job_pill = Panel.new()
	job_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	job_pill.add_theme_stylebox_override("panel", PregameKit.box("frames/pill_job.png", 14))
	info.add_child(job_pill)
	_filled_nodes.append(job_pill)
	job_label = PregameKit.label("", 13, PregameKit.PLUM, 700)
	job_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	job_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	job_pill.add_child(job_label)
	var rows := [["base", "Base Level", 94], ["job", "Job Level", 126], ["map", "Lokasi", 158], ["last", "Terakhir main", 190]]
	for row: Array in rows:
		var k := PregameKit.label(str(row[1]), 15, PregameKit.MUTED, 600)
		k.position = Vector2(32, int(row[2]) - 12)
		k.size = Vector2(150, 24)
		info.add_child(k)
		_filled_nodes.append(k)
		var v := PregameKit.label("", 17, PregameKit.INK, 700)
		v.position = Vector2(182, int(row[2]) - 12)
		v.size = Vector2(260, 24)
		info.add_child(v)
		_filled_nodes.append(v)
		info_labels[row[0]] = v
	for row: Array in [["hp", "HP", 96], ["sp", "SP", 128]]:
		var k := PregameKit.label(str(row[1]), 15, PregameKit.MUTED, 700)
		k.position = Vector2(460, int(row[2]) - 12)
		k.size = Vector2(32, 24)
		info.add_child(k)
		_filled_nodes.append(k)
		var track := Panel.new()
		track.mouse_filter = Control.MOUSE_FILTER_IGNORE
		track.add_theme_stylebox_override("panel", PregameKit.box("frames/bar_track.png", 8))
		track.position = Vector2(492, int(row[2]) - 8)
		track.size = Vector2(360, 16)
		info.add_child(track)
		_filled_nodes.append(track)
		var fill := Panel.new()
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill.add_theme_stylebox_override("panel", PregameKit.box("frames/bar_fill_%s.png" % row[0], 6))
		fill.position = Vector2(2, 2)
		fill.size = Vector2(356, 12)
		track.add_child(fill)
		info_labels[row[0] + "_fill"] = fill
		var num := PregameKit.label("", 15, PregameKit.TEXT, 700)
		num.position = Vector2(864, int(row[2]) - 12)
		num.size = Vector2(150, 24)
		info.add_child(num)
		_filled_nodes.append(num)
		info_labels[row[0]] = num
	for row: Array in [["hair", 167], ["gender", 191]]:
		var l := PregameKit.label("", 14, PregameKit.MUTED, 600)
		l.position = Vector2(492, int(row[1]) - 12)
		l.size = Vector2(500, 22)
		info.add_child(l)
		_filled_nodes.append(l)
		info_labels[row[0]] = l
	empty_head = PregameKit.label("Belum ada karakter di server ini", 24, PregameKit.INK, 0)
	empty_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_head.position = Vector2(0, 72)
	empty_head.size = Vector2(r.size.x, 34)
	info.add_child(empty_head)
	empty_sub = PregameKit.label("Pilih slot kosong untuk membuat karakter pertama.", 15, PregameKit.MUTED, 600)
	empty_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_sub.position = Vector2(0, 114)
	empty_sub.size = Vector2(r.size.x, 24)
	info.add_child(empty_sub)


func _update_chip() -> void:
	var s := "Server %s · %d/%d slot terisi" % [CharacterSession.server.get("name", ""), characters.size(), NetClient.SLOTS]
	chip_label.text = s
	var w := chip_label.get_theme_font("font").get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 22.0
	var chip_rect := PregameKit.rect("charselect", "server_chip")
	chip.position = Vector2(chip_rect.position.x - w, chip_rect.position.y)
	chip.size = Vector2(w, chip_rect.size.y)
	chip_label.position = Vector2.ZERO
	chip_label.size = chip.size


func current() -> Dictionary:
	return slots[selected].character if selected < slots.size() else {}


func select(i: int) -> void:
	selected = clampi(i, 0, slots.size() - 1)
	for j in slots.size():
		slots[j].set_selected(j == selected)
	_refresh_info()


func _refresh_info() -> void:
	var c := current()
	var filled := not c.is_empty()
	for n in _filled_nodes:
		n.visible = filled
	empty_head.visible = not filled
	empty_sub.visible = not filled
	if not filled:
		empty_head.text = "Belum ada karakter di server ini" if characters.is_empty() else "Slot %d kosong" % (selected + 1)
		empty_sub.text = "Pilih slot kosong untuk membuat karakter pertama." if characters.is_empty() else "Klik kartu ini untuk membuat karakter baru."
	else:
		info_labels.name.text = c.name
		var nw := (info_labels.name as Label).get_theme_font("font").get_string_size(str(c.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
		job_label.text = str(c.job)
		var jw := job_label.get_theme_font("font").get_string_size(job_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 28.0
		job_pill.position = Vector2(32.0 + nw + 14.0, 28)
		job_pill.size = Vector2(jw, 28)
		job_label.position = Vector2.ZERO
		job_label.size = job_pill.size
		info_labels.base.text = str(int(c.base_level))
		info_labels.job.text = str(int(c.job_level))
		info_labels.map.text = str(c.map_name)
		info_labels.last.text = last_played_text(int(c.get("last_played", 0)))
		info_labels.hp.text = "%d / %d" % [int(c.hp), int(c.hp_max)]
		info_labels.sp.text = "%d / %d" % [int(c.sp), int(c.sp_max)]
		(info_labels.hp_fill as Control).size.x = 356.0 * clampf(float(c.hp) / maxf(float(c.hp_max), 1.0), 0.0, 1.0)
		(info_labels.sp_fill as Control).size.x = 356.0 * clampf(float(c.sp) / maxf(float(c.sp_max), 1.0), 0.0, 1.0)
		info_labels.hair.text = "Rambut: %s · %s" % [CharacterLook.style_label(str(c.gender), str(c.hair_style)), CharacterLook.color_label(str(c.hair_color))]
		info_labels.gender.text = "Jenis kelamin: %s" % CharacterLook.GENDER_LABELS.get(str(c.gender), "-")
	play_button.set_enabled(filled and not busy)
	delete_button.set_enabled(filled and not busy)
	banner.show_banner("info", "Klik dua kali kartu karakter untuk langsung main." if filled else "Klik kartu kosong untuk membuat karakter baru.")


static func last_played_text(unix: int) -> String:
	if unix <= 0:
		return "Belum pernah"
	var then := Time.get_datetime_dict_from_unix_time(unix + int(Time.get_time_zone_from_system().bias) * 60)
	var now := Time.get_datetime_dict_from_unix_time(int(Time.get_unix_time_from_system()) + int(Time.get_time_zone_from_system().bias) * 60)
	var clock := "%02d.%02d" % [then.hour, then.minute]
	if then.year == now.year and then.month == now.month and then.day == now.day:
		return "Hari ini, " + clock
	return "%02d/%02d/%d, %s" % [then.day, then.month, then.year, clock]


func _clicked(i: int) -> void:
	if busy:
		return
	if slots[i].is_empty():
		select(i)
		create_here()
	else:
		select(i)


func _card_input(event: InputEvent, i: int) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.double_click and mb.button_index == MOUSE_BUTTON_LEFT and not slots[i].is_empty():
		select(i)
		play()


func _unhandled_key_input(event: InputEvent) -> void:
	if busy or host.modal != null or not event.is_pressed() or (event as InputEventKey).echo:
		return
	if event.is_action("ui_left"):
		select(selected - 1)
	elif event.is_action("ui_right"):
		select(selected + 1)
	elif (event as InputEventKey).keycode == KEY_DELETE:
		ask_delete()
	else:
		return
	get_viewport().set_input_as_handled()


func create_here() -> void:
	if current().is_empty():
		host.go("create", {"slot": selected, "characters": characters})


func play() -> void:
	var c := current()
	if c.is_empty():
		create_here()
		return
	host.go("loading", {"character": c})


func ask_delete() -> void:
	var c := current()
	if busy or c.is_empty() or host.modal != null:
		return
	var d := DeleteDialog.new(c)
	d.close_requested.connect(host.close_modal)
	d.confirmed.connect(_delete.bind(c))
	host.open_modal(d)


func _delete(typed: String, c: Dictionary) -> void:
	var res: Dictionary = await net.delete_character(str(CharacterSession.server.id), str(c.char_id), typed)
	if not is_inside_tree():
		return
	host.close_modal()
	if not res.ok:
		banner.show_banner("err", NetClient.error_text(str(res.error)))
		return
	characters = characters.filter(func(x: Dictionary) -> bool: return x.char_id != c.char_id)
	host.go("charselect", {"characters": characters, "select_slot": int(c.slot)})


func esc() -> void:
	host.go("server")
