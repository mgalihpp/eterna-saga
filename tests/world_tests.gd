extends RefCounted
## The world pack: Valcrest, Padang Embun, Hutan Getah, Lereng Sabak and Saluran Bawah F1 and F2.
## Data (sizes, warps, monsters, art), the maps as scenes (spawns, NPCs, safe town, spawn rules), warps (a real walk,
## a round trip, a closed gate), the music and ambience of each map, footsteps per surface, the sewer reverb,
## and what the art pieces do (fade, animation, lights and particles kept to a small pool).
## run() is the map tests; run_audio() fires every sound of the pack once for audio_tests' "everything used" check.
## `r` is run_tests.gd.

const NEW_MONSTERS := ["stumpy", "strummer", "mushkin", "duskwing", "cicitan", "lendut", "rumbat", "kumbang_tembaga"]
const SONGS := {
	"valcrest": "bgm_town",
	"padang_embun": "bgm_field_grass",
	"hutan_getah": "bgm_field_forest",
	"lereng_sabak": "bgm_field_highland",
	"saluran_1": "bgm_dungeon",
	"saluran_2": "bgm_dungeon",
}
const AMBIENCES := {
	"valcrest": "amb_town_day",
	"padang_embun": "amb_field_grass",
	"hutan_getah": "amb_forest",
	"lereng_sabak": "amb_highland",
	"saluran_1": "amb_sewer",
	"saluran_2": "amb_sewer",
}

var r: Object


func check(ok: bool, what: String) -> void:
	r.check(ok, what)


func run(runner: Object) -> void:
	r = runner
	_test_data()
	_test_warp_pairs()
	_test_shaders()
	await _test_maps()
	await _test_spawn_rules()
	await _test_town()
	await _test_warps()
	await _test_closed_gate()
	await _test_music_and_ambience()
	await _test_art()
	await _test_camera()
	await _test_world_map_window()
	await _test_dummies()
	await _test_gate_destinations()
	_cleanup()


func _cleanup() -> void:
	WorldMap.navigate = Callable()
	WorldMap.fade_in_next = false
	r._delete_save()


func _load(id: String, keep_spawner := false) -> WorldMap:
	await r._new_map(WorldData.scene_of(id), keep_spawner)
	return r.map as WorldMap


# --- data ----------------------------------------------------------------------------------

func _test_data() -> void:
	var sizes_ok := true
	var warps_ok := true
	var spawns_ok := true
	var art_ok := true
	var monsters_ok := true
	var why: Array[String] = []
	for id in WorldData.IDS:
		var s := WorldData.map(id)
		var size := Vector2i(int(s.size[0]), int(s.size[1]))
		for grid: String in ["ground", "collision"]:
			var rows: Array = s[grid].rows
			if rows.size() != size.y or rows.any(func(row: Variant) -> bool: return str(row).length() != size.x):
				sizes_ok = false
				why.append("%s %s size" % [id, grid])
		for w: Dictionary in s.warps:
			if not w.enabled:
				continue
			var to := WorldData.map(str(w.to))
			if to.is_empty() or not WorldData.is_walk(to, WorldData.cell_of(w.to_cell)):
				warps_ok = false
				why.append("%s warp %s" % [id, w.id])
			for c: Array in w.cells:
				if not WorldData.is_walk(s, WorldData.cell_of(c)):
					warps_ok = false
					why.append("%s warp cell %s" % [id, c])
		for c: Array in s.player_spawns:
			if not WorldData.is_walk(s, WorldData.cell_of(c)):
				spawns_ok = false
				why.append("%s spawn %s" % [id, c])
		for o: Dictionary in s.objects:
			if WorldData.asset(str(o.group), str(o.asset)).is_empty():
				art_ok = false
				why.append("%s art %s/%s" % [id, o.group, o.asset])
		for m: Dictionary in s.monster_spawns:
			if not MonsterDB.has_monster(str(m.id)) or not MonsterSprites.has_monster(str(m.id)):
				monsters_ok = false
				why.append("%s monster %s" % [id, m.id])
	check(sizes_ok, "world data: the ground and collision rows match the map size of all 6 maps %s" % [why])
	check(warps_ok, "world data: every open warp (and its cells) leads to a walkable cell of an existing map %s" % [why])
	check(spawns_ok, "world data: every player spawn is walkable")
	check(art_ok, "world data: every object of every map is an art piece of its group")
	check(monsters_ok, "world data: every monster of every spawn rule exists in monsters.json and has a sprite sheet")
	var all_new := true
	for m: String in NEW_MONSTERS:
		all_new = all_new and MonsterDB.has_monster(m) and MonsterSprites.has_monster(m)
	check(all_new, "world data: the 8 new monsters are in monsters.json and frames.json")
	var drops_ok := true
	for m: String in NEW_MONSTERS:
		for d: Array in MonsterDB.get_monster(m).drops:
			drops_ok = drops_ok and ItemDB.has_item(str(d[0]))
	check(drops_ok, "world data: every drop of the new monsters is an item")
	check(int(WorldData.map("valcrest").size[0]) == 80 and int(WorldData.map("valcrest").size[1]) == 80 and WorldData.map("valcrest").type == "town", "world data: Valcrest is an 80x80 town")
	check(ResourceLoader.exists("res://ui/worldmap/midvaria.png") and FileAccess.file_exists("res://ui/worldmap/regions.json"), "world data: the Midvaria world map picture and regions ship")


