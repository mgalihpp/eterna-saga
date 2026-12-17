extends RefCounted
## The body must not step forward on a swing or a skill, nor glide back afterwards.
## 1. State sweep: every job, gender, facing and weapon, an auto attack and a skill motion, stepped
##    frame by frame through the end of the animation and back to idle. The ground point (feet)
##    must stay on the unit's origin and the unit must not move.
## 2. Pixel check: in every installed sheet the feet of each attack and walk frame stay on the
##    feet of idle frame 0 (the sheets carry their own small lunge; code adds none).
## `r` is the runner (run_tests.gd): it owns the map and the player.

const STEP := 0.04
const STEPS_ATK := 40  # 1.6 s: the whole swing (0.72 s) and then idle.
## Measured over all 19 jobs x 2 genders x 8 facings: attack feet drift at most 1 px in y and
## 4 px in x (a stance with the weapon arm out, not a slide); walk 2 px and 3.5 px.
const MAX_DY := 2.0
const MAX_DX := 5.0

var r: Object


func run(runner: Object) -> void:
	r = runner
	_test_source_guard()
	await _test_state_sweep()
	_test_sheet_pixels()


func check(ok: bool, what: String) -> void:
	r.check(ok, what)


func _jobs() -> Array[String]:
	var out: Array[String] = []
	for j in DirAccess.get_directories_at("res://assets/sprites/player"):
		if j != "hair":
			out.append(j)
	out.sort()
	return out


## The feet point of a cell (as drawn by sprite_rect) is the unit origin.
func _anchor_error(anim: String) -> Vector2:
	var rect := Player.sprite_rect(anim)
	var a: Dictionary = Player.ANIMS[anim]
	return rect.position + Vector2(roundf(a.cell.x * 0.5), roundf(a.cell.y * a.feet_y))


func _test_source_guard() -> void:
	var src := FileAccess.get_file_as_string("res://scripts/player/player.gd")
	var draw_at := src.find("func _draw()")
	var draw_end := src.find("\nfunc ", draw_at + 10)
	var draw_body := src.substr(draw_at) if draw_end < 0 else src.substr(draw_at, draw_end - draw_at)
	check(draw_body.contains("sprite_rect(_anim)") and not draw_body.contains("_lunge"), "player _draw uses sprite_rect and no lunge offset")
	check(Player.ANIMS.size() == 4 and Player.sprite_rect("atk").size == Vector2(104, 110), "sprite_rect knows all 4 animations")
	var ok := true
	for anim: String in Player.ANIMS:
		ok = ok and _anchor_error(anim) == Vector2.ZERO
	check(ok, "idle, walk, atk and die all put their ground point on the origin")


func _test_state_sweep() -> void:
	var player: Player = r.player
	var dummy: Monster = r._spawn("bulbit", player.cell + Vector2i(1, 0))
	await r.process_frame
	dummy.max_hp = 1000000000
	dummy.hp = dummy.max_hp
	var origin := player.position
	var bad := 0
	var first_bad := ""
	var combos := 0
	var weapons: Array[String] = Player.WEAPON_TYPES
	for j in _jobs():
		player.job = j
		for g in ["m", "f"]:
			player.gender = g
			player._load_sheets()
			for facing in 8:
				for w in weapons:
					player.equip_weapon(w)
					for path in ["skill", "attack"]:
						if path == "attack" and w != weapons[0]:
							continue
						combos += 1
						player.facing = facing
						player._lunge = Vector2.ZERO
						player._moving = false
						player._play("idle")
						player._attack_cd = 0.0
						if path == "skill":
							player.play_skill_anim()
						else:
							player._attack(dummy)
						var went_atk := player._anim == "atk"
						var saw_idle_after := false
						for s in STEPS_ATK:
							player._update_anim(STEP)
							var err := _anchor_error(player._anim)
							if err != Vector2.ZERO or player._lunge != Vector2.ZERO or player.position != origin:
								bad += 1
								if first_bad == "":
									first_bad = "%s %s facing %d %s %s step %d err %s lunge %s" % [j, g, facing, w, path, s, err, player._lunge]
							if s > 25 and player._anim == "idle":
								saw_idle_after = true
						if not went_atk or not saw_idle_after:
							bad += 1
							if first_bad == "":
								first_bad = "%s %s facing %d %s %s: anim never played or never returned to idle" % [j, g, facing, w, path]
	check(bad == 0, "feet stay put through attack/skill and back to idle: %d combos, %d bad %s" % [combos, bad, first_bad])
	check(combos >= 19 * 2 * 8 * weapons.size(), "the sweep covered every job, gender, facing and weapon (%d)" % combos)
	dummy.free()
	player.job = "fledgling"
	player.gender = "m"
	player._load_sheets()
	player.equip_weapon("dagger")
	player.facing = 0
	player._play("idle")


