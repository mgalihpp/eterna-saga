class_name Unit
extends Node2D
## Shared base for anything that walks the tile grid and fights: Player and Monster.
## Movement is RO style: tile by tile along an A* path, ms_per_tile per straight step,
## ~1.4x for a diagonal step. Combat is auto attack: one hit every attack_delay_ms
## while the target is within attack_range tiles.

signal step_finished(cell: Vector2i)
signal died(unit: Unit)
signal hp_changed(unit: Unit)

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

var _moving := false
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _elapsed := 0.0
var _duration := 0.0
var _attack_cd := 0.0
var _chase_cell := Vector2i(-999, -999)
## Visual offsets: a short lunge on attack and a white flash when hit.
var _lunge := Vector2.ZERO
var _flash := 0.0
## Status effects: stun blocks steps, attacks and skills; slow stretches every step.
var _stun_t := 0.0
var _slow_t := 0.0
var _slow_pct := 0.0


func _ready() -> void:
	hp = max_hp


func teleport_to(target_cell: Vector2i) -> void:
	cell = target_cell
	path.clear()
	_moving = false
	position = map.cell_to_world(cell)
	queue_redraw()


## new_path comes from AStarGrid2D.get_id_path(cell, goal); its first entry is the current cell.
func walk(new_path: Array[Vector2i]) -> void:
	path = new_path.slice(1)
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
	return u != null and is_instance_valid(u) and not u.dead


func in_attack_range(other: Unit) -> bool:
	return in_range(other, attack_range)


## Tile distance check (counts diagonals), used for auto attacks and skills.
func in_range(other: Unit, tiles: int) -> bool:
	var d := (other.cell - cell).abs()
	return maxi(d.x, d.y) <= tiles


## One frame of "go hit that unit": walk next to it, then swing every attack_delay_ms.
func update_attack(other: Unit) -> void:
	if is_stunned():
		return
	if in_attack_range(other):
		path.clear()  # Finish the current step, then stand still and fight.
		if not _moving and _attack_cd <= 0.0:
			_attack(other)
	elif other.cell != _chase_cell or (path.is_empty() and not _moving):
		_chase_cell = other.cell
		var new_path := map.find_path(cell, other.cell)
		if new_path.size() > 1:
			new_path.pop_back()  # Stop on the tile next to the target, not on it.
			walk(new_path)


## Magic ATK range for magic skills. Monsters have no INT, so they use their plain ATK.
func matk_min() -> int:
	return atk_min


func matk_max() -> int:
	return atk_max


## Turn toward a grid cell without moving.
func face_cell(c: Vector2i) -> void:
	_face(c - cell)


func take_hit(attacker: Unit, amount: int, is_crit: bool, is_miss: bool, miss_text := "Miss") -> void:
	if dead:
		return
	var head := position + Vector2(0, head_y)
	if is_miss:
		map.spawn_text(head, miss_text, Color(0.8, 0.8, 1.0))
		return
	hp = maxi(hp - amount, 0)
	_flash = 0.15
	map.spawn_text(head, str(amount) + ("!" if is_crit else ""), Color(1, 0.85, 0.2) if is_crit else Color.WHITE, 1.4 if is_crit else 1.0)
	hp_changed.emit(self)
	queue_redraw()
	if hp == 0:
		_die(attacker)


func _die(_killer: Unit) -> void:
	dead = true
	target = null
	path.clear()
	_stun_t = 0.0
	_slow_t = 0.0
	died.emit(self)


func is_stunned() -> bool:
	return _stun_t > 0.0


func apply_stun(sec: float) -> void:
	if dead:
		return
	_stun_t = maxf(_stun_t, sec)
	map.spawn_text(position + Vector2(0, head_y - 12.0), "Pingsan!", Color(1, 0.9, 0.3))


## Walk speed drops by pct (0.3 = 30% slower) for sec seconds.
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
	return 1.0 / (1.0 - _slow_pct) if is_slowed() else 1.0


## Shoves the unit up to `tiles` cells along grid direction dir (each axis -1, 0 or 1),
## stopping in front of the first blocked cell. Cancels its walk. Returns the cells moved.
func knockback(dir: Vector2i, tiles: int) -> int:
	if dead or dir == Vector2i.ZERO:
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
	_face(other.cell - cell)
	_attack_cd = attack_delay_ms
	_lunge = (other.position - position).normalized() * 10.0
	Combat.resolve(self, other)


## Subclasses put their per-frame brain here.
func _tick(_delta: float) -> void:
	pass


func _process(delta: float) -> void:
	_attack_cd -= delta * 1000.0
	_lunge = _lunge.move_toward(Vector2.ZERO, 60.0 * delta)
	_flash = maxf(_flash - delta, 0.0)
	_stun_t = maxf(_stun_t - delta, 0.0)
	_slow_t = maxf(_slow_t - delta, 0.0)
	if not _moving and not path.is_empty() and not is_stunned():
		_start_next_step(0.0)  # Resume a walk that a stun held back.
	if _moving:
		_elapsed += delta * 1000.0
		position = _from.lerp(_to, minf(_elapsed / _duration, 1.0))
		if _elapsed >= _duration:
			_moving = false
			step_finished.emit(cell)
			_start_next_step(_elapsed - _duration)
	_tick(delta)
	queue_redraw()


func _start_next_step(carry_ms: float) -> void:
	if path.is_empty() or is_stunned():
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


func facing_vector() -> Vector2:
	return Vector2.DOWN.rotated(facing * PI / 4.0)


func draw_shadow(radius: float) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	draw_circle(Vector2.ZERO, radius, Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO)


func draw_hp_bar(y: float, width := 36.0) -> void:
	var r := Rect2(-width / 2.0, y, width, 5)
	draw_rect(r, Color(0, 0, 0, 0.7))
	var pct := float(hp) / float(max_hp)
	var col := Color(0.3, 0.9, 0.3) if pct > 0.5 else (Color(1, 0.8, 0.2) if pct > 0.25 else Color(1, 0.3, 0.3))
	draw_rect(Rect2(r.position + Vector2(1, 1), Vector2((width - 2) * pct, 3)), col)
