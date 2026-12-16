class_name SkillBuffs
## The "buff", "debuff" and "toggle" handlers.
## A buff skill puts a Buff (the timed modifiers of the skill's "buff" block) on the caster, an
## Ally or the party; a debuff skill rolls its chance against an enemy and puts negative modifiers
## or a status on it; a toggle switches on and off and drains SP while on. Skills with their own
## rules are handled by id in the match blocks below. "Party" is the caster plus the Allies in the
## skill's area, the game having no real parties.

## What a cleanse skill removes.
const CLEANSE := {
	"vo_clearwater_rite": ["silence", "blind", "confuse"],
	"or_thawing_psalm": ["freeze", "stone", "stun"],
}
## Skills that end when the wielded weapon stops matching their weapon_req.
const WEAPON_BOUND: Array[String] = ["wd_greatblade_tempo", "tp_polearm_tempo"]
## Weapon-element buffs: one at a time.
const ELEMENT_BUFFS: Array[String] = [
	"lm_kindle_inscription", "lm_tide_inscription", "lm_gale_inscription", "lm_loam_inscription",
	"or_fontkissed_arms", "sh_nightshade_coating",
]
## Echo Quill's spell pool by skill level: [skill, highest level it casts].
const QUILL_POOL := [
	[["ar_cinder_lance", 1], ["ar_rime_needles", 1], ["ar_volt_thread", 1]],
	[["ar_cinder_lance", 2], ["ar_rime_needles", 2], ["ar_volt_thread", 2]],
	[["ar_cinder_lance", 2], ["ar_rime_needles", 2], ["ar_volt_thread", 2], ["ar_lantern_wisps", 2]],
	[["ar_cinder_lance", 2], ["ar_rime_needles", 2], ["ar_volt_thread", 2], ["ar_lantern_wisps", 2], ["ar_ember_comet", 1]],
	[["ar_cinder_lance", 2], ["ar_rime_needles", 2], ["ar_volt_thread", 2], ["ar_lantern_wisps", 2], ["ar_ember_comet", 1], ["ar_rimebind", 1]],
]
## Debuff chance of the Outlaw gear strippers: 5% + 5% per level + (own DEX - target DEX) / 5.
const STRIP_BASE := 5.0
const SHACKLE_BOSS_FACTOR := 0.5
const MAX_LINK_BEAM_LIFE := 600.0
const ROPE_TINT := Color(1, 0.81, 0.29)


static func problem(c: SkillCaster, sd: Dictionary, lv: int) -> String:
	var p := c.player
	match sd.id:
		"as_bronze_lotus":
			if p.has_buff("as_inner_inferno"):
				return "tidak bisa bareng Inner Inferno"
		"as_inner_inferno":
			if p.has_buff("as_bronze_lotus"):
				return "tidak bisa bareng Bronze Lotus"
		"tp_repelling_guard":
			if not p.has_buff("tp_bulwark_reflex"):
				return "butuh Bulwark Reflex aktif"
		"tp_bulwark_reflex":
			if not p.has_gear("shield") and not p.has_buff(sd.id):
				return "butuh perisai"
		"as_pearlcall":
			if p.pearls >= int(SkillDB.level_value(sd.id, "value", lv)):
				return "Chi Pearl sudah penuh"
		"as_pearl_communion":
			if p.pearls < 1:
				return "tidak punya Chi Pearl"
		"as_palm_snare":
			if not p.weapon_type in ["knuckle", "unarmed"]:
				return "hanya dengan tinju (knuckle atau tangan kosong)"
		"lm_codex_field":
			pass
		"sh_umbral_veil", "pw_dusk_burrow":
			if p.caster.cooldown_left(sd.id) > 0.0:
				return ""
	return ""


