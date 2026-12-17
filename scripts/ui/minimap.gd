class_name Minimap
extends Control
## Top-down minimap of the map grid. Every marker is a small round portrait: the player's own, each NPC's
## (with ! or ? for Liora's quest), each monster type's and an MVP's (a little larger, with an MVP tag). Still pictures: no ring, disc or animation. Zoom 1 shows the whole map; higher zoom follows the player.

var map: MovementMap
## Auto Serang, when the HUD has one: its range and targets are drawn over the markers.
var auto: AutoAttack
var zoom := 1
var _t := 0.0
var _terrain: Control
## The terrain is drawn into this viewport once per view; the minimap then shows its picture (thousands of circles
## would otherwise be replayed every frame, 25 000 draw calls on a 80x80 town).
var _terrain_vp: SubViewport
var _terrain_pic: TextureRect
var _terrain_key: Array = []


func _init(m: MovementMap, side: float) -> void:
	map = m
	size = Vector2(side, side)
	custom_minimum_size = size
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_terrain_vp = SubViewport.new()
	_terrain_vp.size = Vector2i(size)
	_terrain_vp.disable_3d = true
	_terrain_vp.transparent_bg = false
	_terrain_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_terrain_vp)
	_terrain = TerrainLayer.new()
	_terrain.mm = self
	_terrain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_terrain.size = size
	_terrain_vp.add_child(_terrain)
	_terrain_pic = TextureRect.new()
	_terrain_pic.texture = _terrain_vp.get_texture()
	_terrain_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_terrain_pic.size = size
	_terrain_pic.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(_terrain_pic)
	_terrain_pic.show_behind_parent = true


## The ground and trees, drawn only when the view moves.
class TerrainLayer:
	extends Control
	var mm: Minimap

	func _draw() -> void:
		if mm != null and mm.map != null and is_instance_valid(mm.map.player):
			mm.paint_terrain(self)



func zoom_in() -> void:
	zoom = mini(zoom + 1, 4)
	queue_redraw()


func zoom_out() -> void:
	zoom = maxi(zoom - 1, 1)
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	if map != null and is_instance_valid(map.player):
		# The terrain only changes when the visible part of the map moves: at zoom 1 never (the whole map shows),
		# so a step does not redraw thousands of circles.
		var key := [Vector2i((_view().origin as Vector2).floor()), zoom]
		if key != _terrain_key:
			_terrain_key = key
			_terrain.queue_redraw()
			_terrain_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	# Terrain is drawn only when the view changes; the markers four times a second.
	if _t >= 0.25:
		_t = 0.0
		queue_redraw()


const GRASS := Color("#8cc46a")
const GRASS_DARK := Color("#7db75d")
const GRASS_LIGHT := Color("#9bd07a")
const DIRT := Color("#e0bb86")
const DIRT_EDGE := Color("#b98d57")
const TREE := Color("#4e8a3a")
const TREE_EDGE := Color("#2f5c27")
const TREE_LIGHT := Color("#7ab45c")
const OUTLINE := Color("#2a1810")


## A stable 0..1 value per cell, so the look does not shimmer when the view moves.
static func _noise(x: int, y: int) -> float:
	return float(((x * 73856093) ^ (y * 19349663)) & 1023) / 1023.0


## Soft look of the design page, drawn only when the view moves (the layer is cached). Every shape is
## anti-aliased and built in passes (edge colour first, fill on top) so the path and the tree clumps read as
## one outlined silhouette instead of a pile of separate dots.
func paint_terrain(cv: CanvasItem) -> void:
	if map == null or not is_instance_valid(map.player):
		return
	var cells := Vector2(map.map_size)
	var view := cells / float(zoom)
	var center := Vector2(map.player.cell)
	var origin := (center - view / 2.0).clamp(Vector2.ZERO, cells - view)
	var px := size.x / view.x
	var x0 := maxi(int(floor(origin.x)) - 1, 0)
	var y0 := maxi(int(floor(origin.y)) - 1, 0)
	var x1 := mini(int(ceil(origin.x + view.x)) + 1, map.map_size.x)
	var y1 := mini(int(ceil(origin.y + view.y)) + 1, map.map_size.y)
	cv.draw_rect(Rect2(Vector2.ZERO, size), GRASS)
	var dirt: Array[Vector2] = []
	var trees: Array[Vector3] = []
	var ground: Variant = map.get("ground")
	for x in range(x0, x1):
		for y in range(y0, y1):
			var at := (Vector2(x, y) - origin + Vector2(0.5, 0.5)) * px
			var n := _noise(x, y)
			if not map.is_walkable(Vector2i(x, y)):
				trees.append(Vector3(at.x, at.y, n))
				continue
			if ground is Dictionary and ground.get(Vector2i(x, y), "") == "dirt":
				dirt.append(at)
			elif n < 0.4:
				cv.draw_circle(at + Vector2(n - 0.2, 0.3) * px, px * (0.18 + n * 0.25), GRASS_DARK if n < 0.2 else GRASS_LIGHT, true, -1.0, true)
	for at in dirt:
		cv.draw_circle(at, px * 1.02, DIRT_EDGE, true, -1.0, true)
	for at in dirt:
		cv.draw_circle(at, px * 0.82, DIRT, true, -1.0, true)
	for t in trees:
		cv.draw_circle(Vector2(t.x, t.y), px * (0.8 + t.z * 0.12), TREE_EDGE, true, -1.0, true)
	for t in trees:
		cv.draw_circle(Vector2(t.x, t.y), px * (0.64 + t.z * 0.1), TREE, true, -1.0, true)
	for t in trees:
		cv.draw_circle(Vector2(t.x - px * 0.14, t.y - px * 0.16), px * 0.3, TREE_LIGHT, true, -1.0, true)


