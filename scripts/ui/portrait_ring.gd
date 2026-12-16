class_name PortraitRing
extends Control
## Round character portrait with the HP ring around it (full circle, clockwise from the top, green to
## yellow to red) and the SP ring inside that, plus a level badge at the bottom.

const SIZE := 80.0
const HEIGHT := 118.0
const R_FACE := 22.0
const R_SP := 28.0
const R_HP := 34.5

var texture: Texture2D
var hp := 1.0
var sp := 1.0
var level := 1
var hp_text := ""
var sp_text := ""


func _init() -> void:
	custom_minimum_size = Vector2(SIZE, HEIGHT)
	size = Vector2(SIZE, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_state(tex: Texture2D, hp_now: int, hp_max: int, sp_now: int, sp_max: int, lv: int) -> void:
	var hf := clampf(float(hp_now) / maxf(hp_max, 1.0), 0.0, 1.0)
	var sf := clampf(float(sp_now) / maxf(sp_max, 1.0), 0.0, 1.0)
	var ht := "HP %s / %s" % [UiKit.format_number(hp_now), UiKit.format_number(hp_max)]
	var st := "SP %s / %s" % [UiKit.format_number(sp_now), UiKit.format_number(sp_max)]
	if tex != texture or not is_equal_approx(hf, hp) or not is_equal_approx(sf, sp) or lv != level or ht != hp_text or st != sp_text:
		texture = tex
		hp = hf
		sp = sf
		level = lv
		hp_text = ht
		sp_text = st
		queue_redraw()


func _hp_color() -> Color:
	if hp >= 0.5:
		return UiDB.color("hp")
	return UiDB.color("hp_mid") if hp >= 0.25 else UiDB.color("hp_low")


func _ring(c: Vector2, radius: float, width: float, fraction: float, color: Color) -> void:
	var track := Color(UiDB.color("bar_bg"), 0.95)
	draw_arc(c, radius, 0.0, TAU, 96, track, width, true)
	if fraction > 0.0:
		draw_arc(c, radius, -PI / 2.0, -PI / 2.0 + TAU * fraction, maxi(int(96 * fraction), 4), color, width - 2.0, true)


func _draw() -> void:
	var c := Vector2(SIZE, SIZE) / 2.0
	draw_circle(c + Vector2(1.5, 2.0), R_HP + 3.5, Color(0.157, 0.078, 0.039, 0.35))
	draw_circle(c, R_HP + 3.0, UiDB.color("line"))
	draw_circle(c, R_HP + 1.5, UiDB.color("panel"))
	_ring(c, R_HP, 7.0, hp, _hp_color())
	_ring(c, R_SP, 6.0, sp, UiDB.color("sp"))
	draw_circle(c, R_FACE + 1.5, UiDB.color("line"))
	draw_circle(c, R_FACE, UiDB.color("inset"))
	if texture != null:
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		var rect := Rect2(0, 0, 1, 1)
		var atlas_size := Vector2.ONE
		if texture is AtlasTexture:
			var at := texture as AtlasTexture
			rect = at.region
			atlas_size = at.atlas.get_size()
		for i in 48:
			var a := TAU * i / 48.0
			var u := Vector2(cos(a), sin(a))
			pts.append(c + u * R_FACE)
			var t := Vector2(0.5, 0.5) + u * 0.5
			uvs.append((rect.position + t * rect.size) / atlas_size if texture is AtlasTexture else t)
		var tex: Texture2D = (texture as AtlasTexture).atlas if texture is AtlasTexture else texture
		draw_colored_polygon(pts, Color.WHITE, uvs, tex)
	var font := UiDB.title_font()
	var txt := "Lv %d" % level
	var fsz := 12
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
	var badge := Rect2(Vector2(c.x - tw / 2.0 - 6.0, SIZE - 15.0), Vector2(tw + 12.0, 15.0))
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiDB.color("header")
	sb.border_color = UiDB.color("line")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(7)
	draw_style_box(sb, badge)
	draw_string(font, badge.position + Vector2(6.0, 11.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, UiDB.color("title"))
	_numbers(font, c.x * 2.0)


## HP and SP as numbers under the ring, centred, outlined so they read over the map.
func _numbers(font: Font, width: float) -> void:
	var rows := [[hp_text, _hp_color(), SIZE + 6.0], [sp_text, UiDB.color("sp").lightened(0.25), SIZE + 24.0]]
	for r in rows:
		var t: String = r[0]
		var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var at := Vector2((width - tw) / 2.0, float(r[2]) + 12.0)
		draw_string_outline(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color.html("#1e1216"))
		draw_string(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, r[1])
