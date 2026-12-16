class_name Combat
## Damage roll for one physical hit, simplified RO classic style (GDD bagian combat).
## - Perfect dodge (defender, LUK based) dodges first, shown as "Lucky".
## - Crit (CRIT percent) always hits, deals 1.4x and ignores DEF.
## - Hit chance = 80 + HIT (+ skill bonus) - FLEE percent, clamped 5..95.
## - Normal hit = random ATK min..max times skill multiplier, minus DEF, at least 1.
## Skills are never crits, like RO.


static func resolve(attacker: Unit, defender: Unit, atk_mult := 1.0, hit_bonus := 0) -> void:
	if randf() * 100.0 < defender.perfect_dodge:
		defender.take_hit(attacker, 0, false, true, "Lucky")
		return
	var is_skill := atk_mult != 1.0
	var is_crit := not is_skill and randf() * 100.0 < attacker.crit
	var hit_rate := clampf(80.0 + attacker.hit + hit_bonus - defender.flee, 5.0, 95.0)
	if not is_crit and randf() * 100.0 >= hit_rate:
		defender.take_hit(attacker, 0, false, true)
		return
	var dmg := int(randi_range(attacker.atk_min, attacker.atk_max) * atk_mult)
	if is_crit:
		dmg = int(dmg * 1.4)
	else:
		dmg -= defender.def
	defender.take_hit(attacker, maxi(dmg, 1), is_crit, false)


## Telegraphed area skill (boss skills): no hit roll, dodge it by leaving the marked area.
## Random ATK min..max times atk_mult, minus DEF, at least 1. Never a crit.
static func area(attacker: Unit, defender: Unit, atk_mult: float) -> void:
	var dmg := int(randi_range(attacker.atk_min, attacker.atk_max) * atk_mult) - defender.def
	defender.take_hit(attacker, maxi(dmg, 1), false, false)
