class_name SkillZones
## The "ground_zone" and "trap" handlers, run through GroundEffect nodes: damage zones, walls that
## block blows, debuff fields, healing gardens, the Codex Field and Blank Page, Beastmaster traps
## (3 per player, set within 3 tiles, sprung by a monster stepping on the cell), Plague Brand and
## the Troubadour performances. Unit effects go through Buff and Unit.apply_status.

const TRAP_RANGE := 3
const TRAP_LIMIT := 3
const TICK := 1.0
const PERFORM_DRAIN_SEC := 5.0
const DIRGE_SEC := 3.0
const ENSEMBLE_IDS: Array[String] = ["tb_twinflame_overture", "tb_moonhush_duet"]
const PERFORMANCE_IDS: Array[String] = [
	"tb_allegro_anthem", "tb_quillspell_nocturne", "tb_thrumming_dirge", "tb_molasses_waltz",
	"tb_wellspring_reel", "tb_drainsway_rumba", "tb_twinflame_overture", "tb_moonhush_duet",
]
const WALLS: Array[String] = ["ar_glass_sanctum", "vo_veil_of_gales", "or_bastion_bloom"]
const DAMAGE_ZONES: Array[String] = ["ar_blazing_curtain", "el_hoarfrost_tempest", "el_tribunal_of_storms", "el_comet_hail", "or_lattice_of_absolution", "ap_cinderpot_toss"]


static func effects(map: MovementMap) -> Array[GroundEffect]:
	var out: Array[GroundEffect] = []
	for n in map.get_tree().get_nodes_in_group(GroundEffect.GROUP):
		if n is GroundEffect and not (n as GroundEffect).is_queued_for_deletion():
			out.append(n)
	return out


static func problem(c: SkillCaster, sd: Dictionary, lv: int) -> String:
	var p := c.player
	if sd.id in ENSEMBLE_IDS:
		return ensemble_problem(p, sd)
	if sd.id == "tb_echo_refrain":
		if c.last_performance.is_empty():
			return "belum ada pertunjukan sebelumnya"
	if sd.id in ["or_bastion_bloom", "ar_glass_sanctum"]:
		pass
	if sd.id == "lm_codex_field" and p.weapon_buff_element() == ElementDB.NEUTRAL:
		return "senjata netral: pasang Inscription ke diri sendiri dulu"
	if sd.id in PERFORMANCE_IDS and not p.weapon_type in ["instrument", "whip"] and lv > 0:
		return "butuh alat musik atau cambuk"
	return ""


static func target_problem(c: SkillCaster, sd: Dictionary, skill: Dictionary, cell: Vector2i) -> String:
	var p := c.player
	if sd.handler == "trap" and sd.id != "bm_talon_pluck" and skill.target == "ground":
		if maxi(absi(cell.x - p.cell.x), absi(cell.y - p.cell.y)) > TRAP_RANGE:
			return "jebakan cuma bisa dipasang maksimal %d petak dari kamu" % TRAP_RANGE
		if not p.map.is_walkable(cell):
			return "tidak bisa dipasang di sini"
		if sd.id.begins_with("bm_") and _traps_of(p).size() >= TRAP_LIMIT:
			return "sudah %d jebakan aktif (batas)" % TRAP_LIMIT
	if skill.target == "ground" and sd.id != "bm_talon_pluck" and blank_page_at(p.map, cell) and sd.id != "lm_blank_page":
		return "Blank Page menahan skill tanah di sini"
	match sd.id:
		"vo_veil_of_gales":
			for e in effects(p.map):
				if e.mode == "wall" and e.cells.any(func(x: Vector2i) -> bool: return maxi(absi(x.x - cell.x), absi(x.y - cell.y)) <= 1):
					return "tidak menumpuk dengan dinding lain"
		"ap_cinderpot_toss":
			if cell == p.cell or maxi(absi(cell.x - p.cell.x), absi(cell.y - p.cell.y)) <= 1:
				return "tidak bisa dilempar ke samping diri"
			for u in p.map.units.get_children():
				if u is Monster and not (u as Monster).dead and (u as Monster).cell == cell:
					return "tidak bisa dilempar tepat di bawah musuh"
			for e in effects(p.map):
				if e.id == sd.id and e.owner_unit == p and e.cells.has(cell):
					return "zona sendiri tidak bisa ditumpuk"
		"sh_plague_brand":
			pass
	return ""


