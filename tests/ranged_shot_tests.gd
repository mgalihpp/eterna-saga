extends RefCounted
## Job weapons on a job change, and the shot a ranged basic attack throws: it flies, follows a moving
## monster, and the damage comes out when it lands.


func run(t: SceneTree, suite) -> void:
	var p: Player = suite.player
	var saved := {"job": p.job, "weapon": p.weapon_type, "eq": p.equipment.duplicate(), "bag": p.inventory.items.duplicate()}
	_test_job_weapons(suite, p)
	await _test_flight(t, suite, p)
	await _test_attack(t, suite, p)
	_test_release_data(suite)
	await _test_release_timing(t, suite, p)
	await _test_release_hands(t, suite, p)
	await _test_dead_target(t, suite, p)
	p.job = saved.job
	p.weapon_type = saved.weapon
	p.equipment = saved.eq
	p.inventory.items = saved.bag
	p._apply_equipment()
	p.teleport_to(p.cell)


func _reset(p: Player, job: String, start := "dagger") -> void:
	p.equipment = {}
	p.inventory.items = {}
	p._bare_weapon = {}
	p.weapon_type = start
	p.weapon_atk = 17
	p.job = job
	p._apply_equipment()


func _test_job_weapons(suite, p: Player) -> void:
	for job: String in Player.JOB_WEAPON:
		var id: String = Player.JOB_WEAPON[job][0]
		var types: Array = Player.JOB_WEAPON[job][1]
		suite.check(ItemDB.has_item(id) and ItemDB.get_item(id).weapon_type in types, "job weapon: %s's %s is an item of a type that job uses" % [job, id])
		var start := "dagger"
		for w in ["dagger", "book", "knuckle"]:
			if not w in types:
				start = w
				break
		_reset(p, job, start)
		suite.check(p.equip_job_weapon(), "job weapon: %s picks up its weapon" % job)
		suite.check(p.equipment.get("tangan_kanan", "") == id and p.weapon_type in types, "job weapon: %s holds %s (%s)" % [job, id, p.weapon_type])
		var held := p.inventory.count(id)
		suite.check(not p.equip_job_weapon() and p.inventory.count(id) == held and p.equipment.get("tangan_kanan", "") == id, "job weapon: %s does not take a second weapon" % job)
	# The old weapon is kept, a second-hand item makes room for a two-handed weapon.
	_reset(p, "vanguard")
	p.inventory.add("pedang_pejuang")
	p.inventory.add("buckler_kayu")
	p.equip_item("pedang_pejuang")
	p.equip_item("buckler_kayu")
	p.job = "strider"
	suite.check(p.equip_job_weapon() and p.weapon_type == "bow", "job weapon: a sword and shield user becomes an Archer with a bow")
	suite.check(p.inventory.count("pedang_pejuang") == 1 and p.inventory.count("buckler_kayu") == 1, "job weapon: the old sword and shield wait in the bag")
	_reset(p, "fledgling")
	suite.check(not p.equip_job_weapon() and p.weapon_type == "dagger", "job weapon: a Fledgling keeps the starting blade")


func _target(suite, p: Player, tiles: Vector2i) -> Monster:
	var m := MonsterSpawner.make("jelloo")
	m.hp = 99999
	m.max_hp = 99999
	m.leash = 0
	suite.map.add_unit(m, p.cell + tiles)
	m.home = m.cell
	m.process_mode = Node.PROCESS_MODE_DISABLED
	return m


func _shots(suite) -> Array:
	return suite.map.get_children().filter(func(n: Node) -> bool: return n is BasicShot)


func _test_flight(t: SceneTree, suite, p: Player) -> void:
	for kind in BasicShot.KINDS:
		var m := _target(suite, p, Vector2i(5, 2))
		var landed := [false]
		var shot := BasicShot.fire(kind, p, m, func() -> void: landed[0] = true)
		await t.process_frame
		suite.check(not landed[0] and is_instance_valid(shot), "shot %s: still flying after one frame, nothing landed yet" % kind)
		# The monster steps away mid-flight; the shot goes to where it is now.
		m.teleport_to(m.cell + Vector2i(2, 0))
		for i in 240:
			await t.process_frame
			if landed[0]:
				break
		var gap := shot.position.distance_to(BasicShot.chest(m)) if kind != "lash" else 0.0
		suite.check(landed[0] and gap < 12.0, "shot %s: follows the monster and lands on it (gap %.1f px)" % [kind, gap])
		await t.create_timer(0.3).timeout
		suite.check(not is_instance_valid(shot), "shot %s: disappears after landing" % kind)
		m.free()


