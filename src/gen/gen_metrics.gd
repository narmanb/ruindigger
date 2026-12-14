class_name GenMetrics
extends RefCounted
## Diagnostics for a generated mine. Validity is DigCheck's job; these numbers
## describe *what kind of place* was generated, so sweeps can catch dull,
## unbalanced or broken layouts (and compare generator versions).


static func compute(data: Dictionary, geo: Geology = null) -> Dictionary:
	var g: TerrainGrid = data["grid"]
	var m := {}
	var doors: Dictionary = {}
	for c in data.get("door_cells", []):
		doors[c] = true
	m["route_cells"] = data.get("route", []).size()
	m["first_reward"] = first_reward_distance(g, data)
	for s in Balance.ZONE_COUNT:
		var st := _stratum_shape(g, data.zones[s].rect)
		m["s%d_spacious" % s] = st["spacious"]
		m["s%d_hrun" % s] = st["hrun"]
		m["s%d_vrun" % s] = st["vrun"]
		m["s%d_vmax" % s] = st["vmax"]
		m["s%d_open" % s] = st["open"]
		# what the zone is made of and what is in it (the wings must differ)
		m["s%d_open_pct" % s] = st["open_pct"]
		m["s%d_hard_pct" % s] = st["hard_pct"]
		m["s%d_water" % s] = st["water"]
		m["s%d_loose" % s] = st["loose"]
		m["s%d_ladders" % s] = st["ladders"]
	var w := _water(g)
	m["water_units"] = w["units"]
	m["water_bodies"] = w["bodies"]
	m["water_largest"] = w["largest"]
	m["water_max_column"] = w["max_column"]
	var o := _ore(g)
	m["ore_value"] = o["value"]
	for k in o["by_type"].keys():
		m["ore_%s" % Balance.ORE[k]["name"].to_lower()] = o["by_type"][k]
	m["props"] = data.get("water_props", []).size()
	var crawlers := 0
	var sentries := 0
	for e in data["entities"]:
		if e["type"] == "crawler":
			crawlers += 1
		elif e["type"] == "sentry":
			sentries += 1
	m["crawlers"] = crawlers
	m["sentries"] = sentries
	# planner-provided structure (absent on the legacy generator)
	var plan: Dictionary = data.get("plan", {})
	m["chambers"] = plan.get("chambers", []).size()
	m["archetypes"] = plan.get("archetype_count", 0)
	m["branches"] = plan.get("branches", 0)
	m["loops"] = plan.get("loops", 0)
	m["landmarks"] = data.get("landmarks", []).size()
	m["water_features"] = data.get("water_features", []).size()
	m["gen_ms"] = data.get("gen_ms", 0)
	# dig-first traversal (DigCheck: starting drill, no ladder energy)
	var dc := DigCheck.new(g, doors)
	var from_spawn := dc.costs_from(data["spawn"])
	m["dig_down_s"] = _near(dc, from_spawn, data["door_outside"])
	m["climb_up_s"] = data.get("climb_up_s", -1.0)
	dc.allow_ladder = true
	var ok := dc.escape_set(data["lift"], 1, true)
	var reachable := dc.costs_from(data.spawn)
	var traps := 0
	for i in g.w * g.h:
		if reachable[i] < DigCheck.UNREACHED and ok[i] == 0:
			traps += 1
	m["traps"] = traps
	m["traps_sealed"] = data.get("traps_sealed", 0)
	m["slivers_sealed"] = data.get("slivers_sealed", 0)
	m["version"] = data.version
	var wp: Dictionary = data.get("world_plan", {})
	m["family"] = wp.get("family", -1)
	m["crossings"] = wp.get("crossings", []).size()
	m["fault_drop"] = wp.get("fault", Rect2i()).size.y
	m["edges"] = wp.get("edges", []).size()
	m["failed_edges"] = wp.get("errors", []).size()
	m["min_wing_area"] = mini(data.zones[Balance.Z_AQUEDUCT].rect.get_area(), data.zones[Balance.Z_CRYSTAL].rect.get_area())
	m["chamber_fixes"] = plan.get("chamber_fixes", 0)
	m["overlaps"] = plan.get("overlaps", []).size()
	m["descent"] = int(data.has("descent"))
	m["no_ladder_gates"] = 0
	for gate in data.gates:
		if from_spawn[g.idx(gate.lift.x, gate.lift.y)] < DigCheck.UNREACHED:
			m.no_ladder_gates += 1
	m["find_cost_s"] = 0.0
	for f in data.finds:
		m.find_cost_s = maxf(m.find_cost_s, reachable[g.idx(f.cell.x, f.cell.y)])
	m["capacity_errors"] = 0
	m["spring"] = 0
	m["bonanza"] = 0
	m["spore_encounter"] = 0
	for wf in data.water_features:
		if wf.get("catch", "") == "spring":
			m.spring += 1
			m.bonanza += int(wf.bonanza)
		if wf.get("capacity", wf.volume) < wf.volume or wf.settled_volume < wf.volume:
			m.capacity_errors += 1
		var c: Vector2i = wf.rect.get_center()
		if wf.kind != "pocket" and wf.cells >= 20 and g.get_stratum(c.x, c.y) == Balance.Z_SPORE:
			m.spore_encounter = 1
	m["at_rest"] = int(data.get("water_at_rest", true))
	m["branch_depth"] = _branch_depth(data)
	if geo:
		m.merge(_geology(g, geo))
	var spore_y: int = data.zones[Balance.Z_SPORE].rect.position.y
	var deep_ladders := 0
	for y in range(spore_y, g.h):
		for x in g.w:
			if g.get_mat(x, y) == Cell.LADDER:
				deep_ladders += 1
	m["deep_ladders"] = deep_ladders
	var route: Array = data.get("route", [])
	var solid := 0
	var deep := 0
	for c in route:
		if c.y >= spore_y:
			deep += 1
			if g.is_solid(c.x, c.y):
				solid += 1
	m["route_dig_pct"] = 100.0 * solid / maxi(deep, 1)
	var styles: Dictionary = plan.get("shaft_styles", {})
	for k in ["ladder", "ledges", "open", "plug"]:
		m["shaft_" + k] = styles.get(k, 0)
	m["corridor_plugs"] = plan.get("corridor_plugs", 0)
	return m


