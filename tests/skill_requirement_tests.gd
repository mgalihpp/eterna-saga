extends RefCounted
## Skill requirements (weapon_req, weapon_forbid, gear_req) for every skill of every job, through
## the real caster: arrows taken from Kalaya count, messages name the gear and weapon in words.

const ARROW_SKILLS: Array[String] = [
	"st_twinfeather_shot", "st_scatterhail_volley", "st_tendon_pin", "st_needlewind_pierce",
	"st_rebuff_bolt", "tb_resonant_twang", "tb_lashflung_arrow", "ol_gutter_volley",
]


func run(suite) -> void:
	var p: Player = suite.player
	var saved := {
		"job": p.job, "weapon": p.weapon_type, "gear": p.gear.duplicate(), "levels": p.skill_levels.duplicate(),
		"equipment": p.equipment.duplicate(), "items": p.inventory.items.duplicate(),
	}
	p.gear.clear()
	_clear_arrows(p)
	_test_kalaya_arrows(suite, p)
	_test_gear_sweep(suite, p)
	_test_weapon_sweep(suite, p)
	_test_equipped_shield(suite, p)
	_test_toggle_off_without_gear(suite, p)
	p.job = saved.job
	p.equipment = saved.equipment
	p.inventory.items = saved.items
	p._apply_equipment()
	p.equip_weapon(saved.weapon)
	p.gear = saved.gear
	p.skill_levels = saved.levels
	p.recalc()


func _ready_to_cast(p: Player, id: String) -> void:
	p.skill_levels[id] = 1
	p.sp = p.max_sp
	p.caster.global_ms = 0.0
	Lontar.clear_cooldowns(p)


func _clear_arrows(p: Player) -> void:
	if p.inventory.count("arrow") > 0:
		p.inventory.remove("arrow", p.inventory.count("arrow"))


## The reported bug: arrows taken from Kalaya's Lontar sit in the bag and the arrow skills must see them.
func _test_kalaya_arrows(suite, p: Player) -> void:
	p.equip_weapon("dagger")
	suite.check(Lontar.set_job(p, "strider") and p.weapon_type == "bow", "req: Kalaya's job change to Strider puts a bow in hand")
	_ready_to_cast(p, "st_needlewind_pierce")
	Lontar.give_item(p, "arrow", 100)
	suite.check(p.caster.blocker("st_needlewind_pierce") == "", "req: Strider from Kalaya with Kalaya's arrows can use Needlewind Pierce")
	for id in ARROW_SKILLS:
		var sd := SkillDB.get_skill(id)
		suite.check(sd.gear_req.has("arrows"), "req: %s asks for arrows in the data" % id)
		p.job = sd.job
		p.equip_weapon(sd.weapon_req[0])
		_ready_to_cast(p, id)
		_clear_arrows(p)
		var why := p.caster.blocker(id)
		suite.check(why.contains("butuh anak panah") and not why.contains("arrows"), "req: %s without arrows says it needs anak panah (%s)" % [id, why])
		suite.check(Lontar.give_item(p, "arrow", 100), "req: Kalaya gives 100 arrows")
		suite.check(p.has_gear("arrows"), "req: arrows in the bag count as carried")
		why = p.caster.blocker(id)
		suite.check(why == "", "req: %s is usable with Kalaya's arrows in the bag (got '%s')" % [id, why])
	_clear_arrows(p)
	suite.check(not p.has_gear("arrows"), "req: an empty quiver is no arrows")
	p.set_gear("arrows", true)
	suite.check(p.has_gear("arrows"), "req: the Lontar arrows switch still counts")
	p.set_gear("arrows", false)


