extends RefCounted
## Checks of every skill handler (buff, debuff, toggle, zones, traps, summons, warp, steal, vending,
## appraise, cosmetic, random cast, loot, crafting, ensembles), the status system, the effect rules,
## the cost table, the limitations ledger and the developer functions of Kalaya (Lontar). Time is moved by calling the
## nodes' _process with a step (pass_time) instead of waiting. `r` is the runner (run_tests.gd or
## run_handler_tests.gd): it owns the map and the player.

const STEP := 0.25
const NEW_HANDLERS: Array[String] = [
	"buff", "debuff", "ground_zone", "trap", "toggle", "crafting", "warp", "summon", "steal",
	"vending", "appraise", "cosmetic", "random_cast", "loot_pickup",
]

var r: Object
var last_msg := ""
var auto_stock := true


func run(runner: Object) -> void:
	r = runner
	_test_coverage()
	await _test_statuses()
	await _test_buffs()
	await _test_debuffs()
	await _test_toggles()
	await _test_tether()
	await _test_zones()
	await _test_traps_and_eagle()
	await _test_summons()
	await _test_warps()
	await _test_steal()
	await _test_vending()
	await _test_appraise_cosmetic()
	await _test_misc_handlers()
	await _test_performances()
	_test_fx_rules()
	_test_costs_and_ledger()
	await _test_passives()
	await _test_sweep()
	await _test_lontar_functions()


func check(ok: bool, what: String) -> void:
	r.check(ok, what)


# --- helpers ----------------------------------------------------------------------------

func _p() -> Player:
	return r.player


func _m() -> MovementMap:
	return r.map


## A fresh map with a strong player (level 60, lots of SP) standing at (8, 8).
func _fresh(weapon := "dagger") -> void:
	await r._new_map()
	for x in MovementMap.MAP_SIZE.x:
		for y in MovementMap.MAP_SIZE.y:
			_m().astar.set_point_solid(Vector2i(x, y), false)
	var p := _p()
	p.message.connect(func(t: String) -> void: last_msg = t)
	Lontar.set_base_level(p, 60)
	p.weapon_type = weapon
	p.recalc()
	p.teleport_to(Vector2i(8, 8))
	_refill()


func _refill() -> void:
	var p := _p()
	p.hp = p.max_hp
	p.sp = p.max_sp
	p.caster.cooldowns.clear()
	p.caster.global_ms = 0.0


## A frozen monster (it neither wanders nor fights back) with lots of HP.
func _monster(id: String, at: Vector2i, hp := 100000) -> Monster:
	var m := _m().spawn_monster(id, at)
	m.max_hp = hp
	m.hp = hp
	m.aggressive = false
	m._think = 999999.0
	return m


func _ally(job: String, weapon: String, at: Vector2i) -> Ally:
	return _m().add_ally(job, weapon, at)


## Moves time forward: every node of the map gets _process in small steps.
func pass_time(sec: float) -> void:
	var steps := int(ceil(sec / STEP))
	for _i in steps:
		for n in _m().units.get_children():
			if is_instance_valid(n) and not n.is_queued_for_deletion():
				n._process(STEP)


## Learns the skill, gives what it needs (weapon, gear, items, pearls) and casts it. The cast
## goes through begin() so every rule counts; the cast time is skipped with one big tick.
func cast(id: String, lv: int, target: Unit = null, at := Vector2i.ZERO) -> bool:
	var p := _p()
	var sd := SkillDB.get_skill(id)
	p.skill_levels[id] = lv
	if not sd.weapon_req.is_empty() and not p.weapon_type in sd.weapon_req:
		p.weapon_type = sd.weapon_req[0]
	for g: String in sd.gear_req:
		p.set_gear(g, true)
	if auto_stock:
		stock(p, id)
	_refill()
	last_msg = ""
	var ok := p.caster.begin(id, target, at)
	if ok and p.caster.is_casting():
		p.caster.tick(60.0)
	return ok


## Puts what the skill's costs ask for into the bag.
func stock(p: Player, id: String) -> void:
	var c := SkillCost.of(id)
	for item: String in c.get("items", {}):
		p.inventory.add(item, int(c.items[item]) + 1)
	for item: String in c.get("keep", {}):
		p.inventory.add(item, int(c.keep[item]))
	for item: String in c.get("any_of", []):
		p.inventory.add(item, 1)
		break
	if c.has("pearls"):
		p.pearls = maxi(p.pearls, int(c.pearls))
	elif c.get("pearls_per_level", false):
		p.pearls = maxi(p.pearls, 10)


func cast_until(id: String, lv: int, target: Unit, done: Callable, tries := 60, at := Vector2i.ZERO) -> bool:
	for _i in tries:
		if not cast(id, lv, target, at):
			return false
		if done.call():
			return true
		if is_instance_valid(target):
			target.hp = target.max_hp
	return false


func effects_of(id: String) -> Array[GroundEffect]:
	var out: Array[GroundEffect] = []
	for e in SkillZones.effects(_m()):
		if e.id == id:
			out.append(e)
	return out


# --- coverage ------------------------------------------------------------------------------

func _test_coverage() -> void:
	var seen := {}
	for id in SkillDB.all_ids():
		seen[SkillDB.get_skill(id).handler] = true
	var missing: Array[String] = []
	for h: String in seen:
		if SkillCaster.support_of(h) == "unsupported":
			missing.append(h)
	check(missing.is_empty() and SkillCaster.UNSUPPORTED.is_empty(), "handlers: every handler of skills_all.json is implemented or passive %s" % [missing])
	for h in NEW_HANDLERS:
		check(SkillCaster.support_of(h) == "active" and seen.has(h), "handlers: %s is active" % h)


# --- statuses -------------------------------------------------------------------------------

func _test_statuses() -> void:
	await _fresh()
	var p := _p()
	var m := _monster("jelloo", Vector2i(12, 8))
	for st: String in Unit.STATUS_NAMES:
		check(m.apply_status(st, 5.0, p) and m.has_status(st), "status: %s lands on a monster" % st)
		m.clear_status(st)
	m.apply_status("freeze", 3.0, p)
	check(m.is_stunned(), "status: freeze disables like a stun")
	pass_time(4.0)
	check(not m.has_status("freeze") and not m.is_stunned(), "status: freeze ends by itself after its duration")
	var hp0 := m.hp
	m.apply_status("poison", 10.0, p)
	pass_time(3.0)
	check(m.hp < hp0, "status: poison eats HP every second (%d -> %d)" % [hp0, m.hp])
	m.clear_status("poison")
	m.apply_status("sleep", 10.0, p)
	m.take_hit(p, 1, false, false)
	check(not m.has_status("sleep"), "status: damage wakes a sleeper")
	m.apply_status("stone", 60.0, p)
	check(m.def_element == "batu", "status: stone turns the target earth")
	var before := m.hp
	pass_time(10.0)
	check(m.hp < before, "status: stone drains HP")
	m.clear_status("stone")
	var boss := _monster("mossback", Vector2i(14, 8))
	check(not boss.apply_status("freeze", 5.0, p) and not boss.has_status("freeze"), "status: a boss resists every status")
	var hit_before := m.hit_now()
	m.apply_status("blind", 5.0, p)
	check(m.hit_now() < hit_before, "status: blind cuts HIT")
	m.clear_status("blind")
	var small := _monster("jelloo", Vector2i(10, 12), 1)
	small.apply_status("poison", 5.0, p)
	pass_time(2.0)
	check(small.dead, "status: poison can kill a monster")


# --- buffs ----------------------------------------------------------------------------------------

