class_name Unit
extends Node2D
## Shared base for anything that walks the tile grid and fights: Player and Monster.
## Movement is RO style: tile by tile along an A* path, ms_per_tile per straight step,
## ~1.4x for a diagonal step. Combat is auto attack: one hit every attack_delay_ms
## while the target is within attack_range tiles.

signal step_finished(cell: Vector2i)
## The unit was given a walk; `goal` is its last cell. The online map tells the server where the player wants to go.
signal walk_started(goal: Vector2i)
## The unit was put on a cell at once (respawn, a gate, a skill jump); the online map tells the server.
signal teleported(cell: Vector2i)
signal died(unit: Unit)
signal hp_changed(unit: Unit)
## Buffs or statuses came or went: the Player recalculates its numbers.
signal buffs_changed

## Timed statuses that stop a unit from acting (the unit still takes hits).
const DISABLING: Array[String] = ["stun", "freeze", "stone", "sleep"]
## Statuses a boss shrugs off.
const STATUS_NAMES: Array[String] = ["stun", "freeze", "stone", "sleep", "poison", "bleed", "blind", "confuse", "silence"]
## Seconds a hit that damaged this unit still counts as "recent" (bosses see through Lie Still).
const RECENT_HIT_SEC := 5.0

const DIR_NAMES: Array[String] = ["S", "SW", "W", "NW", "N", "NE", "E", "SE"]

@export_group("Movement")
## Walk speed in milliseconds per tile (RO default is 150).
@export var ms_per_tile := 150.0

@export_group("Combat")
@export var max_hp := 100
@export var atk_min := 10
@export var atk_max := 12
@export var def := 0
@export var hit := 20
@export var flee := 10
## Critical chance in percent.
@export var crit := 1.0
## Chance in percent to dodge any physical hit ("Lucky").
@export var perfect_dodge := 0.0
## Milliseconds between two auto attacks (lower = faster ASPD).
@export var attack_delay_ms := 1000.0
## Attack reach in tiles (1 = melee, counts diagonals).
@export var attack_range := 1

var map: MovementMap
## Where damage numbers pop up, relative to the feet.
var head_y := -50.0
var cell := Vector2i.ZERO
var facing := 0
var path: Array[Vector2i] = []
var hp := 0
var dead := false
var target: Unit
## Element of the blows this unit deals (ElementDB). The player's is the weapon's.
var atk_element := ElementDB.NEUTRAL
## Element this unit takes damage as, and that element's level (1-4, see ElementDB).
var def_element := ElementDB.NEUTRAL
var def_element_level := 1

## What the unit is: "" (plain), "undead", "demon", "insect", "plant", "brute", "dragon" ... Skills read it.
var race := ""
## "small", "medium" or "large": weapon size penalties read it.
var body_size := "small"
## Buff id -> Buff. See Buff and mod().
var buffs: Dictionary[String, Buff] = {}
## Timed statuses: name (STATUS_NAMES) -> seconds left. Stun keeps its own timer in _stun_t.
var statuses: Dictionary[String, float] = {}
## Seconds the unit may not walk (a snare), though it can still fight.
var _root_t := 0.0
## Seconds since the engine started at the last damage taken, for the "hit within 5 s" rules.
var last_damaged_sec := -1000.0
var _dot_t := 0.0
## Element and level to give back when stone wears off.
var _stone_prev: Array = []

var _moving := false
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _elapsed := 0.0
var _duration := 0.0
var _attack_cd := 0.0
var _chase_cell := Vector2i(-999, -999)
## Visual offsets: a short lunge on attack and a white flash when hit.
var _lunge := Vector2.ZERO
## How far the body slides toward its target on a swing (monsters). The player keeps 0: its attack
## sheets already carry their own small lunge, and a code slide stacked on top made the feet step
## forward and glide back after every swing.
var lunge_px := 10.0
var _flash := 0.0
## Squash and stretch of the sprite (x, y); a hit squashes it, then it springs back.
var _squash := Vector2.ONE
## Status effects: stun blocks steps, attacks and skills; slow stretches every step.
var _stun_t := 0.0
var _slow_t := 0.0
var _slow_pct := 0.0


