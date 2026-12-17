class_name SaveGame
## Local save file (JSON): level, job (class), weapon, gear, stats, skills, inventory, position, HP/SP, keping and quests.
## Writes go to a temp file first and then replace the save, so a crash mid-write
## never leaves a half-written save. Loading trusts nothing in the file: unknown ids
## are dropped, numbers are clamped, and a blocked position falls back to spawn.
## The position only counts on the map it was saved on (the scene path in "map");
## on any other map the player starts at that map's spawn.

const VERSION := 1
## Saves made before "map" was stored all come from this map.
const FIRST_MAP := "res://scenes/test/movement_test.tscn"

## Most points one dropped skill gives back, so a hand-edited save cannot mint points.
const MAX_REFUND := 10

## Tests point this somewhere else so they never touch the real save.
const DEFAULT_PATH := "user://save.json"
static var path := DEFAULT_PATH

## Online play: the save lives on the server, not in a file. `online_data` is what the server sent on entering
## the world (kept current by every write) and `sink` receives each write (it forwards it to the server).
static var online := false
static var online_data: Dictionary = {}
static var sink := Callable()
## Online: told when a write names the map and cell the player arrives on next (map_path, cell), like the Pigeon Gate.
static var map_sink := Callable()


## Leaves online mode; the game goes back to the save file at `path`.
static func go_offline() -> void:
	online = false
	online_data = {}
	sink = Callable()
	map_sink = Callable()


## The save as a Dictionary: the server's copy online, the file otherwise. {} when there is none.
static func _read() -> Variant:
	if online:
		return online_data
	if not FileAccess.file_exists(path):
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(path))


static func exists() -> bool:
	if online:
		return not online_data.is_empty()
	return FileAccess.file_exists(path)


## `map_path` and `cell` override where the save says the player stands (the Pigeon Gate saves the
## arrival spot of the map it is about to load).
static func write(player: Player, map_path := "", cell := Vector2i(-1, -1)) -> bool:
	var at := (player.spawn_cell if player.dead else player.cell) if cell == Vector2i(-1, -1) else cell
	var data := {
		"version": VERSION,
		"level": player.level,
		"exp": player.exp_points,
		"job": player.job,
		"gender": player.gender,
		"hair_style": player.hair_style,
		"hair_color": player.hair_color,
		"max_hp": player.max_hp,
		"max_sp": player.max_sp,
		"weapon": player.weapon_type,
		"gear": player.gear.keys(),
		"job_level": player.job_level,
		"job_exp": player.job_exp,
		"stats": player.stats,
		"stat_points": player.stat_points,
		"skill_points": player.skill_points,
		"skills": player.skill_levels,
		"inventory": player.inventory.items,
		"map": map_path if map_path != "" else player.map.scene_file_path,
		"cell": [at.x, at.y],
		"visited": player.visited_maps,
		"respawn": [player.spawn_cell.x, player.spawn_cell.y] if player.respawn_map != "" else [],
		"respawn_map": player.respawn_map,
		"quest_skills_open": player.quest_skills_open,
		"hp": player.max_hp if player.dead else player.hp,
		"sp": player.max_sp if player.dead else player.sp,
		"keping": player.keping,
		"quests": player.quests,
		"equipment": player.equipment,
		"bare_weapon": player._bare_weapon,
		"hotbar": player.map.hud.hotbar_sets if player.map.hud != null else [],
	}
	if online:
		online_data = data
		if sink.is_valid():
			sink.call(data)
		if map_path != "" and cell != Vector2i(-1, -1) and map_sink.is_valid():
			map_sink.call(map_path, cell)
		return true
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("SaveGame: cannot write %s (%s)" % [tmp, error_string(FileAccess.get_open_error())])
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	var err := DirAccess.rename_absolute(tmp, path)
	if err != OK:
		push_error("SaveGame: cannot replace %s (%s)" % [path, error_string(err)])
		return false
	return true