static func _near(dc: DigCheck, dist: PackedFloat32Array, b: Vector2i) -> float:
	var best := DigCheck.UNREACHED
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			best = minf(best, dist[(b.y + dy) * dc.W + b.x + dx])
	return best if best < DigCheck.UNREACHED else -1.0


## Shortest guaranteed-traversal path (RouteCheck model) from spawn to target.
static func route_length(g: TerrainGrid, a: Vector2i, b: Vector2i, open_cells: Dictionary) -> int:
	var dist: Dictionary = {a: 0}
	var q: Array[Vector2i] = [a]
	var head := 0
	while head < q.size():
		var c: Vector2i = q[head]
		head += 1
		if c == b or (absi(c.x - b.x) <= 1 and absi(c.y - b.y) <= 1):
			return dist[c]
		for n in RouteCheck._neighbours(g, c, open_cells):
			if not dist.has(n):
				dist[n] = dist[c] + 1
				q.append(n)
	return -1


## Walking distance (open cells) from spawn to the first exposed ore or cache.
static func first_reward_distance(g: TerrainGrid, data: Dictionary) -> int:
	var caches: Dictionary = {}
	for e in data["entities"]:
		if e["type"] == "cache":
			caches[e["cell"]] = true
	var start: Vector2i = data["spawn"]
	var dist: Dictionary = {start: 0}
	var q: Array[Vector2i] = [start]
	var head := 0
	while head < q.size():
		var c: Vector2i = q[head]
		head += 1
		if caches.has(c):
			return dist[c]
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if g.is_solid(n.x, n.y):
				if g.get_ore(n.x, n.y) != 0:
					return dist[c] + 1
				continue
			if not dist.has(n):
				dist[n] = dist[c] + 1
				q.append(n)
	return -1


static func _stratum_shape(g: TerrainGrid, zr: Rect2i) -> Dictionary:
	var y0: int = maxi(12, zr.position.y)
	var y1: int = zr.end.y
	var x_lo: int = zr.position.x
	var x_hi: int = zr.end.x
	var cells := 0
	var hard := 0
	var solid_n := 0
	var water := 0
	var loose := 0
	var ladders := 0
	for y in range(y0, y1):
		for x in range(x_lo, x_hi):
			var mm := g.get_mat(x, y)
			cells += 1
			water += g.get_water(x, y)
			if mm == Cell.LADDER:
				ladders += 1
			if mm == Cell.LOOSE:
				loose += 1
			if Cell.is_solid(mm):
				solid_n += 1
				if mm == Cell.HARD:
					hard += 1
	var open := 0
	var spacious := 0
	var hruns: Array[int] = []
	var vruns: Array[int] = []
	for y in range(y0, y1):
		var run := 0
		for x in range(x_lo, x_hi + 1):
			var o := x < x_hi and not g.is_solid(x, y)
			if o:
				open += 1
				run += 1
				var cnt := 0
				for dy in range(-2, 3):
					for dx in range(-2, 3):
						if not g.is_solid(x + dx, y + dy):
							cnt += 1
				if cnt >= 20:
					spacious += 1
			elif run > 0:
				hruns.append(run)
				run = 0
	var vmax := 0
	for x in range(x_lo, x_hi):
		var run2 := 0
		for y in range(y0, y1 + 1):
			if y < y1 and not g.is_solid(x, y) and g.get_mat(x, y) != Cell.LADDER:
				run2 += 1
			elif run2 > 0:
				vruns.append(run2)
				vmax = maxi(vmax, run2)
				run2 = 0
	return {"open": open, "spacious": spacious, "hrun": _mean(hruns), "vrun": _mean(vruns), "vmax": vmax,
		"open_pct": snappedf(100.0 * (cells - solid_n) / maxi(cells, 1), 0.1), "hard_pct": snappedf(100.0 * hard / maxi(solid_n, 1), 0.1),
		"water": water, "loose": loose, "ladders": ladders}


