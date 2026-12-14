class_name Player
extends Unit
## Placeholder player (Fledgling). Click ground to walk, click a monster to auto attack,
## click an item on the ground to pick it up.
## Six base stats (STR AGI VIT INT DEX LUK) drive every combat number through recalc(),
## using the RO classic style formulas from the GDD.

signal stats_changed
signal message(text: String)

const BODY_COLOR := Color(0.95, 0.75, 0.35)
const FACE_COLOR := Color(0.25, 0.15, 0.1)
const RESPAWN_SEC := 2.0
const STAT_NAMES: Array[String] = ["str", "agi", "vit", "int", "dex", "luk"]
const MAX_STAT := 99
const HP_REGEN_SEC := 6.0
const SP_REGEN_SEC := 8.0
## Fledgling job level cap. Every job level gives one skill point.
const JOB_MAX_LEVEL := 10
## Share of the EXP needed for the next level lost on death (RO classic: 1%).
const DEATH_EXP_PENALTY := 0.01

## Starting stats and free points to spend. Points per level: floor(lv/5) + 3.
@export var start_stats := {"str": 5, "agi": 5, "vit": 5, "int": 5, "dex": 5, "luk": 5}
@export var start_stat_points := 20
## Placeholder weapon (GDD sample "Belati Rimba": ATK 17). Delay sets the base ASPD.
@export var weapon_atk := 17
@export var weapon_delay := 50.0

var level := 1
var exp_points := 0
var job_level := 1
var job_exp := 0
var skill_points := 0
## Skill id -> learned level. Missing = not learned.
var skill_levels: Dictionary[String, int] = {}
var spawn_cell := Vector2i.ZERO
var stats: Dictionary = {}
var stat_points := 0
var max_sp := 0
var sp := 0
var aspd := 0.0
var inventory := Inventory.new()
## Skill waiting to fire as soon as the target is in range. Empty = none.
var queued_skill: Dictionary = {}
var pickup_target: GroundItem

var _hp_regen_t := 0.0
var _sp_regen_t := 0.0


func _ready() -> void:
	stats = start_stats.duplicate()
	stat_points = start_stat_points
	recalc()
	hp = max_hp
	sp = max_sp
	inventory.add("red_potion", 5)
	inventory.add("blue_potion", 2)


func stat(stat_name: String) -> int:
	return stats[stat_name]


## Cost to raise a stat by one point, RO classic: floor((value - 1) / 10) + 2.
func stat_cost(stat_name: String) -> int:
	return floori((stat(stat_name) - 1) / 10.0) + 2


func raise_stat(stat_name: String) -> bool:
	var cost := stat_cost(stat_name)
	if stat_points < cost or stat(stat_name) >= MAX_STAT:
		return false
	stat_points -= cost
	stats[stat_name] += 1
	recalc()
	return true


## Turns base stats + level into combat numbers (GDD formulas, rounded down).
func recalc() -> void:
	var s_str := stat("str")
	var s_agi := stat("agi")
	var s_vit := stat("vit")
	var s_int := stat("int")
	var s_dex := stat("dex")
	var s_luk := stat("luk")
	# ATK melee = STR + floor(STR/10)^2 + floor(DEX/5) + floor(LUK/5) + weapon ATK.
	var status_atk := s_str + floori(s_str / 10.0) ** 2 + floori(s_dex / 5.0) + floori(s_luk / 5.0)
	atk_max = status_atk + weapon_atk
	# DEX raises the minimum roll of the weapon part.
	atk_min = status_atk + int(weapon_atk * clampf(0.3 + s_dex / 100.0, 0.0, 1.0))
	hit = level + s_dex
	flee = level + s_agi
	crit = 1.0 + s_luk * 0.3
	perfect_dodge = 1.0 + floori(s_luk / 10.0)
	def = floori(s_vit * 0.8)  # Soft DEF from VIT.
	# ASPD = 200 - WeaponDelay x (1 - AGI/250 - DEX/1000); delay = (200 - ASPD) x 20 ms.
	aspd = 200.0 - weapon_delay * (1.0 - s_agi / 250.0 - s_dex / 1000.0)
	attack_delay_ms = (200.0 - aspd) * 20.0
	# MaxHP = BaseHP x (1 + VIT/100), MaxSP = BaseSP x (1 + INT/100).
	var base_hp := 100 + level * 15 + floori(level * level * 0.5)
	var base_sp := 20 + level * 3
	max_hp = int(base_hp * (1.0 + s_vit / 100.0))
	max_sp = int(base_sp * (1.0 + s_int / 100.0))
	hp = mini(hp, max_hp)
	sp = mini(sp, max_sp)
	stats_changed.emit()