static func target_problem(c: SkillCaster, sd: Dictionary, skill: Dictionary, target: Unit, _cell: Vector2i) -> String:
	var p := c.player
	if skill.target == "ally" and target != null:
		if sd.id in ["tp_hallowed_shelter", "or_murmured_hastening", "tp_vigil_tether"] and target == p:
			return "%s tidak bisa ke diri sendiri: klik dulu kawan yang dituju" % sd.name
		if target != p and Defense.tiles_between(p, target) > skill.range:
			return "%s terlalu jauh" % target.name
		if sd.id == "tp_vigil_tether" and target is Ally and (target as Ally).job == "templar":
			return "Vigil Tether tidak bisa ke Templar lain"
		if sd.id == "or_fontkissed_arms" and target is Player and (target as Player).weapon_type == "unarmed":
			return "tidak bisa ke tangan kosong"
		if sd.id.ends_with("_inscription") and target != p and not target is Ally:
			return "inscription cuma buat diri sendiri atau kawan"
	if sd.id == "ol_lockstep_duel" and target != null and Defense.tiles_between(p, target) > 2:
		return "terlalu jauh (maksimal 2 petak)"
	if sd.id == "lm_redacted_line" and target is Monster and not (target as Monster).is_casting():
		return "target tidak sedang merapal"
	return ""


# --- recipients ------------------------------------------------------------------

## The caster plus the Allies on the map inside the skill's area (all of them with no area).
static func party_of(c: SkillCaster, sd: Dictionary) -> Array[Unit]:
	var p := c.player
	var out: Array[Unit] = [p]
	var cells: Array[Vector2i] = []
	if sd.aoe is Dictionary:
		cells = SkillCaster.aoe_cells(sd.aoe, p.cell, p.cell, SkillCaster.grid_dir(p))
	for a in p.map.allies():
		if cells.is_empty() or a.cell in cells:
			out.append(a)
	return out


static func recipients(c: SkillCaster, sd: Dictionary, skill: Dictionary, target: Unit) -> Array[Unit]:
	if skill.target in ["party", "self_area"]:
		return party_of(c, sd)
	var one: Array[Unit] = [target if skill.target == "ally" and target != null else c.player]
	return one


# --- buff ----------------------------------------------------------------------

static func cast_buff(c: SkillCaster, sd: Dictionary, skill: Dictionary, target: Unit) -> void:
	var p := c.player
	var lv: int = skill.level
	var who := recipients(c, sd, skill, target)
	match sd.id:
		"vo_clearwater_rite", "or_thawing_psalm":
			var t := who[0]
			var n := t.clear_statuses(CLEANSE[sd.id])
			p.map.spawn_text(t.position + Vector2(0, t.head_y - 10.0), "Bersih" if n > 0 else "Tidak ada", Color(0.6, 1, 0.8))
			SkillFxPlayer.play(p.map, sd, ["buff", "release", "hit"], p, [t], t.cell)
			return
		"as_pearlcall":
			p.add_pearl(int(SkillDB.level_value(sd.id, "value", lv)))
			SkillFxPlayer.play(p.map, sd, ["buff", "release"], p, [p], p.cell)
			return
		"as_pearl_communion":
			_communion(c, sd, lv)
			return
		"tp_vigil_tether":
			_tether(c, sd, lv, who[0])
			return
		"st_windread_focus":
			_reveal(p, int(sd.aoe.size) / 2)
	var applied: Array[Unit] = []
	for u in who:
		if sd.id == "fw_bellows_fury" and u != p and not (u is Ally and (u as Ally).weapon_type in ["axe", "mace"]):
			continue
		var b := make_buff(p, sd, lv, u)
		_tune(p, sd, lv, u, b)
		_replace(u, sd.id)
		u.add_buff(b)
		applied.append(u)
	var sec := SkillDB.dur_sec(sd.id, lv)
	SkillFxPlayer.play(p.map, sd, ["buff", "release", "aura", "hit", "summon"], p, applied, p.cell, minf(sec, MAX_LINK_BEAM_LIFE) if sec > 0.0 else 0.0)


