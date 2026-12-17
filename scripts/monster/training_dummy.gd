class_name TrainingDummy
extends Monster
## The practice dummies of Valcrest's training yard: anything the player has can hit them (basic blows, single and
## ground skills, arrows, Auto Serang). They never die and never hit back, their HP fills up again a few seconds
## after the last blow, and they give no EXP, no drops and no kill for a quest. They show the damage numbers and
## the damage per second of the last few seconds.

const ART := "res://world/props/training_dummy@2x.png"
const ANCHOR := Vector2(36, 90)
const REFILL_SEC := 4.0
const DPS_WINDOW_SEC := 5.0
const ID := "training_dummy"

## Damage per second over the last DPS_WINDOW_SEC (0 when nothing hit it lately).
var dps := 0
var _hits: Array = []
var _tex: Texture2D


static func make() -> TrainingDummy:
	var d := TrainingDummy.new()
	d.setup(MonsterDB.get_monster(ID))
	d._tex = load(ART)
	return d


func retaliates() -> bool:
	return false


func is_casting() -> bool:
	return false


func has_sprite() -> bool:
	return false


func pick_offset() -> Vector2:
	return Vector2(0, -44)


func pick_radius() -> float:
	return 38.0


func status_immune(_status: String) -> bool:
	return true


func knockback(_dir: Vector2i, _tiles: int) -> int:
	return 0


func take_hit(attacker: Unit, amount: int, is_crit: bool, is_miss: bool, miss_text := "Miss", over_time := false, dmg_kind := "") -> void:
	if not is_miss and amount >= hp:
		hp = max_hp
	super(attacker, amount, is_crit, is_miss, miss_text, over_time, dmg_kind)
	target = null
	path.clear()
	if is_miss:
		return
	var now := Time.get_ticks_msec() / 1000.0
	_hits.append([now, amount])
	_update_dps(now)


func _die(_killer: Unit) -> void:
	hp = max_hp


func _update_dps(now: float) -> void:
	while not _hits.is_empty() and now - float(_hits[0][0]) > DPS_WINDOW_SEC:
		_hits.pop_front()
	var total := 0
	for h: Array in _hits:
		total += int(h[1])
	var span := maxf(now - float(_hits[0][0]), 1.0) if not _hits.is_empty() else 1.0
	dps = roundi(total / span)


func _tick(delta: float) -> void:
	_bob += delta
	var now := Time.get_ticks_msec() / 1000.0
	if not _hits.is_empty():
		if now - float(_hits.back()[0]) > DPS_WINDOW_SEC:
			_hits.clear()
			dps = 0
			queue_redraw()
		else:
			_update_dps(now)
	if hp < max_hp and now - last_damaged_sec > REFILL_SEC:
		hp = max_hp
		hp_changed.emit(self)
		queue_redraw()


func _idle_cry(_delta: float) -> void:
	pass


func _draw() -> void:
	draw_shadow(16.0)
	var glow := 1.0 + 2.0 * _flash / 0.15
	draw_set_transform(Vector2.ZERO, 0.0, _squash)
	if _tex != null:
		draw_texture_rect(_tex, Rect2(-ANCHOR + _lunge, _tex.get_size() * 0.5), false, Color(glow, glow, glow))
	draw_set_transform(Vector2.ZERO)
	var font := UiDB.name_font()
	var label := display_name
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string_outline(font, Vector2(-w / 2.0, 16), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(-w / 2.0, 16), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.8, 1.0, 0.8))
	if dps > 0:
		var t := "DPS %d" % dps
		var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string_outline(font, Vector2(-tw / 2.0, -ANCHOR.y - 6), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0, 0.85))
		draw_string(font, Vector2(-tw / 2.0, -ANCHOR.y - 6), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.9, 0.4))
