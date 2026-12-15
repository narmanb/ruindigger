class_name WaterRenderer
extends Node2D
## Smooth liquid rendering ("metaball" technique).
##
## 1. Every visible water cell and every falling droplet is drawn as a soft,
##    blurry shape into an off-screen buffer (additive), so neighbours sum into
##    one continuous density field with no cell seams.
## 2. Two sprites show that buffer through water_composite.gdshader, which
##    thresholds the field into a crisp, smooth liquid surface. The main copy sits
##    behind the rock tiles (anything soft that bleeds into rock is hidden); a
##    faint copy sits in front of the player, masked out of rock cells.
##
## Pool cells use a 9-slice "soft rectangle" whose linear edge ramps are centred
## on the cell edges, so two neighbouring cells sum to exactly 1 along their
## shared edge, and differing surface heights blend smoothly across columns.

const M := 6                 # soft ramp half-width (px)
const BLOB_R := 4.6          # droplet blob radius (visible radius ~R/2)
const COLORS := [
	[Color(0.24, 0.56, 0.86, 0.72), Color(0.07, 0.25, 0.54, 0.88), Color(0.74, 0.92, 1.0, 0.95)],
	[Color(0.16, 0.62, 0.66, 0.72), Color(0.05, 0.3, 0.36, 0.88), Color(0.62, 1.0, 0.92, 0.95)],
	[Color(0.36, 0.34, 0.86, 0.72), Color(0.13, 0.11, 0.42, 0.88), Color(0.8, 0.76, 1.0, 0.95)],
	[Color(0.2, 0.66, 0.9, 0.74), Color(0.04, 0.2, 0.46, 0.9), Color(0.7, 0.95, 1.0, 0.95)],
	[Color(0.62, 0.4, 0.9, 0.7), Color(0.26, 0.1, 0.46, 0.88), Color(0.95, 0.8, 1.0, 0.95)],
	[Color(0.18, 0.62, 0.7, 0.72), Color(0.04, 0.2, 0.3, 0.9), Color(0.7, 1.0, 0.95, 0.95)],
]

var grid: TerrainGrid
var sim: WaterSim
var sv: SubViewport
var _low := false
var field: FieldDrawer
var back: Sprite2D
var front: Sprite2D
var back_mat: ShaderMaterial
var front_mat: ShaderMaterial
var mask_img: Image
var mask_tex: ImageTexture
var _mask_dirty := false
var _mask_t := 0.0
var disp: PackedFloat32Array   # eased display level per cell
var visible_water := 0         # cells drawn last frame (telemetry/tests)


var warm_frames := 0   # the mine sets Balance.FLUID_WARM_FRAMES


func setup(g: TerrainGrid, s: WaterSim, parent: Node) -> void:
	grid = g
	sim = s
	disp = PackedFloat32Array()
	disp.resize(g.w * g.h)
	# Build the single-channel mask in row order, avoiding a Color and an
	# Image call per tile. Changes after setup still use the grid signal.
	var solid := PackedByteArray()
	solid.resize(256)
	for m in solid.size():
		solid[m] = 255 if Cell.is_solid(m) else 0
	var mask := PackedByteArray()
	mask.resize(g.mat.size())
	var materials := g.mat
	var levels := g.water
	for i in levels.size():
		disp[i] = levels[i]
		mask[i] = solid[materials[i]]
	sv = SubViewport.new()
	sv.transparent_bg = true
	sv.disable_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	sv.size = Vector2i(660, 380)
	add_child(sv)
	field = FieldDrawer.new()
	field.r = self
	field.setup(M)
	sv.add_child(field)
	mask_img = Image.create_from_data(g.w, g.h, false, Image.FORMAT_L8, mask)
	mask_tex = ImageTexture.create_from_image(mask_img)
	g.cell_changed.connect(_on_cell_changed)
	var shader: Shader = load("res://src/fx/water_composite.gdshader")
	back_mat = ShaderMaterial.new()
	back_mat.shader = shader
	front_mat = ShaderMaterial.new()
	front_mat.shader = shader
	# water is one colour everywhere (zone-tinted water read as a different liquid)
	var c: Array = COLORS[Balance.WATER_TINT]
	for m in [back_mat, front_mat]:
		m.set_shader_parameter("shallow_color", c[0])
		m.set_shader_parameter("deep_color", c[1])
		m.set_shader_parameter("surface_color", c[2])
	front_mat.set_shader_parameter("use_mask", true)
	front_mat.set_shader_parameter("opacity", 0.32)
	front_mat.set_shader_parameter("solid_mask", mask_tex)
	front_mat.set_shader_parameter("grid_size", Vector2(g.w, g.h))
	back = _sprite(back_mat, -5)
	front = _sprite(front_mat, 3)
	parent.add_child(back)
	parent.add_child(front)