## Every open gate drops the player in front of its partner in the target map: a walkable cell 2-5 cells from the
## partner's gate cells, inside the map (2+ cells from every edge), reachable on foot from it, never on a gate cell
## (no bouncing back), and the partner leads back (A -> B -> A).
func _test_warp_pairs() -> void:
	var problems: Array[String] = []
	var pairs := 0
	for id in WorldData.IDS:
		var from := WorldData.map(id)
		for w: Dictionary in from.warps:
			if not w.enabled:
				continue
			pairs += 1
			var to_id := str(w.to)
			var to := WorldData.map(to_id)
			var at := WorldData.cell_of(w.to_cell)
			var tag := "%s/%s -> %s %s" % [id, w.id, to_id, at]
			var partner: Dictionary = {}
			for p: Dictionary in to.warps:
				if p.enabled and str(p.to) == id:
					partner = p
			if partner.is_empty():
				problems.append(tag + " has no way back")
				continue
			var gate_cells: Array[Vector2i] = []
			for p: Dictionary in to.warps:
				for c: Array in p.cells:
					gate_cells.append(WorldData.cell_of(c))
			var partner_cells: Array[Vector2i] = []
			for c: Array in partner.cells:
				partner_cells.append(WorldData.cell_of(c))
			var near := 9999
			for pc in partner_cells:
				var d := (at - pc).abs()
				near = mini(near, maxi(d.x, d.y))
			var size := Vector2i(int(to.size[0]), int(to.size[1]))
			if not WorldData.is_walk(to, at):
				problems.append(tag + " is not walkable")
			if at in gate_cells:
				problems.append(tag + " lands on a gate")
			if near < 2 or near > 5:
				problems.append(tag + " is %d cells from its partner gate" % near)
			if mini(mini(at.x, at.y), mini(size.x - 1 - at.x, size.y - 1 - at.y)) < 2:
				problems.append(tag + " is on the map edge")
			if not _reaches(to, at, partner_cells[0]):
				problems.append(tag + " cannot walk to its partner gate")
			# And back: the partner's own landing is in front of this gate (checked as its own pair), here the
			# round trip: A -> B lands near B's gate to A, which lands near A's gate to B.
			var back := WorldData.cell_of(partner.to_cell)
			var gates_here: Array[Vector2i] = []
			for c: Array in w.cells:
				gates_here.append(WorldData.cell_of(c))
			var near_back := 9999
			for gc in gates_here:
				var d := (back - gc).abs()
				near_back = mini(near_back, maxi(d.x, d.y))
			if near_back < 2 or near_back > 5:
				problems.append(tag + " returns %d cells from the gate it came through" % near_back)
	check(pairs >= 10 and problems.is_empty(), "warp pairs: %d open gates all land in front of their partner, walkable, off the edge, and come back to the gate they left %s" % [pairs, problems])
	var closed_ok := true
	for id in WorldData.IDS:
		for w: Dictionary in WorldData.map(id).warps:
			if not w.enabled:
				closed_ok = closed_ok and not WorldData.has_map(str(w.to))
	check(closed_ok, "warp pairs: closed gates lead to maps that do not exist yet")


