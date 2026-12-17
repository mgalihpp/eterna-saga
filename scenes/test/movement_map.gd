class_name MovementMap
extends Node2D
## Fase 0/1 test map: a 2D isometric tile grid with A* click-to-walk, monsters, auto attack,
## item drops and one skill. Left click a tile to walk (hold to keep walking), a monster to
## attack it, an item to pick it up. Keys: F1-F9 or 1-9 hotbar (skills and potions), F12 next hotbar set,
## Alt+A status, Alt+E bag, Alt+Q equipment, Alt+S skills (plain A, E/I, S still work), F10 save,
## Progress autosaves (see SaveGame) and loads on start.
## Dark tiles are blocked.

const TILE_SIZE := Vector2(64, 32)
## Size of the test maps; a map that is bigger or smaller sets map_size before its own _ready calls super().
const MAP_SIZE := Vector2i(30, 30)
const START_CELL := Vector2i(5, 5)
const NO_CELL := Vector2i(-1, -1)
## How close (pixels) a click must land to a monster's body to count as targeting it.
const PICK_RADIUS := 24.0
## Stopping the game from the editor kills it without a close request, so save on a timer too.
const AUTOSAVE_SEC := 15.0

const GRASS_A := Color(0.36, 0.55, 0.3)
const GRASS_B := Color(0.33, 0.51, 0.28)
const ROCK := Color(0.3, 0.28, 0.26)
const GRID_LINE := Color(0, 0, 0, 0.15)
const HOVER := Color(1, 1, 1, 0.25)
const PATH_DOT := Color(1, 1, 0.6, 0.8)
const TARGET := Color(1, 0.9, 0.2)
const ENEMY_RING := Color(1, 0.3, 0.3)
const AUTO_RING := Color("#f2c14e")

@onready var units: Node2D = $Units
@onready var player: Player = $Units/Player
@onready var hud: Hud = $HUD

## Cells of this map (MAP_SIZE unless the map says otherwise).
var map_size := MAP_SIZE
var astar := AStarGrid2D.new()
## Ground markers (boss skill warnings): above the tiles, below every unit.
var decals := Node2D.new()
## Ground tiles, drawn once (see GroundLayer).
var ground_layer := GroundLayer.new()
var feel: GameFeel
var camera_rig: CameraRig
## World rectangle on screen this frame (units off it skip their per-frame redraw).
var view_rect := Rect2(-1e6, -1e6, 2e6, 2e6)
var hover_cell := NO_CELL
var target_cell := NO_CELL
var _dragging_ground := false
## Seconds the button has been down on the ground. A tap stays on the tile that was clicked; only a real
## hold follows the pointer while the camera scrolls under it.
var _hold_sec := 0.0
const HOLD_FOLLOW_SEC := 0.4
## True after pressing the skill key with no target: the next monster click casts it.
var skill_targeting := false
var _pending_skill: Dictionary = {}


func _ready() -> void:
	astar.region = Rect2i(Vector2i.ZERO, map_size)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	decals.name = "Decals"
	add_child(decals)
	move_child(decals, units.get_index())
	_place_obstacles()
	ground_layer.map = self
	ground_layer.show_behind_parent = true
	add_child(ground_layer)
	move_child(ground_layer, 0)
	player.map = self
	player.spawn_cell = start_cell()
	player.teleport_to(player.spawn_cell)
	CharacterSession.apply_to(player)
	var loaded := SaveGame.load_into(player)
	if not player.visited_maps.has(scene_file_path):
		player.visited_maps.append(scene_file_path)
	player.step_finished.connect(_on_player_step_finished)
	player.npc_reached.connect(_on_npc_reached)
	hud.setup(self)
	GameSettings.startup(get_window())
	feel = GameFeel.new()
	add_child(feel)
	feel.setup(self)
	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	camera_rig.setup(self)
	AudioManager.enter_map(self, player)
	if not loaded:
		hud.tour.trigger("move")
	if self is WorldMap and CharacterSession.online():
		OnlineWorld.attach(self)
	var autosave := Timer.new()
	autosave.wait_time = AUTOSAVE_SEC
	autosave.autostart = true
	autosave.timeout.connect(save_game)
	add_child(autosave)


## Where the player appears on a fresh start and after dying. Maps override this.
func start_cell() -> Vector2i:
	return START_CELL


