class_name SkillDB
## Skill data for the preview. Per-level arrays are indexed by skill level - 1.
## Power Strike follows the GDD sample (vg_power_strike): 130% ATK at Lv1, +30% per level,
## SP 8 at Lv1, ~+1.4 per level. Moves to JSON in Fase 2.

const SKILLS := {
	"vg_power_strike": {
		"id": "vg_power_strike",
		"name": "Power Strike",
		"max_level": 5,
		"sp": [8, 9, 11, 12, 14],
		"atk_pct": [130, 160, 190, 220, 250],
		"range": 1,
		"hit_bonus": 20,
		## Delay after the cast before the next attack or skill.
		"after_delay_ms": 800.0,
	},
}


static func get_skill(id: String) -> Dictionary:
	return SKILLS[id]


static func all_ids() -> Array:
	return SKILLS.keys()


## The numbers one cast needs at a given skill level.
static func at_level(id: String, lv: int) -> Dictionary:
	var s := get_skill(id)
	return {
		"id": id,
		"name": s.name,
		"level": lv,
		"sp": s.sp[lv - 1],
		"atk_pct": s.atk_pct[lv - 1],
		"range": s.range,
		"hit_bonus": s.hit_bonus,
		"after_delay_ms": s.after_delay_ms,
	}
