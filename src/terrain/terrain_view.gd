class_name TerrainView
extends Node2D
## Presentation + collision derived from a TerrainGrid. Only chunks touched by
## an edit are redrawn and only chunks whose solidity changed rebuild physics.

const C := 16
const CHUNK := TerrainGrid.CHUNK
const SHADE := [1.0, 0.88, 0.79, 0.72]
const ORE_ROW := {1: 0, 2: 1, 3: 2, 4: 3}

var grid: TerrainGrid
var glow_parent: Node2D            # node inside the additive glow layer
var chunks: Dictionary = {}        # Vector2i -> TerrainChunk
var glow_chunks: Dictionary = {}   # Vector2i -> GlowChunk
var back_chunks: Dictionary = {}   # Vector2i -> BackChunk (tunnel back-walls + decor)
## Cells in this rect still collide but are not drawn (the outpost building draws its own walls and floor).
var hide_rect := Rect2i()
var lip_chunks: Dictionary = {}    # Vector2i -> LipChunk (floor edges in front of entities)
var bodies: Dictionary = {}        # Vector2i -> RID
var platform_bodies: Dictionary = {} # (chunk x, world row) -> one-way-only RID
var shapes: Dictionary = {}        # rock and one-way platform RIDs
var _sand_shapes: Dictionary = {}  # trailing shapes on each rock body
var _col_dirty: Dictionary = {}    # true for material edits, false for sand alone
var redraw_count := 0              # telemetry for tests
var collision_rebuilds := 0

var tex_atlas: Texture2D
var tex_cracks: Texture2D
var tex_back: Texture2D
var tex_ore: Texture2D
var tex_gas: Texture2D
var tex_props: Texture2D
var tex_glow: Texture2D
var tex_alloy_glow: Texture2D
var props_meta: Dictionary = {}
var glow_material: ShaderMaterial


func setup(g: TerrainGrid, glow_node: Node2D) -> void:
	grid = g
	glow_parent = glow_node
	tex_atlas = load("res://assets/gen/terrain_atlas.png")
	tex_cracks = load("res://assets/gen/cracks.png")
	tex_back = load("res://assets/gen/backwalls.png")
	tex_ore = load("res://assets/gen/ore_overlay.png")
	tex_gas = load("res://assets/gen/gas_sac.png")
	tex_props = load("res://assets/gen/props.png")
	tex_glow = load("res://assets/gen/glow.png")
	tex_alloy_glow = load("res://assets/gen/alloy_glow.png")
	props_meta = SpriteDB.props()
	glow_material = ShaderMaterial.new()
	glow_material.shader = load("res://src/fx/glow_pulse.gdshader")
	grid.cell_changed.connect(_on_cell_changed)
	for cy in grid.chunks_h:
		for cx in grid.chunks_w:
			var key := Vector2i(cx, cy)
			var ch := TerrainChunk.new()
			ch.view = self
			ch.key = key
			ch.position = Vector2(cx * CHUNK * C, cy * CHUNK * C)
			add_child(ch)
			chunks[key] = ch
			var gc := GlowChunk.new()
			gc.view = self
			gc.key = key
			gc.position = ch.position
			gc.material = glow_material
			glow_parent.add_child(gc)
			glow_chunks[key] = gc
			_col_dirty[key] = true
	# back-walls and decor sit behind the water layer (z -10); solid rock in front
	for key in chunks.keys():
		var bc := BackChunk.new()
		bc.view = self
		bc.key = key
		bc.position = chunks[key].position
		bc.z_index = -10
		add_child(bc)
		back_chunks[key] = bc
		var lc := LipChunk.new()
		lc.view = self
		lc.key = key
		lc.position = chunks[key].position
		lc.z_index = Balance.GROUND_LIP_Z
		add_child(lc)
		lip_chunks[key] = lc
	grid.take_dirty()
	grid.take_water_dirty()
	_flush_collision()


func _exit_tree() -> void:
	for key in bodies.keys():
		_free_body(key)


