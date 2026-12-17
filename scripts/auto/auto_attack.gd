class_name AutoAttack
extends Node
## Auto Serang (res://ui/auto_attack/auto_attack_spec.json): hunts the monsters of the map for the player
## with the normal click-to-move and attack (ranged jobs shoot from their own range), drinks potions,
## uses the skills of one hotbar set, picks up drops and stops itself on the safety rules.
## States: off, on, paused (the player took over, resumes after RESUME_SEC), stopped (a rule fired),
## disabled (the map does not allow auto). Settings live in user://auto_attack.cfg, monster lists per map.

signal changed

const SPEC_PATH := "res://ui/auto_attack/auto_attack_spec.json"
const CFG_PATH := "user://auto_attack.cfg"
const RESUME_SEC := 3.0
const WANDER_SEC := 4.0
const POTION_GAP_SEC := 0.8
const RANGE_TILES: Array = [5, 10, 15, 20, "screen", "map"]
const TARGET_MODES: Array[String] = ["Terdekat", "HP terkecil", "Level tertinggi"]
const CENTERS: Array[String] = ["Titik mulai auto", "Ikut karakter"]
const ON_STOP: Array[String] = ["Diem di tempat", "Pulang ke titik simpan"]
const LOOT_MODES: Array[String] = ["Semua", "Pilihan", "Gak ambil"]
const RARITIES: Array[String] = ["Biasa", "Bagus", "Langka", "Kartu"]
## Return item: the butterfly wing flies home to the save point.
const WING := "sayap_kupu_jiwa"

## Where a new map's auto starts: a stop reason carried over a map change ("" = off).
static var carried_stop := ""
static var _spec: Dictionary = {}
## Path of the settings file (tests point it elsewhere).
static var cfg_path := CFG_PATH

var map: MovementMap
var player: Player
var state := "off"
var settings: Dictionary = {}
## Monster id -> hunted, for this map.
var monsters: Dictionary = {}
var center := Vector2i.ZERO
var kills := 0
var elapsed := 0.0
var reason := ""
var reason_key := ""
## Seconds left before a pause resumes.
var resume_left := 0.0
## The monster auto picked last (the target frame shows the Auto tag while it is the player's target).
var target: Monster
## The monster the player clicked while auto ran: it is fought first and never skipped.
var focus: Monster
## Seconds the range ring stays up after auto starts.
var ring_left := 0.0
var _wander_t := 0.0
var _potion_t := 0.0
var _no_hit_t := 0.0
var _target_hp := 0
var _shunned: Dictionary = {}
var _counted: Dictionary = {}
var _announced: Dictionary = {}
var _told_empty: Dictionary = {}


static func spec() -> Dictionary:
	if _spec.is_empty():
		_spec = JSON.parse_string(FileAccess.get_file_as_string(SPEC_PATH))
	return _spec


## Every setting at its default (auto_attack_spec.json "settings").
static func defaults() -> Dictionary:
	var s: Dictionary = spec().settings
	return {
		"target_mode": s.Target.target_mode.default,
		"retaliate_first": s.Target.retaliate_first.default,
		"assist_party": s.Target.assist_party.default,
		"range": (s.Jangkauan.range.stops as Array).find(s.Jangkauan.range.default),
		"center": s.Jangkauan.center.default,
		"hold_position": s.Jangkauan.hold_position.default,
		"basic_attack": s.Skill.basic_attack.default,
		"skill_set": int(s.Skill.skill_set.default),
		"min_sp_on": s.Skill.min_sp.default_on,
		"min_sp": int(s.Skill.min_sp.value_percent),
		"rebuff": s.Skill.rebuff.default,
		"switch_target": s.Skill.switch_target.default,
		"hp_potion": int(s.Aman.hp_potion.percent),
		"sp_potion": int(s.Aman.sp_potion.percent),
		"hp_item": "",
		"sp_item": "",
		"stop_hp": int(s.Aman.stop_hp.percent),
		"skip_boss": s.Aman.skip_boss.default,
		"stop_on_mvp": s.Aman.stop_on_mvp.default,
		"stop_on_weight": s.Aman.stop_on_weight.default,
		"stop_on_ammo": s.Aman.stop_on_ammo.default,
		"on_stop": s.Aman.on_stop.default,
		"loot_mode": s.Loot.mode.default,
		"pick": (s.Loot.pick_rarity.options as Dictionary).duplicate(),
		"pick_consumables": s.Loot.pick_consumables.default,
		"stop_loot_weight": s.Loot.stop_loot_weight.default,
		"rare_first": s.Loot.rare_first.default,
	}


