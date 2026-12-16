class_name SavePointWindow
extends ServiceWindow
## "Titik simpan": Ratri asks, then the respawn point moves to her spot (Gate.save_point). Free.

const SIZE := Vector2(380, 150)

var question: Label
var confirm_button: Button


func _init(h: Hud) -> void:
	super(h, "Titik simpan", SIZE)
	pos_key = "Titik simpan"
	question = text("", Vector2(16, 36), 348, 13)
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button("Nggak jadi", Vector2(70, 108), Vector2(110, 30), close)
	confirm_button = button("Simpan", Vector2(196, 108), Vector2(110, 30), confirm, "primary")
	confirm_button.name = "SaveButton"


func refresh() -> void:
	if npc != null:
		question.text = "Simpan titik kembali di sini, dekat %s?\nKalau tumbang, kamu bangun di sini." % npc.display_name


func confirm() -> Vector2i:
	if npc == null:
		return Vector2i(-1, -1)
	var cell := Gate.save_point(player, npc)
	hud.add_message("Titik kembali disimpan dekat %s" % npc.display_name)
	AudioManager.ui("ui_equip")
	close()
	return cell
