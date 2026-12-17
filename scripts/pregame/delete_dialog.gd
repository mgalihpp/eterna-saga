class_name DeleteDialog
extends TitleDialog
## "Hapus Karakter": the character is gone for good, so the exact name has to be typed before Hapus turns on.

signal confirmed(typed_name: String)

var field: PgField
var hint: PgHint
var cancel_button: PgButton
var delete_button: PgButton
var target_name := ""


func _init(c: Dictionary = {}) -> void:
	var g := "delete_dialog"
	var r := PregameKit.rect(g, "window")
	super("Hapus Karakter", r.size, true)
	name = "DeleteDialog"
	position = r.position
	visible = true
	target_name = str(c.get("name", ""))
	var head := PregameKit.label("Hapus %s?" % target_name, 27, PregameKit.INK, 0)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_put(head, "title")
	var text := PregameKit.label("%s (%s Lv %d) dan semua barangnya hilang permanen.\nTindakan ini tidak bisa dibatalkan." % [target_name, c.get("job", "Fledgling"), int(c.get("base_level", 1))], 15, PregameKit.PLUM2, 400)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_put(text, "body")
	_put(PregameKit.label("Ketik nama karakter untuk konfirmasi", 16, PregameKit.INK, 600), "lab")
	field = PgField.new().setup("", "", false, 16)
	field.name = "NameField"
	_put(field, "name")
	hint = PgHint.new()
	hint.show_hint("muted", "Tombol Hapus aktif setelah nama cocok persis.")
	_put(hint, "hint")
	cancel_button = PgButton.new().setup("Batal", "normal", "", PregameKit.rect(g, "cancel").size, 24)
	cancel_button.name = "CancelBtn"
	_put(cancel_button, "cancel")
	cancel_button.pressed.connect(close_requested.emit)
	delete_button = PgButton.new().setup("Hapus", "danger", "trash", PregameKit.rect(g, "confirm").size, 24)
	delete_button.name = "DeleteBtn"
	_put(delete_button, "confirm")
	delete_button.set_enabled(false)
	delete_button.pressed.connect(func() -> void: confirmed.emit(field.text))
	field.text_changed.connect(func(t: String) -> void: delete_button.set_enabled(t == target_name and target_name != ""))
	field.text_submitted.connect(func(t: String) -> void:
		if t == target_name:
			confirmed.emit(t))
	default_focus = field


func _put(c: Control, key: String) -> void:
	PregameKit.place_in(c, PregameKit.rect("delete_dialog", key), PregameKit.rect("delete_dialog", "window"))
	body.add_child(c)
