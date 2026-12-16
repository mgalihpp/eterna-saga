class_name SkillSteal
## The "steal" handler: Lightfinger Lift (lift one drop from a monster, once per monster, never a
## boss), Purse Shake (shake keping loose: level x 10 + DEX, once per monster, never a boss) and
## the Quickhand Habit passive that tries a lift on every normal blow (not with a bow).

const PURSE_PER_LEVEL := 10
const LIFT_ID := "pw_lightfinger_lift"


## One lift attempt. `chance` is a percent. True when something was taken.
static func lift(p: Player, m: Monster, chance: float) -> bool:
	if m == null or m.dead or m.boss or m.has_meta("lifted") or m.drops.is_empty():
		return false
	if randf() * 100.0 >= chance:
		return false
	m.set_meta("lifted", true)
	var drop: Array = m.drops[randi() % m.drops.size()]
	var item: String = drop[0]
	if p.inventory.add(item, 1):
		p.message.emit("Berhasil mencuri %s dari %s" % [ItemDB.get_item(item).name, m.display_name])
	else:
		p.map.drop_item(item, p.cell, 1)
		p.message.emit("Tas penuh: %s jatuh ke tanah" % ItemDB.get_item(item).name)
	p.map.spawn_text(m.position + Vector2(0, m.head_y - 12.0), "Dicuri!", Color(1, 0.9, 0.4))
	return true


static func cast(c: SkillCaster, sd: Dictionary, skill: Dictionary, target: Unit) -> void:
	var p := c.player
	var m := target as Monster
	if m == null or not p.is_alive_target(m):
		return
	var lv: int = skill.level
	var chance := SkillDB.level_value(sd.id, "chance", lv)
	if m.target == null:
		m.target = p
	var ok := false
	match sd.id:
		"pw_lightfinger_lift":
			ok = lift(p, m, chance + float(p.stat("dex") - SkillBuffs.dex_of(m)) / 5.0)
		"ol_purse_shake":
			ok = purse(p, m, lv, chance)
	if not ok:
		p.map.spawn_text(m.position + Vector2(0, m.head_y - 12.0), "Gagal", Color(0.8, 0.8, 0.8))
	SkillFxPlayer.play(p.map, sd, ["hit"], p, [m] if ok else [], m.cell)


## Purse Shake: keping instead of an item.
static func purse(p: Player, m: Monster, lv: int, chance: float) -> bool:
	if m.boss or m.dead or m.has_meta("shaken"):
		return false
	if randf() * 100.0 >= chance + float(p.stat("dex") - SkillBuffs.dex_of(m)) / 5.0 + float(p.stat("luk")) / 5.0:
		return false
	m.set_meta("shaken", true)
	var gain := lv * PURSE_PER_LEVEL + p.stat("dex")
	p.keping = mini(p.keping + gain, Player.MAX_KEPING)
	p.message.emit("Dapat %d keping" % gain)
	p.map.spawn_text(m.position + Vector2(0, m.head_y - 12.0), "+%d keping" % gain, Color(1, 0.9, 0.4))
	return true


## Quickhand Habit: every normal blow (not with a bow) rolls a lift.
static func quickhand(p: Player, m: Monster) -> void:
	var lv := p.skill_level("ol_quickhand_habit")
	if lv <= 0 or p.weapon_type == "bow":
		return
	lift(p, m, SkillDB.level_value("ol_quickhand_habit", "chance", lv))