func _ready() -> void:
	hp = max_hp


func teleport_to(target_cell: Vector2i) -> void:
	var cam := get_node_or_null("Camera2D") as Camera2D
	if cam != null:
		if cam.top_level:
			cam.global_position = map.cell_to_world(target_cell)
		cam.call_deferred("reset_smoothing")
	cell = target_cell
	path.clear()
	_moving = false
	position = map.cell_to_world(cell)
	queue_redraw()
	teleported.emit(cell)


## new_path comes from AStarGrid2D.get_id_path(cell, goal); its first entry is the current cell.
func walk(new_path: Array[Vector2i]) -> void:
	if is_rooted():
		return
	path = new_path.slice(1)
	if not path.is_empty():
		walk_started.emit(path.back())
	if not _moving:
		_start_next_step(0.0)


func walk_to(goal: Vector2i) -> bool:
	if not map.is_walkable(goal):
		return false
	var new_path := map.find_path(cell, goal)
	if new_path.is_empty():
		return false
	walk(new_path)
	return true


func is_moving() -> bool:
	return _moving


func is_alive_target(u: Unit) -> bool:
	return u != null and is_instance_valid(u) and not u.dead and (u.targetable_by(self) if self is Monster else true)


func in_attack_range(other: Unit) -> bool:
	return in_range(other, attack_range)


## Tile distance check (counts diagonals), used for auto attacks and skills.
func in_range(other: Unit, tiles: int) -> bool:
	var d := (other.cell - cell).abs()
	return maxi(d.x, d.y) <= tiles


## One frame of "go hit that unit": walk next to it, then swing every attack_delay_ms.
func update_attack(other: Unit) -> void:
	if is_stunned() or has_status("confuse"):
		return
	if in_attack_range(other):
		path.clear()  # Finish the current step, then stand still and fight.
		if not _moving and _attack_cd <= 0.0 and can_swing():
			_attack(other)
	elif other.cell != _chase_cell or (path.is_empty() and not _moving):
		_chase_cell = other.cell
		var new_path := map.find_path(cell, other.cell)
		if new_path.size() > 1:
			new_path.pop_back()  # Stop on the tile next to the target, not on it.
			walk(new_path)


## False while basic attacks are switched off (Auto Serang with Serangan biasa off): the unit still walks
## into range for its skills but does not swing.
func can_swing() -> bool:
	return true


## Magic ATK range for magic skills. Monsters have no INT, so they use their plain ATK.
func matk_min() -> int:
	return int(atk_min * (1.0 + mod("int_pct") / 100.0))


func matk_max() -> int:
	return int(atk_max * (1.0 + mod("int_pct") / 100.0))


## Turn toward a grid cell without moving.
func face_cell(c: Vector2i) -> void:
	_face(c - cell)


func take_hit(attacker: Unit, amount: int, is_crit: bool, is_miss: bool, miss_text := "Miss", over_time := false, dmg_kind := "") -> void:
	if dead:
		return
	var head := position + Vector2(0, head_y)
	if is_miss:
		AudioManager.on_hit(attacker, self, 0, false, true, over_time)
		map.spawn_text(head, miss_text, Color(0.8, 0.8, 1.0), 1.0, "miss" if miss_text == "Miss" else "")
		return
	if amount > 0:
		last_damaged_sec = Time.get_ticks_msec() / 1000.0
		if statuses.has("sleep") and not over_time:
			statuses.erase("sleep")
			buffs_changed.emit()
	hp = maxi(hp - amount, 0)
	AudioManager.on_hit(attacker, self, amount, is_crit, false, over_time)
	_flash = 0.15
	if GameSettings.squash:
		_squash = Vector2(1.16, 0.84)
	if map.feel != null:
		map.feel.on_hit(attacker, self, is_crit, hp == 0)
	map.spawn_text(head, str(amount) + ("!" if is_crit else ""), Color.WHITE, 1.0, "taken" if self is Player else ("crit" if is_crit else (dmg_kind if dmg_kind != "" else "normal")))
	hp_changed.emit(self)
	queue_redraw()
	if hp == 0:
		_die(attacker)