func _sprite(mat: ShaderMaterial, z: int) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.centered = false
	sp.texture = sv.get_texture()
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.material = mat
	sp.z_index = z
	return sp


func _exit_tree() -> void:
	if is_instance_valid(back):
		back.queue_free()
	if is_instance_valid(front):
		front.queue_free()


func _on_cell_changed(x: int, y: int, _o: int, n: int) -> void:
	mask_img.set_pixel(x, y, Color.WHITE if Cell.is_solid(n) else Color.BLACK)
	_mask_dirty = true


func _process(delta: float) -> void:
	var vp := get_viewport()
	var inv := vp.get_canvas_transform().affine_inverse()
	var tl: Vector2 = inv * Vector2.ZERO
	# with a zoomed camera the visible world area is smaller than the viewport
	var size := vp.get_visible_rect().size / vp.get_canvas_transform().get_scale()
	var want := Vector2i(int(ceil(size.x)) + 2, int(ceil(size.y)) + 2)
	field.view_rect = Rect2(tl, Vector2(want))
	var bounds := _ease(delta, field.view_rect)
	var margin := field.view_rect.grow(32)
	for p in sim.drop_pos:
		if margin.has_point(p):
			var drop := Rect2(p - Vector2.ONE * 8, Vector2.ONE * 16)
			bounds = bounds.merge(drop) if bounds.has_area() else drop
	# Draw a few empty frames while the loading screen is up, so the GPU
	# compiles the fluid shader then and not when the first drop appears.
	if warm_frames > 0:
		warm_frames -= 1
		if not bounds.has_area():
			bounds = Rect2(field.view_rect.position + Vector2(24, 24), Vector2(4, 4))
	var area := field.update_field(sv, bounds)
	field.show_region(back, area)
	field.show_region(front, area)
	if not area.has_area():
		visible_water = 0
		field.contacts.clear()
	if _low != Settings.low_effects():
		_low = Settings.low_effects()
		back_mat.set_shader_parameter("low_effects", _low)
		front_mat.set_shader_parameter("low_effects", _low)
	_mask_t -= delta
	if _mask_dirty and _mask_t <= 0.0:
		_mask_t = 0.1
		_mask_dirty = false
		mask_tex.update(mask_img)


func _ease(delta: float, r: Rect2) -> Rect2:
	return FluidField.ease(grid, disp, r, delta, false)


func resting(x: int, y: int) -> bool:
	# WaterSim._open also stops a pour on half-full sand or on lava.
	return grid.is_solid(x, y + 1) or grid.get_sand(x, y + 1) >= Balance.SAND_MAX / 2 \
		or grid.get_lava(x, y + 1) > 0 or grid.get_water(x, y + 1) >= Balance.WATER_MAX - 6


func pool_height(x: int, y: int, level: float) -> float:
	# Smooth a pressure deposit squeezed up over a pile. Clip only
	# between two wet shoulders, never on an isolated pool or a wall.
	if grid.get_sand(x, y + 1) >= Balance.SAND_MAX / 2:
		if x > 0 and x + 1 < grid.w and grid.get_water(x, y - 1) < Balance.WATER_MAX / 4:
			var i := y * grid.w + x
			if minf(disp[i - 1], disp[i + 1]) >= 0.4:
				level = minf(level, maxf(disp[i - 1], disp[i + 1]) + 12.0)
		return clampf(level * 16.0 / Balance.WATER_MAX, 3.0, 16.0)
	return clampf(level * 16.0 / Balance.WATER_MAX, 0.5, 16.0)