func _free_body(key: Vector2i) -> void:
	for y in range(key.y * CHUNK, mini((key.y + 1) * CHUNK, grid.h)):
		var pk := Vector2i(key.x, y)
		if platform_bodies.has(pk):
			PhysicsServer2D.free_rid(platform_bodies[pk])
			platform_bodies.erase(pk)
	if _sand_shapes.has(key):
		for s in _sand_shapes[key]:
			PhysicsServer2D.free_rid(s)
		_sand_shapes.erase(key)
	if shapes.has(key):
		for s in shapes[key]:
			PhysicsServer2D.free_rid(s)
		shapes.erase(key)
	if bodies.has(key):
		PhysicsServer2D.free_rid(bodies[key])
		bodies.erase(key)


func _on_cell_changed(x: int, y: int, _old: int, _new: int) -> void:
	_col_dirty[Vector2i(x / CHUNK, y / CHUNK)] = true


var _sand_col_t := 0.0


func _physics_process(delta: float) -> void:
	# sand settles every step; its collision is rebuilt at most SAND_COLLISION_HZ
	_sand_col_t -= delta
	if _sand_col_t <= 0.0:
		_sand_col_t = 1.0 / Balance.SAND_COLLISION_HZ
		for key in grid.take_sand_col_dirty():
			# A material change in the same tick always takes priority.
			if not _col_dirty.has(key):
				_col_dirty[key] = false
	_flush_collision()


func _process(_delta: float) -> void:
	for key in grid.take_dirty():
		if chunks.has(key):
			chunks[key].queue_redraw()
			glow_chunks[key].queue_redraw()
			back_chunks[key].queue_redraw()
			lip_chunks[key].queue_redraw()
			redraw_count += 1
	grid.take_water_dirty()   # water is drawn by WaterRenderer every frame


func _flush_collision() -> void:
	if _col_dirty.is_empty():
		return
	var start := Time.get_ticks_usec() if Perf.active else 0
	for key: Vector2i in _col_dirty:
		collision_rebuilds += 1
		if _col_dirty[key]:
			_rebuild_collision(key)
		else:
			_replace_sand(key)
	_col_dirty.clear()
	if Perf.active:
		Perf.add_time("collision", Time.get_ticks_usec() - start)


func _replace_sand(key: Vector2i) -> void:
	# Solid rectangles precede all sand chains on this body. Pop from
	# the end so indices of surviving shapes and platform RIDs stay put.
	var body: RID = bodies[key]
	var old: Array = _sand_shapes[key]
	var count := PhysicsServer2D.body_get_shape_count(body)
	while not old.is_empty():
		count -= 1
		PhysicsServer2D.body_remove_shape(body, count)
		PhysicsServer2D.free_rid(old.pop_back())
	_append_sand(key, body, old)


