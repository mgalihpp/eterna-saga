class_name Mossback
extends Monster
## Mini boss of the grassland. Fights like any aggressive monster, plus three telegraphed
## skills, one at a time:
## - Seruduk Lumut: charges 4 tiles in a straight line, 200% ATK and a 2 tile knockback.
## - Awan Spora: spore cloud 2 tiles around itself, 60% ATK and 30% slow for 4 s.
## - Hentak Akar: root slam in a 3 tile cone in front, 120% ATK and 1 s stun.
##   Only below half HP.
## Each skill first winds up (tell) with a ground decal over exactly the tiles it will hit,
## then lands on whoever is still standing on one of them. Step off to dodge.

enum Skill { NONE, CHARGE, SPORE, ROOT }

const SKILLS := {
	Skill.CHARGE: {"name": "Seruduk Lumut", "audio": "seruduk_lumut", "tell": 1.0, "cd": 12.0, "atk": 2.0,
		"tell_anim": "sk1_tell", "act_anim": "sk1_run", "color": Color(1.0, 0.2, 0.15), "style": "line"},
	Skill.SPORE: {"name": "Awan Spora", "audio": "awan_spora", "tell": 0.8, "cd": 15.0, "atk": 0.6,
		"tell_anim": "sk2_tell", "act_anim": "sk2_cast", "color": Color(0.45, 0.95, 0.3), "style": "circle"},
	Skill.ROOT: {"name": "Hentak Akar", "audio": "hentak_akar", "tell": 1.2, "cd": 18.0, "atk": 1.2,
		"tell_anim": "sk3_tell", "act_anim": "sk3_slam", "color": Color(0.95, 0.55, 0.15), "style": "cone"},
}
const CHARGE_TILES := 4
const CHARGE_PUSH := 2
const CHARGE_MS_PER_TILE := 90.0
const SPORE_RADIUS := 2
const SLOW_PCT := 0.3
const SLOW_SEC := 4.0
const CONE_TILES := 3
const STUN_SEC := 1.0
## Breather between two skills, so normal attacks happen in between.
const SKILL_GAP := 3.0

var skill := Skill.NONE
## Tiles the current skill hits: drawn by the decal, checked when it lands.
var skill_cells: Array[Vector2i] = []
var decal: GroundDecal
var cooldowns := {Skill.CHARGE: 0.0, Skill.SPORE: 0.0, Skill.ROOT: 0.0}
var _gap := 2.0
var _telling := false
var _skill_t := 0.0
## Seconds until the blow of the act phase lands; < 0 = already landed or none.
var _hit_t := -1.0
var _dir := Vector2i.ZERO


func is_ready(s: Skill) -> bool:
	return cooldowns[s] <= 0.0


## Which skill fits the target's position right now, or NONE.
func choose_skill(other: Unit) -> Skill:
	var dir := _grid_dir(other.cell)
	if hp * 2 < max_hp and is_ready(Skill.ROOT) and other.cell in cone_cells(dir):
		return Skill.ROOT
	if is_ready(Skill.SPORE) and other.cell in spore_cells():
		return Skill.SPORE
	if is_ready(Skill.CHARGE) and not in_range(other, 1) and other.cell in charge_cells(dir):
		return Skill.CHARGE
	return Skill.NONE


## Starts the wind-up of s aimed at other. False while another skill is still running.
func start_skill(s: Skill, other: Unit) -> bool:
	if skill != Skill.NONE or dead or s == Skill.NONE:
		return false
	var info: Dictionary = SKILLS[s]
	skill = s
	path.clear()
	pending_target = null
	_dir = _grid_dir(other.cell)
	_face(_dir)
	match s:
		Skill.CHARGE: skill_cells = charge_cells(_dir)
		Skill.SPORE: skill_cells = spore_cells()
		Skill.ROOT: skill_cells = cone_cells(_dir)
	decal = map.add_decal(skill_cells, info.color, info.tell, info.style, position, _dir)
	hold_anim = info.tell_anim
	play(hold_anim)
	_telling = true
	_skill_t = info.tell
	_hit_t = -1.0
	AudioManager.monster_skill(self, info.audio, "warn")
	map.spawn_text(position + Vector2(0, head_y - 18.0), info.name + "!", Color(1, 0.6, 0.15), 1.3)
	return true


