class_name SkillFxPlayer
## Plays the effect sheets a skill lists in its "anim.fx", one rule per (part, anchor, spawn)
## combination of the data (RULES). `parts` picks which parts to play now: the caster plays "cast"
## while winding up and "release", "proj", "summon", "buff" ... when the skill resolves.
## Rules by anchor:
## - caster: at the caster (loops end after `life`).
## - target: on the first target for "once", on each for "per_target".
## - ground: on the cell; "scatter" drops several over the area's cells.
## - caster_to_target: a projectile or bird flying to the first target or the cell ("summon" flies
##   there and back); a looping aura or buff is a beam between the caster and each target.

## Every combination in skills_all.json -> the rule that plays it. A test keeps this complete.
const RULES := {
	"aura|caster|loop": "stay", "aura|caster|once": "stay", "aura|caster_to_target|loop": "beam", "aura|target|loop": "stay_on_target",
	"buff|caster|loop": "stay", "buff|caster|once": "stay", "buff|caster_to_target|loop": "beam", "buff|target|loop": "stay_on_target",
	"buff|target|once": "on_target", "buff|target|per_target": "on_each",
	"cast|caster|loop": "stay", "cast|caster|once": "stay", "cast|ground|scatter": "scatter",
	"hit|caster|once": "stay", "hit|caster_to_target|per_target": "fly_each", "hit|ground|once": "on_cell",
	"hit|ground|scatter": "scatter", "hit|target|once": "on_target", "hit|target|per_target": "on_each",
	"proj|caster|once": "stay", "proj|caster_to_target|once": "fly", "proj|caster_to_target|per_target": "fly_each",
	"proj|ground|scatter": "scatter", "proj|target|per_target": "on_each",
	"release|caster|once": "stay", "release|caster_to_target|once": "fly", "release|ground|once": "on_cell", "release|target|once": "on_target",
	"summon|caster|once": "stay", "summon|caster_to_target|once": "bird", "summon|ground|loop": "on_cell",
	"summon|ground|once": "on_cell", "summon|ground|per_target": "on_each_cell", "summon|ground|scatter": "scatter",
	"trap|ground|loop": "on_cell", "trap|target|loop": "on_target",
	"zone|caster|loop": "stay", "zone|ground|loop": "on_cell", "zone|ground|scatter": "scatter", "zone|target|once": "on_target",
}
## How many sheets a scatter drops.
const SCATTER_COUNT := 6


static func rule_for(f: Dictionary) -> String:
	return RULES.get("%s|%s|%s" % [f.part, f.anchor, f.spawn], "")


## Plays every effect of `sd` whose part is in `parts`. Returns the nodes made (loops included),
## so the owner of a lasting effect can free them. `cells` are the area for scatter rules.
static func play(map: MovementMap, sd: Dictionary, parts: Array, caster: Unit, targets: Array, cell: Vector2i, life := 0.0, cells: Array = [], reach_tiles := 0.0) -> Array[SkillFx]:
	var made: Array[SkillFx] = []
	var first: Unit = targets[0] if not targets.is_empty() else null
	var ground := map.cell_to_world(cell)
	for f: Dictionary in sd.anim.fx:
		if not f.part in parts or not SkillFx.has_fx(f.id):
			continue
		var loop_life := life if f.spawn == "loop" or SkillFx.meta(f.id).get("loop", false) else 0.0
		match rule_for(f):
			"stay":
				made.append(map.add_skill_fx(f.id, caster.position, caster.facing, loop_life))
			"stay_on_target", "on_target":
				var t: Unit = first if first != null else caster
				made.append(map.add_skill_fx(f.id, t.position, t.facing, loop_life))
			"on_each":
				for t: Unit in (targets if not targets.is_empty() else [caster]):
					made.append(map.add_skill_fx(f.id, t.position, t.facing, loop_life))
			"on_cell":
				made.append(map.add_skill_fx(f.id, ground, 0, loop_life))
			"on_each_cell":
				made.append(map.add_skill_fx(f.id, ground, 0, loop_life))
			"scatter":
				var pool: Array = cells if not cells.is_empty() else [cell]
				for i in mini(SCATTER_COUNT, maxi(pool.size(), 1)):
					var c: Vector2i = pool[randi() % pool.size()]
					made.append(map.add_skill_fx(f.id, map.cell_to_world(c), 0, loop_life))
			"fly":
				var to := first.position if first != null else ground
				made.append(map.add_skill_fx(f.id, caster.position, caster.facing, 0.0, to))
			"fly_each":
				for t: Unit in targets:
					made.append(map.add_skill_fx(f.id, caster.position, caster.facing, 0.0, t.position))
			"bird":
				var to := first.position if first != null else ground
				var fx := map.add_skill_fx(f.id, caster.position + Vector2(0, caster.head_y * 0.6), caster.facing, 0.0, to)
				fx.round_trip = true
				made.append(fx)
			"beam":
				for t: Unit in targets:
					made.append(map.add_skill_beam(f.id, caster, t, loop_life, reach_tiles))
	return made