## Every skill with gear_req, with its weapon in hand: missing gear names the gear, present gear passes that rule.
func _test_gear_sweep(suite, p: Player) -> void:
	for id: String in SkillDB.all_ids():
		var sd := SkillDB.get_skill(id)
		if sd.gear_req.is_empty() or not sd.type in ["active", "toggle"] or SkillCaster.support_of(sd.handler) != "active":
			continue
		p.job = sd.job
		p.equip_weapon(sd.weapon_req[0] if not sd.weapon_req.is_empty() else "dagger")
		p.remove_buff(id)
		_ready_to_cast(p, id)
		for g: String in sd.gear_req:
			p.set_gear(g, false)
		_clear_arrows(p)
		var label := Player.gear_label(sd.gear_req[0])
		var why := p.caster.blocker(id)
		suite.check(why == "%s butuh %s" % [sd.name, label], "req: %s without gear says '%s butuh %s' (got '%s')" % [id, sd.name, label, why])
		for g: String in sd.gear_req:
			p.set_gear(g, true)
		why = p.caster.blocker(id)
		suite.check(not why.contains("butuh " + label), "req: %s with its gear passes the gear rule (got '%s')" % [id, why])
		for g: String in sd.gear_req:
			p.set_gear(g, false)


## Every skill with weapon_req or weapon_forbid: the wrong weapon is named in words, the right one passes.
func _test_weapon_sweep(suite, p: Player) -> void:
	for g: String in Player.GEAR_TYPES:
		p.set_gear(g, true)
	for id: String in SkillDB.all_ids():
		var sd := SkillDB.get_skill(id)
		if not sd.type in ["active", "toggle"] or SkillCaster.support_of(sd.handler) != "active":
			continue
		p.job = sd.job
		p.remove_buff(id)
		_ready_to_cast(p, id)
		if not sd.weapon_req.is_empty():
			var wrong: String = Player.WEAPON_TYPES.filter(func(w: String) -> bool: return not w in sd.weapon_req and not w in sd.weapon_forbid)[0]
			p.equip_weapon(wrong)
			var why := p.caster.blocker(id)
			suite.check(why.begins_with("%s butuh senjata: %s" % [sd.name, Player.weapon_label(sd.weapon_req)]), "req: %s with %s names the weapon it needs (got '%s')" % [id, wrong, why])
			p.equip_weapon(sd.weapon_req[0])
			why = p.caster.blocker(id)
			suite.check(not why.contains("butuh senjata") and not why.contains("butuh alat musik"), "req: %s with %s passes the weapon rule (got '%s')" % [id, sd.weapon_req[0], why])
		# A forbidden weapon outside weapon_req is already refused by the weapon_req message above.
		for w: String in sd.weapon_forbid.filter(func(f: String) -> bool: return sd.weapon_req.is_empty() or f in sd.weapon_req):
			p.equip_weapon(w)
			var why := p.caster.blocker(id)
			suite.check(why == "%s tidak bisa dengan %s" % [sd.name, Player.weapon_label([w])], "req: %s refuses %s in words (got '%s')" % [id, w, why])
	for g: String in Player.GEAR_TYPES:
		p.set_gear(g, false)


## A shield worn from the bag sets the shield gear; taking it off clears it.
func _test_equipped_shield(suite, p: Player) -> void:
	p.job = "templar"
	p.equip_weapon("sword_1h")
	_ready_to_cast(p, "tp_rampart_slam")
	suite.check(p.caster.blocker("tp_rampart_slam").contains("butuh perisai"), "req: Rampart Slam asks for a shield")
	p.unequip_slot("tangan_kanan")
	p.equip_weapon("sword_1h")
	p.inventory.add("buckler_kayu")
	suite.check(p.equip_item("buckler_kayu") and p.has_gear("shield"), "req: a worn buckler counts as a shield")
	suite.check(p.caster.blocker("tp_rampart_slam") == "", "req: Rampart Slam works with the worn buckler")
	p.unequip_slot(p.equip_slot_for("buckler_kayu"))
	suite.check(not p.has_gear("shield"), "req: taking the buckler off clears the shield")
	p.inventory.remove("buckler_kayu")


## A toggle that is on switches off even when its gear is gone.
func _test_toggle_off_without_gear(suite, p: Player) -> void:
	const ID := "tp_arrowbane_bastion"
	p.job = "templar"
	p.set_gear("shield", true)
	_ready_to_cast(p, ID)
	suite.check(p.caster.begin(ID) and p.has_buff(ID), "req: Arrowbane Bastion switches on with a shield")
	p.set_gear("shield", false)
	_ready_to_cast(p, ID)
	var why := p.caster.blocker(ID)
	suite.check(why == "", "req: Arrowbane Bastion can be switched off after the shield is gone (got '%s')" % why)
	p.remove_buff(ID)