static func _mean(a: Array[int]) -> float:
	if a.is_empty():
		return 0.0
	var t := 0
	for v in a:
		t += v
	return snappedf(float(t) / a.size(), 0.01)


static func _water(g: TerrainGrid) -> Dictionary:
	var units := 0
	var seen: Dictionary = {}
	var bodies := 0
	var largest := 0
	var max_col := 0
	for x in g.w:
		var col := 0
		for y in g.h:
			var v := g.get_water(x, y)
			units += v
			if v >= Balance.WATER_MAX / 2:
				col += 1
				max_col = maxi(max_col, col)
			else:
				col = 0
	for y in g.h:
		for x in g.w:
			var c := Vector2i(x, y)
			if seen.has(c) or g.get_water(x, y) < Balance.WATER_MAX / 2:
				continue
			bodies += 1
			var size := 0
			var q: Array[Vector2i] = [c]
			seen[c] = true
			while not q.is_empty():
				var cc: Vector2i = q.pop_back()
				size += 1
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n: Vector2i = cc + d
					if not seen.has(n) and g.get_water(n.x, n.y) >= Balance.WATER_MAX / 2:
						seen[n] = true
						q.append(n)
			largest = maxi(largest, size)
	return {"units": units, "bodies": bodies, "largest": largest, "max_column": max_col}


static func _ore(g: TerrainGrid) -> Dictionary:
	var value := 0
	var by_type: Dictionary = {}
	for i in g.ore.size():
		var o: int = g.ore[i]
		if o == 0 or not Cell.is_solid(g.mat[i]):
			continue
		var info: Dictionary = Balance.ORE[o]
		value += int(info["value"]) * int(info["drops"])
		by_type[o] = int(by_type.get(o, 0)) + 1
	return {"value": value, "by_type": by_type}


## Maximum Manhattan offset of a side-room centre from the nearest carved
## backbone cell. This is geometric depth. find_cost_s measures play cost.
static func _branch_depth(data: Dictionary) -> int:
	var farthest := 0
	for room in data.plan.chambers:
		if room.backbone:
			continue
		var p: Vector2i = room.rect.get_center()
		var nearest := Balance.MAP_W + Balance.MAP_H
		for c in data.route:
			nearest = mini(nearest, absi(c.x - p.x) + absi(c.y - p.y))
		farthest = maxi(farthest, nearest)
	return farthest


## Use the same seed-derived fields on the V2 control. Never count bedrock,
## empty space or protected structures as potential hosts for mineral veins.
static func _geology(g: TerrainGrid, geo: Geology) -> Dictionary:
	var host := 0
	var ore := 0
	var rock_grade := 0.0
	var ore_grade := 0.0
	var faults := 0
	var broken := 0
	var intact := 0
	var open := 0
	var hard := 0
	var strength := 0.0
	var loose := 0
	var weakness := 0.0
	for i in range(12 * g.w, g.mat.size()):
		var m := g.mat[i]
		if g.flags[i] & Cell.F_PROTECTED or m == Cell.BEDROCK:
			continue
		if geo.fracture[i] > 0.6:
			faults += 1
			broken += int(not Cell.is_solid(m))
		else:
			intact += 1
			open += int(not Cell.is_solid(m))
		if m == Cell.LOOSE:
			loose += 1
			weakness += geo.erosion[i]
		if m == Cell.HARD:
			hard += 1
			strength += geo.hardness[i]
		if m != Cell.SOFT and m != Cell.HARD:
			continue
		host += 1
		rock_grade += geo.mineral[i]
		if g.ore[i]:
			ore += 1
			ore_grade += geo.mineral[i]
	return {"ore_enrichment": (ore_grade / maxi(1, ore)) / maxf(0.001, rock_grade / maxi(1, host)),
		"fault_open_pp": 100.0 * (float(broken) / maxi(1, faults) - float(open) / maxi(1, intact)),
		"hard_strength": strength / maxi(1, hard), "loose_erosion": weakness / maxi(1, loose)}
