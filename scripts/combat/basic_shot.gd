class_name BasicShot
extends Node2D
## What a ranged basic attack throws at its target: an arrow, an energy orb, a wave of notes or a whip lash.
## It keeps flying at the target's body, so a monster that moves is still hit, and calls `on_arrive` the
## moment it lands: that is when the damage comes out. If the target is gone by then the call still
## happens and the caller decides (a dead monster takes nothing).

const SPEED := {"arrow": 620.0, "orb": 440.0, "book": 440.0, "wave": 360.0}
const LASH_SEC := 0.16
const FADE_SEC := 0.14
const KINDS: Array[String] = ["arrow", "orb", "book", "wave", "lash"]

var kind := "arrow"
var src: Unit
var dst: Unit
var on_arrive := Callable()
var arrived := false

## Where on the shooter the shot leaves from (relative to its feet); the lash stays tied to it.
var origin_off := Vector2.ZERO
var _aim := Vector2.ZERO
var _t := 0.0
var _fade := 0.0
var _dir := Vector2.RIGHT


static func chest(u: Unit) -> Vector2:
	return u.position + Vector2(0, u.head_y * 0.5)


## Throws a shot from `from` to `to`; `done` runs when it lands.
static func fire(shot_kind: String, from: Unit, to: Unit, done: Callable, origin := Vector2.INF) -> BasicShot:
	var s := BasicShot.new()
	s.kind = shot_kind
	s.src = from
	s.dst = to
	s.on_arrive = done
	s.z_index = 2
	s.scale = Vector2(1.3, 1.3)
	s._aim = chest(to)
	s.origin_off = origin if origin != Vector2.INF else Vector2(0, from.head_y * 0.5)
	s.position = from.position + s.origin_off
	s._dir = (s._aim - s.position).normalized() if s._aim != s.position else Vector2.RIGHT
	from.map.add_child(s)
	return s


func _process(delta: float) -> void:
	if arrived:
		_fade += delta
		if _fade >= FADE_SEC:
			queue_free()
		queue_redraw()
		return
	if dst == null or not is_instance_valid(dst) or dst.dead:
		queue_free()  # The target fell to another shot: this one has nothing left to hit.
		return
	_aim = chest(dst)
	_t += delta
	if kind == "lash":
		if src != null and is_instance_valid(src):
			position = src.position + origin_off
		_dir = (_aim - position).normalized() if _aim != position else _dir
		if _t >= LASH_SEC:
			_land()
	else:
		var step: float = float(SPEED.get(kind, 500.0)) * delta
		var to := _aim - position
		if to.length() <= step:
			position = _aim
			_land()
		else:
			_dir = to.normalized()
			position += _dir * step
	queue_redraw()


func _land() -> void:
	arrived = true
	_fade = 0.0
	if on_arrive.is_valid():
		on_arrive.call()


func _draw() -> void:
	match kind:
		"arrow":
			_draw_arrow()
		"orb", "book":
			_draw_orb()
		"wave":
			_draw_wave()
		"lash":
			_draw_lash()


func _draw_arrow() -> void:
	if arrived:
		_draw_burst(Color(1.0, 0.95, 0.7))
		return
	draw_set_transform(Vector2.ZERO, _dir.angle())
	draw_line(Vector2(-20, 0), Vector2(5, 0), Color(0.62, 0.45, 0.25), 2.0)
	draw_colored_polygon(PackedVector2Array([Vector2(10, 0), Vector2(4, -3), Vector2(4, 3)]), Color(0.9, 0.92, 0.95))
	for s in [-1.0, 1.0]:
		draw_line(Vector2(-20, 0), Vector2(-25, 4 * s), Color(0.5, 0.8, 0.45), 1.5)
		draw_line(Vector2(-16, 0), Vector2(-21, 4 * s), Color(0.5, 0.8, 0.45), 1.5)
	draw_set_transform(Vector2.ZERO)


func _draw_orb() -> void:
	var core := Color(0.7, 0.9, 1.0) if kind == "orb" else Color(0.85, 0.7, 1.0)
	if arrived:
		_draw_burst(core)
		return
	for i in 6:
		var back := -_dir * float(i) * 5.0
		draw_circle(back, 6.0 - float(i), Color(core, 0.35 - 0.05 * float(i)))
	draw_circle(Vector2.ZERO, 9.0, Color(core, 0.3))
	draw_circle(Vector2.ZERO, 5.5, core)
	draw_circle(Vector2.ZERO, 2.5, Color.WHITE)


func _draw_wave() -> void:
	var gold := Color(1.0, 0.85, 0.4)
	if arrived:
		_draw_burst(gold)
		return
	draw_set_transform(Vector2.ZERO, _dir.angle())
	var pulse := fmod(_t * 3.0, 1.0)
	for i in 3:
		var r := 7.0 + float(i) * 6.0 + pulse * 3.0
		draw_arc(Vector2(-10, 0), r, -0.7, 0.7, 10, Color(gold, 0.9 - 0.25 * float(i)), 2.0)
	draw_set_transform(Vector2.ZERO)
	var font := UiDB.name_font()
	if font != null:
		draw_string(font, Vector2(-5, -9.0 - pulse * 4.0), "♪", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.95, 0.6))


func _draw_lash() -> void:
	var tip := _aim - position
	var p := clampf(_t / LASH_SEC, 0.0, 1.0)
	var reach := tip * p
	var normal := Vector2(-_dir.y, _dir.x)
	var pts := PackedVector2Array()
	for i in 13:
		var f := float(i) / 12.0
		var wiggle := sin(f * 9.0 + _t * 40.0) * 6.0 * (1.0 - p) * f
		pts.append(reach * f + normal * wiggle)
	draw_polyline(pts, Color(0.55, 0.32, 0.2), 3.0)
	draw_polyline(pts, Color(0.95, 0.6, 0.7), 1.2)
	if arrived:
		_draw_burst(Color.WHITE, tip)


func _draw_burst(c: Color, at := Vector2.ZERO) -> void:
	var f := clampf(_fade / FADE_SEC, 0.0, 1.0)
	draw_circle(at, 4.0 + 12.0 * f, Color(c, 0.5 * (1.0 - f)))
	for i in 6:
		var a := float(i) * TAU / 6.0
		draw_line(at + Vector2.from_angle(a) * (3.0 + 6.0 * f), at + Vector2.from_angle(a) * (6.0 + 14.0 * f), Color(c, 1.0 - f), 1.5)
