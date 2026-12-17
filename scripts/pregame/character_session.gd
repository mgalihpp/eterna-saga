class_name CharacterSession
## What the pre-game flow hands to the game: who is logged in, on which server, and which character enters the world.
## Each character plays on a save of its own (SaveGame.path points at it), so characters never share progress.
## Tests point saves_dir and last_path somewhere else, like SaveGame.path.

static var saves_dir := "user://pregame/saves/"
## Remembers the character played last, so Lanjutkan on the title screen goes straight back into the game.
static var last_path := "user://pregame/last.cfg"

static var net: NetClient
static var account_id := ""
static var token := ""
static var servers: Array = []
static var server: Dictionary = {}
## The character entering the world (a character entry of NetClient). Empty outside the pre-game flow.
static var character: Dictionary = {}


## True while the game plays on the real server (the pre-game flow ended in enter_world of an OnlineClient).
static func online() -> bool:
	return net is OnlineClient and SaveGame.online


static func save_path(char_id: String) -> String:
	return saves_dir + char_id.validate_filename() + ".json"


static func clear() -> void:
	net = null
	account_id = ""
	token = ""
	servers = []
	server = {}
	character = {}


## The character `c` goes into the world: the game saves to and loads from its own file from now on.
static func begin_world(c: Dictionary) -> void:
	character = c
	SaveGame.path = save_path(str(c.char_id))
	DirAccess.make_dir_recursive_absolute(saves_dir)
	DirAccess.make_dir_recursive_absolute(last_path.get_base_dir())
	var cfg := ConfigFile.new()
	cfg.set_value("last", "char_id", str(c.char_id))
	cfg.set_value("last", "name", str(c.get("name", "")))
	cfg.set_value("last", "summary", "%s Lv %d · %s" % [c.get("job", ""), int(c.get("base_level", 1)), c.get("map_name", "")])
	cfg.save(last_path)


## Gender, hair style and hair colour of the entering character go onto the player (a save, once there is one, says the same).
static func apply_to(player: Player) -> void:
	if character.is_empty():
		return
	player.set_look(str(character.get("gender", "m")), str(character.get("hair_style", "")), str(character.get("hair_color", CharacterLook.DEFAULT_COLOR)))


## The title screen calls this: if a character was played before and the save path is still the default,
## the game continues on that character's save. False = nothing to restore.
static func restore_last() -> bool:
	if not NetMode.offline:
		return false  # online, the save is the server's: Lanjutkan goes through the login screens
	if SaveGame.path != SaveGame.DEFAULT_PATH:
		return false
	var cfg := ConfigFile.new()
	if cfg.load(last_path) != OK:
		return false
	var id := str(cfg.get_value("last", "char_id", ""))
	if id == "" or not FileAccess.file_exists(save_path(id)):
		return false
	SaveGame.path = save_path(id)
	return true


## The character played last on this computer (online Lanjutkan): {name, summary}, or {} when there is none.
static func last_character() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(last_path) != OK or str(cfg.get_value("last", "char_id", "")) == "":
		return {}
	return {"name": str(cfg.get_value("last", "name", "")), "summary": str(cfg.get_value("last", "summary", ""))}


## The id of the character played last on this computer ("" = none), so the select screen can open on it.
static func last_char_id() -> String:
	var cfg := ConfigFile.new()
	return str(cfg.get_value("last", "char_id", "")) if cfg.load(last_path) == OK else ""
