class_name WorldLoops
extends Node2D
## The sound loops of a world map that sit in one place: the fountain, the forge, torches, warp portals, drips,
## and the audio zones (market, canal, frog pond, windmill ...). Each is only data until the player comes within
## its reach; a small pool of AudioStreamPlayer2D plays the nearest ones, so 45 torches never mean 45 voices.
## Loop ids, volumes and reach come from AUDIO_NOTES.md of the pack (WorldProps.LOOP_SETTINGS).

const POOL := 10
const TICK := 0.4
## Most voices of one loop id at the same time (torches would otherwise fill the pool).
const MAX_SAME := {"loop_torch": 3, "loop_warp": 2, "loop_drip": 3}
## An audio zone longer than this many cells gets an emitter every this many cells.
const ZONE_STEP := 18

var entries: Array[Dictionary] = []
var map: WorldMap
var _players: Array[AudioStreamPlayer2D] = []
var _slots: Array[int] = []
var _clock := 0.0


func setup(m: WorldMap) -> void:
	map = m
	entries = m.props.loops.duplicate()
	for z: Dictionary in m.zones:
		if z.kind != "audio":
			continue
		for pos in _zone_points(z.rect):
			var st: Dictionary = WorldProps.LOOP_SETTINGS.get(z.sound, {"db": -4.0, "dist": 500.0})
			entries.append({"pos": pos, "id": str(z.sound), "db": float(st.db), "dist": float(st.dist), "bus": "Ambience"})


## Emitter positions (px) along an audio zone: its middle, or several along its long side.
func _zone_points(r: Rect2i) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var long := maxi(r.size.x, r.size.y)
	var n := maxi(int(ceil(float(long) / ZONE_STEP)), 1)
	for i in n:
		var t := (float(i) + 0.5) / float(n)
		var c := Vector2(r.position) + Vector2(r.size) * 0.5
		if r.size.x >= r.size.y:
			c.x = r.position.x + r.size.x * t
		else:
			c.y = r.position.y + r.size.y * t
		out.append(map.cell_to_world(Vector2i(roundi(c.x), roundi(c.y))))
	return out


func _process(delta: float) -> void:
	_clock -= delta
	if _clock <= 0.0:
		_clock = TICK
		refresh()


## Chooses the loops that sound now: those within reach of the player, closest first, at most MAX_SAME of an id.
func refresh() -> void:
	if map == null or map.player == null:
		return
	var at := map.player.position
	var near: Array = []
	for i in entries.size():
		var e: Dictionary = entries[i]
		var d := (e.pos as Vector2).distance_to(at)
		if d <= float(e.dist):
			near.append([d / float(e.dist), i])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var chosen: Array[int] = []
	var per_id := {}
	for n: Array in near:
		var id: String = entries[n[1]].id
		if int(per_id.get(id, 0)) >= int(MAX_SAME.get(id, 99)):
			continue
		per_id[id] = int(per_id.get(id, 0)) + 1
		chosen.append(n[1])
		if chosen.size() >= POOL:
			break
	while _players.size() < chosen.size():
		var p := AudioStreamPlayer2D.new()
		p.attenuation = 1.5
		p.max_polyphony = 1
		add_child(p)
		_players.append(p)
		_slots.append(-1)
	var taken := {}
	for i in _players.size():
		if _slots[i] in chosen:
			taken[_slots[i]] = true
		else:
			_slots[i] = -1
			_players[i].stop()
	var todo: Array[int] = []
	for c in chosen:
		if not taken.has(c):
			todo.append(c)
	for i in _players.size():
		if _slots[i] != -1 or todo.is_empty():
			continue
		_slots[i] = todo.pop_back()
		var e: Dictionary = entries[_slots[i]]
		var s := AudioManager.loop_stream(str(e.id))
		if s == null:
			continue
		var p := _players[i]
		p.stream = s
		p.bus = str(e.bus)
		p.volume_db = float(e.db)
		p.max_distance = float(e.dist)
		p.global_position = e.pos
		p.play(randf() * s.get_length())
		AudioManager.note_loop(str(e.id))


## Ids of the loops that sound right now.
func playing_ids() -> Array[String]:
	var out: Array[String] = []
	for i in _players.size():
		if _slots[i] != -1 and _players[i].playing:
			out.append(str(entries[_slots[i]].id))
	return out
