class_name Defense
## What buffs on the defender do to one incoming blow: blocks, tether redirect, damage cuts,
## shields and reflect. Combat calls these around its damage roll; nothing here rolls damage itself.
## `kind` of a blow: "melee" (attacker within 3 tiles), "ranged", "magic" or "area" (telegraphed,
## physical). Melee, ranged and area are the physical kinds.

## Tiles within which a blow counts as melee.
const MELEE_TILES := 3


static func kind_of(attacker: Unit, defender: Unit, magic: bool) -> String:
	if magic:
		return "magic"
	var d := (attacker.cell - defender.cell).abs()
	return "melee" if maxi(d.x, d.y) <= MELEE_TILES else "ranged"


static func tiles_between(a: Unit, b: Unit) -> int:
	var d := (a.cell - b.cell).abs()
	return maxi(d.x, d.y)


## A tethered friend's blow lands on the Templar who tied them, while the rope still reaches.
static func redirect_target(defender: Unit) -> Unit:
	var mark := defender.get_buff("tp_vigil_tether_mark")
	if mark == null:
		return defender
	var owner: Unit = mark.source
	if not is_instance_valid(owner) or owner.dead or owner == defender:
		return defender
	if tiles_between(owner, defender) > int(mark.data.get("reach", 7)):
		return defender
	for f: Variant in mark.data.get("fx", []):
		if is_instance_valid(f) and (f as SkillFx).is_beam():
			(f as SkillFx).flash()  # The rope lights up as it takes the blow.
	return owner


## True when a wall, a Bladecatch or a shield block swallows the blow before any roll.
## `skill` blows are never caught by Bladecatch or Bulwark Reflex (they stop weapon strikes only).
static func blocked(attacker: Unit, defender: Unit, kind: String, skill: bool) -> bool:
	if defender.map != null and defender.map.has_method("zone_blocks") and defender.map.zone_blocks(attacker, defender, kind):
		defender.map.spawn_text(defender.position + Vector2(0, defender.head_y), "Terblok", Color(0.7, 0.9, 1.0))
		AudioManager.on_block(defender)
		return true
	if skill or kind == "magic":
		return false
	var catch := defender.get_buff("wd_bladecatch_stance")
	if catch != null and kind == "melee" and _in_front(attacker, defender):
		defender.remove_buff("wd_bladecatch_stance")
		defender.map.spawn_text(defender.position + Vector2(0, defender.head_y), "Tangkis!", Color(1, 0.9, 0.4))
		AudioManager.on_block(defender)
		defender.set_meta("counter_ready", true)
		if defender is Player:
			(defender as Player).counter_strike(attacker, catch.mod("crit_on_counter_pct"))
		return true
	var reflex := defender.get_buff("tp_bulwark_reflex")
	if reflex != null and kind == "melee" and randf() * 100.0 < reflex.mod("block_pct"):
		defender.map.spawn_text(defender.position + Vector2(0, defender.head_y), "Blok", Color(0.8, 0.9, 1.0))
		AudioManager.on_block(defender)
		var guard := defender.get_buff("tp_repelling_guard")
		if guard != null and randf() * 100.0 < guard.mod("push_pct"):
			attacker.knockback((attacker.cell - defender.cell).sign(), 1)
		return true
	return false


## The attacker stands in the half of the defender's facing (within one facing step).
static func _in_front(attacker: Unit, defender: Unit) -> bool:
	var to := defender.map.cell_to_world(attacker.cell) - defender.map.cell_to_world(defender.cell)
	return absi(wrapi(SkillFx.facing_of(to) - defender.facing, -4, 4)) <= 1