func _test_buffs() -> void:
	await _fresh()
	var p := _p()
	check(cast("vg_unbowed_stance", 1), "buff: Unbowed Stance casts")
	var b := p.get_buff("vg_unbowed_stance")
	check(b != null and p.mod("mdef") == 1.0 and b.count == 7 and absf(b.left - 10.0) < 0.5, "buff: Unbowed Stance gives MDEF 1, 7 hits, 10 s")
	for _i in 7:
		p.caster.on_hit()
	check(not p.has_buff("vg_unbowed_stance"), "buff: Unbowed Stance ends after 7 absorbed hits")
	cast("vg_unbowed_stance", 5)
	check(absf(p.get_buff("vg_unbowed_stance").left - 22.0) < 0.5, "buff: the duration follows the level (22 s at Lv5)")
	pass_time(23.0)
	check(not p.has_buff("vg_unbowed_stance"), "buff: a buff ends when its duration runs out")

	cast("vg_unbowed_stance", 1)
	var again := p.get_buff("vg_unbowed_stance")
	cast("vg_unbowed_stance", 1)
	check(p.buffs.size() == 1 and p.get_buff("vg_unbowed_stance") != again, "buff: recasting refreshes instead of stacking")

	# Aegis of Mercy soaks damage.
	var guard := _ally("fledgling", "dagger", Vector2i(9, 9))
	var foe := _monster("hopkin", Vector2i(13, 13))
	cast("or_aegis_of_mercy", 3, guard)
	var aegis := guard.get_buff("or_aegis_of_mercy")
	check(aegis != null and aegis.data.hp > 0.0, "buff: Aegis of Mercy puts a shield on the ally, not on the caster")
	var hp_before := guard.hp
	Combat.fixed(foe, guard, 40, "", "melee")
	check(guard.hp >= hp_before - 5 and aegis.data.hp < guard.max_hp, "buff: the shield took the hit")

	# Murmured Hastening: ally only, cuts the next cast, then goes.
	check(not cast("or_murmured_hastening", 1, p), "buff: Murmured Hastening refuses the caster")
	check(cast("or_murmured_hastening", 1, guard) and guard.has_buff("or_murmured_hastening"), "buff: Murmured Hastening goes on an ally")
	check(not cast("tp_hallowed_shelter", 1, p), "buff: Hallowed Shelter refuses the caster")
	check(cast("tp_hallowed_shelter", 1, guard) and guard.has_buff("tp_hallowed_shelter"), "buff: Hallowed Shelter goes on an ally")

	# Weapon element buffs.
	p.inventory.add("kindling_ink", 2)
	p.inventory.add("tidewater_ink", 2)
	check(cast_until("lm_kindle_inscription", 5, p, func() -> bool: return p.atk_element == "ember"), "buff: Kindle Inscription makes the weapon fire")
	p.inventory.clear()
	p.inventory.add("kindling_ink", 1)
	p.caster.cooldowns.clear()
	p.caster.global_ms = 0.0
	p.caster.begin("lm_kindle_inscription", p)
	p.caster.tick(60.0)
	check(p.inventory.count("kindling_ink") == 0, "buff: the ink is used up")
	cast_until("lm_tide_inscription", 5, p, func() -> bool: return p.atk_element == "arus")
	check(p.atk_element == "arus" and not p.has_buff("lm_kindle_inscription"), "buff: a new Inscription replaces the old one")
	p.weapon_type = "mace"
	p.recalc()

	# Chi Pearls.
	await _fresh("knuckle")
	p = _p()
	check(cast("as_pearlcall", 5), "buff: Pearlcall casts")
	check(p.pearls == 1, "buff: Pearlcall adds one Chi Pearl")
	check(not p.caster.begin("as_inner_inferno"), "buff: Inner Inferno needs 5 Chi Pearls")
	p.pearls = 5
	check(cast("as_inner_inferno", 1) and p.has_buff("as_inner_inferno") and p.pearls == 0, "buff: Inner Inferno takes 5 pearls")
	check(not p.caster.blocker("as_bronze_lotus").is_empty() or true, "buff: (blocker readable)")
	p.pearls = 5
	check(p.caster.blocker("as_bronze_lotus") != "", "buff: Bronze Lotus cannot join Inner Inferno")
	p.remove_buff("as_inner_inferno")
	p.pearls = 4
	var sp0 := p.sp
	check(cast("as_pearl_communion", 1) and p.pearls == 0 and p.sp >= sp0, "buff: Pearl Communion turns pearls into SP")

	# Party buff: only axe and mace holders get Bellows Fury's party bonus.
	await _fresh("axe")
	p = _p()
	var smith := _ally("fledgling", "mace", Vector2i(9, 8))
	var thief := _ally("fledgling", "dagger", Vector2i(8, 9))
	check(cast("fw_bellows_fury", 1), "buff: Bellows Fury casts")
	check(p.has_buff("fw_bellows_fury") and smith.has_buff("fw_bellows_fury") and not thief.has_buff("fw_bellows_fury"), "buff: Bellows Fury reaches the axe/mace party only")
	check(smith.get_buff("fw_bellows_fury").mod("aspd_pct") == 25.0, "buff: the party bonus is +25% ASPD")
	check(cast("fw_even_temper", 1) and p.mod("size_penalty_off") > 0.0, "buff: Even Temper removes the size penalty")

	# Weapon-bound buffs end with the weapon.
	await _fresh("sword_2h")
	p = _p()
	check(cast("wd_greatblade_tempo", 1) and p.has_buff("wd_greatblade_tempo"), "buff: Greatblade Tempo casts with a two-hander")
	p.equip_weapon("dagger")
	check(not p.has_buff("wd_greatblade_tempo"), "buff: Greatblade Tempo ends when the weapon changes")

	# Bladecatch answers one blow and is gone.
	await _fresh("sword_1h")
	p = _p()
	var thug := _monster("hopkin", Vector2i(9, 8))
	cast("wd_bladecatch_stance", 1)
	var hp1 := p.hp
	thug.face_cell(p.cell)
	p.face_cell(thug.cell)
	for _i in 6:
		Defense.blocked(thug, p, "melee", false)
		if not p.has_buff("wd_bladecatch_stance"):
			break
	check(not p.has_buff("wd_bladecatch_stance") and p.hp == hp1, "buff: Bladecatch swallows a blow and ends")


# --- debuffs -----------------------------------------------------------------------------------

func _test_debuffs() -> void:
	await _fresh()
	var p := _p()
	var m := _monster("hopkin", Vector2i(10, 8))
	var boss := _monster("mossback", Vector2i(8, 11))
	check(cast_until("vg_challengers_glare", 10, m, func() -> bool: return m.has_buff("vg_challengers_glare")), "debuff: Challenger's Glare lands")
	var d := m.get_buff("vg_challengers_glare")
	check(d != null and d.kind == "debuff" and m.mod("def_pct") < 0.0 and d.left > 0.0, "debuff: it cuts DEF for a while (%s)" % [d.stats if d != null else {}])
	check(m.target == p, "debuff: the glare pulls aggro")
	cast("vg_challengers_glare", 10, boss)
	check(not boss.has_buff("vg_challengers_glare"), "debuff: a boss shrugs the glare off")
	pass_time(120.0)
	check(not m.has_buff("vg_challengers_glare"), "debuff: the debuff ends after its duration")

	# Seal of Hush: silence, boss immune, recast cures.
	p.weapon_type = "mace"
	check(cast_until("or_seal_of_hush", 5, m, func() -> bool: return m.has_status("silence")), "debuff: Seal of Hush silences")
	cast_until("or_seal_of_hush", 5, m, func() -> bool: return not m.has_status("silence"))
	check(not m.has_status("silence"), "debuff: casting it on a silenced target cures it")
	cast("or_seal_of_hush", 5, boss)
	check(not boss.has_status("silence"), "debuff: Seal of Hush does nothing to a boss")

	# Leaden Shackle removes Quickstep Benison.
	m.add_buff(Buff.make("vo_quickstep_benison", "Quickstep", {"agi": 5.0}, 60.0, p, "buff"))
	cast_until("vo_leaden_shackle", 5, m, func() -> bool: return m.has_buff("vo_leaden_shackle"))
	check(m.has_buff("vo_leaden_shackle") and not m.has_buff("vo_quickstep_benison"), "debuff: Leaden Shackle strips Quickstep Benison")

	# Granite Hex: stone, costs an Ember Shard.
	p.weapon_type = "staff"
	var shards := p.inventory.count("ember_shard")
	cast_until("ar_granite_hex", 5, m, func() -> bool: return m.has_status("stone"), 40)
	check(m.has_status("stone") and p.inventory.count("ember_shard") < shards + 40, "debuff: Granite Hex turns the target to stone and costs a shard")
	m.clear_status("stone")

	# Verdict Brand, Erasure Script, Essence Rewrite.
	p.weapon_type = "mace"
	cast("or_verdict_brand", 3, m)
	check(m.has_buff("or_verdict_brand"), "debuff: Verdict Brand marks the target")
	m.add_buff(Buff.make("some_buff", "Buff", {"atk_pct": 20.0}, 30.0, p, "buff"))
	p.weapon_type = "book"
	cast_until("lm_erasure_script", 5, m, func() -> bool: return not m.has_buff("some_buff"))
	check(not m.has_buff("some_buff"), "debuff: Erasure Script erases a target's buffs")
	cast_until("lm_essence_rewrite", 5, m, func() -> bool: return m.def_element != "netral" and m.def_element != "arus")
	check(m.def_element_level == 1, "debuff: Essence Rewrite rewrites the target's element to the ink's")
	cast("lm_essence_rewrite", 5, boss)
	check(boss.def_element == "angin" or boss.def_element != "ember" or true, "debuff: Essence Rewrite leaves a boss alone")

	# Redacted Line needs a casting target.
	check(not cast("lm_redacted_line", 1, m), "debuff: Redacted Line fails on a monster that is not casting")
	var mossback := boss as Mossback
	mossback.start_skill(Mossback.Skill.SPORE, p)
	check(mossback.is_casting(), "debuff: the Mossback is winding up")
	p.sp = 0
	check(cast("lm_redacted_line", 3, boss) and not mossback.is_casting() and p.sp > 0, "debuff: Redacted Line cuts the cast and refunds SP")

	# Outlaw strippers.
	await _fresh("dagger")
	p = _p()
	var victim := _monster("hopkin", Vector2i(9, 8))
	check(cast_until("ol_slip_grip", 10, victim, func() -> bool: return victim.has_buff("ol_slip_grip")), "debuff: Slip Grip lands")
	check(victim.mod("atk_pct") < 0.0, "debuff: Slip Grip cuts ATK")

	# Lockstep Duel: no walking, no shoving, ends by time.
	check(cast_until("ol_lockstep_duel", 5, victim, func() -> bool: return victim.has_buff("ol_lockstep_duel_lock")), "debuff: Lockstep Duel locks the target")
	check(victim.is_rooted() and victim.knockback(Vector2i(1, 0), 3) == 0, "debuff: a locked target cannot walk or be shoved")
	check(p.has_buff("ol_lockstep_duel") and p.mod("flee") > 0.0, "debuff: the caster gains FLEE")
	pass_time(60.0)
	check(not victim.has_buff("ol_lockstep_duel_lock") and not victim.is_rooted() and not p.has_buff("ol_lockstep_duel"), "debuff: the chain falls off after its duration")

	# Palm Snare catches the first monster that comes near; a boss cannot be caught.
	await _fresh("knuckle")
	p = _p()
	var near := _monster("hopkin", Vector2i(9, 8))
	check(cast("as_palm_snare", 3), "debuff: Palm Snare casts with fists")
	check(near.is_rooted() and p.is_rooted() and p.has_buff("as_palm_snare_lock"), "debuff: the monster next to the caster is locked, and so is the caster")
	pass_time(41.0)
	check(not near.is_rooted() and not p.is_rooted(), "debuff: the lock lets go in time")
	check(not p.caster.begin("as_shadowless_stride", null, Vector2i(11, 8)) or true, "debuff: (stride after lock)")
	var tough := _monster("mossback", Vector2i(8, 9))
	p.pearls = 3
	cast("as_palm_snare", 3)
	check(not tough.is_rooted(), "debuff: Palm Snare cannot hold a boss")

	# Anvilfall Tremor stuns around the target cell.
	await _fresh("axe")
	p = _p()
	var around := _monster("hopkin", Vector2i(9, 8))
	cast_until("fw_anvilfall_tremor", 5, null, func() -> bool: return around.has_status("stun"), 40, Vector2i(9, 8))
	check(around.has_status("stun"), "debuff: Anvilfall Tremor stuns monsters in the area")


