class_name GateWindow
extends ServiceWindow
## "Gerbang Merpati": the places the Pigeon Gate flies to (Gate.destinations): pick one and press Berangkat.
## Only maps the character has been to can be picked; the others are listed as placeholders with their price.

const SIZE := Vector2(340, 372)
const ROW_H := 44.0

var rows: Array[Control] = []
var selected := -1
var fly_button: Button
var status_label: Label
var _rows_box := Control.new()
var _dests: Array[Dictionary] = []


func _init(h: Hud) -> void:
	super(h, "Gerbang Merpati", SIZE)
	pos_key = "Gerbang"
	text("Pilih tujuan. Hanya tempat yang pernah kamu datangi.", Vector2(14, 34), 312, 11, "muted")
	_rows_box.position = Vector2(12, 80)
	add_child(_rows_box)
	status_label = UiKit.label(self, "", 12, "text", Vector2(14, 296))
	status_label.size = Vector2(312, 18)
	button("Batal", Vector2(130, 326), Vector2(90, 30), close)
	fly_button = button("Berangkat", Vector2(228, 326), Vector2(100, 30), depart, "primary")
	fly_button.name = "FlyButton"
	player.stats_changed.connect(refresh)


func refresh() -> void:
	if not visible or player == null:
		return
	for r in rows:
		_rows_box.remove_child(r)
		r.queue_free()
	rows.clear()
	_dests = Gate.destinations(player)
	var y := 0.0
	for i in _dests.size():
		var d := _dests[i]
		var row := Control.new()
		row.position = Vector2(0, y)
		row.size = Vector2(316, ROW_H - 4.0)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		var pickable: bool = Gate.blocker(player, d) == "" or d.here
		var fill := ColorRect.new()
		fill.color = Color(UiDB.color("gold"), 0.6) if i == selected else Color(0.45, 0.34, 0.22, 0.12)
		fill.size = row.size
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(fill)
		UiKit.hover_row(row)
		var name_l := UiKit.label(row, str(d.name), 13, "text" if d.ready else "muted", Vector2(10, 4))
		var sub := "kamu di sini" if d.here else ("belum ada petanya" if not d.ready else ("belum pernah ke sana" if not d.visited else "udah pernah ke sana"))
		UiKit.label(row, sub, 11, "muted", Vector2(10, 22))
		var price := UiKit.label(row, "Gratis" if int(d.cost) == 0 else "%s Keping" % UiKit.format_number(int(d.cost)), 12, "gold_dk", Vector2(190, 12))
		price.size = Vector2(118, 18)
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		name_l.modulate.a = 1.0 if pickable else 0.65
		row.gui_input.connect(func(ev: InputEvent) -> void:
			var mb := ev as InputEventMouseButton
			if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				select(i))
		_rows_box.add_child(row)
		rows.append(row)
		y += ROW_H
	fly_button.disabled = selected < 0 or Gate.blocker(player, _dests[selected]) != ""


func select(i: int) -> void:
	selected = i if i >= 0 and i < _dests.size() else -1
	refresh()


func select_name(dest_name: String) -> bool:
	for i in _dests.size():
		if _dests[i].name == dest_name:
			select(i)
			return true
	return false


## The Berangkat button. Flies within this map at once; another map is saved and loaded.
func depart() -> Dictionary:
	if selected < 0:
		return {"ok": false, "why": "pilih tujuan dulu", "scene": ""}
	var out := Gate.travel(player, _dests[selected])
	if not out.ok:
		say(status_label, str(out.why).capitalize(), false)
		return out
	hud.add_message("Terbang lewat Gerbang Merpati ke %s" % _dests[selected].name)
	close()
	hud.close_npc()
	if out.scene != "":
		hud.auto.leaving_map()
		SaveGame.write(player, out.scene, out.cell)
		player.get_tree().change_scene_to_file.call_deferred(out.scene)
	return out
