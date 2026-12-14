extends RefCounted
## Final checks after trap sealing, rewards, props and water reservations.
static func check(gen: MineGenerator) -> String:
	var d := gen.data
	var claims := gen.space.rects_of("settlement")
	if not d.has("settlement"):
		return "" if claims.is_empty() else "orphan claim"
	var site: Dictionary = d.settlement
	var room: Rect2i = site.rect
	var box: Rect2i = site.bounds
	var mouth: Vector2i = site.mouth
	var g := gen.g
	if claims != [box] or site.zone not in Balance.SETTLEMENT_ZONES or site.has("faction"):
		return "claim or identity"
	for item in d.entities + d.finds + d.run_relics + d.water_props + d.get("lm_props", []):
		if box.has_point(item.cell) or box.has_point(item.get("module", Vector2i(-1, -1))):
			return "occupied"
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var i := g.idx(x, y)
			if g.ore[i] or g.water[i] or g.lava[i] or g.sand[i] or g.stratum[i] != site.zone:
				return "buffer"
	for x in range(mini(room.position.x, mouth.x), maxi(room.end.x, mouth.x + 1)):
		if not g.is_solid(x, mouth.y + 1) or not g.has_flag(x, mouth.y + 1, Cell.F_WATER_SAFE):
			return "floor"
		var start := room.position.y + 1 if x >= room.position.x and x < room.end.x else mouth.y - 1
		for y in range(start, mouth.y + 1):
			if g.get_mat(x, y) != Cell.AIR:
				return "headroom"
		if not Boulders.unsupported_mass(g, Vector2i(x, start - 1)).is_empty():
			return "ceiling"
	if not preload("res://src/gen/settlement_room.gd").dry_access(d, site.centre):
		return "escape"
	var sim := WaterSim.for_generation(g, d.seed)
	sim.wake_all()
	sim.step()
	if sim.last_moves or sim.drop_count():
		return "water moved"
	return ""
