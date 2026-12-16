class_name Player
extends Unit
## Player (Fledgling). Click ground to walk, click a monster to auto attack,
## click an item on the ground to pick it up.
## Six base stats (STR AGI VIT INT DEX LUK) drive every combat number through recalc(),
## using the RO classic style formulas from the GDD.

signal stats_changed
signal message(text: String)
## The player stands next to this NPC and wants to talk: the map opens its dialog.
signal npc_reached(npc: Npc)

## Sprite sheets from the character design sheet: one per gender and animation,
## rows = the 8 facings in Unit.DIR_NAMES order, columns = frames.
## feet_y is the ground point (between the feet) as a fraction of the cell height.
const SPRITE_PATH := "res://assets/sprites/player/fledgling/fledgling_%s_%s.png"
const ANIMS := {
	"idle": {"frames": 4, "ms": 300.0, "loop": true, "cell": Vector2(65, 96), "feet_y": 0.952},
	"walk": {"frames": 8, "ms": 100.0, "loop": true, "cell": Vector2(65, 96), "feet_y": 0.952},
	"atk": {"frames": 6, "ms": 120.0, "loop": false, "cell": Vector2(104, 110), "feet_y": 0.917},
	"die": {"frames": 5, "ms": 150.0, "loop": false, "cell": Vector2(104, 96), "feet_y": 0.952},
}
const RESPAWN_SEC := 2.0
const STAT_NAMES: Array[String] = ["str", "agi", "vit", "int", "dex", "luk"]
const MAX_STAT := 99
const HP_REGEN_SEC := 6.0
const SP_REGEN_SEC := 8.0
## Fledgling job level cap. Every job level gives one skill point.
const JOB_MAX_LEVEL := 10
## Share of the EXP needed for the next level lost on death (RO classic: 1%).
const DEATH_EXP_PENALTY := 0.01
## Keping (the currency) is capped so no save can overflow it.
const MAX_KEPING := 999999999
const QUEST_ACCEPTED := "accepted"
const QUEST_DONE := "done"

## Starting stats and free points to spend. Points per level: floor(lv/5) + 3.
@export var start_stats := {"str": 5, "agi": 5, "vit": 5, "int": 5, "dex": 5, "luk": 5}
@export var start_stat_points := 20
## Placeholder weapon (GDD sample "Belati Rimba": ATK 17). Delay sets the base ASPD.
@export var weapon_atk := 17
@export var weapon_delay := 50.0
## Element of the weapon's blows (ElementDB). The starting blade is neutral.
@export var weapon_element := ElementDB.NEUTRAL
@export_enum("m", "f") var gender := "m"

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
## NPC to walk up to and talk to. Any other command cancels it.
var talk_target: Npc
## Keping, and each quest's state: quest id -> QUEST_ACCEPTED or QUEST_DONE.
var keping := 0
var quests: Dictionary[String, String] = {}

var _hp_regen_t := 0.0
var _sp_regen_t := 0.0
var _sheets: Dictionary[String, Texture2D] = {}
var _anim := "idle"
var _anim_ms := 0.0


func _ready() -> void:
	head_y = -95.0
	for anim: String in ANIMS:
		_sheets[anim] = load(SPRITE_PATH % [gender, anim])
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
	atk_element = weapon_element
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
	talk_target = null
	queued_skill = {}
	return walk_to(goal)


func attack(monster: Unit) -> void:
	if dead or not is_alive_target(monster):
		return
	if monster != target:
		queued_skill = {}
	target = monster
	pickup_target = null
	talk_target = null
	_chase_cell = Vector2i(-999, -999)


func pickup(item: GroundItem) -> void:
	if dead:
		return
	target = null
	talk_target = null
	queued_skill = {}
	pickup_target = item
	walk_to(item.cell)


## Walks next to the NPC, then emits npc_reached. A click elsewhere cancels the talk.
func talk_to(npc: Npc) -> void:
	if dead:
		return
	target = null
	pickup_target = null
	queued_skill = {}
	talk_target = npc
	if _next_to(npc.cell):
		_reach_npc()
	elif not _walk_next_to(npc.cell):
		talk_target = null
		message.emit("Tidak ada jalan ke %s" % npc.display_name)


func _next_to(c: Vector2i) -> bool:
	return maxi(absi(c.x - cell.x), absi(c.y - cell.y)) <= 1


## Walks to the free tile around c that is closest to the player; false when none is reachable.
func _walk_next_to(c: Vector2i) -> bool:
	var spots: Array[Vector2i] = []
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
		if map.is_walkable(c + d):
			spots.append(c + d)
	spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - cell).length_squared() < (b - cell).length_squared())
	for spot in spots:
		if walk_to(spot):
			return true
	return false


func _reach_npc() -> void:
	var npc := talk_target
	talk_target = null
	path.clear()  # Finish the current step, then stand still.
	npc_reached.emit(npc)


func _tick_talk() -> void:
	if not is_instance_valid(talk_target):
		talk_target = null
		return
	if _moving:
		return
	if _next_to(talk_target.cell):
		_reach_npc()
	elif path.is_empty():
		message.emit("Tidak bisa sampai ke %s" % talk_target.display_name)
		talk_target = null


## Quest state: "" (not taken), QUEST_ACCEPTED or QUEST_DONE.
func quest_state(quest_id: String) -> String:
	return quests.get(quest_id, "")


## Every item the quest asks for is in the bag.
func quest_ready(q: Dictionary) -> bool:
	for id in q.need:
		if inventory.count(id) < q.need[id]:
			return false
	return true


