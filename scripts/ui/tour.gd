class_name Tour
extends Control
## Guided tips that appear the first time a moment happens (a level up, the first skill point, the first
## item ...): the screen dims, the real button or window stays lit and clickable, and a short bubble says
## what to do. Each tour shows once (saved in GameSettings.tours_seen), can be skipped, and is replayed
## from Pengaturan > Ulangi tutorial. Tours are off under a headless run unless `enabled` is set.

const HOLE_PAD := 6.0
const DIM := Color(0.08, 0.05, 0.07, 0.62)
const BUBBLE_W := 300.0
const NPC_NEAR := 7

## A step: text, target (a key of target_rect(), "" for none) and open (a window to open first).
const TOURS := {
	"move": [
		{"text": "Klik tanah buat jalan, klik monster buat nyerang. Barang yang jatuh tinggal diklik buat dipungut.", "target": ""},
		{"text": "Enter buat ngobrol di chat. Skill dipakai lewat hotbar F1 sampai F9.", "target": "hotbar"},
	],
	"levelup": [
		{"text": "Naik level! Kamu dapat poin stat. Buka Status (Alt+A).", "target": "menu_status"},
		{"text": "Tekan + di stat yang mau dinaikkan, lalu Terapkan.", "target": "win_status", "open": "status"},
	],
	"skillpoint": [
		{"text": "Kamu punya skill point. Buka Skill (Alt+S).", "target": "menu_skill"},
		{"text": "Klik ikon skill, tekan + di pojoknya, lalu Terapkan. Skill yang masih kekunci bilang kenapa lewat tooltip-nya.", "target": "win_skill", "open": "skill"},
		{"text": "Tombol ini khusus buat ganti job, terpisah dari poin skill. Menambah poin nggak pernah ganti job. Tombol aktif kalau syaratnya terpenuhi.", "target": "job_button", "open": "skill"},
	],
	"bag": [
		{"text": "Barang yang kamu ambil masuk ke Tas (Alt+E). Klik barangnya buat memakai.", "target": "menu_bag"},
	],
	"equip": [
		{"text": "Ada barang yang bisa dipasang di badan. Buka Perlengkapan (Alt+Q) buat memakainya.", "target": "menu_equip"},
	],
	"hotbar": [
		{"text": "Skill yang sudah dipelajari bisa dipasang di sini: seret ikonnya dari jendela Skill ke slot F1 sampai F9, atau tekan Pin ke hotbar.", "target": "hotbar"},
	],
	"npc": [
		{"text": "Ada NPC di dekat sini (nama hijau). Klik dia buat ngobrol, ambil quest, atau belanja.", "target": "npc"},
	],
	"jobchange": [
		{"text": "Syarat ganti job sudah terpenuhi. Buka Skill (Alt+S).", "target": "menu_skill"},
		{"text": "Tekan Ganti job... lalu pilih job lanjutan. Job level balik ke 1, skill yang sudah dipelajari tetap.", "target": "job_button", "open": "skill"},
	],
}

static var enabled := not GameSettings.is_headless()

var hud: Hud
var active_id := ""
var index := 0
var queue: Array[String] = []
var steps: Array = []
var _dim: Array[ColorRect] = []
var _bubble: Control
var _text: Label
var _next: Button
var _skip: Button
var _hole := Rect2()
var _last_level := -1
var _last_items := -1
var _timer := 0.0


func _init(h: Hud) -> void:
	hud = h
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	for i in 4:
		var r := ColorRect.new()
		r.color = DIM
		r.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(r)
		_dim.append(r)
	_bubble = Control.new()
	add_child(_bubble)
	UiKit.nine(_bubble, "window", Vector2.ZERO, Vector2(BUBBLE_W, 100)).name = "Body"
	_text = UiKit.label(_bubble, "", 12, "text", Vector2(12, 10))
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.size = Vector2(BUBBLE_W - 24, 60)
	_skip = UiKit.button(_bubble, "Lewati", "normal", skip)
	_next = UiKit.button(_bubble, "Lanjut", "primary", next)
	_skip.name = "Skip"
	_next.name = "Next"


func is_active() -> bool:
	return active_id != ""


## Starts a tour unless it was seen; while another one runs it waits in line. True when it will show.
func trigger(id: String) -> bool:
	if not TOURS.has(id) or id in GameSettings.tours_seen or id == active_id or id in queue:
		return false
	if not enabled:
		return false
	if is_active():
		queue.append(id)
	else:
		_start(id)
	return true


func _start(id: String) -> void:
	active_id = id
	steps = TOURS[id]
	index = 0
	GameSettings.tours_seen.append(id)
	GameSettings.save_file()
	visible = true
	_show_step()


