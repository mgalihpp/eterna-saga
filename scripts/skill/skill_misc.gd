class_name SkillMisc
## The smaller handlers: warp, vending, appraise, cosmetic, random_cast, loot_pickup, crafting and
## steal (SkillSteal). Choices go through Player.ask() so the HUD (or a test) can answer.
## Crafting uses a small recipe table here; there is no forging system, so the forge passives
## (Edgecraft, Heavycraft) only list in the limitations ledger.

const MAX_PRICE := 10_000_000
const WHITTLE := {"wood_branch": 10, "hardwood": 30, "ironwood": 50}
const SMELT_ORE := 2
const BREW_IN := {"jelloo_gel": 2}
const BREW_OUT := "red_potion"
const REPAINT_LEVELS := 10
const WILD_PAGE_CHANCE := 4.0
const LEAP_RADIUS := 12
const GATE_RADIUS := 1
const STRIDE_LINE_ONLY := true
## Skills a random cast may pick: the damage and heal handlers that are not quest skills.
const RANDOM_HANDLERS: Array[String] = ["physical_hit", "multi_hit", "magic_hit", "heal"]


static func problem(c: SkillCaster, sd: Dictionary, lv: int) -> String:
	var p := c.player
	match sd.id:
		"as_shadowless_stride":
			if p.has_buff("as_palm_snare_lock"):
				return "terkunci Palm Snare"
		"pd_roadside_stall":
			if not p.stall.is_empty():
				return "lapak sudah buka"
		"pd_jewelers_squint":
			if unidentified(p).is_empty():
				return "tidak ada barang yang perlu ditaksir"
		"st_fletchers_whittle":
			if whittle_options(p).is_empty():
				return "butuh kayu (ranting, kayu keras atau kayu besi)"
		"fw_ore_smelting":
			if p.inventory.count("iron_ore") < SMELT_ORE:
				return "butuh %d bijih besi" % SMELT_ORE
		"ap_alembic_brewing":
			for id: String in BREW_IN:
				if p.inventory.count(id) < int(BREW_IN[id]):
					return "butuh %d %s" % [int(BREW_IN[id]), ItemDB.get_item(id).name]
		"fw_magpie_sweep":
			if loot_near(p).is_empty():
				return "tidak ada barang di sekitar"
		"vo_sanctum_gate":
			pass
	if sd.handler == "crafting" and sd.type == "passive":
		return "pasif"
	return ""


static func target_problem(c: SkillCaster, sd: Dictionary, skill: Dictionary, target: Unit, cell: Vector2i) -> String:
	var p := c.player
	match sd.id:
		"fw_field_mending":
			if target is Player and not (target as Player).weapon_broken:
				return "senjata tidak rusak"
		"pw_lightfinger_lift", "ol_purse_shake":
			if target is Monster and (target as Monster).boss:
				return "tidak bisa dicuri dari bos"
		"as_shadowless_stride":
			return _stride_problem(p, cell, skill.range)
		"vo_sanctum_gate":
			if not p.map.is_walkable(cell):
				return "tidak bisa dipasang di sini"
	return ""


static func cast(c: SkillCaster, sd: Dictionary, skill: Dictionary, target: Unit, cell: Vector2i) -> void:
	var p := c.player
	var lv: int = skill.level
	match sd.handler:
		"steal":
			SkillSteal.cast(c, sd, skill, target)
		"warp":
			_warp(c, sd, lv, cell)
		"vending":
			open_stall(p, int(SkillDB.level_value(sd.id, "count", lv)))
		"appraise":
			_appraise(p, sd)
		"cosmetic":
			_repaint(p)
		"random_cast":
			_random_cast(c, sd, lv, target)
		"loot_pickup":
			_sweep(p, sd)
		"crafting":
			_craft(c, sd, lv, target)


# --- warp -------------------------------------------------------------------------

