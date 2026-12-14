extends RefCounted
## V7: one or two faction settlements in separate zones. Uses a private seeded
## stream, so no other generation stream moves. Every carve is a reversible
## trial: nothing is claimed until the room is stable and every settlement
## placed so far still has a dry path from spawn and back to the lift.
## A site that fails all its trials is skipped and logged as a shortfall.
const Scan := preload("res://src/gen/settlement_scan.gd")
const Plan := preload("res://src/gen/settlement_plan.gd")
const Room := preload("res://src/gen/settlement_room.gd")
const SALT := 0x73697437   # "sit7"


static func place(gen: MineGenerator) -> void:
	var d := gen.data
	d.settlements = []
	d.settlement_shortfall = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(d.seed) ^ SALT ^ hash(str(gen.contract.get("id", "survey")))
	var target := 2 if rng.randf() < Balance.SETTLEMENT_TWO_CHANCE else 1
	var factions: Array = Balance.SETTLEMENT_FACTIONS.duplicate()
	var sizes := []
	for f: String in factions:
		var s: Vector2i = Balance.SETTLEMENT_FOOTPRINTS[f]
		if s not in sizes:
			sizes.append(s)
	var scan := Scan.new()
	# One read-only scan before any cut. Later sites stay SETTLEMENT_GAP away
	# from earlier bounds, so the cells they test are unchanged by earlier cuts.
	var pools := scan.compact_pools(gen, sizes)
	var used_zones := []
	var placed_bounds := []
	var centres := []
	for slot in target:
		var faction: String = factions.pop_at(rng.randi_range(0, factions.size() - 1))
		var by_zone := {}
		for site: Dictionary in pools[Balance.SETTLEMENT_FOOTPRINTS[faction]]:
			if site.zone in used_zones or _near(Plan.bounds(site), placed_bounds):
				continue
			if not by_zone.has(site.zone):
				by_zone[site.zone] = []
			by_zone[site.zone].append(site)
		var done := false
		for attempt in Balance.SETTLEMENT_SLOT_TRIES:
			if by_zone.is_empty():
				break
			var keys := by_zone.keys()
			var zone: int = keys[rng.randi_range(0, keys.size() - 1)]
			var pool: Array = by_zone[zone]
			var pick: Dictionary = pool.pop_at(rng.randi_range(0, pool.size() - 1)).duplicate()
			if pool.is_empty():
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
	gen.data.settlements.append(site)
	return true