func save_game(announce := false) -> void:
	if SaveGame.write(player) and announce:
		hud.add_message("Game disimpan")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()
		if CharacterSession.online():
			(CharacterSession.net as OnlineClient).shutdown()


func cell_to_world(c: Vector2i) -> Vector2:
	return Vector2((c.x - c.y) * TILE_SIZE.x / 2.0, (c.x + c.y) * TILE_SIZE.y / 2.0)


func world_to_cell(p: Vector2) -> Vector2i:
	var fx := p.x / (TILE_SIZE.x / 2.0)
	var fy := p.y / (TILE_SIZE.y / 2.0)
	return Vector2i(roundi((fx + fy) / 2.0), roundi((fy - fx) / 2.0))


func is_walkable(c: Vector2i) -> bool:
	return astar.is_in_boundsv(c) and not astar.is_point_solid(c)


func find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	if not is_walkable(to):
		return []
	return astar.get_id_path(from, to)


func add_unit(u: Unit, at: Vector2i) -> void:
	u.map = self
	units.add_child(u)
	u.teleport_to(at)


## Places an NPC from npcs.json on its tile. The tile is blocked, so nothing walks onto it.
## Friends standing on the map (stand-ins for party members).
func allies() -> Array[Ally]:
	var out: Array[Ally] = []
	for u in units.get_children():
		if u is Ally and not (u as Ally).dead:
			out.append(u)
	return out


func ally_at(world_pos: Vector2) -> Ally:
	for a in allies():
		if a.picked(world_pos) or a.cell == world_to_cell(world_pos):
			return a
	return null


func add_ally(job: String, weapon: String, at: Vector2i) -> Ally:
	var a := Ally.new()
	a.job = job
	a.weapon_type = weapon
	add_unit(a, at)
	a.learn_all_of_job()
	return a


## Wall effects of the ground skills: true when one swallows this blow.
func zone_blocks(attacker: Unit, defender: Unit, kind: String) -> bool:
	return SkillZones.blocks(self, attacker, defender, kind)


## A monster that is not part of a spawner: it still pays EXP and drops when it dies.
func spawn_monster(id: String, at: Vector2i) -> Monster:
	var m := MonsterSpawner.make(id)
	m.home = at
	add_unit(m, at)
	m.died.connect(_on_loose_monster_died)
	return m


func _on_loose_monster_died(unit: Unit) -> void:
	var m := unit as Monster
	player.gain_exp(m.base_exp, m.job_exp)
	for drop in m.drops:
		if randf() * 100.0 < drop[1]:
			drop_item(drop[0], m.cell, drop[2])


func add_npc(npc_id: String) -> Npc:
	var npc := Npc.new()
	npc.setup(npc_id, NpcDB.placed(npc_id, scene_file_path), self)
	units.add_child(npc)
	astar.set_point_solid(npc.cell)
	return npc


## NPC under the cursor: one whose body or tile the click lands on, the nearest if several.
func npc_at(world_pos: Vector2) -> Npc:
	var best: Npc = null
	var best_d := INF
	for u in units.get_children():
		var n := u as Npc
		if n == null or not n.hit(world_pos, self):
			continue
		var d := n.to_local(world_pos).distance_to(n.pick_offset())
		if d < best_d:
			best_d = d
			best = n
	return best


func _on_npc_reached(npc: Npc) -> void:
	hud.open_npc(npc)


func add_decal(cells: Array[Vector2i], color: Color, sec: float, style: String, origin := Vector2.ZERO, dir := Vector2i.ZERO) -> GroundDecal:
	var d := GroundDecal.new()
	d.map = self
	d.cells = cells.duplicate()
	d.color = color
	d.duration = sec
	d.style = style
	d.origin = origin
	d.dir = dir
	decals.add_child(d)
	return d


## Plays a skill effect sheet (assets/skills/fx) at a world position.
## `life` ends a looping effect after that many seconds; `to` is where a projectile flies.
func add_skill_fx(fx_id: String, at: Vector2, facing := 0, life := 0.0, to := Vector2.ZERO) -> SkillFx:
	var fx := SkillFx.new()
	fx.setup(fx_id, at, facing, life, to)
	fx.visible = GameSettings.skill_fx
	_glow(fx)
	units.add_child(fx)
	return fx