static func blank_page_at(map: MovementMap, cell: Vector2i) -> bool:
	for e in effects(map):
		if e.id == "lm_blank_page" and e.contains(cell):
			return true
	return false


static func cast(c: SkillCaster, sd: Dictionary, skill: Dictionary, target: Unit, cell: Vector2i) -> void:
	var p := c.player
	var lv: int = skill.level
	if sd.id in PERFORMANCE_IDS:
		start_performance(c, sd, lv)
		return
	if sd.id == "tb_echo_refrain":
		var last := c.last_performance
		start_performance(c, SkillDB.get_skill(last.id), mini(int(last.level), lv if lv > 0 else 1))
		return
	if sd.id == "bm_talon_pluck":
		_talon_pluck(c, sd, lv, cell)
		return
	if sd.id == "sh_plague_brand":
		_plague_brand(c, sd, lv, target)
		return
	var area := _area_of(c, sd, lv, cell)
	var sec := SkillDB.level_value(sd.id, "dur_ms", lv) / 1000.0
	var e := GroundEffect.new()
	var mode := "trap" if sd.handler == "trap" else ("wall" if sd.id in WALLS else "zone")
	e.setup(p, sd, lv, mode, area, sec)
	e.count = int(SkillDB.level_value(sd.id, "count", lv)) if SkillDB.level_value(sd.id, "count", lv) > 0.0 else -1
	e.data["cell"] = cell
	_prepare(c, e)
	p.map.units.add_child(e)
	e.position = p.map.cell_to_world(cell)
	e.fx = SkillFxPlayer.play(p.map, sd, ["zone", "trap", "summon", "release", "aura"], p, [], cell, minf(sec, 600.0) if sec > 0.0 else 0.0, area)
	if sd.id in ["ar_blazing_curtain", "el_hoarfrost_tempest", "el_tribunal_of_storms", "or_lattice_of_absolution", "el_comet_hail"]:
		SkillFxPlayer.play(p.map, sd, ["hit"], p, [], cell, 0.0, area)
	_paint(p, sd, area, sec)


## The cells an effect covers; a trap with no area covers its cell; a curtain is perpendicular.
static func _area_of(c: SkillCaster, sd: Dictionary, lv: int, cell: Vector2i) -> Array[Vector2i]:
	var p := c.player
	var out: Array[Vector2i] = []
	if sd.id == "lm_blank_page":
		var half := int(SkillDB.level_value(sd.id, "value", lv)) / 2
		for x in range(-half, half + 1):
			for y in range(-half, half + 1):
				out.append(cell + Vector2i(x, y))
		return out
	if sd.aoe is Dictionary:
		var aoe: Dictionary = sd.aoe
		if aoe.shape == "line" and sd.id in ["ar_blazing_curtain", "el_glacier_rampart"]:
			var d := Vector2(cell - p.cell)
			var perp := Vector2i(1, 0) if absf(d.y) > absf(d.x) else Vector2i(0, 1)
			var half := int(aoe.size) / 2
			for i in range(-half, half + 1):
				out.append(cell + perp * i)
			return out
		return SkillCaster.aoe_cells(aoe, cell, p.cell, SkillCaster.grid_dir(p))
	out.append(cell)
	return out