func feeder(x: int, y: int) -> int:
	## Draw the bend from the wetter supported neighbour, if one exists.
	var side := 0
	var best := 0.4
	for dx: int in [-1, 1]:
		var sx := x + dx
		if grid.is_solid(sx, y):
			continue
		var level := disp[y * grid.w + sx]
		if level > best and resting(sx, y):
			side = dx
			best = level
	return side


func clear_path(a: Vector2, b: Vector2) -> bool:
	# A valve can shut between two releases from the same source.
	var steps := ceili(a.distance_to(b) / Balance.WATER_DROP_SWEEP)
	for j in range(1, steps):
		var c := grid.world_to_cell(a.lerp(b, float(j) / steps))
		if grid.is_solid(c.x, c.y) or grid.get_sand(c.x, c.y) >= Balance.SAND_MAX / 2 or grid.get_lava(c.x, c.y) > 0:
			return false
	return true


class FieldDrawer extends FluidField:
	var r: WaterRenderer
	var contacts: Dictionary[int, Vector2] = {}

	func _draw() -> void:
		var g := r.grid
		var x0 := maxi(0, int(draw_rect.position.x / 16.0) - 1)
		var y0 := maxi(0, int(draw_rect.position.y / 16.0) - 1)
		var x1 := mini(g.w - 1, int(draw_rect.end.x / 16.0) + 1)
		var y1 := mini(g.h - 1, int(draw_rect.end.y / 16.0) + 1)
		var count := 0
		var min_h := 2.0 * M
		for y in range(y0, y1 + 1):
			var run_start := -1
			var run_top := 0.0
			var run_bottom := 0.0
			var by := (y + 1) * 16.0
			for x in range(x0, x1 + 2):
				var top := -1.0
				var bottom := 0.0
				if x <= x1 and not g.is_solid(x, y):
					var lv := r.disp[y * g.w + x]
					if lv >= 0.4:
						count += 1
						if r.resting(x, y):
							# A thin overflow above a momentary sand pressure crest
							# drains with the crest, not as a second raised pool.
							if lv < Balance.WATER_MAX / 4 and g.get_water(x, y + 1) > 0 \
									and g.get_sand(x, y + 2) >= Balance.SAND_MAX / 2 \
									and r.pool_height(x, y + 1, r.disp[(y + 1) * g.w + x]) < 15.0:
								lv = 0.0
							var h := r.pool_height(x, y, lv)
							top = snappedf(by - h, 0.5) if lv > 0.0 else -1.0
							bottom = maxf(by, top + min_h)
							# Meet the sloping sand beneath the nominal tile boundary.
							if g.get_sand(x, y + 1) >= Balance.SAND_MAX / 2:
								_sand_edge(x, y, top)
								bottom = maxf(bottom, by + 16.0 - g.get_sand(x, y + 1) + 3.0)
						else:
							_spill(x, y, lv)
				# merge horizontal runs with the same top/bottom into one soft rect
				if run_start >= 0 and (top != run_top or bottom != run_bottom):
					_soft_rect(Rect2(run_start * 16.0, run_top, (x - run_start) * 16.0, run_bottom - run_top))
					run_start = -1
				if top >= 0.0 and run_start < 0:
					run_start = x
					run_top = top
					run_bottom = bottom
		_drops()
		r.visible_water = count

	func _sand_edge(x: int, y: int, top: float) -> void:
		var g := r.grid
		for side: int in [-1, 1]:
			var nx := x + side
			if g.is_solid(nx, y) or g.get_water(nx, y + 1) == 0:
				continue
			var lower := r.disp[(y + 1) * g.w + nx]
			if lower < 0.4 or lower >= Balance.WATER_MAX - 6:
				continue
			# Follow the sloping toe of the pile to a shallower pool below.
			var edge := x * 16.0 + 8.0
			var base := (y + 2) * 16.0 - lower * 16.0 / Balance.WATER_MAX
			_ribbon(Vector2(edge + side * 4, top + 3), Vector2(edge + side * 14, base + 2), 4)

	func _spill(x: int, y: int, level: float) -> void:
		var g := r.grid
		# Once a thin top cell has drained, its eased tail belongs to
		# the pool below. Drawing it at its old height creates a spike.
		if g.get_water(x, y) == 0 and g.get_water(x, y + 1) > 0:
			return
		var side := r.feeder(x, y)
		var width := 2.4 + 5.0 * sqrt(level / Balance.WATER_MAX)
		var end := Vector2(x * 16 + 8, (y + 1) * 16)
		var start := end - Vector2(0, level * 16.0 / Balance.WATER_MAX)
		if side:
			var incoming := r.pool_height(x + side, y, r.disp[y * g.w + x + side])
			start = end + Vector2(side * 9, -incoming + width * 0.6)
			start.y = minf(start.y, end.y)
		elif g.get_water(x, y - 1) > 0:
			start.y = end.y - 16.0
		var below := g.get_water(x, y + 1)
		if below > 0:
			end.y += 16.0 * (1.0 - float(below) / Balance.WATER_MAX)
		_ribbon(start, end, width)
		_round(end, width)

	func _drops() -> void:
		var sim := r.sim
		var g := r.grid
		var bounds := view_rect.grow(32)
		var last: Dictionary[int, int] = {}
		var heads: Dictionary[int, int] = {}
		var tips: Dictionary[int, int] = {}
		for i in sim.drop_count():
			var p := sim.drop_pos[i]
			if not bounds.has_point(p):
				continue
			var v := sim.drop_vel[i]
			var src := sim.drop_src[i]
			var origin := Vector2(src % g.w * 16 + 8, (src / g.w + 1) * 16)
			# Terrain can squeeze a drop into a cell above its emitter with
			# zero momentum. Do not draw that relocation as an upward jet.
			if p.y < origin.y and is_zero_approx(v.x):
				continue
			var width := BLOB_R * (0.6 + 0.4 * float(sim.drop_vol[i]) / Balance.WATER_DROP_UNITS)
			# Ordinary pours carry at most 42 px/s horizontally. A pressure
			# jet keeps its own key even as gravity turns it downwards.
			var jet := signi(int(v.x)) if absf(v.x) > 42.0 else 0
			var key := 3 * src + jet
			if last.has(key):
				var q := sim.drop_pos[last[key]]
				var diff := q - p
				var across := absf(diff.cross(v.normalized()))
				if diff.length_squared() < 56.0 * 56.0 and across < 12.0 and r.clear_path(p, q):
					_ribbon(p, q, width * 0.87)
			last[key] = i
			if jet == 0 and p.y >= origin.y and p.y - origin.y < 26.0 and absf(p.x - origin.x) < 12.0:
				if not heads.has(src) or p.y < sim.drop_pos[heads[src]].y:
					heads[src] = i
			if jet == 0 and (not tips.has(src) or p.y > sim.drop_pos[tips[src]].y):
				tips[src] = i
			_round(p, width)
		# Droplets are consumed on contact. Keep the end of an established
		# fall at its last wet landing until the next batch arrives. Forget
		# it immediately on a dry receiver, a closed path or a broken stream.
		var wet: Dictionary[int, Vector2] = {}
		for src in tips:
			var i := tips[src]
			var p := sim.drop_pos[i]
			var point := p + sim.drop_vel[i] * Balance.WATER_TICK
			var cell := g.world_to_cell(point)
			if g.get_water(cell.x, cell.y) == 0 and contacts.has(src):
				point = contacts[src]
				cell = g.world_to_cell(point)
			if point.y < p.y or point.y - p.y > 56.0 or absf(point.x - p.x) > 14.0:
				continue
			if g.get_water(cell.x, cell.y) > 0 and r.clear_path(p, point):
				_ribbon(p, point, BLOB_R)
				wet[src] = point
		contacts = wet
		for src in heads:
			var x := src % g.w
			var y := src / g.w
			if g.is_solid(x, y) or g.get_sand(x, y) >= Balance.SAND_MAX / 2:
				continue
			var start := Vector2(x * 16 + 8, (y + 1) * 16)
			if r.disp[src] < 0.4:
				var side := r.feeder(x, y)
				if not side:
					continue
				start.x += 9 * side
			var p := sim.drop_pos[heads[src]]
			if r.clear_path(start, p):
				_ribbon(start, p, BLOB_R)