## Light bloom on a skill effect: additive blending and a slight overbright.
func _glow(fx: CanvasItem) -> void:
	if GameSettings.bloom:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		fx.material = m
		fx.modulate = Color(1.1, 1.1, 1.1)


## A looping effect stretched between two units (Vigil Tether rope, Lockstep chain).
func add_skill_beam(fx_id: String, a: Unit, b: Unit, life := 0.0, reach_tiles := 0.0, base := Color.WHITE) -> SkillFx:
	var fx := SkillFx.new()
	fx.setup_beam(fx_id, a, b, life, reach_tiles, base)
	fx.visible = GameSettings.skill_fx
	_glow(fx)
	units.add_child(fx)
	return fx


## Paints a skill's ground area (the "decal" block of the skill data) under the units.
func add_skill_decal(decal: Dictionary, at: Vector2, screen_dir: Vector2, sec: float) -> SkillDecal:
	var d := SkillDecal.new()
	d.setup(decal, at, screen_dir, sec)
	d.visible = GameSettings.skill_fx
	decals.add_child(d)
	return d


func spawn_text(at: Vector2, text: String, color := Color.WHITE, size_scale := 1.0, kind := "") -> FloatingText:
	var t := FloatingText.new()
	t.text = text
	t.color = color
	t.size_scale = size_scale
	t.kind = kind
	t.position = at
	add_child(t)
	if camera_rig != null:
		camera_rig.billboard(t)
	return t


## Drops an item on the given tile, or a free tile next to it if that one already has loot.
func drop_item(id: String, near: Vector2i, amount := 1) -> GroundItem:
	var at := near
	var taken := {}
	for u in units.get_children():
		if u is GroundItem:
			taken[(u as GroundItem).cell] = true
	if taken.has(at):
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			if is_walkable(near + d) and not taken.has(near + d):
				at = near + d
				break
	var item := GroundItem.new()
	item.map = self
	item.item_id = id
	item.amount = amount
	item.cell = at
	item.position = cell_to_world(at)
	units.add_child(item)
	AudioManager.play_at("ui_item_drop", item.position)
	return item


func item_at(world_pos: Vector2) -> GroundItem:
	var clicked := world_to_cell(world_pos)
	for u in units.get_children():
		var it := u as GroundItem
		if it != null and (it.cell == clicked or world_pos.distance_to(it.position + Vector2(0, -2)) < 12.0):
			return it
	return null


## The skill waiting for its target click (only meaningful while skill_targeting).
func pending_skill() -> Dictionary:
	return _pending_skill


## Skill key / hotbar: enemy skills cast on the current target or wait for a monster click, ground
## skills wait for a ground click, every other skill starts at once. Rules that block it say why.
func request_skill(id: String) -> void:
	var skill := player.skill_cast(id)
	if skill.is_empty():
		hud.add_message("%s belum dipelajari (buka Skill, S)" % SkillDB.get_skill(id).name)
		return
	var why := player.caster.blocker(id)
	if why != "":
		hud.add_message(why)
		return
	if skill.target == "ground":
		_pending_skill = skill
		skill_targeting = true
	elif skill.target == "ally" and player.ally_target == null and not (skill.id in ["tp_hallowed_shelter", "or_murmured_hastening", "tp_vigil_tether"]):
		player.use_skill(skill)
	elif skill.target == "ally" and player.ally_target == null:
		hud.add_message("%s butuh kawan: klik kawan dulu" % skill.name)
	elif not player.use_skill(skill):
		if skill.target == "enemy":
			_pending_skill = skill
			skill_targeting = true


## Monster under the cursor: the body the click lands closest to (relative to that body's
## size, so a big boss is easy to click), or one standing on the clicked tile.
func monster_at(world_pos: Vector2) -> Monster:
	var best: Monster = null
	var best_d := 1.0
	var clicked := world_to_cell(world_pos)
	for u in units.get_children():
		var m := u as Monster
		if m == null or m.dead:
			continue
		var d := m.to_local(world_pos).distance_to(m.pick_offset()) / m.pick_radius()
		if m.cell == clicked:
			d = minf(d, 0.999)
		if d < best_d:
			best_d = d
			best = m
	return best