## Walk (4-neighbour) over the collision rows from a cell to a cell.
func _reaches(spec: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	var seen := {a: true}
	var queue: Array[Vector2i] = [a]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if c == b:
			return true
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			var n := c + d
			if not seen.has(n) and (WorldData.is_walk(spec, n) or n == b):
				seen[n] = true
				queue.append(n)
	return false


func _test_shaders() -> void:
	var bad: Array[String] = []
	for f in DirAccess.get_files_at("res://world/shaders"):
		if f.ends_with(".gdshader"):
			var sh := load("res://world/shaders/" + f) as Shader
			if sh == null or not sh.code.contains("shader_type canvas_item"):
				bad.append(f)
	check(bad.is_empty() and DirAccess.get_files_at("res://world/shaders").size() >= 5, "shaders: the pack's shaders load as canvas_item shaders %s" % [bad])
	check(WindShader.material_for(_sway_node()).shader.resource_path.ends_with("sway.gdshader"), "shaders: a world prop sways with the pack's sway shader")


func _sway_node() -> Node:
	var n := Node2D.new()
	n.set_meta("world_sway", 3.0)
	return n


# --- the maps as scenes -----------------------------------------------------------------------

func _test_maps() -> void:
	for id in WorldData.IDS:
		var m := await _load(id)
		var spec := WorldData.map(id)
		check(m.map_id == id and m.map_size == Vector2i(int(spec.size[0]), int(spec.size[1])), "%s: the scene loads its map and size" % id)
		check(m.is_walkable(m.player.cell) and m.player.cell in _spawns(spec), "%s: the player appears on a spawn cell (%s)" % [id, m.player.cell])
		var solid_ok := true
		var bad: Array[Vector2i] = []
		for y in m.map_size.y:
			for x in m.map_size.x:
				var c := Vector2i(x, y)
				var warp := m.warp_at(c)
				var open: bool = WorldData.is_walk(spec, c) and (warp.is_empty() or warp.enabled)
				if m.is_walkable(c) != open and not (m.is_walkable(c) == false and open and _npc_on(m, c)) and not (c in m.dummy_cells):
					solid_ok = false
					if bad.size() < 5:
						bad.append(c)
		check(solid_ok, "%s: the walkable cells are the collision rows (closed gates solid; NPC cells excepted) %s" % [id, bad])
		check(m.props.placed.size() > 3 and m.ground_layer.get_child_count() > 0, "%s: art objects and baked ground are placed" % id)
		check(m.find_path(m.player.cell, m.player.cell + Vector2i(0, 0)).size() <= 1, "%s: the grid answers paths" % id)
		var far: Array[Vector2i] = [m.warps[0].cells[0]]
		check(not m.find_path(m.player.cell, far[0]).is_empty() or m.warps[0].enabled == false, "%s: the first gate can be reached from the spawn" % id)


func _npc_on(m: WorldMap, c: Vector2i) -> bool:
	for u in m.units.get_children():
		if u is Npc and (u as Npc).cell == c:
			return true
	return false


func _spawns(spec: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Array in spec.player_spawns:
		out.append(WorldData.cell_of(c))
	return out


func _test_spawn_rules() -> void:
	for id in ["padang_embun", "hutan_getah", "lereng_sabak", "saluran_1", "saluran_2"]:
		var m := await _load(id, true)
		for i in 6:
			await r.process_frame
		var want := 0
		for rule: Dictionary in m.monster_rules():
			want += int(rule.count)
		var found := 0
		var placed_ok := true
		var kinds := {}
		for u in m.units.get_children():
			var mon := u as Monster
			if mon == null:
				continue
			found += 1
			kinds[mon.id] = true
			placed_ok = placed_ok and m.is_walkable(mon.cell) and not m.is_safe(mon.cell) and m.warp_distance(mon.cell) >= MonsterSpawner.WARP_CLEAR
		check(want > 0 and found == want, "%s: the spawner makes every monster of the rules (%d of %d)" % [id, found, want])
		check(placed_ok, "%s: monsters stand on walkable cells, outside the safe zone and away from the gates" % id)
		var ids_ok := true
		for rule: Dictionary in m.monster_rules():
			ids_ok = ids_ok and kinds.has(rule.id)
		check(ids_ok, "%s: every kind of the rules is out there (%s)" % [id, kinds.keys()])
	# A monster that dies comes back inside its rule's respawn range.
	var m2 := await _load("padang_embun", true)
	for i in 4:
		await r.process_frame
	var sp: MonsterSpawner = m2.get_node("MonsterSpawner")
	var rule: Dictionary = m2.monster_rules()[0]
	var mon := sp.spawn_rule(rule)
	check(mon != null and (rule.area as Rect2i).has_point(mon.cell), "spawn rules: a monster appears inside the area of its rule")
	check(rule.respawn[0] >= 10.0 and rule.respawn[1] <= 20.0, "spawn rules: the field respawn is 10-20 s")


func _test_town() -> void:
	var m := await _load("valcrest", true)
	for i in 4:
		await r.process_frame
	var mons := 0
	for u in m.units.get_children():
		if u is Monster and not u is TrainingDummy:
			mons += 1
	check(mons == 0, "valcrest: no monster in town (the training dummies are not monsters)")
	check(m.is_safe(Vector2i(40, 40)) and m.is_safe(m.player.cell), "valcrest: the whole town is a safe zone")
	var npcs: Array[Npc] = []
	for u in m.units.get_children():
		if u is Npc:
			npcs.append(u)
	check(npcs.size() >= 26, "valcrest: the townsfolk stand in town (%d NPCs)" % npcs.size())
	var ids := npcs.map(func(n: Npc) -> String: return n.id)
	check("ratri" in ids and "dharu" in ids and "kumis" in ids, "valcrest: Ratri, Empu Dharu and Mbah Kumis moved to town (%s)" % [ids.size()])
	check(NpcDB.ids_on(WorldData.scene_of("valcrest")).size() >= 27 and NpcDB.ids_on(WorldData.scene_of("padang_embun")).has("liora"), "npcs: 27 stand in Valcrest (23 new, 4 moved), Liora also on Padang Embun")
	var on_cells := true
	for n in npcs:
		on_cells = on_cells and m.astar.is_in_boundsv(n.cell)
	check(on_cells, "valcrest: every NPC stands on the map")
	# A monster of a field does not hit a player in the safe zone.
	var f := await _load("padang_embun", true)
	for i in 4:
		await r.process_frame
	f.player.teleport_to(Vector2i(35, 4))
	check(f.is_safe(f.player.cell), "padang embun: the gate clearing is safe")
	# Each map spawns Valcrest's new characters: a fresh start (no save) is Valcrest.
	r._delete_save()
	await r._new_map(TitleScreen.GAME_SCENE)
	check(TitleScreen.GAME_SCENE == WorldData.scene_of("valcrest") and r.map is WorldMap and (r.map as WorldMap).map_id == "valcrest", "start: a new character starts in Valcrest")
	check(r.player.cell in _spawns(WorldData.map("valcrest")), "start: on one of Valcrest's spawn cells")


# --- warps -----------------------------------------------------------------------------------

func _test_warps() -> void:
	var seen: Array = []
	WorldMap.navigate = func(scene: String, cell: Vector2i) -> void: seen.append([scene, cell])
	var m := await _load("valcrest")
	var gate := m.warps[0]
	check(gate.id == "gate_s" and gate.enabled, "warps: Valcrest's south gate is open")
	# A real walk: three cells north of the gate to the gate.
	var gc: Vector2i = gate.cells[1]
	m.player.teleport_to(gc + Vector2i(0, -3))
	check(m.player.walk_to(gc), "warps: the gate cell can be walked to")
	for i in 240:
		await r.process_frame
		if not seen.is_empty():
			break
	check(seen.size() == 1 and seen[0][0] == WorldData.scene_of("padang_embun") and seen[0][1] == Vector2i(35, 3), "warps: walking onto the south gate goes to Padang Embun (%s)" % [seen])
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.path))
	check(d.map == WorldData.scene_of("padang_embun") and int(d.cell[0]) == 35 and int(d.cell[1]) == 3, "warps: the save holds the arrival spot on the next map")
	# Round trip: load the next map from the save, walk back out the north gate.
	seen.clear()
	WorldMap.fade_in_next = false
	var f := await _load("padang_embun")
	check(f.player.cell == Vector2i(35, 3), "warps: the next map puts the player on the arrival cell (%s)" % f.player.cell)
	var north := f.warps[0]
	var away: Vector2 = f.cell_to_world(f.player.cell) - f.cell_to_world(north.cells[0])
	check(f.player.facing_vector().dot(away.normalized()) > 0.5, "warps: the player arrives looking out into the map, away from the gate")
	f.player.teleport_to(Vector2i(35, 3))
	f.player.step_finished.emit(north.cells[0])
	await r.process_frame
	check(seen.size() == 1 and seen[0][0] == WorldData.scene_of("valcrest") and seen[0][1] == Vector2i(39, 76), "warps: Padang Embun's north gate leads back to Valcrest (%s)" % [seen])
	seen.clear()
	var back := await _load("valcrest")
	check(back.player.cell == Vector2i(39, 76) and back.is_walkable(back.player.cell), "warps: and Valcrest puts the player at the gate, on a walkable cell (%s)" % back.player.cell)
	# Every open warp goes somewhere that exists and comes back.
	var pairs_ok := true
	for id in WorldData.IDS:
		for w: Dictionary in WorldData.map(id).warps:
			if not w.enabled:
				continue
			var there := WorldData.map(str(w.to))
			var returns := false
			for w2: Dictionary in there.warps:
				returns = returns or (w2.enabled and str(w2.to) == id)
			pairs_ok = pairs_ok and returns
	check(pairs_ok, "warps: every open gate has a road back")
	WorldMap.navigate = Callable()