## Per-skill state the tick needs.
static func _prepare(c: SkillCaster, e: GroundEffect) -> void:
	var p := c.player
	match e.id:
		"ar_glass_sanctum", "or_bastion_bloom":
			for other in effects(p.map):
				if other != e and other.id == e.id and other.owner_unit == p:
					other.end("replaced")
		"lm_codex_field":
			e.data["element"] = p.weapon_buff_element()
		"lm_blank_page":
			for other in effects(p.map):
				if other != e and other.mode != "performance" and other.cells.any(func(x: Vector2i) -> bool: return e.cells.has(x)):
					other.end("blank")
		"ar_blazing_curtain":
			e.data["every"] = maxf(SkillDB.level_value(e.id, "dur_ms", e.lv) / 1000.0 / maxf(SkillDB.level_value(e.id, "hits", e.lv), 1.0), 0.2)
			e.data["hits"] = int(SkillDB.level_value(e.id, "hits", e.lv))
		"el_hoarfrost_tempest", "el_tribunal_of_storms":
			e.data["hits"] = int(SkillDB.level_value(e.id, "hits", e.lv))
			e.data["every"] = maxf(SkillDB.level_value(e.id, "dur_ms", e.lv) / 1000.0 / maxf(float(e.data.hits), 1.0), 0.2)
		"el_comet_hail":
			e.data["meteors"] = int(SkillDB.level_value(e.id, "count", e.lv))
			e.data["every"] = maxf(SkillDB.level_value(e.id, "dur_ms", e.lv) / 1000.0 / maxf(float(e.data.meteors), 1.0), 0.2)
			e.count = -1
			e.left = SkillDB.level_value(e.id, "dur_ms", e.lv) / 1000.0 + 0.05
		"or_lattice_of_absolution":
			e.data["waves"] = int(SkillDB.level_value(e.id, "hits", e.lv))
			e.data["every"] = 3.0
			e.left = float(e.data.waves) * 3.0 + 0.1
			e.count = -1
		"or_garden_of_solace":
			e.data["heals"] = int(SkillDB.level_value(e.id, "count", e.lv))
			e.count = -1
		"el_pyre_glyph":
			e.data["hits"] = int(SkillDB.level_value(e.id, "hits", e.lv))
			e.count = -1
		"bm_whirlgust_charge":
			pass
	if e.mode == "trap" and e.id.begins_with("bm_"):
		e.data["owner_dex"] = p.stat("dex")
		e.data["owner_int"] = p.stat("int")


static func _paint(p: Player, sd: Dictionary, area: Array[Vector2i], sec: float) -> void:
	var decal: Variant = sd.anim.get("decal")
	if decal is Dictionary and not area.is_empty():
		var center := Vector2i.ZERO
		for a in area:
			center += a
		center = Vector2i(roundi(float(center.x) / area.size()), roundi(float(center.y) / area.size()))
		p.map.add_skill_decal(decal, p.map.cell_to_world(center), p.facing_vector(), minf(sec, 5.0) if sec > 0.0 else 1.0)


static func _traps_of(p: Player) -> Array[GroundEffect]:
	var out: Array[GroundEffect] = []
	for e in effects(p.map):
		if e.owner_unit == p and e.mode == "trap" and e.id.begins_with("bm_"):
			out.append(e)
	return out


# --- blocking -----------------------------------------------------------------

## True when a wall on the defender's cell swallows this blow (and uses up one block).
static func blocks(map: MovementMap, attacker: Unit, defender: Unit, kind: String) -> bool:
	if attacker == null or kind == "area":
		return false
	var dist := Defense.tiles_between(attacker, defender)
	for e in effects(map):
		if e.mode != "wall" or not e.contains(defender.cell):
			continue
		match e.id:
			"ar_glass_sanctum":
				if kind != "melee" or dist > 2:
					continue
			"or_bastion_bloom":
				if kind != "melee" or dist >= 4:
					continue
			"vo_veil_of_gales":
				if kind == "magic" or dist < 4:
					continue
		if e.count > 0:
			e.count -= 1
			if e.count == 0:
				if e.id == "ar_glass_sanctum":
					_burst(e)
				e.end("used")
		return true
	return false


## The last block of the Glass Sanctum bursts: ghost damage and a shove to the 3x3 around it.
static func _burst(e: GroundEffect) -> void:
	var p := e.owner_unit
	var at: Vector2i = e.data.cell
	var power := SkillDB.level_value(e.id, "power", e.lv) / 100.0
	for u in p.map.units.get_children():
		var m := u as Monster
		if m != null and not m.dead and maxi(absi(m.cell.x - at.x), absi(m.cell.y - at.y)) <= 1:
			Combat.magic(p, m, power, "ghost")
			if not m.dead:
				m.knockback(Vector2i((m.cell - at).sign()), int(SkillDB.level_value(e.id, "knockback", e.lv)))