func setup(m: MovementMap) -> void:
	map = m
	player = m.player
	settings = defaults()
	_load()
	if not allowed():
		state = "disabled"
	elif carried_stop != "":
		_set_stopped(carried_stop, false)
	carried_stop = ""


# --- settings -----------------------------------------------------------------------

func _load() -> void:
	var cf := ConfigFile.new()
	if cf.load(cfg_path) != OK:
		monsters = default_monsters()
		return
	for k: String in settings:
		if cf.has_section_key("char", k):
			var v: Variant = cf.get_value("char", k)
			if typeof(v) == typeof(settings[k]) or (settings[k] is int and v is float):
				settings[k] = v
	monsters = default_monsters()
	var saved: Variant = cf.get_value("maps", map.scene_file_path, {})
	if saved is Dictionary:
		for id: String in saved:
			if monsters.has(id):
				monsters[id] = bool(saved[id])


func save() -> void:
	var cf := ConfigFile.new()
	cf.load(cfg_path)
	for k: String in settings:
		cf.set_value("char", k, settings[k])
	cf.set_value("maps", map.scene_file_path, monsters)
	cf.save(cfg_path)


func set_value(key: String, v: Variant) -> void:
	settings[key] = v
	save()
	changed.emit()


## Back to every default, the monster list of this map included.
func reset() -> void:
	settings = defaults()
	monsters = default_monsters()
	save()
	changed.emit()


## Monster ids that spawn on this map, in spawn order: all hunted except bosses (mini boss and MVP).
func default_monsters() -> Dictionary:
	var out := {}
	for id: String in map_monster_ids():
		out[id] = not _is_boss_id(id)
	return out


func map_monster_ids() -> Array[String]:
	var ids: Array[String] = []
	var sp := map.get_node_or_null("MonsterSpawner") as MonsterSpawner
	if sp != null:
		for e: Array in sp.spawns:
			if not str(e[0]) in ids:
				ids.append(str(e[0]))
	for u in map.units.get_children():
		if u is Monster and not (u as Monster).id in ids:
			ids.append((u as Monster).id)
	return ids


static func _is_boss_id(id: String) -> bool:
	var d := MonsterDB.get_monster(id)
	return bool(d.get("boss", false)) or bool(d.get("mvp", false))


static func is_mvp(m: Monster) -> bool:
	return bool(MonsterDB.get_monster(m.id).get("mvp", false))


func hunted(id: String) -> bool:
	return bool(monsters.get(id, false))


func set_hunted(id: String, on: bool) -> void:
	monsters[id] = on
	if on and settings.skip_boss and _is_boss_id(id) and map != null and map.hud != null:
		map.hud.add_message("%s dicentang: Auto menyerangnya walau Lewati bos nyala." % str(MonsterDB.get_monster(id).get("name", id)))
	save()
	changed.emit()


func set_all_hunted(on: bool) -> void:
	for id: String in monsters:
		monsters[id] = on
	save()
	changed.emit()


# --- texts ---------------------------------------------------------------------------

func range_label() -> String:
	return str(spec().settings.Jangkauan.range.stops[settings.range])


func range_tiles() -> Variant:
	return RANGE_TILES[settings.range]


func is_tile_range() -> bool:
	return range_tiles() is int


## "10 petak dari titik mulai" / "Satu layar" for the status chip.
func range_chip_text() -> String:
	if is_tile_range():
		return "%d petak dari %s" % [range_tiles(), "titik mulai" if settings.center == CENTERS[0] else "karakter"]
	return range_label()


static func clock(sec: float) -> String:
	var s := int(sec)
	return "%02d:%02d" % [s / 60, s % 60]


