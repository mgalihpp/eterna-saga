class_name Player
extends Unit
## Player. Starts as a Fledgling and changes job later (change_job). Click ground to walk, click a monster to auto attack,
## click an item on the ground to pick it up.
## Six base stats (STR AGI VIT INT DEX LUK) drive every combat number through recalc(),
## using the RO classic style formulas from the GDD.

signal stats_changed
## A skill wants the player to pick one of `options` (HUD shows buttons; answer(i) picks).
signal choice_requested(title: String, options: Array)
signal message(text: String)
## The player stands next to this NPC and wants to talk: the map opens its dialog.
signal npc_reached(npc: Npc)

## Sprite sheets from the character design sheet: one per gender and animation,
## rows = the 8 facings in Unit.DIR_NAMES order, columns = frames.
## feet_y is the ground point (between the feet) as a fraction of the cell height.
const SPRITE_PATH := "res://assets/sprites/player/%s/%s_%s_%s.png"
const ANIMS := {
	"idle": {"frames": 4, "ms": 300.0, "loop": true, "cell": Vector2(65, 96), "feet_y": 0.952},
	"walk": {"frames": 8, "ms": 100.0, "loop": true, "cell": Vector2(65, 96), "feet_y": 0.952},
	"atk": {"frames": 6, "ms": 120.0, "loop": false, "cell": Vector2(104, 110), "feet_y": 0.917},
	"die": {"frames": 5, "ms": 150.0, "loop": false, "cell": Vector2(104, 96), "feet_y": 0.952},
}
## Slots of the Perlengkapan window, in the order the window lists them.
const EQUIP_SLOTS: Array[String] = [
	"kepala_atas", "kepala_tengah", "kepala_bawah", "badan", "jubah",
	"tangan_kanan", "tangan_kiri", "sepatu", "aksesori_1", "aksesori_2",
]
const STAT_NAMES: Array[String] = ["str", "agi", "vit", "int", "dex", "luk"]
const MAX_STAT := 99
const HP_REGEN_SEC := 6.0
const SP_REGEN_SEC := 8.0
## Fledgling job level cap. Every job level gives one skill point.
const JOB_MAX_LEVEL := 10
## Share of the EXP needed for the next level lost on death (RO classic: 1%).
const DEATH_EXP_PENALTY := 0.01
## Keping (the currency) is capped so no save can overflow it.
const MAX_KEPING := 999999999
## Weapon types the skill data knows (weapon_req / weapon_forbid), plus "unarmed".
const WEAPON_TYPES: Array[String] = [
	"unarmed", "dagger", "sword_1h", "sword_2h", "spear", "axe", "mace", "staff", "book",
	"bow", "knuckle", "katar", "whip", "instrument",
]
## Gear the skill data asks for (gear_req).
const GEAR_TYPES: Array[String] = ["arrows", "shield", "falcon", "cart", "mount"]
## Gear that counts as carried while its item is in the bag (ammo is never equipped).
const GEAR_ITEMS := {"arrows": "arrow"}
## Names the skill messages show for gear and weapon types.
const GEAR_LABELS := {
	"arrows": "anak panah di tas", "shield": "perisai terpasang", "falcon": "elang",
	"cart": "gerobak", "mount": "tunggangan",
}
const WEAPON_LABELS := {
	"unarmed": "tangan kosong", "dagger": "belati", "sword_1h": "pedang satu tangan",
	"sword_2h": "pedang dua tangan", "spear": "tombak", "axe": "kapak", "mace": "gada",
	"staff": "tongkat", "book": "buku", "bow": "busur", "knuckle": "knuckle", "katar": "katar",
	"whip": "cambuk", "instrument": "alat musik",
}
## Passive keys that feed mod() straight: passive key -> [mod key it adds to, gear it needs ("" = none)].
const PASSIVE_KEYS := {
	"flee": ["flee", ""], "hit": ["hit", ""], "dex": ["dex", ""], "str": ["str", ""], "int": ["int", ""],
	"aspd_pct": ["aspd_pct", ""], "maxhp_flat": ["maxhp_flat", ""], "resist_holy_pct": ["resist_holy_pct", ""],
	"sp_regen_maxsp_pct": ["sp_regen_maxsp_pct", ""], "sp_regen_flat": ["sp_regen_flat", ""],
	"hp_regen_still_flat": ["hp_regen_still_flat", ""], "hp_regen_still_maxhp_pct": ["hp_regen_still_maxhp_pct", ""],
	"potion_heal_pct": ["potion_heal_pct", ""], "npc_buy_discount_pct": ["npc_buy_discount_pct", ""],
	"npc_sell_bonus_pct": ["npc_sell_bonus_pct", ""], "aspd_pct_mounted": ["aspd_pct", "mount"],
	"move_speed_pct_mounted": ["move_speed_pct", "mount"], "atk_flat_mounted": ["atk", "mount"],
	"cart_move_pct": ["move_pct", "cart"],
}
const PEARL_SEC := 600.0
const PEARL_DAMAGE := 3
const QUEST_ACCEPTED := "accepted"
const QUEST_DONE := "done"

## Starting stats and free points to spend. Points per level: floor(lv/5) + 3.
@export var start_stats := {"str": 5, "agi": 5, "vit": 5, "int": 5, "dex": 5, "luk": 5}
@export var start_stat_points := 20
## Placeholder weapon (GDD sample "Belati Rimba": ATK 17). Delay sets the base ASPD.
@export var weapon_atk := 17
@export var weapon_delay := 50.0
## Element of the weapon's blows (ElementDB). The starting blade is neutral.
@export var weapon_element := ElementDB.NEUTRAL
@export_enum("m", "f") var gender := "m"
## Hair style id of CharacterLook ("" = the old sheets, hair painted into the body) and its colour id.
var hair_style := ""
var hair_color := CharacterLook.DEFAULT_COLOR
## Current job (SkillDB job id). Decides the sprite sheets and which skills can be learned.
@export var job := "fledgling"
## What the player wields; skills with weapon_req/weapon_forbid check it. The starting blade is a dagger.
@export var weapon_type := "dagger"

