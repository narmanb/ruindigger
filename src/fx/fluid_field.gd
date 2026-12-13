class_name FluidField
extends Node2D
## Soft additive geometry shared by both liquid renderers. Red is total density,
## green is the contribution from pools. Ribbons do not inherit surface waves.

var view_rect := Rect2()
var draw_rect := Rect2()
var _margin: int
var _pool: Texture2D
var _flow: Texture2D


func setup(margin: int) -> void:
	_margin = margin
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = add
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var n := 4 * margin + 3
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var v := _ramp(x, n) * _ramp(y, n)
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	_pool = ImageTexture.create_from_image(img)
	img = Image.create(32, 36, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var v := maxf(0.0, 1.0 - Vector2(x - 15.5, y - 15.5).length() / 16.0)
			img.set_pixel(x, y, Color(v, 0, 0, 1))
	# Keep the strip and round cap in one texture so releases from a
	# busy spout can be batched without changing textures per droplet.
	for x in 32:
		for y in range(33, 36):
			img.set_pixel(x, y, Color(1.0 - absf(x - 15.5) / 16.0, 0, 0, 1))
	_flow = ImageTexture.create_from_image(img)


func _ramp(i: int, n: int) -> float:
	return minf(1.0, (mini(i, n - i - 1) + 0.5) / (2.0 * _margin))


func _soft_rect(rect: Rect2) -> void:
	# One native nine-patch per horizontal run. The two ramps sum to 1
	# where adjacent cells touch, including at the smallest allowed height.
	var edge := Vector2.ONE * (2 * _margin)
	RenderingServer.canvas_item_add_nine_patch(get_canvas_item(), rect.grow(_margin),
		Rect2(Vector2.ZERO, _pool.get_size()), _pool.get_rid(), edge, edge)


func _ribbon(a: Vector2, b: Vector2, width: float) -> void:
	var axis := b - a
	var length := axis.length()
	if length < 0.5:
		return
	draw_set_transform(a, axis.angle() - PI * 0.5, Vector2.ONE)
	draw_texture_rect_region(_flow, Rect2(-width, 0, width * 2, length), Rect2(0, 34, 32, 1))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _round(p: Vector2, width: float) -> void:
	var d := Vector2.ONE * width
	draw_texture_rect_region(_flow, Rect2(p - d, 2 * d), Rect2(0, 0, 32, 32))


## The padded viewport still provides neighbours for depth samples. Only shade
## the occupied portion of it, in the original texture's UV coordinates.
func show_region(sprite: Sprite2D, area: Rect2) -> void:
	sprite.visible = area.has_area()
	if sprite.visible:
		sprite.region_enabled = true
		sprite.region_rect = Rect2(area.position - view_rect.position, area.size)
		sprite.position = area.position


func update_field(sv: SubViewport, bounds: Rect2) -> Rect2:
	var area := bounds.grow(10.0).intersection(view_rect) if bounds.has_area() else Rect2()
	draw_rect = area
	if area.has_area():
		if sv.size != Vector2i(view_rect.size):
			sv.size = Vector2i(view_rect.size)
		sv.canvas_transform = Transform2D(0.0, -view_rect.position)
		sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		queue_redraw()
	else:
		sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	return area



## Collect occupied bounds while easing. Only the display buffer is writable.
static func ease(g: TerrainGrid, disp: PackedFloat32Array, r: Rect2, delta: float, molten: bool) -> Rect2:
	var x0 := maxi(0, int(r.position.x / 16.0) - 2)
	var y0 := maxi(0, int(r.position.y / 16.0) - 2)
	var x1 := mini(g.w - 1, int(r.end.x / 16.0) + 2)
	var y1 := mini(g.h - 1, int(r.end.y / 16.0) + 2)
	var k := clampf(delta * (5.0 if molten else 12.0), 0.0, 1.0)
	var levels := g.lava if molten else g.water
	var width := g.w
	var left := x1 + 1
	var right := -1
	var first := y1 + 1
	var last := -1
	for y in range(y0, y1 + 1):
		var row := y * width
		var row_left := -1
		var row_right := -1
		for i in range(row + x0, row + x1 + 1):
			var target := float(levels[i])
			var d := disp[i]
			if d != target:
				var snap := g.mat[i] != Cell.AIR if molten else absf(d - target) > 40.0
				disp[i] = target if snap or absf(d - target) < 0.3 else lerpf(d, target, k)
			# A cooled cell stops glowing immediately. Water can leave an
			# eased tail behind a receding surface.
			if target > 0.0 or (not molten and d >= 0.4):
				if row_left < 0:
					row_left = i
				row_right = i
		if row_left >= 0:
			left = mini(left, row_left - row)
			right = maxi(right, row_right - row)
			first = mini(first, y)
			last = y
	if right < left:
		return Rect2()
	return Rect2(left * 16, first * 16, (right - left + 1) * 16, (last - first + 1) * 16)