func _rebuild_collision(key: Vector2i) -> void:
	var space := get_world_2d().space
	if not bodies.has(key):
		var b := PhysicsServer2D.body_create()
		PhysicsServer2D.body_set_mode(b, PhysicsServer2D.BODY_MODE_STATIC)
		PhysicsServer2D.body_set_space(b, space)
		PhysicsServer2D.body_set_collision_layer(b, 1)
		PhysicsServer2D.body_set_collision_mask(b, 0)
		PhysicsServer2D.body_attach_object_instance_id(b, get_instance_id())
		bodies[key] = b
		shapes[key] = []
		_sand_shapes[key] = []
	var body: RID = bodies[key]
	PhysicsServer2D.body_clear_shapes(body)
	for y in range(key.y * CHUNK, mini((key.y + 1) * CHUNK, grid.h)):
		var pk := Vector2i(key.x, y)
		if platform_bodies.has(pk):
			PhysicsServer2D.body_clear_shapes(platform_bodies[pk])
	for s in shapes[key]:
		PhysicsServer2D.free_rid(s)
	for s in _sand_shapes[key]:
		PhysicsServer2D.free_rid(s)
	_sand_shapes[key].clear()
	var new_shapes: Array = []
	var materials := grid.mat
	var width := grid.w
	var x0 := key.x * CHUNK
	var y0 := key.y * CHUNK
	var x1 := mini(x0 + CHUNK, grid.w)
	var y1 := mini(y0 + CHUNK, grid.h)
	# Greedy rectangles: horizontal runs, then merge identical runs downward.
	var open_runs: Dictionary = {}   # Vector2i(start,end) -> [y_start, height]
	var rects: Array = []
	for y in range(y0, y1 + 1):
		var runs: Dictionary = {}
		if y < y1:
			var x := x0
			while x < x1:
				if Cell.is_solid(materials[y * width + x]):
					var s := x
					while x < x1 and Cell.is_solid(materials[y * width + x]):
						x += 1
					runs[Vector2i(s, x)] = true
				else:
					x += 1
		for r in open_runs.keys():
			if runs.has(r):
				open_runs[r][1] += 1
				runs.erase(r)
			else:
				rects.append([r.x, open_runs[r][0], r.y - r.x, open_runs[r][1]])
				open_runs.erase(r)
		for r in runs.keys():
			open_runs[r] = [y, 1]
	for r in rects:
		var sh := PhysicsServer2D.rectangle_shape_create()
		PhysicsServer2D.shape_set_data(sh, Vector2(r[2] * C * 0.5, r[3] * C * 0.5))
		var t := Transform2D(0.0, Vector2((r[0] + r[2] * 0.5) * C, (r[1] + r[3] * 0.5) * C))
		PhysicsServer2D.body_add_shape(body, sh, t)
		new_shapes.append(sh)
	_append_sand(key, body, _sand_shapes[key])
	# one-way platforms (thin top slab)
	for y in range(y0, y1):
		var platform_idx := 0
		for x in range(x0, x1):
			if materials[y * width + x] == Cell.PLATFORM:
				var pk := Vector2i(key.x, y)
				if not platform_bodies.has(pk):
					var pb := PhysicsServer2D.body_create()
					PhysicsServer2D.body_set_mode(pb, PhysicsServer2D.BODY_MODE_STATIC)
					PhysicsServer2D.body_set_space(pb, space)
					PhysicsServer2D.body_set_collision_layer(pb, 1)
					PhysicsServer2D.body_set_collision_mask(pb, 0)
					PhysicsServer2D.body_attach_object_instance_id(pb, get_instance_id())
					platform_bodies[pk] = pb
				var platform_body: RID = platform_bodies[pk]
				var sh2 := PhysicsServer2D.rectangle_shape_create()
				PhysicsServer2D.shape_set_data(sh2, Vector2(C * 0.5, 3))
				PhysicsServer2D.body_add_shape(platform_body, sh2, Transform2D(0.0, Vector2((x + 0.5) * C, y * C + 3)))
				PhysicsServer2D.body_set_shape_as_one_way_collision(platform_body, platform_idx, true, 4.0)
				new_shapes.append(sh2)
				platform_idx += 1
	shapes[key] = new_shapes


func _append_sand(key: Vector2i, body: RID, sand_shapes: Array) -> void:
	var x0 := key.x * CHUNK
	var y0 := key.y * CHUNK
	var width := grid.w
	var x1 := mini(x0 + CHUNK, width)
	var y1 := mini(y0 + CHUNK, grid.h)
	var sand := grid.sand
	# sand piles: one continuous surface line per run of sand along a row
	# (a chain of segments, so nothing catches on seams between pieces)
	for y in range(y0, y1):
		var pts := PackedVector2Array()
		var row := y * width
		for x in range(x0, x1 + 1):
			# A foot can extend one column into this chunk. Check both
			# neighbours in world coordinates, including across a seam.
			var i := row + x
			var nearby := x < x1 and (sand[i] > 0 or (x > 0 and sand[i - 1] > 0)
				or (x + 1 < width and sand[i + 1] > 0))
			var on := nearby and has_sand_shape(x, y) and _sand_floor(x, y)
			if on:
				for k in 4:
					pts.append(Vector2(x * C + k * 4.0, sand_top(x, y, k * 4.0)))
			if (not on or x == x1 - 1) and pts.size() > 0:
				var last := x if not on else x + 1
				pts.append(Vector2(last * C, sand_top(last - 1, y, C)))
				if pts.size() >= 2:
					var segs := PackedVector2Array()
					for k in pts.size() - 1:
						segs.append(pts[k])
						segs.append(pts[k + 1])
					var cs := PhysicsServer2D.concave_polygon_shape_create()
					PhysicsServer2D.shape_set_data(cs, segs)
					PhysicsServer2D.body_add_shape(body, cs, Transform2D.IDENTITY)
					sand_shapes.append(cs)
				pts = PackedVector2Array()


func platform_row_bodies(body: RID) -> Array[RID]:
	var result: Array[RID] = []
	var row_key: Variant = platform_bodies.find_key(body)
	if row_key == null:
		return result
	# A character straddling a chunk seam may report only one supporting RID.
	# Ignore the whole touched row, while lower rows and rock still collide.
	for key in platform_bodies:
		if key.y == row_key.y:
			result.append(platform_bodies[key])
	return result