## The chip line for the current state ([] when off or disabled).
func chip_parts() -> Array[String]:
	match state:
		"on":
			return ["Auto", str(settings.target_mode), range_chip_text(), "%d kill" % kills, clock(elapsed)]
		"paused":
			return ["Jeda", "lo gerak sendiri", "lanjut lagi %d detik" % ceili(resume_left)]
		"stopped":
			return ["Auto berhenti", reason, "klik AUTO buat lanjut"]
	return []


func is_running() -> bool:
	return state == "on" or state == "paused"


func allowed() -> bool:
	return not map.has_method("allows_auto") or bool(map.call("allows_auto"))


# --- start / stop -----------------------------------------------------------------

## Dock click, Ctrl+A and Mulai/Stop Auto.
func toggle() -> void:
	if state == "disabled":
		AudioManager.ui("ui_error")
		map.hud.add_message("Auto gak bisa dipakai di sini")
		return
	if is_running():
		turn_off()
	else:
		start()


func start() -> void:
	if state == "disabled" or player.dead:
		return
	state = "on"
	kills = 0
	elapsed = 0.0
	reason = ""
	reason_key = ""
	center = player.cell
	ring_left = 3.0
	_wander_t = 0.0
	_shunned.clear()
	_announced.clear()
	_told_empty.clear()
	focus = null
	AudioManager.ui("ui_skill_up")
	map.hud.add_message("Auto Serang nyala: %s, %s." % [settings.target_mode, range_label().to_lower()])
	changed.emit()


func turn_off() -> void:
	state = "off"
	_release()
	AudioManager.ui("ui_window_close")
	map.hud.add_message("Auto Serang mati.")
	changed.emit()


## A safety rule fired: auto stops with the reason (chip, tooltip and a red chat line).
func stop(key: String, n := 0) -> void:
	_set_stopped(key, true, n)
	if settings.on_stop == ON_STOP[1] and can_go_home():
		go_home()


func _set_stopped(key: String, announce: bool, n := 0) -> void:
	state = "stopped"
	reason_key = key
	reason = str(spec().behaviour.stop_reasons[key]).replace("{n}", str(n))
	_release()
	if announce:
		AudioManager.ui("ui_error")
		map.hud.add_message("Auto Serang berhenti: %s." % reason)
	changed.emit()


func _release() -> void:
	if target != null and is_instance_valid(target) and player.target == target:
		player.target = null
		player.path.clear()
	target = null
	focus = null
	player.swing_enabled = true


## The player clicked the ground, a monster or a skill: auto waits RESUME_SEC.
func manual_input() -> void:
	if state == "on" or state == "paused":
		if state == "on":
			target = null
			focus = null
			player.swing_enabled = true
		state = "paused"
		resume_left = RESUME_SEC
		changed.emit()


## The player clicked a monster while auto runs: auto stays on and fights that one now, boss or not.
func focus_on(m: Monster) -> void:
	if not is_running() or m == null or not is_instance_valid(m) or m.dead or not m.targetable_by(player):
		return
	state = "on"
	resume_left = 0.0
	var fresh := focus != m
	focus = m
	_take(m)
	if fresh:
		map.hud.add_message("Auto fokus ke %s." % m.display_name)
	changed.emit()


func _take(m: Monster) -> void:
	target = m
	_no_hit_t = 0.0
	_target_hp = m.hp
	var id := m.get_instance_id()
	if not _counted.has(id):
		_counted[id] = true
		m.died.connect(_on_target_died)


## Pulang ke titik simpan needs a wing in the bag or Ratri on this map.
func can_go_home() -> bool:
	if player.inventory.count(WING) > 0:
		return true
	for u in map.units.get_children():
		if u is Npc and (u as Npc).id == "ratri":
			return true
	return false


func go_home() -> void:
	if player.inventory.count(WING) > 0 and player.inventory.remove(WING):
		player.teleport_to(player.save_point)
		map.hud.add_message("Terbang pulang ke titik simpan.")
	else:
		player.move_to(player.save_point)


# --- per frame ------------------------------------------------------------------------