## Wielded weapon snapped (Red-Hot Edge): it adds no ATK until Field Mending fixes it.
var weapon_broken := false
## Chi Pearls kept by Pearlcall (each is +3 true damage); they fade after PEARL_SEC.
var pearls := 0
var pearl_left := 0.0
## Where Pilgrim's Leap and Sanctum Gate bring you back to, and the places Sanctum Gate remembers.
var save_point := Vector2i.ZERO
## Maps the player has stood on (scene paths): the Pigeon Gate only flies to these.
var visited_maps: Array[String] = []
## Map of the respawn point Ratri wrote down ("" = the map start).
var respawn_map := ""
## Quest-only skills can be learned with skill points (Kalaya's "buka skill quest").
var quest_skills_open := false
var warp_memos: Array[Vector2i] = []
## Cart look picked with Cart Repaint (0 = the plain cart).
var cart_model := 0
## The open stall of Roadside Stall: {slots: [{item, amount, price}], max_slots}. Empty = closed.
var stall: Dictionary = {}
## Sum of the passive skills' unconditional modifiers, rebuilt by recalc().
var _passive_mods: Dictionary = {}
## The Ally the next ally-target skill goes to, and the choice waiting for an answer.
var ally_target: Unit
var pending_choice: Dictionary = {}
var level := 1
var exp_points := 0
var job_level := 1
var job_exp := 0
var skill_points := 0
## Skill id -> learned level. Missing = not learned.
var skill_levels: Dictionary[String, int] = {}
var spawn_cell := Vector2i.ZERO
var stats: Dictionary = {}
var stat_points := 0
var max_sp := 0
var sp := 0
var aspd := 0.0
var inventory := Inventory.new()
## Skill waiting to fire as soon as the target is in range. Empty = none.
var queued_skill: Dictionary = {}
## Gear worn or carried (GEAR_TYPES): name -> true. Skills with gear_req check it.
var gear: Dictionary[String, bool] = {}
## Cast, cooldown and global delay of the skills.
var caster := SkillCaster.new(self)
var pickup_target: GroundItem
## NPC to walk up to and talk to. Any other command cancels it.
var talk_target: Npc
## Keping, and each quest's state: quest id -> QUEST_ACCEPTED or QUEST_DONE.
var keping := 0
var quests: Dictionary[String, String] = {}
## Worn items: slot (EQUIP_SLOTS) -> item id. A two-handed weapon sits in tangan_kanan and blocks tangan_kiri.
var equipment: Dictionary[String, String] = {}
## Armor numbers and stat bonuses of everything worn (rebuilt by _apply_equipment).
var equip_def := 0
var equip_mdef := 0
var _equip_bonus: Dictionary = {}
## Gear flags that worn items switched on (so taking the item off switches only those off).
var _equip_gear: Array[String] = []
## The weapon held before the first one was equipped; unequipping it brings it back.
var _bare_weapon: Dictionary = {}

var _hp_regen_t := 0.0
var _sp_regen_t := 0.0
var _sheets: Dictionary[String, Texture2D] = {}
## Layers over and under the hair-free body: [hair back, hair front, over] sprites and their sheets per anim.
## Over holds the job's hats and headgear (and whatever the job draws in front of the head), so it sits above any hair.
var _hair_nodes: Array[Sprite2D] = []
var _hair_sheets: Array[Dictionary] = [{}, {}, {}]
var _anim := "idle"
var _anim_ms := 0.0


func _ready() -> void:
	head_y = -95.0
	lunge_px = 0.0
	buffs_changed.connect(recalc)
	_load_sheets()
	stats = start_stats.duplicate()
	stat_points = start_stat_points
	recalc()
	hp = max_hp
	sp = max_sp
	save_point = spawn_cell
	inventory.add("red_potion", 5)
	inventory.add("blue_potion", 2)


## True while the body sheets are the hair-free ones and the hair is drawn as coloured layers (every job with layer sheets).
func has_hair_layer() -> bool:
	return hair_style != "" and CharacterLook.is_valid(gender, hair_style, hair_color) and CharacterLook.has_job_layers(job, gender)


## Gender, hair style and colour in one go (invalid ones fall back to the old look); reloads the sheets.
func set_look(new_gender: String, style: String, color: String) -> void:
	gender = new_gender if new_gender in CharacterLook.GENDERS else gender
	hair_style = style if CharacterLook.is_valid(gender, style, color) else ""
	hair_color = color if color in CharacterLook.color_ids() else CharacterLook.DEFAULT_COLOR
	_load_sheets()


var _portrait_vp: SubViewport


func _load_sheets() -> void:
	var layered := has_hair_layer()
	for anim: String in ANIMS:
		_sheets[anim] = CharacterLook.job_sheet(job, gender, anim, "body") if layered else load(SPRITE_PATH % [job, job, gender, anim])
	if _hair_nodes.is_empty():
		for i in 3:
			var n := Sprite2D.new()
			n.name = ["HairBack", "HairFront", "Over"][i]
			n.centered = false
			n.region_enabled = true
			n.show_behind_parent = i == 0
			n.visible = false
			add_child(n)
			_hair_nodes.append(n)
	for i in 3:
		_hair_sheets[i].clear()
		_hair_nodes[i].visible = layered
		if layered:
			for anim: String in ANIMS:
				if i == 2:
					_hair_sheets[i][anim] = CharacterLook.job_sheet(job, gender, anim, "over")
				else:
					_hair_sheets[i][anim] = CharacterLook.hair_sheet(job, gender, hair_style, "back" if i == 0 else "front", anim)
			_hair_nodes[i].material = null if i == 2 else CharacterLook.material(hair_color)


## Still idle picture for portraits (HUD ring, equipment preview, minimap): hair back, body, hair front and over in one cell.
## Same coordinates as the idle sheet, so callers crop it the way they cropped the sheet. Plain sheet without hair layers.
func portrait_texture() -> Texture2D:
	if not has_hair_layer():
		return _sheets.get("idle")
	if _portrait_vp == null:
		_portrait_vp = SubViewport.new()
		_portrait_vp.transparent_bg = true
		_portrait_vp.size = Vector2i(ANIMS.idle.cell)
		for i in 4:
			var n := Sprite2D.new()
			n.centered = false
			n.region_enabled = true
			n.region_rect = Rect2(Vector2.ZERO, ANIMS.idle.cell)
			_portrait_vp.add_child(n)
		add_child(_portrait_vp)
	var layers: Array = [_hair_sheets[0]["idle"], _sheets["idle"], _hair_sheets[1]["idle"], _hair_sheets[2]["idle"]]
	for i in 4:
		var n: Sprite2D = _portrait_vp.get_child(i)
		n.texture = layers[i]
		n.material = CharacterLook.material(hair_color) if i == 0 or i == 2 else null
	_portrait_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	return _portrait_vp.get_texture()


## The hair and over layers show the same cell as the body, in the same place, squash and tint.
func _sync_hair(src: Rect2, dst: Rect2, tint: Color) -> void:
	for i in _hair_nodes.size():
		var n := _hair_nodes[i]
		if not n.visible:
			continue
		n.texture = _hair_sheets[i][_anim]
		n.region_rect = src
		n.offset = dst.position
		n.scale = _squash
		n.modulate = tint


## Buffs, debuffs and toggles plus what the learned passives add (PASSIVE_KEYS).
func mod(key: String) -> float:
	return super(key) + _passive_mods.get(key, 0.0) + (float(equip_mdef) if key == "mdef" else 0.0)


## Adds up the passives of the learned skills whose weapon rule and gear rule fit right now.
func _rebuild_passive_mods() -> void:
	_passive_mods = {}
	for id: String in skill_levels:
		var lv: int = skill_levels[id]
		var s := SkillDB.get_skill(id)
		if lv <= 0 or not s.handler in ["passive_stat", "passive_mastery"] or not s.buff is Dictionary:
			continue
		if not s.weapon_req.is_empty() and not weapon_type in s.weapon_req:
			continue
		for key: String in s.buff.get("stats", {}):
			if not PASSIVE_KEYS.has(key):
				continue
			var rule: Array = PASSIVE_KEYS[key]
			if rule[1] != "" and not has_gear(rule[1]):
				continue
			var v: Variant = SkillDB.pick(s.buff.stats[key], lv)
			if v is float or v is int:
				_passive_mods[rule[0]] = _passive_mods.get(rule[0], 0.0) + float(v)