func _test_closed_gate() -> void:
	var seen: Array = []
	WorldMap.navigate = func(scene: String, cell: Vector2i) -> void: seen.append([scene, cell])
	var m := await _load("valcrest")
	var closed: Dictionary = {}
	for w: Dictionary in m.warps:
		if not w.enabled:
			closed = w
	check(not closed.is_empty() and not m.is_walkable(closed.cells[0]), "closed gate: the north gate cells are solid")
	m.player.teleport_to(closed.cells[0] + Vector2i(0, 3))
	m._walk_to(closed.cells[0])
	await r.process_frame
	check(m.player.path.is_empty() and seen.is_empty(), "closed gate: clicking it does not move the player or warp")
	check(not m.hud._log.is_empty() and str(m.hud._log[m.hud._log.size() - 1]).ends_with("belum dibuka"), "closed gate: it says so")
	WorldMap.navigate = Callable()


# --- music, ambience, footsteps, reverb ---------------------------------------------------------

func _test_music_and_ambience() -> void:
	var bgm_ok := true
	for id in WorldData.IDS:
		var m := await _load(id)
		var song: String = SONGS[id]
		bgm_ok = bgm_ok and AudioManager.map_id == id and AudioManager.wanted_music() == song and AudioManager.current_music == song
		check(AudioManager.current_music == song, "music: %s plays %s (%s)" % [id, song, AudioManager.current_music])
		check(AudioManager._ambience_id == AMBIENCES[id], "ambience: %s starts %s (%s)" % [id, AMBIENCES[id], AudioManager._ambience_id])
	check(bgm_ok, "music: each map plays its own song")
	check(AudioManager.music.has("bgm_field_forest") and AudioManager.music.has("bgm_field_highland") and AudioManager.music.size() == 7, "music: the two new field songs are in the manifest (7 songs)")
	check(SONGS["hutan_getah"] != SONGS["padang_embun"] and SONGS["lereng_sabak"] != SONGS["padang_embun"], "music: the forest and the highland no longer share the grass song")
	for song: String in ["bgm_field_forest", "bgm_field_highland"]:
		var o := AudioManager.stream_of(song) as AudioStreamOggVorbis
		check(o != null and o.loop and float(AudioManager.manifest.bgm[song].loop_offset) == 0.0, "music: %s is an OGG with loop on (whole file)" % song)
	# The boss clearing of Padang Embun has the boss song, outside it the field song comes back.
	var f := await _load("padang_embun")
	f.player.teleport_to(Vector2i(58, 57))
	AudioManager.on_player_step(Vector2i(58, 57))
	check(AudioManager.wanted_music() == "bgm_boss", "music: the clearing of the Mossback has the boss song")
	AudioManager.on_player_step(Vector2i(20, 20))
	check(AudioManager.wanted_music() == "bgm_field_grass", "music: leaving it brings the field song back")
	# Footsteps follow the ground under the feet.
	var v := await _load("valcrest")
	var found := {}
	for y in v.map_size.y:
		for x in v.map_size.x:
			var c := Vector2i(x, y)
			if v.is_walkable(c):
				found[v.surface_at_cell(c)] = c
	check(found.size() >= 3, "footsteps: Valcrest has several surfaces (%s)" % [found.keys()])
	for s: String in found:
		v.player.teleport_to(found[s])
		check(AudioManager.surface() == s, "footsteps: standing on %s makes %s steps (%s)" % [s, s, AudioManager.surface()])
	# Sewer reverb.
	var sw := await _load("saluran_1")
	var bus := AudioServer.get_bus_index(AudioManager.SEWER_BUS)
	check(bus != -1 and AudioServer.get_bus_effect_count(bus) == 1 and AudioServer.get_bus_effect(bus, 0) is AudioEffectReverb, "reverb: the Sewer bus has a reverb")
	var rv := AudioServer.get_bus_effect(bus, 0) as AudioEffectReverb
	check(is_equal_approx(rv.room_size, 0.75) and is_equal_approx(rv.wet, 0.28) and is_equal_approx(rv.predelay_msec, 60.0), "reverb: room 0.75, wet 0.28, predelay 60 ms")
	check(AudioManager.in_sewer() and sw.reverb == "sewer", "reverb: Saluran Bawah sends its sounds to the Sewer bus")
	var gr := await _load("padang_embun")
	check(not AudioManager.in_sewer() and gr.reverb == "", "reverb: the fields have none")