func _process(delta: float) -> void:
	if map == null or not is_instance_valid(player):
		return
	ring_left = maxf(ring_left - delta, 0.0)
	if not is_running():
		return
	elapsed += delta
	var why := stop_check()
	if why.key != "":
		stop(why.key, why.get("n", 0))
		return
	_drink(delta)
	if state == "paused":
		resume_left -= delta
		if resume_left <= 0.0:
			state = "on"
		changed.emit()
		return
	_hunt(delta)
	changed.emit()


## The first safety rule that fires: {key, n}, key "" when none.
func stop_check() -> Dictionary:
	if player.dead:
		return {"key": "death"}
	var hp_pct := 100.0 * player.hp / maxf(player.max_hp, 1.0)
	if hp_pct < float(settings.stop_hp):
		var item := potion_item("hp")
		if item == "" and settings.hp_item != "" and not _told_empty.has("hp_stop"):
			_told_empty["hp_stop"] = true
			map.hud.add_message("%s habis." % ItemDB.get_item(str(settings.hp_item)).name)
		if item == "":
			return {"key": "hp", "n": int(settings.stop_hp)}
	if settings.stop_on_mvp:
		for m in alive_monsters():
			if is_mvp(m) and maxi(absi(m.cell.x - player.cell.x), absi(m.cell.y - player.cell.y)) <= int(spec().settings.Aman.stop_on_mvp.near_tiles):
				return {"key": "mvp"}
	var w := weight_pct()
	if settings.stop_on_weight and w >= int(spec().settings.Aman.stop_on_weight.percent):
		return {"key": "weight", "n": w}
	if settings.stop_on_ammo and uses_arrows() and player.inventory.count("arrow") == 0:
		return {"key": "ammo"}
	return {"key": ""}


func weight_pct() -> int:
	return int(floor(100.0 * player.weight() / maxf(player.max_weight(), 1.0)))


func uses_arrows() -> bool:
	return player.shot_kind() == "arrow"


func alive_monsters() -> Array[Monster]:
	var out: Array[Monster] = []
	for u in map.units.get_children():
		var m := u as Monster
		if m != null and not m.dead and is_instance_valid(m):
			out.append(m)
	return out


# --- range ---------------------------------------------------------------------------

## The part of the map on screen, in map coordinates.
func view_rect() -> Rect2:
	var vp := map.get_viewport()
	if vp == null:
		return Rect2()
	var inv := map.get_global_transform_with_canvas().affine_inverse()
	return inv * Rect2(Vector2.ZERO, vp.get_visible_rect().size)

## Centre of the range: where auto started, or the player.
func range_center() -> Vector2i:
	return center if settings.center == CENTERS[0] else player.cell


func in_hunt_range(c: Vector2i) -> bool:
	var r: Variant = range_tiles()
	if r is int:
		return Vector2(c - range_center()).length() <= float(r) + 0.01
	if r == "screen":
		return view_rect().has_point(map.cell_to_world(c))
	return true


## Why auto leaves this monster alone ("" = it may hunt it).
func skip_reason(m: Monster) -> String:
	if m == focus:
		return ""
	if _boss_skipped(m):
		return "MVP" if is_mvp(m) else "bos kecil"
	if not hunted(m.id):
		return "gak dicentang"
	return ""


## Lewati bos holds for a boss the player did not tick by hand.
func _boss_skipped(m: Monster) -> bool:
	return settings.skip_boss and (m.boss or is_mvp(m)) and not hunted(m.id)


## The monster auto should fight now, or null. Monsters hitting the player come first (retaliate),
## then the party's targets, then the checked ones inside the range by target mode.
func pick_target() -> Monster:
	var pool: Array[Monster] = []
	var first: Array[Monster] = []
	if focus != null and is_instance_valid(focus) and not focus.dead and focus.targetable_by(player):
		return focus
	focus = null
	for m in alive_monsters():
		if _shunned.has(m.get_instance_id()) and _shunned[m.get_instance_id()] > elapsed:
			continue
		if not m.targetable_by(player):
			continue
		if settings.retaliate_first and m.target == player:
			first.append(m)
			continue
		if _boss_skipped(m):
			continue
		if settings.assist_party and _party_target(m):
			first.append(m)
			continue
		if skip_reason(m) != "" or not in_hunt_range(m.cell):
			continue
		if settings.hold_position and not player.in_attack_range(m):
			continue
		pool.append(m)
	if not first.is_empty():
		return _best(first, "Terdekat")
	return _best(pool, str(settings.target_mode))


