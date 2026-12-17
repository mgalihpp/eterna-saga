class_name AudioManager
extends RefCounted
## Static class (so scripts and the headless test runner can name it); the autoload AudioHost owns its player nodes.
## Every sound of the game goes through here (res://audio/manifest.json says which file
## belongs to which event). Music crossfades per map, per zone of a map and to the boss track while a boss
## hunts the player; effects play from fixed pools (no node is made per sound) on the buses
## Master / BGM / SFX / UI / Voice / Ambience; volumes come from GameSettings (user://settings.cfg).
## Variants (hits, steps, voices) play from a shuffle bag, so every variant comes up and none repeats at once.
## `fired` counts every id that was played, in a headless run too, so tests can prove an event is wired.

const MANIFEST := "res://audio/manifest.json"
const BASE := "res://audio/"
const BUSES: Array[String] = ["Master", "BGM", "SFX", "UI", "Voice", "Ambience"]
## Bus gain at a slider of 100% (GODOT_NOTES.md; the notes call BGM "Music").
const BUS_DB := {"Master": 0.0, "BGM": -2.0, "SFX": 0.0, "UI": -2.0, "Voice": 0.0, "Ambience": -3.0}
const CATEGORY_BUS := {"ui": "UI", "combat": "SFX", "monster": "SFX", "skill": "SFX", "status": "SFX", "voice": "Voice", "ambience": "Ambience"}
## Most voices of a category that sound at once.
const POLYPHONY := {"combat": 4, "voice": 2, "monster": 6, "skill": 6, "status": 3, "ui": 4, "ambience": 1}
const WORLD_POOL := 14
const UI_POOL := 6
const FADE_SEC := 1.5
## A sound farther than this from the listener (px) is not played.
const HEAR_PX := 1500.0
const PITCH_SPREAD := 0.05
const VOLUME_SPREAD_DB := 1.0
## Same sound again sooner than this (seconds) is dropped.
const MIN_GAP := 0.04
const VOICE_GAP := 0.7
const HURT_GAP := 0.9
const IDLE_MIN := 6.0
const IDLE_MAX := 12.0
## Monsters of the game that the audio pack has no voice for borrow the closest one.
const MOB_VOICE := {"jelloo": "bulbit", "grubby": "pebbloc", "hopkin": "fluffle", "snarlhog": "pebbloc"}
## Scene -> map id of manifest "maps".
const SCENE_MAPS := {
	"res://scenes/test/grassland_test.tscn": "test_grass_field",
	"res://scenes/test/movement_test.tscn": "dungeon",
	"res://scenes/world/valcrest.tscn": "valcrest",
	"res://scenes/world/padang_embun.tscn": "padang_embun",
	"res://scenes/world/hutan_getah.tscn": "hutan_getah",
	"res://scenes/world/lereng_sabak.tscn": "lereng_sabak",
	"res://scenes/world/saluran_1.tscn": "saluran_1",
	"res://scenes/world/saluran_2.tscn": "saluran_2",
}
## The reverb bus of the sewer (Saluran Bawah): footsteps, hits, skills and monster sounds are sent here there.
const SEWER_BUS := "Sewer"
const SEWER_CATS := ["combat", "monster", "skill", "status"]
## Seconds an ambience takes to change into another one (the town's day into its night).
const AMBIENCE_FADE_SEC := 4.0
## Parts of a map with their own map id (cells are map cells): the town gate has the town's music and stone steps.
const MAP_ZONES := {
	"test_grass_field": [{"rect": Rect2i(0, 9, 8, 12), "id": "town"}],
}

static var manifest: Dictionary = {}
## Sound id -> {"file": path, "cat": category, "loop": bool}.
static var catalog: Dictionary = {}
static var music: Dictionary = {}
## Sound id -> times played since the start (or the last reset_log).
static var fired: Dictionary = {}
static var streams: Dictionary = {}
static var map_id := ""
static var zone_id := ""
static var current_music := ""
static var player: Player
static var map: Node
static var listener := Vector2.ZERO

