class_name SkillCaster
extends RefCounted
## Runs the player's active skills from SkillDB. One cast goes through these rules, in order:
## learned, active type, handler implemented, not stunned or casting, weapon_req / weapon_forbid
## / gear_req, global delay over, own cooldown (cd_ms) over, enough SP.
## Timing: cast_ms (cut by DEX: x (1 - DEX/150)) runs first; moving, a new target or a hit on an
## interruptible skill cancels it and costs nothing. SP is paid when the cast completes, then the
## skill's own cooldown starts and the global delay (delay_ms) blocks every skill and auto attack.
## Handlers listed in IMPLEMENTED do something (the damage and heal ones here, the rest in
## SkillBuffs, SkillZones, SkillSummons and SkillMisc); PASSIVE ones feed recalc(); a handler in
## UNSUPPORTED would refuse to cast without spending anything (none is left). A skill whose
## type is "passive" never casts, whatever its handler (Quickhand Habit is a "steal" passive).
## A test keeps the three lists covering every handler in skills_all.json.

const IMPLEMENTED: Array[String] = [
	"physical_hit", "multi_hit", "magic_hit", "heal", "buff", "debuff", "ground_zone", "trap",
	"toggle", "crafting", "warp", "summon", "steal", "vending", "appraise", "cosmetic",
	"random_cast", "loot_pickup",
]
const PASSIVE: Array[String] = ["passive_stat", "passive_mastery"]
const UNSUPPORTED: Array[String] = []
## Gap between two hits of one multi-hit skill.
const HIT_GAP_SEC := 0.12
## The cast bar and decal warning use this much of a cast, never less than a flash.
const MIN_CAST_FX_SEC := 0.2
## Hit bonus every physical skill gets.
const SKILL_HIT_BONUS := 20

var player: Player
## Skill id -> milliseconds of cooldown left.
var cooldowns: Dictionary[String, float] = {}
## Milliseconds before any skill may start again.
var global_ms := 0.0
## The cast in progress: {skill, target, cell, left_ms, total_ms, decal, fx}. Empty = none.
var casting: Dictionary = {}
## The performance (song or dance) playing, and the last one for Echo Refrain: {id, level, sp}.
var performance: GroundEffect
var last_performance: Dictionary = {}
## True once a Vial Familiar exists or is stored: recasting then needs no Slime Seed.
var stored_familiar := false
## Skills on the current cast list of an ally target: the unit the running cast aims at.
var cast_target: Unit


func _init(p: Player) -> void:
	player = p


static func support_of(handler: String) -> String:
	if handler in IMPLEMENTED:
		return "active"
	if handler in PASSIVE:
		return "passive"
	return "unsupported"


func is_casting() -> bool:
	return not casting.is_empty()


func cooldown_left(id: String) -> float:
	return cooldowns.get(id, 0.0)


func tick(delta: float) -> void:
	var ms := delta * 1000.0
	global_ms = maxf(global_ms - ms, 0.0)
	for id: String in cooldowns.keys():
		cooldowns[id] -= ms
		if cooldowns[id] <= 0.0:
			cooldowns.erase(id)
	if casting.is_empty():
		return
	casting.left_ms -= ms
	if casting.left_ms <= 0.0:
		var c := casting
		_end_cast_fx()
		casting = {}
		AudioManager.cast_stop()
		_finish(c.skill, c.target, c.cell)