static func make_buff(owner: Player, sd: Dictionary, lv: int, _u: Unit) -> Buff:
	var sec := SkillDB.dur_sec(sd.id, lv)
	var b := Buff.make(sd.id, sd.name, SkillDB.buff_stats(sd.id, lv), sec if sec > 0.0 else INF, owner, "buff")
	b.data["lv"] = lv
	b.data["weapon_req"] = sd.weapon_req
	var elem := SkillDB.buff_text(sd.id, "weapon_element", lv)
	if elem != "":
		b.data["weapon_element"] = elem
	return b


## Per-skill adjustments to a buff before it goes on `u`.
static func _tune(owner: Player, sd: Dictionary, lv: int, u: Unit, b: Buff) -> void:
	match sd.id:
		"vg_unbowed_stance":
			b.count = int(SkillDB.level_value(sd.id, "count", lv))
		"or_aegis_of_mercy":
			b.data["hp"] = u.max_hp * SkillDB.level_value(sd.id, "value", lv) / 100.0
			b.count = int(SkillDB.level_value(sd.id, "count", lv))
		"or_murmured_hastening":
			b.count = 1
		"wd_bladecatch_stance":
			b.count = 1
		"fw_bellows_fury":
			if u != owner:
				b.stats["aspd_pct"] = 25.0
		"fw_redhot_edge":
			if u != owner:
				b.stats["atk_pct"] = 5.0
		"vo_threefold_boon":
			if u.race in ["undead", "demon"] and not (u is Monster and (u as Monster).boss):
				b.stats = {"dex_pct": -50.0, "int_pct": -50.0}
		"sh_nightshade_coating":
			b.data["weapon_element"] = "poison"
			b.stats["poison_proc"] = SkillDB.level_value(sd.id, "chance", lv)
		"sh_asp_retort":
			b.data["power"] = SkillDB.level_value(sd.id, "power", lv)
			b.data["chance"] = SkillDB.level_value(sd.id, "chance", lv)
			b.count = int(SkillDB.level_value(sd.id, "count", lv))
		"lm_echo_quill":
			b.data["pool"] = QUILL_POOL[clampi(lv - 1, 0, QUILL_POOL.size() - 1)]
			b.stats["autocast_pct"] = SkillDB.level_value(sd.id, "chance", lv)
		"or_fontkissed_arms":
			b.data["weapon_element"] = "holy"
		"or_hand_of_fervor", "or_choir_of_plenty":
			pass
	if sd.id.ends_with("_inscription"):
		if randf() * 100.0 >= SkillDB.level_value(sd.id, "chance", lv):
			b.data.erase("weapon_element")
			owner.map.spawn_text(u.position + Vector2(0, u.head_y - 10.0), "Gagal (tinta habis)", Color(0.8, 0.8, 0.8))


## Weapon-element buffs and the two Bronze/Inferno states replace each other.
static func _replace(u: Unit, id: String) -> void:
	if id in ELEMENT_BUFFS:
		for other in ELEMENT_BUFFS:
			if other != id:
				u.remove_buff(other)


static func _reveal(p: Player, half: int) -> void:
	for u in p.map.units.get_children():
		var m := u as Unit
		if m != null and m != p and m.has_buff("hidden") and maxi(absi(m.cell.x - p.cell.x), absi(m.cell.y - p.cell.y)) <= half:
			m.remove_buff("hidden")


static func _communion(c: SkillCaster, sd: Dictionary, lv: int) -> void:
	var p := c.player
	var gain := p.pearls * int(SkillDB.level_value(sd.id, "value", lv))
	if p.target is Monster and p.is_alive_target(p.target) and randf() < 0.2:
		gain += (p.target as Monster).level * 2
	p.pearls = 0
	p.pearl_left = 0.0
	p.sp = mini(p.sp + gain, p.max_sp)
	p.map.spawn_text(p.position + Vector2(0, p.head_y - 14.0), "+%d SP" % gain, Color(0.5, 0.7, 1), 1.0, "sp")
	SkillFxPlayer.play(p.map, sd, ["buff", "release"], p, [p], p.cell)