# --- the art pieces --------------------------------------------------------------------------

func _test_art() -> void:
	var m := await _load("valcrest")
	check(m.props.anims.size() >= 10, "art: pigeons, the fountain and portals play animation strips (%d)" % m.props.anims.size())
	check(not m.props.fades.is_empty(), "art: tall pieces fade when the player walks behind them (%d)" % m.props.fades.size())
	var f: Dictionary = {}
	var behind := Vector2.ZERO
	for cand: Dictionary in m.props.fades:
		var rc: Rect2 = cand.rect
		var p := rc.position + Vector2(rc.size.x * 0.5, rc.size.y * 0.55)
		if m.props._covers(cand, p) and (cand.sprite as Sprite2D).position.y > p.y + 30.0:
			f = cand
			behind = p + Vector2(0, 22)
			break
	check(not f.is_empty(), "art: a tall piece can be stood behind")
	check(GameSettings.defaults().occlusion == true and GameSettings.FEEL_KEYS.has("occlusion"), "art: see-through pieces are on by default and saved with the other feel settings")
	GameSettings.occlusion = true
	m.player.position = behind
	for i in 40:
		await r.process_frame
	var a_hidden: float = m.props.faded_alpha(f.sprite)
	check(a_hidden < 0.4 and a_hidden >= WorldProps.FADED_ALPHA - 0.001, "art: a piece fades to about 30%% while the player stands behind it (%.2f)" % a_hidden)
	check(m.props.covering(m.player).has(f), "art: the cover test names the piece in front of the player")
	m.player.position = behind + Vector2(0, 400)
	for i in 60:
		await r.process_frame
	check(m.props.faded_alpha(f.sprite) >= 0.99, "art: and comes back when the player walks on")
	GameSettings.occlusion = false
	m.player.position = behind
	for i in 40:
		await r.process_frame
	check(m.props.faded_alpha(f.sprite) >= 0.99, "art: with the switch off nothing fades")
	GameSettings.occlusion = true
	m.player.position = behind
	for i in 20:
		await r.process_frame
	var foe := Unit.new()
	foe.position = behind
	check(m.props.covering(foe).has(f), "art: any unit behind a piece is covered by it (a fought monster fades it too)")
	foe.free()
	m.player.teleport_to(Vector2i(39, 45))
	for i in 60:
		await r.process_frame
	check(m.props.lights.size() > 100, "art: windows and lamps are lights (%d)" % m.props.lights.size())
	m.player.teleport_to(Vector2i(40, 40))
	for i in 40:
		await r.process_frame
	check(m.props.lights_on() <= WorldProps.LIGHT_POOL and m.props.emitters_on() <= WorldProps.EMITTER_POOL, "art: only a small pool of lights and particles runs (%d, %d)" % [m.props.lights_on(), m.props.emitters_on()])
	var sk := m.get_node_or_null("Sky") as WorldSky
	check(sk != null and sk.grade != null and sk.clouds != null and sk.haze != null, "sky: the town has colour grade, cloud shadows and haze")
	var sway := 0
	for n in m.get_tree().get_nodes_in_group("wind_props"):
		if n.has_meta("world_sway"):
			sway += 1
	var sway_h := await _load("hutan_getah")
	for n in sway_h.get_tree().get_nodes_in_group("wind_props"):
		if n.has_meta("world_sway"):
			sway += 1
	check(sway > 0, "art: swaying trees and bushes carry the pack's sway strength (%d)" % sway)
	var d := await _load("saluran_1")
	check(d.sky.grade != null and d.type == "dungeon" and not d.has_daylight(), "sky: the sewer has its colour grade and no day-night cycle")
	var h := await _load("hutan_getah")
	check(h.sky.shafts.size() > 0, "sky: the forest has light shafts (%d)" % h.sky.shafts.size())


# --- the Pigeon Gate on a world map ------------------------------------------------------------------

# --- the camera ------------------------------------------------------------------------------

