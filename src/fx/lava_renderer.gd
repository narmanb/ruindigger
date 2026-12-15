class_name LavaRenderer
extends Node2D
## Draws lava and steam for the cells on screen only.
##
## Lava uses the same "metaball" technique as water (see WaterRenderer): every
## visible lava cell is drawn as a soft shape into an off-screen density buffer,
## and lava_composite.gdshader thresholds that field into one smooth molten
## body, with no cell seams or right angles. Lava gets wider soft ramps than
## water (rounder, heavier edges), a slowly bulging surface, thick rounded
## streams where it pours, and drifting crust plates in the shader. The body
## sits behind the rock tiles, so its edges always meet rock cleanly.
## Steam is soft puffs drawn in front of the player.

const C := 16
const M := 7                  # soft ramp half-width (px): rounder than water's 6

var grid: TerrainGrid
var lava: LavaSim
var steam: SteamField
var glow_tex: Texture2D
var sv: SubViewport
var _low := false
var field: Field
var body: Sprite2D
var body_mat: ShaderMaterial
var vapour: Node2D
var glow: Node2D
var disp: PackedFloat32Array   # eased display level per cell (lava moves in steps)
var visible_lava := 0         # cells drawn last frame (telemetry/tests)
var t := 0.0


var warm_frames := 0   # the mine sets Balance.FLUID_WARM_FRAMES


func setup(g: TerrainGrid, l: LavaSim, s: SteamField, glow_root: Node2D) -> void:
	grid = g
	lava = l
	steam = s
	glow_tex = load("res://assets/gen/glow.png")
	disp = PackedFloat32Array()
	disp.resize(g.w * g.h)
	for i in g.lava.size():
		disp[i] = g.lava[i]
	sv = SubViewport.new()
	sv.transparent_bg = true
	sv.disable_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	sv.size = Vector2i(660, 380)
	add_child(sv)
	field = Field.new()
	field.r = self
	field.setup(M)
	sv.add_child(field)
	body_mat = ShaderMaterial.new()
	body_mat.shader = load("res://src/fx/lava_composite.gdshader")
	body = Sprite2D.new()
	body.centered = false
	body.texture = sv.get_texture()
	body.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	body.material = body_mat
	body.z_index = -5            # behind the rock tiles, like water
	add_child(body)
	vapour = Vapour.new()
	vapour.r = self
	vapour.z_index = 6          # in front of the player: steam can hide things
	add_child(vapour)
	glow = Glow.new()
	glow.r = self
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = m
	glow_root.add_child(glow)


func _exit_tree() -> void:
	if is_instance_valid(glow):
		glow.queue_free()


func _process(delta: float) -> void:
	t += delta
	var vp := get_viewport()
	var inv := vp.get_canvas_transform().affine_inverse()
	var tl: Vector2 = inv * Vector2.ZERO
	var size := vp.get_visible_rect().size / vp.get_canvas_transform().get_scale()
	var want := Vector2i(int(ceil(size.x)) + 2, int(ceil(size.y)) + 2)
	field.view_rect = Rect2(tl, Vector2(want))
	var bounds := _ease(delta, field.view_rect)
	# Draw a few empty frames while the loading screen is up, so the GPU
	# compiles the fluid shader then and not when the first drop appears.
	if warm_frames > 0:
		warm_frames -= 1
		if not bounds.has_area():
			bounds = Rect2(field.view_rect.position + Vector2(24, 24), Vector2(4, 4))
	var area := field.update_field(sv, bounds)
	field.show_region(body, area)
	if not area.has_area():
		visible_lava = 0
	glow.visible = body.visible
	if _low != Settings.low_effects():
		_low = Settings.low_effects()
		body_mat.set_shader_parameter("low_effects", _low)
	vapour.queue_redraw()
	if glow.visible:
		glow.queue_redraw()


## Lava moves in chunks on a slow tick; ease what is drawn so it oozes.
func _ease(delta: float, r: Rect2) -> Rect2:
	return FluidField.ease(grid, disp, r, delta, true)


func view_cells() -> Rect2i:
	var vp := get_viewport()
	var inv := vp.get_canvas_transform().affine_inverse()
	var tl: Vector2 = inv * Vector2.ZERO
	var br: Vector2 = inv * vp.get_visible_rect().size
	var a := Vector2i(int(floor(tl.x / C)) - 1, int(floor(tl.y / C)) - 1)
	var b := Vector2i(int(ceil(br.x / C)) + 1, int(ceil(br.y / C)) + 1)
	a = a.clamp(Vector2i.ZERO, Vector2i(grid.w - 1, grid.h - 1))
	b = b.clamp(Vector2i.ZERO, Vector2i(grid.w, grid.h))
	return Rect2i(a, b - a)