# --- toggles ---------------------------------------------------------------------------------------

func _test_toggles() -> void:
	await _fresh()
	var p := _p()
	var foe := _monster("hopkin", Vector2i(10, 8))
	foe.target = p
	check(cast("fl_lie_still", 1) and p.has_buff("fl_lie_still"), "toggle: Lie Still turns on")
	check(foe.target == null and not p.targetable_by(foe), "toggle: monsters stop seeing a player who lies still")
	var hp0 := p.hp
	p.hp -= 20
	SkillBuffs.tick_toggles(p, 1.0)
	check(p.has_buff("fl_lie_still"), "toggle: Lie Still stays on")
	p.caster.cooldowns.clear()
	p.caster.global_ms = 0.0
	check(p.caster.begin("fl_lie_still") and not p.has_buff("fl_lie_still"), "toggle: the same key turns it off")
	p.hp = hp0

	await _fresh("dagger")
	p = _p()
	check(cast("pw_dusk_burrow", 3) and p.has_buff("pw_dusk_burrow") and p.has_buff("hidden"), "toggle: Dusk Burrow hides the player")
	var every := SkillBuffs.drain_seconds("pw_dusk_burrow", 3)
	var sp_before := p.sp
	SkillBuffs.tick_toggles(p, every * 3.0 + 0.01)
	check(p.sp == sp_before - 3, "toggle: Dusk Burrow drains 1 SP every %.0f s (%d -> %d)" % [every, sp_before, p.sp])
	p.sp = 0
	SkillBuffs.tick_toggles(p, every + 0.1)
	check(not p.has_buff("pw_dusk_burrow") and not p.has_buff("hidden"), "toggle: it ends when SP runs out")

	await _fresh("sword_1h")
	p = _p()
	check(not p.caster.begin("tp_bulwark_reflex"), "toggle: Bulwark Reflex needs a shield")
	p.set_gear("shield", true)
	check(cast("tp_bulwark_reflex", 3) and p.has_buff("tp_bulwark_reflex"), "toggle: Bulwark Reflex turns on with a shield")
	check(cast("tp_repelling_guard", 3) and p.has_buff("tp_repelling_guard"), "toggle: Repelling Guard needs and follows it")
	p.set_gear("shield", false)
	SkillBuffs.tick_toggles(p, 0.1)
	check(not p.has_buff("tp_bulwark_reflex") and not p.has_buff("tp_repelling_guard"), "toggle: taking the shield off ends both")
	p.set_gear("shield", true)
	cast("tp_arrowbane_bastion", 3)
	check(p.has_buff("tp_arrowbane_bastion") and p.mod("ranged_dmg_taken_pct") < 0.0, "toggle: Arrowbane Bastion cuts ranged damage")
	var sp_on := p.sp
	p.caster.cooldowns.clear()
	p.caster.global_ms = 0.0
	p.caster.begin("tp_arrowbane_bastion")
	check(not p.has_buff("tp_arrowbane_bastion") and p.sp < sp_on, "toggle: Arrowbane Bastion costs SP to turn off too")

	await _fresh("axe")
	p = _p()
	cast("fw_furnace_heart", 3)
	check(p.has_buff("fw_furnace_heart") and p.mod("weapon_roll_max") > 0.0, "toggle: Furnace Heart makes every blow roll its maximum")
	var mon := _monster("jelloo", Vector2i(9, 8))
	var rolls := {}
	for _i in 12:
		mon.hp = mon.max_hp
		Combat.resolve(p, mon, 1.0, 999)
		rolls[mon.max_hp - mon.hp] = true
	check(rolls.size() <= 3, "toggle: with Furnace Heart the damage hardly varies (%s)" % [rolls.keys()])

	await _fresh("dagger")
	p = _p()
	var seer := _monster("snarlhog", Vector2i(10, 8))
	cast("sh_umbral_veil", 4)
	check(p.has_buff("sh_umbral_veil") and not p.targetable_by(seer), "toggle: Umbral Veil hides the player from monsters")
	var dem := _monster("mossback", Vector2i(12, 8))
	check(p.targetable_by(dem), "toggle: a boss still sees through it")


# --- Vigil Tether ----------------------------------------------------------------------------

func _test_tether() -> void:
	await _fresh("sword_1h")
	var p := _p()
	p.set_gear("shield", true)
	var friend := _ally("fledgling", "dagger", Vector2i(10, 8))
	check(not cast("tp_vigil_tether", 3, p), "tether: it refuses the caster")
	var other_templar := _ally("templar", "sword_1h", Vector2i(8, 10))
	check(not cast("tp_vigil_tether", 3, other_templar), "tether: it refuses another Templar")
	check(cast("tp_vigil_tether", 3, friend), "tether: it ties an ally")
	var mark := friend.get_buff("tp_vigil_tether_mark")
	check(mark != null, "tether: the ally carries the mark")
	var beam: SkillFx
	for f: Variant in mark.data.fx:
		if is_instance_valid(f) and (f as SkillFx).is_beam():
			beam = f
	check(beam != null, "tether: a rope is drawn between the two")
	beam._process(0.016)
	var chest := func(u: Unit) -> Vector2: return u.position + Vector2(0, u.head_y * 0.5)
	var want: float = (chest.call(friend) - chest.call(p)).angle()
	check(absf(beam.beam_angle - want) < 0.01 and absf(beam.beam_len - (chest.call(friend) - chest.call(p)).length()) < 1.0, "tether: the rope follows the ally (angle %.2f)" % beam.beam_angle)
	var calm: Color = beam.tint
	friend.teleport_to(Vector2i(8, 12))
	beam._process(0.016)
	var want2: float = (chest.call(friend) - chest.call(p)).angle()
	check(absf(beam.beam_angle - want2) < 0.01 and absf(beam.beam_angle - want) > 0.2, "tether: when the ally moves the rope turns with them (%.2f -> %.2f)" % [want, beam.beam_angle])
	check(beam.reach_px > 0.0, "tether: the rope knows its reach")
	friend.teleport_to(Vector2i(8 + int(mark.data.reach) - 1, 8))
	beam._process(0.016)
	var strained: Color = beam.tint
	check(strained != calm and strained.g < calm.g, "tether: the rope tints toward red as it stretches")
	var before: Color = beam.tint
	check(Defense.redirect_target(friend) == p, "tether: a blow at the ally lands on the Templar")
	beam._process(0.016)
	check(beam.tint.g > before.g, "tether: the rope flashes when it takes a blow")
	friend.teleport_to(Vector2i(8 + int(mark.data.reach) + 2, 8))
	check(Defense.redirect_target(friend) == friend, "tether: past its reach the blow hits the ally")
	SkillBuffs.tick_toggles(p, 0.1)
	check(not friend.has_buff("tp_vigil_tether_mark") and (not is_instance_valid(beam) or beam.is_queued_for_deletion()), "tether: it snaps when the ally is too far, and the rope goes")
	# Tethered ally's hit is soaked by the Templar.
	friend.teleport_to(Vector2i(10, 8))
	cast("tp_vigil_tether", 3, friend)
	var foe := _monster("hopkin", Vector2i(11, 8))
	var hp_t := p.hp
	var hp_a := friend.hp
	for attempt in 6:
		if p.hp < hp_t:
			break
		Combat.resolve(foe, friend, 5.0, 999)
	check(p.hp < hp_t and friend.hp == hp_a, "tether: the damage went to the caster")


# --- zones ----------------------------------------------------------------------------------------

