class_name GameFeel
extends Node
## The polish that fits the RO-like 2.5D look, each part switchable in Pengaturan (GameSettings):
## smooth camera, hit stop, screen shake on crits, day-night and per-map colour grading, drifting leaves and
## dust, a light haze, footsteps by surface, wind and a music loop that turns tense in a fight.

const SHAKE_PX := 5.0
const SHAKE_SEC := 0.25
const STOP_SCALE := 0.06
const STOP_SEC := 0.05
## Seconds for a whole day-night cycle.
const DAY_SEC := 1200.0
const COMBAT_HOLD := 4.0

var map: MovementMap
var player: Player
var camera: Camera2D
var modulate_node := CanvasModulate.new()
var leaves: CPUParticles2D
var dust: CPUParticles2D
var haze: ColorRect
var clock := 0.25
var _shake := 0.0
var _stopped := false
var _foot := AudioStreamPlayer.new()
var _wind := AudioStreamPlayer.new()
var _calm := AudioStreamPlayer.new()
var _fight := AudioStreamPlayer.new()
var _combat_until := 0.0
var _audio_ready := false
var _time := 0.0
## Per-map colour grade multiplied over the day-night tint.
var grade := Color(1.0, 1.0, 1.0)


func setup(m: MovementMap) -> void:
	map = m
	player = m.player
	camera = player.get_node_or_null("Camera2D")
	grade = m.color_grade() if m.has_method("color_grade") else Color.WHITE
	map.add_child(modulate_node)
	_build_particles()
	player.step_finished.connect(_on_step)
	apply_settings()


func _build_particles() -> void:
	var host: Node = camera if camera != null else map
	leaves = CPUParticles2D.new()
	leaves.amount = 18
	leaves.lifetime = 9.0
	leaves.preprocess = 9.0
	leaves.local_coords = false
	leaves.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	leaves.emission_rect_extents = Vector2(760, 440)
	leaves.direction = Vector2(1, 0.45)
	leaves.spread = 25.0
	leaves.gravity = Vector2(6, 10)
	leaves.initial_velocity_min = 14.0
	leaves.initial_velocity_max = 34.0
	leaves.angular_velocity_min = -90.0
	leaves.angular_velocity_max = 90.0
	leaves.scale_amount_min = 2.0
	leaves.scale_amount_max = 4.0
	leaves.color = Color(0.55, 0.78, 0.32, 0.85)
	leaves.z_index = 90
	host.add_child(leaves)
	dust = CPUParticles2D.new()
	dust.amount = 28
	dust.lifetime = 7.0
	dust.preprocess = 7.0
	dust.local_coords = false
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(760, 440)
	dust.direction = Vector2(1, -0.2)
	dust.spread = 60.0
	dust.gravity = Vector2.ZERO
	dust.initial_velocity_min = 4.0
	dust.initial_velocity_max = 12.0
	dust.scale_amount_min = 1.0
	dust.scale_amount_max = 2.2
	dust.color = Color(1.0, 0.97, 0.85, 0.3)
	dust.z_index = 90
	host.add_child(dust)


## Reads GameSettings: switches each part on or off.
func apply_settings() -> void:
	if camera != null:
		camera.position_smoothing_enabled = GameSettings.smooth_cam
		camera.position_smoothing_speed = 9.0
		if not GameSettings.shake:
			camera.offset = Vector2.ZERO
	leaves.emitting = GameSettings.particles
	dust.emitting = GameSettings.particles
	leaves.visible = GameSettings.particles
	dust.visible = GameSettings.particles
	modulate_node.visible = GameSettings.grading
	if not GameSettings.grading:
		modulate_node.color = Color.WHITE
	for p in map.get_tree().get_nodes_in_group("wind_props"):
		(p as CanvasItem).material = WindShader.material_for(p) if GameSettings.wind else null
	_set_audio(GameSettings.sound)


## The day-night tint for a cycle position 0..1 (0 = dawn, 0.25 = noon, 0.5 = dusk, 0.75 = night).
static func tint_at(t: float) -> Color:
	var keys := [
		[0.0, Color(1.0, 0.86, 0.74)],
		[0.12, Color(1.0, 0.98, 0.94)],
		[0.38, Color(1.0, 0.99, 0.95)],
		[0.5, Color(1.0, 0.74, 0.58)],
		[0.62, Color(0.55, 0.6, 0.82)],
		[0.86, Color(0.5, 0.56, 0.8)],
		[1.0, Color(1.0, 0.86, 0.74)],
	]
	t = fposmod(t, 1.0)
	for i in range(keys.size() - 1):
		if t <= keys[i + 1][0]:
			var a: float = keys[i][0]
			var b: float = keys[i + 1][0]
			return (keys[i][1] as Color).lerp(keys[i + 1][1], (t - a) / (b - a))
	return Color.WHITE


func _process(delta: float) -> void:
	_time += delta
	clock = fposmod(clock + delta / DAY_SEC, 1.0)
	if GameSettings.grading:
		modulate_node.color = tint_at(clock) * grade
	if camera != null and GameSettings.shake and _shake > 0.0:
		_shake = maxf(_shake - delta, 0.0)
		camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * SHAKE_PX * (_shake / SHAKE_SEC)
	elif camera != null and camera.offset != Vector2.ZERO:
		camera.offset = Vector2.ZERO
	if _audio_ready:
		var fighting := Time.get_ticks_msec() / 1000.0 < _combat_until
		_fight.volume_db = move_toward(_fight.volume_db, -8.0 if fighting else -60.0, 60.0 * delta)
		_calm.volume_db = move_toward(_calm.volume_db, -60.0 if fighting else -12.0, 60.0 * delta)


## A hit landed: attacker/defender, crit or not. Hit stop and shake only for the player's side.
func on_hit(attacker: Unit, defender: Unit, crit: bool, killed: bool) -> void:
	if attacker == player or defender == player:
		_combat_until = Time.get_ticks_msec() / 1000.0 + COMBAT_HOLD
	if crit and GameSettings.shake and attacker == player:
		_shake = SHAKE_SEC
	if (crit or killed) and GameSettings.hitstop and attacker == player and not _stopped and not GameSettings.is_headless():
		_hit_stop()


func _hit_stop() -> void:
	_stopped = true
	Engine.time_scale = STOP_SCALE
	await get_tree().create_timer(STOP_SEC, true, false, true).timeout
	Engine.time_scale = 1.0
	_stopped = false


func _on_step(c: Vector2i) -> void:
	if not _audio_ready or not GameSettings.sound:
		return
	var surface := "grass"
	if "ground" in map:
		surface = str(map.ground.get(c, "grass"))
	_foot.stream = Synth.footstep(surface)
	_foot.pitch_scale = randf_range(0.92, 1.08)
	_foot.play()


func _set_audio(on: bool) -> void:
	if on and not _audio_ready and not GameSettings.is_headless():
		for p: AudioStreamPlayer in [_foot, _wind, _calm, _fight]:
			p.bus = "Master"
			add_child(p)
		_foot.volume_db = -14.0
		_wind.stream = Synth.wind()
		_wind.volume_db = -22.0
		_calm.stream = Synth.music(false)
		_calm.volume_db = -12.0
		_fight.stream = Synth.music(true)
		_fight.volume_db = -60.0
		_audio_ready = true
		for p: AudioStreamPlayer in [_wind, _calm, _fight]:
			p.play()
	if _audio_ready:
		for p: AudioStreamPlayer in [_wind, _calm, _fight]:
			p.stream_paused = not on
