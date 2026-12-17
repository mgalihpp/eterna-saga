class_name Monster
extends Unit
## Field monster (GDD Fase 1): wanders around its spawn point. Passive ones only fight back
## after they get hit; aggressive ones also chase the player on sight (aggro_range).
## Any monster with a leash gives up once it is that far from home and walks back.
## Fades out on death; the spawner respawns a new one later.
## Monsters with a "sprite" play the sheets from MonsterSprites (idle, walk, atk, hit, die):
## their blow lands on the atk hit_frame, not when the swing starts. The rest are drawn
## as placeholder boxes.

enum Shape { BLOB, RABBIT, WORM, BOAR }

const WANDER_RADIUS := 5
const FADE_SEC := 0.6
## A fleeing monster ignores the player this long before it may aggro again.
const CALM_SEC := 4.0
## Tiles a fleeing monster tries to put between itself and the attacker.
const FLEE_TILES := 5

var id := ""
var display_name := ""
var level := 1
var base_exp := 0
var job_exp := 0
var color := Color.WHITE
var shape := Shape.BLOB
var home := Vector2i.ZERO
## [[item id, chance percent, amount], ...]
var drops: Array = []
var aggressive := false
## Tiles at which an aggressive monster notices the player.
var aggro_range := 0
## Max tiles from home while chasing. 0 = never gives up.
var leash := 0
var wander_radius := WANDER_RADIUS
## Seconds until the spawner brings a new one. 0 = the spawner's default.
var respawn_sec := 0.0
var boss := false
## Behaviors from monsters.json (0 = off).
var knockback_on_hit := 0
var curl_at := 0.0
var curl_def := 0
var flee_at := 0.0
var curled := false

## Sprite sheets (MonsterSprites.anims), empty for placeholder monsters.
var anims: Dictionary = {}
## When set, this animation plays instead of the automatic idle/walk/atk/hit choice.
var hold_anim := ""
var _anim := "idle"
var _anim_ms := 0.0
## Swing in progress: the blow lands on pending_target when the timer runs out.
var pending_target: Unit
var _pending_ms := 0.0

var _think := 0.0
var _fade := 0.0
var _bob := 0.0
## Walking home after losing the chase; ignores the player until it gets there.
var _returning := false
var _calm := 0.0
var _idle_t := randf_range(1.0, AudioManager.IDLE_MAX)


func setup(data: Dictionary) -> void:
	id = data.id
	display_name = data.name
	level = data.level
	base_exp = data.exp
	job_exp = data.job_exp
	color = data.color
	shape = data.shape
	def_element = data.def_element
	def_element_level = data.def_element_level
	atk_element = data.atk_element
	max_hp = data.hp
	atk_min = data.atk[0]
	atk_max = data.atk[1]
	def = data.def
	hit = data.hit
	flee = data.flee
	attack_delay_ms = data.attack_delay_ms
	ms_per_tile = data.ms_per_tile
	drops = data.drops
	aggressive = data.aggressive
	aggro_range = data.aggro_range
	leash = data.leash
	wander_radius = data.get("wander", WANDER_RADIUS)
	respawn_sec = data.get("respawn_sec", 0.0)
	boss = data.get("boss", false)
	race = str(data.get("race", ""))
	body_size = "large" if boss else str(data.get("size", "small"))
	knockback_on_hit = data.get("knockback_on_hit", 0)
	curl_at = data.get("curl_at", 0.0)
	curl_def = data.get("curl_def", 0)
	flee_at = data.get("flee_at", 0.0)
	if data.get("sprite", "") != "":
		anims = MonsterSprites.anims(data.sprite)
		head_y = -anims.idle.ground.y - 6.0
	hp = max_hp
	_think = randf_range(0.5, 3.0)
	_bob = randf() * TAU


## False for a monster that never hits back (the training dummy).
func retaliates() -> bool:
	return true


## Bosses shrug off every status.
func status_immune(status: String) -> bool:
	return super(status) or boss