static var _ui_pool: Array[AudioStreamPlayer] = []
static var _world_pool: Array[AudioStreamPlayer2D] = []
static var _music: Array[AudioStreamPlayer] = []
static var _active := 0
static var host: Node
static var _ambience: Array[AudioStreamPlayer] = []
static var _amb_active := 0
static var _amb_tweens: Array[Tween] = [null, null]
## The song a music zone of a world map asks for ("" outside such zones).
static var world_bgm := ""
static var _cast_loop: AudioStreamPlayer
static var _tweens: Array[Tween] = [null, null]
static var _bags: Dictionary = {}
static var _last: Dictionary = {}
static var _voice_last: Dictionary = {}
static var _bosses: Array = []
static var _clock := 0.0
static var _check := 0.0
static var _ambience_id := ""
static var _skill_ctx := ""


## Called by the AudioHost autoload: builds the pools under it and starts loading the files.
static func setup(h: Node) -> void:
	host = h
	ensure_buses()
	_ui_pool.clear()
	_world_pool.clear()
	_music.clear()
	for i in UI_POOL:
		var p := AudioStreamPlayer.new()
		p.bus = "UI"
		p.max_polyphony = 1
		host.add_child(p)
		_ui_pool.append(p)
	for i in WORLD_POOL:
		var p2 := AudioStreamPlayer2D.new()
		p2.bus = "SFX"
		p2.max_distance = HEAR_PX
		p2.attenuation = 1.6
		host.add_child(p2)
		_world_pool.append(p2)
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = "BGM"
		m.volume_db = -80.0
		host.add_child(m)
		_music.append(m)
	for i in 2:
		var a := AudioStreamPlayer.new()
		a.bus = "Ambience"
		a.volume_db = -80.0
		host.add_child(a)
		_ambience.append(a)
	_cast_loop = AudioStreamPlayer.new()
	_cast_loop.bus = "SFX"
	host.add_child(_cast_loop)
	apply_settings()
	for id: String in catalog:
		ResourceLoader.load_threaded_request(catalog[id].file)
	for id: String in music:
		ResourceLoader.load_threaded_request(music[id].file)
	host.get_tree().node_added.connect(_on_node_added)


static func _static_init() -> void:
	_load_manifest()


static func _load_manifest() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	manifest = parsed if parsed is Dictionary else {}
	for cat: String in manifest.get("sfx", {}):
		for id: String in manifest.sfx[cat]:
			var e: Dictionary = manifest.sfx[cat][id]
			catalog[id] = {"file": BASE + str(e.file), "cat": cat, "loop": bool(e.get("loop", false))}
	for id: String in manifest.get("bgm", {}):
		var b: Dictionary = manifest.bgm[id]
		music[id] = {"file": BASE + str(b.file), "loop": bool(b.get("loop", true))}


## Makes the six buses if the project's layout lacks one (default_bus_layout.tres normally has them).
static func ensure_buses() -> void:
	for b in BUSES:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	if AudioServer.get_bus_index(SEWER_BUS) == -1:
		AudioServer.add_bus()
		var s := AudioServer.bus_count - 1
		AudioServer.set_bus_name(s, SEWER_BUS)
		AudioServer.set_bus_send(s, "SFX")
		var r := AudioEffectReverb.new()
		r.room_size = 0.75
		r.damping = 0.6
		r.wet = 0.28
		r.dry = 1.0
		r.predelay_msec = 60.0
		r.predelay_feedback = 0.35
		r.spread = 0.8
		r.hipass = 0.1
		AudioServer.add_bus_effect(s, r)


## Slider volumes (GameSettings, 0..100) and the "sound" switch go to the buses.
static func apply_settings() -> void:
	var vols := {"Master": GameSettings.vol_master, "BGM": GameSettings.vol_bgm, "SFX": GameSettings.vol_sfx, "UI": GameSettings.vol_ui, "Voice": GameSettings.vol_voice, "Ambience": GameSettings.vol_ambience}
	for b: String in vols:
		var i := AudioServer.get_bus_index(b)
		if i == -1:
			continue
		var lin := clampf(float(vols[b]) / 100.0, 0.0, 1.0)
		AudioServer.set_bus_volume_db(i, float(BUS_DB[b]) + (linear_to_db(lin) if lin > 0.0 else -80.0))
		AudioServer.set_bus_mute(i, lin <= 0.0 or (b == "Master" and not GameSettings.sound))
		if b == "SFX" and AudioServer.get_bus_index(SEWER_BUS) != -1:
			# The Sewer bus sends into SFX, so only the reverb itself is its own.
			AudioServer.set_bus_volume_db(AudioServer.get_bus_index(SEWER_BUS), 0.0)