func _die(_killer: Unit) -> void:
	dead = true
	AudioManager.on_death(self)
	target = null
	path.clear()
	_stun_t = 0.0
	_slow_t = 0.0
	if statuses.has("stone"):
		_end_status("stone")
	statuses.clear()
	strip_buffs(["buff", "debuff", "toggle"])
	died.emit(self)


## True while the unit cannot act: stunned, frozen, turned to stone or asleep.
func is_stunned() -> bool:
	if _stun_t > 0.0:
		return true
	for st in DISABLING:
		if statuses.get(st, 0.0) > 0.0:
			return true
	return false


func has_status(status: String) -> bool:
	return (_stun_t > 0.0 if status == "stun" else statuses.get(status, 0.0) > 0.0)


## Whether a status can land at all: the dead, and bosses, resist every status.
func status_immune(_status: String) -> bool:
	return dead


## Puts a status on the unit for `sec` seconds; false when it is immune. Poison and bleed hurt
## over time, sleep ends on damage, blind cuts HIT and FLEE, silence blocks skills, confuse
## makes a monster wander. `from` gets the credit for the damage.
func apply_status(status: String, sec: float, from: Unit = null) -> bool:
	if dead or sec <= 0.0 or status_immune(status):
		return false
	if status == "stun":
		apply_stun(sec)
		AudioManager.status_applied(self, status)
		return true
	if not status in STATUS_NAMES:
		return false
	statuses[status] = maxf(statuses.get(status, 0.0), sec)
	if status in ["freeze", "stone", "sleep"]:
		path.clear()
	if status == "stone" and _stone_prev.is_empty():
		_stone_prev = [def_element, def_element_level]
		def_element = "batu"
		def_element_level = 1
	AudioManager.status_applied(self, status)
	if from != null:
		set_meta("status_from", from)
	if map != null:
		map.spawn_text(position + Vector2(0, head_y - 12.0), STATUS_TEXT.get(status, status), STATUS_COLOR.get(status, Color.WHITE))
	buffs_changed.emit()
	return true


func clear_status(status: String) -> void:
	if status == "stun":
		_stun_t = 0.0
	else:
		statuses.erase(status)
		_end_status(status)
	buffs_changed.emit()


func clear_statuses(which: Array) -> int:
	var n := 0
	for st: String in which:
		if has_status(st):
			clear_status(st)
			n += 1
	return n


# --- buffs ---------------------------------------------------------------------

func add_buff(b: Buff) -> void:
	buffs[b.id] = b
	buffs_changed.emit()


func remove_buff(id: String) -> bool:
	var b: Buff = buffs.get(id)
	var had := buffs.erase(id)
	if had:
		SkillBuffs.on_ended(self, b)
		buffs_changed.emit()
	return had


func has_buff(id: String) -> bool:
	return buffs.has(id)


func get_buff(id: String) -> Buff:
	return buffs.get(id)


## Sum of one modifier key over every buff, debuff and toggle on the unit.
func mod(key: String) -> float:
	var total := 0.0
	for id in buffs:
		total += buffs[id].mod(key)
	return total


## Removes every buff of the kinds given ("buff", "debuff"); returns how many went.
func strip_buffs(kinds: Array) -> int:
	var gone: Array[String] = []
	for id in buffs:
		if buffs[id].kind in kinds:
			gone.append(id)
	for id in gone:
		var ended: Buff = buffs[id]
		buffs.erase(id)
		SkillBuffs.on_ended(self, ended)
	if not gone.is_empty():
		buffs_changed.emit()
	return gone.size()


