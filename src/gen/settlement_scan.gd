extends RefCounted
## Read-only scan of a finished main mine. Never reserves space or consumes RNG.
const CLAIM := 1
const ROUTE := 2
const HAZARD := 4
const OCCUPIED := 8
const SEAM := 16
const ORE := 32
const REASONS := ["claimed", "route", "hazard", "occupied", "seam", "floor", "access"]
const REACH := Balance.SETTLEMENT_REACH
var conflicts := 0
var g: TerrainGrid
var mask := PackedByteArray()
var reachable: PackedFloat32Array
var escape: PackedByteArray


func _prepare(gen: MineGenerator, live: bool = false) -> void:
	g = gen.g
	mask.resize(g.mat.size())
	mask.fill(0)
	for claim in gen.space.claims:
		var box: Rect2i = claim.rect.intersection(Rect2i(0, 0, g.w, g.h))
		for y in range(box.position.y, box.end.y):
			for x in range(box.position.x, box.end.x):
				mask[g.idx(x, y)] |= CLAIM
	for cells in [gen.reserved, gen.support, gen.no_feature, gen.sealed]:
		for c in cells:
			if g.in_bounds(c.x, c.y):
				mask[g.idx(c.x, c.y)] |= ROUTE
	var d := gen.data
	for item in d.entities + d.get("finds", []) + d.get("run_relics", []) + d.get("water_props", []) + d.get("lm_props", []):
		for key in ["cell", "module"]:
			if item.has(key):
				var c: Vector2i = item[key]
				mask[g.idx(c.x, c.y)] |= OCCUPIED
	var dc := DigCheck.new(g) if not live else null
	for i in g.mat.size():
		if g.flags[i] & (Cell.F_PROTECTED | Cell.F_WATER_SAFE):
			mask[i] |= ROUTE
		if g.mat[i] not in [Cell.SOFT, Cell.HARD, Cell.AIR] or g.water[i] or g.lava[i] or g.sand[i]:
			mask[i] |= HAZARD
		if dc and (g.water[i] or g.lava[i] or g.mat[i] == Cell.GAS):
			dc.kind[i] = DigCheck.BLOCKED
		if g.ore[i]:
			mask[i] |= ORE
	if live:
		return
	dc.allow_ladder = true
	escape = dc.escape_set(d.lift, 1, true)
	reachable = dc.costs_from(d.spawn)


# Classify each origin once, using the same priority regardless of scan order.
func _flags(box: Rect2i, zone: int) -> int:
	var flags := 0
	for y in range(box.position.y, box.end.y):
		var start := y * g.w + box.position.x
		for i in range(start, start + box.size.x):
			flags |= mask[i]
			if flags & CLAIM:
				return CLAIM
			if g.stratum[i] != zone:
				flags |= SEAM
	return flags


# Side doorway on the lowest standing row. A two-cell-high connector must
# have rock underfoot all the way to existing dry air with two-way access.
func _mouth(r: Rect2i, zone: int, forbid_ore: bool) -> Vector2i:
	var y := r.end.y - 2
	for side in [-1, 1]:
		var x: int = r.position.x - 1 if side < 0 else r.end.x
		for step in REACH:
			if x < 3 or x >= g.w - 3:
				break
			var i := y * g.w + x
			var flags := mask[i] | mask[i - g.w] | mask[i + g.w]
			if (flags & ~ORE) or (forbid_ore and flags & ORE) or not Cell.is_solid(g.mat[i + g.w]):
				break
			if g.stratum[i] != zone or g.stratum[i - g.w] != zone or g.stratum[i + g.w] != zone:
				break
			if g.mat[i] == Cell.AIR and g.mat[i - g.w] == Cell.AIR and (reachable.is_empty() or (reachable[i] < DigCheck.UNREACHED and escape[i])):
				return Vector2i(x, y)
			x += side
	return Vector2i(-1, -1)


func scan(gen: MineGenerator, sizes: Array = Balance.SETTLEMENT_SIZES) -> Dictionary:
	conflicts = 0
	var sites := []
	if gen.data.version != MineGenerator.EXPANDED:
		return {"rows": [], "sites": sites}
	_prepare(gen)
	var rows := []
	for z in Balance.SETTLEMENT_ZONES:
		var region: Rect2i = gen.world.zones[z].rect
		for size in sizes:
			var counts := PackedInt32Array()
			counts.resize(REASONS.size())
			var tested := 0
			var candidates := 0
			var clean := 0
			var example := Vector2i(-1, -1)
			var entrance := example
			for y in range(region.position.y + 1, region.end.y - size.y):
				for x in range(region.position.x + 1, region.end.x - size.x):
					tested += 1
					var r := Rect2i(Vector2i(x, y), size)
					var flags := _flags(r.grow(1), z)
					if flags & ~ORE:
						for k in 5:
							if flags & (1 << k):
								counts[k] += 1
								break
						continue
					var floor_start: int = (r.end.y - 1) * g.w + x
					var supported := true
					for i in range(floor_start, floor_start + size.x):
						if not Cell.is_solid(g.mat[i]):
							supported = false
							break
					if not supported:
						counts[5] += 1
						continue
					var mouth := _mouth(r, z, false)
					if mouth.x < 0:
						counts[6] += 1
						continue
					if not gen.space.fits(r, 1):
						conflicts += 1
						push_error("Unexpected claim conflict")
						continue
					candidates += 1
					if candidates == 1:
						example = r.position
						entrance = mouth
					if not (flags & ORE):
						var dry := _mouth(r, z, true)
						if dry.x >= 0:
							clean += 1
							if size in Balance.SETTLEMENT_SIZES:
								sites.append({"zone": z, "rect": r, "mouth": dry})
							if clean == 1:
								example = r.position
								entrance = dry
			var row := [gen.data.seed, gen.contract.id, gen.data.world_plan.name, Balance.STRATUM_NAMES[z], size.x, size.y, tested]
			rows.append(row + Array(counts) + [candidates, clean, example.x, example.y, entrance.x, entrance.y])
	return {"rows": rows, "sites": sites}


