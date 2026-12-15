extends RefCounted
## V7: one or two faction villages in separate zones, each a seeded row of
## buildings (Settlements.layout) in a room of seeded width. Uses a private seeded
## stream, so no other generation stream moves. Every carve is a reversible
## trial: nothing is claimed until the room is stable and every settlement
## placed so far still has a dry path from spawn and back to the lift.
## A site that fails all its trials is skipped and logged as a shortfall.
const Scan := preload("res://src/gen/settlement_scan.gd")
const Plan := preload("res://src/gen/settlement_plan.gd")
const Room := preload("res://src/gen/settlement_room.gd")
const SALT := 0x73697437   # "sit7"
const RESERVE_SALT := 0x76726573   # "vres"
const RESERVE_KIND := "village_reserve"


## V8, run right after the route. The wings are narrow and later passes
## (landmarks, geodes, water pockets, ore) used to fill them, so deep villages
## were rare. With SETTLEMENT_DEEP_CHANCE, claim one village-sized site in a
## deep zone now (tallest faction height, seeded width) and keep features out
## of it. place() releases it and gives the first village that zone. Own RNG
## stream: no other generation stream moves.
static func reserve(gen: MineGenerator) -> void:
	var d := gen.data
	var rng := RandomNumberGenerator.new()
	rng.seed = int(d.seed) ^ RESERVE_SALT ^ hash(str(gen.contract.get("id", "survey")))
	if rng.randf() >= Balance.SETTLEMENT_DEEP_CHANCE:
		return
	var zones: Array = Balance.SETTLEMENT_DEEP_ZONES.duplicate()
	var order: Array = [zones.pop_at(rng.randi_range(0, zones.size() - 1))]
	order.append_array(zones)
	var h := 0
	for f: String in Balance.SETTLEMENT_HEIGHTS:
		h = maxi(h, int(Balance.SETTLEMENT_HEIGHTS[f]))
	var pools := Scan.new().village_pools(gen, [h], Balance.SETTLEMENT_WIDTHS)
	var want: int = Balance.SETTLEMENT_WIDTHS[rng.randi_range(1, Balance.SETTLEMENT_WIDTHS.size() - 1)]
	# Rooms of 18+ in either deep zone first; the 14-wide fallback only if
	# neither has one (a 14 room holds two or three buildings).
	var tries: Array = []
	for z: int in order:
		tries.append([z, Balance.SETTLEMENT_WIDTHS[1]])
	for z: int in order:
		tries.append([z, Balance.SETTLEMENT_WIDTHS[0]])
	for t: Array in tries:
		var z: int = t[0]
		var min_w: int = t[1]
		var w := -1
		for o: int in Balance.SETTLEMENT_WIDTHS:
			if o >= min_w and o <= want and not _in_zone(pools[Vector2i(o, h)], z, gen).is_empty():
				w = o
		if w < 0:
			for o: int in Balance.SETTLEMENT_WIDTHS:
				if o >= min_w and not _in_zone(pools[Vector2i(o, h)], z, gen).is_empty():
					w = o
					break
		if w < 0:
			continue
		var pool := _in_zone(pools[Vector2i(w, h)], z, gen)
		var pick: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
		var box := Plan.bounds(pick)
		if not gen.space.fits(box, 0):
			continue
		gen.space.claim(box, RESERVE_KIND, "deep_village")
		var marked: Array[Vector2i] = []
		for y in range(box.position.y, box.end.y):
			for x in range(box.position.x, box.end.x):
				var c := Vector2i(x, y)
				if not gen.no_feature.has(c):
					gen.no_feature[c] = true
					marked.append(c)
		gen.set_meta("village_reserve_marked", marked)
		d.village_reserve = {"zone": z, "rect": pick.rect, "mouth": pick.mouth, "bounds": box}
		return



static func _in_zone(pool: Array, z: int, gen: MineGenerator = null) -> Array:
	return pool.filter(func(site: Dictionary) -> bool: return site.zone == z and (gen == null or gen.space.fits(Plan.bounds(site), 0)))


## Undo reserve(): drop its claim and the no-feature marks it added, so the
## scan sees the held rock as ordinary free rock again.
static func _release(gen: MineGenerator) -> void:
	gen.space.claims = gen.space.claims.filter(func(c: Dictionary) -> bool: return c.kind != RESERVE_KIND)
	var marked: Array[Vector2i] = gen.get_meta("village_reserve_marked", [] as Array[Vector2i])
	for c in marked:
		gen.no_feature.erase(c)