## Why the skill cannot start now, or "" when it can. Pure check: spends nothing.
func blocker(id: String) -> String:
	var lv: int = player.skill_level(id)
	if lv == 0:
		return "%s belum dipelajari" % SkillDB.get_skill(id).name
	var s: Dictionary = SkillDB.get_skill(id)
	if not s.type in ["active", "toggle"] or support_of(s.handler) != "active":
		return "%s belum bisa dipakai (%s)" % [s.name, "pasif" if s.type == "passive" else "belum didukung"]
	if player.dead or player.is_stunned():
		return "tidak bisa memakai skill sekarang"
	if player.has_status("silence"):
		return "tidak bisa memakai skill (Bisu)"
	if not player.stall.is_empty():
		return "tutup lapak dulu"
	if is_casting():
		return "masih merapal skill"
	var turning_off: bool = s.type == "toggle" and player.has_buff(id)
	# A toggle that is on can always be switched off, whatever is held or carried now.
	if not turning_off:
		var weapon: String = _weapon_problem(s)
		if weapon != "":
			return weapon
		for gear: String in s.gear_req:
			if not player.has_gear(gear):
				return "%s butuh %s" % [s.name, Player.gear_label(gear)]
	if global_ms > 0.0:
		return "skill masih delay"
	if cooldown_left(id) > 0.0:
		return "%s masih cooldown %.1f s" % [s.name, cooldown_left(id) / 1000.0]
	var sp_cost := sp_cost_of(id, lv)
	if player.sp < sp_cost and not (turning_off and id != "tp_arrowbane_bastion"):
		return "SP tidak cukup buat %s (butuh %d)" % [s.name, sp_cost]
	if not turning_off:
		var paid := SkillCost.problem(player, id, lv)
		if paid != "":
			return "%s %s" % [s.name, paid]
		return SkillHandlers.problem(self, s, lv)
	return ""


## SP a cast costs now: the skill's own, cut or raised by SP cost buffs; Echo Refrain pays
## half of the last performance.
func sp_cost_of(id: String, lv: int) -> int:
	if id == "tb_echo_refrain":
		return int(ceil(float(last_performance.get("sp", 0)) / 2.0))
	var base := SkillDB.level_value(id, "sp", lv)
	if base <= 0.0:
		return 0
	return maxi(int(base * (1.0 + player.mod("sp_cost_pct") / 100.0)), 1)


func _weapon_problem(s: Dictionary) -> String:
	if not s.weapon_req.is_empty() and not player.weapon_type in s.weapon_req:
		return "%s butuh senjata: %s (sekarang %s)" % [s.name, Player.weapon_label(s.weapon_req), Player.weapon_label([player.weapon_type])]
	if player.weapon_type in s.weapon_forbid:
		return "%s tidak bisa dengan %s" % [s.name, Player.weapon_label([player.weapon_type])]
	return ""


## Starts casting. `target` is the enemy for enemy skills, `cell` the ground cell for ground skills.
## False with a message when a rule blocks it.
func begin(id: String, target: Unit = null, cell := Vector2i.ZERO) -> bool:
	var why: String = blocker(id)
	if why != "":
		AudioManager.ui("ui_error")
		player.message.emit(why)
		return false
	var skill: Dictionary = SkillDB.at_level(id, player.skill_level(id))
	var sd: Dictionary = SkillDB.get_skill(id)
	if skill.target == "enemy":
		if not player.is_alive_target(target):
			return false
		cell = target.cell
		player.face_cell(cell)
	elif skill.target == "ground":
		player.face_cell(cell)
	elif skill.target == "ally":
		if target == null or not is_instance_valid(target) or target.dead:
			target = player
		cell = target.cell
		if target != player:
			player.face_cell(cell)
	var bad := SkillHandlers.target_problem(self, sd, skill, target, cell)
	if bad != "":
		AudioManager.ui("ui_error")
		player.message.emit(bad)
		return false
	AudioManager.cast_start(id, skill.cast_ms)
	if skill.cast_ms <= 0.0:
		_finish(skill, target, cell)
		return true
	var total: float = cast_time_of(skill)
	if total <= 0.0:
		_finish(skill, target, cell)
		return true
	casting = {"skill": skill, "target": target, "cell": cell, "left_ms": total, "total_ms": total, "decal": null, "fx": []}
	_start_cast_fx(sd, skill, cell)
	player.message.emit("Merapal %s..." % skill.name)
	return true