## Hits the unit may still ignore a flinch for (Unbowed Stance); spends one when `spend`.
func _tick_buffs(delta: float) -> void:
	var gone: Array[String] = []
	for id in buffs:
		var b: Buff = buffs[id]
		b.left -= delta
		if b.left <= 0.0 or b.count == 0:
			gone.append(id)
	for id in gone:
		var ended: Buff = buffs[id]
		buffs.erase(id)
		SkillBuffs.on_ended(self, ended)
		_on_buff_ended(id)
	if not gone.is_empty():
		buffs_changed.emit()
	var changed := false
	for st in statuses.keys():
		statuses[st] -= delta
		if statuses[st] <= 0.0:
			statuses.erase(st)
			_end_status(st)
			changed = true
	_root_t = maxf(_root_t - delta, 0.0)
	if not statuses.is_empty():
		_dot_t += delta
		if _dot_t >= 1.0:
			_dot_t -= 1.0
			_status_tick()
	else:
		_dot_t = 0.0
	if changed:
		buffs_changed.emit()


func _end_status(status: String) -> void:
	if status == "stone" and not _stone_prev.is_empty():
		def_element = _stone_prev[0]
		def_element_level = _stone_prev[1]
		_stone_prev = []


## A buff ran out by itself (override for per-buff goodbyes).
func _on_buff_ended(_id: String) -> void:
	pass


## One second of poison, bleed or stone: a slice of max HP, which may kill a monster.
func _status_tick() -> void:
	var from: Unit = get_meta("status_from") if has_meta("status_from") and is_instance_valid(get_meta("status_from")) else null
	for st in ["poison", "bleed"]:
		if statuses.get(st, 0.0) > 0.0 and not dead:
			var amount := maxi(int(max_hp * (0.02 if st == "poison" else 0.015)), 1)
			if self is Player:
				amount = mini(amount, maxi(hp - 1, 0))
			if amount > 0:
				take_hit(from, amount, false, false, "", true, "dot")
	if statuses.get("stone", 0.0) > 0.0 and not dead and hp > max_hp * 0.25:
		hp = maxi(hp - maxi(int(max_hp * 0.01), 1), int(max_hp * 0.25))
		hp_changed.emit(self)


## True while a snare or a lock keeps the unit from walking.
func is_rooted() -> bool:
	return _root_t > 0.0


func root(sec: float) -> void:
	if dead:
		return
	_root_t = maxf(_root_t, sec)
	path.clear()


## Hit and flee after buffs and blindness.
func hit_now() -> float:
	return hit + mod("hit") - (25.0 if has_status("blind") else 0.0)


func flee_now() -> float:
	return flee + mod("flee") - (10.0 if has_status("blind") else 0.0) + (flee * mod("agi_pct") / 100.0 if not self is Player else 0.0)


## DEF after percent buffs and debuffs.
func def_now() -> int:
	var pct := mod("def_pct") + mod("soft_def_pct") + (0.0 if self is Player else mod("vit_pct"))
	return maxi(int(def * (1.0 + pct / 100.0)) + int(mod("def_soft")), 0)


## Multiplier on every blow from percent ATK buffs and debuffs.
func atk_mult_now() -> float:
	return maxf(1.0 + mod("atk_pct") / 100.0, 0.0)


func atk_flat_now() -> int:
	return int(mod("atk"))


## Milliseconds between auto attacks after ASPD buffs and debuffs.
func attack_delay_now() -> float:
	return attack_delay_ms / clampf(1.0 + mod("aspd_pct") / 100.0, 0.2, 4.0)


## A debuff or buff's walk speed change, folded into step_time_factor().
func move_factor() -> float:
	return 1.0 / clampf(1.0 + (mod("move_pct") + mod("move_speed_pct")) / 100.0, 0.2, 4.0)


