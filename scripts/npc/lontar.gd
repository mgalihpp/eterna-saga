class_name Lontar
extends RefCounted
## Everything Kalaya, the Juru Lontar, can rewrite about the character, as plain functions the Lontar Uji window
## calls and a test can run without clicking. It replaced the old developer cheat panel (backtick).
## Kalaya only stands on the map in a debug build or when the tester switch is on (available()).

const MAX_BASE_LEVEL := 99
const SETTING := "debug/tester_npc"


## Tests set this to act like a release build (the editor binary always reports a debug build).
static var simulate_release := false


## The tester switch: debug builds, project setting debug/tester_npc, or an export feature tag "tester_npc".
static func available() -> bool:
	return (OS.is_debug_build() and not simulate_release) or bool(ProjectSettings.get_setting(SETTING, false)) or OS.has_feature("tester_npc")


## Job change with no conditions: any job, from any job. Job level restarts at 1; learned skills stay.
static func set_job(p: Player, job: String) -> bool:
	if not SkillDB.has_job(job):
		return false
	p.job = job
	p.job_level = 1
	p.job_exp = 0
	p._load_sheets()
	p.recalc()
	# Like a real job change: the job's own weapon goes in hand, so its skills work at once.
	p.equip_job_weapon()
	p.stats_changed.emit()
	return true


## Base level 1..99. Going up pays status points like a normal level up; going down keeps what you have.
static func set_base_level(p: Player, n: int) -> void:
	var old := p.level
	p.level = clampi(n, 1, MAX_BASE_LEVEL)
	for lv in range(old + 1, p.level + 1):
		p.stat_points += floori(lv / 5.0) + 3
	p.exp_points = 0
	p.recalc()
	full_restore(p)


## Job level 1..JOB_MAX_LEVEL. Every level gained pays one skill point, as in play.
static func set_job_level(p: Player, n: int) -> void:
	var old := p.job_level
	p.job_level = clampi(n, 1, Player.JOB_MAX_LEVEL)
	p.skill_points += maxi(p.job_level - old, 0)
	p.job_exp = 0
	p.stats_changed.emit()


## Base EXP to this share (0..99 %) of what the next level needs.
static func set_exp_percent(p: Player, percent: int) -> void:
	p.exp_points = p.exp_to_next() * clampi(percent, 0, 99) / 100
	p.stats_changed.emit()


static func add_stat_points(p: Player, n: int) -> void:
	p.stat_points = maxi(p.stat_points + n, 0)
	p.stats_changed.emit()


static func set_stat(p: Player, stat_name: String, value: int) -> bool:
	if not stat_name in Player.STAT_NAMES:
		return false
	p.stats[stat_name] = clampi(value, 1, Player.MAX_STAT)
	p.recalc()
	return true


static func all_stats_max(p: Player) -> void:
	for s in Player.STAT_NAMES:
		p.stats[s] = Player.MAX_STAT
	p.recalc()


## Every stat back to its starting value; the points they cost go back to the pool.
static func reset_stats(p: Player) -> int:
	var back := 0
	for s in Player.STAT_NAMES:
		var start: int = p.start_stats[s]
		for v in range(start, int(p.stats[s])):
			back += floori((v - 1) / 10.0) + 2
		p.stats[s] = start
	p.stat_points += back
	p.recalc()
	return back


static func full_restore(p: Player) -> void:
	p.dead = false
	p.hp = p.max_hp
	p.sp = p.max_sp
	p.hp_changed.emit(p)
	p.stats_changed.emit()


## Every skill ready at once.
static func clear_cooldowns(p: Player) -> void:
	p.caster.cooldowns.clear()
	p.stats_changed.emit()


static func set_weapon(p: Player, type: String) -> bool:
	return p.equip_weapon(type)


static func set_gear(p: Player, gear_name: String, on: bool) -> void:
	p.set_gear(gear_name, on)


static func add_skill_points(p: Player, n: int) -> void:
	p.skill_points = maxi(p.skill_points + n, 0)
	p.stats_changed.emit()


## Refunds every skill point spent in the current job line (default and quest skills stay).
static func reset_skills(p: Player) -> int:
	var back := p.reset_skills()
	p.stats_changed.emit()
	return back


## Quest-only skills can be learned with skill points from now on.
static func unlock_quest_skills(p: Player) -> void:
	p.quest_skills_open = true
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


static func zero_keping(p: Player) -> void:
	p.keping = 0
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
