class_name Summon
extends Node2D
## Something a skill puts on the map that is not a unit: an ice block of the Glacier Rampart (solid,
## melts 50 HP a second), a Blisterbloat orb (bursts for half its remaining HP), a Sprout Sentry
## (shoots the nearest monster) or the Vial Familiar (follows its owner, bites). Monsters never
## pick one as a target. SkillSummons creates them; this node counts time and draws itself.

const GROUP := "summons"
const MELT_PER_SEC := 50.0
const COLORS := {
	"wall": Color(0.7, 0.9, 1.0), "orb": Color(0.85, 0.5, 0.95), "sentry": Color(0.4, 0.85, 0.35),
	"familiar": Color(0.7, 0.55, 0.9),
}

var kind := "wall"
var owner_unit: Player
var cell := Vector2i.ZERO
var hp := 0.0
var max_hp := 0.0
var left := INF
var power := 0.0
var skill_id := ""
var data: Dictionary = {}
var _t := 0.0


func setup(k: String, owner_p: Player, at: Vector2i, life: float, health := 0.0) -> void:
	kind = k
	owner_unit = owner_p
	cell = at
	left = life if life > 0.0 else INF
	hp = health
	max_hp = health
	position = owner_p.map.cell_to_world(at)
	add_to_group(GROUP)
	if kind == "wall":
		owner_p.map.astar.set_point_solid(at, true)


func _process(delta: float) -> void:
	if not is_instance_valid(owner_unit) or owner_unit.dead:
		end()
		return
	left -= delta
	match kind:
		"wall":
			hp -= MELT_PER_SEC * delta
		"sentry":
			_t += delta
			if _t >= 1.5:
				_t = 0.0
				_shoot()
		"familiar":
			_follow(delta)
	if left <= 0.0 or (kind == "wall" and hp <= 0.0):
		end()
	queue_redraw()


func end() -> void:
	if is_queued_for_deletion():
		return
	if kind == "wall" and is_instance_valid(owner_unit) and owner_unit.map != null:
		owner_unit.map.astar.set_point_solid(cell, false)
		AudioManager.skill_event(skill_id, "impact", position)  # The ice block shatters.
	if kind == "orb" and is_instance_valid(owner_unit):
		SkillSummons.burst(self)
	for f: Variant in data.get("fx", []):
		if is_instance_valid(f):
			(f as SkillFx).queue_free()
	remove_from_group(GROUP)
	queue_free()


## The nearest monster within reach takes a sentry's shot.
func _shoot() -> void:
	var best: Monster
	var best_d := 99
	for u in owner_unit.map.units.get_children():
		var m := u as Monster
		if m == null or m.dead:
			continue
		var d := maxi(absi(m.cell.x - cell.x), absi(m.cell.y - cell.y))
		if d <= int(data.get("reach", 3)) and d < best_d:
			best = m
			best_d = d
	if best != null:
		var dmg := int(owner_unit.atk_max * power / 100.0)
		var prev := AudioManager.begin_skill(skill_id)
		Combat.fixed(owner_unit, best, dmg, "", "melee")
		AudioManager.end_skill(prev)


func _follow(delta: float) -> void:
	_t += delta
	if _t < 2.0:
		return
	_t = 0.0
	var best: Monster
	for u in owner_unit.map.units.get_children():
		var m := u as Monster
		if m != null and not m.dead and Defense.tiles_between(owner_unit, m) <= 2:
			best = m
			break
	if best != null:
		var prev := AudioManager.begin_skill(skill_id)
		Combat.fixed(owner_unit, best, int(owner_unit.atk_max * 0.5), "", "melee")
		AudioManager.end_skill(prev)


func _draw() -> void:
	var c: Color = COLORS.get(kind, Color.WHITE)
	match kind:
		"wall":
			draw_rect(Rect2(-16, -28, 32, 28), c.darkened(0.2 * (1.0 - clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0))))
			draw_rect(Rect2(-16, -28, 32, 28), Color.WHITE, false, 2.0)
		"orb":
			draw_circle(Vector2(0, -20), 14.0, Color(c, 0.7))
			draw_arc(Vector2(0, -20), 14.0, 0.0, TAU, 20, Color.WHITE, 2.0)
		"sentry":
			draw_line(Vector2(0, 0), Vector2(0, -16), c, 3.0)
			draw_circle(Vector2(-5, -18), 5.0, c)
			draw_circle(Vector2(5, -18), 5.0, c)
		"familiar":
			draw_circle(Vector2(0, -10), 10.0, c)
			draw_circle(Vector2(-3, -12), 2.0, Color.BLACK)
			draw_circle(Vector2(3, -12), 2.0, Color.BLACK)