## The stat as fights see it: the points spent plus buffs, debuffs and worn gear ("str", "str_pct").
func stat(stat_name: String) -> int:
	var v := float(stats[stat_name]) + mod(stat_name) + float(_equip_bonus.get(stat_name, 0))
	return maxi(int(v * (1.0 + mod(stat_name + "_pct") / 100.0)), 1)


## The points spent on a stat, without buffs.
func base_stat(stat_name: String) -> int:
	return stats[stat_name]


## Cost to raise a stat by one point, RO classic: floor((value - 1) / 10) + 2.
func stat_cost(stat_name: String) -> int:
	return floori((base_stat(stat_name) - 1) / 10.0) + 2


func raise_stat(stat_name: String) -> bool:
	var cost := stat_cost(stat_name)
	if stat_points < cost or base_stat(stat_name) >= MAX_STAT:
		AudioManager.ui("ui_error")
		return false
	stat_points -= cost
	stats[stat_name] += 1
	recalc()
	AudioManager.ui("ui_stat_up")
	return true


## Turns base stats + level into combat numbers (GDD formulas, rounded down).
func recalc() -> void:
	_rebuild_passive_mods()
	var s_str := stat("str")
	var s_agi := stat("agi")
	var s_vit := stat("vit")
	var s_int := stat("int")
	var s_dex := stat("dex")
	var s_luk := stat("luk")
	# ATK melee = STR + floor(STR/10)^2 + floor(DEX/5) + floor(LUK/5) + weapon ATK.
	var status_atk := s_str + floori(s_str / 10.0) ** 2 + floori(s_dex / 5.0) + floori(s_luk / 5.0)
	var mastery := passive_atk_flat()
	var wpn := 0 if weapon_broken else weapon_atk
	atk_max = status_atk + wpn + mastery
	# DEX raises the minimum roll of the weapon part.
	atk_min = status_atk + mastery + int(wpn * clampf(0.3 + s_dex / 100.0, 0.0, 1.0))
	hit = level + s_dex
	flee = level + s_agi
	crit = 1.0 + s_luk * 0.3
	perfect_dodge = 1.0 + floori(s_luk / 10.0)
	def = floori(s_vit * 0.8) + equip_def  # Soft DEF from VIT, plus worn armor.
	# ASPD = 200 - WeaponDelay x (1 - AGI/250 - DEX/1000); delay = (200 - ASPD) x 20 ms.
	aspd = 200.0 - weapon_delay * (1.0 - s_agi / 250.0 - s_dex / 1000.0) + float(_equip_bonus.get("aspd", 0))
	attack_delay_ms = (200.0 - aspd) * 20.0
	atk_element = weapon_buff_element()
	# MaxHP = BaseHP x (1 + VIT/100), MaxSP = BaseSP x (1 + INT/100), then the percent and flat buffs.
	var base_hp := 100 + level * 15 + floori(level * level * 0.5)
	var base_sp := 20 + level * 3
	var gear_hp := 1.0 + float(_equip_bonus.get("maxhp_pct", 0)) / 100.0
	max_hp = maxi(int(base_hp * (1.0 + s_vit / 100.0) * (1.0 + mod("maxhp_pct_water") / 100.0) * gear_hp) + int(mod("maxhp_flat")), 1)
	max_sp = int(base_sp * (1.0 + s_int / 100.0) * (1.0 + mod("maxsp_pct") / 100.0))
	hp = mini(hp, max_hp)
	sp = mini(sp, max_sp)
	stats_changed.emit()


func exp_to_next() -> int:
	return 40 + level * 30


func job_exp_to_next() -> int:
	return 20 + job_level * 10


func skill_level(id: String) -> int:
	return skill_levels.get(id, 0)


## Why the skill cannot be raised by one level now, or "". `pending` is skill id -> points already
## planned in the skill window but not applied: they count as levels and as spent points.
func learn_blocker(id: String, pending := {}) -> String:
	var s := SkillDB.get_skill(id)
	if not s.job in SkillDB.job_chain(job):
		return "%s milik job %s" % [s.name, SkillDB.job_info(s.job).name]
	if s.quest and not quest_skills_open:
		return "%s didapat lewat quest, bukan skill point" % s.name
	if skill_level(id) + int(pending.get(id, 0)) >= s.max_level:
		return "%s sudah maksimal" % s.name
	var spent := 0
	for k: String in pending:
		spent += int(pending[k])
	if skill_points - spent < 1:
		return "tidak ada skill point"
	return requirement_problem(id, pending)


## Why a skill cannot be used yet, for the skill window: {"kind": "job" | "prereq" | "quest" | "", "text": ...}.
## "job": it belongs to a job the player is not in. "prereq": another skill must reach a level first.
## "quest": it is learned from a quest (none gives it yet). kind "" means it is open.
func lock_info(id: String, pending := {}) -> Dictionary:
	var s := SkillDB.get_skill(id)
	if not s.job in SkillDB.job_chain(job):
		return {"kind": "job", "text": "Butuh job %s" % SkillDB.job_info(s.job).name}
	if s.quest and skill_level(id) < 1 and not quest_skills_open:
		return {"kind": "quest", "text": "Skill quest: belum tersedia"}
	var why := requirement_problem(id, pending)
	if why != "":
		return {"kind": "prereq", "text": why.substr(0, 1).to_upper() + why.substr(1)}
	return {"kind": "", "text": ""}


## What the skill still needs from other skills (levels from the bag of points counted), or "".
func requirement_problem(id: String, pending := {}) -> String:
	var s := SkillDB.get_skill(id)
	for q: Dictionary in s.requires:
		if skill_level(q.skill) + int(pending.get(q.skill, 0)) < q.level:
			return "butuh %s Lv %d" % [SkillDB.get_skill(q.skill).name, q.level]
	if not s.requires_any.is_empty():
		var ok := false
		for q: Dictionary in s.requires_any:
			ok = ok or skill_level(q.skill) + int(pending.get(q.skill, 0)) >= q.level
		if not ok:
			return "butuh salah satu: " + ", ".join(s.requires_any.map(func(q: Dictionary) -> String: return "%s Lv %d" % [SkillDB.get_skill(q.skill).name, q.level]))
	return ""


## Refunds every skill point spent in the current job line (quest skills stay).
func reset_skills() -> int:
	var back := 0
	for id: String in skill_levels.keys():
		var s := SkillDB.get_skill(id)
		if not s.quest and s.job in SkillDB.job_chain(job):
			back += skill_levels[id]
			skill_levels.erase(id)
	skill_points += back
	recalc()
	return back


func learn_skill(id: String) -> bool:
	if learn_blocker(id) != "":
		AudioManager.ui("ui_error")
		return false
	skill_points -= 1
	skill_levels[id] = skill_level(id) + 1
	recalc()
	AudioManager.ui("ui_skill_up")
	if SkillDB.get_skill(id).type == "passive":
		AudioManager.skill_event(id, "release", position)
	return true


## Cast numbers for the learned level of a skill, or {} if it is not learned yet.
func skill_cast(id: String) -> Dictionary:
	var lv := skill_level(id)
	return {} if lv == 0 else SkillDB.at_level(id, lv)


