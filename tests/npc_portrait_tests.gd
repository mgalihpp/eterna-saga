extends RefCounted
## Every NPC shows a portrait in its dialog: the four sheet NPCs their own, Liora the crop of her SVG, the townsfolk
## the busts of assets/sprites/npc/portraits (168x220, one per NPC, no two alike). Talking to each townsfolk NPC in its
## own map puts its portrait in the dialog slot without a cut-in, and the minimap draws its face. `r` is run_tests.gd.

const SIZE := Vector2i(168, 220)

var r: Object


func check(ok: bool, what: String) -> void:
	r.check(ok, what)


func run(runner: Object) -> void:
	r = runner
	_test_files()
	await _test_dialogs()
	r._delete_save()


func _test_files() -> void:
	var seen := {}
	var townsfolk := 0
	for id in NpcDB._all():
		var d := NpcDB.get_npc(id)
		if d.job_sprite == "":
			continue
		townsfolk += 1
		check(NpcDB.has_portrait_file(id), "portrait %s: the file is there" % id)
		var tex := NpcDB.portrait(id)
		check(tex != null and Vector2i(tex.get_size()) == SIZE, "portrait %s: loads at %s" % [id, SIZE])
		if tex == null:
			continue
		var img := tex.get_image()
		if img.is_compressed():
			img.decompress()
		# The face sits in the middle of the picture: skin there, not an empty or see-through picture.
		var c := img.get_pixel(SIZE.x / 2, int(SIZE.y * 0.42))
		check(c.a > 0.95, "portrait %s: the face fills the middle (%s)" % [id, c])
		var opaque := 0
		for y in range(0, SIZE.y, 4):
			for x in range(0, SIZE.x, 4):
				if img.get_pixel(x, y).a > 0.5:
					opaque += 1
		check(opaque > (SIZE.x / 4) * (SIZE.y / 4) / 2, "portrait %s: more than half of the picture is drawn (%d)" % [id, opaque])
		var key := img.get_data().hex_encode().sha256_text()
		check(not seen.has(key), "portrait %s: differs from every other portrait%s" % [id, "" if not seen.has(key) else " (same as %s)" % seen.get(key)])
		seen[key] = id
		check(NpcDB.minimap_head(id) != null and Minimap.npc_portrait(id) == NpcDB.minimap_head(id), "portrait %s: the minimap draws its face" % id)
	check(townsfolk == 28, "portraits: all 28 townsfolk checked (%d)" % townsfolk)
	for id in ["kalaya", "ratri", "dharu", "kumis"]:
		check(NpcDB.portrait(id) != null and NpcDB.portrait(id).get_width() == 128, "portrait %s: keeps its own sheet portrait" % id)
	check(NpcDB.portrait("liora") == null and Minimap.npc_portrait("liora") != null, "portrait liora: the dialog crops her SVG as before")


## Talks to every NPC on every map it stands on: the dialog slot always shows a picture.
func _test_dialogs() -> void:
	var scenes := {}
	for id in NpcDB._all():
		var d := NpcDB.get_npc(id)
		scenes[d.map] = true
		for s in d.also:
			scenes[s] = true
	var talked := {}
	for scene: String in scenes:
		if not ResourceLoader.exists(scene):
			continue
		await r._new_map(scene)
		var map: MovementMap = r.map
		var hud = map.hud
		r.root.size = Vector2i(1280, 720)
		await r.process_frame
		for u in map.units.get_children():
			if not (u is Npc):
				continue
			var n := u as Npc
			var p: Player = r.player
			p.dead = false
			p.teleport_to(Gate.respawn_cell_next_to(map, n))
			hud.open_npc(n)
			await r.process_frame
			var dlg: NpcDialog = hud.npc_dialog()
			var tex: Texture2D = dlg._portrait.texture
			var ok: bool = dlg.is_open() and tex != null and tex.get_width() > 0
			var sheet: String = NpcDB.get_npc(n.id).sheet
			if NpcDB.get_npc(n.id).job_sprite != "":
				ok = ok and tex == NpcDB.portrait(n.id) and not dlg._cut_in.visible
			elif sheet != "":
				ok = ok and tex == NpcDB.portrait(n.id) and dlg._cut_in.visible
			check(ok, "dialog %s on %s: shows its portrait" % [n.id, scene.get_file()])
			talked[n.id] = true
			hud.close_npc()
			await r.process_frame
	var missing := []
	for id in NpcDB._all():
		if NpcDB.is_present(id) and not talked.has(id):
			missing.append(id)
	check(missing.is_empty(), "dialogs: talked to every NPC (%d, missing %s)" % [talked.size(), missing])