## Lowest opaque row of a frame and the horizontal middle of the feet band above it.
func _feet(data: PackedByteArray, sheet_w: int, col: int, row: int, cw: int, ch: int, feet_y: float) -> Vector2:
	var x0 := col * cw
	var y0 := row * ch
	var bottom := -1
	for y in range(ch - 1, -1, -1):
		for x in cw:
			if data[((y0 + y) * sheet_w + x0 + x) * 4 + 3] > 40:
				bottom = y + 1
				break
		if bottom >= 0:
			break
	if bottom < 0:
		return Vector2(INF, INF)
	var lo := cw
	var hi := -1
	for y in range(maxi(bottom - 6, 0), bottom):
		for x in cw:
			if data[((y0 + y) * sheet_w + x0 + x) * 4 + 3] > 40:
				lo = mini(lo, x)
				hi = maxi(hi, x)
	return Vector2((lo + hi + 1) / 2.0 - cw / 2.0, bottom - roundf(ch * feet_y))


func _sheet(job: String, g: String, anim: String) -> Image:
	var img := Image.load_from_file(Player.SPRITE_PATH % [job, job, g, anim])
	img.convert(Image.FORMAT_RGBA8)
	return img


func _test_sheet_pixels() -> void:
	var worst_atk := Vector2.ZERO
	var worst_walk := Vector2.ZERO
	var bad := 0
	var first_bad := ""
	var checked := 0
	var idle_a: Dictionary = Player.ANIMS.idle
	var atk_a: Dictionary = Player.ANIMS.atk
	var walk_a: Dictionary = Player.ANIMS.walk
	for j in _jobs():
		for g in ["m", "f"]:
			var idle := _sheet(j, g, "idle")
			var atk := _sheet(j, g, "atk")
			var walk := _sheet(j, g, "walk")
			var idle_d := idle.get_data()
			var atk_d := atk.get_data()
			var walk_d := walk.get_data()
			for d in 8:
				var base := _feet(idle_d, idle.get_width(), 0, d, 65, 96, idle_a.feet_y)
				for f in atk_a.frames:
					var p := _feet(atk_d, atk.get_width(), f, d, 104, 110, atk_a.feet_y)
					var dv := (p - base).abs()
					worst_atk = worst_atk.max(dv)
					checked += 1
					if dv.x > MAX_DX or dv.y > MAX_DY:
						bad += 1
						first_bad = "%s %s atk dir %d frame %d drift %s" % [j, g, d, f, dv]
				for f in walk_a.frames:
					var p := _feet(walk_d, walk.get_width(), f, d, 65, 96, walk_a.feet_y)
					var dv := (p - base).abs()
					worst_walk = worst_walk.max(dv)
					checked += 1
					if dv.x > MAX_DX or dv.y > MAX_DY:
						bad += 1
						first_bad = "%s %s walk dir %d frame %d drift %s" % [j, g, d, f, dv]
	check(bad == 0 and checked == 19 * 2 * 8 * 14, "every attack and walk frame keeps its feet on idle's (%d frames; worst atk %s, walk %s) %s" % [checked, worst_atk, worst_walk, first_bad])
