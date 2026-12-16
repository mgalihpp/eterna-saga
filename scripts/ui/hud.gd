class_name Hud
extends CanvasLayer
## The game UI of the design page (res://ui/), built in code so there is no scene to keep in sync.
## Always on screen: basic info (name, HP/SP/EXP bars, weight, keping), the menu bar, the minimap,
## the buff row, the quest tracker, the chat box, the hotbar (F1-F9, also 1-9; F12 = next set) and the
## cast bar. Windows you open and drag: Status (Alt+A), Tas (Alt+E), Perlengkapan (Alt+Q), Skill (Alt+S),
## plus the NPC dialog and shop. The death screen shows while the player is down.

const MAX_LOG := 40
const SLOTS := 9
const SETS := 4
const KEYS := ["F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9"]
## Slots a new game starts with; the rest are empty until a skill or item is dropped on them.
## Only items: a skill goes on the bar once it is learned (Skill window, Pin ke hotbar, or a drag).
const DEFAULT_HOTBAR := [
	{"item": "red_potion"},
	{"item": "blue_potion"},
]

var map: MovementMap
var player: Player
## Four sets of nine slots; `hotbar` is the set in use. A slot is {} (empty), {"skill": id} or {"item": id}.
var hotbar_sets: Array = []
var hotbar: Array[Dictionary] = []
var set_index := 0
var tip := UiTip.new()
var status_win: StatusWindow
var inventory_win: InventoryWindow
var equipment_win: EquipmentWindow
var skill_win: SkillWindow
var party_win: UiWindow
var options_win: UiWindow
var tour: Tour
var quest_win: QuestWindow
var _fps_label: Label
var _fps_timer := 0.0
var _party_box: VBoxContainer
var _party_rows: Array = []
var _party_hint: Label

var _root := Control.new()
var _npc_dialog: NpcDialog
var _info_panel: Control
var _title_label: Label
var _level_label: Label
var _hp_bar: UiBar
var _sp_bar: UiBar
var _base_bar: UiBar
var _job_bar: UiBar
var _weight_label: Label
var _keping_label: Label
var _menu: Control
## Gold counters on the Status and Skill icons while stat or skill points wait to be spent.
var _badges := {}
var _minimap: Minimap
var _minimap_panel: Control
var _coord_label: Label
var _buff_row: Control
var _buff_key := ""
var _quest_win: Control
var _quest_label: Label
var _chat_panel: Control
var _chat_log: RichTextLabel
var _chat_input: LineEdit
var _chat_strip: Panel
var _target_panel: Control
var _target_name: Label
var _target_info: Label
var _target_bar: UiBar
var _target_icon: TextureRect
var _target_id := ""
var _hotbar_panel: Control
var _hotbar_slots: Array[UiSlot] = []
var _set_label: Label
var _cast_bar: UiBar
var _hint_label: Label
var _choice_win: UiWindow
var _choice_box: VBoxContainer
var _stall_win: UiWindow
var _stall_box: VBoxContainer
var _stall_key := ""
var _death_layer: Control
var _dim_layer: CanvasLayer
var _death_info: Label
var _log: Array[String] = []
var _tip_owner: Object


## Skill id -> its row controls of the skill window (kept for the tests and the job-line check).
var _skill_rows: Dictionary:
	get:
		return skill_win.rows


func setup(m: MovementMap) -> void:
	map = m
	player = m.player
	hotbar_sets.clear()
	var saved := SaveGame.saved_hotbar()
	for s in SETS:
		var set_slots: Array[Dictionary] = []
		for i in SLOTS:
			var slot := {}
			if s < saved.size() and saved[s] is Array and i < saved[s].size():
				slot = saved[s][i]
			elif s == 0 and saved.is_empty() and i < DEFAULT_HOTBAR.size():
				slot = DEFAULT_HOTBAR[i].duplicate()
			set_slots.append(slot)
		hotbar_sets.append(set_slots)
	hotbar = hotbar_sets[0]
	prune_hotbar()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build()
	_npc_dialog = NpcDialog.new()
	add_child(_npc_dialog)
	_npc_dialog.setup(player)
	add_child(tip)
	tour = Tour.new(self)
	add_child(tour)
	get_viewport().size_changed.connect(func() -> void: get_tree().call_group("ui_windows", "_keep_on_screen"))
	player.stats_changed.connect(_refresh_all)
	player.inventory.changed.connect(_refresh_all)
	player.message.connect(add_message)
	player.choice_requested.connect(_show_choice)
	get_viewport().size_changed.connect(_layout)
	_layout()


func add_message(text: String) -> void:
	_log.append(text)
	if _log.size() > MAX_LOG:
		_log.pop_front()
	_chat_log.clear()
	for line in _log:
		var col := Color.html("#ff8a6a") if line.contains("pingsan") or line.contains("tidak bisa") else Color.html("#ffe08a")
		_chat_log.push_color(Color.WHITE if line.begins_with("Kamu: ") else col)
		_chat_log.add_text(line + "\n")
		_chat_log.pop()


func open_npc(npc: Npc) -> void:
	_npc_dialog.open(npc)


func close_npc() -> void:
	_npc_dialog.close()


func npc_dialog() -> NpcDialog:
	return _npc_dialog


func toggle_status() -> void:
	status_win.toggle()


func toggle_inventory() -> void:
	inventory_win.toggle()


func toggle_equipment() -> void:
	equipment_win.toggle()


func toggle_skills() -> void:
	skill_win.toggle()


func toggle_quest() -> void:
	quest_win.toggle()


func toggle_minimap() -> void:
	_minimap_panel.visible = not _minimap_panel.visible


func show_party() -> void:
	party_win.toggle()
	_refresh_party()