func shape_count(key: Vector2i) -> int:
	return shapes.get(key, []).size() + _sand_shapes.get(key, []).size()


# ---------------------------------------------------------------------------
# Drawing helpers used by chunks
# ---------------------------------------------------------------------------
const ATLAS_COLS := 8   # terrain_atlas.png is 8 x 4 blocks (see tools/assetgen/gen_tiles.py)


func block_index(m: int, s: int) -> int:
	if s == Balance.Z_FIRST:
		# the sixth biome was added after the atlas order was fixed: slots 21-25
		match m:
			Cell.SOFT, Cell.GAS:
				return 21
			Cell.HARD, Cell.CRACKED:
				return 22
			Cell.LOOSE:
				return 23
			Cell.BEDROCK:
				return 24
			Cell.ALLOY:
				return 25
		return 21
	match m:
		Cell.SOFT, Cell.GAS:
			return s * 3
		Cell.HARD, Cell.CRACKED:
			return s * 3 + 1
		Cell.LOOSE:
			return s * 3 + 2
		Cell.BEDROCK:
			return 15 + s
		Cell.ALLOY:
			return 20
	return 0


func tile_rect(m: int, s: int, mask: int, x: int, y: int) -> Rect2:
	var bi := block_index(m, s)
	var var_i := (x % 4) + (y % 4) * 4
	var t := mask * 16 + var_i
	return Rect2((bi % ATLAS_COLS) * 256 + (t % 16) * C, (bi / ATLAS_COLS) * 256 + (t / 16) * C, C, C)


## Sand piles. A cell holds 0..SAND_MAX px of settled sand. Its surface is
## drawn and collides as a smooth curve between neighbouring cell centres
## (so a pile rises from bare floor and rounds over at the top), with a pixel
## of grain noise, and it sits on the visible ground line of the rock below
## (the same sink the feet use) so it never floats.

## Settled height used for the surface curve: -1 for rock (a wall), 0 for no
## settled sand (empty, or sand still falling), 16 under stacked sand.
func _sand_h(x: int, y: int) -> float:
	if not grid.in_bounds(x, y) or grid.is_solid(x, y):
		return -1.0
	var s := grid.get_sand(x, y)
	if s <= 0 or not _sand_floor(x, y):
		return 0.0
	if grid.get_sand(x, y - 1) > 0:
		return float(Balance.SAND_MAX)
	return float(s)


func _sand_floor(x: int, y: int) -> bool:
	return grid.is_solid(x, y + 1) or grid.get_sand(x, y + 1) >= Balance.SAND_MAX


## Height of the pile surface at pixel column fx (0..16) of cell (x, y).
func sand_height(x: int, y: int, fx: float) -> float:
	var h0 := maxf(0.0, _sand_h(x, y))
	var other: float
	var u: float
	if fx < C * 0.5:
		other = _sand_h(x - 1, y)
		u = (C * 0.5 - fx) / C          # 0 at the centre .. 0.5 at the edge
	else:
		other = _sand_h(x + 1, y)
		u = (fx - C * 0.5) / C
	if other < 0.0:
		other = h0                       # against rock: keep the height
	return lerpf(h0, other, smoothstep(0.0, 1.0, u))


## The pile's surface y at column fx (world px). The rough ground below only
## matters at a pile's thin feet; under thicker sand the top is smooth.
func sand_top(x: int, y: int, fx: float) -> float:
	var h := sand_height(x, y, fx)
	# The sink weight is exactly zero above the thin edge. In particular
	# there is no reason to recurse down a stack of full cells.
	if h >= 4.0:
		return (y + 1) * C - h
	var sink := sand_base(x, y, fx) - (y + 1) * C
	return (y + 1) * C - h + sink * clampf(1.0 - h / 4.0, 0.0, 1.0)


## Where the pile's base sits at column fx: the cell's floor, lowered onto the
## visible ground of the rock below it, or onto the surface of the sand below
## (a full cell's top dips toward a lower neighbour; without this, a taller
## pile's next row would start as a little ledge you walk into).
func sand_base(x: int, y: int, fx: float) -> float:
	var b := (y + 1) * C
	if grid.is_solid(x, y + 1):
		b += float(surface_depth(x * C + clampf(fx, 0.0, C - 1.0), y + 1))
	elif grid.get_sand(x, y + 1) > 0:
		b = maxf(b, sand_top(x, y + 1, fx))
	return b


