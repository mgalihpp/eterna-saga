class_name ServiceWindow
extends UiWindow
## Base of the windows the service NPCs open (forge, enchanter, storage, gate, Lontar Uji): they hold the HUD,
## refresh themselves when the player's numbers or bag change, and share a few builders.

var hud: Hud
var player: Player
## The NPC that opened it: the window closes when the player walks away from it (NpcServices).
var npc: Npc


func _init(h: Hud, window_title: String, window_size: Vector2) -> void:
	super(window_title, window_size)
	hud = h
	player = h.player


## Called whenever the bag, the Keping or the stats change while the window is open. Override.
func refresh() -> void:
	pass


func open_for(n: Npc) -> void:
	npc = n
	open()
	refresh()
	UiKit.calm_text(self)


func button(text: String, pos: Vector2, sz: Vector2, on_press: Callable, kind := "normal") -> Button:
	var b := UiKit.button(self, text, kind, on_press)
	b.position = pos
	b.size = sz
	return b


func text(s: String, pos: Vector2, width: float, size := 12, color := "text") -> Label:
	var l := UiKit.label(self, "", size, color, pos)
	wrap_label(l, width)
	l.text = s
	return l


## Makes a label wrap at `width`. Call it on a label that has no text yet and set the text afterwards: a label made
## with a long text is one long line (and as wide) and Godot will not narrow it.
static func wrap_label(l: Label, width: float) -> void:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	l.size.x = width


func line_edit_style(l: Label) -> void:
	l.add_theme_color_override("font_color", UiDB.color("text"))


## A one-line status under the buttons: what just happened.
func say(label: Label, s: String, good := true) -> void:
	label.text = s
	label.add_theme_color_override("font_color", Color.html("#2f7a2f") if good else Color.html("#b8402a"))