static func _warp(c: SkillCaster, sd: Dictionary, lv: int, cell: Vector2i) -> void:
	var p := c.player
	SkillFxPlayer.play(p.map, sd, ["release", "summon"], p, [p], p.cell)
	match sd.id:
		"vo_pilgrims_leap":
			if lv >= 2:
				p.ask("Pilgrim's Leap: ke mana?", ["Acak", "Titik simpan"], func(i: int) -> void:
					if i == 1:
						p.teleport_to(p.save_point)
					else:
						p.teleport_to(random_cell(p, LEAP_RADIUS)))
			else:
				p.teleport_to(random_cell(p, LEAP_RADIUS))
		"vo_sanctum_gate":
			_gate(c, sd, lv, cell)
		"pw_recoil_hop":
			_hop(p, int(SkillDB.level_value(sd.id, "value", lv)))
		"as_shadowless_stride":
			p.teleport_to(cell)


static func random_cell(p: Player, radius: int) -> Vector2i:
	for _i in 200:
		var at := p.cell + Vector2i(randi_range(-radius, radius), randi_range(-radius, radius))
		if at != p.cell and p.map.is_walkable(at) and at.x >= 0 and at.y >= 0 and at.x < MovementMap.MAP_SIZE.x and at.y < MovementMap.MAP_SIZE.y and not _occupied(p, at):
			return at
	return p.cell


static func _occupied(p: Player, at: Vector2i) -> bool:
	for u in p.map.units.get_children():
		if u is Unit and not (u as Unit).dead and (u as Unit).cell == at and u != p:
			return true
	return false


## A portal on the ground; stepping on it asks where to go. The gate remembers the cell it was
## opened from (up to count - 1 of them) and always offers the save point.
static func _gate(c: SkillCaster, sd: Dictionary, lv: int, cell: Vector2i) -> void:
	var p := c.player
	var count := int(SkillDB.level_value(sd.id, "count", lv))
	if count > 1:
		p.warp_memos.append(p.cell)
		while p.warp_memos.size() > count - 1:
			p.warp_memos.pop_front()
	var e := GroundEffect.new()
	e.setup(p, sd, lv, "portal", [cell], SkillDB.level_value(sd.id, "dur_ms", lv) / 1000.0)
	e.count = int(SkillDB.level_value(sd.id, "value", lv))
	e.data["cell"] = cell
	e.data["memos"] = p.warp_memos.duplicate()
	e.data["asked"] = false
	p.map.units.add_child(e)
	e.position = p.map.cell_to_world(cell)
	e.fx = SkillFxPlayer.play(p.map, sd, ["summon"], p, [], cell, SkillDB.level_value(sd.id, "dur_ms", lv) / 1000.0)


## Called every frame for a portal: the player standing on it picks a destination.
static func tick_portal(e: GroundEffect) -> void:
	var p := e.owner_unit
	var on_it: bool = p.cell == e.data.cell and not p._moving
	if not on_it:
		e.data.asked = false
		return
	if e.data.asked or not p.pending_choice.is_empty():
		return
	e.data.asked = true
	var names: Array = ["Titik simpan"]
	var cells: Array[Vector2i] = [p.save_point]
	for m: Vector2i in e.data.memos:
		names.append("Ingatan %d,%d" % [m.x, m.y])
		cells.append(m)
	p.ask("Sanctum Gate: ke mana?", names, func(i: int) -> void:
		if is_instance_valid(e) and not e.is_queued_for_deletion():
			p.teleport_to(cells[i])
			e.count -= 1)


static func _hop(p: Player, tiles: int) -> void:
	var back := -SkillCaster.grid_dir(p)
	var dest := p.cell
	for i in range(1, tiles + 1):
		var next := p.cell + back * i
		if not p.map.is_walkable(next) or _occupied(p, next):
			break
		dest = next
	if dest == p.cell:
		p.message.emit("Tidak ada ruang untuk mundur")
		return
	p.slide_to(dest, 160.0)


static func _stride_problem(p: Player, cell: Vector2i, reach: int) -> String:
	var d := cell - p.cell
	if d == Vector2i.ZERO:
		return "pilih petak tujuan"
	if d.x != 0 and d.y != 0 and absi(d.x) != absi(d.y):
		return "harus lurus (4 arah atau diagonal)"
	if maxi(absi(d.x), absi(d.y)) > reach:
		return "terlalu jauh"
	var step := Vector2i(signi(d.x), signi(d.y))
	var at := p.cell
	while at != cell:
		at += step
		if not p.map.is_walkable(at) or _occupied(p, at):
			return "jalur terhalang"
	return ""


# --- vending ------------------------------------------------------------------------