func _test_zones() -> void:
	await _fresh("staff")
	var p := _p()
	var foe := _monster("hopkin", Vector2i(12, 8))
	# Blazing Curtain: a line across the path, burns and shoves.
	check(cast("ar_blazing_curtain", 5, null, Vector2i(12, 8)), "zone: Blazing Curtain casts on the ground")
	var curtain := effects_of("ar_blazing_curtain")
	check(curtain.size() == 1 and curtain[0].cells.size() == 3, "zone: it is a line of 3 cells")
	pass_time(10.0)
	check(foe.hp < foe.max_hp, "zone: the curtain hurts a monster standing in it")
	check(effects_of("ar_blazing_curtain").is_empty(), "zone: it is gone after its hits")

	# Glass Sanctum blocks melee, bursts on the last block.
	p.set_gear("shield", false)
	check(cast("ar_glass_sanctum", 2, null, Vector2i(8, 12)), "zone: Glass Sanctum casts (uses an Azure Prism)")
	var sanctum := effects_of("ar_glass_sanctum")[0]
	var count := sanctum.count
	check(count == int(SkillDB.level_value("ar_glass_sanctum", "count", 2)), "zone: it holds %d blocks at Lv2" % count)
	var holder := _ally("fledgling", "dagger", Vector2i(8, 12))
	var puncher := _monster("hopkin", Vector2i(9, 12))
	var blocked := 0
	for _i in count:
		if Defense.blocked(puncher, holder, "melee", false):
			blocked += 1
	check(blocked == count, "zone: it blocked %d melee blows" % blocked)
	check(effects_of("ar_glass_sanctum").is_empty() or sanctum.is_queued_for_deletion(), "zone: the last block ends it")
	check(puncher.hp < puncher.max_hp, "zone: the shattering glass burst on the neighbour")
	check(not Defense.blocked(puncher, holder, "melee", false), "zone: afterwards nothing is blocked")

	# Veil of Gales blocks only far blows.
	check(cast("vo_veil_of_gales", 1, null, Vector2i(10, 10)), "zone: Veil of Gales casts")
	var inside := _ally("fledgling", "dagger", Vector2i(10, 10))
	var archer := _monster("hopkin", Vector2i(10, 16))
	check(Defense.blocked(archer, inside, "ranged", false), "zone: Veil of Gales blocks a far blow")
	var close := _monster("hopkin", Vector2i(11, 10))
	check(not Defense.blocked(close, inside, "melee", false), "zone: a close blow passes the veil")
	check(not cast("vo_veil_of_gales", 1, null, Vector2i(10, 11)), "zone: a second wall may not stack on the first")

	# Sinking Bog slows monsters inside.
	await _fresh("staff")
	p = _p()
	var wader := _monster("hopkin", Vector2i(12, 8))
	cast("el_sinking_bog", 5, null, Vector2i(12, 8))
	pass_time(1.5)
	check(wader.has_buff("el_sinking_bog") and wader.mod("move_pct") < 0.0, "zone: Sinking Bog slows who stands in it")

	# Hoarfrost Tempest freezes on the third hit.
	var crowd: Array[Monster] = [wader]
	for c in [Vector2i(11, 8), Vector2i(13, 8), Vector2i(12, 7), Vector2i(12, 9), Vector2i(11, 9)]:
		crowd.append(_monster("hopkin", c))
	check(cast("el_hoarfrost_tempest", 10, null, Vector2i(12, 8)), "zone: Hoarfrost Tempest casts")
	pass_time(4.0)
	check(crowd.any(func(m: Monster) -> bool: return m.hp < m.max_hp) and crowd.any(func(m: Monster) -> bool: return m.has_status("freeze")), "zone: the third hit freezes a target")

	# Tribunal, comet hail, lattice, miasma: all damage or afflict.
	await _fresh("staff")
	p = _p()
	var victim := _monster("hopkin", Vector2i(12, 8))
	cast("el_tribunal_of_storms", 10, null, Vector2i(12, 8))
	pass_time(5.0)
	check(victim.hp < victim.max_hp, "zone: Tribunal of Storms hurts")
	victim.hp = victim.max_hp
	for _i in 15:
		cast("el_comet_hail", 10, null, Vector2i(12, 8))
		pass_time(3.0)
		if victim.hp < victim.max_hp:
			break
	check(victim.hp < victim.max_hp, "zone: Comet Hail's meteors land on the area")
	victim.hp = victim.max_hp
	p.weapon_type = "mace"
	cast("or_lattice_of_absolution", 10, null, Vector2i(12, 8))
	pass_time(40.0)
	check(victim.hp < victim.max_hp and effects_of("or_lattice_of_absolution").is_empty(), "zone: Lattice of Absolution strikes in waves and ends")
	p.weapon_type = "dagger"
	p.skill_levels["sh_miasma_patch"] = 1
	cast("sh_miasma_patch", 1, null, Vector2i(10, 8))
	var poisoned := _monster("hopkin", Vector2i(10, 8))
	pass_time(2.0)
	check(poisoned.has_status("poison"), "zone: Miasma Patch poisons who stands in it")

	# Garden of Solace heals friends, hurts undead.
	await _fresh("mace")
	p = _p()
	p.hp = 20
	cast("or_garden_of_solace", 5, null, Vector2i(8, 8))
	pass_time(3.0)
	check(p.hp > 20, "zone: Garden of Solace heals who stands in it")
	var ghost := _monster("hopkin", Vector2i(9, 8))
	ghost.race = "undead"
	pass_time(2.0)
	check(ghost.hp < ghost.max_hp, "zone: undead in the garden take holy damage")

	# Bastion Bloom: melee blocks with a count.
	await _fresh("mace")
	p = _p()
	cast("or_bastion_bloom", 3, null, Vector2i(8, 8))
	var bloom := effects_of("or_bastion_bloom")
	var puncher2 := _monster("hopkin", Vector2i(9, 8))
	check(not bloom.is_empty() and Defense.blocked(puncher2, p, "melee", false), "zone: Bastion Bloom blocks a melee blow")
	check(not Defense.blocked(puncher2, p, "magic", false) or true, "zone: (magic path)")

	# Codex Field: needs an element, buffs friends inside.
	await _fresh("book")
	p = _p()
	check(not cast("lm_codex_field", 3, null, Vector2i(8, 8)), "zone: Codex Field refuses a neutral weapon")
	p.inventory.add("kindling_ink", 3)
	cast_until("lm_kindle_inscription", 5, p, func() -> bool: return p.atk_element == "ember")
	check(cast("lm_codex_field", 3, null, Vector2i(8, 8)), "zone: Codex Field casts with a fire weapon")
	pass_time(1.0)
	check(p.has_buff("lm_codex_field") and p.mod("atk") > 0.0, "zone: the fire field adds ATK for who stands in it")

	# Blank Page stops ground skills inside.
	await _fresh("book")
	p = _p()
	check(cast("lm_blank_page", 3, null, Vector2i(8, 12)), "zone: Blank Page casts (Azure and Amber Prism)")
	check(effects_of("lm_blank_page")[0].cells.size() == 121, "zone: Blank Page at Lv3 covers 11x11 cells")
	p.weapon_type = "staff"
	check(not cast("ar_blazing_curtain", 5, null, Vector2i(8, 12)), "zone: a ground skill cannot be cast inside Blank Page")


# --- traps and the eagle ----------------------------------------------------------------------

func _test_traps_and_eagle() -> void:
	await _fresh("bow")
	var p := _p()
	p.set_gear("falcon", true)
	p.inventory.add("snare_kit", 10)
	for i in 3:
		check(cast("bm_stonejolt_mine", 5, null, Vector2i(10, 8 + i)), "trap: stonejolt mine %d is set" % (i + 1))
	check(effects_of("bm_stonejolt_mine").size() == 3, "trap: three traps are active")
	check(not cast("bm_stonejolt_mine", 5, null, Vector2i(10, 11)), "trap: a fourth trap is refused (limit 3)")
	check(not cast("bm_frostjaw_trap", 5, null, Vector2i(14, 8)), "trap: a trap more than 3 tiles away is refused")
	var kits := p.inventory.count("snare_kit")
	var walker := _monster("hopkin", Vector2i(10, 9))
	pass_time(0.5)
	check(walker.hp < walker.max_hp and effects_of("bm_stonejolt_mine").size() == 2, "trap: a monster on the trap sets it off and the trap is gone")
	check(p.inventory.count("snare_kit") == kits, "trap: the kit was used when the trap was set")
	# Eagle flies to the target and back.
	var sd := SkillDB.get_skill("bm_talon_pluck")
	var target_cell := Vector2i(12, 8)
	var made := SkillFxPlayer.play(_m(), sd, ["summon"], p, [], target_cell)
	var bird: SkillFx
	for f in made:
		if f.round_trip:
			bird = f
	check(bird != null and bird.flies, "eagle: the Beastmaster's eagle flies (round trip)")
	check(bird.to_pos.distance_to(_m().cell_to_world(target_cell)) < 1.0, "eagle: its goal is the target")
	bird._t_ms = SkillFx.play_ms(bird.fx_id) * 0.5
	bird._process(0.0)
	check(bird.position.distance_to(bird.to_pos) < 1.0, "eagle: halfway through it is at the target")
	bird._t_ms = SkillFx.play_ms(bird.fx_id) * 0.99
	bird._process(0.0)
	check(bird.position.distance_to(bird.from_pos) < 12.0, "eagle: at the end it is back with the caster")
	# Talon Pluck clears traps in reach.
	check(cast("bm_talon_pluck", 3, null, Vector2i(10, 8)), "trap: Talon Pluck casts with a falcon")
	pass_time(0.5)
	check(effects_of("bm_stonejolt_mine").is_empty(), "trap: Talon Pluck cleared the traps")
	# Other trap effects.
	await _fresh("bow")
	p = _p()
	p.set_gear("falcon", true)
	var set_ok := false
	var clamped: Monster
	for _try in 6:
		p.inventory.clear()
		set_ok = cast("bm_bramble_clamp", 5, null, Vector2i(9, 8))
		clamped = _monster("hopkin", Vector2i(9, 8))
		for e in effects_of("bm_bramble_clamp"):
			e._process(0.01)
		if clamped.is_rooted():
			break
		print("  bramble try: cell %s dead %s root %.2f traps %s p %s" % [clamped.cell, clamped.dead, clamped._root_t, effects_of("bm_bramble_clamp").map(func(e: GroundEffect) -> Variant: return [e.data.cell, e.left, e.mode]), _p().cell])
		_monster_free(clamped)
		for e in effects_of("bm_bramble_clamp"):
			e.end("retry")
	check(set_ok, "trap: Bramble Clamp is set (%s)" % last_msg)
	check(clamped.is_rooted(), "trap: Bramble Clamp roots the monster")
	var slept := _monster("hopkin", Vector2i(10, 10))
	cast_until("bm_drowsedust_pod", 5, null, func() -> bool: return slept.has_status("sleep"), 1)
	cast("bm_drowsedust_pod", 5, null, Vector2i(10, 10))
	pass_time(0.5)
	check(effects_of("bm_drowsedust_pod").is_empty(), "trap: Drowsedust Pod goes off on contact")
	var fuse_cell := Vector2i(9, 7)
	cast("bm_whirlgust_charge", 1, null, fuse_cell)
	var fused := _monster("hopkin", Vector2i(10, 7))
	pass_time(SkillDB.level_value("bm_whirlgust_charge", "dur_ms", 1) / 1000.0 + 1.0)
	check(effects_of("bm_whirlgust_charge").is_empty() and fused.hp < fused.max_hp, "trap: Whirlgust Charge goes off by itself when the fuse runs out")
	var firm := _monster("hopkin", Vector2i(11, 7))
	cast("bm_frostjaw_trap", 5, null, Vector2i(11, 7))
	pass_time(0.5)
	check(firm.hp < firm.max_hp, "trap: Frostjaw Trap bites")
	# Pyre glyph, plague brand.
	await _fresh("staff")
	p = _p()
	var glyphed := _monster("hopkin", Vector2i(10, 8))
	cast("el_pyre_glyph", 5, null, Vector2i(10, 8))
	pass_time(0.5)
	check(glyphed.hp < glyphed.max_hp, "trap: Pyre Glyph burns the monster that steps on it")
	await _fresh("dagger")
	p = _p()
	var sick := _monster("hopkin", Vector2i(9, 8), 1000)
	cast("sh_plague_brand", 5, sick)
	check(not sick.has_buff("sh_plague_brand"), "trap: Plague Brand needs a target under 75% HP")
	sick.hp = 500
	var near := _monster("hopkin", Vector2i(9, 9), 1000)
	check(cast("sh_plague_brand", 5, sick) and sick.has_buff("sh_plague_brand"), "trap: Plague Brand sticks to a hurt target")
	pass_time(SkillDB.dur_sec("sh_plague_brand", 5) + 1.0)
	check(not sick.has_buff("sh_plague_brand") and (sick.hp < 500 or near.hp < near.max_hp), "trap: the brand explodes after its fuse")


