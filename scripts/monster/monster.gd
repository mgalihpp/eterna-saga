class_name Monster
extends Unit
## Field monster (GDD Fase 1): wanders around its spawn point. Passive ones only fight back
## after they get hit; aggressive ones also chase the player on sight (aggro_range).
## Any monster with a leash gives up once it is that far from home and walks back.
## Fades out on death; the spawner respawns a new one later.

enum Shape { BLOB, RABBIT, WORM, BOAR }

const WANDER_RADIUS := 5
const FADE_SEC := 0.6

var id := ""
var display_name := ""
var level := 1
var base_exp := 0
var job_exp := 0
var color := Color.WHITE
var shape := Shape.BLOB
var home := Vector2i.ZERO
## [[item id, chance percent], ...]
var drops: Array = []
var aggressive := false
## Tiles at which an aggressive monster notices the player.
var aggro_range := 0
## Max tiles from home while chasing. 0 = never gives up.
var leash := 0

var _think := 0.0
var _fade := 0.0
var _bob := 0.0
## Walking home after losing the chase; ignores the player until it gets there.
var _returning := false


func setup(data: Dictionary) -> void:
	id = data.id
	display_name = data.name
	level = data.level
	base_exp = data.exp
	job_exp = data.job_exp
	color = data.color
	shape = data.shape
	max_hp = data.hp
	atk_min = data.atk[0]
	atk_max = data.atk[1]
	def = data.def
	hit = data.hit
	flee = data.flee
	attack_delay_ms = data.attack_delay_ms
	ms_per_tile = data.ms_per_tile
	drops = data.drops
	aggressive = data.get("aggressive", false)
	aggro_range = data.get("aggro_range", 0)
	leash = data.get("leash", 0)
	hp = max_hp
	_think = randf_range(0.5, 3.0)
	_bob = randf() * TAU


func take_hit(attacker: Unit, amount: int, is_crit: bool, is_miss: bool, miss_text := "Miss") -> void:
	super(attacker, amount, is_crit, is_miss, miss_text)
	# Passive AI: ignore the player until hit, then retaliate.
	if not dead and target == null and attacker != null and not _returning:
		target = attacker
		_chase_cell = Vector2i(-999, -999)


func _tick(delta: float) -> void:
	_bob += delta * (8.0 if _moving else 3.0)
	if dead:
		_fade += delta
		modulate.a = 1.0 - _fade / FADE_SEC
		if _fade >= FADE_SEC:
			queue_free()
		return
	if target != null and not is_alive_target(target):
		target = null
		path.clear()
	if target != null and leash > 0 and _tiles_from_home() > leash:
		target = null
		path.clear()
		_returning = walk_to(home)
	if _returning:
		_returning = _moving or not path.is_empty()
		return
	if target != null:
		update_attack(target)
		return
	if aggressive and is_alive_target(map.player) and in_range(map.player, aggro_range):
		target = map.player
		_chase_cell = Vector2i(-999, -999)
		map.spawn_text(position + Vector2(0, -55), "!", Color(1, 0.3, 0.2), 1.4)
		return
	_think -= delta
	if _think <= 0.0 and not _moving:
		_think = randf_range(2.0, 5.0)
		var goal := home + Vector2i(randi_range(-WANDER_RADIUS, WANDER_RADIUS), randi_range(-WANDER_RADIUS, WANDER_RADIUS))
		walk_to(goal)


func _draw() -> void:
	draw_shadow(13.0)
	var body := color.lerp(Color.WHITE, _flash / 0.15)
	var hop := absf(sin(_bob)) * 4.0
	draw_set_transform(_lunge + Vector2(0, -hop))
	var dir := facing_vector()
	var eye_off := Vector2(dir.x, dir.y * 0.4) * 4.0
	# Placeholder art: every monster is a colored box, sized per type.
	var outline := body.darkened(0.5)
	match shape:
		Shape.BLOB:  # Jelloo: wide squat box.
			_box(Rect2(-13, -22, 26, 22), body, outline)
			_draw_eyes(Vector2(0, -13) + eye_off, 5.0)
		Shape.RABBIT:  # Hopkin: tall box with two ear boxes.
			_box(Rect2(-6, -38, 4, 12), body, outline)
			_box(Rect2(2, -38, 4, 12), body, outline)
			_box(Rect2(-10, -26, 20, 26), body, outline)
			_draw_eyes(Vector2(0, -17) + eye_off, 4.0)
		Shape.WORM:  # Grubby: long low box.
			_box(Rect2(-15, -14, 30, 14), body, outline)
			_draw_eyes(Vector2(dir.x * 8.0, -8), 3.5)
		Shape.BOAR:  # Snarlhog: wide box with two spike boxes and white tusks.
			_box(Rect2(-9, -26, 5, 6), outline, outline)
			_box(Rect2(4, -26, 5, 6), outline, outline)
			_box(Rect2(-16, -20, 32, 20), body, outline)
			_box(Rect2(-9, -6, 4, 7), Color.WHITE, outline)
			_box(Rect2(5, -6, 4, 7), Color.WHITE, outline)
			_draw_eyes(Vector2(0, -12) + eye_off, 5.0)
	draw_set_transform(Vector2.ZERO)
	var font := ThemeDB.fallback_font
	var label := "%s Lv%d" % [display_name, level]
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string_outline(font, Vector2(-w / 2.0, 16), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(-w / 2.0, 16), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 0.55, 0.5) if aggressive else Color.WHITE)
	if hp < max_hp and not dead:
		draw_hp_bar(-46.0, 32.0)


func _tiles_from_home() -> int:
	var d := (cell - home).abs()
	return maxi(d.x, d.y)


func _box(r: Rect2, fill: Color, line: Color) -> void:
	draw_rect(r, fill)
	draw_rect(r, line, false, 1.5)


func _draw_eyes(center: Vector2, spread: float) -> void:
	draw_circle(center + Vector2(-spread * 0.6, 0), 2.0, Color(0.1, 0.1, 0.1))
	draw_circle(center + Vector2(spread * 0.6, 0), 2.0, Color(0.1, 0.1, 0.1))