## Does this cell draw or collide as sand (a pile, a pile's foot beside it,
## or sand still falling)?
func has_sand_shape(x: int, y: int) -> bool:
	if grid.is_solid(x, y):
		return false
	if grid.get_sand(x, y) > 0:
		return true
	return _sand_floor(x, y) and (_sand_h(x - 1, y) > 0.0 or _sand_h(x + 1, y) > 0.0)


func draw_sand(ci: CanvasItem, x: int, y: int, p: Vector2) -> void:
	var st := maxi(0, grid.get_stratum(x, y))
	var base := Cell.debris_color(Cell.SOFT, st).lightened(0.12)
	var top := base.lightened(0.28)
	var dark := base.darkened(0.28)
	if not _sand_floor(x, y):
		# still falling: a loose scatter of grains, not a block
		var n := grid.get_sand(x, y) / 2 + 1
		var hs := TerrainView.hash2(x, y) + int(Time.get_ticks_msec() / 90)
		for k in n:
			var gx := float((hs >> (k % 8)) % 15)
			var gy := float(((hs >> ((k + 3) % 9)) + k * 7) % 15)
			ci.draw_rect(Rect2(p.x + gx, p.y + gy, 1 + (k % 2), 1 + (k % 2)), base if k % 3 else dark)
		return
	var wy := y * int(C)
	var stacked := grid.get_sand(x, y - 1) > 0     # more sand on top: no surface here
	for fx in int(C):
		var wx := x * int(C) + fx
		var h := sand_height(x, y, fx + 0.5)
		if h < 0.6:
			continue
		var hs2 := TerrainView.hash2(wx, wy)
		# a little grain noise along the surface, in 2-px clumps
		var hn := h
		if h > 2.5 and not stacked:
			hn += (float(TerrainView.hash2(wx / 2, wy) % 3) - 1.0) * 0.55
		var b := sand_base(x, y, fx)
		var sink := b - (y + 1) * C
		var t := roundf((y + 1) * C - hn + sink * clampf(1.0 - hn / 4.0, 0.0, 1.0))
		var bl := roundf(b)
		ci.draw_rect(Rect2(p.x + fx, p.y + t - wy, 1, bl - t), base)
		if not stacked:
			ci.draw_rect(Rect2(p.x + fx, p.y + t - wy, 1, 1), top)
		# grains and the odd pebble inside the pile
		if bl - t > 3.0:
			var gy := t + 2.0 + float((hs2 >> 3) % int(maxf(1.0, bl - t - 2.0)))
			ci.draw_rect(Rect2(p.x + fx, p.y + gy - wy, 1, 1), dark)
			if (hs2 >> 6) % 7 == 0 and fx < int(C) - 1:
				ci.draw_rect(Rect2(p.x + fx, p.y + gy - wy - 1.0, 2, 2), dark.darkened(0.15))
			if (hs2 >> 9) % 5 == 0:
				ci.draw_rect(Rect2(p.x + fx, p.y + t - wy + 1.0, 1, 1), top.darkened(0.1))


## Sand surface heights at the left edge, middle and right edge of a cell
## (kept for tests and older callers).
func sand_profile(x: int, y: int) -> Vector3:
	return Vector3(sand_height(x, y, 0.0), sand_height(x, y, C * 0.5), sand_height(x, y, C))


## How far below the top of its cell the drawn surface sits at world x, in
## pixels, for an exposed solid cell in row `cy` (0 when the cell is not an
## exposed top). The tiles' top edges are rough and rounded at the corners;
## the player uses this to plant its feet on the rock you can see. Read from
## the atlas image itself, so it always matches the art.
var _atlas_img: Image
var _depth_cache: Dictionary = {}