func has_gear(name: String) -> bool:
	return gear.get(name, false) or (GEAR_ITEMS.has(name) and inventory.count(GEAR_ITEMS[name]) > 0)


static func gear_label(name: String) -> String:
	return GEAR_LABELS.get(name, name)


## "busur" or "belati atau pedang satu tangan".
static func weapon_label(types: Array) -> String:
	return " atau ".join(types.map(func(t: String) -> String: return WEAPON_LABELS.get(t, t)))


func set_gear(name: String, on: bool) -> void:
	if on:
		gear[name] = true
	else:
		gear.erase(name)
	if not skill_levels.is_empty():
		recalc()


## Tiles a basic attack reaches. Archers, bards and mages shoot or cast from afar whatever they hold
## (a fresh Archer still carries the starting dagger); any other job shoots only with a bow, whip or
## instrument in hand. Everything else swings at melee range (1 tile).
const RANGED_WEAPON_TILES := {"bow": 7, "whip": 4, "instrument": 4}
const RANGED_JOB_TILES := {
	"strider": 7, "beastmaster": 7, "troubadour": 4,
	"arcanist": 6, "elementalist": 6, "loremaster": 6,
}


## What a ranged basic attack throws: by weapon first, else by job (an Archer without a bow still shoots).
const SHOT_BY_WEAPON := {"bow": "arrow", "staff": "orb", "book": "book", "instrument": "wave", "whip": "lash"}
const SHOT_BY_JOB := {
	"strider": "arrow", "beastmaster": "arrow", "troubadour": "wave",
	"arcanist": "orb", "elementalist": "orb", "loremaster": "book",
}


## "arrow", "orb", "book", "wave" or "lash" for a ranged attacker, "" for a melee one.
func shot_kind() -> String:
	if basic_attack_range() <= 1:
		return ""
	if SHOT_BY_WEAPON.has(weapon_type) and (RANGED_WEAPON_TILES.has(weapon_type) or SHOT_BY_JOB.has(job)):
		return SHOT_BY_WEAPON[weapon_type]
	return SHOT_BY_JOB.get(job, "")


## Playback speed of the attack sheet for the current swing, and the shot waiting for its release frame.
var _anim_speed := 1.0
var _pending_shot := {}


## Ranged blows fly at the target and land when the shot arrives; melee blows land at once.
func _deliver_blow(other: Unit) -> void:
	var kind := shot_kind()
	if kind == "":
		super(other)
		return
	_lunge = Vector2.ZERO
	_anim_speed = AttackRelease.speed(attack_delay_now())
	_pending_shot = {"kind": kind, "target": other}


func _shot_target_alive(other: Variant) -> bool:
	return is_instance_valid(other) and is_alive_target(other)


## The target died before the shot left (an earlier arrow landed first): nothing is loosed, the swing
## stops and the next target can be shot at once.
func _drop_swing() -> void:
	_pending_shot = {}
	_attack_cd = 0.0
	if _anim == "atk" and not dead:
		_play("walk" if _moving else "idle")


## Lets the waiting shot go from the hand it is held in; it lands on `target` and the blow resolves then.
func _release_shot() -> void:
	var kind: String = _pending_shot.kind
	var other: Variant = _pending_shot.target
	_pending_shot = {}
	if not _shot_target_alive(other):
		_drop_swing()
		return
	BasicShot.fire(kind, self, other, func() -> void:
		if is_instance_valid(self) and not dead and is_instance_valid(other) and is_alive_target(other):
			Combat.resolve(self, other), AttackRelease.hand(kind, facing))


## Auto Serang turns basic swings off when the player wants skills only.
var swing_enabled := true


func can_swing() -> bool:
	return swing_enabled


func basic_attack_range() -> int:
	return maxi(attack_range, maxi(RANGED_JOB_TILES.get(job, 0), RANGED_WEAPON_TILES.get(weapon_type, 0)))


func in_attack_range(other: Unit) -> bool:
	return in_range(other, basic_attack_range())


func equip_weapon(type: String) -> bool:
	if not type in WEAPON_TYPES:
		return false
	weapon_type = type
	SkillBuffs.on_weapon_changed(self)
	recalc()
	return true


## Why the player cannot take `new_job` now, or "". Needs the job's parent as the current job,
## job level at the cap and, leaving Fledgling, Basic Training at 9.
func change_job_blocker(new_job: String) -> String:
	if not SkillDB.has_job(new_job):
		return "job tidak dikenal"
	if SkillDB.job_info(new_job).parent != job:
		return "%s bukan lanjutan dari %s" % [SkillDB.job_info(new_job).name, SkillDB.job_info(job).name]
	if job_level < JOB_MAX_LEVEL:
		return "butuh Job Lv %d" % JOB_MAX_LEVEL
	if job == "fledgling" and skill_level(SkillDB.BASIC_TRAINING) < SkillDB.BASIC_TRAINING_NEEDED:
		return "butuh Basic Training Lv %d" % SkillDB.BASIC_TRAINING_NEEDED
	return ""


## Changes job: job level restarts at 1, unspent skill points and learned skills stay.
func change_job(new_job: String) -> bool:
	var why := change_job_blocker(new_job)
	if why != "":
		message.emit("Belum bisa ganti job: " + why)
		return false
	job = new_job
	job_level = 1
	job_exp = 0
	_load_sheets()
	recalc()
	equip_job_weapon()
	message.emit("Sekarang kamu %s" % SkillDB.job_info(job).name)
	return true


## The weapon each job starts with (items from items.json) and the weapon types that already suit it.
const JOB_WEAPON := {
	"vanguard": ["pedang_pejuang", ["sword_1h", "sword_2h"]],
	"arcanist": ["tongkat_embun", ["staff", "book"]],
	"strider": ["busur_pemburu", ["bow"]],
	"votary": ["gada_besi", ["mace", "staff"]],
	"peddler": ["kapak_tukang", ["axe", "mace"]],
	"prowler": ["belati_kuningan", ["dagger"]],
	"warden": ["tombak_daun", ["spear", "sword_2h"]],
	"templar": ["lance_ksatria", ["spear"]],
	"elementalist": ["tongkat_embun", ["staff", "book"]],
	"loremaster": ["kitab_tua", ["book", "staff"]],
	"beastmaster": ["busur_pemburu", ["bow"]],
	"troubadour": ["kecapi_kelana", ["instrument", "whip"]],
	"oracle": ["gada_besi", ["mace", "staff"]],
	"ascetic": ["sarung_tinju", ["knuckle"]],
	"forgewright": ["palu_tempa", ["mace", "axe"]],
	"apothecary": ["kapak_tukang", ["axe"]],
	"shade": ["katar_taring", ["katar", "dagger"]],
	"outlaw": ["belati_kuningan", ["dagger", "sword_1h", "bow"]],
}