func _place_obstacles() -> void:
	# A wall with a gap, an L-shape and a few rocks, to make A* visible.
	for y in range(2, 20):
		if y != 11:
			astar.set_point_solid(Vector2i(12, y))
	for x in range(16, 26):
		astar.set_point_solid(Vector2i(x, 18))
	for y in range(12, 18):
		astar.set_point_solid(Vector2i(16, y))
	for c: Vector2i in [Vector2i(8, 9), Vector2i(3, 14), Vector2i(20, 6), Vector2i(21, 6), Vector2i(7, 24)]:
		astar.set_point_solid(c)


func _auto_manual() -> void:
	if hud != null and hud.auto != null:
		hud.auto.manual_input()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.alt_pressed:
			match key.keycode:
				KEY_A: hud.toggle_status()
				KEY_E: hud.toggle_inventory()
				KEY_Q: hud.toggle_equipment()
				KEY_S: hud.toggle_skills()
				KEY_U: hud.toggle_quest()
				KEY_Z: hud.show_party()
				KEY_M: hud.toggle_world_map()
			return
		if key.ctrl_pressed and key.keycode == KEY_QUOTELEFT:
			hud.toggle_minimap()
			return
		# Ctrl+A turns Auto Serang on or off; Ctrl+Shift+A opens its window.
		if key.ctrl_pressed and key.keycode == KEY_A and hud != null and hud.auto != null:
			if key.shift_pressed:
				hud.toggle_auto_window()
			else:
				hud.auto.toggle()
			return
		if key.keycode in [KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9] or (key.keycode >= KEY_1 and key.keycode <= KEY_9 and not key.ctrl_pressed):
			_auto_manual()
		if hud.npc_dialog().is_open() and key.keycode >= KEY_1 and key.keycode <= KEY_9 and hud.npc_dialog().pick(key.keycode - KEY_0):
			return
		match key.keycode:
			KEY_F1: hud.hotbar_use(0)
			KEY_F2: hud.hotbar_use(1)
			KEY_F3: hud.hotbar_use(2)
			KEY_F4: hud.hotbar_use(3)
			KEY_F5: hud.hotbar_use(4)
			KEY_F6: hud.hotbar_use(5)
			KEY_F7: hud.hotbar_use(6)
			KEY_F8: hud.hotbar_use(7)
			KEY_F9: hud.hotbar_use(8)
			KEY_F12: hud.next_hotbar_set()
			KEY_F11: hud._toggle_fullscreen()
			KEY_ENTER, KEY_KP_ENTER: hud.focus_chat()
			KEY_F10: save_game(true)
			KEY_1: hud.hotbar_use(0)
			KEY_2: hud.hotbar_use(1)
			KEY_3: hud.hotbar_use(2)
			KEY_4: hud.hotbar_use(3)
			KEY_5: hud.hotbar_use(4)
			KEY_6: hud.hotbar_use(5)
			KEY_7: hud.hotbar_use(6)
			KEY_8: hud.hotbar_use(7)
			KEY_9: hud.hotbar_use(8)
			KEY_A: hud.toggle_status()
			KEY_S: hud.toggle_skills()
			KEY_E, KEY_I: hud.toggle_inventory()
			KEY_ESCAPE:
				if skill_targeting:
					skill_targeting = false
				else:
					hud.escape()
		return
	if not event is InputEventMouse:
		return
	# A click on a window or panel belongs to the UI, whatever Control did or did not swallow it.
	if hud != null and hud.over_ui((event as InputEventMouse).position):
		if event is InputEventMouseButton and not (event as InputEventMouseButton).pressed:
			_dragging_ground = false
		return
	# Map the event's own screen position into map space (not the OS cursor),
	# so injected/test input lands where it says.
	var mouse: Vector2 = (make_input_local(event) as InputEventMouse).position
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		skill_targeting = false
		return
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_dragging_ground = false
		if not mb.pressed:
			return
		# A click of the player's own pauses Auto Serang for a moment.
		_auto_manual()
		var m := monster_at(mouse)
		var it := item_at(mouse)
		var npc := npc_at(mouse)
		var friend := ally_at(mouse)
		if friend != null and m == null:
			target_cell = NO_CELL
			player.ally_target = friend
			if skill_targeting and _pending_skill.target == "ally":
				player.use_skill(_pending_skill)
			else:
				hud.add_message("Kawan dipilih: %s" % friend.display_name)
		elif skill_targeting and _pending_skill.target == "ground":
			target_cell = NO_CELL
			player.use_skill(_pending_skill, m.cell if m != null else world_to_cell(mouse))
		elif m != null:
			target_cell = NO_CELL
			player.attack(m)
			if skill_targeting:
				player.use_skill(_pending_skill)
			elif hud != null and hud.auto != null:
				hud.auto.focus_on(m)
		elif npc != null and not skill_targeting:
			target_cell = NO_CELL
			player.talk_to(npc)
		elif it != null and not skill_targeting:
			target_cell = it.cell
			player.pickup(it)
		elif not skill_targeting:
			_dragging_ground = true
			_hold_sec = 0.0
			_walk_to(world_to_cell(mouse))
		skill_targeting = false
	elif event is InputEventMouseMotion and _dragging_ground and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		_walk_to(world_to_cell(mouse))


