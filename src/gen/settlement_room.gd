extends RefCounted
## One neutral workshop. Nothing is claimed until the reversible trial passes.
const Scan := preload("res://src/gen/settlement_scan.gd")
const Plan := preload("res://src/gen/settlement_plan.gd")


static func place(gen: MineGenerator) -> void:
	var scan := Scan.new()
	var pool := scan.compact_sites(gen)
	for attempt in mini(pool.size(), Balance.SETTLEMENT_TRIES):
		var draw := Plan.choose(gen.data.seed, gen.contract.get("id", "survey"), pool)
		var site: Dictionary = draw.sites[0]
		site.erase("faction")
		pool.erase(site)
		var bounds := Plan.bounds(site)
		# Also check the margins above and below a long passage.
		if not gen.space.fits(bounds, 0) or scan._flags(bounds, site.zone):
			continue
		if _try_room(gen, site, bounds):
			return


static func _try_room(gen: MineGenerator, site: Dictionary, bounds: Rect2i) -> bool:
	var g := gen.g
	var r: Rect2i = site.rect
	var mouth: Vector2i = site.mouth
	var left := mini(r.position.x, mouth.x)
	var right := maxi(r.end.x, mouth.x + 1)
	var cut := []
	for x in range(left, right):
		var height := r.size.y - 2 if x >= r.position.x and x < r.end.x else 2
		for y in range(mouth.y - height + 1, mouth.y + 1):
			if g.is_solid(x, y):
				cut.append(Vector2i(x, y))
	if cut.is_empty():
		return false
	# Only ore-free sediment or basalt can enter cut. Save both arrays
	# before the trial so even a failed trial preserves original HP.
	var mat := g.mat.duplicate()
	var hp := g.hp.duplicate()
	for c in cut:
		g.put(c.x, c.y, Cell.AIR)
	var centre := Vector2i(r.get_center().x, mouth.y)
	if not _stable(g, cut) or not dry_access(gen.data, centre):
		g.mat = mat
		g.hp = hp
		return false
	gen.space.claim(bounds, "settlement")
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			gen.no_feature[Vector2i(x, y)] = true
	for x in range(left, right):
		gen.support[Vector2i(x, mouth.y + 1)] = true
		for y in range(r.position.y, r.end.y):
			g.set_flag(x, y, Cell.F_WATER_SAFE | Cell.F_NO_RUBBLE)
	site.bounds = bounds
	site.centre = centre
	gen.data.settlement = site
	return true


static func _stable(g: TerrainGrid, cut: Array) -> bool:
	for c in cut:
		for delta in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var near: Vector2i = c + delta
			if g.get_mat(near.x, near.y) == Cell.HARD and not Boulders.unsupported_mass(g, near).is_empty():
				return false
	return true


static func dry_access(d: Dictionary, centre: Vector2i) -> bool:
	var g: TerrainGrid = d.grid
	var dc := DigCheck.new(g)
	dc.allow_ladder = true
	for i in g.mat.size():
		if g.water[i] or g.lava[i] or g.mat[i] == Cell.GAS:
			dc.kind[i] = DigCheck.BLOCKED
	var bounds := Rect2i(0, 0, g.w, g.h)
	return dc.connected(d.spawn, centre, bounds) and dc.connected(centre, d.lift, bounds)
