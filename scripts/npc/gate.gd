class_name Gate
## Ratri's other two services: the respawn point and the Pigeon Gate. The gate only flies to maps the
## character has stood on, and charges Keping; destinations the game has no map for yet (the spec marks
## them as placeholders) are listed but cannot be picked.

## Where each destination of the spec goes: its scene and arrival tile. A name missing here has no map yet.
const MAPS := {
	"Padang Embun": {"scene": "res://scenes/test/grassland_test.tscn", "start": Vector2i(2, 15)},
}


## [{name, cost, map, visited, here, ready, start}] in the order of the spec. On a world map (Valcrest and the
## fields) the list is Ratri's world_teleport of npcs.json instead: the places of the world pack.
static func destinations(p: Player) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if p.map is WorldMap:
		for row: Dictionary in NpcDB.get_npc("ratri").world_teleport:
			var scene := WorldData.scene_of(str(row.map))
			out.append({
				"name": str(row.label),
				"cost": int(row.price),
				"map": scene,
				"visited": scene in p.visited_maps,
				"here": p.map.scene_file_path == scene,
				"ready": true,
				"start": WorldData.cell_of(row.cell),
			})
		return out
	for row: Array in NpcSpec.functions("ratri").teleport.destinations_example:
		var map: String = MAPS.get(row[0], {}).get("scene", "")
		out.append({
			"name": str(row[0]),
			"cost": int(row[1]),
			"map": map,
			"visited": map != "" and map in p.visited_maps,
			"here": map != "" and p.map != null and p.map.scene_file_path == map,
			"ready": map != "",
			"start": MAPS.get(row[0], {}).get("start", Vector2i.ZERO),
		})
	return out


## Why the player cannot fly to `dest` (a row of destinations()), or "".
static func blocker(p: Player, dest: Dictionary) -> String:
	if not dest.ready:
		return "belum ada petanya"
	if not dest.visited:
		return "belum pernah ke sana"
	if p.keping < int(dest.cost):
		return "Keping kurang (butuh %s)" % UiKit.format_number(int(dest.cost))
	return ""


## Flies to a destination: pays, then moves within this map or writes a save on the other map and returns
## its scene path for the caller to load. Returns {ok, why, scene}: scene is "" when the player stays on this map.
static func travel(p: Player, dest: Dictionary) -> Dictionary:
	var why := blocker(p, dest)
	if why != "":
		return {"ok": false, "why": why, "scene": ""}
	p.keping -= int(dest.cost)
	var scene: String = dest.map
	var start: Vector2i = dest.get("start", MAPS.get(dest.name, {}).get("start", Vector2i.ZERO))
	p.stats_changed.emit()
	if p.map.scene_file_path == scene:
		p.path.clear()
		p.teleport_to(start)
		return {"ok": true, "why": "", "scene": ""}
	return {"ok": true, "why": "", "scene": scene, "cell": start}


## A walkable tile next to the NPC, where a fainted character gets up (the NPC's own tile is blocked).
static func respawn_cell_next_to(m: MovementMap, npc: Npc) -> Vector2i:
	for d: Vector2i in [Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, -1), Vector2i(-1, -1)]:
		if m.is_walkable(npc.cell + d):
			return npc.cell + d
	return m.start_cell()


## Ratri's "simpan titik": the player gets up here after fainting, and the skills that return to the save
## point (Pilgrim's Leap, Sanctum Gate) bring them here too.
static func save_point(p: Player, npc: Npc) -> Vector2i:
	var cell := respawn_cell_next_to(p.map, npc)
	p.spawn_cell = cell
	p.save_point = cell
	p.respawn_map = p.map.scene_file_path
	return cell