# --- ticking ------------------------------------------------------------------

static func tick(e: GroundEffect, delta: float) -> void:
	var p := e.owner_unit
	match e.mode:
		"trap":
			_tick_trap(e, delta)
			return
		"performance":
			_tick_performance(e, delta)
			return
		"portal":
			SkillMisc.tick_portal(e)
			return
	var map := p.map
	var safe := func(u: Unit) -> bool: return not blank_page_at(map, u.cell) or e.id == "lm_blank_page"
	match e.id:
		"ar_blazing_curtain":
			if e.due(delta, e.data.every) and e.data.hits > 0:
				e.data.hits -= 1
				var power := SkillDB.level_value(e.id, "power", e.lv) / 100.0
				for m in _monsters_in(e):
					if not safe.call(m):
						continue
					Combat.magic(p, m, power, "ember")
					if not m.dead and not m.boss and m.race != "undead":
						m.knockback(Vector2i((m.cell - p.cell).sign()), int(SkillDB.level_value(e.id, "knockback", e.lv)))
				if e.data.hits == 0:
					e.end("used")
		"el_hoarfrost_tempest":
			if e.due(delta, e.data.every) and e.data.hits > 0:
				e.data.hits -= 1
				var power := SkillDB.level_value(e.id, "power", e.lv) / 100.0
				var st := SkillDB.status_at(e.id, e.lv)
				for m in _monsters_in(e):
					if not safe.call(m):
						continue
					Combat.magic(p, m, power, "arus")
					var n: int = int(m.get_meta("frost_hits", 0)) + 1
					m.set_meta("frost_hits", n)
					if n >= 3:
						m.set_meta("frost_hits", 0)
						if randf() * 100.0 < st.chance:
							m.apply_status("freeze", st.dur_ms / 1000.0, p)
					if not m.dead and not m.boss:
						m.knockback(Vector2i([-1, 0, 1][randi() % 3], [-1, 0, 1][randi() % 3]), int(SkillDB.level_value(e.id, "knockback", e.lv)))
		"el_tribunal_of_storms":
			if e.due(delta, e.data.every) and e.data.hits > 0:
				e.data.hits -= 1
				var power := SkillDB.level_value(e.id, "power", e.lv) / 100.0
				var st := SkillDB.status_at(e.id, e.lv)
				for m in _monsters_in(e):
					if not safe.call(m):
						continue
					Combat.magic(p, m, power, SkillDB.element_id(e.sd.element))
					if not m.dead and randf() * 100.0 < st.chance:
						m.apply_status("blind", st.dur_ms / 1000.0, p)
		"el_comet_hail":
			if e.due(delta, e.data.every) and e.data.meteors > 0:
				e.data.meteors -= 1
				var landing: Vector2i = e.cells[randi() % e.cells.size()]
				var power := SkillDB.level_value(e.id, "power", e.lv) / 100.0
				var st := SkillDB.status_at(e.id, e.lv)
				SkillFxPlayer.play(map, e.sd, ["hit", "proj"], p, [], landing, 0.0, [landing])
				for m in _monsters_near(map, landing, 1):
					if not safe.call(m):
						continue
					for _i in int(SkillDB.level_value(e.id, "hits", e.lv)):
						if not m.dead:
							Combat.magic(p, m, power, SkillDB.element_id(e.sd.element))
					if not m.dead and randf() * 100.0 < st.chance:
						m.apply_status("stun", st.dur_ms / 1000.0, p)
		"or_lattice_of_absolution":
			if e.due(delta, e.data.every) and e.data.waves > 0:
				e.data.waves -= 1
				var power := SkillDB.level_value(e.id, "power", e.lv) / 100.0
				for m in _monsters_in(e):
					if safe.call(m):
						Combat.magic(p, m, power * (1.0 if m.race in ["undead", "demon"] else 0.5), "holy")
		"ap_cinderpot_toss":
			if e.due(delta, TICK):
				var power := SkillDB.level_value(e.id, "power", e.lv) / 100.0
				var chance := SkillDB.level_value(e.id, "chance", e.lv)
				for m in _monsters_in(e):
					if not safe.call(m):
						continue
					Combat.magic(p, m, power, "ember")
					if not m.dead and randf() * 100.0 < chance:
						m.add_buff(Buff.make("ap_cinderpot_burn", "Senjata rusak", {"atk_pct": -25.0}, 15.0, p, "debuff"))
		"el_sinking_bog":
			if e.due(delta, 0.5):
				var stats := SkillDB.buff_stats(e.id, e.lv)
				for m in _monsters_in(e):
					if safe.call(m):
						m.add_buff(Buff.make("el_sinking_bog", "Rawa", stats, 1.0, p, "debuff"))
						for id: String in m.buffs.keys():
							var b: Buff = m.buffs[id]
							if b.kind == "buff" and (b.mod("aspd_pct") > 0.0 or b.mod("move_pct") > 0.0):
								m.remove_buff(id)
		"sh_miasma_patch":
			if e.due(delta, 0.5):
				var st := SkillDB.status_at(e.id, e.lv)
				for m in _monsters_in(e):
					if safe.call(m) and not m.has_status("poison"):
						m.apply_status("poison", st.dur_ms / 1000.0, p)
		"or_garden_of_solace":
			if e.due(delta, TICK) and e.data.heals > 0:
				_garden(e)
		"lm_codex_field":
			if e.due(delta, 0.5):
				for u in _friends_in(e):
					u.add_buff(_codex_buff(e))
		"lm_blank_page":
			pass