## Where a tour step points, in screen coordinates ("" or unknown = nothing).
func tour_target(key: String) -> Rect2:
	var c: Control = null
	match key:
		"menu_status": c = _menu.get_node_or_null("MenuStatus")
		"menu_bag": c = _menu.get_node_or_null("MenuTas")
		"menu_equip": c = _menu.get_node_or_null("MenuPerlengkapan")
		"menu_skill": c = _menu.get_node_or_null("MenuSkill")
		"win_status": c = status_win
		"win_skill": c = skill_win
		"job_button": c = skill_win.job_button
		"hotbar": c = _hotbar_panel
		"npc":
			var n := nearest_npc(99)
			if n != null:
				var at := n.get_global_transform_with_canvas().origin
				return Rect2(at - Vector2(30, 100), Vector2(60, 110))
	if c == null or not c.is_visible_in_tree():
		return Rect2()
	return c.get_global_rect()


func tour_open(key: String) -> void:
	match key:
		"status": status_win.open()
		"skill": skill_win.open()


## The closest NPC within `tiles` tiles of the player, or null.
func nearest_npc(tiles: int) -> Npc:
	var best: Npc = null
	var best_d := tiles + 1
	for u in map.units.get_children():
		var n := u as Npc
		if n != null:
			var d := maxi(absi(n.cell.x - player.cell.x), absi(n.cell.y - player.cell.y))
			if d < best_d:
				best = n
				best_d = d
	return best


## True when an active skill is learned but sits on no hotbar slot.
func has_unpinned_skill() -> bool:
	for id: String in player.skill_levels:
		if player.skill_levels[id] > 0 and SkillDB.has_skill(id) and SkillDB.get_skill(id).type == "active":
			var pinned := false
			for set_slots: Array in hotbar_sets:
				for slot: Dictionary in set_slots:
					pinned = pinned or slot.get("skill", "") == id
			if not pinned:
				return true
	return false


func show_options() -> void:
	options_win.toggle()


## Esc: the dialog first, then the window on top, and with nothing open the options.
func escape() -> void:
	if tour.is_active():
		tour.skip()
		return
	if npc_dialog().is_open():
		close_npc()
		return
	var top: UiWindow = null
	for w: UiWindow in [options_win, quest_win, party_win, skill_win, inventory_win, equipment_win, status_win, _choice_win, _stall_win]:
		if w.visible and (top == null or w.get_index() > top.get_index()):
			top = w
	if top != null:
		top.close()
	else:
		options_win.open()


## Rows of the party window: you and the friends standing on the map (stand-ins for party members).
func _refresh_party() -> void:
	if not party_win.visible:
		return
	var members: Array = [player]
	members.append_array(map.allies())
	if members.size() != _party_rows.size():
		for c in _party_box.get_children():
			_party_box.remove_child(c)
			c.queue_free()
		_party_rows.clear()
		for m: Unit in members:
			var row := Control.new()
			row.custom_minimum_size = Vector2(190, 38)
			var nm := UiKit.label(row, SkillDB.job_info(player.job).name + " (kamu)" if m == player else (m as Ally).display_name, 12, "text", Vector2(0, 0))
			var hp := UiBar.new("bar_fill_hp", Vector2(150, 12))
			hp.position = Vector2(0, 18)
			row.add_child(hp)
			var sp := UiBar.new("bar_fill_sp", Vector2(150, 12))
			sp.position = Vector2(0, 30)
			sp.visible = m == player
			row.add_child(sp)
			row.custom_minimum_size.y = 46
			_party_box.add_child(row)
			_party_rows.append([m, hp, sp])
		_party_hint.visible = members.size() == 1
	for r: Array in _party_rows:
		var u: Unit = r[0]
		(r[1] as UiBar).set_values(u.hp, u.max_hp, "%d / %d" % [u.hp, u.max_hp])
		if u == player:
			(r[2] as UiBar).set_values(player.sp, player.max_sp, "%d / %d" % [player.sp, player.max_sp])


# --- tooltips -------------------------------------------------------------------

## Shows a tooltip for a UI element until hide_tip(owner) is called. `data` is UiTip.show_tip's dictionary.
func show_tip(data: Dictionary, owner: Object) -> void:
	_tip_owner = owner
	tip.show_tip(data, get_viewport().get_mouse_position())


func hide_tip(owner: Object = null) -> void:
	if owner == null or owner == _tip_owner:
		tip.hide_tip()
		_tip_owner = null


# --- hotbar ------------------------------------------------------------------------

func hotbar_use(index: int) -> void:
	var slot: Dictionary = hotbar[index]
	if slot.has("skill"):
		map.request_skill(slot.skill)
	elif slot.has("item"):
		player.use_item(slot.item)


func next_hotbar_set() -> void:
	select_hotbar_set((set_index + 1) % SETS)


func select_hotbar_set(i: int) -> void:
	set_index = posmod(i, SETS)
	hotbar = hotbar_sets[set_index]
	_refresh_hotbar()


## Pins a skill to the first empty slot after the four defaults, else to the last slot.
## Returns the slot index.
func pin_skill(id: String) -> int:
	for i in range(DEFAULT_HOTBAR.size(), SLOTS):
		if hotbar[i].is_empty():
			hotbar[i] = {"skill": id}
			_refresh_hotbar()
			return i
	hotbar[SLOTS - 1] = {"skill": id}
	_refresh_hotbar()
	return SLOTS - 1


## Drops something on a slot: {"kind": "skill"/"item", "id": ...} from a window, or
## {"kind": "hotbar", "from": i} from another slot (the two swap). Returns whether it was accepted.
func hotbar_drop(index: int, data: Dictionary) -> bool:
	if index < 0 or index >= SLOTS:
		return false
	match str(data.get("kind", "")):
		"skill":
			var id := str(data.get("id", ""))
			if not SkillDB.has_skill(id) or SkillDB.get_skill(id).type != "active" or player.skill_level(id) < 1:
				return false
			hotbar[index] = {"skill": id}
		"item":
			var id := str(data.get("id", ""))
			if not ItemDB.has_item(id) or not ItemDB.is_usable(id):
				return false
			hotbar[index] = {"item": id}
		"hotbar":
			var from := int(data.get("from", -1))
			if from < 0 or from >= SLOTS or from == index:
				return false
			var held: Dictionary = hotbar[index]
			hotbar[index] = hotbar[from]
			hotbar[from] = held
		_:
			return false
	_refresh_hotbar()
	return true


