extends RefCounted
## Headless renderer contract. The companion fluid_capture scene checks the
## moving silhouettes through the real Compatibility renderer.

static func run(t: Node) -> void:
	t.section("Liquid visibility, contacts and hazard transitions")
	var host := Node2D.new()
	t.add_child(host)
	var g := TerrainGrid.new(100, 32)
	var water := WaterSim.new(g)
	var steam := SteamField.new(g)
	var lava := LavaSim.new(g, water, steam)
	var w := WaterRenderer.new()
	var l := LavaRenderer.new()
	host.add_child(w)
	host.add_child(l)
	w.setup(g, water, host)
	l.setup(g, lava, steam, host)
	var vp := host.get_viewport()
	var saved := vp.canvas_transform
	var low := Settings.low_effects()
	vp.canvas_transform = Transform2D.IDENTITY
	w._process(0.1)
	l._process(0.1)
	t.check(not w.front.visible and not w.back.visible and not l.body.visible, "dry composites hidden")
	t.check(w.sv.render_target_update_mode == SubViewport.UPDATE_DISABLED and
		l.sv.render_target_update_mode == SubViewport.UPDATE_DISABLED, "no dry field updates")
	g.set_sand(7, 6, Balance.SAND_MAX / 2 - 1)
	t.check(not w.resting(7, 5) and not l.resting(7, 5), "thin sand can take a pour")
	g.set_sand(7, 6, Balance.SAND_MAX / 2)
	t.check(w.resting(7, 5) and l.resting(7, 5), "half-full sand supports both liquids")
	for x in range(6, 9):
		g.set_water(x, 5, 64 if x == 7 else 8)
	w._process(0.1)
	t.check(w.front.visible and w.back.visible and w.sv.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
		"rewet resumes both layers")
	t.check(w.front.region_rect == w.back.region_rect and w.front.region_rect.size.x < 100 and
		w.field.draw_rect.has_point(g.cell_center(Vector2i(7, 5))), "tight crop spans the wet cells")
	t.check(w.pool_height(7, 5, 64) <= 5.0 and g.get_water(7, 5) == 64, "smooth the crest only for drawing")
	var a := g.cell_center(Vector2i(9, 8))
	var b := g.cell_center(Vector2i(9, 10))
	t.check(w.clear_path(a, b), "unbroken spout")
	g.set_mat(9, 9, Cell.HARD)
	t.check(not w.clear_path(a, b), "closed valve cuts the ribbon")
	g.set_mat(9, 9, Cell.AIR)
	g.set_sand(9, 9, 8)
	t.check(not w.clear_path(a, b), "no bridge through a pile")
	g.set_sand(9, 9, 0)
	g.set_lava(9, 9, Balance.LAVA_BURN_MIN)
	t.check(not w.clear_path(a, b) and w.resting(9, 8), "water cannot bridge molten lava")
	Settings.values.low_effects = true
	l._process(0.001)
	w._process(0.001)
	t.check(l.body.visible and l.glow.visible and l.sv.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
		"new burn hazard visible on first update")
	t.check(l.body_mat.get_shader_parameter("low_effects") and w.front_mat.get_shader_parameter("low_effects")
		and w.back_mat.get_shader_parameter("low_effects"), "reduced effects reach all composites")
	l._process(0.25)
	g.set_lava(9, 9, 0)
	g.set_mat(9, 9, Cell.HARD)
	steam.add(Vector2i(9, 8), 1.0)
	l._process(0.001)
	t.check(l.disp[g.idx(9, 9)] == 0.0 and not l.glow.visible and not l.body.visible,
		"quenched basalt loses its molten field immediately")
	t.check(l.vapour.visible and not steam.cells.is_empty(), "steam survives quenching")
	Settings.values.low_effects = false
	vp.canvas_transform = Transform2D(0.0, Vector2(-1000, 0))
	w._process(0.1)
	t.check(not w.back.visible and w.visible_water == 0, "pan to dry area")
	water.drop_pos.append(Vector2(1100, 95))
	water.drop_src.append(g.idx(68, 4))
	water.drop_vel.append(Vector2(0, 70))
	water.drop_vol.append(3)
	w._process(0.1)
	t.check(w.back.visible and w.field.draw_rect.has_point(water.drop_pos[0]), "flight alone wakes the field")
	vp.canvas_transform = Transform2D.IDENTITY.scaled(Vector2.ONE * 1.4)
	w._process(0.1)
	t.check(w.back.visible and w.sv.size.x < vp.get_visible_rect().size.x, "pan back and zoom reallocate correctly")
	t.check(not w.back_mat.get_shader_parameter("low_effects"), "restore effects without reloading")
	t.check(water.total() == 83 and lava.total() == 0, "rendering leaves volumes intact")
	Settings.values.low_effects = low
	vp.canvas_transform = saved
	host.free()