func _test_attack(t: SceneTree, suite, p: Player) -> void:
	var cases := [["strider", "bow", "arrow"], ["strider", "dagger", "arrow"], ["elementalist", "staff", "orb"], ["loremaster", "book", "book"], ["troubadour", "instrument", "wave"], ["troubadour", "whip", "lash"], ["vanguard", "sword_1h", ""]]
	for c in cases:
		_reset(p, c[0])
		p.weapon_type = c[1]
		p.hp = p.max_hp
		suite.check(p.shot_kind() == c[2], "shot kind: %s with %s throws '%s'" % [c[0], c[1], c[2]])
		var m := _target(suite, p, Vector2i(4, 0))
		p.attack(m)
		var saw_flight := false
		var hp_at_flight := -1
		for i in 600:
			await t.process_frame
			if not _shots(suite).is_empty():
				saw_flight = true
				hp_at_flight = m.hp
				break
			if m.hp < 99999:
				break
		if c[2] == "":
			suite.check(not saw_flight, "shot: a %s melee attack throws nothing" % c[0])
		else:
			suite.check(saw_flight and hp_at_flight == 99999, "shot: %s's %s attack flies first, damage waits for the landing" % [c[0], c[1]])
			var landed := false
			for i in 600:
				await t.process_frame
				var s := _shots(suite)
				if s.is_empty() or (s[0] as BasicShot).arrived:
					landed = true
					break
			suite.check(landed, "shot: %s's %s shot lands" % [c[0], c[1]])
		p.target = null
		for s in _shots(suite):
			s.queue_free()
		m.free()
		await t.process_frame


func _test_release_data(suite) -> void:
	var d := AttackRelease.data()
	for kind in BasicShot.KINDS:
		var hands: Array = d.hands.get(kind, [])
		suite.check(hands.size() == 8 and AttackRelease.release_frame(kind) in range(int(d.frames)), "release data: %s has a release frame and 8 hands" % kind)
	suite.check(is_equal_approx(AttackRelease.speed(720.0), 1.0) and is_equal_approx(AttackRelease.speed(360.0), 2.0) and is_equal_approx(AttackRelease.speed(3000.0), 1.0), "release data: the sheet plays faster for a fast attack, never slower than drawn")
	suite.check(AttackRelease.release_frame("arrow") > AttackRelease.release_frame("orb"), "release data: the arrow leaves on the draw release, later than a staff swing")


## Starts a swing at a monster `tiles` away and returns {"shot", "ms" real ms until it left, "sheet" sheet ms at release}.
func _swing(t: SceneTree, suite, p: Player, job: String, weapon: String, tiles: Vector2i, delay_ms := 0.0) -> Dictionary:
	_reset(p, job)
	p.weapon_type = weapon
	if delay_ms > 0.0:
		p.attack_delay_ms = delay_ms
	var m := _target(suite, p, tiles)
	var start := Time.get_ticks_msec()
	p.attack(m)
	var out := {"shot": null, "ms": -1.0, "sheet": -1.0, "monster": m}
	for i in 600:
		await t.process_frame
		var s := _shots(suite)
		if not s.is_empty():
			out.shot = s[0]
			out.ms = float(Time.get_ticks_msec() - start)
			out.sheet = p._anim_ms
			break
	return out


func _clean(suite, out: Dictionary, p: Player) -> void:
	p.target = null
	for s in _shots(suite):
		s.queue_free()
	if is_instance_valid(out.monster):
		out.monster.free()


