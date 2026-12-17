class_name NetMode
extends RefCounted
## Online is the game: the pre-game screens talk to the server and the save lives there. `--offline` on the command
## line (or a test setting `offline`) keeps the old local mode: FakeNetClient and the save files of user://.

static var offline := _from_command_line()


static func _from_command_line() -> bool:
	return "--offline" in OS.get_cmdline_user_args() or "--offline" in OS.get_cmdline_args()


## The NetClient a fresh Pregame uses.
static func make_client() -> NetClient:
	return FakeNetClient.new() if offline else OnlineClient.new()