## Cast time in ms after DEX and cast buffs (Murmured Hastening, Nocturne).
func cast_time_of(skill: Dictionary) -> float:
	return maxf(skill.cast_ms * clampf(1.0 - player.stat("dex") / 150.0, 0.0, 1.0) * clampf(1.0 + player.mod("cast_pct") / 100.0, 0.0, 4.0), 0.0)


## Cancels the cast in progress; nothing was paid yet.
func cancel(reason := "") -> void:
	if casting.is_empty():
		return
	_end_cast_fx()
	casting = {}
	AudioManager.cast_stop()
	if reason != "":
		player.message.emit(reason)


## A hit interrupts a cast of a skill that allows it.
func on_hit() -> void:
	var calm := player.get_buff("vg_unbowed_stance")
	if calm != null and calm.count > 0:
		calm.count -= 1
		if calm.count == 0:
			player.message.emit("%s habis" % calm.name)
			player.remove_buff("vg_unbowed_stance")
		return
	if player.mod("no_flinch") > 0.0 or casting.is_empty():
		return
	if SkillDB.get_skill(casting.skill.id).interrupt and not _tethered_cast():
		cancel("Rapalan terputus")


func _tethered_cast() -> bool:
	return false


func cast_progress() -> float:
	if casting.is_empty():
		return 0.0
	return 1.0 - casting.left_ms / casting.total_ms


# --- effects while casting ----------------------------------------------------

func _start_cast_fx(sd: Dictionary, skill: Dictionary, cell: Vector2i) -> void:
	var map := player.map
	var decal: Variant = sd.anim.get("decal")
	if decal is Dictionary and decal.style == "warn":
		var at: Vector2 = player.position if skill.target == "self_area" or decal.shape in ["line", "cone"] else map.cell_to_world(cell)
		casting.decal = map.add_skill_decal(decal, at, player.facing_vector(), maxf(casting.total_ms / 1000.0, MIN_CAST_FX_SEC))
	for f: Dictionary in sd.anim.fx:
		if f.part == "cast" and SkillFx.has_fx(f.id):
			var life: float = casting.total_ms / 1000.0
			casting.fx.append(map.add_skill_fx(f.id, player.position, player.facing, life))


func _end_cast_fx() -> void:
	if is_instance_valid(casting.get("decal")):
		casting.decal.queue_free()
	for node: Node in casting.get("fx", []):
		if is_instance_valid(node):
			node.queue_free()


# --- resolving ----------------------------------------------------------------

func _finish(skill: Dictionary, target: Unit, cell: Vector2i) -> void:
	var id: String = skill.id
	var sd := SkillDB.get_skill(id)
	if player.dead:
		return
	if id in SkillZones.PERFORMANCE_IDS and performance != null and is_instance_valid(performance) and performance.id == id:
		SkillZones.stop_performance(self)  # The same song again is "stop".
		global_ms = skill.delay_ms
		return
	var turning_off: bool = sd.type == "toggle" and player.has_buff(id)
	var sp_cost := 0 if (turning_off and id != "tp_arrowbane_bastion") else sp_cost_of(id, skill.level)
	if player.sp < sp_cost:
		return
	if not turning_off:
		var short := SkillCost.problem(player, id, skill.level)
		if short != "":
			player.message.emit("%s %s" % [skill.name, short])
			return
		SkillCost.pay(player, id, skill.level)
	player.sp -= sp_cost
	if skill.cd_ms > 0.0:
		cooldowns[id] = skill.cd_ms
	var delay: float = maxf(skill.delay_ms * (1.0 + player.mod("aftercast_pct") / 100.0), 0.0)
	global_ms = delay
	player.start_skill_delay(delay)
	if skill.cast_ms > 0.0 and player.has_buff("or_murmured_hastening"):
		player.remove_buff("or_murmured_hastening")
	if sd.anim.motion != "none":
		player.play_skill_anim()
	player.map.spawn_text(player.position + Vector2(0, player.head_y - 20.0), skill.name + "!", Color(1, 0.6, 0.2), 1.2)
	resolve(sd, skill, target, cell)
	player.stats_changed.emit()