## Healing garden: heals the player and Allies inside by % MATK per tick, hurts undead and demons.
static func _garden(e: GroundEffect) -> void:
	var p := e.owner_unit
	var pct := SkillDB.level_value(e.id, "heal", e.lv) / 100.0
	for u in _friends_in(e):
		if e.data.heals <= 0:
			break
		var amount := int(randi_range(p.matk_min(), p.matk_max()) * pct)
		u.hp = mini(u.hp + amount, u.max_hp)
		u.hp_changed.emit(u)
		p.map.spawn_text(u.position + Vector2(0, u.head_y), "+%d" % amount, Color(0.4, 1, 0.4))
		e.data.heals -= 1
	for m in _monsters_in(e):
		if m.race in ["undead", "demon"]:
			Combat.magic(p, m, pct, "holy")
			if not m.dead:
				m.knockback(Vector2i((m.cell - e.data.cell).sign()), 2)
	if e.data.heals <= 0:
		e.end("used")


static func _codex_buff(e: GroundEffect) -> Buff:
	var element: String = e.data.element
	var v := SkillDB.level_value(e.id, "value", e.lv)
	var stats := {"elem_dmg_pct": v}
	match element:
		"ember":
			stats["atk"] = float(SkillDB.pick(SkillDB.get_skill(e.id).buff.stats.atk_flat_fire, e.lv))
		"arus":
			stats["maxhp_pct_water"] = float(SkillDB.pick(SkillDB.get_skill(e.id).buff.stats.maxhp_pct_water, e.lv))
		"angin":
			stats["flee"] = float(SkillDB.pick(SkillDB.get_skill(e.id).buff.stats.flee_wind, e.lv))
		"batu":
			stats["def_soft"] = float(SkillDB.pick(SkillDB.get_skill(e.id).buff.stats.def_earth, e.lv))
	var b := Buff.make("lm_codex_field", "Codex Field", stats, 1.0, e.owner_unit, "buff")
	b.data["element"] = element
	return b


static func _monsters_in(e: GroundEffect) -> Array[Monster]:
	var out: Array[Monster] = []
	for u in e.owner_unit.map.units.get_children():
		var m := u as Monster
		if m != null and not m.dead and e.contains(m.cell):
			out.append(m)
	return out


static func _monsters_near(map: MovementMap, at: Vector2i, radius: int) -> Array[Monster]:
	var out: Array[Monster] = []
	for u in map.units.get_children():
		var m := u as Monster
		if m != null and not m.dead and maxi(absi(m.cell.x - at.x), absi(m.cell.y - at.y)) <= radius:
			out.append(m)
	return out


## The player and every Ally standing in the effect.
static func _friends_in(e: GroundEffect) -> Array[Unit]:
	var out: Array[Unit] = []
	var p := e.owner_unit
	if e.contains(p.cell):
		out.append(p)
	for a in p.map.allies():
		if e.contains(a.cell) and not a.dead:
			out.append(a)
	return out