func exp_to_next() -> int:
	return 40 + level * 30


func job_exp_to_next() -> int:
	return 20 + job_level * 10


func skill_level(id: String) -> int:
	return skill_levels.get(id, 0)


func learn_skill(id: String) -> bool:
	if skill_points < 1 or skill_level(id) >= SkillDB.get_skill(id).max_level:
		return false
	skill_points -= 1
	skill_levels[id] = skill_level(id) + 1
	stats_changed.emit()
	return true


## Cast numbers for the learned level of a skill, or {} if it is not learned yet.
func skill_cast(id: String) -> Dictionary:
	var lv := skill_level(id)
	return {} if lv == 0 else SkillDB.at_level(id, lv)


func move_to(goal: Vector2i) -> bool:
	if dead:
		return false
	target = null
	pickup_target = null
	queued_skill = {}
	return walk_to(goal)


func attack(monster: Unit) -> void:
	if dead or not is_alive_target(monster):
		return
	if monster != target:
		queued_skill = {}
	target = monster
	pickup_target = null
	_chase_cell = Vector2i(-999, -999)


func pickup(item: GroundItem) -> void:
	if dead:
		return
	target = null
	queued_skill = {}
	pickup_target = item
	walk_to(item.cell)


## Queue Power Strike on the current target. Returns false if it cannot be used now.
func use_skill(skill: Dictionary) -> bool:
	if dead:
		return false
	if sp < skill.sp:
		message.emit("SP tidak cukup buat %s (butuh %d)" % [skill.name, skill.sp])
		return false
	if not is_alive_target(target):
		return false
	queued_skill = skill
	return true


func use_item(id: String) -> void:
	if dead or not ItemDB.is_usable(id) or not inventory.remove(id):
		return
	var data := ItemDB.get_item(id)
	if data.has("heal_hp"):
		hp = mini(hp + data.heal_hp, max_hp)
		map.spawn_text(position + Vector2(0, -60), "+%d" % data.heal_hp, Color(0.4, 1, 0.4))
	if data.has("heal_sp"):
		sp = mini(sp + data.heal_sp, max_sp)
		map.spawn_text(position + Vector2(0, -60), "+%d SP" % data.heal_sp, Color(0.5, 0.7, 1))
	hp_changed.emit(self)


func gain_exp(amount: int, job_amount := 0) -> void:
	exp_points += amount
	map.spawn_text(position + Vector2(0, -70), "+%d EXP  +%d Job" % [amount, job_amount], Color(0.6, 0.9, 1.0), 0.9)
	_gain_job_exp(job_amount)
	while exp_points >= exp_to_next():
		exp_points -= exp_to_next()
		level += 1
		var gained := floori(level / 5.0) + 3
		stat_points += gained
		recalc()
		hp = max_hp
		sp = max_sp
		map.spawn_text(position + Vector2(0, -90), "LEVEL UP! Lv %d" % level, Color(1, 0.9, 0.3), 1.6)
		message.emit("Level up! Sekarang Lv %d, dapat %d stat point" % [level, gained])
	stats_changed.emit()


func _gain_job_exp(amount: int) -> void:
	if job_level >= JOB_MAX_LEVEL:
		return
	job_exp += amount
	while job_level < JOB_MAX_LEVEL and job_exp >= job_exp_to_next():
		job_exp -= job_exp_to_next()
		job_level += 1
		skill_points += 1
		map.spawn_text(position + Vector2(0, -105), "JOB LEVEL UP! Job %d" % job_level, Color(0.6, 1, 0.6), 1.3)
		message.emit("Job level up! Job %d, dapat 1 skill point (buka Skill, S)" % job_level)
	if job_level >= JOB_MAX_LEVEL:
		job_exp = 0


