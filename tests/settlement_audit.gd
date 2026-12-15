extends RefCounted
## Final checks after trap sealing, rewards, props and water reservations.
## V6: one neutral site under `settlement`. V7: `settlements`, one or two
## faction sites in different zones, at least SETTLEMENT_GAP apart.
static func check(gen: MineGenerator) -> String:
	var d := gen.data
	var claims := gen.space.rects_of("settlement")
	var sites := Settlements.sites(d)
	if Settlements.bounds(d) != claims:
		return "claim mismatch"
	if d.version >= MineGenerator.SETTLEMENTS:
		if not d.has("settlements") or d.has("settlement"):
			return "v7 data shape"
		if sites.size() + int(d.settlement_shortfall) != int(d.settlement_target) or int(d.settlement_target) not in [1, 2]:
			return "target"
		if gen.space.rects_of(preload("res://src/gen/settlement_sites.gd").RESERVE_KIND).size() > 0:
			return "village reserve not released"
	var seen_zones := []
	var seen_factions := []
	for i in sites.size():
		var site: Dictionary = sites[i]
		var issue := _site(gen, site)
		if issue != "":
			return "%s %s" % [Settlements.label(site), issue]
		if site.zone in seen_zones:
			return "shared zone"
		seen_zones.append(site.zone)
		if d.version >= MineGenerator.SETTLEMENTS:
			var f := Settlements.faction(site)
			if f not in Balance.SETTLEMENT_FACTIONS or f in seen_factions or site.id != i:
				return "faction identity"
			seen_factions.append(f)
			if site.rect.size.y != Balance.SETTLEMENT_HEIGHTS[f] or site.rect.size.x not in Balance.SETTLEMENT_WIDTHS:
				return "footprint"
			var issue_plots := _plots(gen, site, i)
			if issue_plots != "":
				return "%s %s" % [Settlements.label(site), issue_plots]
			if (f == "raiders") != site.has("jail"):
				return "jail presence"
			if site.has("jail"):
				var jail: Rect2i = site.jail
				if not site.rect.encloses(jail) or jail != Settlements.jail_rect(site.rect, site.mouth):
					return "jail bay"
		elif site.has("faction"):
			return "claim or identity"
		for j in i:
			if sites[j].bounds.grow(Balance.SETTLEMENT_GAP).intersects(site.bounds):
				return "too close"
	if sites.is_empty():
		return ""
	var sim := WaterSim.for_generation(gen.g, d.seed)
	sim.wake_all()
	sim.step()
	if sim.last_moves or sim.drop_count():
		return "water moved"
	return ""


static func _site(gen: MineGenerator, site: Dictionary) -> String:
	var d := gen.data
	var room: Rect2i = site.rect
	var box: Rect2i = site.bounds
	var mouth: Vector2i = site.mouth
	var g := gen.g
	if site.zone not in Balance.SETTLEMENT_ZONES:
		return "zone"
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
	return ""


## Plots recompute from their seed, stay inside the room, never overlap, keep
## the entrance open, and match each faction's rules.
static func _plots(gen: MineGenerator, site: Dictionary, index: int) -> String:
	var Sites := preload("res://src/gen/settlement_sites.gd")
	var room: Rect2i = site.rect
	var plots: Array = site.plots
	if plots != Settlements.layout(site.faction, room, site.mouth, Sites.plot_seed(gen, index)):
		return "plots not reproducible"
	var spec: Dictionary = Balance.SETTLEMENT_PLOTS[site.faction]
	var gate_left: bool = site.mouth.x < room.position.x
	var gate := Rect2i(room.position.x if gate_left else room.end.x - Balance.SETTLEMENT_GATE_W, room.position.y, Balance.SETTLEMENT_GATE_W, room.size.y)
	var counts := {}
	var last_end := -1
	for p: Dictionary in plots:
		var cols := Rect2i(p.x, room.position.y, p.w, room.size.y)
		if not room.encloses(cols) or cols.intersects(gate) or p.x < last_end:
			return "plot bounds"
		last_end = p.x + p.w
		counts[p.kind] = counts.get(p.kind, 0) + 1
		if p.kind != "jail" and int(spec.w[p.kind]) != p.w:
			return "plot width"
	for k: String in spec.need:
		if counts.get(k, 0) < spec.need.count(k):
			return "missing " + k
	for k: String in spec.once:
		if counts.get(k, 0) > 1:
			return "repeated " + k
	if (site.faction == "raiders") != (counts.get("jail", 0) == 1):
		return "jail plot"
	if site.has("jail"):
		var jail_plot: Array = plots.filter(func(p: Dictionary) -> bool: return p.kind == "jail")
		if jail_plot[0].x != site.jail.position.x or jail_plot[0].w != site.jail.size.x:
			return "jail plot position"
	return ""