func _party_target(m: Monster) -> bool:
	for a in map.allies():
		if a.target == m:
			return true
	return false


func _best(list: Array[Monster], mode: String) -> Monster:
	var best: Monster = null
	for m in list:
		if best == null or _better(m, best, mode):
			best = m
	return best


func _dist(m: Monster) -> float:
	return Vector2(m.cell - player.cell).length()


func _better(a: Monster, b: Monster, mode: String) -> bool:
	match mode:
		"HP terkecil":
			if a.hp != b.hp:
				return a.hp < b.hp
		"Level tertinggi":
			if a.level != b.level:
				return a.level > b.level
	return _dist(a) < _dist(b)


# --- hunting -----------------------------------------------------------------------------

func _hunt(delta: float) -> void:
	_announce_skips()
	if target != null and (not is_instance_valid(target) or target.dead):
		target = null
	# Keep the current fight unless it went nowhere for the switch time.
	if target != null and settings.switch_target:
		if target.hp < _target_hp:
			_no_hit_t = 0.0
		else:
			_no_hit_t += delta
		_target_hp = target.hp
		if _no_hit_t >= float(spec().settings.Skill.switch_target.seconds):
			_shunned[target.get_instance_id()] = elapsed + 10.0
			if target == focus:
				focus = null
			target = null
	if target == null:
		var item := _loot_item()
		if item != null:
			if player.pickup_target != item:
				player.pickup(item)
			return
		if player.pickup_target != null and is_instance_valid(player.pickup_target):
			return
		target = pick_target()
		if target != null:
			_take(target)
	if target == null:
		_wander(delta)
		return
	_wander_t = 0.0
	if player.caster.is_casting():
		return
	player.swing_enabled = bool(settings.basic_attack)
	if player.target != target:
		player.attack(target)
	_use_skills()


func _on_target_died(_u: Unit) -> void:
	if is_running():
		kills += 1
		changed.emit()


## No target: walk somewhere new inside the range every WANDER_SEC (toward the nearest wanted monster on
## a whole-map range). Jaga posisi stays put.
func _wander(delta: float) -> void:
	if settings.hold_position or player.is_moving():
		return
	_wander_t -= delta
	if _wander_t > 0.0:
		return
	_wander_t = WANDER_SEC
	var r: Variant = range_tiles()
	if r is String and r == "map":
		var near: Monster = null
		for m in alive_monsters():
			if skip_reason(m) == "" and (near == null or _dist(m) < _dist(near)):
				near = m
		if near != null:
			player.move_to(near.cell)
			return
	var radius: int = r if r is int else 8
	var c := range_center() if r is int else player.cell
	for attempt in 30:
		var to := c + Vector2i(randi_range(-radius, radius), randi_range(-radius, radius))
		if Vector2(to - c).length() <= radius and map.is_walkable(to) and to != player.cell and in_hunt_range(to):
			player.move_to(to)
			return


func _announce_skips() -> void:
	for m in alive_monsters():
		var why := skip_reason(m)
		if why != "" and not _announced.has(m.get_instance_id()) and (in_hunt_range(m.cell) or not is_tile_range()) and view_rect().has_point(m.position):
			_announced[m.get_instance_id()] = true
			map.hud.add_message(str(spec().behaviour.chat_messages.skipped).replace("{monster}", m.display_name).replace("{why}", why))


# --- potions -------------------------------------------------------------------------------

## The potion auto drinks: the one picked in Aman, else the first on the hotbar, else the first in the bag.
func potion_item(kind: String) -> String:
	var chosen := str(settings.get(kind + "_item", ""))
	if chosen != "":
		return chosen if player.inventory.count(chosen) > 0 else ""
	return first_potion(kind)


func first_potion(kind: String, in_bag := true) -> String:
	var key := "heal_" + kind
	var hud := map.hud
	if hud != null:
		for set_slots: Array in hud.hotbar_sets:
			for slot: Dictionary in set_slots:
				var id := str(slot.get("item", ""))
				if id != "" and ItemDB.get_item(id).has(key) and (not in_bag or player.inventory.count(id) > 0):
					return id
	if in_bag:
		for id: String in player.inventory.items:
			if ItemDB.is_usable(id) and ItemDB.get_item(id).has(key):
				return id
	return ""


