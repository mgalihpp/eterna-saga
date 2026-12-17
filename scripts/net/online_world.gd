class_name OnlineWorld
extends Node
## Keeps one world map in step with the server. The player still walks at once on its own A* path (that is the
## prediction); the server finds its own path, and what it says wins: if the player ends up somewhere else, it is put
## there. Other players are RemotePlayer nodes that walk what the server sends. The map adds one of these as a child
## when the game is online (see MovementMap._ready).

const SEND_GAP_MSEC := 110
## A player this many tiles away from where the server says it stands is moved there at once.
const SNAP_DISTANCE := 3
const RECONNECT_SEC := 2.5

signal map_changed(map_id: String, cell: Vector2i)

var map: MovementMap
var net: OnlineClient
var player: Player
var map_id := ""
var self_id := 0
var remotes: Dictionary = {}
## Where the server says the player stands (kept from its EntityMove / EntityStop / MapChange).
var server_cell := Vector2i.ZERO
var rejects := 0

var _goal := Vector2i(-1, -1)
var _goal_sent_msec := -10000
var _goal_pending := false
var _suppress := false
var _seq := 0
var _lost := false


static func attach(on_map: MovementMap) -> OnlineWorld:
	var w := OnlineWorld.new()
	w.name = "OnlineWorld"
	w.map = on_map
	w.net = CharacterSession.net as OnlineClient
	on_map.add_child(w)
	return w


func _ready() -> void:
	player = map.player
	map_id = WorldData.id_of(map.scene_file_path)
	self_id = int(net.world.get("entity_id", 0))
	for held: Array in net.attach_world():
		_on_push(held[0], held[1])
	server_cell = Vector2i(int(net.world.get("x", player.cell.x)), int(net.world.get("y", player.cell.y)))
	if net.world.get("map", map_id) == map_id:
		_snap_player(server_cell)
	for e: Dictionary in net.world.get("nearby", []):
		_appear(e)
	net.world["nearby"] = []
	net.push.connect(_on_push)
	net.closed.connect(_on_closed)
	player.walk_started.connect(_on_walk_started)
	player.teleported.connect(_on_teleported)
	SaveGame.map_sink = _on_map_write
	_add_name_tag()


func _exit_tree() -> void:
	if net == null:
		return
	net.detach_world()
	if net.push.is_connected(_on_push):
		net.push.disconnect(_on_push)
	if net.closed.is_connected(_on_closed):
		net.closed.disconnect(_on_closed)
	SaveGame.map_sink = Callable()


func _add_name_tag() -> void:
	var tag := PlayerTag.new()
	tag.name = "NameTag"
	tag.player = player
	player.add_child(tag)


# --- what the player does -----------------------------------------------------------------

func _on_walk_started(goal: Vector2i) -> void:
	if _suppress:
		return
	_goal = goal
	_goal_pending = true


func _process(_delta: float) -> void:
	if _goal_pending and Time.get_ticks_msec() - _goal_sent_msec >= SEND_GAP_MSEC:
		_goal_pending = false
		_goal_sent_msec = Time.get_ticks_msec()
		_seq += 1
		net.send_move(_goal.x, _goal.y, _seq)


func _on_teleported(c: Vector2i) -> void:
	if _suppress:
		return
	net.send_teleport(map_id, c.x, c.y, "jump")
	_goal_pending = false


## SaveGame.write(player, scene, cell): the player is leaving for another map (the Pigeon Gate).
func _on_map_write(scene: String, c: Vector2i) -> void:
	var id := WorldData.id_of(scene)
	if id != "" and id != map_id:
		net.send_teleport(id, c.x, c.y, "travel")


## Asks the server to take the player through a warp of this map. Returns true when the server did.
func warp(warp_id: String) -> bool:
	net.send_warp(warp_id)
	var res: Array = await _wait_map_change()
	return res.size() > 0