## The dB a bus is set to at a slider percent (what apply_settings does), for tests and the settings window.
static func bus_db_for(bus: String, percent: int) -> float:
	var lin := clampf(float(percent) / 100.0, 0.0, 1.0)
	return float(BUS_DB[bus]) + (linear_to_db(lin) if lin > 0.0 else -80.0)


# --- loading ----------------------------------------------------------------------

## The stream of a sound or music id (loaded once), or null.
static func stream_of(id: String) -> AudioStream:
	if streams.has(id):
		return streams[id]
	var path := ""
	if catalog.has(id):
		path = catalog[id].file
	elif music.has(id):
		path = music[id].file
	if path == "":
		return null
	var s := load(path) as AudioStream
	if s == null:
		return null
	if s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD if bool(catalog[id].loop) else AudioStreamWAV.LOOP_DISABLED
		if bool(catalog[id].loop):
			w.loop_begin = 0
			w.loop_end = _samples(w)
	elif s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = bool(music[id].loop)
	streams[id] = s
	return s


static func _samples(w: AudioStreamWAV) -> int:
	var bytes := 1 if w.format == AudioStreamWAV.FORMAT_8_BITS else 2
	return w.data.size() / (bytes * (2 if w.stereo else 1))


## A looped sound at a fixed place of a world map (a WorldLoops voice just started): counted like any played id.
static func note_loop(id: String) -> void:
	_count(id)


## The stream of a looping effect (WorldLoops plays it on its own 2D player), or null.
static func loop_stream(id: String) -> AudioStream:
	return stream_of(id) if catalog.has(id) and bool(catalog[id].loop) else null


## True while the map is the sewer: its sounds get the Sewer reverb.
static func in_sewer() -> bool:
	return map != null and str(map.get("reverb")) == "sewer"


## Loads every file of the manifest; returns the ids that failed.
static func preload_all() -> Array[String]:
	var bad: Array[String] = []
	for id: String in catalog:
		if stream_of(id) == null:
			bad.append(id)
	for id: String in music:
		if stream_of(id) == null:
			bad.append(id)
	return bad


static func all_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in music:
		out.append(id)
	for id: String in catalog:
		out.append(id)
	return out


static func reset_log() -> void:
	fired.clear()


static func was_fired(id: String) -> bool:
	return fired.get(id, 0) > 0


static func _count(id: String) -> void:
	fired[id] = int(fired.get(id, 0)) + 1


# --- playing ------------------------------------------------------------------------

## A sound that has no place in the world (UI, music stings): on the UI pool.
static func play_ui(id: String) -> void:
	if not catalog.has(id) or _too_soon(id):
		return
	var s := stream_of(id)
	if s == null:
		return
	_count(id)
	if host == null:
		return
	for p in _ui_pool:
		if not p.playing:
			_start(p, s, CATEGORY_BUS.get(catalog[id].cat, "UI"), id)
			return


## A sound at a place in the world (px); `at` of null plays it at the listener.
static func play_at(id: String, at: Variant = null, bus := "") -> void:
	if not catalog.has(id) or _too_soon(id):
		return
	var pos: Vector2 = listener if at == null else at
	if pos.distance_to(listener) > HEAR_PX:
		return
	var cat: String = catalog[id].cat
	var s := stream_of(id)
	if s == null:
		return
	_count(id)
	if host == null:
		return
	var live := 0
	for p in _world_pool:
		if p.playing and p.get_meta("cat", "") == cat:
			live += 1
	if live >= int(POLYPHONY.get(cat, 4)):
		return
	for p in _world_pool:
		if not p.playing:
			p.global_position = pos
			p.set_meta("cat", cat)
			var to := bus if bus != "" else str(CATEGORY_BUS.get(cat, "SFX"))
			if bus == "" and cat in SEWER_CATS and in_sewer():
				to = SEWER_BUS
			_start(p, s, to, id)
			return


## UI sounds go to play_ui, everything else to play_at.
static func play(id: String, at: Variant = null) -> void:
	if not catalog.has(id):
		return
	if catalog[id].cat == "ui":
		play_ui(id)
	else:
		play_at(id, at)