## Ties an Ally to the caster: that Ally's hits land on the Templar while the rope reaches.
static func _tether(c: SkillCaster, sd: Dictionary, lv: int, ally: Unit) -> void:
	var p := c.player
	var sec := SkillDB.dur_sec(sd.id, lv)
	var reach := SkillDB.level_value(sd.id, "value", lv)
	var max_links := int(SkillDB.level_value(sd.id, "count", lv))
	var linked: Array = []
	for u in p.map.allies():
		if u.has_buff("tp_vigil_tether_mark") and u.get_buff("tp_vigil_tether_mark").source == p:
			linked.append(u)
	if not ally in linked and linked.size() >= max_links:
		linked[0].remove_buff("tp_vigil_tether_mark")
	var mark := Buff.make("tp_vigil_tether_mark", "Terikat Tether", {}, sec, p, "buff")
	mark.data["reach"] = reach
	ally.remove_buff("tp_vigil_tether_mark")
	ally.add_buff(mark)
	var made := SkillFxPlayer.play(p.map, sd, ["buff"], p, [ally], ally.cell, sec, [], reach)
	for f in made:
		if f.is_beam():
			f.calm_tint = ROPE_TINT
	mark.data["fx"] = made


# --- debuff --------------------------------------------------------------------

static func cast_debuff(c: SkillCaster, sd: Dictionary, skill: Dictionary, target: Unit, cell: Vector2i) -> void:
	var p := c.player
	var lv: int = skill.level
	match sd.id:
		"bm_circling_lookout":
			var half := int(sd.aoe.size) / 2
			_reveal_cell(p, cell, half)
			SkillFxPlayer.play(p.map, sd, ["summon", "hit", "release"], p, [], cell)
			return
		"fw_anvilfall_tremor":
			_tremor(c, sd, lv, cell)
			return
		"as_palm_snare":
			_palm_snare(c, sd, lv)
			return
	if target == null or not p.is_alive_target(target):
		return
	var m := target as Monster
	if m != null and m.target == null:
		m.target = p
	match sd.id:
		"vg_challengers_glare":
			if m != null and (m.boss or m.race == "undead"):
				_say(target, "Kebal")
				return
		"lm_redacted_line":
			_redacted(p, sd, lv, m)
			return
		"el_scrying_eye":
			_scry(p, sd, m)
			return
		"or_verdict_brand":
			if target.has_status("freeze") or target.has_status("stone"):
				p.message.emit("Verdict Brand tidak bisa ke target beku atau batu")
				return
			target.add_buff(Buff.make(sd.id, sd.name, {"brand_pct": SkillDB.level_value(sd.id, "value", lv)}, INF, p, "debuff"))
			SkillFxPlayer.play(p.map, sd, ["hit", "release", "proj", "aura"], p, [target], target.cell)
			return
		"lm_erasure_script":
			if randf() * 100.0 >= SkillDB.level_value(sd.id, "chance", lv):
				_say(target, "Gagal")
				return
			var gone := target.strip_buffs(["buff"])
			_say(target, "Terhapus (%d)" % gone)
			SkillFxPlayer.play(p.map, sd, ["hit", "release", "proj"], p, [target], target.cell)
			return
		"lm_essence_rewrite":
			_rewrite(c, sd, lv, target)
			return
		"ol_lockstep_duel":
			_lockstep(c, sd, lv, target)
			return
	if randf() * 100.0 >= chance_of(p, sd, lv, target):
		_say(target, "Gagal")
		return
	var st := SkillDB.status_at(sd.id, lv)
	if not st.is_empty():
		if sd.id == "or_seal_of_hush" and target.has_status("silence"):
			target.clear_status("silence")
			_say(target, "Bisu lepas")
		elif not target.apply_status(st.type, st.dur_ms / 1000.0, p):
			_say(target, "Kebal")
	var stats := SkillDB.buff_stats(sd.id, lv)
	if not stats.is_empty():
		var sec := SkillDB.dur_sec(sd.id, lv)
		if sd.id == "vo_leaden_shackle":
			target.remove_buff("vo_quickstep_benison")
			if m != null and m.boss:
				sec *= 0.2
		target.add_buff(Buff.make(sd.id, sd.name, stats, sec if sec > 0.0 else INF, p, "debuff"))
	SkillFxPlayer.play(p.map, sd, ["hit", "release", "proj", "summon", "buff"], p, [target], target.cell)