func _tick(delta: float) -> void:
	if dead:
		return
	_regen(delta)
	if pickup_target != null:
		if not is_instance_valid(pickup_target):
			pickup_target = null
		elif cell == pickup_target.cell and not _moving:
			_take(pickup_target)
			pickup_target = null
	if target != null and not is_alive_target(target):
		target = null
		queued_skill = {}
	if target != null:
		if not queued_skill.is_empty() and in_range(target, queued_skill.range) and not _moving:
			path.clear()
			_cast(queued_skill, target)  # Skills skip the auto attack timer, like RO.
		else:
			update_attack(target)


func _take(item: GroundItem) -> void:
	var data := ItemDB.get_item(item.item_id)
	if inventory.add(item.item_id, item.amount):
		message.emit("Dapat %s x%d" % [data.name, item.amount])
		item.queue_free()
	else:
		message.emit("Inventory penuh")


func _cast(skill: Dictionary, other: Unit) -> void:
	queued_skill = {}
	if sp < skill.sp:
		return
	sp -= skill.sp
	_face(other.cell - cell)
	_lunge = (other.position - position).normalized() * 18.0
	map.spawn_text(position + Vector2(0, -75), skill.name + "!", Color(1, 0.6, 0.2), 1.2)
	Combat.resolve(self, other, skill.atk_pct / 100.0, skill.hit_bonus)
	_attack_cd = maxf(_attack_cd, skill.after_delay_ms)
	stats_changed.emit()


func _regen(delta: float) -> void:
	# GDD: HP every 6 s = floor(MaxHP/200) + floor(VIT/5); SP every 8 s = floor(MaxSP/100) + floor(INT/6) + 1.
	_hp_regen_t += delta
	_sp_regen_t += delta
	if _hp_regen_t >= HP_REGEN_SEC:
		_hp_regen_t = 0.0
		hp = mini(hp + maxi(floori(max_hp / 200.0) + floori(stat("vit") / 5.0), 1), max_hp)
	if _sp_regen_t >= SP_REGEN_SEC:
		_sp_regen_t = 0.0
		sp = mini(sp + floori(max_sp / 100.0) + floori(stat("int") / 6.0) + 1, max_sp)


func _die(killer: Unit) -> void:
	super(killer)
	queued_skill = {}
	pickup_target = null
	var loss := mini(ceili(exp_to_next() * DEATH_EXP_PENALTY), exp_points)
	exp_points -= loss
	stats_changed.emit()
	message.emit("Kamu pingsan... EXP -%d (1%%), respawn di titik awal" % loss)
	map.spawn_text(position + Vector2(0, -70), "Kamu pingsan...", Color(1, 0.4, 0.4), 1.2)
	await get_tree().create_timer(RESPAWN_SEC).timeout
	dead = false
	hp = max_hp
	sp = max_sp
	teleport_to(spawn_cell)
	hp_changed.emit(self)


func _draw() -> void:
	draw_shadow(14.0)
	modulate.a = 0.4 if dead else 1.0
	var body := BODY_COLOR.lerp(Color.WHITE, _flash / 0.15)
	draw_set_transform(_lunge)
	draw_rect(Rect2(-8, -30, 16, 24), body.darkened(0.2))
	draw_rect(Rect2(-9, -48, 18, 18), body)
	var dir := facing_vector()
	draw_circle(Vector2(0, -39) + Vector2(dir.x, dir.y * 0.5) * 5.0, 2.5, FACE_COLOR)
	draw_set_transform(Vector2.ZERO)
	# Facing arrow on the ground, pointing to one of 8 screen directions.
	var tip := dir * 22.0
	var side := dir.orthogonal() * 6.0
	draw_colored_polygon(PackedVector2Array([tip, dir * 12.0 + side, dir * 12.0 - side]), Color(1, 0.3, 0.3))
	if not queued_skill.is_empty():
		draw_arc(Vector2(0, -24), 22.0, 0, TAU, 24, Color(1, 0.6, 0.2), 2.0)