## Whether this unit can be picked as a target by `by` right now (Lie Still, hiding).
func targetable_by(by: Unit) -> bool:
	if dead:
		return false
	if has_buff("fl_lie_still") or has_buff("pw_dusk_burrow") or has_buff("sh_umbral_veil"):
		if has_buff("fl_lie_still"):
			return by is Monster and (by as Monster).boss and Time.get_ticks_msec() / 1000.0 - last_damaged_sec < RECENT_HIT_SEC
		var m := by as Monster
		return m != null and (m.boss or m.race in ["insect", "demon"])
	return true


func apply_stun(sec: float) -> void:
	if dead:
		return
	_stun_t = maxf(_stun_t, sec)
	map.spawn_text(position + Vector2(0, head_y - 12.0), "Pingsan!", Color(1, 0.9, 0.3))


## Walk speed drops by pct (0.3 = 30% slower) for sec seconds.
const STATUS_TEXT := {
	"freeze": "Beku!", "stone": "Batu!", "sleep": "Tidur!", "poison": "Racun!", "bleed": "Berdarah!",
	"blind": "Buta!", "confuse": "Bingung!", "silence": "Bisu!",
}
const STATUS_COLOR := {
	"freeze": Color(0.6, 0.9, 1.0), "stone": Color(0.7, 0.7, 0.7), "sleep": Color(0.7, 0.7, 1.0),
	"poison": Color(0.7, 0.4, 0.9), "bleed": Color(1, 0.3, 0.3), "blind": Color(0.5, 0.5, 0.5),
	"confuse": Color(1, 0.7, 0.9), "silence": Color(0.8, 0.8, 0.8),
}


func apply_slow(pct: float, sec: float) -> void:
	if dead:
		return
	_slow_pct = pct
	_slow_t = maxf(_slow_t, sec)
	map.spawn_text(position + Vector2(0, head_y - 12.0), "Lambat!", Color(0.6, 1, 0.5))


func is_slowed() -> bool:
	return _slow_t > 0.0


## How much longer each step takes right now (1.0 = normal).
func step_time_factor() -> float:
	return (1.0 / (1.0 - _slow_pct) if is_slowed() else 1.0) * move_factor()


## Shoves the unit up to `tiles` cells along grid direction dir (each axis -1, 0 or 1),
## stopping in front of the first blocked cell. Cancels its walk. Returns the cells moved.
func knockback(dir: Vector2i, tiles: int) -> int:
	if dead or dir == Vector2i.ZERO or (is_rooted() and has_buff("ol_lockstep_duel_lock")):
		return 0
	var dest := cell
	for i in tiles:
		if not map.is_walkable(dest + dir):
			break
		dest += dir
	var moved := maxi(absi(dest.x - cell.x), absi(dest.y - cell.y))
	if moved > 0:
		slide_to(dest, 90.0 * moved)
	return moved


## Fast straight move to dest over ms milliseconds, ignoring the path finder (knockback, charge).
## Safe mid-step: starts from wherever the unit is drawn right now.
func slide_to(dest: Vector2i, ms: float) -> void:
	path.clear()
	_from = position
	_to = map.cell_to_world(dest)
	cell = dest
	_duration = maxf(ms, 1.0)
	_elapsed = 0.0
	_moving = true


func _attack(other: Unit) -> void:
	AudioManager.swing(self)
	_face(other.cell - cell)
	_attack_cd = attack_delay_now()
	_lunge = (other.position - position).normalized() * lunge_px
	_deliver_blow(other)


## The blow reaches its target (right away; the player's ranged attacks fly first, see Player).
func _deliver_blow(other: Unit) -> void:
	Combat.resolve(self, other)


## Extra true damage each of this unit's blows carries (Chi Pearls); it also lands on a miss.
func pearl_damage() -> int:
	return 0


## Damage factor from weapon vs. the defender's size (an axe against a small monster).
func size_factor(_defender: Unit) -> float:
	return 1.0


## Damage factor for a blow of this element (field and weapon buffs).
func element_boost(_element: String) -> float:
	return 1.0