## Empties every slot (of all sets) that holds a skill the player has not learned, or that is no longer
## active or in the job line (after a reset, a job change, an old save or a cheat). Returns how many.
func prune_hotbar() -> int:
	var removed := 0
	var chain := SkillDB.job_chain(player.job)
	for set_slots: Array in hotbar_sets:
		for i in set_slots.size():
			var slot: Dictionary = set_slots[i]
			if not slot.has("skill"):
				continue
			var id := str(slot.skill)
			if not SkillDB.has_skill(id) or player.skill_level(id) < 1 or not SkillDB.get_skill(id).job in chain:
				set_slots[i] = {}
				removed += 1
	return removed


func hotbar_clear(index: int) -> void:
	hotbar[index] = {}
	_refresh_hotbar()


## Text of the slot's hotkey, and for a slot that cannot act what is wrong with it.
func _slot_text(i: int) -> String:
	var slot: Dictionary = hotbar[i]
	if slot.has("skill") and player.skill_cast(slot.skill).is_empty():
		return "%s belum belajar" % KEYS[i]
	return KEYS[i]


## Fraction of a skill's cooldown left (0 = ready), for the radial sweep on its slot.
func cooldown_fraction(skill_id: String) -> float:
	var left := player.caster.cooldown_left(skill_id)
	if left <= 0.0:
		return 0.0
	var cast := player.skill_cast(skill_id)
	var total: float = maxf(float(cast.get("cd_ms", left)), left)
	return clampf(left / total, 0.0, 1.0)


func _refresh_hotbar() -> void:
	for i in SLOTS:
		var s: UiSlot = _hotbar_slots[i]
		var slot: Dictionary = hotbar[i]
		s.key_text = KEYS[i]
		s.ref = ""
		s.dimmed = false
		s.no_sp = false
		s.qty = 0
		s.show_qty = false
		s.cooldown_frac = 0.0
		s.cooldown_left = 0.0
		if slot.has("skill"):
			var id: String = slot.skill
			s.ref = id
			s.set_icon(UiDB.skill_icon(id))
			var cast := player.skill_cast(id)
			s.dimmed = cast.is_empty()
			s.no_sp = not cast.is_empty() and player.sp < int(cast.sp)
			var frac := cooldown_fraction(id)
			if frac > 0.0:
				s.cooldown_frac = frac
				s.cooldown_left = player.caster.cooldown_left(id) / 1000.0
		elif slot.has("item"):
			var id: String = slot.item
			s.ref = id
			s.set_icon(ItemDB.get_item(id).icon)
			s.qty = player.inventory.count(id)
			s.show_qty = true
			s.dimmed = s.qty == 0
		else:
			s.set_icon(null)
		s.casting = player.caster.is_casting() and slot.has("skill") and player.caster.casting.skill.id == slot.skill
		s.queue_redraw()
	_set_label.text = str(set_index + 1)


func _hotbar_tip(i: int) -> void:
	var slot: Dictionary = hotbar[i]
	if slot.has("skill"):
		show_tip(SkillWindow.skill_tip(player, null, slot.skill), _hotbar_slots[i])
	elif slot.has("item"):
		show_tip(InventoryWindow.item_tip(slot.item), _hotbar_slots[i])


# --- per frame -------------------------------------------------------------------------

func _process(_delta: float) -> void:
	if player == null:
		return
	_update_fps(_delta)
	var mvp := _minimap.mvp_alert()
	if mvp != "":
		add_message("MVP di dekat: %s!" % mvp)
		_mvp_flash = 3.0
	_mvp_flash = maxf(_mvp_flash - _delta, 0.0)
	_title_label.text = SkillDB.job_info(player.job).name
	_level_label.text = "Base %d  ·  Job %d" % [player.level, player.job_level]
	_hp_bar.set_values(player.hp, player.max_hp, "%s / %s" % [UiKit.format_number(player.hp), UiKit.format_number(player.max_hp)])
	_sp_bar.set_values(player.sp, player.max_sp, "%s / %s" % [UiKit.format_number(player.sp), UiKit.format_number(player.max_sp)])
	var need := player.exp_to_next()
	_base_bar.set_values(player.exp_points, need, "%.1f%%" % (100.0 * player.exp_points / maxi(need, 1)))
	if player.job_level >= Player.JOB_MAX_LEVEL:
		_job_bar.set_values(1, 1, "MAX")
	else:
		var jneed := player.job_exp_to_next()
		_job_bar.set_values(player.job_exp, jneed, "%.1f%%" % (100.0 * player.job_exp / maxi(jneed, 1)))
	_weight_label.text = "%s / %s" % [UiKit.format_number(player.weight()), UiKit.format_number(player.max_weight())]
	_keping_label.text = "%s Keping" % UiKit.format_number(player.keping)
	_coord_label.text = "MVP di dekat!" if _mvp_flash > 0.0 else "%d, %d" % [player.cell.x, player.cell.y]
	_update_badges()
	if prune_hotbar() > 0:
		_refresh_hotbar()
	_refresh_party()
	_refresh_hotbar_state()
	_update_quest_tracker()
	quest_win.sync()
	_update_buffs()
	_update_stall()
	_hint_label.visible = map.skill_targeting
	if map.skill_targeting:
		var pending := map.pending_skill()
		_hint_label.text = "%s: klik %s (klik kanan / Esc batal)" % [pending.name, "tanah" if pending.target == "ground" else "monster target"]
	_cast_bar.visible = player.caster.is_casting()
	_cast_bar.set_values(player.caster.cast_progress(), 1.0, "")
	_death_layer.visible = player.dead
	_dim_layer.visible = player.dead
	if player.dead:
		_death_info.text = "EXP berkurang sedikit. Kamu bangkit dengan HP penuh di titik awal."
	_update_target()
	skill_win.sync()
	equipment_win.sync()
	status_win.sync()
	inventory_win.sync()


