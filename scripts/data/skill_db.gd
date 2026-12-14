class_name SkillDB
## Skill data for the preview. Power Strike follows the GDD sample (vg_power_strike):
## 130% ATK at Lv1, +30% per level, so Lv3 = 190%. SP 8 at Lv1, ~+1.4 per level. Moves to JSON in Fase 2.

const POWER_STRIKE := {
	"id": "vg_power_strike",
	"name": "Power Strike",
	"level": 3,
	"sp": 11,
	"atk_pct": 190,
	"range": 1,
	"hit_bonus": 20,
	## Delay after the cast before the next attack or skill.
	"after_delay_ms": 800.0,
}