## A monster that is winding up a skill (the boss telegraph). Subclasses say so.
func is_casting() -> bool:
	return false


## Ends the wind-up without landing it.
func interrupt_cast() -> void:
	pass


func has_sprite() -> bool:
	return not anims.is_empty()


## Click target: body center relative to the feet, and how far from it a click still counts.
func pick_offset() -> Vector2:
	return Vector2(0, head_y * 0.45) if has_sprite() else Vector2(0, -14)


func pick_radius() -> float:
	if not has_sprite():
		return MovementMap.PICK_RADIUS
	var c: Vector2 = anims.idle.cell
	return maxf(MovementMap.PICK_RADIUS, minf(c.x, c.y) * 0.45)


func take_hit(attacker: Unit, amount: int, is_crit: bool, is_miss: bool, miss_text := "Miss", over_time := false, dmg_kind := "") -> void:
	super(attacker, amount, is_crit, is_miss, miss_text, over_time, dmg_kind)
	if dead or is_miss:
		return
	if has_sprite() and pending_target == null and hold_anim == "":
		play("hit")
	if curl_at > 0.0 and not curled and hp <= max_hp * curl_at:
		curled = true
		def += curl_def
		map.spawn_text(position + Vector2(0, head_y - 14.0), "Ngegulung!", Color(0.85, 0.8, 0.6))
	if flee_at > 0.0 and attacker != null and hp <= max_hp * flee_at and _calm <= 0.0:
		_flee_from(attacker)
		return
	if knockback_on_hit > 0 and attacker != null:
		knockback((cell - attacker.cell).sign(), knockback_on_hit)
	# Passive AI: ignore the player until hit, then retaliate.
	if retaliates() and target == null and attacker != null and not _returning and _calm <= 0.0:
		target = attacker
		_chase_cell = Vector2i(-999, -999)
		AudioManager.boss_aggro(self)


func _die(killer: Unit) -> void:
	pending_target = null
	hold_anim = ""
	super(killer)


func _attack(other: Unit) -> void:
	AudioManager.monster_sound(self, "attack")
	if not has_sprite():
		super(other)
		return
	_face(other.cell - cell)
	_attack_cd = attack_delay_now()
	play("atk")
	pending_target = other
	_pending_ms = anims.atk.hit_frame * anims.atk.ms


func play(anim: String) -> void:
	if anims.has(anim):
		_anim = anim
		_anim_ms = 0.0


func anim_length_ms(anim: String) -> float:
	return anims[anim].frames * anims[anim].ms


func _tick(delta: float) -> void:
	_bob += delta * (8.0 if _moving else 3.0)
	if has_sprite():
		_update_anim(delta)
	if dead:
		# Sprite monsters fall over first, then fade.
		var fall := anim_length_ms("die") / 1000.0 if has_sprite() else 0.0
		_fade += delta
		modulate.a = clampf(1.0 - (_fade - fall) / FADE_SEC, 0.0, 1.0)
		if _fade >= fall + FADE_SEC:
			queue_free()
		return
	if pending_target != null:
		_pending_ms -= delta * 1000.0
		if _pending_ms <= 0.0:
			if is_alive_target(pending_target):
				Combat.resolve(self, pending_target)
			pending_target = null
	_calm = maxf(_calm - delta, 0.0)
	_idle_cry(delta)
	if is_stunned():
		return
	_think_ai(delta)


## Now and then a monster near the player makes its idle sound.
func _idle_cry(delta: float) -> void:
	_idle_t -= delta
	if _idle_t > 0.0:
		return
	_idle_t = randf_range(AudioManager.IDLE_MIN, AudioManager.IDLE_MAX)
	if map != null and map.player != null and in_range(map.player, 9):
		AudioManager.monster_sound(self, "idle")