func accept_quest(q: Dictionary) -> bool:
	if dead or quest_state(q.id) != "":
		return false
	quests[q.id] = QUEST_ACCEPTED
	message.emit("Quest diterima: %s" % q.title)
	return true


## Hands in a finished quest: removes the items, pays the reward. Nothing changes if the
## quest is not ready or the reward would not fit in the bag.
func turn_in_quest(q: Dictionary) -> bool:
	if dead or quest_state(q.id) != QUEST_ACCEPTED:
		return false
	if not quest_ready(q):
		message.emit("Itemnya belum lengkap")
		return false
	var reward: Dictionary = q.reward
	if not inventory.can_add_all(q.need, reward["items"]):
		message.emit("Tas penuh, kosongkan satu slot dulu")
		return false
	for id in q.need:
		inventory.remove(id, q.need[id])
	for id in reward["items"]:
		inventory.add(id, reward["items"][id])
	keping = mini(keping + int(reward["keping"]), MAX_KEPING)
	quests[q.id] = QUEST_DONE
	message.emit("Quest selesai: %s, +%d Keping" % [q.title, reward["keping"]])
	stats_changed.emit()
	if reward["exp"] > 0:
		gain_exp(reward["exp"])
	return true


## Buys one of the item at the NPC's price. Nothing is charged when the keping or the bag falls short.
func buy_item(item_id: String, price: int) -> bool:
	if dead:
		return false
	if keping < price:
		message.emit("Keping kurang, butuh %d" % price)
		return false
	if not inventory.can_add(item_id):
		message.emit("Tas penuh, tidak bisa membeli %s" % ItemDB.get_item(item_id).name)
		return false
	keping -= price
	inventory.add(item_id)
	message.emit("Beli %s, -%d Keping" % [ItemDB.get_item(item_id).name, price])
	stats_changed.emit()
	return true


## Sells one of the item for its sell value from items.json. Items with value 0 cannot be sold.
func sell_item(item_id: String) -> bool:
	if dead or inventory.count(item_id) < 1:
		return false
	var price: int = ItemDB.get_item(item_id).sell
	if price <= 0:
		message.emit("%s tidak bisa dijual" % ItemDB.get_item(item_id).name)
		return false
	inventory.remove(item_id)
	keping = mini(keping + price, MAX_KEPING)
	message.emit("Jual %s, +%d Keping" % [ItemDB.get_item(item_id).name, price])
	stats_changed.emit()
	return true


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
	_update_anim(delta)
	if dead:
		return
	_regen(delta)
	if is_stunned():
		return  # No attacks, skills or pickups; a walk resumes once the stun ends.
	if talk_target != null:
		_tick_talk()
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
	_play("atk")
	map.spawn_text(position + Vector2(0, head_y - 20.0), skill.name + "!", Color(1, 0.6, 0.2), 1.2)
	Combat.resolve(self, other, skill.atk_pct / 100.0, skill.hit_bonus, skill.element)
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
	_play("die")
	queued_skill = {}
	pickup_target = null
	talk_target = null
	var loss := mini(ceili(exp_to_next() * DEATH_EXP_PENALTY), exp_points)
	exp_points -= loss
	stats_changed.emit()
	message.emit("Kamu pingsan... EXP -%d (1%%), respawn di titik awal" % loss)
	map.spawn_text(position + Vector2(0, head_y - 15.0), "Kamu pingsan...", Color(1, 0.4, 0.4), 1.2)
	await get_tree().create_timer(RESPAWN_SEC).timeout
	dead = false
	hp = max_hp
	sp = max_sp
	teleport_to(spawn_cell)
	hp_changed.emit(self)


func _attack(other: Unit) -> void:
	super(other)
	_play("atk")


func _play(anim: String) -> void:
	_anim = anim
	_anim_ms = 0.0


func _anim_done() -> bool:
	var a: Dictionary = ANIMS[_anim]
	return not a.loop and _anim_ms >= a.frames * a.ms


## Attack and death play through once; otherwise walk while stepping, idle when standing.
func _update_anim(delta: float) -> void:
	_anim_ms += delta * 1000.0
	var want := _anim
	if dead:
		want = "die"
	elif _anim == "atk" and not _anim_done():
		want = "atk"
	else:
		want = "walk" if _moving else "idle"
	if want != _anim:
		_play(want)


func _draw() -> void:
	if not dead:
		draw_shadow(14.0)
	var a: Dictionary = ANIMS[_anim]
	var frame := int(_anim_ms / a.ms)
	frame = frame % a.frames if a.loop else mini(frame, a.frames - 1)
	var cell_size: Vector2 = a.cell
	var src := Rect2(Vector2(frame, facing) * cell_size, cell_size)
	var dst := Rect2(Vector2(-cell_size.x * 0.5, -cell_size.y * a.feet_y) + _lunge, cell_size)
	var glow := 1.0 + 2.0 * _flash / 0.15
	var tint := Color(glow, glow, glow)
	if is_slowed():
		tint *= Color(0.75, 1.0, 0.7)  # Spore green while slowed.
	draw_texture_rect_region(_sheets[_anim], dst, src, tint)
	if is_stunned():
		# Three little stars circling over the head.
		var t := Time.get_ticks_msec() / 1000.0 * 4.0
		for i in 3:
			var ang := t + i * TAU / 3.0
			draw_circle(Vector2(cos(ang) * 14.0, head_y - 6.0 + sin(ang) * 4.0), 3.0, Color(1, 0.9, 0.3))
	if not queued_skill.is_empty():
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
		draw_arc(Vector2.ZERO, 24.0, 0, TAU, 32, Color(1, 0.6, 0.2), 2.0)
		draw_set_transform(Vector2.ZERO)