# --- traps ----------------------------------------------------------------------

static func _tick_trap(e: GroundEffect, _delta: float) -> void:
	var p := e.owner_unit
	if blank_page_at(p.map, e.cells[0]):
		return
	if e.id == "bm_whirlgust_charge" and e.left <= 0.0:
		_spring(e, null)
		return
	for u in p.map.units.get_children():
		var m := u as Monster
		if m != null and not m.dead and e.contains(m.cell) and m.cell == e.data.cell:
			_spring(e, m)
			return


## A monster stepped on the trap (or the fuse ran out): its effect, then it is gone.
static func _spring(e: GroundEffect, victim: Monster) -> void:
	var p := e.owner_unit
	AudioManager.skill_event(e.id, "impact", victim.position if victim != null else p.map.cell_to_world(e.data.cell))
	var lv := e.lv
	var value := SkillDB.level_value(e.id, "value", lv)
	var burst := float(value) + float(e.data.get("owner_dex", p.stat("dex"))) * 2.0 + float(e.data.get("owner_int", p.stat("int")))
	var at: Vector2i = e.data.cell
	var area := _blast(e, at)
	var st := SkillDB.status_at(e.id, lv)
	match e.id:
		"bm_slipcoil_trap":
			if victim != null and not victim.boss:
				victim.knockback(Vector2i((victim.cell - p.cell).sign()), int(SkillDB.level_value(e.id, "knockback", lv)))
		"bm_bramble_clamp":
			if victim != null:
				victim.root(value / 1000.0 * (0.2 if victim.boss else 1.0))
				victim.add_buff(Buff.make("bm_bramble_clamp", "Terjepit", {}, value / 1000.0 * (0.2 if victim.boss else 1.0), p, "debuff"))
		"bm_stonejolt_mine":
			if victim != null:
				Combat.fixed(p, victim, int(burst), "batu", "area")
				if not victim.dead and randf() * 100.0 < st.chance:
					victim.apply_status("stun", st.dur_ms / 1000.0, p)
		"bm_whirlgust_charge", "bm_cinderburst_cache":
			var element := "angin" if e.id == "bm_whirlgust_charge" else "ember"
			for m in area:
				Combat.fixed(p, m, int(burst), element, "area")
		"bm_frostjaw_trap":
			for m in area:
				Combat.fixed(p, m, int(burst), "arus", "area")
				if not m.dead and randf() * 100.0 < st.chance:
					m.apply_status("freeze", st.dur_ms / 1000.0, p)
		"bm_drowsedust_pod":
			for m in area:
				if randf() * 100.0 < st.chance:
					m.apply_status("sleep", st.dur_ms / 1000.0, p)
		"el_pyre_glyph":
			if victim != null:
				var power := SkillDB.level_value(e.id, "power", lv) / 100.0
				for _i in int(SkillDB.level_value(e.id, "hits", lv)):
					if not victim.dead:
						Combat.fixed(p, victim, int(randi_range(p.matk_min(), p.matk_max()) * power), "ember", "area")
	SkillFxPlayer.play(p.map, e.sd, ["hit", "release"], p, [victim] if victim != null else [], at, 0.0, [at])
	e.end("sprung")


static func _blast(e: GroundEffect, at: Vector2i) -> Array[Monster]:
	if e.sd.aoe is Dictionary:
		var cells := SkillCaster.aoe_cells(e.sd.aoe, at, e.owner_unit.cell, Vector2i.DOWN)
		var out: Array[Monster] = []
		for u in e.owner_unit.map.units.get_children():
			var m := u as Monster
			if m != null and not m.dead and m.cell in cells:
				out.append(m)
		return out
	return _monsters_in(e)


