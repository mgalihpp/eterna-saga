class_name FakeNetClient
extends NetClient
## A server that lives in two local files, so the pre-game flow works before the real server exists.
## Accounts keep a salted SHA-256 of the password (never the password); characters are kept per account and server.
## Names are unique per server and case-insensitive, across every account. `latency` fakes the network (0 in tests).

## Tests point these somewhere else, like SaveGame.path.
static var accounts_path := "user://pregame/accounts.json"
static var characters_path := "user://pregame/characters.json"

const SERVERS := [
	{"id": "embun", "name": "Embun", "region": "Asia Tenggara", "ping_ms": 24, "load": 2, "status": "online", "maintenance_until": ""},
	{"id": "fajar", "name": "Fajar", "region": "Asia Tenggara", "ping_ms": 31, "load": 4, "status": "online", "maintenance_until": ""},
	{"id": "senja", "name": "Senja", "region": "Asia Tenggara", "ping_ms": 38, "load": 5, "status": "full", "maintenance_until": ""},
	{"id": "rembulan", "name": "Rembulan", "region": "Asia Timur", "ping_ms": 62, "load": 0, "status": "maintenance", "maintenance_until": "15.00 WIB"},
]
const RESERVED := ["admin", "gm", "moderator", "eterna", "system"]
const START_HP := 120
const START_SP := 24

var latency := 0.35
## Set by tests to see what the screens ask for.
var calls: Array[String] = []

## The one connection this client holds: the token login handed out and the account behind it.
var _token := ""
var _account := ""


func _wait() -> void:
	if latency > 0.0:
		await Engine.get_main_loop().create_timer(latency).timeout


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


