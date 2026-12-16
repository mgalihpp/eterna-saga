class_name Combat
## Damage roll for one physical hit, simplified RO classic style (GDD bagian combat).
## - Perfect dodge (defender, LUK based) dodges first, shown as "Lucky".
## - Crit (CRIT percent) always hits, deals 1.4x and ignores DEF.
## - Hit chance = 80 + HIT (+ skill bonus) - FLEE percent, clamped 5..95. Buffs, debuffs and blindness
##   count (Unit.hit_now / flee_now).
## - Normal hit = random ATK min..max times skill multiplier and the ATK buffs, minus DEF, at least 1.
## Skills are never crits, like RO.
## Element (ElementDB) comes last: the damage after DEF is scaled by the attack element
## against the defender's element, then the result is at least 1. Neutral changes nothing.
## A skill may name its own element; without one the attacker's atk_element is used.
## Before and after the roll Defense deals with walls, tether redirect, blocks, shields, cuts and
## reflect, so every blow in the game (auto attack, skill, boss move, trap) goes through the same rules.

## Size penalty: an axe against a small monster does this much (Even Temper switches it off).
const AXE_SMALL_PENALTY := 0.5


static func resolve(attacker: Unit, defender: Unit, atk_mult := 1.0, hit_bonus := 0, element := "", skill := false) -> void:
	defender = Defense.redirect_target(defender)
	var kind := Defense.kind_of(attacker, defender, false)
	if Defense.blocked(attacker, defender, kind, skill or atk_mult != 1.0):
		return
	if randf() * 100.0 < defender.perfect_dodge:
		defender.take_hit(attacker, 0, false, true, "Lucky")
		return
	var is_skill := skill or atk_mult != 1.0
	var is_crit := not is_skill and randf() * 100.0 < attacker.crit + attacker.mod("crit")
	var hit_rate := clampf(80.0 + attacker.hit_now() + hit_bonus - defender.flee_now(), 5.0, 95.0)
	var pearls := attacker.pearl_damage()
	if not is_crit and randf() * 100.0 >= hit_rate:
		defender.take_hit(attacker, 0, false, true)
		if pearls > 0 and not defender.dead:
			defender.take_hit(attacker, Defense.finalize(attacker, defender, pearls, kind, ""), false, false)
		return
	var roll := attacker.atk_max if attacker.mod("weapon_roll_max") > 0.0 else randi_range(attacker.atk_min, attacker.atk_max)
	var dmg := int((roll + attacker.atk_flat_now()) * atk_mult * attacker.atk_mult_now() * attacker.size_factor(defender))
	if is_crit:
		dmg = int(dmg * 1.4)
	else:
		dmg -= defender.def_now()
	var shown := element if element != "" else attacker.atk_element
	dmg = elemental_damage(attacker, defender, dmg, element) + pearls
	dmg = int(dmg * attacker.element_boost(shown))
	dmg = Defense.finalize(attacker, defender, dmg, kind, shown)
	defender.take_hit(attacker, dmg, is_crit, false, "Miss", false, "skill" if is_skill else "")
	Defense.reflect(attacker, defender, dmg, kind)
	attacker.on_blow_landed(defender, dmg, skill or atk_mult != 1.0)


## Magic skill hit: never misses, ignores DEF, no crit. Random magic ATK min..max times atk_mult,
## then the element, at least 1. Only a perfect dodge ("Lucky") avoids it, like a physical hit.
static func magic(attacker: Unit, defender: Unit, atk_mult: float, element := "") -> void:
	defender = Defense.redirect_target(defender)
	if Defense.blocked(attacker, defender, "magic", true):
		return
	if randf() * 100.0 < defender.perfect_dodge:
		defender.take_hit(attacker, 0, false, true, "Lucky")
		return
	var dmg := int(randi_range(attacker.matk_min(), attacker.matk_max()) * atk_mult)
	dmg = elemental_damage(attacker, defender, dmg, element)
	var shown := element if element != "" else attacker.atk_element
	dmg = int(dmg * attacker.element_boost(shown))
	defender.take_hit(attacker, Defense.finalize(attacker, defender, dmg, "magic", shown), false, false, "Miss", false, "magic")


## Damage that skips the hit roll and DEF: traps, ground ticks, bombs. `amount` is already
## the full number; the element table still scales it. Magic kind goes through MDEF and absorbs.
static func fixed(attacker: Unit, defender: Unit, amount: int, element := "", kind := "area") -> void:
	if defender.dead:
		return
	var dmg := elemental_damage(attacker, defender, amount, element)
	var shown := element if element != "" else (attacker.atk_element if attacker != null else ElementDB.NEUTRAL)
	if attacker != null:
		dmg = int(dmg * attacker.element_boost(shown))
	defender.take_hit(attacker, Defense.finalize(attacker, defender, dmg, kind, shown), false, false, "Miss", false, "magic" if kind == "magic" else "")


## Telegraphed area skill (boss skills): no hit roll, dodge it by leaving the marked area.
## Random ATK min..max times atk_mult, minus DEF, at least 1. Never a crit.
static func area(attacker: Unit, defender: Unit, atk_mult: float) -> void:
	var dmg := int(randi_range(attacker.atk_min, attacker.atk_max) * atk_mult * attacker.atk_mult_now()) - defender.def_now()
	dmg = elemental_damage(attacker, defender, dmg, "")
	defender.take_hit(attacker, Defense.finalize(attacker, defender, dmg, "area", attacker.atk_element), false, false)


## Scales the damage by the element table and keeps the at-least-1 floor.
## Shows "Lemah!" on a weakness hit and "Tahan" on a resisted one.
static func elemental_damage(attacker: Unit, defender: Unit, dmg: int, element: String) -> int:
	var attack_element := element if element != "" else (attacker.atk_element if attacker != null else ElementDB.NEUTRAL)
	var mult := ElementDB.multiplier(attack_element, defender.def_element, defender.def_element_level)
	if mult != 1.0 and defender.map != null and not defender.dead:
		var text := "Lemah!" if mult > 1.0 else "Tahan"
		var color := Color(1, 0.55, 0.2) if mult > 1.0 else Color(0.7, 0.8, 1.0)
		defender.map.spawn_text(defender.position + Vector2(0, defender.head_y - 22.0), text, color, 0.9)
	return maxi(int(dmg * mult), 1)
