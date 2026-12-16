class_name SkillSummons
## The "summon" handler: the Glacier Rampart's ice blocks, the Blisterbloat orb, Sprout Sentries
## and the Vial Familiar (recasting it stores it). Each is a Summon node on the map.

const BURST_FRACTION := 0.5
const ORB_RADIUS := 3
const SENTRY_ID := "ap_sprout_sentries"


static func summons(map: MovementMap) -> Array[Summon]:
	var out: Array[Summon] = []
	for n in map.get_tree().get_nodes_in_group(Summon.GROUP):
		if n is Summon and not (n as Summon).is_queued_for_deletion():
			out.append(n)
	return out


static func problem(_c: SkillCaster, _sd: Dictionary, _lv: int) -> String:
	return ""


static func target_problem(c: SkillCaster, sd: Dictionary, skill: Dictionary, cell: Vector2i) -> String:
	if skill.target != "ground":
		return ""
	var p := c.player
	if not p.map.is_walkable(cell) and sd.id != "el_glacier_rampart":
		return "tidak bisa dipasang di sini"
	if SkillZones.blank_page_at(p.map, cell):
		return "Blank Page menahan skill tanah di sini"
	return ""


static func cast(c: SkillCaster, sd: Dictionary, skill: Dictionary, cell: Vector2i) -> void:
	var p := c.player
	var lv: int = skill.level
	match sd.id:
		"el_glacier_rampart":
			_rampart(p, sd, lv, cell)
		"ap_blisterbloat_orb":
			_orb(p, sd, lv, cell)
		"ap_sprout_sentries":
			_sentries(p, sd, lv, cell)
		"ap_vial_familiar":
			_familiar(c, sd)


static func _free_cell(p: Player, at: Vector2i) -> bool:
	if not p.map.is_walkable(at) or at == p.cell:
		return false
	for u in p.map.units.get_children():
		if u is Unit and not (u as Unit).dead and (u as Unit).cell == at:
			return false
	for s in summons(p.map):
		if s.cell == at:
			return false
	return true


static func _rampart(p: Player, sd: Dictionary, lv: int, cell: Vector2i) -> void:
	var d := Vector2(cell - p.cell)
	var perp := Vector2i(1, 0) if absf(d.y) > absf(d.x) else Vector2i(0, 1)
	var hp := SkillDB.level_value(sd.id, "value", lv)
	var sec := SkillDB.level_value(sd.id, "dur_ms", lv) / 1000.0
	var n := int(SkillDB.level_value(sd.id, "count", lv))
	var half := n / 2
	for i in range(-half, half + 1):
		var at := cell + perp * i
		if not _free_cell(p, at):
			continue
		var s := Summon.new()
		s.setup("wall", p, at, sec, hp)
		s.skill_id = sd.id
		p.map.units.add_child(s)
	SkillFxPlayer.play(p.map, sd, ["summon", "release", "zone"], p, [], cell, minf(sec, 600.0), [cell])


static func _orb(p: Player, sd: Dictionary, lv: int, cell: Vector2i) -> void:
	for s in summons(p.map):
		if s.kind == "orb" and s.owner_unit == p:
			s.end()
	var orb := Summon.new()
	var hp := SkillDB.level_value(sd.id, "value", lv)
	orb.setup("orb", p, cell, SkillDB.level_value(sd.id, "dur_ms", lv) / 1000.0, hp)
	orb.skill_id = sd.id
	p.map.units.add_child(orb)
	orb.data["fx"] = SkillFxPlayer.play(p.map, sd, ["summon", "release"], p, [], cell, 0.0)


## The orb pops: half its HP at that moment hits every monster within 3 tiles.
static func burst(orb: Summon) -> void:
	var p := orb.owner_unit
	var dmg := int(orb.hp * BURST_FRACTION)
	var hit: Array[Unit] = []
	var prev := AudioManager.begin_skill(orb.skill_id)
	for u in p.map.units.get_children():
		var m := u as Monster
		if m != null and not m.dead and maxi(absi(m.cell.x - orb.cell.x), absi(m.cell.y - orb.cell.y)) <= ORB_RADIUS:
			Combat.fixed(p, m, dmg, "", "area")
			hit.append(m)
	AudioManager.end_skill(prev)
	SkillFxPlayer.play(p.map, SkillDB.get_skill(orb.skill_id), ["hit", "release"], p, hit, orb.cell)


static func _sentries(p: Player, sd: Dictionary, lv: int, cell: Vector2i) -> void:
	for s in summons(p.map):
		if s.kind == "sentry" and s.owner_unit == p:
			s.end()
	var n := int(SkillDB.level_value(sd.id, "count", lv))
	var sec := SkillDB.level_value(sd.id, "dur_ms", lv) / 1000.0
	var power := SkillDB.level_value(sd.id, "power", lv)
	var spots: Array[Vector2i] = []
	for r in range(0, 3):
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				var at := cell + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == r and not spots.has(at) and _free_cell(p, at):
					spots.append(at)
	var made: Array[Unit] = []
	for i in mini(n, spots.size()):
		var s := Summon.new()
		s.setup("sentry", p, spots[i], sec)
		s.power = power
		s.skill_id = sd.id
		p.map.units.add_child(s)
	SkillFxPlayer.play(p.map, sd, ["summon", "release"], p, made, cell, 0.0, spots)


static func _familiar(c: SkillCaster, sd: Dictionary) -> void:
	var p := c.player
	for s in summons(p.map):
		if s.kind == "familiar" and s.owner_unit == p:
			s.end()
			p.map.spawn_text(p.position + Vector2(0, p.head_y - 12.0), "Familiar disimpan", Color(0.8, 0.7, 1))
			return
	var at := p.cell
	for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
		if _free_cell(p, p.cell + d):
			at = p.cell + d
			break
	var f := Summon.new()
	f.setup("familiar", p, at, 0.0)
	f.skill_id = sd.id
	p.map.units.add_child(f)
	c.stored_familiar = true
	SkillFxPlayer.play(p.map, sd, ["summon", "release"], p, [], at)