## Runs the skill's effect (everything after the SP and costs were paid).
func resolve(sd: Dictionary, skill: Dictionary, target: Unit, cell: Vector2i) -> void:
	var off: bool = sd.type == "toggle" and player.has_buff(sd.id)
	AudioManager.skill_release(sd.id, off, skill.handler in ["physical_hit", "multi_hit", "magic_hit"])
	var prev := AudioManager.begin_skill(sd.id)
	match skill.handler:
		"heal":
			_spawn_release_fx(sd, skill, target, cell)
			_heal(skill)
		"physical_hit", "multi_hit", "magic_hit":
			_spawn_release_fx(sd, skill, target, cell)
			_damage(sd, skill, target, cell)
		_:
			SkillHandlers.cast(self, sd, skill, target, cell)
	AudioManager.end_skill(prev)


## Casts a skill at no cost with no cast time and no delay: Echo Quill's spells, a random page.
func cast_free(id: String, lv: int, target: Unit) -> void:
	if target == null or target.dead or player.dead:
		return
	var skill := SkillDB.at_level(id, lv)
	var sd := SkillDB.get_skill(id)
	player.map.spawn_text(player.position + Vector2(0, player.head_y - 20.0), skill.name + "!", Color(0.7, 0.85, 1.0), 1.0)
	resolve(sd, skill, target, target.cell)


func _spawn_release_fx(sd: Dictionary, skill: Dictionary, target: Unit, cell: Vector2i) -> void:
	var map := player.map
	var decal: Variant = sd.anim.get("decal")
	for f: Dictionary in sd.anim.fx:
		if not SkillFx.has_fx(f.id):
			continue
		match f.part:
			"release":
				map.add_skill_fx(f.id, player.position, player.facing)
			"proj":
				var to: Vector2 = map.cell_to_world(cell)
				if f.anchor == "caster_to_target":
					map.add_skill_fx(f.id, player.position, player.facing, 0.0, to)
	if decal is Dictionary and decal.style != "warn" and sd.anim.fx.is_empty():
		map.add_skill_decal(decal, map.cell_to_world(cell), player.facing_vector(), 0.6)


func _heal(skill: Dictionary) -> void:
	var amount: int = int(skill.heal)
	player.hp = mini(player.hp + amount, player.max_hp)
	player.map.spawn_text(player.position + Vector2(0, -60), "+%d" % amount, Color(0.4, 1, 0.4))
	player.hp_changed.emit(player)
	for f: Dictionary in SkillDB.get_skill(skill.id).anim.fx:
		if f.part in ["buff", "hit"] and SkillFx.has_fx(f.id):
			player.map.add_skill_fx(f.id, player.position, player.facing)


func _damage(sd: Dictionary, skill: Dictionary, target: Unit, cell: Vector2i) -> void:
	var victims: Array[Unit] = victims_of(sd, skill, target, cell)
	if victims.is_empty():
		return
	var magic: bool = is_magic(sd)
	var mult: float = skill.power / 100.0
	for n in skill.hits:
		if n == 0:
			_hit_all(sd, skill, victims, magic, mult)
		else:
			player.get_tree().create_timer(HIT_GAP_SEC * n).timeout.connect(_hit_all.bind(sd, skill, victims, magic, mult))