static func chance_of(p: Player, sd: Dictionary, lv: int, target: Unit) -> float:
	var chance := SkillDB.level_value(sd.id, "chance", lv)
	if chance <= 0.0:
		chance = float(SkillDB.status_at(sd.id, lv).get("chance", 100.0))
	if chance <= 0.0:
		chance = 100.0
	if sd.id in ["ol_unlace_helm", "ol_pry_shield", "ol_peel_armor", "ol_slip_grip"]:
		chance = STRIP_BASE + 5.0 * lv + float(p.stat("dex") - dex_of(target)) / 5.0
	if sd.id == "vo_leaden_shackle" and target is Monster and (target as Monster).boss:
		chance *= SHACKLE_BOSS_FACTOR
	return clampf(chance, 1.0, 100.0)


## A monster has no DEX; its level stands in for it.
static func dex_of(t: Unit) -> int:
	return 5 + (t as Monster).level * 2 if t is Monster else 10


static func _say(u: Unit, text: String) -> void:
	u.map.spawn_text(u.position + Vector2(0, u.head_y - 12.0), text, Color(0.8, 0.8, 0.8))


static func _rewrite(c: SkillCaster, sd: Dictionary, lv: int, target: Unit) -> void:
	var p := c.player
	if target is Monster and (target as Monster).boss:
		_say(target, "Kebal")
		return
	if randf() * 100.0 >= SkillDB.level_value(sd.id, "chance", lv):
		_say(target, "Gagal")
		return
	var ink := SkillCost.chosen_any(p, sd.id)
	var elem: String = {"kindling_ink": "ember", "tidewater_ink": "arus", "galeleaf_ink": "angin", "loam_ink": "batu"}.get(ink, "netral")
	target.def_element = elem
	target.def_element_level = 1
	_say(target, "Elemen %s" % ElementDB.name_of(elem))
	SkillFxPlayer.play(p.map, sd, ["hit", "release", "proj"], p, [target], target.cell)


## Chain between the caster and the target: the target cannot walk or be shoved, the caster
## gets FLEE. It snaps when they part by more than 3 tiles.
static func _lockstep(c: SkillCaster, sd: Dictionary, lv: int, target: Unit) -> void:
	var p := c.player
	var sec := SkillDB.dur_sec(sd.id, lv)
	var mine := Buff.make("ol_lockstep_duel", sd.name, SkillDB.buff_stats(sd.id, lv), sec, p, "buff")
	mine.data["partner"] = target
	var theirs := Buff.make("ol_lockstep_duel_lock", sd.name, {}, sec, p, "debuff")
	theirs.data["partner"] = p
	p.add_buff(mine)
	target.add_buff(theirs)
	target.root(sec)
	var made := SkillFxPlayer.play(p.map, sd, ["aura"], p, [target], target.cell, sec, [], 3.0)
	mine.data["fx"] = made
	theirs.data["fx"] = made
	SkillFxPlayer.play(p.map, sd, ["hit", "release"], p, [target], target.cell)


static func _reveal_cell(p: Player, cell: Vector2i, half: int) -> void:
	var found := 0
	for u in p.map.units.get_children():
		var m := u as Unit
		if m != null and m != p and m.has_buff("hidden") and maxi(absi(m.cell.x - cell.x), absi(m.cell.y - cell.y)) <= half:
			m.remove_buff("hidden")
			found += 1
	p.map.spawn_text(p.map.cell_to_world(cell), "Terlihat: %d" % found, Color(1, 0.95, 0.6))