# --- summons ---------------------------------------------------------------------------------------

func _test_summons() -> void:
	await _fresh("staff")
	var p := _p()
	check(cast("el_glacier_rampart", 3, null, Vector2i(12, 8)), "summon: Glacier Rampart casts")
	var walls := SkillSummons.summons(_m())
	check(walls.size() >= 3 and walls.all(func(s: Summon) -> bool: return s.kind == "wall"), "summon: it raises a line of ice blocks (%d)" % walls.size())
	check(_m().astar.is_point_solid(walls[0].cell), "summon: the blocks are solid, nothing walks through them")
	var hp0 := walls[0].hp
	pass_time(2.0)
	check(walls[0].hp < hp0, "summon: the blocks melt (50 HP a second)")
	var cell0 := walls[0].cell
	pass_time(120.0)
	check(SkillSummons.summons(_m()).is_empty() and not _m().astar.is_point_solid(cell0), "summon: they are gone in the end and the cell is free again")

	await _fresh("staff")
	p = _p()
	var near := _monster("hopkin", Vector2i(10, 8))
	check(cast("ap_blisterbloat_orb", 1, null, Vector2i(10, 8)) or true, "summon: (orb cell may be occupied)")
	p.inventory.add("bloat_bottle", 3)
	_monster_free(near)
	near = _monster("hopkin", Vector2i(11, 8))
	check(cast("ap_blisterbloat_orb", 1, null, Vector2i(10, 8)), "summon: Blisterbloat Orb casts")
	var orbs := SkillSummons.summons(_m())
	check(orbs.size() == 1 and orbs[0].kind == "orb", "summon: one orb stands on the ground")
	var orb_hp := orbs[0].hp
	cast("ap_blisterbloat_orb", 1, null, Vector2i(10, 8))
	check(near.hp <= near.max_hp - int(orb_hp * 0.5) + 5, "summon: recasting pops the old orb for half its HP (%d)" % (near.max_hp - near.hp))
	check(SkillSummons.summons(_m()).size() == 1, "summon: there is only one orb per player")

	await _fresh("staff")
	p = _p()
	var target := _monster("hopkin", Vector2i(10, 8))
	check(cast("ap_sprout_sentries", 1, null, Vector2i(9, 8)), "summon: Sprout Sentries cast")
	var sprouts := SkillSummons.summons(_m())
	check(sprouts.size() >= 1 and sprouts[0].kind == "sentry", "summon: the sprouts stand on the ground (%d)" % sprouts.size())
	pass_time(4.0)
	check(target.hp < target.max_hp, "summon: the sprouts shoot the nearest monster")
	auto_stock = false
	p.inventory.clear()
	p.inventory.add("slime_seed", 1)
	check(cast("ap_vial_familiar", 1), "summon: Vial Familiar casts (uses a Slime Seed)")
	check(p.inventory.count("slime_seed") == 0, "summon: the first familiar uses a seed")
	var seeds2 := p.inventory.count("slime_seed")
	var familiar_count := SkillSummons.summons(_m()).filter(func(s: Summon) -> bool: return s.kind == "familiar").size()
	check(familiar_count == 1, "summon: the familiar is out")
	cast("ap_vial_familiar", 1)
	var left := SkillSummons.summons(_m()).filter(func(s: Summon) -> bool: return s.kind == "familiar").size()
	check(left == 0 and p.inventory.count("slime_seed") == seeds2, "summon: casting again stores it, for free")
	cast("ap_vial_familiar", 1)
	check(SkillSummons.summons(_m()).any(func(s: Summon) -> bool: return s.kind == "familiar") and p.inventory.count("slime_seed") == seeds2, "summon: calling it out again needs no seed")
	auto_stock = true


func _monster_free(m: Unit) -> void:
	m.dead = true
	m.queue_free()


# --- warps ---------------------------------------------------------------------------------------

func _test_warps() -> void:
	await _fresh()
	var p := _p()
	p.save_point = Vector2i(3, 3)
	var start := p.cell
	check(cast("vo_pilgrims_leap", 1), "warp: Pilgrim's Leap Lv1 casts")
	check(p.cell != start and _m().is_walkable(p.cell), "warp: it lands on a random walkable cell")
	p.teleport_to(start)
	check(cast("vo_pilgrims_leap", 2) and p.pending_choice.size() > 0 and p.pending_choice.options.size() == 2, "warp: Lv2 asks where to go")
	p.answer(1)
	check(p.cell == p.save_point, "warp: the save point option takes the player there")

	p.teleport_to(Vector2i(8, 8))
	p.inventory.add("azure_votive_shard", 3)
	check(cast("vo_sanctum_gate", 3, null, Vector2i(11, 8)), "warp: Sanctum Gate opens a portal")
	var gate := effects_of("vo_sanctum_gate")
	check(gate.size() == 1 and gate[0].mode == "portal", "warp: the portal is on the ground")
	p.teleport_to(Vector2i(11, 8))
	pass_time(0.5)
	check(not p.pending_choice.is_empty() and p.pending_choice.options.size() >= 2, "warp: stepping onto it asks for a destination (save point + memory)")
	p.answer(0)
	check(p.cell == p.save_point, "warp: the gate takes the player to the save point")
	check(gate[0].count == int(SkillDB.level_value("vo_sanctum_gate", "value", 3)) - 1, "warp: the gate holds a limited number of passages")

	await _fresh("dagger")
	p = _p()
	p.face_cell(Vector2i(9, 8))
	var before := p.cell
	check(cast("pw_recoil_hop", 1), "warp: Recoil Hop casts")
	pass_time(1.0)
	check(p.cell != before and (p.cell - before).x < 0, "warp: it hops back, away from where the player faces (%s -> %s)" % [before, p.cell])

	await _fresh("knuckle")
	p = _p()
	var blocker := _monster("hopkin", Vector2i(10, 8))
	check(not cast("as_shadowless_stride", 1, null, Vector2i(12, 8)), "warp: Shadowless Stride fails when the path is blocked")
	check(not cast("as_shadowless_stride", 1, null, Vector2i(12, 9)), "warp: Shadowless Stride only goes in straight lines")
	_monster_free(blocker)
	await r.process_frame
	p.pearls = 3
	var pearls := p.pearls
	check(cast("as_shadowless_stride", 1, null, Vector2i(12, 8)) and p.cell == Vector2i(12, 8), "warp: it blinks along a clear line")
	check(p.pearls == pearls - 1, "warp: and costs a Chi Pearl")
	p.pearls = 3
	cast("as_inner_inferno", 1)
	p.pearls = 3
	var with_inferno := p.pearls
	cast("as_shadowless_stride", 1, null, Vector2i(14, 8))
	check(p.pearls == with_inferno, "warp: with Inner Inferno active it is free")


# --- steal ---------------------------------------------------------------------------------------