## Opens the stall: the player sits down (cannot move, attack or cast) until it closes.
static func open_stall(p: Player, slots: int) -> void:
	p.path.clear()
	p.target = null
	p.stall = {"slots": slots, "items": [], "earned": 0}
	p.message.emit("Lapak dibuka (%d slot). Pasang barang di jendela Lapak" % slots)
	p.stats_changed.emit()


## Puts `qty` of a bag item up for `price` zeny. Returns "" or why not.
static func stall_add(p: Player, id: String, qty: int, price: int) -> String:
	if p.stall.is_empty():
		return "lapak belum dibuka"
	if price < 1 or price > MAX_PRICE:
		return "harga harus 1 sampai %d" % MAX_PRICE
	if qty < 1 or p.inventory.count(id) < qty:
		return "jumlah tidak cukup"
	for it: Dictionary in p.stall.items:
		if it.id == id:
			return "barang itu sudah dipasang"
	if p.stall.items.size() >= p.stall.slots:
		return "slot penuh"
	p.inventory.remove(id, qty)
	p.stall.items.append({"id": id, "qty": qty, "price": price})
	return ""


## A buyer takes `qty` of slot `index`; the keping goes to the seller. A simulated buyer stands in
## for other players (the game has no multiplayer). Returns the keping earned, -1 when refused.
static func stall_sell(p: Player, index: int, qty: int) -> int:
	if p.stall.is_empty() or index < 0 or index >= p.stall.items.size():
		return -1
	var it: Dictionary = p.stall.items[index]
	qty = mini(qty, int(it.qty))
	if qty < 1:
		return -1
	var gain: int = qty * int(it.price)
	it.qty -= qty
	p.keping = mini(p.keping + gain, Player.MAX_KEPING)
	p.stall.earned += gain
	if it.qty <= 0:
		p.stall.items.remove_at(index)
	p.stats_changed.emit()
	return gain


static func close_stall(p: Player) -> void:
	if p.stall.is_empty():
		return
	for it: Dictionary in p.stall.items:
		p.inventory.add(it.id, it.qty)
	p.message.emit("Lapak ditutup, untung %d keping" % int(p.stall.earned))
	p.stall = {}
	p.stats_changed.emit()


# --- appraise / cosmetic ------------------------------------------------------------

static func unidentified(p: Player) -> Array[String]:
	var out: Array[String] = []
	for id in ItemDB.all_ids():
		if ItemDB.is_unidentified(id) and p.inventory.count(id) > 0:
			out.append(id)
	return out


static func _appraise(p: Player, sd: Dictionary) -> void:
	var options := unidentified(p)
	var names: Array = options.map(func(i: String) -> String: return ItemDB.get_item(i).name)
	p.ask("Taksir barang apa?", names, func(i: int) -> void: appraise_item(p, options[i]))
	SkillFxPlayer.play(p.map, sd, ["release", "buff", "hit"], p, [p], p.cell)


## Turns one unidentified item into one of its possible results (weights from items.json).
static func appraise_item(p: Player, id: String) -> String:
	var table: Array = ItemDB.get_item(id).get("appraise", [])
	if table.is_empty() or not p.inventory.remove(id, 1):
		return ""
	var total := 0
	for r: Dictionary in table:
		total += int(r.chance)
	var roll := randi() % maxi(total, 1)
	var result := ""
	for r: Dictionary in table:
		roll -= int(r.chance)
		if roll < 0:
			result = r.item
			break
	if not p.inventory.add(result, 1):
		p.map.drop_item(result, p.cell, 1)
	p.message.emit("Hasil taksiran: %s" % ItemDB.get_item(result).name)
	return result


static func _repaint(p: Player) -> void:
	var models := maxi(p.level / REPAINT_LEVELS, 1)
	var names: Array = []
	for i in models + 1:
		names.append("Model %d" % (i + 1))
	p.ask("Cat ulang gerobak: pilih model", names, func(i: int) -> void:
		p.cart_model = i
		p.message.emit("Gerobak sekarang %s" % names[i]))


# --- random cast ---------------------------------------------------------------------

