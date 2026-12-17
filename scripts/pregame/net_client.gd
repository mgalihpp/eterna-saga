class_name NetClient
extends RefCounted
## What the pre-game screens ask of the server. Every call is async (`await net.login(...)`) and returns
## {ok: bool, error: String, ...}; error is a code that error_text() turns into the Indonesian line the UI shows.
## FakeNetClient answers from local files; the real server drops in as another subclass without touching a screen.
## The server must re-check every rule (name format, uniqueness, slot range, hair ids): the client is never trusted.

## The connection came up or went down, or the server list arrived: screens that show it refresh.
signal status_changed

const SLOTS := 5
const ACCOUNT_ID_RULE := "^[a-z0-9_]{4,16}$"
const NAME_RULE := "^[A-Za-z0-9]+( [A-Za-z0-9]+)*$"
const NAME_MIN := 4
const NAME_MAX := 16
const PASSWORD_MIN := 8
const PASSWORD_MAX := 64

const ERRORS := {
	"bad_credentials": "ID atau kata sandi salah. Periksa lalu coba lagi.",
	"banned": "Akun ini dibekukan.",
	"already_online": "Akun ini sedang dipakai.",
	"maintenance": "Server sedang dalam perawatan.",
	"timeout": "Server tidak menjawab. Coba lagi sebentar lagi.",
	"unreachable": "Server tidak terjangkau. Periksa koneksi.",
	"server_error": "Server sedang bermasalah. Coba lagi nanti.",
	"taken_account": "ID ini sudah dipakai akun lain.",
	"weak_password": "Kata sandi terlalu lemah.",
	"rate_limited": "Terlalu banyak percobaan. Tunggu sebentar.",
	"invalid_id": "ID: 4–16 karakter huruf kecil, angka, atau garis bawah.",
	"server_full": "Server %s sedang penuh.",
	"taken_name": "Nama \"%s\" sudah dipakai pemain lain.",
	"invalid_name": "Nama tidak valid.",
	"reserved_name": "Nama ini tidak boleh dipakai.",
	"slot_used": "Slot ini sudah terisi.",
	"invalid": "Data tidak valid.",
	"name_mismatch": "Nama yang diketik tidak cocok.",
	"in_guild": "Karakter ini masih di dalam guild.",
	"map_offline": "Server peta sedang tidak aktif.",
	"no_session": "Sesi habis. Masuk lagi.",
	"disconnected": "Koneksi terputus.",
	"unsupported": "Belum didukung.",
}


static func error_text(code: String, context := "") -> String:
	var t := str(ERRORS.get(code, "Terjadi kesalahan (%s)." % code))
	return t % context if t.contains("%s") else t


## Local rule for an account ID; "" = fine, else the error code.
static func id_problem(id: String) -> String:
	var re := RegEx.create_from_string(ACCOUNT_ID_RULE)
	return "" if re.search(id) != null else "invalid_id"


## Local rule for a character name; "" = fine, else a short Indonesian reason.
static func name_problem(name_text: String) -> String:
	var n := name_text
	if n.length() < NAME_MIN or n.length() > NAME_MAX:
		return "Nama harus %d–%d karakter." % [NAME_MIN, NAME_MAX]
	if RegEx.create_from_string(NAME_RULE).search(n) == null:
		return "Hanya huruf, angka, dan satu spasi di antara kata."
	return ""


## "" when the password is strong enough, else why not.
static func password_problem(pw: String) -> String:
	if pw.length() < PASSWORD_MIN:
		return "Minimal %d karakter." % PASSWORD_MIN
	if pw.length() > PASSWORD_MAX:
		return "Maksimal %d karakter." % PASSWORD_MAX
	if RegEx.create_from_string("[A-Za-z]").search(pw) == null or RegEx.create_from_string("[0-9]").search(pw) == null:
		return "Pakai huruf dan angka."
	return ""


## What the login screen shows before anyone is logged in: {online: bool, servers: int}.
func status() -> Dictionary:
	return {"online": false, "servers": 0}


func login(_id: String, _password: String) -> Dictionary:
	return {"ok": false, "error": "unsupported"}


func logout() -> void:
	pass


## Starts the connection ahead of the first request, if there is one to start.
func warm_up() -> void:
	pass


func check_account_id(_id: String) -> Dictionary:
	return {"ok": false, "error": "unsupported"}


func register(_id: String, _password: String) -> Dictionary:
	return {"ok": false, "error": "unsupported"}


func enter_server(_token: String, _server_id: String) -> Dictionary:
	return {"ok": false, "error": "unsupported"}


func check_name(_server_id: String, _name: String) -> Dictionary:
	return {"ok": false, "error": "unsupported"}


func create_character(_server_id: String, _slot: int, _name: String, _gender: String, _hair_style: String, _hair_color: String) -> Dictionary:
	return {"ok": false, "error": "unsupported"}


func delete_character(_server_id: String, _char_id: String, _typed_name: String) -> Dictionary:
	return {"ok": false, "error": "unsupported"}


func enter_world(_server_id: String, _char_id: String) -> Dictionary:
	return {"ok": false, "error": "unsupported"}
