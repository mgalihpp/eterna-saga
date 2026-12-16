class_name GroundEffect
extends Node2D
## One lasting effect on the ground: a damage zone, a wall that blocks blows, a trap, a portal or a
## song the player is playing. SkillZones creates it (cast) and runs it (tick); this node keeps the
## state, counts the time down, owns the effect sheets and frees everything when it ends.
## `mode` is "zone", "wall", "trap", "portal" or "performance". Every effect joins the group
## GROUP so the map can ask which of them block a blow.

const GROUP := "ground_effects"

var id := ""
var sd: Dictionary = {}
var lv := 1
var owner_unit: Player
var cells: Array[Vector2i] = []
var mode := "zone"
## Seconds left (INF = no timer) and blocks / heals / hits left (-1 = unlimited).
var left := INF
var count := -1
var data: Dictionary = {}
var fx: Array[SkillFx] = []
## True for a song: the area follows the caster.
var follow := false
var _t := 0.0


func setup(owner_p: Player, skill: Dictionary, skill_lv: int, effect_mode: String, area: Array[Vector2i], sec: float) -> void:
	owner_unit = owner_p
	sd = skill
	id = skill.id
	lv = skill_lv
	mode = effect_mode
	cells = area
	left = sec if sec > 0.0 else INF
	name = "Effect_" + id
	add_to_group(GROUP)


func contains(c: Vector2i) -> bool:
	return c in cells


## Seconds since the last SkillZones tick fired, advanced by `delta`; true once `every` passed.
func due(delta: float, every: float) -> bool:
	_t += delta
	if _t >= every:
		_t -= every
		return true
	return false


func end(reason := "") -> void:
	if is_queued_for_deletion():
		return
	SkillZones.on_end(self, reason)
	for f in fx:
		if is_instance_valid(f):
			f.queue_free()
	remove_from_group(GROUP)
	queue_free()


func _process(delta: float) -> void:
	if not is_instance_valid(owner_unit) or owner_unit.dead or owner_unit.map == null:
		end("owner")
		return
	left -= delta
	var prev := AudioManager.begin_skill(id)
	SkillZones.tick(self, delta)
	AudioManager.end_skill(prev)
	if is_queued_for_deletion():
		return
	if left <= 0.0:
		end("time")
	elif count == 0:
		end("used")
