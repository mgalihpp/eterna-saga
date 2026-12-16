class_name SkillHandlers
## Routes a resolving skill to the class that owns its handler, and asks the same classes whether
## the cast may start. SkillCaster handles the damage and heal handlers itself.
## `problem` is checked before every cast (and shown on the skill window), `target_problem` once
## the target or cell is known, `cast` runs when the cast completes.


static func problem(c: SkillCaster, sd: Dictionary, lv: int) -> String:
	match sd.handler:
		"buff", "debuff", "toggle":
			return SkillBuffs.problem(c, sd, lv)
		"ground_zone", "trap":
			return SkillZones.problem(c, sd, lv)
		"summon":
			return SkillSummons.problem(c, sd, lv)
		"warp", "steal", "vending", "appraise", "cosmetic", "random_cast", "loot_pickup", "crafting":
			return SkillMisc.problem(c, sd, lv)
	return ""


static func target_problem(c: SkillCaster, sd: Dictionary, skill: Dictionary, target: Unit, cell: Vector2i) -> String:
	match sd.handler:
		"buff", "debuff":
			return SkillBuffs.target_problem(c, sd, skill, target, cell)
		"ground_zone", "trap":
			return SkillZones.target_problem(c, sd, skill, cell)
		"summon":
			return SkillSummons.target_problem(c, sd, skill, cell)
		"warp", "steal", "crafting", "random_cast":
			return SkillMisc.target_problem(c, sd, skill, target, cell)
	return ""


static func cast(c: SkillCaster, sd: Dictionary, skill: Dictionary, target: Unit, cell: Vector2i) -> void:
	match sd.handler:
		"buff":
			SkillBuffs.cast_buff(c, sd, skill, target)
		"debuff":
			SkillBuffs.cast_debuff(c, sd, skill, target, cell)
		"toggle":
			SkillBuffs.cast_toggle(c, sd, skill)
		"ground_zone", "trap":
			SkillZones.cast(c, sd, skill, target, cell)
		"summon":
			SkillSummons.cast(c, sd, skill, cell)
		_:
			SkillMisc.cast(c, sd, skill, target, cell)