## Applies the save to a player that is already on the map. False = no usable save.
static func load_into(player: Player) -> bool:
	if not exists():
		return false
	var d: Variant = _read()
	if not d is Dictionary or _int(d.get("version"), 0) != VERSION:
		push_warning("SaveGame: %s is unreadable or from another version, starting fresh" % path)
		return false
	player.level = clampi(_int(d.get("level"), 1), 1, 99)
	player.exp_points = maxi(_int(d.get("exp"), 0), 0)
	player.job_level = clampi(_int(d.get("job_level"), 1), 1, Player.JOB_MAX_LEVEL)
	player.job_exp = maxi(_int(d.get("job_exp"), 0), 0)
	var stats := _dict(d.get("stats"))
	for s in Player.STAT_NAMES:
		player.stats[s] = clampi(_int(stats.get(s), player.stats[s]), 1, Player.MAX_STAT)
	player.stat_points = maxi(_int(d.get("stat_points"), 0), 0)
	player.skill_points = maxi(_int(d.get("skill_points"), 0), 0)
	# Saves from before jobs are Fledgling with a dagger and no gear.
	var saved_job := str(d.get("job", "fledgling"))
	player.job = saved_job if SkillDB.has_job(saved_job) else "fledgling"
	# Looks: a save with a valid gender, hair style and colour wins; an older save keeps what the player has.
	var saved_gender := str(d.get("gender", player.gender))
	player.gender = saved_gender if saved_gender in CharacterLook.GENDERS else player.gender
	var saved_style := str(d.get("hair_style", player.hair_style))
	var saved_color := str(d.get("hair_color", player.hair_color))
	if CharacterLook.is_valid(player.gender, saved_style, saved_color):
		player.hair_style = saved_style
		player.hair_color = saved_color
	elif saved_style == "":
		player.hair_style = ""
	player._load_sheets()
	var weapon := str(d.get("weapon", "dagger"))
	player.weapon_type = weapon if weapon in Player.WEAPON_TYPES else "dagger"
	player.gear.clear()
	var gear: Variant = d.get("gear")
	for g in (gear if gear is Array else []):
		if str(g) in Player.GEAR_TYPES:
			player.gear[str(g)] = true
	# A skill the data no longer has (the old Power Strike and Ember Strike ids) or that does not
	# belong to the saved job line gives its points back instead of vanishing.
	player.skill_levels.clear()
	var skills := _dict(d.get("skills"))
	var chain := SkillDB.job_chain(player.job)
	for id: String in skills:
		var lv := maxi(_int(skills[id], 0), 0)
		if SkillDB.has_skill(id) and SkillDB.get_skill(id).job in chain:
			player.skill_levels[id] = clampi(lv, 0, SkillDB.get_skill(id).max_level)
		else:
			player.skill_points += mini(lv, MAX_REFUND)
	player.inventory.clear()
	var items := _dict(d.get("inventory"))
	for id: String in items:
		var amount := _int(items[id], 0)
		if ItemDB.has_item(id) and amount > 0:
			player.inventory.add(id, amount)
	# Worn gear: an unknown item, or one that does not fit the slot, goes back to the bag.
	player.equipment.clear()
	player._bare_weapon = {}
	var worn := _dict(d.get("equipment"))
	for slot: String in worn:
		var id := str(worn[slot])
		if slot in Player.EQUIP_SLOTS and ItemDB.has_item(id) and ItemDB.is_equipment(id) and _slot_fits(slot, id):
			player.equipment[slot] = id
		elif ItemDB.has_item(id):
			player.inventory.add(id)
	var bare := _dict(d.get("bare_weapon"))
	if str(bare.get("type", "")) in Player.WEAPON_TYPES:
		player._bare_weapon = {"type": str(bare.type), "atk": _int(bare.get("atk"), 17), "delay": float(bare.get("delay", 50.0))}
	player._apply_equipment()
	# Saves from before NPCs have no keping or quests: both default to nothing.
	player.keping = clampi(_int(d.get("keping"), 0), 0, Player.MAX_KEPING)
	player.visited_maps.clear()
	var visited: Variant = d.get("visited")
	for m in (visited if visited is Array else []):
		if str(m).begins_with("res://") and str(m).ends_with(".tscn") and not str(m) in player.visited_maps:
			player.visited_maps.append(str(m))
	player.quest_skills_open = bool(d.get("quest_skills_open", false))
	player.quests.clear()
	var quests := _dict(d.get("quests"))
	for qid: String in quests:
		var state := str(quests[qid])
		if NpcDB.has_quest(qid) and state in [Player.QUEST_ACCEPTED, Player.QUEST_DONE]:
			player.quests[qid] = state
	player.recalc()
	player.hp = clampi(_int(d.get("hp"), player.max_hp), 1, player.max_hp)
	player.sp = clampi(_int(d.get("sp"), player.max_sp), 0, player.max_sp)
	var rp: Variant = d.get("respawn")
	var rmap := str(d.get("respawn_map", ""))
	if rmap == player.map.scene_file_path and rp is Array and rp.size() == 2 and player.map.is_walkable(Vector2i(_int(rp[0], -1), _int(rp[1], -1))):
		player.spawn_cell = Vector2i(_int(rp[0], -1), _int(rp[1], -1))
		player.save_point = player.spawn_cell
		player.respawn_map = rmap
	var at := player.spawn_cell
	var c: Variant = d.get("cell")
	var same_map: bool = str(d.get("map", FIRST_MAP)) == player.map.scene_file_path
	if same_map and c is Array and c.size() == 2:
		at = Vector2i(_int(c[0], -1), _int(c[1], -1))
	if not player.map.is_walkable(at):
		at = player.spawn_cell
	player.teleport_to(at)
	player.stats_changed.emit()
	player.hp_changed.emit(player)
	# A character the server just made has nothing saved yet: only its place and look came from the server.
	return not bool(d.get("fresh", false))


static func _slot_fits(slot: String, id: String) -> bool:
	var want: String = ItemDB.get_item(id).slot
	if want == "dua_tangan":
		return slot == "tangan_kanan"
	if want == "aksesori":
		return slot.begins_with("aksesori")
	return want == slot


## The hotbar sets of the save: lists of 9 {} / {skill} / {item} slots (unknown ids dropped), or [] with no save.
static func saved_hotbar() -> Array:
	if not exists():
		return []
	var d: Variant = _read()
	if not d is Dictionary or not d.get("hotbar") is Array:
		return []
	var out: Array = []
	for set_slots: Variant in d.hotbar:
		var one: Array[Dictionary] = []
		if set_slots is Array:
			for slot: Variant in set_slots:
				var s := {}
				if slot is Dictionary and slot.get("skill") is String and SkillDB.has_skill(slot.skill):
					s = {"skill": slot.skill}
				elif slot is Dictionary and slot.get("item") is String and ItemDB.has_item(slot.item):
					s = {"item": slot.item}
				one.append(s)
		out.append(one)
	return out


static func _int(v: Variant, fallback: int) -> int:
	return int(v) if v is float or v is int else fallback


static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}