func _view() -> Dictionary:
	var cells := Vector2(map.map_size)
	var view := cells / float(zoom)
	var center := Vector2(map.player.cell)
	var origin := (center - view / 2.0).clamp(Vector2.ZERO, cells - view)
	return {"center": center, "origin": origin, "px": size.x / view.x}


func _draw() -> void:
	if map == null or not is_instance_valid(map.player):
		return
	var v := _view()
	var center: Vector2 = v.center
	var origin: Vector2 = v.origin
	var px: float = v.px
	_markers.clear()
	var drawn: Array[Dictionary] = []
	for u in map.units.get_children():
		var c: Vector2 = Vector2(map.world_to_cell(u.position))
		var p := (c - origin + Vector2(0.5, 0.5)) * px
		if u is Monster and not u.dead:
			var m := u as Monster
			if m.boss:
				# An MVP is shown even when it is off the visible part: pinned to the edge of the map.
				var edge := p.clamp(Vector2(16, 16), size - Vector2(16, 16))
				drawn.append({"pos": edge, "r": 12.0, "kind": "mvp", "tex": monster_portrait(m), "name": "MVP: %s" % m.display_name, "color": m.color})
			elif Rect2(Vector2.ZERO, size).grow(6.0).has_point(p):
				drawn.append({"pos": p, "r": 10.0, "kind": "aggressive" if m.aggressive else "passive", "tex": monster_portrait(m), "name": m.display_name, "color": m.color})
		elif u is Npc and Rect2(Vector2.ZERO, size).grow(6.0).has_point(p):
			var n := u as Npc
			drawn.append({"pos": p, "r": 10.0, "kind": "npc", "tex": npc_portrait(n.id), "name": "%s, %s" % [n.display_name, n.title] if n.title != "" else n.display_name, "color": Color("#c8a0ff"), "mark": npc_mark(n)})
	var pp := (center - origin + Vector2(0.5, 0.5)) * px
	drawn.append({"pos": pp, "r": 10.0, "kind": "player", "tex": player_portrait(map.player), "name": "%s (kamu)" % SkillDB.job_info(map.player.job).name, "color": Color.WHITE})
	# MVPs and the player last, so they sit above the crowd.
	drawn.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return RANK[x.kind] < RANK[y.kind])
	for d in drawn:
		_marker(d)
		_markers.append(d)
	if auto != null and auto.is_running():
		_draw_auto(origin, px)


## Auto Serang on the minimap: a dashed gold frame and a gold ring round every monster it will hunt for
## the whole map; the range ring at the range centre for a range in tiles.
func _draw_auto(origin: Vector2, px: float) -> void:
	var t: Variant = auto.range_tiles()
	if t is int:
		var c := (Vector2(auto.range_center()) - origin + Vector2(0.5, 0.5)) * px
		# The ring is drawn 60 px across in its 64 px picture.
		var d := float(t) * 2.0 * px * 64.0 / 60.0
		draw_texture_rect(AutoKit.tex("world/minimap_range_ring"), Rect2(c - Vector2(d, d) / 2.0, Vector2(d, d)), false)
	elif str(t) == "map":
		var r := Rect2(Vector2.ZERO, size).grow(-3.0)
		var gold := Color("#f2c14e")
		var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position])
		for i in 4:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var n := ceili(a.distance_to(b) / 8.0)
			for k in n:
				draw_line(a.lerp(b, k / float(n)), a.lerp(b, minf((k + 0.55) / float(n), 1.0)), gold, 2.0)
		for m in auto.alive_monsters():
			if auto.skip_reason(m) == "":
				var p := (Vector2(m.cell) - origin + Vector2(0.5, 0.5)) * px
				if Rect2(Vector2.ZERO, size).has_point(p):
					draw_texture_rect(AutoKit.tex("world/minimap_target_ring"), Rect2(p - Vector2(12, 12), Vector2(24, 24)), false)


const RANK := {"passive": 0, "aggressive": 1, "npc": 2, "mvp": 3, "player": 4}
static var _tex_cache: Dictionary = {}
var _markers: Array[Dictionary] = []
var _mvp_seen := false