static func _tremor(c: SkillCaster, sd: Dictionary, lv: int, cell: Vector2i) -> void:
	var p := c.player
	var cells := SkillCaster.aoe_cells(sd.aoe, cell, p.cell, SkillCaster.grid_dir(p))
	var st := SkillDB.status_at(sd.id, lv)
	var hit: Array[Unit] = []
	for u in p.map.units.get_children():
		var m := u as Monster
		if m != null and not m.dead and m.cell in cells:
			hit.append(m)
			if randf() * 100.0 < st.chance:
				m.apply_status("stun", st.dur_ms / 1000.0, p)
	SkillFxPlayer.play(p.map, sd, ["hit", "release", "proj", "summon"], p, hit, cell, 0.0, cells)


static func _redacted(p: Player, sd: Dictionary, lv: int, m: Monster) -> void:
	if m == null or not m.is_casting():
		p.map.spawn_text(p.position + Vector2(0, p.head_y - 14.0), "Gagal: target tidak merapal", Color(0.8, 0.8, 0.8))
		return
	m.interrupt_cast()
	var gain := maxi(int(ceil(m.level * 2.0 * SkillDB.level_value(sd.id, "value", lv) / 100.0)), 1)
	p.sp = mini(p.sp + gain, p.max_sp)
	_say(m, "Batal +%d SP" % gain)
	SkillFxPlayer.play(p.map, sd, ["hit", "release", "proj"], p, [m], m.cell)


static func _scry(p: Player, sd: Dictionary, m: Monster) -> void:
	if m == null:
		return
	p.message.emit("%s Lv%d  HP %d/%d  DEF %d  Elemen %s %d  Ras %s%s" % [m.display_name, m.level, m.hp, m.max_hp, m.def, ElementDB.name_of(m.def_element), m.def_element_level, m.race if m.race != "" else "-", "  (bos)" if m.boss else ""])
	_reveal_cell(p, m.cell, 2)
	SkillFxPlayer.play(p.map, sd, ["hit", "release", "proj"], p, [m], m.cell)


## Palm Snare: for a short window the first monster next to the player is caught, both are rooted
## for the lock time. Bosses cannot be caught.
static func _palm_snare(c: SkillCaster, sd: Dictionary, lv: int) -> void:
	var p := c.player
	var b := Buff.make("as_palm_snare", sd.name, {}, SkillDB.level_value(sd.id, "value", lv) / 1000.0, p, "buff")
	b.data["lock"] = SkillDB.dur_sec(sd.id, lv)
	p.add_buff(b)
	SkillFxPlayer.play(p.map, sd, ["release", "buff", "aura"], p, [p], p.cell)
	try_catch(p)


## While the Palm Snare window is open: catch the first adjacent monster.
static func try_catch(p: Player) -> void:
	var b := p.get_buff("as_palm_snare")
	if b == null:
		return
	for u in p.map.units.get_children():
		var m := u as Monster
		if m == null or m.dead or Defense.tiles_between(p, m) > 1:
			continue
		p.remove_buff("as_palm_snare")
		if m.boss:
			_say(m, "Kebal")
			return
		var lock: float = b.data.lock
		m.root(lock)
		p.root(lock)
		m.add_buff(Buff.make("as_palm_snare_lock", "Terkunci", {}, lock, p, "debuff"))
		p.add_buff(Buff.make("as_palm_snare_lock", "Terkunci", {}, lock, p, "debuff"))
		p.map.spawn_text(m.position + Vector2(0, m.head_y - 12.0), "Terkunci!", Color(1, 0.9, 0.4))
		return


# --- toggle --------------------------------------------------------------------