func surface_depth(wx: float, cy: int) -> int:
	var x := int(floor(wx / C))
	if not grid.in_bounds(x, cy) or not grid.is_solid(x, cy) or grid.is_solid(x, cy - 1):
		return 0
	var m := grid.get_mat(x, cy)
	var r := tile_rect(m, grid.get_stratum(x, cy), grid.edge_mask(x, cy), x, cy)
	var col := clampi(int(wx) - x * int(C), 0, int(C) - 1)
	var key := Vector2i(int(r.position.x) + col, int(r.position.y))
	if _depth_cache.has(key):
		return _depth_cache[key]
	if _atlas_img == null:
		_atlas_img = tex_atlas.get_image()
		if _atlas_img == null:
			return 0
		if _atlas_img.is_compressed():
			_atlas_img.decompress()
	var d := 0
	while d < int(C) - 1 and _atlas_img.get_pixel(key.x, key.y + d).a < 0.5:
		d += 1
	# the first solid row is a near-black outline that vanishes against the
	# dark cave behind it; the ground you see starts below it. Feet stand ON
	# the outline row, so the boot's own outline overlaps it.
	var px := _atlas_img.get_pixel(key.x, key.y + d)
	if px.get_luminance() < 0.25 and d < int(C) - 2:
		d += 1
	_depth_cache[key] = d
	return d


func prop_rect(n: String) -> Rect2:
	var r: Array = props_meta.get(n, [0, 0, 1, 1])
	return Rect2(r[0], r[1], r[2], r[3])


static func hash2(x: int, y: int) -> int:
	var hsh := x * 374761393 + y * 668265263
	hsh = (hsh ^ (hsh >> 13)) * 1274126177
	return absi(hsh ^ (hsh >> 16))


class TerrainChunk extends Node2D:
	var view: TerrainView
	var key: Vector2i

	func _draw() -> void:
		var g := view.grid
		var x0 := key.x * CHUNK
		var y0 := key.y * CHUNK
		var cracked_tex := view.tex_cracks
		var sand_cells: Array = []        # drawn after the rock, so piles cover its top edge
		# Solidity and interior depth for the chunk plus a border in one pass:
		# per-cell neighbour searches made each redraw cost several ms on phones.
		var win := g.depth_window(x0, y0, CHUNK, CHUNK)
		var solid: PackedByteArray = win[0]
		var depth: PackedByteArray = win[1]
		var sw: int = win[2]
		var bd: int = win[3]
		var hide := view.hide_rect
		var hiding := hide.has_area()
		for ly in CHUNK:
			var y := y0 + ly
			if y >= g.h:
				break
			var wrow := (ly + bd) * sw + bd
			for lx in CHUNK:
				var x := x0 + lx
				if x >= g.w:
					break
				if hiding and hide.has_point(Vector2i(x, y)):
					continue
				var m := g.mat[y * g.w + x]
				var p := Vector2(lx * C, ly * C)
				var s := g.stratum[y * g.w + x]
				var i := wrow + lx
				if solid[i] == 1:
					var mask := (1 if solid[i - sw] == 0 else 0) | (2 if solid[i + 1] == 0 else 0) \
							| (4 if solid[i + sw] == 0 else 0) | (8 if solid[i - 1] == 0 else 0)
					var d: int = depth[i]
					var sh: float = SHADE[d]
					var col := Color(sh, sh, sh)
					view.draw_tile(self, m, s, mask, x, y, p, col)
					var o := g.get_ore(x, y)
					if o != 0:
						var row: int = ORE_ROW.get(o, 0)
						var v := (x * 3 + y * 7) % 4
						draw_texture_rect_region(view.tex_ore, Rect2(p, Vector2(C, C)), Rect2(v * C, row * C, C, C), col)
					if m == Cell.GAS:
						draw_texture_rect_region(view.tex_gas, Rect2(p, Vector2(C, C)), Rect2(0, 0, C, C), col)
					if m == Cell.CRACKED:
						draw_texture_rect_region(cracked_tex, Rect2(p, Vector2(C, C)), Rect2(((x + y) % 4) * C, 2 * C, C, C), Color(1, 0.85, 0.6, 0.9))
					var f := g.hp_frac(x, y)
					if f < 0.92:
						var stage := 0 if f > 0.6 else (1 if f > 0.3 else 2)
						draw_texture_rect_region(cracked_tex, Rect2(p, Vector2(C, C)), Rect2(((x * 5 + y) % 4) * C, stage * C, C, C))
				else:
					if m == Cell.LADDER:
						draw_texture_rect_region(view.tex_props, Rect2(p, Vector2(C, C)), view.prop_rect("ladder_wood" if s == 0 else "ladder_metal"))
					elif m == Cell.PLATFORM:
						draw_texture_rect_region(view.tex_props, Rect2(p, Vector2(C, C)), view.prop_rect("platform"))
					if view.has_sand_shape(x, y):
						sand_cells.append([x, y, p])
		for sc in sand_cells:
			view.draw_sand(self, sc[0], sc[1], sc[2])


