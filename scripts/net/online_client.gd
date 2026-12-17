class_name OnlineClient
extends NetClient
## The real server behind the pre-game screens: one binary WebSocket (WebSocketPeer) speaking the protobuf of
## res://proto/eterna.proto, the same file the Go server is built from. It answers every NetClient call with the
## same dictionaries FakeNetClient gave, so no screen changed. Requests carry an id and the response echoes it;
## everything the server sends on its own (entities, map change, kick) comes out as the `push` signal, and waits
## in a backlog until a world is there to read it.

signal push(name: String, body: Dictionary)
signal closed

const DEFAULT_URL := "ws://127.0.0.1:8080/ws"
const CONNECT_TIMEOUT := 5.0
const REQUEST_TIMEOUT := 12.0
const PING_SEC := 10.0
const BACKLOG_MAX := 400

## Tests and `--server=` point this somewhere else.
static var config_path := "user://net.cfg"

class Pending:
	extends RefCounted
	signal done(res: Dictionary)
	var resolved := false

var url := ""
var ws: WebSocketPeer
var codec: ProtoCodec
var ping_ms := 0
var server_count := 0
## What the server said on entering the world or changing map: {entity_id, tick_hz, nearby, map, x, y}.
var world: Dictionary = {}
var backlog: Array = []
var listeners := 0

var _next_id := 1
var _pending: Dictionary = {}
var _pump: Node
var _connecting := false
var _ping_left := 0.0
var _account_token := ""


func _init(server_url := "") -> void:
	url = server_url if server_url != "" else resolve_url()
	codec = ProtoCodec.shared()


## `--server=host:port` (or a ws:// URL) on the command line, else [server] url in user://net.cfg, else localhost.
static func resolve_url() -> String:
	var raw := ""
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with("--server="):
			raw = a.substr(9)
	if raw == "":
		var cfg := ConfigFile.new()
		if cfg.load(config_path) == OK:
			raw = str(cfg.get_value("server", "url", ""))
	if raw == "":
		return DEFAULT_URL
	if not raw.begins_with("ws://") and not raw.begins_with("wss://"):
		raw = "ws://" + raw
	if not raw.substr(raw.find("://") + 3).contains("/"):
		raw += "/ws"
	return raw


func host_text() -> String:
	var s := url.substr(url.find("://") + 3)
	return s.substr(0, s.find("/")) if s.contains("/") else s


# --- connection ------------------------------------------------------------------------

func is_open() -> bool:
	return ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func warm_up() -> void:
	ensure_connected()


## Opens the socket when it is not open; true when it is open (after up to CONNECT_TIMEOUT seconds).
func ensure_connected() -> bool:
	if is_open():
		return true
	if not _connecting:
		_connecting = true
		ws = WebSocketPeer.new()
		ws.max_queued_packets = 4096
		ws.inbound_buffer_size = 1 << 20
		ws.outbound_buffer_size = 1 << 20
		if ws.connect_to_url(url) != OK:
			ws = null
			_connecting = false
			return false
		_ensure_pump()
	var waited := 0.0
	var tree := _tree()
	while _connecting and waited < CONNECT_TIMEOUT:
		await tree.process_frame
		waited += tree.root.get_process_delta_time()
		if ws == null:
			break
	if not is_open():
		_connecting = false
		if ws != null:
			ws.close()
			ws = null
		status_changed.emit()
		return false
	return true


func _ensure_pump() -> void:
	if _pump != null and is_instance_valid(_pump):
		return
	_pump = Node.new()
	_pump.name = "OnlineClientPump"
	_pump.set_script(preload("res://scripts/net/online_pump.gd"))
	_pump.client = self
	_tree().root.add_child.call_deferred(_pump)


## Called every frame by the pump.
func poll(delta: float) -> void:
	if ws == null:
		return
	ws.poll()
	match ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if _connecting:
				_connecting = false
				_ping_left = 0.0
				status_changed.emit()
			while ws.get_available_packet_count() > 0:
				_on_bytes(ws.get_packet())
			_ping_left -= delta
			if _ping_left <= 0.0:
				_ping_left = PING_SEC
				_send({"id": _alloc_id(), "ping": {"client_ms": Time.get_ticks_msec() & 0x7fffffff}})
		WebSocketPeer.STATE_CLOSED:
			_on_closed()


func _on_closed() -> void:
	var was_open := not _connecting
	ws = null
	_connecting = false
	for id: int in _pending.keys():
		_resolve(id, {"error": "disconnected"})
	status_changed.emit()
	if was_open:
		closed.emit()


