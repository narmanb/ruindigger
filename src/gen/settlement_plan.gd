extends RefCounted
## Pure selection from SettlementScan's stable zone/size/y/x order.
## The result contains only value types and fresh containers.
const FACTIONS := ["molefolk", "lizardfolk", "raiders"]


static func bounds(site: Dictionary) -> Rect2i:
	var room: Rect2i = site.rect
	# Include the outermost mouth column and all passage head/foot cells.
	return room.grow(1).merge(Rect2i(site.mouth, Vector2i.ONE))


static func choose(seed_value: int, contract: String, candidates: Array) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ 0x73697465 ^ hash(contract)
	var target := 2 if rng.randf() < Balance.SETTLEMENT_TWO_CHANCE else 1
	var chosen := []
	var factions := FACTIONS.duplicate()
	for slot in target:
		# One bounded pass per slot. Give each available zone equal weight.
		var pools := {}
		for site in candidates:
			if site.zone not in Balance.SETTLEMENT_ZONES or site.rect.size not in Balance.SETTLEMENT_SIZES:
				continue
			if not chosen.is_empty():
				if site.zone == chosen[0].zone or bounds(chosen[0]).grow(Balance.SETTLEMENT_GAP).intersects(bounds(site)):
					continue
			if not pools.has(site.zone):
				pools[site.zone] = []
			pools[site.zone].append(site)
		if pools.is_empty():
			break
		var zone: int = pools.keys()[rng.randi_range(0, pools.size() - 1)]
		var pool: Array = pools[zone]
		var site: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
		chosen.append({"zone": zone, "rect": site.rect, "mouth": site.mouth,
				"faction": factions.pop_at(rng.randi_range(0, factions.size() - 1))})
	return {"target": target, "shortfall": target - chosen.size(), "sites": chosen}
