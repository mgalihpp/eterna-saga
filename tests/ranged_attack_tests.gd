extends RefCounted
## Basic attack reach per job and weapon, and where a click-to-attack walk stops.

const START := Vector2i(6, 0)


func run(t: SceneTree, suite) -> void:
	var p: Player = suite.player
	var saved_job := p.job
	var saved_weapon := p.weapon_type
	var home := p.cell
	suite.check(_range(p, "strider", "bow") >= 5, "ranged: bow reaches several tiles")
	suite.check(_range(p, "elementalist", "staff") >= 5, "ranged: mage with a staff reaches several tiles")
	suite.check(_range(p, "arcanist", "book") >= 5, "ranged: mage with a book reaches several tiles")
	suite.check(_range(p, "troubadour", "instrument") >= 3, "ranged: instrument reaches several tiles")
	suite.check(_range(p, "strider", "dagger") >= 5, "ranged: Archer still holding the starting dagger reaches several tiles")
	suite.check(_range(p, "strider", "unarmed") >= 5, "ranged: bare-handed Archer reaches several tiles")
	suite.check(_range(p, "elementalist", "dagger") >= 5, "ranged: Wizard with a dagger reaches several tiles")
	suite.check(_range(p, "outlaw", "bow") >= 5, "ranged: any job with a bow in hand reaches several tiles")
	suite.check(_range(p, "votary", "staff") == 1, "melee: staff outside the mage line stays at 1 tile")
	suite.check(_range(p, "vanguard", "sword_1h") == 1, "melee: sword stays at 1 tile")
	suite.check(_range(p, "fledgling", "dagger") == 1, "melee: dagger stays at 1 tile")
	for case in [["strider", "dagger", true], ["strider", "bow", true], ["elementalist", "staff", true], ["vanguard", "sword_1h", false]]:
		p.teleport_to(home)
		var d: int = await _chase(t, suite, p, case[0], case[1])
		var label := "%s with %s" % [case[0], case[1]]
		if case[2]:
			suite.check(d > 1 and d <= p.basic_attack_range(), "%s stops at range, not in melee (%d tiles)" % [label, d])
		else:
			suite.check(d == 1, "%s walks up to melee range (%d tiles)" % [label, d])
	p.job = saved_job
	p.weapon_type = saved_weapon
	p.teleport_to(home)


func _range(p: Player, job: String, weapon: String) -> int:
	p.job = job
	p.weapon_type = weapon
	return p.basic_attack_range()


## Click a far, sturdy monster and report how many tiles away the player stands once swinging.
func _chase(t: SceneTree, suite, p: Player, job: String, weapon: String) -> int:
	p.job = job
	p.weapon_type = weapon
	p.hp = p.max_hp
	var m := MonsterSpawner.make("jelloo")
	m.hp = 99999
	m.max_hp = 99999
	m.leash = 0
	suite.map.add_unit(m, p.cell + START)
	m.home = m.cell
	p.target = m
	var hit := false
	for i in 400:
		await t.process_frame
		if p.in_attack_range(m) and not p.is_moving():
			hit = true
			break
	var d := maxi(absi(m.cell.x - p.cell.x), absi(m.cell.y - p.cell.y))
	suite.check(hit, "%s with %s reaches its stop point" % [job, weapon])
	p.target = null
	m.free()
	return d