## Puts the job's own weapon in hand: the old one goes to the bag. Nothing happens when the weapon in hand
## already suits the job. Returns true when a weapon was equipped.
func equip_job_weapon() -> bool:
	if not JOB_WEAPON.has(job):
		return false
	var id: String = JOB_WEAPON[job][0]
	if weapon_type in JOB_WEAPON[job][1] or not ItemDB.has_item(id):
		return false
	if inventory.count(id) < 1 and not inventory.add(id):
		message.emit("Tas penuh, senjata %s tidak bisa diambil" % ItemDB.get_item(id).name)
		return false
	if ItemDB.get_item(id).slot == "dua_tangan" and equipment.has("tangan_kiri"):
		unequip_slot("tangan_kiri")
	return equip_item(id)


## Flat ATK from learned passive masteries whose weapon rule fits the wielded weapon.
func passive_atk_flat() -> int:
	var total := 0
	for id: String in skill_levels:
		var s := SkillDB.get_skill(id)
		if s.handler != "passive_mastery" or skill_levels[id] == 0:
			continue
		if not s.weapon_req.is_empty() and not weapon_type in s.weapon_req:
			continue
		var stats_block: Variant = s.buff.stats if s.buff is Dictionary else null
		if stats_block is Dictionary and stats_block.has("atk_flat"):
			var arr: Array = stats_block.atk_flat
			total += int(arr[clampi(skill_levels[id] - 1, 0, arr.size() - 1)])
	return total


## The element the wielded weapon strikes with: an Inscription, Font water or poison coating wins
## over the weapon's own.
func weapon_buff_element() -> String:
	for id in buffs:
		var e: Variant = buffs[id].data.get("weapon_element")
		if e != null:
			return SkillDB.element_id(e) if SkillDB.ELEMENT_MAP.has(str(e)) else str(e)
	return weapon_element


func pearl_damage() -> int:
	return pearls * PEARL_DAMAGE


func _tick_pearls(delta: float) -> void:
	if pearls > 0:
		pearl_left -= delta
		if pearl_left <= 0.0:
			pearls = 0
			stats_changed.emit()


func add_pearl(max_pearls: int) -> bool:
	if pearls >= max_pearls:
		return false
	pearls += 1
	pearl_left = PEARL_SEC
	stats_changed.emit()
	return true


func size_factor(defender: Unit) -> float:
	if weapon_type == "axe" and defender.body_size == "small" and mod("size_penalty_off") <= 0.0:
		return Combat.AXE_SMALL_PENALTY
	return 1.0


## Field buff of the same element: Codex Field's +damage.
func element_boost(element: String) -> float:
	var field := get_buff("lm_codex_field")
	if field != null and element != "" and str(field.data.get("element", "")) == element:
		return 1.0 + field.mod("elem_dmg_pct") / 100.0
	return 1.0


## Red-Hot Edge wears the weapon, Quickhand Habit tries to lift an item on every hit.
func on_blow_landed(defender: Unit, _dmg: int, skill: bool) -> void:
	if has_buff("fw_redhot_edge") and not weapon_broken and not weapon_type in ["axe", "mace"] and randf() < 0.001:
		break_weapon()
	if not skill and defender is Monster:
		SkillSteal.quickhand(self, defender as Monster)
	if not skill:
		SkillBuffs.echo_quill(self, defender)


func break_weapon() -> void:
	weapon_broken = true
	recalc()
	message.emit("Senjatamu patah! Perbaiki dengan Field Mending")


func repair_weapon() -> void:
	weapon_broken = false
	recalc()


## Bladecatch: the caught blow is answered at once with a critical strike.
func counter_strike(attacker: Unit, crit_pct: float) -> void:
	if attacker == null or attacker.dead:
		return
	var dmg := int(atk_max * (1.4 if randf() * 100.0 < crit_pct else 1.0))
	Combat.fixed(self, attacker, dmg, "", "melee")


func matk_min() -> int:
	return maxi(stat("int") + floori(stat("int") / 7.0) ** 2 + level, 1)


func matk_max() -> int:
	return maxi(stat("int") + floori(stat("int") / 7.0) ** 2 + level + floori(stat("int") / 2.0), 1)


## Asks the player to pick one of `options`; `on_pick` gets the index.
func ask(title: String, options: Array, on_pick: Callable) -> void:
	pending_choice = {"title": title, "options": options, "cb": on_pick}
	choice_requested.emit(title, options)


func answer(index: int) -> void:
	if pending_choice.is_empty():
		return
	var c := pending_choice
	pending_choice = {}
	if index >= 0 and index < c.options.size():
		c.cb.call(index)


## Picks up an item at once, wherever it lies.
func take_now(item: GroundItem) -> void:
	_take(item)


func move_to(goal: Vector2i) -> bool:
	if dead or not stall.is_empty():
		return false
	target = null
	pickup_target = null
	talk_target = null
	queued_skill = {}
	caster.cancel()
	return walk_to(goal)


func attack(monster: Unit) -> void:
	if dead or not stall.is_empty() or not is_alive_target(monster):
		return
	if monster != target:
		queued_skill = {}
		caster.cancel()
	target = monster
	pickup_target = null
	talk_target = null
	_chase_cell = Vector2i(-999, -999)


func pickup(item: GroundItem) -> void:
	if dead:
		return
	target = null
	talk_target = null
	queued_skill = {}
	caster.cancel()
	pickup_target = item
	walk_to(item.cell)


## Walks next to the NPC, then emits npc_reached. A click elsewhere cancels the talk.
func talk_to(npc: Npc) -> void:
	if dead:
		return
	target = null
	pickup_target = null
	queued_skill = {}
	caster.cancel()
	talk_target = npc
	if _next_to(npc.cell):
		_reach_npc()
	elif not _walk_next_to(npc.cell):
		talk_target = null
		message.emit("Tidak ada jalan ke %s" % npc.display_name)


func _next_to(c: Vector2i) -> bool:
	return maxi(absi(c.x - cell.x), absi(c.y - cell.y)) <= 1


## Walks to the free tile around c that is closest to the player; false when none is reachable.
func _walk_next_to(c: Vector2i) -> bool:
	var spots: Array[Vector2i] = []
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
		if map.is_walkable(c + d):
			spots.append(c + d)
	spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - cell).length_squared() < (b - cell).length_squared())
	for spot in spots:
		if walk_to(spot):
			return true
	return false


func _reach_npc() -> void:
	var npc := talk_target
	talk_target = null
	path.clear()  # Finish the current step, then stand still.
	npc_reached.emit(npc)


func _tick_talk() -> void:
	if not is_instance_valid(talk_target):
		talk_target = null
		return
	if _moving:
		return
	if _next_to(talk_target.cell):
		_reach_npc()
	elif path.is_empty():
		message.emit("Tidak bisa sampai ke %s" % talk_target.display_name)
		talk_target = null


## Quest state: "" (not taken), QUEST_ACCEPTED or QUEST_DONE.
func quest_state(quest_id: String) -> String:
	return quests.get(quest_id, "")


## Every item the quest asks for is in the bag.
func quest_ready(q: Dictionary) -> bool:
	for id in q.need:
		if inventory.count(id) < q.need[id]:
			return false
	return true