func _update_fps(delta: float) -> void:
	if _fps_label == null:
		_fps_label = UiKit.outline(UiKit.label(_root, "", 11, "text", Vector2(0, 4)))
		_fps_label.add_theme_color_override("font_color", Color.WHITE)
		_fps_label.size = Vector2(160, 16)
	_fps_label.visible = GameSettings.show_fps
	if not GameSettings.show_fps:
		return
	_fps_timer -= delta
	if _fps_timer <= 0.0:
		_fps_timer = 0.5
		_fps_label.text = "%d FPS  %.1f ms" % [Engine.get_frames_per_second(), 1000.0 / maxf(Engine.get_frames_per_second(), 1.0)]
	_fps_label.position.x = (get_viewport().get_visible_rect().size.x - _fps_label.size.x) / 2.0
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _toggle_fullscreen() -> void:
	GameSettings.toggle_fullscreen(get_window())
	(options_win as SettingsWindow).sync_from_settings()


func _update_badges() -> void:
	var counts := {"stat": player.stat_points, "skill": player.skill_points}
	for k: String in _badges:
		var l: Label = _badges[k]
		l.visible = counts[k] > 0
		l.text = str(mini(counts[k], 99))


## Cheap per-frame refresh of the hotbar: only cooldowns, quantities and SP need to follow.
func _refresh_hotbar_state() -> void:
	_refresh_hotbar()


## The target frame: the monster the player is fighting.
func _update_target() -> void:
	var m := player.target as Monster
	_target_panel.visible = m != null and is_instance_valid(m) and not m.dead
	if not _target_panel.visible:
		return
	if m.id != _target_id:
		_target_id = m.id
		var anims := MonsterSprites.anims(m.id) if MonsterSprites.has_monster(m.id) else {}
		if anims.has("idle"):
			var a: Dictionary = anims.idle
			var t := AtlasTexture.new()
			t.atlas = a.texture
			t.region = Rect2(Vector2.ZERO, a.cell)
			_target_icon.texture = t
		else:
			_target_icon.texture = null
	_target_name.text = m.display_name + ("  [Bos]" if m.boss else "")
	_target_info.text = "Lv %d · %s" % [m.level, ElementDB.name_of(m.def_element)]
	_target_bar.set_values(m.hp, m.max_hp, "%d%%" % roundi(100.0 * m.hp / maxi(m.max_hp, 1)))


## Enter opens the chat line; Enter again says it.
func focus_chat() -> void:
	_chat_input.grab_focus()


## The line lights up while typing so it is obvious Enter worked.
func _chat_focus(on: bool) -> void:
	var sb := _chat_strip.get_theme_stylebox("panel") as StyleBoxFlat
	sb.bg_color = Color(0.2, 0.14, 0.1, 0.85) if on else Color(0.06, 0.04, 0.05, 0.55)
	sb.border_color = UiDB.color("gold")
	sb.set_border_width_all(1 if on else 0)
	_chat_input.placeholder_text = "Ketik pesan, Enter kirim, Esc batal" if on else "Tekan Enter untuk ngobrol"


func _chat_submit(text: String) -> void:
	_chat_input.release_focus()
	_chat_input.clear()
	if text.strip_edges() != "":
		add_message("Kamu: " + text.strip_edges())


func _refresh_all() -> void:
	inventory_win.mark_dirty()
	equipment_win.mark_dirty()
	status_win.mark_dirty()
	skill_win.mark_dirty()


## One icon per buff, debuff, status ailment and Chi Pearl, with its seconds left under it.
func _update_buffs() -> void:
	var entries: Array[Dictionary] = []
	if player.pearls > 0:
		entries.append({"icon": UiDB.skill_icon("mk_pearlcall"), "label": str(player.pearls), "tip": "Chi Pearl: %d" % player.pearls})
	for id in player.buffs:
		var b: Buff = player.buffs[id]
		if b.id in ["hidden", "tp_performing"]:
			continue
		var icon := UiDB.skill_icon(b.id)
		if icon == null:
			icon = UiDB.status_icon(b.id)
		entries.append({
			"icon": icon,
			"label": "" if b.left == INF else "%ds" % ceili(b.left),
			"tip": "%s%s" % [b.name, "" if b.count < 0 else " x%d" % b.count],
			"bad": b.kind == "debuff",
		})
	for st in player.statuses:
		entries.append({
			"icon": UiDB.status_icon(st),
			"label": "%ds" % ceili(player.statuses[st]),
			"tip": Unit.STATUS_TEXT.get(st, st),
			"bad": true,
		})
	var key := JSON.stringify(entries.map(func(e: Dictionary) -> String: return "%s%s" % [e.tip, e.label]))
	if key == _buff_key:
		return
	_buff_key = key
	for c in _buff_row.get_children():
		_buff_row.remove_child(c)
		c.queue_free()
	var x := 0.0
	for e in entries:
		var icon := Control.new()
		icon.position = Vector2(x, 0)
		icon.size = Vector2(28, 40)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.tooltip_text = ""
		_buff_row.add_child(icon)
		var frame := UiKit.nine(icon, "slot_casting" if e.get("bad", false) else "slot", Vector2.ZERO, Vector2(28, 28))
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pic := TextureRect.new()
		pic.texture = e.icon
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.position = Vector2(3, 3)
		pic.size = Vector2(22, 22)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.add_child(pic)
		UiKit.outline(UiKit.label(icon, e.label, 10, "title", Vector2(2, 27)))
		x += 31.0


## Shows the options of Player.ask() as buttons; the answer goes back through Player.answer().
func _show_choice(title: String, options: Array) -> void:
	if title.begins_with("Ganti job") and not skill_win.job_request_open:
		skill_win.log_job_attempt("dropped a stray Ganti job ask")
		player.pending_choice = {}
		return
	for c in _choice_box.get_children():
		_choice_box.remove_child(c)
		c.queue_free()
	UiKit.label(_choice_box, title, 14, "text")
	for i in options.size():
		UiKit.button(_choice_box, str(options[i]), "normal", _pick_choice.bind(i))
	UiKit.button(_choice_box, "Batal", "normal", _pick_choice.bind(-1))
	_choice_win.resize_window(Vector2(280, 60 + 34 * (options.size() + 2)))
	_choice_win.open()


func _pick_choice(i: int) -> void:
	_choice_win.close()
	if i >= 0:
		player.answer(i)
	else:
		player.pending_choice = {}


func choice_window_visible() -> bool:
	return _choice_win.visible