static func _random_cast(c: SkillCaster, sd: Dictionary, lv: int, target: Unit) -> void:
	var p := c.player
	if target == null or target.dead:
		return
	var cap := int(SkillDB.level_value(sd.id, "value", lv)) * 2
	if randf() * 100.0 < WILD_PAGE_CHANCE:
		_wild_page(p, target)
		return
	var pool: Array[String] = []
	for id in SkillDB.all_ids():
		var s: Dictionary = SkillDB.get_skill(id)
		if s.type == "active" and not s.quest and s.handler in RANDOM_HANDLERS and s.target in ["enemy", "ground"] and s.id != sd.id:
			pool.append(id)
	var pick: String = pool[randi() % pool.size()]
	var plv := mini(randi_range(1, cap), SkillDB.get_skill(pick).max_level)
	p.message.emit("Halaman acak: %s Lv%d" % [SkillDB.get_skill(pick).name, plv])
	c.cast_free(pick, plv, target)


## The rare pages: restore every SP, turn a monster into a Bulbit, or call a Fluffle.
static func _wild_page(p: Player, target: Unit) -> void:
	match randi() % 3:
		0:
			p.sp = p.max_sp
			p.message.emit("Halaman langka: SP pulih penuh")
		1:
			var m := target as Monster
			if m != null and not m.boss:
				var at := m.cell
				m.queue_free()
				m.dead = true
				p.map.spawn_monster("bulbit", at)
				p.message.emit("Halaman langka: monster berubah jadi Bulbit")
			else:
				p.message.emit("Halaman langka tidak mempan ke bos")
		2:
			p.map.spawn_monster("fluffle", random_cell(p, 3))
			p.message.emit("Halaman langka: Fluffle muncul")


# --- loot ------------------------------------------------------------------------------

static func loot_near(p: Player) -> Array[GroundItem]:
	var out: Array[GroundItem] = []
	for u in p.map.units.get_children():
		var it := u as GroundItem
		if it != null and not it.is_queued_for_deletion() and maxi(absi(it.cell.x - p.cell.x), absi(it.cell.y - p.cell.y)) <= 2:
			out.append(it)
	return out


static func _sweep(p: Player, sd: Dictionary) -> void:
	var n := 0
	for it in loot_near(p):
		p.take_now(it)
		n += 1
	SkillFxPlayer.play(p.map, sd, ["release", "hit"], p, [p], p.cell)
	p.message.emit("Menyapu %d barang" % n)


# --- crafting ---------------------------------------------------------------------------

static func whittle_options(p: Player) -> Array[String]:
	var out: Array[String] = []
	for id: String in WHITTLE:
		if p.inventory.count(id) > 0:
			out.append(id)
	return out


static func _craft(c: SkillCaster, sd: Dictionary, lv: int, target: Unit) -> void:
	var p := c.player
	match sd.id:
		"st_fletchers_whittle":
			var options := whittle_options(p)
			p.ask("Raut kayu apa?", options.map(func(i: String) -> String: return ItemDB.get_item(i).name), func(i: int) -> void: whittle(p, options[i]))
		"fw_ore_smelting":
			var ok := randf() * 100.0 < SkillDB.level_value(sd.id, "value", lv)
			p.inventory.remove("iron_ore", SMELT_ORE)
			if ok:
				p.inventory.add("iron_bar", 1)
			p.message.emit("Besi berhasil dilebur" if ok else "Peleburan gagal, bijih hangus")
		"ap_alembic_brewing":
			for id: String in BREW_IN:
				p.inventory.remove(id, int(BREW_IN[id]))
			var made := maxi(int(SkillDB.level_value(sd.id, "value", lv)) / 2, 1)
			p.inventory.add(BREW_OUT, made)
			p.message.emit("Meracik %d %s" % [made, ItemDB.get_item(BREW_OUT).name])
		"fw_field_mending":
			if target is Player:
				(target as Player).repair_weapon()
				p.message.emit("Senjata diperbaiki")
	SkillFxPlayer.play(p.map, sd, ["release", "hit"], p, [target] if target != null else [p], p.cell)


## Whittles one piece of wood into arrows.
static func whittle(p: Player, wood: String) -> int:
	if not WHITTLE.has(wood) or not p.inventory.remove(wood, 1):
		return 0
	var n: int = WHITTLE[wood]
	p.inventory.add("arrow", n)
	p.message.emit("Dapat %d anak panah" % n)
	return n