## One of several variants, from the shuffle bag of that list.
static func play_variant(ids: Array, at: Variant = null) -> void:
	if ids.is_empty():
		return
	var key := "|".join(PackedStringArray(ids))
	var bag: Array = _bags.get(key, [])
	if bag.is_empty():
		bag = ids.duplicate()
		bag.shuffle()
		if _bags.has(key) and bag.size() > 1 and bag[bag.size() - 1] == _bags[key + "#last"]:
			bag.reverse()
		_bags[key] = bag
	var id: String = bag.pop_back()
	_bags[key + "#last"] = id
	play(id, at)


static func _start(p: Node, s: AudioStream, bus: String, id: String) -> void:
	p.stream = s
	p.bus = bus
	p.pitch_scale = 1.0 + randf_range(-PITCH_SPREAD, PITCH_SPREAD)
	p.volume_db = randf_range(-VOLUME_SPREAD_DB, VOLUME_SPREAD_DB)
	_last[id] = _clock
	p.play()


static func _too_soon(id: String) -> bool:
	return _clock - float(_last.get(id, -10.0)) < MIN_GAP


# --- music and ambience -------------------------------------------------------------

## Crossfades to the music id (FADE_SEC); the same id again changes nothing.
static func play_music(id: String) -> void:
	if id == current_music:
		return
	current_music = id
	if id != "" and music.has(id):
		_count(id)
	if host == null:
		return
	if id == "" or not music.has(id):
		_fade_out(_music[_active], _active)
		return
	var s := stream_of(id)
	if s == null:
		return
	var old := _music[_active]
	_active = 1 - _active
	var nxt := _music[_active]
	nxt.stream = s
	nxt.volume_db = -80.0
	nxt.play()
	_fade_to(nxt, _active, 0.0)
	_fade_out(old, 1 - _active)


static func _fade_to(p: AudioStreamPlayer, slot: int, db: float) -> void:
	if _tweens[slot] != null and _tweens[slot].is_valid():
		_tweens[slot].kill()
	var t := host.create_tween()
	t.tween_property(p, "volume_db", db, FADE_SEC)
	_tweens[slot] = t


static func _fade_out(p: AudioStreamPlayer, slot: int) -> void:
	if _tweens[slot] != null and _tweens[slot].is_valid():
		_tweens[slot].kill()
	var t := host.create_tween()
	t.tween_property(p, "volume_db", -80.0, FADE_SEC)
	t.tween_callback(p.stop)
	_tweens[slot] = t


static func play_ambience(id: String) -> void:
	if id == _ambience_id:
		return
	var swap := _ambience_id != "" and id != ""
	_ambience_id = id
	if id != "" and catalog.has(id):
		_count(id)
	if host == null:
		return
	var old := _ambience[_amb_active]
	var sec := AMBIENCE_FADE_SEC if swap else FADE_SEC
	if id == "" or not catalog.has(id):
		_amb_fade(old, _amb_active, -80.0, sec, true)
		return
	var s := stream_of(id)
	if s == null:
		return
	_amb_fade(old, _amb_active, -80.0, sec, true)
	_amb_active = 1 - _amb_active
	var nxt := _ambience[_amb_active]
	nxt.stream = s
	nxt.volume_db = -80.0
	nxt.play()
	_amb_fade(nxt, _amb_active, 0.0, sec, false)


static func _amb_fade(p: AudioStreamPlayer, slot: int, db: float, sec: float, stop_after: bool) -> void:
	if _amb_tweens[slot] != null and _amb_tweens[slot].is_valid():
		_amb_tweens[slot].kill()
	var t := host.create_tween()
	t.tween_property(p, "volume_db", db, sec)
	if stop_after:
		t.tween_callback(p.stop)
	_amb_tweens[slot] = t


## What the music should be right now: the boss track while a boss hunts the player, else the zone's or the map's.
static func wanted_music() -> String:
	if not _live_bosses().is_empty():
		return "bgm_boss"
	if world_bgm != "":
		return world_bgm
	return str(manifest.get("maps", {}).get(zone_id if zone_id != "" else map_id, {}).get("bgm", ""))


static func _refresh_music() -> void:
	play_music(wanted_music())


static func title_screen() -> void:
	map_id = "title"
	zone_id = ""
	world_bgm = ""
	_bosses.clear()
	play_ambience("")
	_refresh_music()


