class_name NpcServices
extends Control
## The windows of the four service NPCs, kept together: Kalaya's Lontar Uji, Ratri's storage, save point and Pigeon Gate,
## Empu Dharu's forge and rules, Mbah Kumis's enchanting. Windows are built the first time they open. They close by
## themselves when the player faints or walks away from the NPC that opened them.

const CLOSE_DIST := 4
## Where each window first opens (the player can drag it; UiWindow remembers).
const HOME := {
	"lontar": Vector2(24, 140), "storage": Vector2(24, 130), "gate": Vector2(40, 140), "save": Vector2(420, 240),
	"forge": Vector2(24, 120), "rules": Vector2(440, 120), "enchant": Vector2(24, 110),
}

var hud: Hud
var _windows: Dictionary = {}


func _init(h: Hud) -> void:
	hud = h
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## The window of a kind ("lontar", "storage", "gate", "save", "forge", "rules", "enchant"), built on first use.
func window(kind: String) -> ServiceWindow:
	if not _windows.has(kind):
		var w: ServiceWindow = {
			"lontar": LontarWindow, "storage": StorageWindow, "gate": GateWindow, "save": SavePointWindow,
			"forge": ForgeWindow, "rules": RulesWindow, "enchant": EnchantWindow,
		}[kind].new(hud)
		w.position = HOME[kind]
		add_child(w)
		_windows[kind] = w
	return _windows[kind]


## Opens a window for the NPC. Storage pays its fee first (false when the player cannot).
func open(kind: String, n: Npc) -> bool:
	var w := window(kind)
	if kind == "storage":
		return (w as StorageWindow).open_storage(n)
	if kind == "gate":
		(w as GateWindow).selected = -1
	w.open_for(n)
	return true


func all_open() -> Array[ServiceWindow]:
	var out: Array[ServiceWindow] = []
	for k: String in _windows:
		if (_windows[k] as ServiceWindow).visible:
			out.append(_windows[k])
	return out


func close_all() -> void:
	for w in all_open():
		w.close()


func _process(_delta: float) -> void:
	if hud.player == null:
		return
	for w in all_open():
		var n := w.npc
		if hud.player.dead or not is_instance_valid(n) or maxi(absi(n.cell.x - hud.player.cell.x), absi(n.cell.y - hud.player.cell.y)) > CLOSE_DIST:
			w.close()