## The top Balance.GROUND_LIP px of every exposed floor (a solid cell with
## open space above, no sand pile on it), drawn a second time in front of
## characters and buildings. They stand GROUND_SINK px into the ground, so
## their feet tuck behind this rough edge instead of hovering over its dips.
class LipChunk extends Node2D:
	var view: TerrainView
	var key: Vector2i

	func _draw() -> void:
		var g := view.grid
		var x0 := key.x * CHUNK
		var y0 := key.y * CHUNK
		var lip := float(Balance.GROUND_LIP)
		for ly in CHUNK:
			var y := y0 + ly
			if y >= g.h:
				break
			for lx in CHUNK:
				var x := x0 + lx
				if x >= g.w:
					break
				var m := g.get_mat(x, y)
				if not Cell.is_solid(m) or g.is_solid(x, y - 1) or view.has_sand_shape(x, y - 1) or view.hide_rect.has_point(Vector2i(x, y)):
					continue
				var p := Vector2(lx * C, ly * C)
				var r := view.tile_rect(m, g.get_stratum(x, y), g.edge_mask(x, y), x, y)
				var dst := Rect2(p, Vector2(C, lip))
				draw_texture_rect_region(view.tex_atlas, dst, Rect2(r.position, Vector2(C, lip)))
				var o := g.get_ore(x, y)
				if o != 0:
					var v := (x * 3 + y * 7) % 4
					draw_texture_rect_region(view.tex_ore, dst, Rect2(v * C, int(ORE_ROW.get(o, 0)) * C, C, lip))
				if m == Cell.GAS:
					draw_texture_rect_region(view.tex_gas, dst, Rect2(0, 0, C, lip))
				if m == Cell.CRACKED:
					draw_texture_rect_region(view.tex_cracks, dst, Rect2(((x + y) % 4) * C, 2 * C, C, lip), Color(1, 0.85, 0.6, 0.9))
				var f := g.hp_frac(x, y)
				if f < 0.92:
					var stage := 0 if f > 0.6 else (1 if f > 0.3 else 2)
					draw_texture_rect_region(view.tex_cracks, dst, Rect2(((x * 5 + y) % 4) * C, stage * C, C, lip))


class BackChunk extends Node2D:
	var view: TerrainView
	var key: Vector2i

	func _draw() -> void:
		var g := view.grid
		var x0 := key.x * CHUNK
		var y0 := key.y * CHUNK
		for ly in CHUNK:
			var y := y0 + ly
			if y >= g.h:
				break
			for lx in CHUNK:
				var x := x0 + lx
				if x >= g.w:
					break
				var m := g.get_mat(x, y)
				if Cell.is_solid(m):
					continue
				var p := Vector2(lx * C, ly * C)
				var s := g.get_stratum(x, y)
				if g.has_flag(x, y, Cell.F_DUG):
					draw_texture_rect_region(view.tex_back, Rect2(p, Vector2(C, C)), Rect2(s * 64 + (x % 4) * C, (y % 4) * C, C, C))
				elif m == Cell.AIR:
					view.draw_deco(self, x, y, p, s)


func draw_tile(ci: CanvasItem, m: int, s: int, mask: int, x: int, y: int, p: Vector2, col: Color) -> void:
	ci.draw_texture_rect_region(tex_atlas, Rect2(p, Vector2(C, C)), tile_rect(m, s, mask, x, y), col)


