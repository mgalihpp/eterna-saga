class_name Buff
extends RefCounted
## One timed effect on a Unit: a buff, a debuff or a switched-on toggle. `stats` maps a modifier
## key from skills_all.json ("atk_pct", "move_pct", "def_hard" ...) to its value at the cast level;
## Unit.mod() sums them. `left` counts seconds down (INF = until removed), `count` counts hits that
## may still be absorbed (-1 = no count), `data` carries what a special skill needs (a shield's
## HP, the tether's partner, the pearl count ...).

var id := ""
var name := ""
var stats: Dictionary = {}
var left := INF
var count := -1
var source: Unit
var data: Dictionary = {}
## "buff", "debuff" or "toggle": cleansing and Erasure only touch some of them.
var kind := "buff"


static func make(buff_id: String, buff_name: String, mods: Dictionary, sec: float, from: Unit = null, buff_kind := "buff") -> Buff:
	var b := Buff.new()
	b.id = buff_id
	b.name = buff_name
	b.stats = mods
	b.left = sec
	b.source = from
	b.kind = buff_kind
	return b


func mod(key: String) -> float:
	return float(stats.get(key, 0.0))