func _wait_map_change() -> Array:
	var got := []
	var done := false
	var on_change := func(id: String, c: Vector2i) -> void:
		got.assign([id, c])
		done = true
	map_changed.connect(on_change)
	var t := Time.get_ticks_msec()
	while not done and Time.get_ticks_msec() - t < 4000 and is_inside_tree():
		await get_tree().process_frame
	if map_changed.is_connected(on_change):
		map_changed.disconnect(on_change)
	return got


# --- what the server says ---------------------------------------------------------------

func _on_push(name_: String, b: Dictionary) -> void:
	match name_:
		"entity_appear":
			_appear(b.entity)
		"entity_vanish":
			_vanish(int(b.id))
		"entity_move":
			_on_move(b)
		"entity_stop":
			_on_stop(b)
		"move_reject":
			_on_reject(b)
		"map_change":
			_on_map_change(b)
		"kick":
			_lose("Koneksi diputus server: %s" % str(b.reason))


func _appear(e: Dictionary) -> void:
	var id := int(e.id)
	if id == self_id or remotes.has(id):
		return
	var rp := RemotePlayer.new()
	rp.setup(e, map)
	map.units.add_child(rp)
	remotes[id] = rp
	if not rp.queue.is_empty() and not rp.is_moving():
		rp._next_step(0.0)


func _vanish(id: int) -> void:
	var rp: RemotePlayer = remotes.get(id)
	if rp != null:
		rp.queue_free()
		remotes.erase(id)


func _on_move(b: Dictionary) -> void:
	var id := int(b.id)
	if id == self_id:
		server_cell = Vector2i(int(b.x), int(b.y))
		return
	var rp: RemotePlayer = remotes.get(id)
	if rp != null:
		rp.walk_from(int(b.x), int(b.y), b.path)


func _on_stop(b: Dictionary) -> void:
	var id := int(b.id)
	var at := Vector2i(int(b.x), int(b.y))
	if id == self_id:
		server_cell = at
		_reconcile(at)
		return
	var rp: RemotePlayer = remotes.get(id)
	if rp != null:
		rp.stop_at(at.x, at.y)


## The server has the player at `at` and the walk is over. A player standing elsewhere is put there; one still
## walking (a newer click) is left alone unless it is far off.
func _reconcile(at: Vector2i) -> void:
	var off := (player.cell - at).abs()
	var dist := maxi(off.x, off.y)
	if player.is_moving() or not player.path.is_empty():
		if dist > SNAP_DISTANCE + 2:
			_snap_player(at)
		return
	if dist > 0:
		_snap_player(at)


func _on_reject(b: Dictionary) -> void:
	rejects += 1
	_snap_player(Vector2i(int(b.x), int(b.y)))


func _snap_player(c: Vector2i) -> void:
	_suppress = true
	player.path.clear()
	player.teleport_to(c)
	_suppress = false
	_goal_pending = false


func _on_map_change(b: Dictionary) -> void:
	var id := str(b.map)
	var c := Vector2i(int(b.x), int(b.y))
	net.world["map"] = id
	net.world["x"] = c.x
	net.world["y"] = c.y
	net.world["nearby"] = b.nearby
	server_cell = c
	if id == map_id:
		_snap_player(c)
		for e: Dictionary in b.nearby:
			_appear(e)
	map_changed.emit(id, c)


func _on_closed() -> void:
	_lose("Koneksi terputus.")


## The connection is gone: say so, then go back to the login screen.
func _lose(text: String) -> void:
	if _lost:
		return
	_lost = true
	if map.hud != null:
		map.hud.add_message(text)
	Pregame.next_status = text
	Pregame.next_status_kind = "err"
	await get_tree().create_timer(RECONNECT_SEC).timeout
	if not is_inside_tree():
		return
	SaveGame.go_offline()
	CharacterSession.clear()
	get_tree().change_scene_to_file(TitleScreen.PREGAME_SCENE)