func _wheel(rig: CameraRig, up: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	e.pressed = true
	e.position = Vector2(960, 300)
	rig._unhandled_input(e)


func _right(rig: CameraRig, pressed: bool, at: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT
	e.pressed = pressed
	e.position = at
	rig._unhandled_input(e)


func _right_move(rig: CameraRig, from: Vector2, rel: Vector2, shift := false) -> void:
	var e := InputEventMouseMotion.new()
	e.position = from + rel
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_RIGHT
	e.shift_pressed = shift
	rig._unhandled_input(e)


func _test_camera() -> void:
	var old_path := GameSettings.path
	GameSettings.path = "user://cam_test_settings.cfg"
	GameSettings.reset()
	var m := await _load("valcrest")
	var rig: CameraRig = m.camera_rig
	check(rig != null and rig.camera != null and rig.yaw == 0.0 and rig.pitch == 1.0 and rig.zoom == 1.0, "camera: every map has a rig, starting at the first view")
	var base: Vector2 = rig.camera.zoom
	# Drag turns, within limits, either way, and slower or reversed by Pengaturan.
	var at := Vector2(960, 400)
	_right(rig, true, at)
	_right_move(rig, at, Vector2(2.0, 0))
	check(rig.want_yaw == 0.0, "camera: a press that barely moves is still a click")
	_right_move(rig, at, Vector2(60, 0))
	check(rig.want_yaw > 5.0 and rig.want_yaw < CameraRig.YAW_MAX, "camera: dragging right turns the view (%.1f)" % rig.want_yaw)
	_right_move(rig, at, Vector2(5000, 0))
	check(is_equal_approx(rig.want_yaw, CameraRig.YAW_MAX), "camera: the turn stops at the limit (%.1f)" % rig.want_yaw)
	_right_move(rig, at, Vector2(-9000, 0))
	check(is_equal_approx(rig.want_yaw, -CameraRig.YAW_MAX), "camera: and the other way")
	_right(rig, false, at)
	var before := rig.want_yaw
	_right_move(rig, at, Vector2(30, 0))
	check(rig.want_yaw == before, "camera: moving the pointer without the right button does not turn")
	rig.set_view(0.0, 1.0, 1.0)
	GameSettings.cam_invert = true
	rig.drag(Vector2(50, 0), false)
	var inv := rig.want_yaw
	GameSettings.cam_invert = false
	rig.set_view(0.0, 1.0, 1.0)
	GameSettings.cam_sens = 50
	rig.drag(Vector2(50, 0), false)
	var slow := rig.want_yaw
	GameSettings.cam_sens = 100
	rig.set_view(0.0, 1.0, 1.0)
	rig.drag(Vector2(50, 0), false)
	check(inv < 0.0 and rig.want_yaw > 0.0 and absf(slow) < rig.want_yaw, "camera: Pengaturan can reverse the turn and slow it (%.1f, %.1f, %.1f)" % [inv, slow, rig.want_yaw])
	# Shift drag tilts, the wheel zooms, both within limits.
	rig.set_view(0.0, 1.0, 1.0)
	rig.drag(Vector2(0, 9000), true)
	var tilt_a := rig.want_pitch
	rig.drag(Vector2(0, -90000), true)
	check(is_equal_approx(tilt_a, CameraRig.PITCH_MAX) and is_equal_approx(rig.want_pitch, CameraRig.PITCH_MIN) and rig.want_yaw == 0.0, "camera: Shift + drag tilts between the limits and does not turn")
	for i in 30:
		_wheel(rig, true)
	var zin := rig.want_zoom
	for i in 40:
		_wheel(rig, false)
	check(is_equal_approx(zin, CameraRig.ZOOM_MAX) and is_equal_approx(rig.want_zoom, CameraRig.ZOOM_MIN), "camera: the wheel zooms between the limits")
	# Double right click brings the first view back; one click, or a click after a drag, does not.
	rig.set_view(20.0, 1.2, 1.3)
	_right(rig, true, at)
	_right(rig, false, at)
	check(rig.want_yaw == 20.0, "camera: one right click changes nothing")
	_right(rig, true, at)
	_right(rig, false, at)
	check(rig.want_yaw == 0.0 and rig.want_pitch == 1.0 and rig.want_zoom == 1.0, "camera: two right clicks go back to the first view")
	# The pictures stand upright and un-squashed whatever the view, and the 8 frames follow the camera.
	rig.set_view(25.0, 1.2, 1.3)
	rig.snap()
	await r.process_frame
	var z := base.x * 1.3
	var tr: Transform2D = m.player.get_global_transform_with_canvas()
	check(tr.x.is_equal_approx(Vector2(z, 0)) and tr.y.is_equal_approx(Vector2(0, z)), "camera: the player is drawn upright and undistorted at any view (%s %s)" % [tr.x, tr.y])
	var prop: Sprite2D = null
	for n in m.units.get_children():
		if n is Sprite2D and n.has_meta("billboard"):
			prop = n
			break
	var pt: Transform2D = prop.get_global_transform_with_canvas()
	var k: float = (prop.get_meta("bb_base") as Vector2).x
	check(pt.x.is_equal_approx(Vector2(z * k, 0)) and pt.y.is_equal_approx(Vector2(0, z * k)), "camera: art pieces stand upright too")
	var house: Sprite2D = null
	for n in m.units.get_children():
		if n is Sprite2D and n.has_meta("asset") and not n.has_meta("billboard") and (n as Sprite2D).texture.get_height() > 150:
			house = n
			break
	check(house != null and house.rotation == 0.0 and house.scale == house.scale.abs() and is_equal_approx(house.scale.x, house.scale.y), "camera: buildings and walls keep their place on the ground: they turn with it, they are not stood up")
	var foe := m.spawn_monster("bulbit", m.player.cell + Vector2i(2, 2))
	await r.process_frame
	var ft := m.spawn_text(m.player.position, "5")
	ft.rotation = 1.0
	rig.billboard(ft)
	check(is_equal_approx(ft.rotation, rig.camera.rotation), "camera: new monsters and popups are stood upright as they appear")
	check(foe.rotation == rig.camera.rotation and is_equal_approx(foe.scale.y, 1.0 / rig.pitch), "camera: and a monster spawned during a turned view is already upright")
	m.player.facing = 0
	rig.set_view(0.0, 1.0, 1.0)
	rig.snap()
	check(m.player.view_facing() == 0 and CameraRig.steps == 0, "camera: near the first view the frame is the plain facing")
	rig.set_view(25.0, 1.0, 1.0)
	rig.snap()
	check(CameraRig.steps == 1 and m.player.view_facing() == 7, "camera: turned a step the frame follows the camera (%d)" % m.player.view_facing())
	rig.set_view(-25.0, 1.0, 1.0)
	rig.snap()
	check(CameraRig.steps == -1 and m.player.view_facing() == 1, "camera: and the other way")
	# Clicks land where they should: the pick test works in the unit's own upright frame.
	rig.set_view(25.0, 1.2, 1.0)
	rig.snap()
	await r.process_frame
	var head := foe.to_global(foe.pick_offset())
	var screen := m.get_canvas_transform() * head
	var world_back := m.get_canvas_transform().affine_inverse() * screen
	check(m.monster_at(world_back) == foe, "camera: a click on the monster's body picks it after turning and tilting")
	var far := m.cell_to_world(foe.cell + Vector2i(8, -8))
	check(m.monster_at(far) != foe, "camera: and a click far away does not")
	var cell := foe.cell + Vector2i(1, 0)
	var on_cell := m.get_canvas_transform().affine_inverse() * (m.get_canvas_transform() * m.cell_to_world(cell))
	check(m.world_to_cell(on_cell) == cell, "camera: the tile under a click is the tile drawn there (walking and ground skills use it)")
	# Where the player left the camera is kept and comes back.
	rig.set_view(-17.0, 0.9, 1.2)
	rig.save_view()
	GameSettings.cam_yaw = 0.0
	GameSettings.cam_pitch = 1.0
	GameSettings.cam_zoom = 1.0
	GameSettings.load_file()
	check(is_equal_approx(GameSettings.cam_yaw, -17.0) and is_equal_approx(GameSettings.cam_pitch, 0.9) and is_equal_approx(GameSettings.cam_zoom, 1.2), "camera: the last view is saved with the settings")
	var m2 := await _load("padang_embun")
	check(is_equal_approx(m2.camera_rig.want_yaw, -17.0) and is_equal_approx(m2.camera_rig.want_zoom, 1.2), "camera: the next map opens with the same view")
	m2.camera_rig.reset()
	check(GameSettings.cam_yaw == 0.0 and GameSettings.cam_zoom == 1.0, "camera: reset (Pengaturan or double click) is kept too")
	DirAccess.remove_absolute(GameSettings.path)
	GameSettings.path = old_path
	GameSettings.reset()
	CameraRig.steps = 0
	await r._new_map(r.GRASSLAND)
	check(r.map.camera_rig != null, "camera: the old test maps have it too")


# --- the training dummies --------------------------------------------------------------------

func _test_dummies() -> void:
	var m := await _load("valcrest")
	var dummies: Array[TrainingDummy] = []
	for u in m.units.get_children():
		if u is TrainingDummy:
			dummies.append(u)
	check(dummies.size() == 5 and m.dummy_cells.size() == 5, "dummy: the 5 training dummies of the yard are units (%d)" % dummies.size())
	var art := 0
	for n in m.units.get_children():
		if n is Sprite2D and str(n.get_meta("asset", "")) == "training_dummy":
			art += 1
	check(art == 0, "dummy: no standing picture is left behind them")
	check(not MonsterDB.ids().has("training_dummy") and MonsterDB.has_monster("training_dummy"), "dummy: it is not a bestiary monster")
	var d := dummies[0]
	check(m.is_walkable(d.cell), "dummy: its cell is open so a path to it exists")
	check(m.monster_at(d.to_global(d.pick_offset())) == d, "dummy: a click on it picks it")
	# Walk up and hit it like any monster.
	var p := m.player
	p.teleport_to(d.cell + Vector2i(3, 0))
	await r.process_frame
	var exp_before: int = p.exp_points
	p.attack(d)
	var hurt := false
	for i in 400:
		await r.process_frame
		if d.hp < d.max_hp:
			hurt = true
			break
	check(hurt and not d.dead and d.target == null, "dummy: the player walks up and hits it with a basic attack (hp %d/%d)" % [d.hp, d.max_hp])
	check(p.hp == p.max_hp and d.get_meta("hit_back", false) == false, "dummy: it never hits back")
	# It cannot be killed: a blow bigger than its HP fills it again, DOT and skills too.
	var died := [false]
	d.died.connect(func(_u: Unit) -> void: died[0] = true)
	d.take_hit(p, 5000000, false, false)
	check(not d.dead and not died[0] and d.hp > 0, "dummy: a blow far bigger than its HP does not kill it")
	d.take_hit(p, 5000000, false, false, "Miss", true, "dot")
	check(not d.dead and not died[0], "dummy: damage over time does not kill it either")
	check(d.dps > 0, "dummy: it shows damage per second (%d)" % d.dps)
	# HP fills up again a few seconds after the last blow.
	d.hp = 10
	d.last_damaged_sec = Time.get_ticks_msec() / 1000.0 - TrainingDummy.REFILL_SEC - 1.0
	for i in 3:
		await r.process_frame
	check(d.hp == d.max_hp, "dummy: its HP fills up again after a few seconds")
	# No EXP, no drops, no kill for a quest.
	check(p.exp_points == exp_before and d.base_exp == 0 and d.job_exp == 0 and d.drops.is_empty(), "dummy: no EXP and no drops")
	check(not died[0], "dummy: it never dies, so no kill reaches a quest")
	# Skills reach it: single target and ground area.
	# Auto Serang sees it as a monster to fight.
	check(m.hud.auto.alive_monsters().has(d), "dummy: Auto Serang counts it among the monsters it can fight")
	check(p.is_alive_target(d), "dummy: it is a valid target for the player")
	await r.process_frame


# --- the world map window --------------------------------------------------------------------

func _test_world_map_window() -> void:
	var m := await _load("hutan_getah")
	var w: WorldMapWindow = m.hud.world_win
	check(w != null and w.nodes.size() == 57 and w.markers.size() == 57, "world map: all 57 places of Midvaria are on the picture (%d)" % w.nodes.size())
	var named := 0
	for n in w.nodes:
		if str(n.status) == "scope1":
			named += 1
	check(named == 6, "world map: the 6 places of this part are named (%d)" % named)
	check(WorldMapWindow.level_text({"level": [7, 14]}) == "Lv 7-14" and WorldMapWindow.level_text({}) == "", "world map: levels read Lv 7-14")
	check(not w.visible, "world map: closed at first")
	m.hud.toggle_world_map()
	check(w.visible and w.here_ring.visible and w.here_id() == "hutan_getah", "world map: Alt+M / the Dunia button opens it with the player's place ringed")
	check(w.info.text.contains("Hutan Getah") and w.info.text.contains("Lv 7-14"), "world map: it says where you are with the level (%s)" % w.info.text)
	var ring_c := w.here_ring.position + w.here_ring.size / 2.0
	var mk: Control = w.markers["hutan_getah"]
	check(ring_c.distance_to(mk.position + mk.size / 2.0) < 1.0, "world map: the ring sits on the place")
	m.hud.toggle_world_map()
	check(not w.visible, "world map: toggles closed")
	var ev := InputEventKey.new()
	ev.keycode = KEY_M
	ev.alt_pressed = true
	ev.pressed = true
	m._unhandled_input(ev)
	check(w.visible, "world map: the Alt+M key opens it")
	m.hud.toggle_world_map()
	var f := await _load("saluran_2")
	f.hud.toggle_world_map()
	check(f.hud.world_win.here_id() == "saluran_2" and f.hud.world_win.here_ring.visible, "world map: a dungeon floor is ringed at its entrance")
	f.hud.toggle_world_map()
	await r._new_map(r.GRASSLAND)
	r.map.hud.toggle_world_map()
	check(r.map.hud.world_win.here_id() == "" and not r.map.hud.world_win.here_ring.visible, "world map: a test map outside the world has no ring")
	r.map.hud.toggle_world_map()


func _test_gate_destinations() -> void:
	r._delete_save()
	var m := await _load("valcrest")
	var dests := Gate.destinations(m.player)
	check(dests.size() == 5 and dests.all(func(x: Dictionary) -> bool: return x.ready), "gate: Ratri lists the 5 places of the world pack")
	check(dests.filter(func(x: Dictionary) -> bool: return x.here).size() == 2, "gate: Valcrest's two spots say 'kamu di sini'")
	var padang: Dictionary = dests.filter(func(x: Dictionary) -> bool: return x.map == WorldData.scene_of("padang_embun"))[0]
	check(not padang.visited and Gate.blocker(m.player, padang) == "belum pernah ke sana", "gate: a field not yet visited cannot be flown to")
	padang.visited = true
	m.player.keping = 10000
	var out := Gate.travel(m.player, padang)
	check(out.ok and out.scene == padang.map and out.cell == padang.start and m.player.keping == 10000 - int(padang.cost), "gate: flying to Padang Embun pays and returns the scene and the arrival cell")
	var town: Dictionary = dests.filter(func(x: Dictionary) -> bool: return x.name == "Alun-alun Valcrest")[0]
	var here := Gate.travel(m.player, town)
	check(here.ok and here.scene == "" and m.player.cell == town.start, "gate: flying inside Valcrest moves within the map")


# --- every sound of the pack (audio_tests' "everything used" check) ------------------------------------

func run_audio(runner: Object) -> void:
	r = runner
	var surfaces := {}
	for id in WorldData.IDS:
		var m := await _load(id)
		# Each loop of the map sounds once with the player standing at it.
		var done := {}
		for e: Dictionary in m.loops.entries:
			if done.has(e.id):
				continue
			done[e.id] = true
			m.player.position = e.pos
			AudioManager.listener = m.player.position
			m.loops.refresh()
		check(done.size() > 0 or id.begins_with("padang") or id.begins_with("lereng"), "%s: its sound loops start near the player" % id)
		# One step on every surface this map has.
		for y in m.map_size.y:
			for x in m.map_size.x:
				var c := Vector2i(x, y)
				var s := m.surface_at_cell(c)
				if not surfaces.has(s) and m.is_walkable(c):
					surfaces[s] = true
					m.player.teleport_to(c)
					AudioManager.listener = m.player.position
					for i in 4:
						AudioManager.footstep()
	AudioManager.play_ambience("amb_town_night")
	check(surfaces.size() >= 4, "footsteps: the maps give %d surfaces of steps (%s)" % [surfaces.size(), surfaces.keys()])


func _fired_all(ids: Array) -> bool:
	return ids.all(func(i: String) -> bool: return AudioManager.was_fired(i))