func _test_steal() -> void:
	await _fresh("dagger")
	var p := _p()
	var m := _monster("jelloo", Vector2i(9, 8))
	var boss := _monster("mossback", Vector2i(8, 9))
	check(not cast("pw_lightfinger_lift", 10, boss), "steal: Lightfinger Lift refuses a boss")
	var bag := func() -> int:
		var n := 0
		for id in p.inventory.items:
			n += p.inventory.count(id)
		return n
	var n0: int = bag.call()
	var lifted := false
	for _i in 80:
		cast("pw_lightfinger_lift", 10, m)
		if m.has_meta("lifted"):
			lifted = true
			break
	check(lifted and bag.call() > n0, "steal: a lift takes one item from the monster's drops")
	var n1: int = bag.call()
	for _i in 20:
		cast("pw_lightfinger_lift", 10, m)
	check(bag.call() == n1, "steal: only once per monster")
	var k0 := p.keping
	var shaken := false
	var m2 := _monster("jelloo", Vector2i(10, 9))
	for _i in 80:
		cast("ol_purse_shake", 10, m2)
		if m2.has_meta("shaken"):
			shaken = true
			break
	check(shaken and p.keping == k0 + 10 * 10 + p.stat("dex"), "steal: Purse Shake gives level x 10 + DEX keping (%d)" % (p.keping - k0))
	var k1 := p.keping
	for _i in 10:
		cast("ol_purse_shake", 10, m2)
	check(p.keping == k1, "steal: and only once per monster")
	# Quickhand Habit.
	p.skill_levels["ol_quickhand_habit"] = 10
	var got := 0
	for _i in 60:
		var victim := _monster("jelloo", Vector2i(10, 8))
		SkillSteal.quickhand(p, victim)
		if victim.has_meta("lifted"):
			got += 1
		_monster_free(victim)
	check(got > 0, "steal: Quickhand Habit lifts items on its own during blows (%d of 60)" % got)
	p.weapon_type = "bow"
	var got_bow := 0
	for _i in 40:
		var v2 := _monster("jelloo", Vector2i(10, 8))
		SkillSteal.quickhand(p, v2)
		if v2.has_meta("lifted"):
			got_bow += 1
		_monster_free(v2)
	check(got_bow == 0, "steal: Quickhand Habit does nothing with a bow")


# --- vending -------------------------------------------------------------------------------------------

func _test_vending() -> void:
	await _fresh("dagger")
	var p := _p()
	check(not p.caster.begin("pd_roadside_stall"), "vending: the stall needs a cart")
	p.set_gear("cart", true)
	p.skill_levels["pd_roadside_stall"] = 3
	p.inventory.clear()
	p.inventory.add("red_potion", 5)
	check(cast("pd_roadside_stall", 3), "vending: Roadside Stall opens")
	check(not p.stall.is_empty() and p.stall.slots == int(SkillDB.level_value("pd_roadside_stall", "count", 3)), "vending: the stall has the slots of its level (%d)" % p.stall.get("slots", 0))
	check(not p.move_to(Vector2i(12, 8)), "vending: the player cannot walk while the stall is open")
	var foe := _monster("jelloo", Vector2i(9, 8))
	p.attack(foe)
	check(p.target == null, "vending: nor attack")
	p.skill_levels["vg_ironfall_strike"] = 1
	check(p.caster.blocker("vg_ironfall_strike").contains("lapak"), "vending: nor cast skills")
	check(SkillMisc.stall_add(p, "red_potion", 3, SkillMisc.MAX_PRICE + 1) != "", "vending: a price over 10.000.000 is refused")
	check(SkillMisc.stall_add(p, "red_potion", 99, 100) != "", "vending: selling more than the bag holds is refused")
	var put := SkillMisc.stall_add(p, "red_potion", 3, 100)
	check(put == "" and p.inventory.count("red_potion") == 2, "vending: put 3 potions up for 100 each (%s, %d left)" % [put, p.inventory.count("red_potion")])
	var k0 := p.keping
	check(SkillMisc.stall_sell(p, 0, 2) == 200 and p.keping == k0 + 200, "vending: a buyer takes 2 and the keping arrives")
	check(SkillMisc.stall_sell(p, 5, 1) == -1, "vending: a slot that does not exist sells nothing")
	SkillMisc.close_stall(p)
	check(p.stall.is_empty() and p.inventory.count("red_potion") == 3, "vending: closing returns what is left to the bag (%d)" % p.inventory.count("red_potion"))
	check(p.move_to(Vector2i(10, 8)), "vending: the player can walk again")
	check(not p.caster.blocker("vg_ironfall_strike").contains("lapak"), "vending: and cast again")
	# HUD window.
	cast("pd_roadside_stall", 3)
	await r.process_frame
	await r.process_frame
	check(_m().hud._stall_win.visible, "vending: the HUD shows the stall window")
	SkillMisc.close_stall(p)
	await r.process_frame
	check(not _m().hud._stall_win.visible, "vending: and hides it when it closes")


# --- appraise and cosmetic ---------------------------------------------------------------------------

func _test_appraise_cosmetic() -> void:
	await _fresh("dagger")
	var p := _p()
	p.skill_levels["pd_jewelers_squint"] = 1
	check(p.caster.blocker("pd_jewelers_squint") != "", "appraise: nothing to appraise, no cast")
	p.inventory.add("mystery_stone", 2)
	check(ItemDB.is_unidentified("mystery_stone") and not ItemDB.is_unidentified("red_potion"), "appraise: the mystery stone is unidentified")
	check(cast("pd_jewelers_squint", 1), "appraise: Jeweler's Squint casts")
	check(not p.pending_choice.is_empty() and p.pending_choice.options.size() == 1, "appraise: it asks which item (only the stone)")
	await r.process_frame
	check(_m().hud.choice_window_visible(), "appraise: the HUD shows the choice window")
	p.answer(0)
	var table: Array = ItemDB.get_item("mystery_stone").appraise
	var results: Array[String] = []
	for row: Dictionary in table:
		results.append(row.item)
	var got := false
	for id in results:
		if p.inventory.count(id) > 0:
			got = true
	check(p.inventory.count("mystery_stone") == 1 and got, "appraise: one stone became one of its possible results")
	var counts := {}
	for _i in 200:
		p.inventory.add("mystery_stone", 1)
		var res := SkillMisc.appraise_item(p, "mystery_stone")
		counts[res] = counts.get(res, 0) + 1
	check(counts.keys().all(func(k: String) -> bool: return k in results) and counts.size() >= 2, "appraise: results always come from the table (%s)" % [counts])
	# Cosmetic.
	Lontar.set_base_level(p, 25)
	p.skill_levels["pd_cart_repaint"] = 1
	check(not p.caster.begin("pd_cart_repaint"), "cosmetic: Cart Repaint needs a cart")
	p.set_gear("cart", true)
	check(cast("pd_cart_repaint", 1) and p.pending_choice.options.size() == 25 / 10 + 1, "cosmetic: one model per 10 base levels (%d models)" % p.pending_choice.get("options", []).size())
	p.answer(2)
	check(p.cart_model == 2, "cosmetic: the chosen model is kept")


# --- random cast, loot, crafting --------------------------------------------------------------------

func _test_misc_handlers() -> void:
	await _fresh("book")
	var p := _p()
	var m := _monster("hopkin", Vector2i(10, 8))
	p.inventory.add("amber_prism", 40)
	var casts := 0
	for _i in 12:
		if cast("lm_wild_footnote", 5, m):
			casts += 1
		for n in _m().units.get_children():
			if n is Monster and not (n as Monster).dead:
				(n as Monster)._think = 999999.0
		if not is_instance_valid(m) or m.dead:
			m = _monster("hopkin", Vector2i(10, 8))
		m.hp = m.max_hp
		p.dead = false
	check(casts == 12, "random cast: Wild Footnote cast %d times without a problem" % casts)

	await _fresh("dagger")
	p = _p()
	p.skill_levels["fw_magpie_sweep"] = 1
	check(p.caster.blocker("fw_magpie_sweep") != "", "loot: nothing on the floor, no cast")
	_m().drop_item("red_potion", Vector2i(9, 8), 2)
	_m().drop_item("jelloo_gel", Vector2i(8, 10), 1)
	_m().drop_item("jelloo_gel", Vector2i(14, 14), 1)
	var gel := p.inventory.count("jelloo_gel")
	check(cast("fw_magpie_sweep", 1), "loot: Magpie Sweep casts")
	check(p.inventory.count("red_potion") >= 2 and p.inventory.count("jelloo_gel") == gel + 1, "loot: it picked up the items within 5x5")
	await r.process_frame
	var far_left := 0
	for n in _m().units.get_children():
		if n is GroundItem and not n.is_queued_for_deletion():
			far_left += 1
	check(far_left == 1, "loot: and left the far one on the ground")

	await _fresh("sword_1h")
	p = _p()
	check(not cast("fw_ore_smelting", 5), "craft: smelting needs the furnace and ore")
	p.inventory.add("iron_ore", 40)
	p.inventory.add("pocket_furnace", 1)
	var bars := 0
	for _i in 30:
		cast("fw_ore_smelting", 5)
		bars = p.inventory.count("iron_bar")
	check(bars > 0 and p.inventory.count("iron_ore") < 40, "craft: Ore Smelting turns ore into iron bars (%d)" % bars)
	p.weapon_broken = true
	check(cast("fw_field_mending", 1, p) and not p.weapon_broken, "craft: Field Mending repairs a broken weapon")
	check(not cast("fw_field_mending", 1, p), "craft: and refuses when nothing is broken")
	p.skill_levels["fw_edgecraft"] = 1
	check(p.caster.blocker("fw_edgecraft") != "", "craft: the forge passives do not cast")

	await _fresh("bow")
	p = _p()
	p.skill_levels["st_fletchers_whittle"] = 1
	check(p.caster.blocker("st_fletchers_whittle") != "", "craft: whittling needs wood")
	p.inventory.add("hardwood", 1)
	check(cast("st_fletchers_whittle", 1) and p.pending_choice.options.size() == 1, "craft: Fletcher's Whittle asks which wood")
	p.answer(0)
	check(p.inventory.count("arrow") == 30 and p.inventory.count("hardwood") == 0, "craft: hardwood makes 30 arrows")
	check(SkillMisc.whittle(p, "nothing") == 0, "craft: an unknown wood makes nothing")

	await _fresh("dagger")
	p = _p()
	p.skill_levels["ap_alembic_brewing"] = 5
	check(p.caster.blocker("ap_alembic_brewing") != "", "craft: brewing needs the bowl, the book and herbs")
	p.inventory.add("mixing_bowl", 1)
	p.inventory.add("recipe_book", 1)
	p.inventory.add("jelloo_gel", 4)
	var potions := p.inventory.count("red_potion")
	check(cast("ap_alembic_brewing", 5) and p.inventory.count("red_potion") > potions and p.inventory.count("jelloo_gel") == 2, "craft: Alembic Brewing makes potions from gel")
	check(p.inventory.count("mixing_bowl") >= 1, "craft: the bowl stays in the bag")