static func place(gen: MineGenerator) -> void:
	var d := gen.data
	d.settlements = []
	d.settlement_shortfall = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(d.seed) ^ SALT ^ hash(str(gen.contract.get("id", "survey")))
	var target := 2 if rng.randf() < Balance.SETTLEMENT_TWO_CHANCE else 1
	var factions: Array = Balance.SETTLEMENT_FACTIONS.duplicate()
	var heights := []
	for f: String in factions:
		var fh: int = Balance.SETTLEMENT_HEIGHTS[f]
		if fh not in heights:
			heights.append(fh)
	var held: Dictionary = d.get("village_reserve", {})
	if not held.is_empty():
		_release(gen)
	var scan := Scan.new()
	# One read-only scan before any cut. Later sites stay SETTLEMENT_GAP away
	# from earlier bounds, so the cells they test are unchanged by earlier cuts.
	var pools := scan.village_pools(gen, heights, Balance.SETTLEMENT_WIDTHS)
	var used_zones := []
	var placed_bounds := []
	var centres := []
	for slot in target:
		var faction: String = factions.pop_at(rng.randi_range(0, factions.size() - 1))
		var h: int = Balance.SETTLEMENT_HEIGHTS[faction]
		# zone -> width -> candidates
		var by_zone := {}
		for w: int in Balance.SETTLEMENT_WIDTHS:
			for site: Dictionary in pools[Vector2i(w, h)]:
				if site.zone in used_zones or _near(Plan.bounds(site), placed_bounds):
					continue
				if not by_zone.has(site.zone):
					by_zone[site.zone] = {}
				if not by_zone[site.zone].has(w):
					by_zone[site.zone][w] = []
				by_zone[site.zone][w].append(site)
		var done := false
		# V8: the first village tries the held deep site first (widest room that
		# fits inside it), then falls back to the ordinary draw below.
		if slot == 0 and not held.is_empty() and by_zone.has(held.zone):
			var inside: Dictionary = {}
			var hb: Rect2i = held.bounds
			for w: int in by_zone[held.zone]:
				for site: Dictionary in by_zone[held.zone][w]:
					if hb.encloses(Plan.bounds(site)) and (inside.is_empty() or site.rect.size.x > inside.rect.size.x):
						inside = site
			if not inside.is_empty():
				var hpick := inside.duplicate()
				var hbox := Plan.bounds(hpick)
				hpick.faction = faction
				if gen.space.fits(hbox, 0) and not scan._flags(hbox, hpick.zone) and _carve(gen, hpick, hbox, centres):
					used_zones.append(hpick.zone)
					placed_bounds.append(hbox)
					centres.append(hpick.centre)
					done = true
		for attempt in Balance.SETTLEMENT_SLOT_TRIES:
			if done or by_zone.is_empty():
				break
			# Prefer zones with room for more than the smallest village.
			var keys := []
			for z: int in by_zone:
				for o: int in by_zone[z]:
					if o > Balance.SETTLEMENT_WIDTHS[0]:
						keys.append(z)
						break
			if keys.is_empty():
				keys = by_zone.keys()
			keys.sort()
			var zone: int = keys[rng.randi_range(0, keys.size() - 1)]
			var widths: Dictionary = by_zone[zone]
			# Roll a village size (never the smallest), then take the widest room
			# no wider than it, or the narrowest available if all are wider.
			var want: int = Balance.SETTLEMENT_WIDTHS[rng.randi_range(1, Balance.SETTLEMENT_WIDTHS.size() - 1)]
			var options := widths.keys()
			options.sort()
			var w: int = options[0]
			for o: int in options:
				if o <= want:
					w = o
			var pool: Array = widths[w]
			var pick: Dictionary = pool.pop_at(rng.randi_range(0, pool.size() - 1)).duplicate()
			if pool.is_empty():
				widths.erase(w)
				if widths.is_empty():
					by_zone.erase(zone)
			var box := Plan.bounds(pick)
			if not gen.space.fits(box, 0) or scan._flags(box, pick.zone):
				continue
			pick.faction = faction
			if _carve(gen, pick, box, centres):
				used_zones.append(pick.zone)
				placed_bounds.append(box)
				centres.append(pick.centre)
				done = true
				break
		if not done:
			d.settlement_shortfall += 1
	d.settlement_target = target


## Plot layouts use their own stream per site, so redesigning a village never
## moves where villages are placed.
static func plot_seed(gen: MineGenerator, index: int) -> int:
	return int(gen.data.seed) ^ 0x706c6f74 ^ hash(str(gen.contract.get("id", "survey"))) ^ ((index + 1) * 0x9e3779b1)


static func _near(box: Rect2i, placed: Array) -> bool:
	for other: Rect2i in placed:
		if other.grow(Balance.SETTLEMENT_GAP).intersects(box):
			return true
	return false


static func _carve(gen: MineGenerator, site: Dictionary, box: Rect2i, earlier: Array) -> bool:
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
	var mat := g.mat.duplicate()
	var hp := g.hp.duplicate()
	for c in cut:
		g.put(c.x, c.y, Cell.AIR)
	var centre := Vector2i(r.get_center().x, mouth.y)
	var ok := Room._stable(g, cut) and Room.dry_access(gen.data, centre)
	# Recheck every earlier site with this cut in place: approaches are
	# validated together, not one at a time.
	for c: Vector2i in earlier:
		ok = ok and Room.dry_access(gen.data, c)
	if not ok:
		g.mat = mat
		g.hp = hp
		return false
	var index: int = gen.data.settlements.size()
	gen.space.claim(box, "settlement", "%s_%d" % [site.faction, index])
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			gen.no_feature[Vector2i(x, y)] = true
	for x in range(left, right):
		gen.support[Vector2i(x, mouth.y + 1)] = true
		for y in range(r.position.y, r.end.y):
			g.set_flag(x, y, Cell.F_WATER_SAFE | Cell.F_NO_RUBBLE)
	site.bounds = box
	site.centre = centre
	site.id = index
	if site.faction == "raiders":
		site.jail = Settlements.jail_rect(r, mouth)
	site.plots = Settlements.layout(site.faction, r, mouth, plot_seed(gen, index))
	gen.data.settlements.append(site)
	return true
