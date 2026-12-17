class_name EquipmentWindow
extends UiWindow
## Alt+Q: what the player wears. Click or right-click a worn slot to take it off; drop an item from the
## bag on a slot (or double-click it in the bag) to wear it.

const LEFT := [["kepala_atas", "Kepala atas"], ["kepala_tengah", "Kepala tengah"], ["kepala_bawah", "Kepala bawah"], ["badan", "Badan"], ["jubah", "Jubah"]]
const RIGHT := [["tangan_kanan", "Tangan kanan"], ["tangan_kiri", "Tangan kiri"], ["sepatu", "Sepatu"], ["aksesori_1", "Aksesori"], ["aksesori_2", "Aksesori"]]

const SIZE_W := 400.0
## Width of a slot's name under it ("Kepala tengah" fits at 12 px).
const LABEL_W := 92.0

var hud: Hud
var slots := {}
var summary: Label
var preview: TextureRect
var name_label: Label
var _preview_job := ""
var _dirty := true


func _init(h: Hud) -> void:
	super("Perlengkapan", Vector2(SIZE_W, 336))
	hud = h


func mark_dirty() -> void:
	_dirty = true


func build() -> void:
	var cols := [LEFT, RIGHT]
	var mid := SIZE_W / 2.0
	UiKit.nine(self, "inset", Vector2(mid - 80, 36), Vector2(160, 288))
	var burst := Burst.new()
	burst.position = Vector2(mid, 150)
	add_child(burst)
	preview = TextureRect.new()
	preview.position = Vector2(mid - 58, 72)
	preview.size = Vector2(117, 173)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(preview)
	name_label = UiKit.label(self, "", 11, "text", Vector2(mid - 76, 296))
	name_label.size = Vector2(152, 18)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for c in 2:
		for i in cols[c].size():
			var slot_id: String = cols[c][i][0]
			var s := UiSlot.new()
			# Each slot sits centred over its name column, which starts one padding in from the frame.
			var col_x := UiWindow.PAD + c * (SIZE_W - UiWindow.PAD * 2.0 - LABEL_W)
			s.position = Vector2(col_x + (LABEL_W - 40) / 2.0, 36 + i * 58)
			s.ref = slot_id
			s.pressed.connect(_pressed.bind(slot_id))
			s.hovered.connect(_hover.bind(slot_id))
			s.unhovered.connect(func(x: UiSlot) -> void: hud.hide_tip(x))
			s.can_drop_cb = _can_drop
			s.drop_cb = _drop
			s.drag_data = _drag
			add_child(s)
			slots[slot_id] = s
			var l := UiKit.label(self, cols[c][i][1], 10, "muted", Vector2(col_x, s.position.y + 41))
			l.size = Vector2(LABEL_W, 14)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary = UiKit.label(self, "", 11, "muted", Vector2(UiWindow.PAD, 326))
	summary.name = "Hint"


func sync() -> void:
	if not visible or hud.player == null:
		return
	var p := hud.player
	for id: String in slots:
		var s: UiSlot = slots[id]
		var item: String = p.equipment.get(id, "")
		if item == "" and id == "tangan_kiri" and p.equipment.has("tangan_kanan") and ItemDB.get_item(p.equipment.tangan_kanan).slot == "dua_tangan":
			s.set_icon(ItemDB.get_item(p.equipment.tangan_kanan).icon)
			s.dimmed = true
			continue
		s.dimmed = false
		s.set_icon(null if item == "" else ItemDB.get_item(item).icon)
		s.rarity = 0 if item == "" else ItemDB.get_item(item).rarity
		s.refine = 0 if item == "" else ItemDB.refine_of(item)
		s.queue_redraw()
	name_label.text = "Kamu / %s" % SkillDB.job_info(p.job).name
	var key := "%s%s%s%s%d" % [p.job, p.gender, p.hair_style, p.hair_color, p.get_instance_id()]
	if key != _preview_job and p._sheets.has("idle"):
		_preview_job = key
		var t := AtlasTexture.new()
		t.atlas = p.portrait_texture()
		t.region = Rect2(Vector2.ZERO, Player.ANIMS.idle.cell)
		preview.texture = t


func _pressed(button: int, double: bool, slot_id: String) -> void:
	if button == MOUSE_BUTTON_RIGHT or double:
		hud.player.unequip_slot(slot_id)
		hud.hide_tip()
		mark_dirty()


func _hover(slot: UiSlot, slot_id: String) -> void:
	var item: String = hud.player.equipment.get(slot_id, "")
	if item != "":
		hud.show_tip(InventoryWindow.item_tip(item), slot)


func _drag(slot: UiSlot) -> Variant:
	return {"kind": "equipped", "slot": slot.ref} if hud.player.equipment.has(slot.ref) else null


func _can_drop(slot: UiSlot, data: Variant) -> bool:
	if not data is Dictionary or data.get("kind", "") != "item":
		return false
	var id := str(data.id)
	var want := hud.player.equip_slot_for(id)
	return want == slot.ref or (want.begins_with("aksesori") and slot.ref.begins_with("aksesori")) or (ItemDB.has_item(id) and ItemDB.get_item(id).slot == slot.ref)


func _drop(_slot: UiSlot, data: Variant) -> void:
	hud.player.equip_item(str(data.id))


## The gold starburst behind the character preview.
class Burst extends Control:
	func _draw() -> void:
		var pts := PackedVector2Array()
		for i in 24:
			var r := 64.0 if i % 2 == 0 else 46.0
			var a := TAU * i / 24.0 - PI / 2.0
			pts.append(Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, Color(1.0, 0.85, 0.4, 0.55))
		draw_circle(Vector2.ZERO, 40.0, Color(1.0, 0.93, 0.62, 0.6))
