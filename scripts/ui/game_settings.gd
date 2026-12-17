class_name GameSettings
extends RefCounted
## The player's display and graphics choices, kept in user://settings.cfg and applied to the window.
## Windowed at 1920x1080 (resizable) is the default. Under a headless run (tests) only the values that
## do not touch the OS window are applied, so a test never moves or resizes anything.

const RESOLUTIONS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const MODES := ["Windowed", "Borderless", "Fullscreen"]
const FPS_CAPS: Array[int] = [30, 60, 120, 144, 240, 0]
const SCALES: Array[float] = [0.75, 0.9, 1.0, 1.15, 1.25, 1.5]

## Shown in Pengaturan and logged at start, so a report says which build it came from.
const BUILD := "2026-12-16 jobtrace"

## Volume sliders (Pengaturan > Volume), percent per bus; the bus names are AudioManager.BUSES.
const VOLUME_KEYS := ["vol_master", "vol_bgm", "vol_sfx", "vol_ui", "vol_voice", "vol_ambience"]

const FEEL_KEYS := ["hitstop", "shake", "smooth_cam", "squash", "grading", "particles", "wind", "bloom", "occlusion", "sound"]

static var path := "user://settings.cfg"
static var resolution := Vector2i(1920, 1080)
static var mode := 0
static var vsync := true
## 0 = no limit.
static var fps_cap := 0
static var ui_scale := 1.0
## Smooth (linear) or sharp (nearest) texture filter.
static var smooth := true
static var skill_fx := true
static var shadows := true
static var show_fps := false
## Game feel (see GameFeel): each can be switched off.
static var hitstop := true
static var shake := true
static var smooth_cam := true
static var squash := true
static var grading := true
static var particles := true
static var wind := true
static var bloom := true
## Pieces standing between the camera and the player (or the monster being fought) turn see-through.
static var occlusion := true
## Camera (CameraRig): turning speed in percent, reversed turning, and a one-shot "reset now" from Pengaturan.
const CAM_SENS: Array[int] = [50, 75, 100, 150, 200]
static var cam_sens := 100
static var cam_invert := false
static var cam_reset := false
## Where the player left the camera: turn (degrees), tilt (factor) and zoom (factor), kept with the settings.
static var cam_yaw := 0.0
static var cam_pitch := 1.0
static var cam_zoom := 1.0
static var sound := true
static var vol_master := 100
static var vol_bgm := 100
static var vol_sfx := 100
static var vol_ui := 100
static var vol_voice := 100
static var vol_ambience := 100
## Window key -> where the player last dragged it (canvas coordinates).
static var panel_positions: Dictionary = {}
## Tour ids the player has seen or skipped.
static var tours_seen: Array = []


static func defaults() -> Dictionary:
	return {"resolution": Vector2i(1920, 1080), "mode": 0, "vsync": true, "fps_cap": 0, "ui_scale": 1.0, "smooth": true, "skill_fx": true, "shadows": true, "show_fps": false, "hitstop": true, "shake": true, "smooth_cam": true, "squash": true, "grading": true, "particles": true, "wind": true, "bloom": true, "occlusion": true, "cam_sens": 100, "cam_invert": false, "cam_reset": false, "sound": true, "vol_master": 100, "vol_bgm": 100, "vol_sfx": 100, "vol_ui": 100, "vol_voice": 100, "vol_ambience": 100}


static func values() -> Dictionary:
	return {"resolution": resolution, "mode": mode, "vsync": vsync, "fps_cap": fps_cap, "ui_scale": ui_scale, "smooth": smooth, "skill_fx": skill_fx, "shadows": shadows, "show_fps": show_fps, "hitstop": hitstop, "shake": shake, "smooth_cam": smooth_cam, "squash": squash, "grading": grading, "particles": particles, "wind": wind, "bloom": bloom, "occlusion": occlusion, "cam_sens": cam_sens, "cam_invert": cam_invert, "cam_reset": cam_reset, "sound": sound, "vol_master": vol_master, "vol_bgm": vol_bgm, "vol_sfx": vol_sfx, "vol_ui": vol_ui, "vol_voice": vol_voice, "vol_ambience": vol_ambience}