## Politely ends the connection (a logout first, so the server saves and releases the account).
func shutdown() -> void:
	if is_open():
		_send({"id": 0, "logout_req": {}})
		for _i in 6:
			ws.poll()
			OS.delay_msec(15)
		ws.close()
	_account_token = ""


func _alloc_id() -> int:
	var id := _next_id
	_next_id = _next_id % 0x7fffffff + 1
	return id


func _send(packet: Dictionary) -> void:
	if is_open():
		ws.send(codec.encode("Packet", packet), WebSocketPeer.WRITE_MODE_BINARY)


func _on_bytes(bytes: PackedByteArray) -> void:
	var pkt := codec.decode("Packet", bytes)
	if pkt.has("_error"):
		push_warning("OnlineClient: bad packet (%s)" % pkt._error)
		return
	var b := codec.body_of(pkt)
	var id := int(pkt.id)
	if id != 0 and _pending.has(id):
		_resolve(id, b[1])
		return
	if b[0] == "pong":
		ping_ms = maxi(0, (Time.get_ticks_msec() & 0x7fffffff) - int(b[1].client_ms))
		return
	if b[0] == "" or b[0] == "save_res" or b[0] == "pong":
		return
	if listeners > 0:
		push.emit(b[0], b[1])
	else:
		backlog.append([b[0], b[1]])
		if backlog.size() > BACKLOG_MAX:
			backlog.pop_front()


func _resolve(id: int, body: Dictionary) -> void:
	var p: Pending = _pending.get(id)
	_pending.erase(id)
	if p != null and not p.resolved:
		p.resolved = true
		p.done.emit(body)


## One request and its answer: the response body (it has "error": "" on success).
func _request(body_name: String, body: Dictionary) -> Dictionary:
	if not await ensure_connected():
		return {"error": "unreachable"}
	var id := _alloc_id()
	var p := Pending.new()
	_pending[id] = p
	_send({"id": id, body_name: body})
	_tree().create_timer(REQUEST_TIMEOUT).timeout.connect(func() -> void:
		if _pending.has(id):
			_resolve(id, {"error": "timeout"}))
	var res: Dictionary = await p.done
	return res


static func _ok(r: Dictionary) -> bool:
	return str(r.get("error", "")) == ""


static func _fail(r: Dictionary) -> Dictionary:
	return {"ok": false, "error": str(r.get("error", "server_error"))}


# --- NetClient calls --------------------------------------------------------------------

func status() -> Dictionary:
	return {"online": is_open(), "servers": server_count}


func check_account_id(id: String) -> Dictionary:
	var r := await _request("check_account_req", {"username": id})
	if not _ok(r):
		return _fail(r).merged({"available": false})
	return {"ok": true, "error": "", "available": bool(r.available)}


func register(id: String, password: String) -> Dictionary:
	var r := await _request("register_req", {"username": id, "password": password})
	return {"ok": true, "error": ""} if _ok(r) else _fail(r)


func login(id: String, password: String) -> Dictionary:
	var r := await _request("login_req", {"username": id, "password": password})
	if not _ok(r):
		return _fail(r)
	_account_token = str(r.token)
	var servers: Array = []
	for s: Dictionary in r.servers:
		servers.append(_server_entry(s))
	server_count = servers.size()
	status_changed.emit()
	return {"ok": true, "error": "", "session_token": _account_token, "account_id": str(r.account_id),
		"servers": servers, "last_server_id": str(r.last_server_id) if str(r.last_server_id) != "" else "embun"}


func _server_entry(s: Dictionary) -> Dictionary:
	# The server's load is a percentage; the list draws 0 to 5 pips.
	var pips := clampi(ceili(float(s.load) / 20.0), 0, 5)
	return {"id": str(s.id), "name": str(s.name), "region": str(s.region), "ping_ms": ping_ms, "load": pips,
		"status": str(s.status), "maintenance_until": str(s.maintenance_until), "char_count": int(s.char_count)}


func logout() -> void:
	if is_open() and _account_token != "":
		_send({"id": 0, "logout_req": {}})
	_account_token = ""
	SaveGame.go_offline()


func enter_server(token: String, server_id: String) -> Dictionary:
	var r := await _request("enter_server_req", {"token": token, "server_id": server_id})
	if not _ok(r):
		return _fail(r).merged({"server_name": str(r.get("server_name", ""))})
	var out: Array = []
	for c: Dictionary in r.characters:
		out.append(entry(c))
	return {"ok": true, "error": "", "characters": out, "server_name": str(r.server_name)}