func draw_deco(ci: CanvasItem, x: int, y: int, p: Vector2, s: int) -> void:
	var hsh := hash2(x, y)
	var above := grid.get_mat(x, y - 1)
	var below := grid.get_mat(x, y + 1)
	if (above == Cell.SOFT or above == Cell.HARD) and hsh % 5 == 0:
		var n := ""
		var tint := Color.WHITE
		match s:
			0:
				n = "roots%d" % (hsh / 7 % 3)
			1:
				n = "tendril%d" % (hsh / 7 % 2)
			2:
				n = "cable%d" % (hsh / 7 % 2)
			3:
				n = "tendril%d" % (hsh / 7 % 2)
				tint = Color(0.45, 0.8, 1.0)     # dripping weed
			4:
				n = "roots%d" % (hsh / 7 % 3)
				tint = Color(1.0, 0.6, 1.0)      # crystal fringes
		ci.draw_texture_rect_region(tex_props, Rect2(p, Vector2(C, C)), prop_rect(n), tint)
	elif (below == Cell.SOFT or below == Cell.HARD) and hsh % 6 == 1:
		match s:
			0:
				var n0 := "pebbles" if hsh / 11 % 3 != 0 else "bones"
				ci.draw_texture_rect_region(tex_props, Rect2(p + Vector2(0, 8), Vector2(16, 8)), prop_rect(n0))
			1:
				ci.draw_texture_rect_region(tex_props, Rect2(p, Vector2(C, C)), prop_rect("shroom%d" % (hsh / 11 % 3)))
			2:
				if hsh / 11 % 2 == 0:
					ci.draw_texture_rect_region(tex_props, Rect2(p + Vector2(0, 8), Vector2(16, 8)), prop_rect("pebbles"), Color(0.7, 0.6, 0.9))
			3:
				if hsh / 11 % 2 == 0:
					ci.draw_texture_rect_region(tex_props, Rect2(p + Vector2(0, 8), Vector2(16, 8)), prop_rect("pebbles"), Color(0.55, 0.8, 1.0))
			4:
				ci.draw_texture_rect_region(tex_props, Rect2(p + Vector2(0, 8), Vector2(16, 8)), prop_rect("pebbles"), Color(1.0, 0.7, 1.0))




class GlowChunk extends Node2D:
	var view: TerrainView
	var key: Vector2i

	func _draw() -> void:
		var g := view.grid
		var x0 := key.x * CHUNK
		var y0 := key.y * CHUNK
		for ly in CHUNK:
			var y := y0 + ly
			if y >= g.h:
				break
			for lx in CHUNK:
				var x := x0 + lx
				if x >= g.w:
					break
				var m := g.get_mat(x, y)
				var p := Vector2(lx * C, ly * C)
				if Cell.is_solid(m):
					var o := g.get_ore(x, y)
					if o != 0 and o != Cell.ORE_FOSSIL:
						var c := Balance.ore_color(o)
						c.a = 0.42 if o == Cell.ORE_AETHER else 0.3
						draw_texture_rect(view.tex_glow, Rect2(p - Vector2(10, 10), Vector2(36, 36)), false, c)
					elif m == Cell.GAS:
						draw_texture_rect(view.tex_glow, Rect2(p - Vector2(12, 12), Vector2(40, 40)), false, Color(0.75, 0.95, 0.2, 0.3))
					elif m == Cell.ALLOY and g.edge_mask(x, y) != 0:
						draw_texture_rect_region(view.tex_alloy_glow, Rect2(p, Vector2(C, C)), Rect2((x % 4) * C, (y % 4) * C, C, C), Color(0.2, 0.95, 0.85, 0.8) if g.get_stratum(x, y) == Balance.Z_FIRST else Color(0.55, 0.4, 1.0, 0.8))
				elif m == Cell.AIR and not g.has_flag(x, y, Cell.F_DUG):
					var hsh := TerrainView.hash2(x, y)
					var s := g.get_stratum(x, y)
					var below := g.get_mat(x, y + 1)
					if s == 4 and (below == Cell.SOFT or below == Cell.HARD) and hsh % 6 == 1:
						# crystals light the Hollows from the floor
						var c4 := Color(1.0, 0.5, 0.95, 0.5) if hsh / 11 % 3 != 1 else Color(0.5, 0.95, 1.0, 0.5)
						draw_texture_rect(view.tex_glow, Rect2(p + Vector2(-8, -8), Vector2(32, 32)), false, c4)
					if s == 1 and (below == Cell.SOFT or below == Cell.HARD) and hsh % 6 == 1:
						var cc := Color(0.4, 1.0, 1.0, 0.35) if hsh / 11 % 3 == 1 else Color(0.85, 0.45, 1.0, 0.35)
						draw_texture_rect(view.tex_glow, Rect2(p + Vector2(-6, -6), Vector2(28, 28)), false, cc)