## Takes a dictionary of values, keeps each one only if it is a valid choice (the rest fall back to the default).
static func set_values(d: Dictionary) -> void:
	var def := defaults()
	var res: Variant = d.get("resolution", def.resolution)
	resolution = res if res is Vector2i and res in RESOLUTIONS else def.resolution
	var m: Variant = d.get("mode", 0)
	mode = int(m) if (m is int or m is float) and int(m) >= 0 and int(m) < MODES.size() else 0
	vsync = bool(d.get("vsync", true))
	var cap: Variant = d.get("fps_cap", 0)
	fps_cap = int(cap) if (cap is int or cap is float) and int(cap) in FPS_CAPS else 0
	var sc: Variant = d.get("ui_scale", 1.0)
	ui_scale = 1.0
	if sc is int or sc is float:
		for s in SCALES:
			if absf(s - float(sc)) < 0.001:
				ui_scale = s
	smooth = bool(d.get("smooth", true))
	skill_fx = bool(d.get("skill_fx", true))
	shadows = bool(d.get("shadows", true))
	show_fps = bool(d.get("show_fps", false))
	hitstop = bool(d.get("hitstop", true))
	shake = bool(d.get("shake", true))
	smooth_cam = bool(d.get("smooth_cam", true))
	squash = bool(d.get("squash", true))
	grading = bool(d.get("grading", true))
	particles = bool(d.get("particles", true))
	wind = bool(d.get("wind", true))
	bloom = bool(d.get("bloom", true))
	occlusion = bool(d.get("occlusion", true))
	var cs: Variant = d.get("cam_sens", 100)
	cam_sens = int(cs) if (cs is int or cs is float) and int(cs) in CAM_SENS else 100
	cam_invert = bool(d.get("cam_invert", false))
	cam_reset = false
	sound = bool(d.get("sound", true))
	vol_master = _percent(d.get("vol_master", 100))
	vol_bgm = _percent(d.get("vol_bgm", 100))
	vol_sfx = _percent(d.get("vol_sfx", 100))
	vol_ui = _percent(d.get("vol_ui", 100))
	vol_voice = _percent(d.get("vol_voice", 100))
	vol_ambience = _percent(d.get("vol_ambience", 100))


## One volume slider (key of VOLUME_KEYS), 0..100.
static func set_volume(key: String, percent: int) -> void:
	var v := clampi(percent, 0, 100)
	match key:
		"vol_master": vol_master = v
		"vol_bgm": vol_bgm = v
		"vol_sfx": vol_sfx = v
		"vol_ui": vol_ui = v
		"vol_voice": vol_voice = v
		"vol_ambience": vol_ambience = v


static func _percent(v: Variant) -> int:
	return clampi(int(v), 0, 100) if v is int or v is float else 100


## Back to the default choices (panel positions and seen tours are kept; see reset_panels / reset_tours).
static func reset() -> void:
	set_values(defaults())


static func reset_panels() -> void:
	panel_positions = {}


static func reset_tours() -> void:
	tours_seen = []


static func save_file() -> bool:
	var cf := ConfigFile.new()
	cf.set_value("display", "width", resolution.x)
	cf.set_value("display", "height", resolution.y)
	cf.set_value("display", "mode", mode)
	cf.set_value("display", "vsync", vsync)
	cf.set_value("display", "fps_cap", fps_cap)
	cf.set_value("display", "ui_scale", ui_scale)
	cf.set_value("graphics", "smooth", smooth)
	cf.set_value("graphics", "skill_fx", skill_fx)
	cf.set_value("graphics", "shadows", shadows)
	cf.set_value("display", "show_fps", show_fps)
	for k: String in FEEL_KEYS:
		cf.set_value("feel", k, values()[k])
	for k: String in VOLUME_KEYS:
		cf.set_value("audio", k, values()[k])
	for k: String in panel_positions:
		var v: Vector2 = panel_positions[k]
		cf.set_value("panels", k, [v.x, v.y])
	cf.set_value("camera", "sens", cam_sens)
	cf.set_value("camera", "invert", cam_invert)
	cf.set_value("camera", "yaw", cam_yaw)
	cf.set_value("camera", "pitch", cam_pitch)
	cf.set_value("camera", "zoom", cam_zoom)
	cf.set_value("tours", "seen", tours_seen)
	return cf.save(path) == OK