## Seconds between two SP drains of a switched-on toggle, 0 = none.
static func drain_seconds(id: String, lv: int) -> float:
	match id:
		"pw_dusk_burrow":
			return SkillDB.level_value(id, "value", lv)
		"fw_furnace_heart":
			return SkillDB.level_value(id, "value", lv) / 1000.0
		"sh_umbral_veil":
			return float(lv + 1)
	return 0.0


static func cast_toggle(c: SkillCaster, sd: Dictionary, skill: Dictionary) -> void:
	var p := c.player
	var id: String = sd.id
	if p.has_buff(id):
		_switch_off(p, id, "dimatikan")
		return
	var lv: int = skill.level
	var stats := SkillDB.buff_stats(id, lv)
	match id:
		"tp_bulwark_reflex":
			stats = {"block_pct": SkillDB.level_value(id, "chance", lv)}
		"tp_repelling_guard":
			stats = {"push_pct": SkillDB.level_value(id, "chance", lv), "push_tiles": SkillDB.level_value(id, "knockback", lv)}
		"tp_arrowbane_bastion":
			stats["ranged_dmg_taken_pct"] = -SkillDB.level_value(id, "value", lv)
		"sh_umbral_veil":
			stats = {"move_pct": SkillDB.level_value(id, "value", lv) - 100.0}
	var sec := SkillDB.level_value(id, "dur_ms", lv) / 1000.0
	var b := Buff.make(id, sd.name, stats, sec if sec > 0.0 else INF, p, "toggle")
	b.data["lv"] = lv
	b.data["drain_every"] = drain_seconds(id, lv)
	b.data["drain_t"] = 0.0
	p.add_buff(b)
	if id in ["pw_dusk_burrow", "sh_umbral_veil"]:
		p.add_buff(Buff.make("hidden", "Sembunyi", {}, INF, p, "toggle"))
		p.path.clear()
	if id == "fl_lie_still":
		for u in p.map.units.get_children():
			var m := u as Monster
			if m != null and m.target == p and not m.boss:
				m.target = null
				m.path.clear()
	SkillFxPlayer.play(p.map, sd, ["release", "aura", "buff"], p, [p], p.cell, 0.0)


## Per frame work of the toggles that are on: the SP drain and what switches them off.
static func tick_toggles(p: Player, delta: float) -> void:
	for id: String in p.buffs.keys():
		var b: Buff = p.buffs.get(id)
		if b == null or b.kind != "toggle" or id == "hidden":
			continue
		var every: float = b.data.get("drain_every", 0.0)
		if every > 0.0:
			b.data.drain_t += delta
			while b.data.drain_t >= every and p.has_buff(id):
				b.data.drain_t -= every
				if p.sp <= 0:
					_switch_off(p, id, "SP habis")
				else:
					p.sp -= 1
		if id == "tp_bulwark_reflex" and not p.has_gear("shield"):
			_switch_off(p, id, "perisai dilepas")
	for a in p.map.allies():
		var mark := a.get_buff("tp_vigil_tether_mark")
		if mark != null and Defense.tiles_between(p, a) > int(mark.data.get("reach", 7)) + 1:
			a.remove_buff("tp_vigil_tether_mark")
			p.message.emit("Tali Vigil Tether putus: %s terlalu jauh" % a.display_name)
	tick_sentinel(p)
	try_catch(p)


static func _switch_off(p: Player, id: String, why: String) -> void:
	p.remove_buff(id)
	if id in ["pw_dusk_burrow", "sh_umbral_veil"]:
		p.remove_buff("hidden")
	if id == "tp_bulwark_reflex":
		p.remove_buff("tp_repelling_guard")
	p.message.emit("%s berhenti (%s)" % [SkillDB.get_skill(id).name, why])