func _hit_all(sd: Dictionary, skill: Dictionary, victims: Array[Unit], magic: bool, mult: float) -> void:
	if player.dead:
		return
	var knock: int = int(SkillDB.level_value(skill.id, "knockback", skill.level))
	var prev := AudioManager.begin_skill(skill.id)
	for v in victims:
		if not player.is_alive_target(v):
			continue
		if magic:
			Combat.magic(player, v, mult, skill.element)
		else:
			Combat.resolve(player, v, mult, SKILL_HIT_BONUS, skill.element, true)
		for f: Dictionary in sd.anim.fx:
			var on_target: bool = f.part == "hit" or (f.part == "proj" and f.anchor == "target")
			if on_target and SkillFx.has_fx(f.id):
				player.map.add_skill_fx(f.id, v.position, 0)
		if knock > 0 and not v.dead:
			v.knockback(_step_away(v), knock)
		_roll_status(sd, skill, v)
	AudioManager.end_skill(prev)


func _roll_status(sd: Dictionary, skill: Dictionary, v: Unit) -> void:
	var st: Dictionary = SkillDB.status_at(sd.id, skill.level)
	if st.is_empty() or v.dead:
		return
	var chance: float = SkillDB.level_value(skill.id, "chance", skill.level)
	if chance <= 0.0:
		chance = st.chance
	var dur: float = SkillDB.level_value(skill.id, "dur_ms", skill.level)
	if dur <= 0.0:
		dur = st.dur_ms
	if randf() * 100.0 < chance:
		v.apply_status(st.type, dur / 1000.0, player)


## Skills with a non-weapon element, and magic_hit, ignore DEF and the hit roll.
static func is_magic(sd: Dictionary) -> bool:
	return sd.handler == "magic_hit" or (sd.handler == "multi_hit" and sd.element != null and str(sd.element) != "weapon")


func victims_of(sd: Dictionary, skill: Dictionary, target: Unit, cell: Vector2i) -> Array[Unit]:
	var out: Array[Unit] = []
	var aoe: Variant = sd.aoe
	if not aoe is Dictionary:
		if target != null:
			out.append(target)
		return out
	var center: Vector2i = player.cell if aoe.center == "self" else cell
	var cells: Array[Vector2i] = aoe_cells(aoe, center, player.cell, grid_dir(player))
	var set := {}
	for c in cells:
		set[c] = true
	for u in player.map.units.get_children():
		var m := u as Monster
		if m != null and not m.dead and set.has(m.cell):
			out.append(m)
	return out


## The cells an area covers. `center` is the area's center, `caster` the line/cone start.
static func aoe_cells(aoe: Dictionary, center: Vector2i, caster: Vector2i, dir: Vector2i) -> Array[Vector2i]:
	var n: int = int(aoe.size)
	var out: Array[Vector2i] = []
	match str(aoe.shape):
		"square":
			var r := n / 2
			for x in range(-r, r + 1):
				for y in range(-r, r + 1):
					out.append(center + Vector2i(x, y))
		"circle":
			var r := n / 2.0
			var ri := ceili(r)
			for x in range(-ri, ri + 1):
				for y in range(-ri, ri + 1):
					if Vector2(x, y).length() <= r:
						out.append(center + Vector2i(x, y))
		"cross":
			var r := n / 2
			for i in range(-r, r + 1):
				out.append(center + Vector2i(i, 0))
				if i != 0:
					out.append(center + Vector2i(0, i))
		"line":
			for i in range(1, n + 1):
				out.append(caster + dir * i)
		"cone":
			for x in range(-n, n + 1):
				for y in range(-n, n + 1):
					var off := Vector2i(x, y)
					if off != Vector2i.ZERO and Vector2(off).length() <= n + 0.5 and Vector2(off).normalized().dot(Vector2(dir).normalized()) > 0.3:
						out.append(caster + off)
	return out


## The grid step (each axis -1..1) the unit faces.
static func grid_dir(u: Unit) -> Vector2i:
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
		var screen := u.map.cell_to_world(d) - u.map.cell_to_world(Vector2i.ZERO)
		if SkillFx.facing_of(screen) == u.facing:
			return d
	return Vector2i(0, 1)


func _step_away(v: Unit) -> Vector2i:
	var d: Vector2i = v.cell - player.cell
	return Vector2i(signi(d.x), signi(d.y))