## Pluck: the falcon flies to the cell and clears every trap within reach (the caster's own kits come back).
static func _talon_pluck(c: SkillCaster, sd: Dictionary, lv: int, cell: Vector2i) -> void:
	var p := c.player
	var radius := int(SkillDB.level_value(sd.id, "value", lv)) / 2
	var n := 0
	for e in effects(p.map):
		if e.mode == "trap" and e.id.begins_with("bm_") and maxi(absi(e.data.cell.x - cell.x), absi(e.data.cell.y - cell.y)) <= radius:
			if e.owner_unit == p:
				p.inventory.add("snare_kit", 1)
			e.end("plucked")
			n += 1
	AudioManager.skill_event(sd.id, "impact", p.map.cell_to_world(cell))
	p.map.spawn_text(p.map.cell_to_world(cell), "Jebakan dicabut: %d" % n, Color(1, 0.95, 0.6))
	SkillFxPlayer.play(p.map, sd, ["summon", "hit", "release"], p, [], cell)


## Plague Brand: a bomb that sticks to a monster below 75% HP and goes off after the fuse.
static func _plague_brand(c: SkillCaster, sd: Dictionary, lv: int, target: Unit) -> void:
	var p := c.player
	if target == null or target.dead:
		return
	if target.hp >= target.max_hp * 0.75:
		p.message.emit("Plague Brand butuh target di bawah 75% HP")
		return
	var b := Buff.make("sh_plague_brand", sd.name, {}, SkillDB.dur_sec(sd.id, lv), p, "debuff")
	b.data["power"] = SkillDB.level_value(sd.id, "power", lv)
	b.data["owner"] = p
	b.data["fx"] = SkillFxPlayer.play(p.map, sd, ["trap"], p, [target], target.cell, SkillDB.dur_sec(sd.id, lv))
	target.add_buff(b)


## The fuse of a Plague Brand ran out: poison damage split between everything in the middle 3x3.
static func plague_explode(target: Unit, b: Buff) -> void:
	var p: Player = b.data.get("owner")
	if p == null or not is_instance_valid(p) or target.dead or target.has_buff("hidden"):
		return
	var victims: Array[Monster] = _monsters_near(p.map, target.cell, 1)
	if victims.is_empty():
		return
	var total := float(p.atk_max) * float(b.data.power) / 100.0
	var prev := AudioManager.begin_skill("sh_plague_brand")
	for m in victims:
		Combat.fixed(p, m, int(total / victims.size()), "spora", "area")
	AudioManager.end_skill(prev)
	SkillFxPlayer.play(p.map, SkillDB.get_skill("sh_plague_brand"), ["hit"], p, victims, target.cell)


# --- performances -----------------------------------------------------------------

## Whether the ensemble can start: a partner Troubadour (an Ally) stands next to the caster
## holding the other kind of weapon.
static func ensemble_problem(p: Player, _sd: Dictionary) -> String:
	if partner_of(p) == null:
		return "butuh kawan Troubadour di sebelahmu, satu pegang alat musik, satu cambuk"
	return ""


static func partner_of(p: Player) -> Ally:
	var need := "whip" if p.weapon_type == "instrument" else ("instrument" if p.weapon_type == "whip" else "")
	if need == "":
		return null
	for a in p.map.allies():
		if not a.dead and a.job == "troubadour" and a.weapon_type == need and Defense.tiles_between(p, a) <= 1:
			return a
	return null


static func start_performance(c: SkillCaster, sd: Dictionary, lv: int) -> void:
	var p := c.player
	stop_performance(c)
	var partner: Ally = null
	var level := lv
	if sd.id in ENSEMBLE_IDS:
		partner = partner_of(p)
		if partner == null:
			return
		level = mini(lv, maxi(partner.skill_level(sd.id), 1))
	var e := GroundEffect.new()
	var sec := SkillDB.level_value(sd.id, "dur_ms", level) / 1000.0
	e.setup(p, sd, level, "performance", [], sec)
	e.follow = true
	e.data["partner"] = partner
	e.data["drain_t"] = 0.0
	e.data["pulse"] = 0.0
	p.map.units.add_child(e)
	c.performance = e
	c.last_performance = {"id": sd.id, "level": level, "sp": SkillDB.level_value(sd.id, "sp", level)}
	p.add_buff(Buff.make("tb_performing", "Bermain", {"move_pct": -50.0}, INF, p, "toggle"))
	if partner != null:
		p.root(sec)
		p.add_buff(Buff.make("tb_ensemble_stand", "Ensemble", {}, sec, p, "toggle"))
		partner.root(sec)
	e.fx = SkillFxPlayer.play(p.map, sd, ["buff", "zone", "release", "aura"], p, [p], p.cell, minf(sec, 600.0))
	_refresh_area(e)