## A map scene was entered: its music, ambience and zones start.
static func enter_map(m: Node, p: Player) -> void:
	map = m
	player = p
	map_id = str(SCENE_MAPS.get(m.scene_file_path, "test_grass_field"))
	zone_id = ""
	world_bgm = ""
	_bosses.clear()
	if p != null:
		listener = p.position
		if not p.step_finished.is_connected(on_player_step):
			p.step_finished.connect(on_player_step)
		_update_zone(p.cell)
	play_ambience(str(manifest.get("maps", {}).get(map_id, {}).get("ambience", "")))
	_refresh_music()


static func _update_zone(c: Vector2i) -> void:
	if map != null and map.has_method("music_at"):
		var b: String = map.music_at(c)
		if b != world_bgm:
			world_bgm = b
			_refresh_music()
		return
	var z := ""
	for part: Dictionary in MAP_ZONES.get(map_id, []):
		if (part.rect as Rect2i).has_point(c):
			z = str(part.id)
	if z != zone_id:
		zone_id = z
		_refresh_music()


## The surface of the cell the player stands on: "grass" or "stone" (the manifest's map footsteps).
static func surface() -> String:
	var info: Dictionary = manifest.get("maps", {}).get(map_id, {})
	if str(info.get("footsteps", "")) == "per_surface" and map != null and player != null and map.has_method("surface_at_cell"):
		return map.surface_at_cell(player.cell)
	return str(manifest.get("maps", {}).get(zone_id if zone_id != "" else map_id, {}).get("footsteps", "grass"))


static func on_player_step(c: Vector2i) -> void:
	_update_zone(c)
	footstep()


static func footstep() -> void:
	var sfc := surface()
	var ids: Array = []
	for i in range(1, 5):
		ids.append("footstep_%s_%d" % [sfc, i])
	play_variant(ids, player.position if player != null else null)


## A monster starts hunting the player. A boss (monsters.json "boss") brings the boss track in.
static func boss_aggro(m: Monster) -> void:
	if m == null or not m.boss or _bosses.has(m):
		return
	_bosses.append(m)
	_refresh_music()


static func _live_bosses() -> Array:
	_bosses = _bosses.filter(func(b: Variant) -> bool: return is_instance_valid(b) and not (b as Monster).dead and (b as Monster).target != null)
	return _bosses


static func tick(delta: float) -> void:
	_clock += delta
	if player != null and is_instance_valid(player):
		listener = player.position
	_check += delta
	if _check >= 0.4:
		_check = 0.0
		if current_music != "" or not _bosses.is_empty():
			_refresh_music()


# --- events -------------------------------------------------------------------------

static func ui(id: String) -> void:
	play_ui(id)


static func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.is_in_group("silent_button"):
		(n as BaseButton).pressed.connect(_on_button)


static func _on_button() -> void:
	play_ui("ui_click")


## The weapon swing, at the start of a blow.
static func swing(u: Unit) -> void:
	if u is Player:
		var w: String = (u as Player).weapon_type
		var id: String = str(manifest.get("weapon_swing", {}).get(w, "swing_light"))
		play_at(id, u.position)


## A blow connected (or missed). `skill` is the skill id when the blow belongs to a skill, else "".
static func on_hit(attacker: Unit, defender: Unit, amount: int, crit: bool, miss: bool, over_time: bool) -> void:
	var at := defender.position
	var involves_player := attacker is Player or defender is Player
	if miss:
		if involves_player:
			play_at("hit_miss", at)
		return
	if over_time or amount <= 0:
		return
	var alive := defender.hp > 0
	if attacker is Player:
		var skill := current_skill()
		var weapon_hit := skill == ""
		if skill != "":
			if skill_sound(skill, "impact") != "":
				if not is_zone_sound(skill):
					skill_event(skill, "impact", at)
			elif str(SkillDB.get_skill(skill).get("element")) == "neutral":
				play_at("sk_impact_neutral", at)  # A pure-neutral blow with no sound of its own.
			else:
				weapon_hit = true  # A weapon skill sounds like the weapon.
		if weapon_hit:
			var w: String = (attacker as Player).weapon_type
			play_variant(manifest.get("weapon_hits", {}).get(w, ["hit_punch_1", "hit_punch_2"]), at)
		if crit:
			play_at("hit_critical", at)
			voice(attacker as Player, "attack")
	elif attacker is Monster and defender is Player:
		play_variant(["hit_punch_1", "hit_punch_2"], at)
	if defender is Monster and alive:
		monster_sound(defender as Monster, "hit")
	elif defender is Player and alive:
		voice(defender as Player, "hurt")