## Reads the config file if there is one (a damaged or missing file leaves the defaults).
static func load_file() -> bool:
	reset()
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return false
	set_values({
		"resolution": Vector2i(int(cf.get_value("display", "width", 1920)), int(cf.get_value("display", "height", 1080))),
		"mode": cf.get_value("display", "mode", 0),
		"vsync": cf.get_value("display", "vsync", true),
		"fps_cap": cf.get_value("display", "fps_cap", 0),
		"ui_scale": cf.get_value("display", "ui_scale", 1.0),
		"smooth": cf.get_value("graphics", "smooth", true),
		"skill_fx": cf.get_value("graphics", "skill_fx", true),
		"shadows": cf.get_value("graphics", "shadows", true),
		"show_fps": cf.get_value("display", "show_fps", false),
		"hitstop": cf.get_value("feel", "hitstop", true),
		"shake": cf.get_value("feel", "shake", true),
		"smooth_cam": cf.get_value("feel", "smooth_cam", true),
		"squash": cf.get_value("feel", "squash", true),
		"grading": cf.get_value("feel", "grading", true),
		"particles": cf.get_value("feel", "particles", true),
		"wind": cf.get_value("feel", "wind", true),
		"bloom": cf.get_value("feel", "bloom", true),
		"occlusion": cf.get_value("feel", "occlusion", true),
		"cam_sens": cf.get_value("camera", "sens", 100),
		"cam_invert": cf.get_value("camera", "invert", false),
		"sound": cf.get_value("feel", "sound", true),
		"vol_master": cf.get_value("audio", "vol_master", 100),
		"vol_bgm": cf.get_value("audio", "vol_bgm", 100),
		"vol_sfx": cf.get_value("audio", "vol_sfx", 100),
		"vol_ui": cf.get_value("audio", "vol_ui", 100),
		"vol_voice": cf.get_value("audio", "vol_voice", 100),
		"vol_ambience": cf.get_value("audio", "vol_ambience", 100),
	})
	panel_positions = {}
	if cf.has_section("panels"):
		for k in cf.get_section_keys("panels"):
			var a: Variant = cf.get_value("panels", k)
			if a is Array and a.size() == 2:
				panel_positions[k] = Vector2(float(a[0]), float(a[1]))
	cam_yaw = clampf(float(cf.get_value("camera", "yaw", 0.0)), -CameraRig.YAW_MAX, CameraRig.YAW_MAX)
	cam_pitch = clampf(float(cf.get_value("camera", "pitch", 1.0)), CameraRig.PITCH_MIN, CameraRig.PITCH_MAX)
	cam_zoom = clampf(float(cf.get_value("camera", "zoom", 1.0)), CameraRig.ZOOM_MIN, CameraRig.ZOOM_MAX)
	var seen: Variant = cf.get_value("tours", "seen", [])
	tours_seen = seen if seen is Array else []
	return true


static func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


## False while the game runs inside the editor's Game view: that window belongs to the editor. Moving or
## resizing it here leaves Window.position out of step with where the editor really puts it, and every
## mouse position then reads shifted (the hover tile sat above and beside the cursor).
static func moves_window() -> bool:
	return not is_headless() and not Engine.is_embedded_in_editor()


## Puts the current values to work on `window`.
static func apply(window: Window) -> void:
	Engine.max_fps = fps_cap
	AudioManager.apply_settings()
	window.content_scale_factor = ui_scale
	if window.get_tree() != null:
		window.get_tree().call_group("ui_windows", "_keep_on_screen")
	window.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if smooth else Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	if is_headless():
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	if not moves_window():
		return
	var screen := window.current_screen
	var usable := DisplayServer.screen_get_usable_rect(screen)
	window.borderless = mode == 1
	match mode:
		0:
			window.mode = Window.MODE_WINDOWED
			window.size = Vector2i(mini(resolution.x, usable.size.x), mini(resolution.y, usable.size.y))
			window.position = usable.position + (usable.size - window.size) / 2
		1:
			window.mode = Window.MODE_WINDOWED
			window.size = DisplayServer.screen_get_size(screen)
			window.position = DisplayServer.screen_get_position(screen)
		2:
			window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN


static var _started := false


## Startup (once per run, never headless): read the file and apply it. A map reload does not redo it,
## so the window is not moved back to the centre every time.
static func startup(window: Window) -> void:
	if _started or is_headless():
		return
	_started = true
	load_file()
	apply(window)


## F11: switches between windowed and fullscreen and remembers it.
static func toggle_fullscreen(window: Window) -> void:
	mode = 0 if mode == 2 else 2
	apply(window)
	save_file()