func check_name(server_id: String, name_text: String) -> Dictionary:
	var r := await _request("check_name_req", {"server_id": server_id, "name": name_text})
	if not _ok(r):
		return _fail(r).merged({"available": false})
	return {"ok": true, "error": "", "available": bool(r.available)}


func create_character(server_id: String, slot: int, name_text: String, gender: String, hair_style: String, hair_color: String) -> Dictionary:
	var r := await _request("create_char_req", {"server_id": server_id, "slot": slot, "name": name_text, "gender": gender,
		"hair_style": hair_style, "hair_color": hair_color})
	if not _ok(r):
		return _fail(r)
	return {"ok": true, "error": "", "character": entry(r.character)}


func delete_character(server_id: String, char_id: String, typed_name: String) -> Dictionary:
	var r := await _request("delete_char_req", {"server_id": server_id, "char_id": int(char_id), "typed_name": typed_name})
	return {"ok": true, "error": ""} if _ok(r) else _fail(r)


## Goes into the world. Besides the character it hands over the save the game starts from (SaveGame reads it
## instead of a file from now on) and the entities already around.
func enter_world(server_id: String, char_id: String) -> Dictionary:
	backlog.clear()
	var r := await _request("enter_world_req", {"server_id": server_id, "char_id": int(char_id)})
	if not _ok(r):
		return _fail(r)
	var ch := entry(r.character)
	var save := OnlineSave.to_save(r.get("progress", {}), ch)
	world = {"entity_id": int(r.entity_id), "tick_hz": int(r.tick_hz), "nearby": r.nearby, "map": str(r.character.map),
		"x": int(r.character.x), "y": int(r.character.y)}
	SaveGame.online = true
	SaveGame.online_data = save
	SaveGame.sink = _on_save
	return {"ok": true, "error": "", "character": ch, "map_id": ch.map, "entity_id": int(r.entity_id)}


## The player goes back to the character list: the server saves and takes the character off the map.
func leave_world(server_id: String) -> Dictionary:
	var r := await _request("leave_world_req", {})
	SaveGame.go_offline()
	if not _ok(r):
		return _fail(r)
	var out: Array = []
	for c: Dictionary in r.characters:
		out.append(entry(c))
	return {"ok": true, "error": "", "characters": out}


func _on_save(data: Dictionary) -> void:
	_send({"id": 0, "save_req": {"progress": OnlineSave.to_progress(data)}})


# --- what the world sends and asks --------------------------------------------------------

func send_move(x: int, y: int, seq := 0) -> void:
	_send({"id": 0, "move_request": {"x": x, "y": y, "seq": seq}})


func send_warp(warp_id: String) -> void:
	_send({"id": 0, "warp_request": {"warp_id": warp_id}})


func send_teleport(map_id: String, x: int, y: int, reason := "") -> void:
	_send({"id": 0, "teleport_request": {"map": map_id, "x": x, "y": y, "reason": reason}})


## A world starts reading pushes: whatever came in meanwhile is handed over first.
func attach_world() -> Array:
	listeners += 1
	var held := backlog
	backlog = []
	return held


func detach_world() -> void:
	listeners = maxi(listeners - 1, 0)


# --- conversion -------------------------------------------------------------------------

## A character of the server as the screens know it (see FakeNetClient.entry).
static func entry(c: Dictionary) -> Dictionary:
	var job_id := str(c.job_id)
	var scene := WorldData.scene_of(str(c.map)) if WorldData.has_map(str(c.map)) else TitleScreen.GAME_SCENE
	return {"slot": int(c.slot), "char_id": str(c.char_id), "name": str(c.name), "gender": str(c.gender),
		"hair_style": str(c.hair_style), "hair_color": str(c.hair_color),
		"job_id": job_id, "job": str(SkillDB.job_info(job_id).name) if SkillDB.has_job(job_id) else job_id.capitalize(),
		"base_level": int(c.base_level), "job_level": int(c.job_level),
		"hp": int(c.hp), "hp_max": maxi(int(c.hp_max), 1), "sp": int(c.sp), "sp_max": maxi(int(c.sp_max), 1),
		"map": scene, "map_name": TitleScreen.map_name(scene), "x": int(c.x), "y": int(c.y), "last_played": int(c.last_played)}