## Map position under the pointer. Tests set pointer_override (Vector2.INF = off) to stand in for a camera scroll.
var pointer_override := Vector2.INF


func pointer_world() -> Vector2:
	return get_global_mouse_position() if pointer_override == Vector2.INF else pointer_override


func _walk_to(goal: Vector2i) -> void:
	if goal == target_cell and player.target == null:
		return
	# Path starts at player.cell, which is the tile the player is stepping into right now,
	# so a new click mid-step finishes that step first, like RO.
	if player.move_to(goal):
		target_cell = goal


func _on_player_step_finished(c: Vector2i) -> void:
	if c == target_cell and player.path.is_empty():
		target_cell = NO_CELL


## True where monsters neither spawn nor chase the player (the arrival area of a field, the whole of a town). Maps override.
func is_safe(_c: Vector2i) -> bool:
	return false


## Colour grade of this map, multiplied over the day-night tint (maps override).
func color_grade() -> Color:
	return Color.WHITE


func _process(delta: float) -> void:
	hover_cell = world_to_cell(pointer_world())
	view_rect = get_canvas_transform().affine_inverse() * get_viewport_rect()
	# Holding the button keeps walking toward the tile under the pointer, also while the camera
	# scrolls under a pointer that is not moving (mouse motion alone would leave the old goal).
	if _dragging_ground:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or (hud != null and hud.over_ui(get_viewport().get_mouse_position())):
			_dragging_ground = false
		else:
			_hold_sec += delta
			if _hold_sec >= HOLD_FOLLOW_SEC:
				_walk_to(hover_cell)
	queue_redraw()


func _diamond(c: Vector2i, inset := 0.0) -> PackedVector2Array:
	var center := cell_to_world(c)
	var hw := TILE_SIZE.x / 2.0 - inset * 2.0
	var hh := TILE_SIZE.y / 2.0 - inset
	return PackedVector2Array([center + Vector2(0, -hh), center + Vector2(hw, 0), center + Vector2(0, hh), center + Vector2(-hw, 0)])


func _outline(c: Vector2i, inset: float, color: Color, width: float) -> void:
	var t := _diamond(c, inset)
	t.append(t[0])
	draw_polyline(t, color, width)


func _draw() -> void:
	# The camera moves after _process: read the pointer again so the highlight is the tile that is really under it.
	hover_cell = world_to_cell(pointer_world())
	if is_walkable(hover_cell):
		draw_colored_polygon(_diamond(hover_cell), HOVER)
	for c in player.path:
		draw_circle(cell_to_world(c), 3.0, PATH_DOT)
	if target_cell != NO_CELL:
		_outline(target_cell, 3.0, TARGET, 2.0)
	if player.is_alive_target(player.target):
		# The target Auto Serang picked gets the gold ring.
		var by_auto := hud != null and hud.auto != null and hud.auto.is_running() and hud.auto.target == player.target
		_outline(player.target.cell, 2.0, AUTO_RING if by_auto else ENEMY_RING, 2.5)


## Flat colored tiles with a grid; dark tiles are blocked. Maps with real ground art override this.
func paint_ground(canvas: CanvasItem) -> void:
	for y in map_size.y:
		for x in map_size.x:
			var c := Vector2i(x, y)
			var poly := _diamond(c)
			if astar.is_point_solid(c):
				canvas.draw_colored_polygon(poly, ROCK)
			else:
				canvas.draw_colored_polygon(poly, GRASS_A if (x + y) % 2 == 0 else GRASS_B)
			poly.append(poly[0])
			canvas.draw_polyline(poly, GRID_LINE, 1.0)
