class_name LoadingScreen
extends PregameScreen
## "Memasuki dunia sebagai <nama>": the bar fills in three steps (connect 0–20 %, load the map 20–80 %, spawn 80–100 %),
## visible for at least 600 ms. A lost connection offers Ke Layar Judul / Sambung Lagi.

const MIN_VISIBLE_SEC := 0.6
const TIPS := [
	"Tips: tahan klik kiri untuk terus berjalan mengikuti kursor.",
	"Tips: tekan A untuk melihat status dan E untuk membuka tas.",
	"Tips: Ctrl+A menyalakan Auto Serang di dekat monster.",
]

var character: Dictionary = {}
var progress := 0.0
var status_label: Label
var percent_label: Label
var title_label: Label
var spinner: TextureRect
var fill_clip: Control
var stripes: TextureRect
var tip_label: Label
var map_path := ""
var done := false
var _elapsed := 0.0
var _target := 0.0
var _loading := false


func _init() -> void:
	super()
	name = "Loading"
	veil_alpha = 0.5
	logo_rect = PregameKit.rect("loading", "logo")


func open(args := {}) -> void:
	character = args.get("character", {})
	var g := "loading"
	var card := PregameKit.card(PregameKit.rect(g, "card"), true)
	card.name = "Card"
	add_child(card)
	title_label = PregameKit.label("Memasuki dunia sebagai %s" % character.get("name", ""), 30, PregameKit.INK, 0)
	PregameKit.place(title_label, PregameKit.rect(g, "title"))
	add_child(title_label)
	var tr := PregameKit.rect(g, "title")
	spinner = PregameKit.image("frames/spinner.png", Rect2(tr.end.x - 40.0, tr.position.y - 4.0, 40, 40))
	spinner.pivot_offset = Vector2(20, 20)
	add_child(spinner)
	var bar := PregameKit.rect(g, "bar")
	var track := Panel.new()
	track.name = "Track"
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_theme_stylebox_override("panel", PregameKit.box("frames/progress_track.png", 15))
	PregameKit.place(track, bar)
	add_child(track)
	fill_clip = Control.new()
	fill_clip.name = "Fill"
	fill_clip.clip_contents = true
	fill_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill_clip.position = Vector2(3, 3)
	fill_clip.size = Vector2(0, bar.size.y - 6.0)
	track.add_child(fill_clip)
	var fill := Panel.new()
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.add_theme_stylebox_override("panel", PregameKit.box("frames/progress_fill.png", 12))
	fill.size = Vector2(bar.size.x - 6.0, bar.size.y - 6.0)
	fill_clip.add_child(fill)
	stripes = TextureRect.new()
	stripes.texture = PregameKit.tex("frames/progress_stripes.png")
	stripes.stretch_mode = TextureRect.STRETCH_TILE
	stripes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stripes.size = Vector2(bar.size.x + 22.0, bar.size.y - 6.0)
	fill_clip.add_child(stripes)
	status_label = PregameKit.label("", 15, PregameKit.MUTED, 600)
	PregameKit.place(status_label, PregameKit.rect(g, "status"))
	add_child(status_label)
	percent_label = PregameKit.label("0%", 15, PregameKit.MUTED, 700)
	percent_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	PregameKit.place(percent_label, PregameKit.rect(g, "status"))
	add_child(percent_label)
	tip_label = PregameKit.outlined(PregameKit.label(TIPS[randi() % TIPS.size()], 17, PregameKit.CREAM, 600), 4)
	tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PregameKit.place(tip_label, PregameKit.rect(g, "tip"))
	add_child(tip_label)
	_set_progress(0.0, "Menyambung ke server peta…")
	run()


func _set_progress(p: float, text: String) -> void:
	progress = clampf(p, 0.0, 1.0)
	status_label.text = text
	percent_label.text = "%d%%" % int(round(progress * 100.0))
	fill_clip.size.x = (PregameKit.rect("loading", "bar").size.x - 6.0) * progress


func _process(delta: float) -> void:
	_elapsed += delta
	spinner.rotation_degrees = float(int(Time.get_ticks_msec() / 80.0) % 10) * 36.0
	stripes.position.x = -fposmod(Time.get_ticks_msec() / 1000.0 * 40.0, 22.0)
	if _loading and map_path != "" and not done:
		var prog: Array = []
		var st := ResourceLoader.load_threaded_get_status(map_path, prog)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_set_progress(0.2 + 0.6 * float(prog[0]), "Memuat peta %s…" % character.get("map_name", ""))


## The three steps; the world starts when all are done and 600 ms have passed.
func run() -> void:
	var res: Dictionary = await net.enter_world(str(CharacterSession.server.id), str(character.char_id))
	if not is_inside_tree():
		return
	if not res.ok:
		host.connection_lost(host.go.bind("loading", {"character": character}))
		return
	character = res.character
	map_path = str(res.get("map_id", TitleScreen.GAME_SCENE))
	_set_progress(0.2, "Memuat peta %s…" % character.get("map_name", ""))
	_loading = true
	if not host.navigate.is_valid():
		ResourceLoader.load_threaded_request(map_path)
		while ResourceLoader.load_threaded_get_status(map_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
			if not is_inside_tree():
				return
	_loading = false
	_set_progress(0.8, "Memunculkan karakter…")
	await get_tree().process_frame
	CharacterSession.begin_world(character)
	_set_progress(1.0, "Siap.")
	var wait := MIN_VISIBLE_SEC - _elapsed
	if wait > 0.0 and not host.navigate.is_valid():
		await get_tree().create_timer(wait).timeout
		if not is_inside_tree():
			return
	done = true
	host.start_world(map_path)


func esc() -> void:
	pass