## Live V6 pass before finds and props. A summed-area mask rejects blocked
## boxes in constant time. Defer pathfinding until the actual cut exists.
func compact_sites(gen: MineGenerator) -> Array:
	var size: Vector2i = Balance.SETTLEMENT_SIZES[0]
	return compact_pools(gen, [size])[size]


## Same rules for several footprints at once (V7). One mask and one summed
## table per zone serve every size; each pool keeps zone, y, x order.
func compact_pools(gen: MineGenerator, sizes: Array) -> Dictionary:
	reachable = PackedFloat32Array()
	_prepare(gen, true)
	var pools := {}
	for size in sizes:
		pools[size] = []
	var stride := g.w + 1
	var sums := PackedInt32Array()
	sums.resize(stride * (g.h + 1))
	for z in Balance.SETTLEMENT_ZONES:
		var region: Rect2i = gen.world.zones[z].rect
		_sum_zone(sums, region, z)
		for size: Vector2i in sizes:
			var sites: Array = pools[size]
			for y in range(region.position.y + 1, region.end.y - size.y):
				var bottom := (y + size.y + 1) * stride
				var top := (y - 1) * stride
				for x in range(region.position.x + 1, region.end.x - size.x):
					var right := x + size.x + 1
					if sums[bottom + right] - sums[top + right] != sums[bottom + x - 1] - sums[top + x - 1]:
						continue
					var r := Rect2i(Vector2i(x, y), size)
					var supported := true
					for col in range(x, r.end.x):
						if not g.is_solid(col, r.end.y - 1):
							supported = false
							break
					if not supported:
						continue
					var mouth := _mouth(r, z, true)
					if mouth.x >= 0:
						sites.append({"zone": z, "rect": r, "mouth": mouth})
	return pools


# Summed-area table of blocked cells (mask or foreign biome) for one zone.
func _sum_zone(sums: PackedInt32Array, region: Rect2i, z: int) -> void:
	var stride := g.w + 1
	# Zero the top and left padding even when nominal zones touch.
	for x in range(region.position.x, region.end.x + 1):
		sums[region.position.y * stride + x] = 0
	for y in range(region.position.y, region.end.y):
		var total := 0
		var line := (y + 1) * stride
		sums[line + region.position.x] = 0
		for x in range(region.position.x, region.end.x):
			var i := y * g.w + x
			if mask[i] or g.stratum[i] != z:
				total += 1
			sums[line + x + 1] = sums[line - stride + x + 1] + total


## V7 villages: every width for each height, same rules as compact_pools.
## A wider box contains the narrower one at the same origin, so the first
## blocked or unsupported width ends the search there. Keys are Vector2i(w, h).
func village_pools(gen: MineGenerator, heights: Array, widths: Array) -> Dictionary:
	reachable = PackedFloat32Array()
	_prepare(gen, true)
	var pools := {}
	var ws := widths.duplicate()
	ws.sort()
	for h: int in heights:
		for w: int in ws:
			pools[Vector2i(w, h)] = []
	var stride := g.w + 1
	var sums := PackedInt32Array()
	sums.resize(stride * (g.h + 1))
	for z in Balance.SETTLEMENT_ZONES:
		var region: Rect2i = gen.world.zones[z].rect
		_sum_zone(sums, region, z)
		for h: int in heights:
			for y in range(region.position.y + 1, region.end.y - h):
				var bottom := (y + h + 1) * stride
				var top := (y - 1) * stride
				var floor_row := (y + h - 1) * g.w
				for x in range(region.position.x + 1, region.end.x - int(ws[0])):
					var left := sums[bottom + x - 1] - sums[top + x - 1]
					var solid_to := x
					for w: int in ws:
						if x + w >= region.end.x:
							break
						var right := x + w + 1
						if sums[bottom + right] - sums[top + right] != left:
							break
						while solid_to < x + w and Cell.is_solid(g.mat[floor_row + solid_to]):
							solid_to += 1
						if solid_to < x + w:
							break
						var r := Rect2i(x, y, w, h)
						var mouth := _mouth(r, z, true)
						if mouth.x >= 0:
							pools[Vector2i(w, h)].append({"zone": z, "rect": r, "mouth": mouth})
	return pools