## The per-frame brain: chase or fight the target, leash home, aggro, wander.
func _think_ai(delta: float) -> void:
	if target != null and not is_alive_target(target):
		target = null
		path.clear()
	if target != null and target == map.player and map.is_safe(map.player.cell):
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
	if _calm > 0.0:
		return  # Running away; let the flee walk finish.
	if aggressive and is_alive_target(map.player) and in_range(map.player, aggro_range) and not map.is_safe(map.player.cell):
		target = map.player
		_chase_cell = Vector2i(-999, -999)
		map.spawn_text(position + Vector2(0, head_y - 8.0), "!", Color(1, 0.3, 0.2), 1.4)
		AudioManager.boss_aggro(self)
		return
	_think -= delta
	if _think <= 0.0 and not _moving:
		_think = randf_range(2.0, 5.0)
		var goal := home + Vector2i(randi_range(-wander_radius, wander_radius), randi_range(-wander_radius, wander_radius))
		walk_to(goal)


## Low on HP: drop the fight and run straight away from the attacker for a while.
func _flee_from(attacker: Unit) -> void:
	target = null
	pending_target = null
	_calm = CALM_SEC
	map.spawn_text(position + Vector2(0, head_y - 14.0), "Kabur!", Color(1, 0.8, 0.4))
	var away := (cell - attacker.cell).sign()
	if away == Vector2i.ZERO:
		away = Vector2i(1, 0)
	for tiles in range(FLEE_TILES, 0, -1):
		if walk_to(cell + away * tiles):
			return


## Attack, hit and skill animations play through once; otherwise walk while stepping, idle when standing.
func _update_anim(delta: float) -> void:
	_anim_ms += delta * 1000.0
	var want := _anim
	if dead:
		want = "die"
	elif hold_anim != "":
		want = hold_anim
	elif (_anim == "atk" or _anim == "hit") and _anim_ms < anim_length_ms(_anim):
		want = _anim
	else:
		want = "walk" if _moving else "idle"
	if want != _anim:
		play(want)


func _draw() -> void:
	if has_sprite():
		_draw_sprite()
	else:
		_draw_box()
	var font := UiDB.name_font()
	var label := "%s Lv%d" % [display_name, level]
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	var name_color := Color(1, 0.6, 0.15) if boss else (Color(1, 0.55, 0.5) if aggressive else Color.WHITE)
	draw_string_outline(font, Vector2(-w / 2.0, 16), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(-w / 2.0, 16), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, name_color)
	if hp < max_hp and not dead:
		draw_hp_bar(21.0)


func _draw_sprite() -> void:
	var a: Dictionary = anims[_anim]
	if not dead:
		draw_shadow(anims.idle.cell.x * 0.3)
	var frame := int(_anim_ms / a.ms)
	frame = frame % a.frames if a.loop else mini(frame, a.frames - 1)
	var cell_size: Vector2 = a.cell
	var src := Rect2(Vector2(frame, view_facing()) * cell_size, cell_size)
	var dst := Rect2(-a.ground + _lunge, cell_size)
	var glow := 1.0 + 2.0 * _flash / 0.15
	var tint := Color(glow, glow, glow)
	if curled:
		tint *= Color(0.85, 0.85, 0.95)
	draw_set_transform(Vector2.ZERO, 0.0, _squash)
	draw_texture_rect_region(a.texture, dst, src, tint)
	draw_set_transform(Vector2.ZERO)


func _draw_box() -> void:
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


func _tiles_from_home() -> int:
	var d := (cell - home).abs()
	return maxi(d.x, d.y)


func _box(r: Rect2, fill: Color, line: Color) -> void:
	draw_rect(r, fill)
	draw_rect(r, line, false, 1.5)


func _draw_eyes(center: Vector2, spread: float) -> void:
	draw_circle(center + Vector2(-spread * 0.6, 0), 2.0, Color(0.1, 0.1, 0.1))
	draw_circle(center + Vector2(spread * 0.6, 0), 2.0, Color(0.1, 0.1, 0.1))