func _test_release_timing(t: SceneTree, suite, p: Player) -> void:
	var base := p.attack_delay_ms
	for c in [["strider", "bow", "arrow"], ["elementalist", "staff", "orb"], ["troubadour", "instrument", "wave"]]:
		var out: Dictionary = await _swing(t, suite, p, c[0], c[1], Vector2i(4, 0))
		var want := AttackRelease.release_ms(c[2])
		suite.check(out.shot != null and out.sheet >= want and out.sheet < want + 130.0, "release: %s's %s leaves on frame %d (sheet %.0f ms, want %.0f)" % [c[0], c[1], AttackRelease.release_frame(c[2]), out.sheet, want])
		_clean(suite, out, p)
		await t.create_timer(1.2).timeout
	var slow: Dictionary = await _swing(t, suite, p, "strider", "bow", Vector2i(4, 0), 1000.0)
	var slow_ms: float = slow.ms
	var slow_ok: bool = slow.shot != null
	_clean(suite, slow, p)
	await t.create_timer(1.5).timeout
	var fast: Dictionary = await _swing(t, suite, p, "strider", "bow", Vector2i(4, 0), 360.0)
	suite.check(slow_ok and fast.shot != null and fast.ms < slow_ms - 150.0, "release: a faster attack lets the arrow go sooner (%.0f ms against %.0f ms)" % [fast.ms, slow_ms])
	suite.check(fast.shot != null and p._anim_speed >= 1.9, "release: the attack sheet plays %.1fx at 360 ms" % p._anim_speed)
	_clean(suite, fast, p)
	p.attack_delay_ms = base


func _test_release_hands(t: SceneTree, suite, p: Player) -> void:
	var offs := [Vector2i(0, 4), Vector2i(-3, 3), Vector2i(-4, 0), Vector2i(-3, -3), Vector2i(0, -4), Vector2i(3, -3), Vector2i(4, 0), Vector2i(3, 3)]
	for off in offs:
		var out: Dictionary = await _swing(t, suite, p, "strider", "bow", off)
		var world: Vector2 = suite.map.cell_to_world(p.cell + off) - suite.map.cell_to_world(p.cell)
		var want_facing := SkillFx.facing_of(world)
		var shot: BasicShot = out.shot
		suite.check(shot != null and p.facing == want_facing, "hands: the archer faces the monster at %s (facing %d)" % [off, p.facing])
		suite.check(shot != null and shot.origin_off == AttackRelease.hand("arrow", p.facing) and shot.origin_off != Vector2(0, p.head_y * 0.5), "hands: the arrow leaves from the bow hand of facing %d, not the body centre" % p.facing)
		_clean(suite, out, p)
		await t.create_timer(1.0).timeout


## A target that dies to an earlier arrow takes no more: no new arrow leaves, the one in flight vanishes,
## and the archer goes straight on to the next monster.
func _test_dead_target(t: SceneTree, suite, p: Player) -> void:
	# An arrow already flying disappears when its target dies, and deals nothing.
	_reset(p, "strider")
	var m := _target(suite, p, Vector2i(5, 0))
	var landed := [false]
	var shot := BasicShot.fire("arrow", p, m, func() -> void: landed[0] = true)
	await t.process_frame
	m.dead = true
	await t.process_frame
	await t.process_frame
	suite.check(not landed[0] and not is_instance_valid(shot), "dead target: an arrow in flight vanishes when its target dies")
	m.dead = false
	m.free()

	# A swing already drawn does not let go at a corpse, and the next monster is shot at once.
	_reset(p, "strider")
	p.weapon_type = "bow"
	p.attack_delay_ms = 380.0
	var first := _target(suite, p, Vector2i(4, 0))
	var second := _target(suite, p, Vector2i(4, 1))
	p.attack(first)
	for i in 600:
		await t.process_frame
		if p._anim == "atk" and not p._pending_shot.is_empty():
			break
	suite.check(not p._pending_shot.is_empty(), "dead target: the swing is drawn and waiting for its release frame")
	first.dead = true
	await t.process_frame
	await t.process_frame
	suite.check(p._pending_shot.is_empty() and _shots(suite).is_empty(), "dead target: no arrow leaves for a monster that already died")
	suite.check(p._anim != "atk" and p._attack_cd <= 0.0, "dead target: the swing stops and the bow is ready for the next monster")
	p.attack(second)
	var next_shot := false
	for i in 120:
		await t.process_frame
		if not _shots(suite).is_empty():
			next_shot = true
			break
	suite.check(next_shot, "dead target: the archer shoots the next monster")
	first.dead = false
	for s in _shots(suite):
		s.queue_free()
	p.target = null
	first.free()
	second.free()
	await t.process_frame