## Damage after every cut, shield and brand. `element` is the blow's element id.
static func finalize(attacker: Unit, defender: Unit, dmg: int, kind: String, element := "") -> int:
	var d := float(dmg)
	var brand := defender.get_buff("or_verdict_brand")
	if brand != null:
		d *= 1.0 + brand.mod("brand_pct") / 100.0
		defender.remove_buff("or_verdict_brand")
	if kind == "magic":
		d = maxf(d - defender.mod("mdef"), 1.0)
		d *= 1.0 - clampf(defender.mod("mdef_hard"), 0.0, 100.0) / 100.0
		d = _absorb_spell(defender, d)
	else:
		d *= 1.0 - clampf(defender.mod("def_hard"), 0.0, 100.0) / 100.0
		if kind == "ranged":
			d *= 1.0 + defender.mod("ranged_dmg_taken_pct") / 100.0
		d *= 1.0 - _mana_veil(defender)
	if element == "holy":
		d *= 1.0 - clampf(defender.mod("resist_holy_pct"), 0.0, 90.0) / 100.0
	if attacker != null and attacker.race == "demon":
		d *= 1.0 - clampf(defender.mod("resist_demon_race_pct"), 0.0, 90.0) / 100.0
	if attacker != null and attacker.race == "dragon":
		d *= 1.0 - clampf(defender.mod("resist_pct_vs_dragon"), 0.0, 90.0) / 100.0
	d = _shield(defender, d)
	if d <= 0.0 and _shield_took(defender):
		return 0
	return maxi(int(d), 1)


static func _shield_took(defender: Unit) -> bool:
	return defender.has_meta("shield_took") and defender.get_meta("shield_took")


## Mana Veil: the cut shrinks as SP runs out, and every hit drains SP.
static func _mana_veil(defender: Unit) -> float:
	var pct := defender.mod("phys_reduce_pct_max")
	if pct <= 0.0 or not defender is Player:
		return 0.0
	var p := defender as Player
	var ratio := float(p.sp) / float(maxi(p.max_sp, 1))
	var tier := 0 if ratio > 0.8 else (1 if ratio > 0.6 else (2 if ratio > 0.4 else (3 if ratio > 0.2 else 4)))
	var drain: float = [3.0, 2.5, 2.0, 1.5, 1.0][tier]
	p.sp = maxi(p.sp - maxi(int(ceil(p.max_sp * drain / 100.0)), 1), 0)
	return pct / 100.0 * (5 - tier) / 5.0


## Inkwell Ward soaks magic and turns some of it into SP.
static func _absorb_spell(defender: Unit, d: float) -> float:
	var pct := defender.mod("spell_absorb_sp_pct")
	if pct <= 0.0 or not defender is Player:
		return d
	var soaked := d * clampf(pct, 0.0, 100.0) / 100.0
	var p := defender as Player
	p.sp = mini(p.sp + maxi(int(soaked / 5.0), 1), p.max_sp)
	defender.map.spawn_text(defender.position + Vector2(0, defender.head_y - 10.0), "Serap", Color(0.5, 0.7, 1.0))
	return d - soaked


## Aegis of Mercy: a shield of HP that also breaks after a number of hits.
static func _shield(defender: Unit, d: float) -> float:
	defender.set_meta("shield_took", false)
	var aegis := defender.get_buff("or_aegis_of_mercy")
	if aegis == null or d <= 0.0:
		return d
	var left: float = aegis.data.get("hp", 0.0)
	var soaked := minf(left, d)
	aegis.data.hp = left - soaked
	aegis.count -= 1
	defender.set_meta("shield_took", true)
	if aegis.data.hp <= 0.0 or aegis.count <= 0:
		defender.remove_buff("or_aegis_of_mercy")
		defender.map.spawn_text(defender.position + Vector2(0, defender.head_y - 10.0), "Perisai pecah", Color(1, 0.9, 0.6))
	return d - soaked


## Melee hits bounce back part of the damage at the attacker (Mirrored Bulwark).
static func reflect(attacker: Unit, defender: Unit, dmg: int, kind: String) -> void:
	var pct := defender.mod("melee_reflect_pct")
	if pct <= 0.0 or kind != "melee" or attacker == null or attacker.dead or attacker == defender:
		return
	var back := int(dmg * pct / 100.0)
	if back > 0:
		attacker.take_hit(defender, back, false, false, "", true)
