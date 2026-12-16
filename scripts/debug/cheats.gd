extends RefCounted
## The developer cheats behind the debug panel: every change the panel offers as a plain function,
## so a test can run them without clicking. Debug builds only: the whole scripts/debug folder is
## left out of release exports (export_presets.cfg) and the map only loads it when
## OS.is_debug_build(). No class_name on purpose: nothing in the game may reference this
## statically, a test checks that.

const MAX_BASE_LEVEL := 99


## Job change with no conditions: any job, from any job. Job level restarts at 1.
static func set_job(p: Player, job: String) -> bool:
	if not SkillDB.has_job(job):
		return false
	p.job = job
	p.job_level = 1
	p.job_exp = 0
	p._load_sheets()
	p.recalc()
	p.stats_changed.emit()
	return true


static func set_base_level(p: Player, n: int) -> void:
	p.level = clampi(n, 1, MAX_BASE_LEVEL)
	p.exp_points = 0
	p.recalc()
	full_restore(p)


static func set_job_level(p: Player, n: int) -> void:
	p.job_level = clampi(n, 1, Player.JOB_MAX_LEVEL)
	p.job_exp = 0
	p.stats_changed.emit()


static func set_stat(p: Player, stat_name: String, value: int) -> bool:
	if not stat_name in Player.STAT_NAMES:
		return false
	p.stats[stat_name] = clampi(value, 1, Player.MAX_STAT)
	p.recalc()
	return true


static func full_restore(p: Player) -> void:
	p.dead = false
	p.hp = p.max_hp
	p.sp = p.max_sp
	p.hp_changed.emit(p)
	p.stats_changed.emit()


static func set_weapon(p: Player, type: String) -> bool:
	return p.equip_weapon(type)


static func set_gear(p: Player, gear_name: String, on: bool) -> void:
	p.set_gear(gear_name, on)


static func add_skill_points(p: Player, n: int) -> void:
	p.skill_points = maxi(p.skill_points + n, 0)
	p.stats_changed.emit()


## Every skill of the current job and the jobs before it at its top level, whatever it requires.
static func max_all_skills(p: Player) -> int:
	var n := 0
	for j in SkillDB.job_chain(p.job):
		for id in SkillDB.ids_for_job(j):
			p.skill_levels[id] = SkillDB.get_skill(id).max_level
			n += 1
	p.recalc()
	p.stats_changed.emit()
	return n


static func spawn_monster(map: MovementMap, id: String, near: Vector2i) -> Monster:
	if not MonsterDB.has_monster(id):
		return null
	return map.spawn_monster(id, free_cell_near(map, near))


## A friend next to the player: for ally skills, or a Troubadour partner for the ensembles.
static func spawn_ally(map: MovementMap, job: String, weapon: String) -> Ally:
	return map.add_ally(job, weapon, free_cell_near(map, map.player.cell))


static func give_item(p: Player, id: String, amount: int) -> bool:
	return ItemDB.has_item(id) and p.inventory.add(id, amount)


static func give_keping(p: Player, amount: int) -> void:
	p.keping = clampi(p.keping + amount, 0, Player.MAX_KEPING)
	p.stats_changed.emit()


static func teleport(p: Player, cell: Vector2i) -> bool:
	if not p.map.is_walkable(cell):
		return false
	p.path.clear()
	p.teleport_to(cell)
	return true


## A walkable cell next to `near` with no unit on it (near itself when nothing is free).
static func free_cell_near(map: MovementMap, near: Vector2i) -> Vector2i:
	var taken := {}
	for u in map.units.get_children():
		if u is Unit:
			taken[(u as Unit).cell] = true
	for r in range(1, 6):
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				var c := near + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == r and map.is_walkable(c) and not taken.has(c):
					return c
	return near