## The stall window: bag items to put up (price and amount), what is up, a close button.
func _update_stall() -> void:
	if player.stall.is_empty():
		if _stall_win.visible:
			_stall_win.visible = false
		_stall_key = ""
		return
	if not _stall_win.visible:
		_stall_win.open()
	var key := JSON.stringify([player.stall.items, player.inventory.items, player.stall.earned])
	if key == _stall_key:
		return
	_stall_key = key
	for c in _stall_box.get_children():
		_stall_box.remove_child(c)
		c.queue_free()
	UiKit.label(_stall_box, "Slot %d/%d  untung %d keping" % [player.stall.items.size(), player.stall.slots, player.stall.earned], 12)
	for it: Dictionary in player.stall.items:
		UiKit.label(_stall_box, "%s x%d @ %d" % [ItemDB.get_item(it.id).name, it.qty, it.price], 12)
	for id in ItemDB.all_ids():
		if player.inventory.count(id) > 0:
			var row := HBoxContainer.new()
			_stall_box.add_child(row)
			UiKit.label(row, "%s x%d" % [ItemDB.get_item(id).name, player.inventory.count(id)], 12).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var price := SpinBox.new()
			price.min_value = 1
			price.max_value = SkillMisc.MAX_PRICE
			price.value = maxi(ItemDB.get_item(id).get("sell", 1) * 2, 1)
			row.add_child(price)
			UiKit.button(row, "Pasang", "normal", _stall_put.bind(id, price))
	UiKit.button(_stall_box, "Tutup lapak", "normal", SkillMisc.close_stall.bind(player))


func _stall_put(id: String, price: SpinBox) -> void:
	var why := SkillMisc.stall_add(player, id, player.inventory.count(id), int(price.value))
	if why != "":
		add_message(why)
	_stall_key = ""


## Open quests in the tracker: title, the item and its count, where it drops, what next.
func _update_quest_tracker() -> void:
	var open := player.active_quests()
	_quest_win.visible = not open.is_empty()
	if open.is_empty():
		return
	var lines: Array[String] = []
	for q in open:
		lines.append(q.title)
		for line in player.quest_progress_lines(q):
			lines.append("  Kumpulkan " + line)
		if player.quest_ready(q):
			lines.append("  Lengkap! Serahkan ke NPC pemberi quest.")
		else:
			lines.append("  " + NpcDB.source_text(q))
	_quest_label.text = "\n".join(lines)
	_quest_win.size.y = _quest_label.get_combined_minimum_size().y + 18.0
	(_quest_win.get_node("Bg") as Control).size = _quest_win.size


# --- building -----------------------------------------------------------------------------