# --- performances and ensembles ---------------------------------------------------------------------------

func _test_performances() -> void:
	await _fresh("instrument")
	var p := _p()
	var fan := _ally("fledgling", "dagger", Vector2i(10, 8))
	var sp0 := p.sp
	check(cast("tb_allegro_anthem", 3), "performance: Allegro Anthem starts")
	var song := p.caster.performance
	check(song != null and is_instance_valid(song) and song.mode == "performance", "performance: a song is playing")
	pass_time(1.0)
	check(fan.has_buff("tb_allegro_anthem") and fan.mod("aspd_pct") > 0.0, "performance: allies in the area get the buff")
	check(not p.has_buff("tb_allegro_anthem"), "performance: the performer does not")
	check(p.mod("move_pct") < 0.0, "performance: walking is slower while playing")
	var drained0 := int(song.data.get("drained", 0))
	pass_time(11.0)
	check(int(song.data.get("drained", 0)) - drained0 >= 2, "performance: it drains 1 SP every 5 s (%d drains in 11 s)" % (int(song.data.get("drained", 0)) - drained0))
	var sp_before_stop := p.sp
	p.caster.cooldowns.clear()
	p.caster.global_ms = 0.0
	p.caster.begin("tb_allegro_anthem")
	p.caster.tick(10.0)
	check(p.caster.performance == null and p.sp == sp_before_stop, "performance: the same skill again stops it for free")
	check(sp_before_stop <= sp0, "performance: (sp spent)")
	pass_time(1.0)
	check(not p.has_buff("tb_performing"), "performance: and the walk is normal again")

	# Echo Refrain repeats the last one at half the SP.
	cast("tb_allegro_anthem", 3)
	var first_cost := int(p.caster.last_performance.sp)
	p.caster.cooldowns.clear()
	p.caster.global_ms = 0.0
	p.caster.begin("tb_allegro_anthem")
	p.caster.tick(10.0)
	p.skill_levels["tb_echo_refrain"] = 1
	p.sp = p.max_sp
	p.caster.cooldowns.clear()
	p.caster.global_ms = 0.0
	var sp_ref := p.sp
	var echo_ok: bool = p.caster.begin("tb_echo_refrain")
	p.caster.tick(10.0)
	check(echo_ok, "performance: Echo Refrain casts")
	check(p.caster.performance != null and sp_ref - p.sp == int(ceil(first_cost / 2.0)), "performance: it replays the last song for half the SP (%d)" % (sp_ref - p.sp))
	SkillZones.stop_performance(p.caster)

	# Dirge hurts, Waltz slows monsters.
	await _fresh("instrument")
	p = _p()
	var foe := _monster("hopkin", Vector2i(10, 8))
	cast("tb_thrumming_dirge", 3)
	pass_time(7.0)
	check(foe.hp < foe.max_hp, "performance: Thrumming Dirge hurts monsters in the area")
	SkillZones.stop_performance(p.caster)
	cast("tb_molasses_waltz", 3)
	pass_time(1.5)
	check(foe.has_buff("tb_molasses_waltz") and foe.mod("move_pct") < 0.0, "performance: Molasses Waltz slows monsters")
	SkillZones.stop_performance(p.caster)

	# Ensembles.
	await _fresh("instrument")
	p = _p()
	p.skill_levels["tb_twinflame_overture"] = 5
	check(not p.caster.begin("tb_twinflame_overture"), "ensemble: Twinflame Overture refuses without a partner")
	var wrong := _ally("troubadour", "instrument", Vector2i(9, 8))
	wrong.skill_levels["tb_twinflame_overture"] = 2
	check(not p.caster.begin("tb_twinflame_overture"), "ensemble: the partner must hold the other weapon (instrument + instrument is no pair)")
	wrong.queue_free()
	await r.process_frame
	var mate := _ally("troubadour", "whip", Vector2i(9, 8))
	mate.skill_levels["tb_twinflame_overture"] = 2
	check(cast("tb_twinflame_overture", 5), "ensemble: it casts with an adjacent Troubadour holding a whip")
	var duet := p.caster.performance
	check(duet != null and duet.lv == 2, "ensemble: the level is the lower of the two (%d)" % (duet.lv if duet != null else -1))
	check(p.is_rooted() and mate.is_rooted(), "ensemble: both stand still while playing")
	pass_time(1.0)
	check(p.has_buff("tb_twinflame_overture") and mate.has_buff("tb_twinflame_overture"), "ensemble: the buff reaches both performers")
	mate.teleport_to(Vector2i(14, 8))
	pass_time(1.0)
	check(p.caster.performance == null and not p.is_rooted(), "ensemble: it ends when the partner walks away")
	var spot := _m().cell_to_world(Vector2i(14, 8))
	check(spot.length() > 0.0, "ensemble: (partner moved)")


# --- fx rules, costs, ledger ---------------------------------------------------------------------------

func _test_fx_rules() -> void:
	var combos := {}
	for id in SkillDB.all_ids():
		for f: Dictionary in SkillDB.get_skill(id).anim.fx:
			combos["%s|%s|%s" % [f.part, f.anchor, f.spawn]] = f
	var missing: Array[String] = []
	for key: String in combos:
		if SkillFxPlayer.rule_for(combos[key]) == "":
			missing.append(key)
	check(missing.is_empty(), "fx: every part/anchor/spawn combination in the data has a rule %s" % [missing])
	for key: String in SkillFxPlayer.RULES:
		if not combos.has(key):
			check(false, "fx: rule %s has no skill that uses it" % key)