func _write(path: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()


static func _hash(salt: String, pw: String) -> String:
	return (salt + pw).sha256_text()


func _server(id: String) -> Dictionary:
	for s: Dictionary in SERVERS:
		if s.id == id:
			return s
	return {}


func status() -> Dictionary:
	return {"online": true, "servers": SERVERS.size()}


func login(id: String, password: String) -> Dictionary:
	calls.append("login")
	await _wait()
	var accounts: Dictionary = _read(accounts_path).get("accounts", {})
	var acc: Variant = accounts.get(id)
	if not acc is Dictionary or _hash(str(acc.salt), password) != str(acc.hash):
		return {"ok": false, "error": "bad_credentials"}
	_token = (str(randi()) + str(Time.get_ticks_usec())).sha256_text().substr(0, 24)
	_account = id
	var meta: Dictionary = _read(characters_path)
	return {"ok": true, "error": "", "session_token": _token, "account_id": id, "servers": server_list(id),
		"last_server_id": str(meta.get("last_server", {}).get(id, "embun"))}


func logout() -> void:
	_token = ""
	_account = ""


func server_list(account: String) -> Array:
	var chars: Dictionary = _read(characters_path).get("characters", {}).get(account, {})
	var out: Array = []
	for s: Dictionary in SERVERS:
		var e := s.duplicate()
		e["char_count"] = (chars.get(s.id, []) as Array).size()
		out.append(e)
	return out


func check_account_id(id: String) -> Dictionary:
	calls.append("check_account_id")
	await _wait()
	if id_problem(id) != "":
		return {"ok": false, "error": "invalid_id"}
	var accounts: Dictionary = _read(accounts_path).get("accounts", {})
	if accounts.has(id):
		return {"ok": false, "error": "taken_account", "available": false}
	return {"ok": true, "error": "", "available": true}


func register(id: String, password: String) -> Dictionary:
	calls.append("register")
	await _wait()
	if id_problem(id) != "":
		return {"ok": false, "error": "invalid_id"}
	if password_problem(password) != "":
		return {"ok": false, "error": "weak_password"}
	var data := _read(accounts_path)
	var accounts: Dictionary = data.get("accounts", {})
	if accounts.has(id):
		return {"ok": false, "error": "taken_account"}
	var salt := str(randi()) + str(Time.get_ticks_usec())
	accounts[id] = {"salt": salt, "hash": _hash(salt, password)}
	data["accounts"] = accounts
	_write(accounts_path, data)
	return {"ok": true, "error": ""}


func enter_server(token: String, server_id: String) -> Dictionary:
	calls.append("enter_server")
	await _wait()
	if token == "" or token != _token:
		return {"ok": false, "error": "no_session"}
	var account := _account
	var s := _server(server_id)
	if s.is_empty():
		return {"ok": false, "error": "invalid"}
	if s.status == "maintenance":
		return {"ok": false, "error": "maintenance"}
	if s.status == "full":
		return {"ok": false, "error": "server_full", "server_name": s.name}
	var data := _read(characters_path)
	var last: Dictionary = data.get("last_server", {})
	last[account] = server_id
	data["last_server"] = last
	_write(characters_path, data)
	var out: Array = []
	for c: Dictionary in _chars(data, account, server_id):
		out.append(entry(c))
	return {"ok": true, "error": "", "characters": out}


func _chars(data: Dictionary, account: String, server_id: String) -> Array:
	return data.get("characters", {}).get(account, {}).get(server_id, [])


## A stored character plus what its own save says (level, hp, map, last played); a character never played shows the start values.
func entry(c: Dictionary) -> Dictionary:
	var e := c.duplicate()
	e["job"] = "Fledgling"
	e["job_id"] = "fledgling"
	e["base_level"] = 1
	e["job_level"] = 1
	e["hp"] = START_HP
	e["hp_max"] = START_HP
	e["sp"] = START_SP
	e["sp_max"] = START_SP
	e["map"] = TitleScreen.GAME_SCENE
	e["map_name"] = TitleScreen.map_name(TitleScreen.GAME_SCENE)
	var path := CharacterSession.save_path(str(c.char_id))
	if FileAccess.file_exists(path):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary:
			e["base_level"] = clampi(int(d.get("level", 1)), 1, 99)
			e["job_level"] = clampi(int(d.get("job_level", 1)), 1, Player.JOB_MAX_LEVEL)
			e["hp_max"] = maxi(int(d.get("max_hp", START_HP)), 1)
			e["hp"] = clampi(int(d.get("hp", e.hp_max)), 0, int(e.hp_max))
			e["sp_max"] = maxi(int(d.get("max_sp", START_SP)), 1)
			e["sp"] = clampi(int(d.get("sp", e.sp_max)), 0, int(e.sp_max))
			var job := str(d.get("job", "fledgling"))
			e["job_id"] = job
			e["job"] = str(SkillDB.job_info(job).name) if SkillDB.has_job(job) else job.capitalize()
			var map_path := str(d.get("map", TitleScreen.GAME_SCENE))
			if map_path.begins_with("res://") and ResourceLoader.exists(map_path):
				e["map"] = map_path
				e["map_name"] = TitleScreen.map_name(map_path)
		var played := FileAccess.get_modified_time(path)
		if played > int(e.get("last_played", 0)):
			e["last_played"] = played
	return e


func _name_taken(data: Dictionary, server_id: String, name_text: String) -> bool:
	var lower := name_text.to_lower()
	var all: Dictionary = data.get("characters", {})
	for account: String in all:
		for c: Dictionary in all[account].get(server_id, []):
			if str(c.name).to_lower() == lower:
				return true
	return false


func check_name(server_id: String, name_text: String) -> Dictionary:
	calls.append("check_name")
	await _wait()
	if name_problem(name_text) != "":
		return {"ok": false, "error": "invalid_name"}
	if name_text.to_lower() in RESERVED:
		return {"ok": false, "error": "reserved_name", "available": false}
	if _name_taken(_read(characters_path), server_id, name_text):
		return {"ok": false, "error": "taken_name", "available": false}
	return {"ok": true, "error": "", "available": true}


func create_character(server_id: String, slot: int, name_text: String, gender: String, hair_style: String, hair_color: String) -> Dictionary:
	calls.append("create_character")
	await _wait()
	var account := _account
	if account == "":
		return {"ok": false, "error": "no_session"}
	if _server(server_id).is_empty() or slot < 0 or slot >= SLOTS or not CharacterLook.is_valid(gender, hair_style, hair_color):
		return {"ok": false, "error": "invalid"}
	if name_problem(name_text) != "":
		return {"ok": false, "error": "invalid_name"}
	if name_text.to_lower() in RESERVED:
		return {"ok": false, "error": "reserved_name"}
	var data := _read(characters_path)
	if _name_taken(data, server_id, name_text):
		return {"ok": false, "error": "taken_name"}
	var all: Dictionary = data.get("characters", {})
	var mine: Dictionary = all.get(account, {})
	var list: Array = mine.get(server_id, [])
	for c: Dictionary in list:
		if int(c.slot) == slot:
			return {"ok": false, "error": "slot_used"}
	var c := {"slot": slot, "char_id": "c%d%04d" % [Time.get_unix_time_from_system(), randi() % 10000], "name": name_text,
		"gender": gender, "hair_style": hair_style, "hair_color": hair_color, "last_played": int(Time.get_unix_time_from_system())}
	list.append(c)
	mine[server_id] = list
	all[account] = mine
	data["characters"] = all
	_write(characters_path, data)
	return {"ok": true, "error": "", "character": entry(c)}


func delete_character(server_id: String, char_id: String, typed_name: String) -> Dictionary:
	calls.append("delete_character")
	await _wait()
	var account := _account
	if account == "":
		return {"ok": false, "error": "no_session"}
	var data := _read(characters_path)
	var list: Array = _chars(data, account, server_id)
	for i in list.size():
		if list[i].char_id == char_id:
			if str(list[i].name) != typed_name:
				return {"ok": false, "error": "name_mismatch"}
			list.remove_at(i)
			data["characters"][account][server_id] = list
			_write(characters_path, data)
			var save := CharacterSession.save_path(char_id)
			if FileAccess.file_exists(save):
				DirAccess.remove_absolute(save)
			return {"ok": true, "error": ""}
	return {"ok": false, "error": "invalid"}


func enter_world(server_id: String, char_id: String) -> Dictionary:
	calls.append("enter_world")
	await _wait()
	var account := _account
	if account == "":
		return {"ok": false, "error": "no_session"}
	var data := _read(characters_path)
	for c: Dictionary in _chars(data, account, server_id):
		if c.char_id == char_id:
			c["last_played"] = int(Time.get_unix_time_from_system())
			_write(characters_path, data)
			var e := entry(c)
			return {"ok": true, "error": "", "character": e, "map_id": e.map}
	return {"ok": false, "error": "invalid"}