## A blow of this unit just landed for `dmg` (steal habits, weapon wear ...).
func on_blow_landed(_defender: Unit, _dmg: int, _skill: bool) -> void:
	pass


## Subclasses put their per-frame brain here.
func _tick(_delta: float) -> void:
	pass


func _process(delta: float) -> void:
	_attack_cd -= delta * 1000.0
	_lunge = _lunge.move_toward(Vector2.ZERO, 60.0 * delta)
	_flash = maxf(_flash - delta, 0.0)
	_squash = _squash.move_toward(Vector2.ONE, 1.6 * delta)
	_stun_t = maxf(_stun_t - delta, 0.0)
	_slow_t = maxf(_slow_t - delta, 0.0)
	_tick_buffs(delta)
	if not _moving and not path.is_empty() and not is_stunned() and not is_rooted():
		_start_next_step(0.0)  # Resume a walk that a stun held back.
	if _moving:
		_elapsed += delta * 1000.0
		position = _from.lerp(_to, minf(_elapsed / _duration, 1.0))
		if _elapsed >= _duration:
			_moving = false
			step_finished.emit(cell)
			_start_next_step(_elapsed - _duration)
	_tick(delta)
	if map == null or map.view_rect.grow(240.0).has_point(position):
		queue_redraw()


func _start_next_step(carry_ms: float) -> void:
	if path.is_empty() or is_stunned() or is_rooted():
		return
	var next: Vector2i = path.pop_front()
	var step := next - cell
	_face(step)
	_from = map.cell_to_world(cell)
	_to = map.cell_to_world(next)
	cell = next
	_duration = ms_per_tile * (1.4 if step.x != 0 and step.y != 0 else 1.0) * step_time_factor()
	_elapsed = carry_ms
	_moving = true


func _face(step: Vector2i) -> void:
	if step == Vector2i.ZERO:
		return
	var screen_dir := map.cell_to_world(step) - map.cell_to_world(Vector2i.ZERO)
	facing = wrapi(roundi((screen_dir.angle() - PI / 2.0) / (PI / 4.0)), 0, 8)


## The facing row to draw: the 8 pictures are cut for the first view, so a turned camera shifts the row.
func view_facing() -> int:
	return wrapi(facing - CameraRig.steps, 0, 8)


func facing_vector() -> Vector2:
	return Vector2.DOWN.rotated(facing * PI / 4.0)


static var _blob: GradientTexture2D


## A soft blob shadow: one radial-gradient texture, squashed to an ellipse.
func draw_shadow(radius: float) -> void:
	if not GameSettings.shadows:
		return
	if _blob == null:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0.42))
		g.set_color(1, Color(0, 0, 0, 0.0))
		g.add_point(0.55, Color(0, 0, 0, 0.28))
		_blob = GradientTexture2D.new()
		_blob.gradient = g
		_blob.fill = GradientTexture2D.FILL_RADIAL
		_blob.fill_from = Vector2(0.5, 0.5)
		_blob.fill_to = Vector2(1.0, 0.5)
		_blob.width = 64
		_blob.height = 64
	var r := radius * 1.25
	draw_texture_rect(_blob, Rect2(-r, -r * 0.5, r * 2.0, r), false)


## Overhead bars (ui_spec: under the feet, HP 60x6, SP 60x5 for party members).
func draw_hp_bar(y: float, width := 60.0, height := 6.0) -> void:
	var r := Rect2(-width / 2.0, y, width, height)
	draw_rect(r, Color(0, 0, 0, 0.7))
	var pct := float(hp) / float(max_hp)
	var col := Color(0.3, 0.9, 0.3) if pct > 0.5 else (Color(1, 0.8, 0.2) if pct > 0.25 else Color(1, 0.3, 0.3))
	draw_rect(Rect2(r.position + Vector2(1, 1), Vector2((width - 2) * pct, height - 2.0)), col)