static func stop_performance(c: SkillCaster) -> void:
	if c.performance != null and is_instance_valid(c.performance):
		c.performance.end("stopped")
	c.performance = null


static func _refresh_area(e: GroundEffect) -> void:
	var p := e.owner_unit
	var aoe: Dictionary = e.sd.aoe
	e.cells = SkillCaster.aoe_cells(aoe, p.cell, p.cell, Vector2i.DOWN)
	e.position = p.position


static func _tick_performance(e: GroundEffect, delta: float) -> void:
	var p := e.owner_unit
	_refresh_area(e)
	for f in e.fx:
		if is_instance_valid(f):
			f.position = p.position
	e.data.drain_t += delta
	if e.data.drain_t >= PERFORM_DRAIN_SEC:
		e.data.drain_t -= PERFORM_DRAIN_SEC
		if p.sp <= 0:
			e.end("SP habis")
			return
		p.sp -= 1
		e.data["drained"] = int(e.data.get("drained", 0)) + 1
	var partner: Variant = e.data.get("partner")
	if partner != null and (not is_instance_valid(partner) or (partner as Ally).dead or Defense.tiles_between(p, partner) > 1):
		e.end("kawan menjauh")
		return
	if e.id in ENSEMBLE_IDS and e.lv > 0 and not p.weapon_type in ["instrument", "whip"]:
		e.end("senjata diganti")
		return
	if not p.weapon_type in ["instrument", "whip"]:
		e.end("senjata diganti")
		return
	e.data.pulse += delta
	var every: float = DIRGE_SEC if e.id == "tb_thrumming_dirge" else (PERFORM_DRAIN_SEC if e.id in ["tb_drainsway_rumba", "tb_moonhush_duet"] else 0.5)
	if e.data.pulse < every:
		return
	e.data.pulse -= every
	_pulse(e, every)


static func _pulse(e: GroundEffect, every: float) -> void:
	var p := e.owner_unit
	var stats := SkillDB.buff_stats(e.id, e.lv)
	var ensemble: bool = e.id in ENSEMBLE_IDS
	match e.id:
		"tb_allegro_anthem", "tb_quillspell_nocturne", "tb_wellspring_reel", "tb_twinflame_overture":
			var who: Array[Unit] = []
			for a in p.map.allies():
				if e.contains(a.cell) and not a.dead:
					who.append(a)
			if ensemble:
				who.append(p)
			for u in who:
				u.add_buff(Buff.make(e.id, e.sd.name, stats.duplicate(), every + 0.6, p, "buff"))
		"tb_thrumming_dirge":
			var dmg := SkillDB.level_value(e.id, "value", e.lv) + p.skill_level("tb_chordwright_training") * 2.0
			for m in _monsters_in(e):
				Combat.fixed(p, m, int(dmg), "", "area")
		"tb_molasses_waltz", "tb_drainsway_rumba":
			for m in _monsters_in(e):
				var s := stats.duplicate()
				if m.boss:
					for k in s:
						s[k] = s[k] * 0.5
				m.add_buff(Buff.make(e.id, e.sd.name, s, every + 0.6, p, "debuff"))
		"tb_moonhush_duet":
			var st := SkillDB.status_at(e.id, e.lv)
			for m in _monsters_in(e):
				if randf() * 100.0 < st.chance:
					m.apply_status("sleep", st.dur_ms / 1000.0, p)


## An effect ended: what it leaves behind.
static func on_end(e: GroundEffect, _reason: String) -> void:
	var p := e.owner_unit
	if not is_instance_valid(p):
		return
	if e.mode == "performance":
		p.remove_buff("tb_performing")
		p.remove_buff("tb_ensemble_stand")
		if p.caster.performance == e:
			p.caster.performance = null
		var partner: Variant = e.data.get("partner")
		if partner != null and is_instance_valid(partner):
			(partner as Unit)._root_t = 0.0
		p._root_t = 0.0