func resting(x: int, y: int) -> bool:
	return grid.is_solid(x, y + 1) or grid.get_sand(x, y + 1) >= Balance.SAND_MAX / 2 \
		or grid.get_water(x, y + 1) > 0 or grid.get_lava(x, y + 1) >= Balance.LAVA_MAX - 4 \
		or lava.keep_out.has(Vector2i(x, y + 1))


class Field extends FluidField:
	var r: LavaRenderer

	func _draw() -> void:
		var g := r.grid
		var mx := float(Balance.LAVA_MAX)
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
					var target := int(g.lava[y * g.w + x])
					if target >= Balance.LAVA_BURN_MIN:
						lv = maxf(lv, Balance.LAVA_BURN_MIN)
					if lv >= 0.5 and target > 0:
						count += 1
						var above := g.get_lava(x, y - 1) > 0
						if r.resting(x, y):
							var h := clampf(lv / mx * 16.0, 1.0, 16.0)
							top = snappedf(by - h, 0.5)
							bottom = maxf(by, top + min_h)
							if above and h < 16.0:
								_ribbon(Vector2(x * C + 8, by - C), Vector2(x * C + 8, top + 2), 8)
						else:
							_pour(x, y, above, target, lv)
				if run_start >= 0 and (top != run_top or bottom != run_bottom):
					_soft_rect(Rect2(run_start * 16.0, run_top, (x - run_start) * 16.0, run_bottom - run_top))
					run_start = -1
				if top >= 0.0 and run_start < 0:
					run_start = x
					run_top = top
					run_bottom = bottom
		r.visible_lava = count

	func _pour(x: int, y: int, above: bool, target: int, level: float) -> void:
		var g := r.grid
		var center := Vector2(x * C + 8, y * C)
		var width := 6.0 + 6.0 * sqrt(level / Balance.LAVA_MAX)
		# Interpolate the leading edge through its new cell over the flow tick.
		# Interior segments stay joined even as the volume changes.
		var reach := 1.0
		if g.get_lava(x, y + 1) == 0:
			reach = clampf(r.disp[y * g.w + x] / target * 1.35, 0.25, 1.0)
		var end := center + Vector2(0, reach * C)
		var start := center
		if not above:
			var left := g.get_lava(x - 1, y)
			var right := g.get_lava(x + 1, y)
			var side := -1 if left > right else 1
			if maxi(left, right) > 0 and r.resting(x + side, y):
				var depth := r.disp[y * g.w + x + side] * C / Balance.LAVA_MAX
				var lip := center + Vector2(side * 10, C - depth + 3)
				end.y = maxf(end.y, lip.y)
				start = Vector2(center.x, minf(lip.y + 5, end.y))
				_ribbon(lip, start, width + 1.0)
			else:
				start.y = maxf(start.y, end.y - 5.0 - level * C / Balance.LAVA_MAX)
			_round(start, width)
		_ribbon(start, end, width)
		if g.get_lava(x, y + 1) == 0:
			_round(end, width)


class Vapour extends Node2D:
	var r: LavaRenderer

	func _draw() -> void:
		if r.steam == null or r.steam.cells.is_empty():
			return
		var v := r.view_cells()
		for c: Vector2i in r.steam.cells.keys():
			if not v.has_point(c):
				continue
			var d: float = r.steam.cells[c]
			var a := clampf(0.15 + d * 0.45, 0.0, 0.8)
			var wob := Vector2(sin(r.t * 1.3 + c.y) * 3.0, cos(r.t * 1.1 + c.x) * 2.0)
			var sz := 26.0 + d * 10.0
			draw_texture_rect(r.glow_tex, Rect2(Vector2(c.x * C + 8, c.y * C + 8) + wob - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, Color(0.92, 0.94, 0.97, a))


class Glow extends Node2D:
	var r: LavaRenderer

	func _draw() -> void:
		var g := r.grid
		var v := r.view_cells()
		# light only from exposed lava surfaces, every other cell, to stay cheap
		for y in range(v.position.y, v.end.y):
			for x in range(v.position.x, v.end.x, 2):
				var l := g.get_lava(x, y)
				if l <= 0 or g.get_lava(x, y - 1) > 0:
					continue
				var a := 0.28 + 0.08 * sin(r.t * 2.0 + x)
				draw_texture_rect(r.glow_tex, Rect2(Vector2(x * C + 8, y * C + 4) - Vector2(30, 30), Vector2(60, 60)), false, Color(1.0, 0.45, 0.12, a))