## Called when a buff left `u` (expired or removed): frees what it owned (rope, chain).
static func on_ended(u: Unit, b: Buff) -> void:
	if b == null:
		return
	for f: Variant in b.data.get("fx", []):
		if is_instance_valid(f):
			(f as SkillFx).queue_free()
	if b.id == "ol_lockstep_duel":
		var other: Variant = b.data.get("partner")
		if is_instance_valid(other) and other is Unit:
			(other as Unit).remove_buff("ol_lockstep_duel_lock")
	if b.id == "ol_lockstep_duel_lock":
		u.root(0.0)
		u._root_t = 0.0
		var other: Variant = b.data.get("partner")
		if is_instance_valid(other) and other is Unit and (other as Unit).has_buff("ol_lockstep_duel"):
			(other as Unit).remove_buff("ol_lockstep_duel")
	if b.id == "as_palm_snare_lock":
		u._root_t = 0.0
	if b.id == "sh_plague_brand":
		for f: Variant in b.data.get("fx", []):
			if is_instance_valid(f):
				(f as SkillFx).queue_free()
		if b.left <= 0.0:
			SkillZones.plague_explode(u, b)


## Weapon-bound buffs end when the weapon changes away from what the skill asked for.
static func on_weapon_changed(p: Player) -> void:
	for id in WEAPON_BOUND:
		var b := p.get_buff(id)
		if b != null and not p.weapon_type in b.data.get("weapon_req", []):
			p.remove_buff(id)
			p.message.emit("%s berhenti: senjata diganti" % b.name)


# --- reactions of buffs ------------------------------------------------------------

## Sentinel Flame bursts at the first monster that steps next to the caster.
static func tick_sentinel(p: Player) -> void:
	var b := p.get_buff("el_sentinel_flame")
	if b == null:
		return
	for u in p.map.units.get_children():
		var m := u as Monster
		if m == null or m.dead or Defense.tiles_between(p, m) > 1:
			continue
		var sd := SkillDB.get_skill("el_sentinel_flame")
		var lv: int = b.data.lv
		p.remove_buff("el_sentinel_flame")
		var prev := AudioManager.begin_skill(sd.id)
		Combat.magic(p, m, SkillDB.level_value(sd.id, "power", lv) / 100.0, "ember")
		AudioManager.end_skill(prev)
		if not m.dead:
			m.knockback(Vector2i((m.cell - p.cell).sign()), int(SkillDB.level_value(sd.id, "knockback", lv)))
		SkillFxPlayer.play(p.map, sd, ["hit", "release"], p, [m], m.cell)
		return


## Echo Quill: a normal book blow may cast a free spell from the pool for 2/3 of its SP.
static func echo_quill(p: Player, victim: Unit) -> void:
	var b := p.get_buff("lm_echo_quill")
	if b == null or p.weapon_type != "book" or randf() * 100.0 >= b.mod("autocast_pct"):
		return
	var options: Array = []
	for entry: Array in b.data.pool:
		if p.skill_level(entry[0]) > 0:
			options.append(entry)
	if options.is_empty():
		return
	var pick: Array = options[randi() % options.size()]
	var lv := mini(p.skill_level(pick[0]), int(pick[1]))
	var cost := int(ceil(SkillDB.level_value(pick[0], "sp", lv) * 2.0 / 3.0))
	if p.sp < cost:
		return
	p.sp -= cost
	p.caster.cast_free(pick[0], lv, victim)


## Asp Retort: poison hits are answered once for power% ATK; other hits may be answered by a free
## Viper Kiss Lv5, up to `count` times.
static func asp_retort(p: Player, attacker: Unit) -> void:
	var b := p.get_buff("sh_asp_retort")
	if b == null or attacker == null or attacker.dead or attacker == p:
		return
	if attacker.atk_element == "spora":
		Combat.fixed(p, attacker, int(p.atk_max * b.data.power / 100.0), "spora", "melee")
		p.remove_buff("sh_asp_retort")
	elif b.count > 0 and randf() * 100.0 < b.data.chance:
		b.count -= 1
		p.caster.cast_free("pw_viper_kiss", 5, attacker)