## One still portrait, no disc, ring or animation: the picture at the same size for everyone (MVPs a little
## larger) with a small MVP tag under a mini boss and a ! or ? over an NPC.
func _marker(d: Dictionary) -> void:
	var pos: Vector2 = (d.pos as Vector2).round()
	var r: float = d.r
	var kind: String = d.kind
	var tex: Texture2D = d.tex
	if tex != null:
		var sz := tex.get_size()
		var k := (r * 2.0) / maxf(sz.x, sz.y)
		var out := (sz * k).round()
		draw_texture_rect(tex, Rect2((pos - out / 2.0).round(), out), false)
	else:
		draw_circle(pos, r * 0.6, d.color)
	var f := ThemeDB.fallback_font
	if kind == "mvp":
		var tag := Rect2((pos + Vector2(-9, r - 4)).round(), Vector2(18, 9))
		draw_rect(tag, OUTLINE)
		draw_rect(tag.grow(-1), Color("#ffc83a"))
		draw_string(f, tag.position + Vector2(0, 7), "MVP", HORIZONTAL_ALIGNMENT_CENTER, 18, 8, OUTLINE)
	var mark: String = d.get("mark", "")
	if mark != "":
		var b := (pos + Vector2(r - 3, -r + 2)).round()
		draw_string_outline(f, b + Vector2(-3, 5), mark, HORIZONTAL_ALIGNMENT_CENTER, 7, 13, 3, OUTLINE)
		draw_string(f, b + Vector2(-3, 5), mark, HORIZONTAL_ALIGNMENT_CENTER, 7, 13, Color("#ffd23a") if mark == "!" else Color("#8ff07a"))


## "!" when the NPC has a quest to give, "?" when the quest can be handed in, "" otherwise.
func npc_mark(n: Npc) -> String:
	if not n.has_quest() or not is_instance_valid(map.player):
		return ""
	var q: Dictionary = n.quest
	var st := map.player.quest_state(q.id)
	if st == "":
		return "!"
	if st == Player.QUEST_ACCEPTED and map.player.quest_ready(q):
		return "?"
	return ""


## The name under the pointer (an MVP wins over what is drawn beneath it), "" when over nothing.
func marker_at(pos: Vector2) -> Dictionary:
	var best := {}
	for d in _markers:
		if pos.distance_to(d.pos) <= float(d.r) + 2.0 and (best.is_empty() or RANK[d.kind] >= RANK[best.kind]):
			best = d
	return best


func _get_tooltip(at_position: Vector2) -> String:
	var d := marker_at(at_position)
	return str(d.get("name", ""))


## True once per MVP sighting: when an MVP first comes within ALERT_TILES of the player. Returns its name or "".
const ALERT_TILES := 24
var _alerted: Dictionary = {}


func mvp_alert() -> String:
	if map == null or not is_instance_valid(map.player):
		return ""
	var near := {}
	var out := ""
	for u in map.units.get_children():
		if u is Monster and u.boss and not u.dead:
			var id := u.get_instance_id()
			if maxi(absi(u.cell.x - map.player.cell.x), absi(u.cell.y - map.player.cell.y)) <= ALERT_TILES:
				near[id] = true
				if not _alerted.has(id):
					out = "%s" % u.display_name
	_alerted = near
	return out


static func player_portrait(p: Player) -> Texture2D:
	var key := "player:%s:%s:%s:%s:%d" % [p.job, p.gender, p.hair_style, p.hair_color, p.get_instance_id() if p.has_hair_layer() else 0]
	if not _tex_cache.has(key):
		var tex: Texture2D = p.portrait_texture()
		if tex == null:
			return null
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(5, 3, 55, 55)
		_tex_cache[key] = at
	return _tex_cache[key]


static func monster_portrait(m: Monster) -> Texture2D:
	if not m.has_sprite():
		return null
	var key := "monster:%s" % m.id
	if not _tex_cache.has(key):
		var a: Dictionary = m.anims.idle
		var at := AtlasTexture.new()
		at.atlas = a.texture
		var cell := Rect2i(Vector2i.ZERO, Vector2i(a.cell))
		at.region = Rect2(cell)
		# Crop to the opaque part so a small monster still fills its round portrait.
		var img: Image = (a.texture as Texture2D).get_image()
		if img != null:
			if img.is_compressed():
				img.decompress()
			var used := img.get_region(cell).get_used_rect()
			if used.size.x > 0 and used.size.y > 0:
				var side := maxi(used.size.x, used.size.y) + 4
				var mid := used.get_center()
				at.region = Rect2(mid.x - side / 2.0, mid.y - side / 2.0, side, side).intersection(Rect2(cell))
		_tex_cache[key] = at
	return _tex_cache[key]


static func npc_portrait(id: String) -> Texture2D:
	var key := "npc:" + id
	var head := NpcDB.minimap_head(id)
	if head != null:
		return head  # A bare head from the NPC's own art or the face of its portrait, no frame.
	if not _tex_cache.has(key):
		var path: String = NpcDB.SPRITE_PATH % id
		if not ResourceLoader.exists(path):
			return null
		var tex: Texture2D = load(path)
		var k := tex.get_width() / Npc.ART_WIDTH
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(NpcDialog.HEAD_ART.position.x * k, (NpcDialog.HEAD_ART.position.y + 14.0) * k, NpcDialog.HEAD_ART.size.x * k, NpcDialog.HEAD_ART.size.x * k)
		_tex_cache[key] = at
	return _tex_cache[key]