static func on_death(u: Unit) -> void:
	play_at("body_fall_grass", u.position)
	if u is Monster:
		monster_sound(u as Monster, "die")
	elif u is Player:
		voice(u as Player, "death")
	cast_stop()


static func on_block(defender: Unit) -> void:
	play_at("hit_block", defender.position)


static func monster_sound(m: Monster, kind: String) -> void:
	var mob := MOB_VOICE.get(m.id, m.id) as String
	var e: Dictionary = manifest.get("monsters", {}).get(mob, {})
	if e.has(kind):
		play_at(str(e[kind]), m.position)


## Mossback's own skills: phase "warn" (the telegraph starts) or "release" (the blow lands).
static func monster_skill(m: Monster, skill: String, phase: String) -> void:
	var e: Dictionary = manifest.get("monsters", {}).get(m.id, {}).get("skills", {}).get(skill, {})
	if e.has(phase):
		play_at(str(e[phase]), m.position)


## Voice of the player's character by gender: attack, hurt, death, cast or levelup.
static func voice(p: Player, kind: String) -> void:
	var v: Dictionary = manifest.get("voices", {}).get(p.gender, {})
	if not v.has(kind):
		return
	var gap := HURT_GAP if kind == "hurt" else VOICE_GAP
	var key := "%s/%s" % [p.gender, kind]
	if kind != "death" and kind != "levelup" and _clock - float(_voice_last.get(key, -10.0)) < gap:
		return
	_voice_last[key] = _clock
	if v[kind] is Array:
		play_variant(v[kind], p.position)
	else:
		play_at(str(v[kind]), p.position)


# --- skills -------------------------------------------------------------------------

## The sound id of a skill's phase ("cast", "release", "impact", "status", "off"), or "".
static func skill_sound(skill_id: String, phase: String) -> String:
	return str(manifest.get("skills", {}).get(skill_id, {}).get(phase, ""))


## A skill whose "impact" is a ground-zone sound (sk_zone_*): it plays when the zone opens.
static func is_zone_sound(skill_id: String) -> bool:
	return skill_sound(skill_id, "release") == "" and skill_sound(skill_id, "impact").begins_with("sk_zone_")


static func skill_event(skill_id: String, phase: String, at: Variant = null) -> void:
	var id := skill_sound(skill_id, phase)
	if id != "":
		play_at(id, at if at != null else (player.position if player != null else null))


## While a skill's blows are being dealt, take_hit plays that skill's impact instead of a weapon hit.
## Returns the skill that was current, to hand back to end_skill.
static func begin_skill(skill_id: String) -> String:
	var prev := _skill_ctx
	_skill_ctx = skill_id
	return prev


static func end_skill(prev := "") -> void:
	_skill_ctx = prev


static func current_skill() -> String:
	return _skill_ctx


## A skill starts casting: the cast sound and loop and the voice.
static func cast_start(skill_id: String, cast_ms: float) -> void:
	skill_event(skill_id, "cast")
	if cast_ms > 0.0:
		var s := stream_of("sk_cast_loop")
		if s != null and player != null:
			_count("sk_cast_loop")
			if host != null:
				_cast_loop.stream = s
				_cast_loop.play()
		if player != null:
			voice(player, "cast")


static func cast_stop() -> void:
	if _cast_loop != null and _cast_loop.playing:
		_cast_loop.stop()


## A skill went off: the release sound, or the "off" sound when a toggle was switched off.
static func skill_release(skill_id: String, turning_off: bool, damaging: bool) -> void:
	cast_stop()
	if turning_off:
		skill_event(skill_id, "off")
		return
	if is_zone_sound(skill_id):
		skill_event(skill_id, "impact")  # A ground zone sounds once, when it opens, not at every tick.
	else:
		skill_event(skill_id, "release")
	if damaging and player != null:
		voice(player, "attack")


## A status landed on a unit.
static func status_applied(u: Unit, status: String) -> void:
	var id := "st_" + status
	if catalog.has(id):
		play_at(id, u.position)