func next() -> void:
	if not is_active():
		return
	index += 1
	if index >= steps.size():
		_finish()
	else:
		_show_step()


## Ends this tour (it stays marked as seen) and moves on to the next one waiting.
func skip() -> void:
	_finish()


func _finish() -> void:
	active_id = ""
	steps = []
	visible = false
	if not queue.is_empty():
		_start(queue.pop_front())


func current_text() -> String:
	return str(steps[index].text) if is_active() else ""


func _show_step() -> void:
	var st: Dictionary = steps[index]
	AudioManager.ui("ui_notify")
	if st.has("open"):
		hud.tour_open(str(st.open))
	_text.text = st.text
	var last := index == steps.size() - 1
	_next.text = "Selesai" if last else "Lanjut"
	_layout()


func _process(delta: float) -> void:
	if is_active():
		_layout()
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.3
		watch()


## The rectangle a step points at, in screen coordinates (empty when it points at nothing).
func target_rect(key: String) -> Rect2:
	return hud.tour_target(key)


func _layout() -> void:
	if get_index() != get_parent().get_child_count() - 1:
		move_to_front()
	var vp := get_viewport_rect().size
	var st: Dictionary = steps[index]
	_hole = target_rect(str(st.get("target", "")))
	if _hole.has_area():
		_hole = _hole.grow(HOLE_PAD).intersection(Rect2(Vector2.ZERO, vp))
	var h := _hole if _hole.has_area() else Rect2(vp / 2.0, Vector2.ZERO)
	var full := not _hole.has_area()
	_dim[0].position = Vector2.ZERO
	_dim[0].size = Vector2(vp.x, h.position.y)
	_dim[1].position = Vector2(0, h.end.y)
	_dim[1].size = Vector2(vp.x, vp.y - h.end.y)
	_dim[2].position = Vector2(0, h.position.y)
	_dim[2].size = Vector2(h.position.x, h.size.y)
	_dim[3].position = Vector2(h.end.x, h.position.y)
	_dim[3].size = Vector2(vp.x - h.end.x, h.size.y)
	if full:
		_dim[0].size = vp
		for i in range(1, 4):
			_dim[i].size = Vector2.ZERO
	# Bubble below the hole if it fits, else above; centred with no target.
	var text_h := _text.get_minimum_size().y
	var bh := maxf(text_h, 24.0) + 58.0
	_text.size = Vector2(BUBBLE_W - 24, text_h)
	(_bubble.get_node("Body") as NinePatchRect).size = Vector2(BUBBLE_W, bh)
	_skip.position = Vector2(12, bh - 38)
	_skip.size = Vector2(80, 28)
	_next.position = Vector2(BUBBLE_W - 102, bh - 38)
	_next.size = Vector2(90, 28)
	var pos: Vector2
	if full:
		pos = (vp - Vector2(BUBBLE_W, bh)) / 2.0
	else:
		var below := h.end.y + 10.0
		pos = Vector2(h.position.x + h.size.x / 2.0 - BUBBLE_W / 2.0, below if below + bh < vp.y - 8.0 else h.position.y - bh - 10.0)
	pos.x = clampf(pos.x, 8.0, vp.x - BUBBLE_W - 8.0)
	pos.y = clampf(pos.y, 8.0, vp.y - bh - 8.0)
	_bubble.position = pos
	queue_redraw()


func _draw() -> void:
	if _hole.has_area():
		draw_rect(_hole, Color.html("#f2c14e"), false, 2.0)


## Looks for the moments that start a tour; cheap, runs a few times a second.
func watch() -> void:
	var p := hud.player
	if p == null or p.dead or hud.npc_dialog().is_open():
		return
	if _last_level < 0:
		_last_level = p.level
		_last_items = _item_total()
	if p.level > _last_level:
		trigger("levelup")
	_last_level = p.level
	var total := _item_total()
	if total > _last_items:
		trigger("bag")
	_last_items = total
	if p.skill_points > 0:
		trigger("skillpoint")
	for id: String in p.inventory.items:
		if ItemDB.is_equipment(id):
			trigger("equip")
			break
	if hud.has_unpinned_skill():
		trigger("hotbar")
	var kids := SkillDB.children_of(p.job)
	if not kids.is_empty() and p.change_job_blocker(kids[0]) == "":
		trigger("jobchange")
	if hud.nearest_npc(NPC_NEAR) != null:
		trigger("npc")


func _item_total() -> int:
	var n := 0
	for id: String in hud.player.inventory.items:
		n += hud.player.inventory.items[id]
	return n