func _build() -> void:
	# Basic info, top left.
	_info_panel = UiKit.panel(_root, Vector2(8, 8), Vector2(244, 130), "-")
	_title_label = _info_panel.get_meta("title")
	_level_label = UiKit.label(_info_panel, "", 11, "title", Vector2(70, 5))
	_level_label.size = Vector2(146, 16)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiKit.label(_info_panel, "HP", 11, "muted", Vector2(10, 32))
	_hp_bar = UiBar.new("bar_fill_hp", Vector2(196, 14))
	_hp_bar.position = Vector2(36, 32)
	_info_panel.add_child(_hp_bar)
	UiKit.label(_info_panel, "SP", 11, "muted", Vector2(10, 50))
	_sp_bar = UiBar.new("bar_fill_sp", Vector2(196, 14))
	_sp_bar.position = Vector2(36, 50)
	_info_panel.add_child(_sp_bar)
	UiKit.label(_info_panel, "Base", 9, "muted", Vector2(10, 69))
	_base_bar = UiBar.new("bar_fill_base_exp", Vector2(196, 11))
	_base_bar.position = Vector2(36, 70)
	_base_bar.text_size = 9
	_info_panel.add_child(_base_bar)
	UiKit.label(_info_panel, "Job", 9, "muted", Vector2(10, 82))
	_job_bar = UiBar.new("bar_fill_job_exp", Vector2(196, 11))
	_job_bar.position = Vector2(36, 83)
	_job_bar.text_size = 9
	_info_panel.add_child(_job_bar)
	var bag := TextureRect.new()
	bag.texture = UiDB.menu_icon("bag")
	bag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bag.position = Vector2(10, 102)
	bag.size = Vector2(16, 16)
	bag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_panel.add_child(bag)
	_weight_label = UiKit.label(_info_panel, "", 11, "text", Vector2(30, 102))
	_keping_label = UiKit.label(_info_panel, "", 12, "gold_dk", Vector2(110, 102))
	_keping_label.size = Vector2(126, 18)
	_keping_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	# Menu bar under it.
	_menu = Control.new()
	_menu.position = Vector2(8, 142)
	_menu.size = Vector2(244, 28)
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_menu)
	UiKit.nine(_menu, "inset", Vector2.ZERO, Vector2(244, 28))
	var entries := [
		["muscle", "Status (Alt+A)", toggle_status],
		["bag", "Tas (Alt+E)", toggle_inventory],
		["armor", "Perlengkapan (Alt+Q)", toggle_equipment],
		["book", "Skill (Alt+S)", toggle_skills],
		["scroll", "Quest (Alt+U)", toggle_quest],
		["heart", "Party (Alt+Z)", show_party],
		["footprints", "Peta (Ctrl+`)", toggle_minimap],
		["gear", "Opsi (Esc)", show_options],
	]
	for i in entries.size():
		var b := TextureButton.new()
		b.texture_normal = UiDB.menu_icon(entries[i][0])
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_SCALE
		b.custom_minimum_size = Vector2(22, 22)
		b.size = Vector2(22, 22)
		b.position = Vector2(8 + i * 29, 3)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = entries[i][1]
		b.pressed.connect(entries[i][2])
		b.name = "Menu" + str(entries[i][1]).get_slice(" ", 0)
		_menu.add_child(b)
		if i == 0 or i == 3:
			var badge := Label.new()
			badge.name = "Badge"
			badge.size = Vector2(16, 14)
			badge.position = b.position + Vector2(10, -6)
			badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.add_theme_font_size_override("font_size", 10)
			badge.add_theme_color_override("font_color", Color.WHITE)
			var bs := StyleBoxFlat.new()
			bs.bg_color = Color.html("#d4452f")
			bs.set_corner_radius_all(7)
			bs.border_color = Color.WHITE
			bs.set_border_width_all(1)
			bs.content_margin_top = -2
			bs.content_margin_bottom = -2
			badge.add_theme_stylebox_override("normal", bs)
			badge.visible = false
			_menu.add_child(badge)
			_badges["stat" if i == 0 else "skill"] = badge

	# Minimap, top right.
	_minimap_panel = UiKit.panel(_root, Vector2.ZERO, Vector2(176, 212), "Peta")
	var well := UiKit.nine(_minimap_panel, "inset", Vector2(5, 31), Vector2(166, 166))
	var grip := Control.new()
	grip.name = "MapGrip"
	grip.position = Vector2(0, 0)
	grip.size = Vector2(176, 27)
	grip.mouse_filter = Control.MOUSE_FILTER_STOP
	grip.mouse_default_cursor_shape = Control.CURSOR_MOVE
	grip.gui_input.connect(_map_header_input)
	_minimap_panel.add_child(grip)
	_minimap = Minimap.new(map, 160.0)
	_minimap.position = Vector2(3, 3)
	well.add_child(_minimap)
	_coord_label = UiKit.label(_minimap_panel, "", 10, "muted", Vector2(10, 196))
	UiKit.tiny_button(_minimap_panel, "btn_plus", Vector2(137, 195), _minimap.zoom_in).name = "MapZoomIn"
	UiKit.tiny_button(_minimap_panel, "btn_minus", Vector2(155, 195), _minimap.zoom_out).name = "MapZoomOut"

	_buff_row = Control.new()
	_buff_row.size = Vector2(176, 40)
	_buff_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_buff_row)

	# Quest tracker.
	_quest_win = Control.new()
	_quest_win.size = Vector2(200, 74)
	_quest_win.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_win.visible = false
	_root.add_child(_quest_win)
	UiKit.nine(_quest_win, "chat_bg", Vector2.ZERO, Vector2(200, 400)).name = "Bg"
	_quest_label = UiKit.label(_quest_win, "", 11, "title", Vector2(10, 8))
	_quest_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_label.custom_minimum_size = Vector2(180, 0)
	_quest_label.size = Vector2(180, 0)

	# Chat box, bottom left.
	_chat_panel = Control.new()
	_chat_panel.size = Vector2(372, 178)
	_chat_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_chat_panel)
	UiKit.nine(_chat_panel, "chat_bg", Vector2.ZERO, Vector2(372, 178))
	var tab_x := 14.0
	for t in ["Umum", "Party", "Guild", "Bisik", "Sistem"]:
		var pill := Panel.new()
		var ps := StyleBoxFlat.new()
		ps.bg_color = UiDB.color("panel") if t == "Umum" else Color(0.12, 0.07, 0.07, 0.75)
		ps.set_corner_radius_all(6)
		pill.add_theme_stylebox_override("panel", ps)
		var pw: float = 17.0 + t.length() * 6.4
		pill.position = Vector2(tab_x, 9)
		pill.size = Vector2(pw, 18)
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_chat_panel.add_child(pill)
		var pl := UiKit.label(pill, t, 11, "text" if t == "Umum" else "tip_text")
		pl.size = pill.size
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tab_x += pw + 6.0
	_chat_log = RichTextLabel.new()
	_chat_log.position = Vector2(18, 34)
	_chat_log.size = Vector2(332, 112)
	_chat_log.add_theme_constant_override("line_separation", 2)
	_chat_log.scroll_following = true
	_chat_log.bbcode_enabled = false
	_chat_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_log.add_theme_font_size_override("normal_font_size", 12)
	_chat_log.get_v_scroll_bar().modulate.a = 0.0
	_chat_log.add_theme_constant_override("outline_size", 3)
	_chat_log.add_theme_color_override("font_outline_color", Color.html("#1e1216"))
	_chat_panel.add_child(_chat_log)
	var strip := Panel.new()
	_chat_strip = strip
	var sts := StyleBoxFlat.new()
	sts.bg_color = Color(0, 0, 0, 0.3)
	sts.set_corner_radius_all(6)
	strip.add_theme_stylebox_override("panel", sts)
	strip.position = Vector2(8, 150)
	strip.size = Vector2(356, 22)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_panel.add_child(strip)
	var scope := Panel.new()
	var ss := StyleBoxFlat.new()
	ss.bg_color = UiDB.color("panel")
	ss.set_corner_radius_all(6)
	scope.add_theme_stylebox_override("panel", ss)
	scope.position = Vector2(12, 152)
	scope.size = Vector2(56, 18)
	scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_panel.add_child(scope)
	var scope_l := UiKit.label(scope, "Umum ▾", 11, "text")
	scope_l.size = scope.size
	scope_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scope_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_chat_input = LineEdit.new()
	_chat_input.position = Vector2(76, 147)
	_chat_input.size = Vector2(282, 22)
	_chat_input.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_chat_input.caret_blink = true
	_chat_input.set("vertical_alignment", VERTICAL_ALIGNMENT_CENTER)
	_chat_input.placeholder_text = "Tekan Enter untuk ngobrol"
	_chat_input.flat = true
	_chat_input.add_theme_font_size_override("font_size", 12)
	_chat_input.add_theme_color_override("font_color", UiDB.color("title"))
	_chat_input.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.45))
	_chat_input.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_chat_input.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_chat_input.text_submitted.connect(_chat_submit)
	_chat_input.gui_input.connect(func(ev: InputEvent) -> void:
		if ev.is_action_pressed("ui_cancel"):
			_chat_input.clear()
			_chat_input.release_focus()
			_chat_input.accept_event())
	_chat_input.focus_entered.connect(_chat_focus.bind(true))
	_chat_input.focus_exited.connect(_chat_focus.bind(false))
	_chat_input.add_theme_constant_override("caret_width", 2)
	_chat_input.add_theme_color_override("caret_color", Color.WHITE)
	_chat_panel.add_child(_chat_input)

	# Hotbar, bottom center.
	_hotbar_panel = UiKit.panel(_root, Vector2.ZERO, Vector2(452, 62), "")
	UiKit.nine(_hotbar_panel, "inset", Vector2(8, 9), Vector2(26, 44))
	var up := Chevron.new(true, func() -> void: select_hotbar_set(set_index - 1))
	up.position = Vector2(8, 9)
	up.name = "SetPrev"
	_hotbar_panel.add_child(up)
	_set_label = UiKit.label(_hotbar_panel, "1", 12, "text", Vector2(17, 23))
	_set_label.size = Vector2(8, 16)
	var down := Chevron.new(false, func() -> void: select_hotbar_set(set_index + 1))
	down.position = Vector2(8, 37)
	down.name = "SetNext"
	_hotbar_panel.add_child(down)
	for i in SLOTS:
		var s := UiSlot.new()
		s.position = Vector2(42 + i * 45, 11)
		s.name = "HotbarSlot%d" % i
		s.drag_data = _hotbar_drag
		s.can_drop_cb = _hotbar_can_drop
		s.drop_cb = _hotbar_dropped
		s.pressed.connect(_hotbar_pressed.bind(i))
		s.hovered.connect(func(_x: UiSlot) -> void: _hotbar_tip(i))
		s.unhovered.connect(func(x: UiSlot) -> void: hide_tip(x))
		_hotbar_panel.add_child(s)
		_hotbar_slots.append(s)

	_target_panel = UiKit.panel(_root, Vector2.ZERO, Vector2(280, 50), "")
	_target_panel.visible = false
	_target_icon = TextureRect.new()
	_target_icon.position = Vector2(8, 5)
	_target_icon.size = Vector2(40, 40)
	_target_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_target_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_target_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.nine(_target_panel, "slot", Vector2(8, 5), Vector2(40, 40))
	_target_panel.add_child(_target_icon)
	_target_name = UiKit.label(_target_panel, "", 14, "header", Vector2(56, 4))
	_target_info = UiKit.label(_target_panel, "", 11, "muted", Vector2(150, 7))
	_target_info.size = Vector2(122, 16)
	_target_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_target_bar = UiBar.new("bar_fill_hp", Vector2(212, 14))
	_target_bar.position = Vector2(56, 28)
	_target_panel.add_child(_target_bar)

	_cast_bar = UiBar.new("bar_fill_cast", Vector2(200, 12))
	_cast_bar.visible = false
	_root.add_child(_cast_bar)

	_hint_label = UiKit.outline(UiKit.label(_root, "", 13, "gold"))
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.size = Vector2(440, 20)

	# Windows. They sit above the HUD and below the dialog.
	status_win = StatusWindow.new(self)
	inventory_win = InventoryWindow.new(self)
	equipment_win = EquipmentWindow.new(self)
	skill_win = SkillWindow.new(self)
	for w: UiWindow in [status_win, equipment_win, inventory_win, skill_win]:
		_root.add_child(w)
		w.build()
	status_win.position = Vector2(24, 181)
	equipment_win.position = Vector2(301, 181)
	inventory_win.position = Vector2(665, 237)
	skill_win.position = Vector2(233, 152)

	party_win = UiWindow.new("Party", Vector2(226, 170))
	party_win.position = Vector2(24, 181)
	_root.add_child(party_win)
	party_win.visible = false
	_party_box = VBoxContainer.new()
	_party_box.size = party_win.content.size - Vector2(0, 34)
	party_win.content.add_child(_party_box)
	_party_hint = UiKit.label(party_win.content, "Belum ada rekan.", 10, "muted", Vector2(0, 100))
	options_win = SettingsWindow.new(self)
	_root.add_child(options_win)
	quest_win = QuestWindow.new(self)
	_root.add_child(quest_win)

	_choice_win = UiWindow.new("Pilih", Vector2(280, 120))
	_choice_win.position = Vector2(500, 200)
	_root.add_child(_choice_win)
	_choice_box = VBoxContainer.new()
	_choice_box.size = _choice_win.content.size
	_choice_win.content.add_child(_choice_box)

	_stall_win = UiWindow.new("Lapak", Vector2(360, 340))
	_stall_win.position = Vector2(420, 120)
	_root.add_child(_stall_win)
	var stall_scroll := ScrollContainer.new()
	stall_scroll.size = _stall_win.content.size
	stall_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_stall_win.content.add_child(stall_scroll)
	_stall_box = VBoxContainer.new()
	_stall_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stall_scroll.add_child(_stall_box)

	_death_layer = _build_death_screen()


