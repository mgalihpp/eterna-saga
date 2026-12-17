class_name AttackRelease
extends RefCounted
## When and where a ranged basic attack lets go: the frame of the attack sheet its shot leaves on and the
## hand (or staff tip) it leaves from, for each of the 8 facings. Data: data/attack_release.json.

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = DataFile.read("res://data/attack_release.json")
	return _data


static func release_frame(kind: String) -> int:
	return int(data().release.get(kind, 0))


## Playback speed of the attack sheet: a faster attack plays it faster, never slower than drawn.
static func speed(attack_delay_ms: float) -> float:
	var d := data()
	var full := float(d.frames) * float(d.ms)
	return clampf(full / maxf(attack_delay_ms, 1.0), float(d.min_speed), float(d.max_speed))


## Sheet time (ms of drawn animation) at which the shot is released.
static func release_ms(kind: String) -> float:
	return float(release_frame(kind)) * float(data().ms)


## Offset from the unit's feet of the release point for a facing (row of the sheet).
static func hand(kind: String, facing: int) -> Vector2:
	var a: Array = data().hands.get(kind, [])
	if a.is_empty():
		return Vector2.ZERO
	var v: Array = a[wrapi(facing, 0, a.size())]
	return Vector2(float(v[0]), float(v[1]))
