class_name Combat
## Damage roll for one physical hit, simplified RO classic style (GDD bagian combat).
## - Perfect dodge (defender, LUK based) dodges first, shown as "Lucky".
## - Crit (CRIT percent) always hits, deals 1.4x and ignores DEF.
## - Hit chance = 80 + HIT (+ skill bonus) - FLEE percent, clamped 5..95.
## - Normal hit = random ATK min..max times skill multiplier, minus DEF, at least 1.
## Skills are never crits, like RO.
## Element (ElementDB) comes last: the damage after DEF is scaled by the attack element
## against the defender's element, then the result is at least 1. Neutral changes nothing.
## A skill may name its own element; without one the attacker's atk_element is used.


static func resolve(attacker: Unit, defender: Unit, atk_mult := 1.0, hit_bonus := 0, element := "", skill := false) -> void:
	if randf() * 100.0 < defender.perfect_dodge:
		defender.take_hit(attacker, 0, false, true, "Lucky")
		return
	var is_skill := skill or atk_mult != 1.0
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
	defender.take_hit(attacker, elemental_damage(attacker, defender, dmg, element), is_crit, false)


## Magic skill hit: never misses, ignores DEF, no crit. Random magic ATK min..max times atk_mult,
## then the element, at least 1. Only a perfect dodge ("Lucky") avoids it, like a physical hit.
static func magic(attacker: Unit, defender: Unit, atk_mult: float, element := "") -> void:
	if randf() * 100.0 < defender.perfect_dodge:
		defender.take_hit(attacker, 0, false, true, "Lucky")
		return
	var dmg := int(randi_range(attacker.matk_min(), attacker.matk_max()) * atk_mult)
	defender.take_hit(attacker, elemental_damage(attacker, defender, dmg, element), false, false)


## Telegraphed area skill (boss skills): no hit roll, dodge it by leaving the marked area.
## Random ATK min..max times atk_mult, minus DEF, at least 1. Never a crit.
static func area(attacker: Unit, defender: Unit, atk_mult: float) -> void:
	var dmg := int(randi_range(attacker.atk_min, attacker.atk_max) * atk_mult) - defender.def
	defender.take_hit(attacker, elemental_damage(attacker, defender, dmg, ""), false, false)


## Scales the damage by the element table and keeps the at-least-1 floor.
## Shows "Lemah!" on a weakness hit and "Tahan" on a resisted one.
static func elemental_damage(attacker: Unit, defender: Unit, dmg: int, element: String) -> int:
	var attack_element := element if element != "" else attacker.atk_element
	var mult := ElementDB.multiplier(attack_element, defender.def_element, defender.def_element_level)
	if mult != 1.0 and defender.map != null and not defender.dead:
		var text := "Lemah!" if mult > 1.0 else "Tahan"
		var color := Color(1, 0.55, 0.2) if mult > 1.0 else Color(0.7, 0.8, 1.0)
		defender.map.spawn_text(defender.position + Vector2(0, defender.head_y - 22.0), text, color, 0.9)
	return maxi(int(dmg * mult), 1)