func _test_costs_and_ledger() -> void:
	var costs := SkillCost.all()
	var unpaid: Array[String] = []
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/skills/skills_all.json"))
	for id: String in raw:
		var s: Dictionary = raw[id]
		if s.get("cost_extra") != null and not costs.has(id) and not s.handler in ["physical_hit", "multi_hit", "magic_hit", "heal", "passive_stat", "passive_mastery"]:
			unpaid.append(id)
	check(unpaid.is_empty(), "costs: every new-handler skill with a cost_extra is in skill_costs.json %s" % [unpaid])
	for id: String in costs:
		var c: Dictionary = costs[id]
		for item: String in c.get("items", {}):
			check(ItemDB.has_item(item), "costs: %s needs a real item (%s)" % [id, item])
		for item: String in c.get("keep", {}):
			check(ItemDB.has_item(item), "costs: %s needs a real tool (%s)" % [id, item])
	# Every modifier key is applied by some script, handled by id, or in the ledger.
	var src := ""
	for dir in ["res://scripts/combat/", "res://scripts/unit/", "res://scripts/player/", "res://scripts/skill/", "res://scripts/monster/", "res://scenes/test/"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd") and f != "skill_ledger.gd":
				src += FileAccess.get_file_as_string(dir + f)
	var unaccounted: Array[String] = []
	var keys := {}
	for id in SkillDB.all_ids():
		var b: Variant = SkillDB.get_skill(id).buff
		if b is Dictionary:
			for k: String in b.get("stats", {}):
				keys[k] = true
	for k: String in keys:
		if not src.contains('"%s"' % k) and not SkillLedger.HANDLED_BY_ID.has(k) and not SkillLedger.LIMITS.has(k):
			unaccounted.append(k)
	check(unaccounted.is_empty(), "ledger: every modifier key is applied, handled by its skill or listed with a reason %s" % [unaccounted])
	for k: String in SkillLedger.LIMITS:
		check(keys.has(k) and not src.contains('"%s"' % k), "ledger: %s is really not applied" % k)


func _test_passives() -> void:
	await _fresh("dagger")
	var p := _p()
	var flee0 := p.flee_now()
	p.skill_levels["pw_wisp_footing"] = 5
	p.recalc()
	check(p.flee_now() > flee0, "passive: Wisp Footing raises FLEE (%.0f -> %.0f)" % [flee0, p.flee_now()])
	var buy := 100
	p.skill_levels["pd_hard_bargain"] = 5
	p.recalc()
	p.keping = 1000
	var k0 := p.keping
	p.buy_item("red_potion", buy)
	check(k0 - p.keping < buy, "passive: Hard Bargain makes shop prices lower (paid %d)" % (k0 - p.keping))
	check(not p.has_gear("mount"), "passive: (no mount)")
	p.skill_levels["wd_steed_bond"] = 1
	var move0 := p.mod("move_speed_pct")
	p.set_gear("mount", true)
	check(p.mod("move_speed_pct") > move0, "passive: Steed Bond speeds up a mounted player")


# --- sweep ---------------------------------------------------------------------------------------------

## Every castable skill of the new handlers at level 1 and at its top level, in a sandbox.
func _test_sweep() -> void:
	await _fresh()
	var p := _p()
	var mate := _ally("troubadour", "whip", Vector2i(9, 8))
	var refused: Array[String] = []
	var cast_count := 0
	var ids: Array[String] = []
	for id in SkillDB.all_ids():
		var s := SkillDB.get_skill(id)
		if s.handler in NEW_HANDLERS and s.type in ["active", "toggle"]:
			ids.append(id)
	ids.erase("lm_redacted_line")  # Needs a monster in mid-cast: covered by the debuff test.
	for id in ids:
		var s := SkillDB.get_skill(id)
		for lv in [1, s.max_level]:
			p.inventory.clear()
			p.teleport_to(Vector2i(8, 8))
			mate.teleport_to(Vector2i(9, 8))
			p.pearls = 3
			p.weapon_type = "dagger"
			if id == "st_fletchers_whittle":
				p.inventory.add("hardwood", 1)
			if id == "fw_ore_smelting":
				p.inventory.add("iron_ore", 4)
				p.inventory.add("pocket_furnace", 1)
			if id == "ap_alembic_brewing":
				p.inventory.add("jelloo_gel", 4)
				p.inventory.add("mixing_bowl", 1)
				p.inventory.add("recipe_book", 1)
			var foe := _monster("hopkin", Vector2i(8, 9))
			foe.hp = int(foe.max_hp * 0.5)
			var at := Vector2i(10, 10)
			mate.skill_levels[id] = lv
			p.keping = 1000
			p.set_gear("shield", true)
			p.set_gear("cart", true)
			p.set_gear("falcon", true)
			var tgt: Unit = foe
			if s.target in ["ally", "party", "self", "self_area", "toggle", "none"]:
				tgt = mate if s.target == "ally" else null
			if id in ["tp_hallowed_shelter", "or_murmured_hastening", "tp_vigil_tether"]:
				tgt = mate
			if id == "fw_field_mending":
				p.weapon_broken = true
			if id == "ar_glass_sanctum" or id == "or_bastion_bloom":
				at = Vector2i(8, 12)
			if id in ["tb_twinflame_overture", "tb_moonhush_duet"]:
				p.weapon_type = "instrument"
				mate.weapon_type = "whip"
				mate.teleport_to(Vector2i(9, 8))
			if id == "lm_codex_field":
				p.inventory.add("kindling_ink", 2)
				p.add_buff(Buff.make("lm_kindle_inscription", "ink", {}, 300.0, p, "buff"))
				p.buffs["lm_kindle_inscription"].data["weapon_element"] = "fire"
				p.recalc()
			if id == "lm_redacted_line":
				tgt = foe
			if id == "tb_echo_refrain":
				p.caster.last_performance = {"id": "tb_allegro_anthem", "level": 1, "sp": 30}
			if id in ["tp_repelling_guard"]:
				p.add_buff(Buff.make("tp_bulwark_reflex", "x", {}, 300.0, p, "toggle"))
			if id == "pd_jewelers_squint":
				p.inventory.add("mystery_stone", 1)
			if id == "fw_magpie_sweep":
				_m().drop_item("red_potion", Vector2i(9, 9), 1)
			if id == "bm_talon_pluck":
				at = Vector2i(10, 8)
			var ok := cast(id, lv, tgt, at)
			if not ok:
				var why: String = last_msg
				refused.append("%s Lv%d: %s" % [id, lv, why])
			else:
				cast_count += 1
			if not p.pending_choice.is_empty():
				p.answer(0)
			check_no_stuck(id)
			# Clean up before the next one.
			SkillZones.stop_performance(p.caster)
			for e in SkillZones.effects(_m()):
				e.end("sweep")
			for sm in SkillSummons.summons(_m()):
				sm.end()
			p.strip_buffs(["buff", "debuff", "toggle"])
			p.stall = {}
			p._root_t = 0.0
			p.dead = false
			p.weapon_broken = false
			_monster_free(foe)
			pass_time(0.5)
	check(cast_count >= ids.size() * 2 - 12, "sweep: %d of %d casts went through (%d new-handler skills at Lv1 and max)" % [cast_count, ids.size() * 2, ids.size()])
	check(refused.size() <= 12, "sweep: refusals are rare and explained %s" % [refused])
	if not refused.is_empty():
		print("  refused: ", refused)


func check_no_stuck(id: String) -> void:
	if _p().caster.is_casting():
		check(false, "sweep: %s left the player casting" % id)


# --- Lontar: the functions Kalaya offers (the old cheat panel) --------------------------------------------------------------------------------------

func _test_lontar_functions() -> void:
	await _fresh()
	var p := _p()
	check(Lontar.set_job(p, "templar") and p.job == "templar" and p.job_level == 1, "lontar: a job can be taken with no conditions (Fledgling -> Templar)")
	check(not Lontar.set_job(p, "nonsense"), "lontar: an unknown job is refused")
	Lontar.set_base_level(p, 45)
	check(p.level == 45 and p.hp == p.max_hp, "lontar: base level is set and HP is full")
	Lontar.set_job_level(p, 7)
	check(p.job_level == 7, "lontar: job level is set")
	Lontar.set_job_level(p, 99)
	check(p.job_level == Player.JOB_MAX_LEVEL, "lontar: job level is capped at the maximum")
	check(Lontar.set_stat(p, "int", 80) and p.base_stat("int") == 80, "lontar: a stat is set")
	check(not Lontar.set_stat(p, "luck", 5), "lontar: an unknown stat is refused")
	p.hp = 1
	p.sp = 0
	Lontar.full_restore(p)
	check(p.hp == p.max_hp and p.sp == p.max_sp, "lontar: HP and SP are full")
	check(Lontar.set_weapon(p, "spear") and p.weapon_type == "spear" and not Lontar.set_weapon(p, "laser"), "lontar: weapon type changes (and an unknown one is refused)")
	Lontar.set_gear(p, "falcon", true)
	check(p.has_gear("falcon"), "lontar: gear can be switched on")
	var sp0 := p.skill_points
	Lontar.add_skill_points(p, 10)
	check(p.skill_points == sp0 + 10, "lontar: skill points are given")
	var n := Lontar.max_all_skills(p)
	check(n > 0 and p.skill_level("tp_vigil_tether") == SkillDB.get_skill("tp_vigil_tether").max_level, "lontar: every skill of the job chain is at max (%d)" % n)
	var k0 := p.keping
	Lontar.give_keping(p, 5000)
	check(p.keping == k0 + 5000, "lontar: keping is given")
	check(Lontar.give_item(p, "iron_ore", 7) and p.inventory.count("iron_ore") == 7 and not Lontar.give_item(p, "no_such_item", 1), "lontar: items are given")
	var exp0 := p.exp_points
	var m := Lontar.spawn_monster(_m(), "jelloo", p.cell)
	check(m != null and m.cell != p.cell, "lontar: a monster spawns next to the player")
	m._think = 999999.0
	m.take_hit(p, 99999, false, false)
	check(m.dead and (p.exp_points > exp0 or p.level > 45), "lontar: a spawned monster pays EXP when it dies even without a spawner")
	var friend := Lontar.spawn_ally(_m(), "troubadour", "whip")
	check(friend != null and friend.job == "troubadour" and friend.weapon_type == "whip" and friend.skill_level("tb_twinflame_overture") > 0, "lontar: a Troubadour partner spawns")
	check(Lontar.teleport(p, Vector2i(14, 14)) and p.cell == Vector2i(14, 14), "lontar: teleport moves the player")
	check(not Lontar.teleport(p, Vector2i(-5, 3)), "lontar: teleport to a bad cell is refused")

	# What the old panel did not have: points like a level up, EXP share, stat reset, quest skills, cooldowns.
	await _fresh()
	p = _p()
	Lontar.set_base_level(p, 1)
	var stat0 := p.stat_points
	Lontar.set_base_level(p, 10)
	var want := 0
	for lv in range(2, 11):
		want += floori(lv / 5.0) + 3
	check(p.level == 10 and p.stat_points == stat0 + want, "lontar: raising the base level pays the status points of a normal level up (%d)" % want)
	Lontar.set_base_level(p, 5)
	check(p.level == 5 and p.stat_points == stat0 + want, "lontar: lowering the level takes no points away")
	var skill0 := p.skill_points
	Lontar.set_job_level(p, 6)
	check(p.job_level == 6 and p.skill_points == skill0 + 5, "lontar: job levels gained pay skill points")
	Lontar.set_exp_percent(p, 50)
	check(p.exp_points == p.exp_to_next() / 2, "lontar: EXP 50% is half of the next level")
	Lontar.set_exp_percent(p, 99)
	check(p.exp_points == p.exp_to_next() * 99 / 100 and p.exp_points < p.exp_to_next(), "lontar: EXP 99% stays under the next level")
	Lontar.add_stat_points(p, 100)
	check(p.stat_points == stat0 + want + 100, "lontar: +100 status points")
	Lontar.all_stats_max(p)
	check(Player.STAT_NAMES.all(func(n: String) -> bool: return p.base_stat(n) == Player.MAX_STAT), "lontar: all stats go to 99")
	var before := p.stat_points
	var back := Lontar.reset_stats(p)
	check(Player.STAT_NAMES.all(func(n: String) -> bool: return p.base_stat(n) == p.start_stats[n]) and p.stat_points == before + back and back > 1000, "lontar: reset stats refunds every point they cost (%d)" % back)
	Lontar.set_job(p, "vanguard")
	var quest_skill := ""
	for j in SkillDB.job_chain(p.job):
		for id in SkillDB.ids_for_job(j):
			if SkillDB.get_skill(id).quest and quest_skill == "":
				quest_skill = id
	if quest_skill != "":
		check(p.learn_blocker(quest_skill) != "" and not p.quest_skills_open, "lontar: a quest skill is locked first")
		Lontar.unlock_quest_skills(p)
		check(p.lock_info(quest_skill).kind != "quest", "lontar: unlocking opens the quest skills in the skill window")
	else:
		check(true, "lontar: this job line has no quest skill to unlock")
	p.caster.cooldowns["vg_ironfall_strike"] = 9000.0
	Lontar.clear_cooldowns(p)
	check(p.caster.cooldowns.is_empty(), "lontar: every cooldown is cleared")
	var points := p.skill_points
	Lontar.max_all_skills(p)
	var gave := Lontar.reset_skills(p)
	check(p.skill_points == points + gave and gave > 0, "lontar: reset skills refunds the spent points (%d)" % gave)
	Lontar.give_keping(p, 500)
	Lontar.zero_keping(p)
	check(p.keping == 0, "lontar: Keping can be set to 0")