## The potion shown in the Aman tab (also when the bag has none left).
func shown_potion(kind: String) -> String:
	var chosen := str(settings.get(kind + "_item", ""))
	if chosen != "":
		return chosen
	var id := first_potion(kind)
	return id if id != "" else first_potion(kind, false)


func _drink(delta: float) -> void:
	_potion_t -= delta
	if _potion_t > 0.0 or player.dead:
		return
	for kind in ["hp", "sp"]:
		var cur: float = player.hp if kind == "hp" else player.sp
		var full: float = player.max_hp if kind == "hp" else player.max_sp
		if 100.0 * cur / maxf(full, 1.0) < float(settings[kind + "_potion"]):
			var id := potion_item(kind)
			if id == "":
				var shown := shown_potion(kind)
				if shown != "" and not _told_empty.has(kind):
					_told_empty[kind] = true
					map.hud.add_message("%s habis." % ItemDB.get_item(shown).name)
				continue
			_told_empty.erase(kind)
			player.use_item(id)
			_potion_t = POTION_GAP_SEC
			return


# --- skills --------------------------------------------------------------------------------

## Skills of the chosen hotbar set, left to right, when off cooldown and SP allows; buffs again when gone.
func _use_skills() -> void:
	if not player.queued_skill.is_empty() or map.hud == null:
		return
	var sp_pct := 100.0 * player.sp / maxf(player.max_sp, 1.0)
	if settings.min_sp_on and sp_pct <= float(settings.min_sp):
		return
	var set_slots: Array = map.hud.hotbar_sets[clampi(int(settings.skill_set) - 1, 0, map.hud.hotbar_sets.size() - 1)]
	for slot: Dictionary in set_slots:
		var id := str(slot.get("skill", ""))
		if id == "" or player.caster.blocker(id) != "":
			continue
		var skill := player.skill_cast(id)
		if skill.is_empty():
			continue
		match str(skill.target):
			"enemy":
				if player.use_skill(skill):
					return
			"ground":
				if player.use_skill(skill, target.cell):
					return
			"self":
				if settings.rebuff and str(skill.handler) == "buff" and not player.has_buff(id):
					if player.use_skill(skill):
						return


# --- loot ----------------------------------------------------------------------------------

## The drop auto walks to next, or null.
func _loot_item() -> GroundItem:
	if settings.loot_mode == LOOT_MODES[2]:
		return null
	if settings.stop_loot_weight and weight_pct() >= int(spec().settings.Loot.stop_loot_weight.percent):
		return null
	var best: GroundItem = null
	var best_score := INF
	for n in map.units.get_children():
		var it := n as GroundItem
		if it == null or it.is_queued_for_deletion() or not wants_item(it.item_id):
			continue
		if not in_hunt_range(it.cell) or Vector2(it.cell - player.cell).length() > 12.0:
			continue
		var score := Vector2(it.cell - player.cell).length()
		if settings.rare_first and _rarity_name(it.item_id) in ["Langka", "Kartu"]:
			score -= 100.0
		if score < best_score:
			best_score = score
			best = it
	return best


func wants_item(id: String) -> bool:
	if settings.loot_mode == LOOT_MODES[0]:
		return true
	if settings.loot_mode == LOOT_MODES[2]:
		return false
	var d := ItemDB.get_item(id)
	if settings.pick_consumables and (ItemDB.is_usable(id) or str(d.get("type", "")) == "quest"):
		return true
	return bool((settings.pick as Dictionary).get(_rarity_name(id), false))


static func _rarity_name(id: String) -> String:
	var d := ItemDB.get_item(id)
	if str(d.get("type", "")) == "card":
		return "Kartu"
	return RARITIES[clampi(int(d.get("rarity", 0)), 0, 2)]


## Called when the map is left: a running auto shows stopped on the next map.
func leaving_map(to_town := false) -> void:
	if is_running():
		carried_stop = "town" if to_town else "map_change"