func _build_death_screen() -> Control:
	layer = 2
	# The map dims (desaturated, darker, vignette) on a canvas layer below the HUD, so the panels stay bright.
	_dim_layer = CanvasLayer.new()
	_dim_layer.layer = 1
	_dim_layer.visible = false
	add_child(_dim_layer)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(g), 0.25) * 0.55;
	vec2 d = SCREEN_UV - 0.5;
	c *= 1.0 - dot(d, d) * 0.9;
	COLOR = vec4(c, 1.0);
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	dim.material = mat
	_dim_layer.add_child(dim)
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.visible = false
	var box := UiKit.panel(holder, Vector2.ZERO, Vector2(420, 220), "")
	box.name = "DeathBox"
	var sun := Sun.new()
	sun.position = Vector2(210, 4)
	box.add_child(sun)
	var title := UiKit.label(box, "Kamu tumbang", 30, "header", Vector2(0, 34))
	title.size = Vector2(420, 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sub := UiKit.label(box, "Darahmu habis di medan pertempuran.", 13, "text", Vector2(0, 80))
	sub.size = Vector2(420, 20)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var info := Panel.new()
	var istyle := StyleBoxFlat.new()
	istyle.bg_color = Color.html("#e3f0d6")
	istyle.border_color = Color.html("#a9cf97")
	istyle.set_border_width_all(1)
	istyle.set_corner_radius_all(6)
	info.add_theme_stylebox_override("panel", istyle)
	info.position = Vector2(22, 106)
	info.size = Vector2(376, 30)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(info)
	_death_info = UiKit.label(info, "", 12, "good", Vector2(0, 5))
	_death_info.size = Vector2(376, 20)
	_death_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var wait_l := UiKit.label(box, "Belum ada rekan di dekatmu.", 11, "muted", Vector2(0, 142))
	wait_l.size = Vector2(420, 16)
	wait_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var revive := UiKit.button(box, "Kembali ke titik simpan", "primary", func() -> void: player.revive())
	revive.name = "ReviveButton"
	revive.position = Vector2(22, 166)
	revive.size = Vector2(210, 34)
	var wait := UiKit.button(box, "Tunggu bantuan", "normal", func() -> void: add_message("Tidak ada rekan yang bisa menolong. Pilih kembali ke titik simpan."))
	wait.name = "WaitButton"
	wait.position = Vector2(244, 166)
	wait.size = Vector2(154, 34)
	_root.add_child(holder)
	return holder


## Death screen button, for the tests: the same as clicking "Kembali ke titik simpan".
func revive_button() -> Button:
	return _death_layer.find_child("ReviveButton", true, false) as Button


func death_screen_visible() -> bool:
	return _death_layer.visible


## The minimap sits where the player dragged it (kept on screen), else in the top right corner.
func place_minimap() -> void:
	var vp := _root.size
	if vp == Vector2.ZERO:
		vp = get_viewport().get_visible_rect().size
	var at := Vector2(vp.x - 176 - 8, 8)
	if GameSettings.panel_positions.has("Peta"):
		at = GameSettings.panel_positions["Peta"]
	_minimap_panel.position = Vector2(clampf(at.x, 8.0 - 120.0, vp.x - 56.0), clampf(at.y, 0.0, vp.y - 40.0))


## True when the point (viewport coordinates) lies on a visible window or HUD panel: a click there is the
## UI's, never the world's (no walking, talking or picking up through a panel).
func over_ui(pos: Vector2) -> bool:
	for w in get_tree().get_nodes_in_group("ui_windows"):
		if (w as Control).is_visible_in_tree() and (w as Control).get_global_rect().has_point(pos):
			return true
	for c: Control in [_minimap_panel, _chat_panel, _hotbar_panel, _quest_win, _choice_win]:
		if c != null and c.is_visible_in_tree() and c.get_global_rect().has_point(pos):
			return true
	return false


func reset_minimap() -> void:
	GameSettings.panel_positions.erase("Peta")
	place_minimap()


var _mvp_flash := 0.0
var _map_drag := false
var _map_drag_from := Vector2.ZERO


func _map_header_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			_map_drag = true
			_map_drag_from = _minimap_panel.get_global_mouse_position() - _minimap_panel.global_position
		elif _map_drag:
			_map_drag = false
			GameSettings.panel_positions["Peta"] = _minimap_panel.position
			GameSettings.save_file()
	elif event is InputEventMouseMotion and _map_drag:
		var vp := _root.size
		var to := _minimap_panel.get_global_mouse_position() - _map_drag_from
		_minimap_panel.global_position = Vector2(clampf(to.x, 8.0 - 120.0, vp.x - 56.0), clampf(to.y, 0.0, vp.y - 40.0))


func _layout() -> void:
	var vp := _root.size
	if vp == Vector2.ZERO:
		vp = get_viewport().get_visible_rect().size
	place_minimap()
	_buff_row.position = Vector2(vp.x - 176 - 8, 228)
	_quest_win.position = Vector2(vp.x - 200 - 8, 284)
	_chat_panel.position = Vector2(8, vp.y - 178 - 8)
	_hotbar_panel.position = Vector2((vp.x - 452) / 2.0, vp.y - 62 - 8)
	_cast_bar.position = Vector2((vp.x - 200) / 2.0, vp.y - 62 - 30)
	_hint_label.position = Vector2((vp.x - 440) / 2.0, 72)
	_target_panel.position = Vector2((vp.x - 280) / 2.0, 8)
	var box := _death_layer.find_child("DeathBox", false, false) as Control
	box.position = (vp - box.size) / 2.0


# --- hotbar slot input ----------------------------------------------------------------------------

func _hotbar_pressed(button: int, _double: bool, i: int) -> void:
	if button == MOUSE_BUTTON_LEFT:
		hotbar_use(i)
	elif button == MOUSE_BUTTON_RIGHT:
		hotbar_clear(i)


func _hotbar_drag(slot: UiSlot) -> Variant:
	var i := _hotbar_slots.find(slot)
	if i < 0 or hotbar[i].is_empty():
		return null
	hide_tip()
	return {"kind": "hotbar", "from": i}


func _hotbar_can_drop(_slot: UiSlot, data: Variant) -> bool:
	return data is Dictionary and str(data.get("kind", "")) in ["skill", "item", "hotbar"]


func _hotbar_dropped(slot: UiSlot, data: Variant) -> void:
	hotbar_drop(_hotbar_slots.find(slot), data)


## The up / down arrow of the hotbar set selector.
class Chevron extends Control:
	var up := true
	var on_press: Callable

	func _init(is_up: bool, cb: Callable) -> void:
		up = is_up
		on_press = cb
		size = Vector2(26, 16)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			on_press.call()

	func _draw() -> void:
		var c := UiDB.color("line")
		var y0 := 10.0 if up else 4.0
		var y1 := 5.0 if up else 11.0
		draw_polyline(PackedVector2Array([Vector2(7, y0), Vector2(13, y1), Vector2(19, y0)]), c, 2.0, true)


## The sun emblem on top of the death panel.
class Sun extends Control:
	func _draw() -> void:
		var pts := PackedVector2Array()
		for i in 32:
			var r := 28.0 if i % 2 == 0 else 20.0
			var a := TAU * i / 32.0 - PI / 2.0
			pts.append(Vector2(cos(a), sin(a)) * r + Vector2(0, 0))
		draw_colored_polygon(pts, Color.html("#f2c14e"))
		draw_polyline(pts + PackedVector2Array([pts[0]]), UiDB.color("line"), 2.0)
		draw_circle(Vector2.ZERO, 14.0, Color.html("#fff4dc"))
		draw_arc(Vector2.ZERO, 14.0, 0, TAU, 24, UiDB.color("line"), 2.0)