func charge_cells(dir: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for k in range(1, CHARGE_TILES + 1):
		if not map.is_walkable(cell + dir * k):
			break
		out.append(cell + dir * k)
	return out


func spore_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(-SPORE_RADIUS, SPORE_RADIUS + 1):
		for x in range(-SPORE_RADIUS, SPORE_RADIUS + 1):
			var c := cell + Vector2i(x, y)
			if x * x + y * y <= SPORE_RADIUS * SPORE_RADIUS + 1 and map.is_walkable(c):
				out.append(c)
	return out


## Tiles within CONE_TILES whose direction is at most 45 degrees off the facing.
func cone_cells(dir: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var fwd := Vector2(dir).normalized()
	for y in range(-CONE_TILES, CONE_TILES + 1):
		for x in range(-CONE_TILES, CONE_TILES + 1):
			var off := Vector2i(x, y)
			var c := cell + off
			if off != Vector2i.ZERO and Vector2(off).normalized().dot(fwd) >= cos(PI / 4.0) - 0.001 and map.is_walkable(c):
				out.append(c)
	return out


func _think_ai(delta: float) -> void:
	for s in cooldowns:
		cooldowns[s] = maxf(cooldowns[s] - delta, 0.0)
	_gap = maxf(_gap - delta, 0.0)
	if skill != Skill.NONE:
		_update_skill(delta)
		return
	super(delta)
	if is_alive_target(target) and not _moving and pending_target == null and not _returning and _gap <= 0.0:
		start_skill(choose_skill(target), target)


func _update_skill(delta: float) -> void:
	var info: Dictionary = SKILLS[skill]
	_skill_t -= delta
	if _telling:
		if _skill_t > 0.0:
			return
		_telling = false
		if is_instance_valid(decal):
			decal.queue_free()
		decal = null
		hold_anim = info.act_anim
		play(hold_anim)
		match skill:
			Skill.CHARGE:
				_land()
				var end: Vector2i = skill_cells.back() if not skill_cells.is_empty() else cell
				var tiles := maxi(absi(end.x - cell.x), absi(end.y - cell.y))
				slide_to(end, CHARGE_MS_PER_TILE * tiles)
				_skill_t = CHARGE_MS_PER_TILE * tiles / 1000.0 + 0.15
			_:
				_hit_t = anims[info.act_anim].hit_frame * anims[info.act_anim].ms / 1000.0
				_skill_t = anim_length_ms(info.act_anim) / 1000.0
	if _hit_t >= 0.0:
		_hit_t -= delta
		if _hit_t <= 0.0:
			_hit_t = -1.0
			_land()
	if _skill_t <= 0.0 and not _moving:
		_end_skill()


## The blow: hits the player only if they are still on one of the marked tiles.
func _land() -> void:
	var info: Dictionary = SKILLS[skill]
	var p := map.player
	AudioManager.monster_skill(self, info.audio, "release")
	if skill == Skill.ROOT:
		AudioManager.play_at("sk_zone_earth", position)  # The root slam shakes the ground.
	if skill != Skill.CHARGE:
		map.add_decal(skill_cells, info.color, 0.45, "burst")
	if not is_alive_target(p) or not p.cell in skill_cells:
		return
	Combat.area(self, p, info.atk)
	match skill:
		Skill.CHARGE: p.knockback(_dir, CHARGE_PUSH)
		Skill.SPORE: p.apply_slow(SLOW_PCT, SLOW_SEC)
		Skill.ROOT: p.apply_stun(STUN_SEC)


## The wind-up is on (the tell); a Redacted Line may cut it short.
func is_casting() -> bool:
	return skill != Skill.NONE and _telling


func interrupt_cast() -> void:
	if not is_casting():
		return
	_telling = false
	if is_instance_valid(decal):
		decal.queue_free()
	decal = null
	_end_skill()


func _end_skill() -> void:
	cooldowns[skill] = SKILLS[skill].cd
	skill = Skill.NONE
	hold_anim = ""
	_gap = SKILL_GAP
	_chase_cell = Vector2i(-999, -999)
	_attack_cd = maxf(_attack_cd, 400.0)


func _die(killer: Unit) -> void:
	if is_instance_valid(decal):
		decal.queue_free()
	decal = null
	skill = Skill.NONE
	super(killer)


## One grid step (each axis -1, 0 or 1) pointing from here toward c.
func _grid_dir(c: Vector2i) -> Vector2i:
	var d := (c - cell).sign()
	return d if d != Vector2i.ZERO else Vector2i(0, 1)