## "Daun Bulbit 2/5" for each needed item, counts capped at the amount asked.
func quest_progress_lines(q: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id in q.need:
		out.append("%s %d/%d" % [ItemDB.get_item(id).name, mini(inventory.count(id), q.need[id]), q.need[id]])
	return out


## Quests taken and not handed in yet.
func active_quests() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for qid: String in quests:
		if quests[qid] == QUEST_ACCEPTED and NpcDB.has_quest(qid):
			out.append(NpcDB.find_quest(qid))
	return out


func accept_quest(q: Dictionary) -> bool:
	if dead or quest_state(q.id) != "":
		return false
	quests[q.id] = QUEST_ACCEPTED
	AudioManager.ui("ui_quest_accept")
	message.emit("Quest diterima: %s" % q.title)
	return true


## Hands in a finished quest: removes the items, pays the reward. Nothing changes if the
## quest is not ready or the reward would not fit in the bag.
func turn_in_quest(q: Dictionary) -> bool:
	if dead or quest_state(q.id) != QUEST_ACCEPTED:
		return false
	if not quest_ready(q):
		AudioManager.ui("ui_error")
		message.emit("Itemnya belum lengkap")
		return false
	var reward: Dictionary = q.reward
	if not inventory.can_add_all(q.need, reward["items"]):
		AudioManager.ui("ui_error")
		message.emit("Tas penuh, kosongkan satu slot dulu")
		return false
	for id in q.need:
		inventory.remove(id, q.need[id])
	for id in reward["items"]:
		inventory.add(id, reward["items"][id])
	keping = mini(keping + int(reward["keping"]), MAX_KEPING)
	quests[q.id] = QUEST_DONE
	AudioManager.ui("ui_quest_complete")
	message.emit("Quest selesai: %s, +%d Keping" % [q.title, reward["keping"]])
	stats_changed.emit()
	if reward["exp"] > 0:
		gain_exp(reward["exp"])
	return true


## Buys one of the item at the NPC's price. Nothing is charged when the keping or the bag falls short.
func buy_item(item_id: String, price: int) -> bool:
	if dead:
		return false
	if keping < price:
		AudioManager.ui("ui_error")
		message.emit("Keping kurang, butuh %d" % price)
		return false
	if not inventory.can_add(item_id):
		AudioManager.ui("ui_error")
		message.emit("Tas penuh, tidak bisa membeli %s" % ItemDB.get_item(item_id).name)
		return false
	price = maxi(int(price * (1.0 - clampf(mod("npc_buy_discount_pct"), 0.0, 90.0) / 100.0)), 1)
	keping -= price
	inventory.add(item_id)
	AudioManager.ui("ui_buy")
	message.emit("Beli %s, -%d Keping" % [ItemDB.get_item(item_id).name, price])
	stats_changed.emit()
	return true


## Sells one of the item for its sell value from items.json. Items with value 0 cannot be sold.
func sell_item(item_id: String) -> bool:
	if dead or inventory.count(item_id) < 1:
		return false
	var price: int = ItemDB.get_item(item_id).sell
	if price <= 0:
		AudioManager.ui("ui_error")
		message.emit("%s tidak bisa dijual" % ItemDB.get_item(item_id).name)
		return false
	price = int(price * (1.0 + mod("npc_sell_bonus_pct") / 100.0))
	inventory.remove(item_id)
	keping = mini(keping + price, MAX_KEPING)
	AudioManager.ui("ui_sell")
	message.emit("Jual %s, +%d Keping" % [ItemDB.get_item(item_id).name, price])
	stats_changed.emit()
	return true


## Uses a skill (SkillDB.at_level dict). Enemy skills queue on the current target and fire once
## it is in range; ground skills need `cell`; self, area-around-self and party skills start now.
## False, with a message, when a rule blocks it or an enemy skill has no target yet.
func use_skill(skill: Dictionary, cell := MovementMap.NO_CELL) -> bool:
	var why := caster.blocker(skill.id)
	if why != "":
		message.emit(why)
		return false
	match skill.target:
		"enemy":
			if not is_alive_target(target):
				return false
			queued_skill = skill
			return true
		"ground":
			if cell == MovementMap.NO_CELL:
				return false
			queued_skill = skill.duplicate()
			queued_skill["cell"] = cell
			target = null
			return true
		"ally":
			path.clear()
			return caster.begin(skill.id, ally_target if is_instance_valid(ally_target) else null)
		_:
			path.clear()
			return caster.begin(skill.id)


func use_item(id: String) -> void:
	if dead or not ItemDB.is_usable(id) or not inventory.remove(id):
		return
	var data := ItemDB.get_item(id)
	AudioManager.ui("ui_item_use_potion")
	if data.cure:
		statuses.clear()
		buffs_changed.emit()
		map.spawn_text(position + Vector2(0, -60), "Sembuh", Color(0.7, 1, 0.8))
	if data.has("heal_hp"):
		var healed := int(data.heal_hp * (1.0 + mod("potion_heal_pct") / 100.0))
		hp = mini(hp + healed, max_hp)
		map.spawn_text(position + Vector2(0, -60), "+%d" % healed, Color(0.4, 1, 0.4), 1.0, "heal")
	if data.has("heal_sp"):
		sp = mini(sp + data.heal_sp, max_sp)
		map.spawn_text(position + Vector2(0, -60), "+%d SP" % data.heal_sp, Color(0.5, 0.7, 1), 1.0, "sp")
	hp_changed.emit(self)
	stats_changed.emit()


## Item weight carried (bag and worn) and what the player can carry: 2000 + 30 per STR.
func weight() -> int:
	var total := 0
	for id in inventory.items:
		total += ItemDB.get_item(id).weight * inventory.items[id]
	for slot in equipment:
		total += ItemDB.get_item(equipment[slot]).weight
	return total


func max_weight() -> int:
	return 2000 + stat("str") * 30


## The slot an item of the bag would go to (the first free accessory slot, else the first), or "".
func equip_slot_for(id: String) -> String:
	if not ItemDB.has_item(id) or not ItemDB.is_equipment(id):
		return ""
	var slot: String = ItemDB.get_item(id).slot
	if slot == "dua_tangan":
		return "tangan_kanan"
	if slot == "aksesori":
		return "aksesori_1" if not equipment.has("aksesori_1") or equipment.has("aksesori_2") else "aksesori_2"
	return slot


## Why the item cannot be worn now, or "".
func equip_blocker(id: String) -> String:
	var slot := equip_slot_for(id)
	if slot == "":
		return "bukan perlengkapan"
	if inventory.count(id) < 1:
		return "tidak ada di tas"
	var data := ItemDB.get_item(id)
	if data.slot == "dua_tangan" and equipment.has("tangan_kiri"):
		return "lepas tangan kiri dulu"
	if slot == "tangan_kiri" and equipment.has("tangan_kanan") and ItemDB.get_item(equipment.tangan_kanan).slot == "dua_tangan":
		return "tangan kanan memegang senjata dua tangan"
	return ""


## Wears an item from the bag. What was in the slot goes back to the bag.
func equip_item(id: String) -> bool:
	var why := equip_blocker(id)
	if why != "":
		AudioManager.ui("ui_error")
		message.emit("%s: %s" % [ItemDB.get_item(id).name, why] if id != "" else why)
		return false
	var slot := equip_slot_for(id)
	var old: String = equipment.get(slot, "")
	inventory.remove(id)
	if old != "" and not inventory.add(old):
		inventory.add(id)
		message.emit("Tas penuh, tidak bisa ganti perlengkapan")
		return false
	if ItemDB.get_item(id).weapon_type != "" and not equipment.has("tangan_kanan"):
		_bare_weapon = {"type": weapon_type, "atk": weapon_atk, "delay": weapon_delay}
	equipment[slot] = id
	_apply_equipment()
	AudioManager.ui("ui_equip")
	message.emit("Pakai %s" % ItemDB.get_item(id).name)
	return true


## Takes the item of a slot off into the bag.
func unequip_slot(slot: String) -> bool:
	if not equipment.has(slot):
		return false
	var id := equipment[slot]
	if not inventory.add(id):
		message.emit("Tas penuh, tidak bisa melepas %s" % ItemDB.get_item(id).name)
		return false
	equipment.erase(slot)
	if slot == "tangan_kanan" and not _bare_weapon.is_empty():
		weapon_type = _bare_weapon.type
		weapon_atk = _bare_weapon.atk
		weapon_delay = _bare_weapon.delay
		_bare_weapon = {}
	_apply_equipment()
	AudioManager.ui("ui_equip")
	message.emit("Lepas %s" % ItemDB.get_item(id).name)
	return true


## Swaps one copy of `old_id` (worn in `slot`, or in the bag when slot is "") for `new_id`: what a smith or
## an enchanter does. False when there is no such copy or the bag has no room.
func replace_item(old_id: String, new_id: String, slot := "") -> bool:
	if slot != "":
		if equipment.get(slot, "") != old_id:
			return false
		equipment[slot] = new_id
		_apply_equipment()
		return true
	if inventory.count(old_id) < 1:
		return false
	inventory.remove(old_id)
	if not inventory.add(new_id):
		inventory.add(old_id)
		return false
	return true


## Throws away one copy of an item (worn in `slot`, or in the bag when slot is ""): a piece the forge broke.
func destroy_item(id: String, slot := "") -> bool:
	if slot == "":
		return inventory.remove(id)
	if equipment.get(slot, "") != id:
		return false
	equipment.erase(slot)
	if slot == "tangan_kanan" and not _bare_weapon.is_empty():
		weapon_type = _bare_weapon.type
		weapon_atk = _bare_weapon.atk
		weapon_delay = _bare_weapon.delay
		_bare_weapon = {}
	_apply_equipment()
	return true


## Rebuilds weapon, armor, stat bonuses and gear flags from the worn items, then recalc().
func _apply_equipment() -> void:
	equip_def = 0
	equip_mdef = 0
	_equip_bonus = {}
	for flag in _equip_gear:
		gear.erase(flag)
	_equip_gear.clear()
	for slot in equipment:
		var d := ItemDB.get_item(equipment[slot])
		equip_def += d.def
		equip_mdef += d.mdef
		for k: String in d.bonus:
			_equip_bonus[k] = _equip_bonus.get(k, 0) + int(d.bonus[k])
		if d.gear != "":
			gear[d.gear] = true
			_equip_gear.append(d.gear)
	if equipment.has("tangan_kanan"):
		var w := ItemDB.get_item(equipment.tangan_kanan)
		if w.weapon_type != "":
			weapon_type = w.weapon_type
			weapon_atk = w.atk
			weapon_delay = w.delay
	SkillBuffs.on_weapon_changed(self)
	recalc()


func gain_exp(amount: int, job_amount := 0) -> void:
	exp_points += amount
	map.spawn_text(position + Vector2(0, -70), "+%d EXP  +%d Job" % [amount, job_amount], Color(0.6, 0.9, 1.0), 0.9, "exp")
	_gain_job_exp(job_amount)
	while exp_points >= exp_to_next():
		exp_points -= exp_to_next()
		level += 1
		var gained := floori(level / 5.0) + 3
		stat_points += gained
		recalc()
		hp = max_hp
		sp = max_sp
		AudioManager.ui("ui_level_up")
		AudioManager.voice(self, "levelup")
		map.spawn_text(position + Vector2(0, -90), "LEVEL UP! Lv %d" % level, Color(1, 0.9, 0.3), 1.6)
		message.emit("Level up! Sekarang Lv %d, dapat %d stat point" % [level, gained])
	stats_changed.emit()


func _gain_job_exp(amount: int) -> void:
	if job_level >= JOB_MAX_LEVEL:
		return
	job_exp += amount
	while job_level < JOB_MAX_LEVEL and job_exp >= job_exp_to_next():
		job_exp -= job_exp_to_next()
		job_level += 1
		skill_points += 1
		AudioManager.ui("ui_job_level_up")
		map.spawn_text(position + Vector2(0, -105), "JOB LEVEL UP! Job %d" % job_level, Color(0.6, 1, 0.6), 1.3)
		message.emit("Job level up! Job %d, dapat 1 skill point (buka Skill, S)" % job_level)
	if job_level >= JOB_MAX_LEVEL:
		job_exp = 0


func _tick(delta: float) -> void:
	_update_anim(delta)
	if dead:
		return
	_regen(delta)
	_tick_pearls(delta)
	caster.tick(delta)
	SkillBuffs.tick_toggles(self, delta)
	if not stall.is_empty():
		path.clear()
		target = null
		queued_skill = {}
	if is_stunned():
		caster.cancel("Rapalan terputus")
		return  # No attacks, skills or pickups; a walk resumes once the stun ends.
	if talk_target != null:
		_tick_talk()
	if pickup_target != null:
		if not is_instance_valid(pickup_target):
			pickup_target = null
		elif cell == pickup_target.cell and not _moving:
			_take(pickup_target)
			pickup_target = null
	if target != null and not is_alive_target(target):
		target = null
		queued_skill = {}
	if caster.is_casting():
		return  # Standing still while the cast runs.
	if not queued_skill.is_empty() and queued_skill.target == "ground":
		_tick_ground_skill()
	elif target != null:
		if not queued_skill.is_empty() and in_range(target, queued_skill.range) and not _moving:
			path.clear()
			var q := queued_skill
			queued_skill = {}
			caster.begin(q.id, target)  # Skills skip the auto attack timer, like RO.
		else:
			update_attack(target)


func _take(item: GroundItem) -> void:
	var data := ItemDB.get_item(item.item_id)
	if inventory.add(item.item_id, item.amount):
		AudioManager.ui("ui_item_pickup")
		message.emit("Dapat %s x%d" % [data.name, item.amount])
		for q in active_quests():
			if q.need.has(item.item_id):
				message.emit("Quest %s: %s%s" % [q.title, ", ".join(quest_progress_lines(q)), "  (sudah lengkap, balik ke NPC)" if quest_ready(q) else ""])
		item.queue_free()
	else:
		AudioManager.ui("ui_error")
		message.emit("Inventory penuh")


func _tick_ground_skill() -> void:
	var q := queued_skill
	var at: Vector2i = q.cell
	var d := (at - cell).abs()
	if maxi(d.x, d.y) <= q.range and not _moving:
		path.clear()
		queued_skill = {}
		caster.begin(q.id, null, at)
	elif path.is_empty() and not _moving and not walk_to(at):
		queued_skill = {}
		message.emit("Tidak bisa sampai ke sasaran")


## No attack or skill for this long after a skill (its global delay).
func start_skill_delay(ms: float) -> void:
	_attack_cd = maxf(_attack_cd, ms)


## Skills with a body motion play the attack sheet (the body-motion atlases are not imported).
func play_skill_anim() -> void:
	_play("atk")


func take_hit(attacker: Unit, amount: int, is_crit: bool, is_miss: bool, miss_text := "Miss", over_time := false, dmg_kind := "") -> void:
	if not is_miss and amount > 0 and not over_time:
		caster.on_hit()
	super(attacker, amount, is_crit, is_miss, miss_text, over_time, dmg_kind)
	if not is_miss and amount > 0 and not over_time:
		SkillBuffs.asp_retort(self, attacker)


func _regen(delta: float) -> void:
	# GDD: HP every 6 s = floor(MaxHP/200) + floor(VIT/5); SP every 8 s = floor(MaxSP/100) + floor(INT/6) + 1.
	if has_buff("fl_lie_still"):
		return
	_hp_regen_t += delta
	_sp_regen_t += delta
	if _hp_regen_t >= HP_REGEN_SEC:
		_hp_regen_t = 0.0
		var heal := maxi(floori(max_hp / 200.0) + floori(stat("vit") / 5.0), 1)
		if not _moving:
			heal += int(mod("hp_regen_still_flat") + max_hp * mod("hp_regen_still_maxhp_pct") / 100.0)
		hp = mini(hp + maxi(int(heal * (1.0 + mod("hp_regen_pct") / 100.0)), 1), max_hp)
	if _sp_regen_t >= SP_REGEN_SEC:
		_sp_regen_t = 0.0
		if not has_buff("as_inner_inferno"):
			var back := floori(max_sp / 100.0) + floori(stat("int") / 6.0) + 1
			if not _moving:
				back += int(mod("sp_regen_flat"))
			sp = mini(sp + maxi(int(back * (1.0 + (mod("sp_regen_pct") + mod("sp_regen_maxsp_pct")) / 100.0)), 1), max_sp)


## Gets up at the spawn point with full HP and SP: the death screen's button.
func revive() -> void:
	if not dead:
		return
	dead = false
	hp = max_hp
	sp = max_sp
	teleport_to(spawn_cell)
	hp_changed.emit(self)
	stats_changed.emit()


func _die(killer: Unit) -> void:
	super(killer)
	_play("die")
	queued_skill = {}
	caster.cancel()
	pickup_target = null
	talk_target = null
	var loss := mini(ceili(exp_to_next() * DEATH_EXP_PENALTY), exp_points)
	exp_points -= loss
	stats_changed.emit()
	message.emit("Kamu pingsan... EXP -%d (1%%). Pilih Kembali ke titik simpan ke titik awal" % loss)
	map.spawn_text(position + Vector2(0, head_y - 15.0), "Kamu pingsan...", Color(1, 0.4, 0.4), 1.2)


func _attack(other: Unit) -> void:
	super(other)
	_play("atk")


## Where a sheet's cell is drawn, relative to the unit's position. The ground point between the
## feet (feet_y of the cell) sits exactly on the origin for every animation, rounded to whole
## pixels so idle, walk, attack and death share one anchor. Nothing here depends on state.
static func sprite_rect(anim: String) -> Rect2:
	var a: Dictionary = ANIMS[anim]
	var cell_size: Vector2 = a.cell
	return Rect2(Vector2(-roundf(cell_size.x * 0.5), -roundf(cell_size.y * a.feet_y)), cell_size)


func _play(anim: String) -> void:
	_anim = anim
	_anim_ms = 0.0


func _anim_done() -> bool:
	var a: Dictionary = ANIMS[_anim]
	return not a.loop and _anim_ms >= a.frames * a.ms


## Attack and death play through once; otherwise walk while stepping, idle when standing.
func _update_anim(delta: float) -> void:
	_anim_ms += delta * 1000.0 * (_anim_speed if _anim == "atk" else 1.0)
	if not _pending_shot.is_empty():
		if _anim != "atk" or dead:
			_pending_shot = {}
		elif not _shot_target_alive(_pending_shot.target):
			_drop_swing()
		elif _anim_ms >= AttackRelease.release_ms(_pending_shot.kind):
			_release_shot()
	var want := _anim
	if dead or has_buff("fl_lie_still"):
		want = "die"
	elif _anim == "atk" and not _anim_done():
		want = "atk"
	else:
		want = "walk" if _moving else "idle"
	if want != _anim:
		_play(want)


func _draw() -> void:
	if not dead:
		draw_shadow(14.0)
	var a: Dictionary = ANIMS[_anim]
	var frame := int(_anim_ms / a.ms)
	frame = frame % a.frames if a.loop else mini(frame, a.frames - 1)
	var cell_size: Vector2 = a.cell
	var src := Rect2(Vector2(frame, view_facing()) * cell_size, cell_size)
	var dst := sprite_rect(_anim)
	var glow := 1.0 + 2.0 * _flash / 0.15
	var tint := Color(glow, glow, glow)
	if is_slowed():
		tint *= Color(0.75, 1.0, 0.7)  # Spore green while slowed.
	draw_set_transform(Vector2.ZERO, 0.0, _squash)
	draw_texture_rect_region(_sheets[_anim], dst, src, tint)
	draw_set_transform(Vector2.ZERO)
	_sync_hair(src, dst, tint)
	if is_stunned():
		# Three little stars circling over the head.
		var t := Time.get_ticks_msec() / 1000.0 * 4.0
		for i in 3:
			var ang := t + i * TAU / 3.0
			draw_circle(Vector2(cos(ang) * 14.0, head_y - 6.0 + sin(ang) * 4.0), 3.0, Color(1, 0.9, 0.3))
	if not queued_skill.is_empty():
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
		draw_arc(Vector2.ZERO, 24.0, 0, TAU, 32, Color(1, 0.6, 0.2), 2.0)
		draw_set_transform(Vector2.ZERO)
	# Overhead (ui_spec): HP 60x6 and SP 60x5 under the feet, the cast bar 76x9 above the head.
	var font := UiDB.name_font()
	draw_hp_bar(21.0)
	var sp_r := Rect2(-30.0, 28.0, 60.0, 5.0)
	draw_rect(sp_r, Color(0, 0, 0, 0.7))
	draw_rect(Rect2(sp_r.position + Vector2(1, 1), Vector2(58.0 * float(sp) / float(maxi(max_sp, 1)), 3.0)), UiDB.color("sp"))
	if caster.is_casting():
		var cb := Rect2(-38.0, head_y - 4.0 - 9.0, 76.0, 9.0)
		draw_rect(cb, Color(0, 0, 0, 0.7))
		draw_rect(Rect2(cb.position + Vector2(1, 1), Vector2(74.0 * caster.cast_progress(), 7.0)), UiDB.color("cast"))
		var nm := str(caster.casting.skill.name)
		var nw := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		draw_string_outline(font, Vector2(-nw / 2.0, cb.position.y - 3.0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color.html("#1e1216"))
		draw_string(font, Vector2(-nw / 2.0, cb.position.y - 3.0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
