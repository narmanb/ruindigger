extends "res://tests/settlement_report.gd"
## Use A's map matrix and fingerprint the generator around both scan and selection.
const Plan := preload("res://src/gen/settlement_plan.gd")
const ORE_FREE_COLUMN := 15
var outcomes := {}
var seen_zones := {}
var tested := 0


func _check_sites(gen: MineGenerator, result: Dictionary) -> bool:
	var id: String = gen.contract.id
	var key: int = gen.data.seed
	var original := var_to_bytes(result.sites)
	var plan := Plan.choose(key, id, result.sites)
	var replay := Plan.choose(key, id, result.sites)
	if var_to_bytes(plan) != var_to_bytes(replay) or original != var_to_bytes(result.sites):
		return false
	if bytes_to_var(var_to_bytes(plan)) != plan or plan.target not in [1, 2]:
		return false
	var expected := 0
	for row in result.rows:
		if row[4] in [12, 18]:
			expected += row[ORE_FREE_COLUMN]
	if expected != result.sites.size() or plan.shortfall != plan.target - plan.sites.size():
		return false
	if plan.sites.is_empty() != result.sites.is_empty() or plan.shortfall < 0:
		return false
	var factions := []
	for site in plan.sites:
		if site.zone not in [Balance.Z_DUST, Balance.Z_SPORE, Balance.Z_AQUEDUCT, Balance.Z_CRYSTAL]:
			return false
		if site.faction not in Plan.FACTIONS or site.faction in factions:
			return false
		var candidate: Dictionary = site.duplicate()
		candidate.erase("faction")
		if candidate not in result.sites:
			return false
		factions.append(site.faction)
		seen_zones[site.zone] = true
		var room: Rect2i = site.rect
		print("SITE ", key, " ", id, " ", site.faction, " ", site.zone, " ", room.position.x, " ", room.position.y, " ", room.size.x, " ", room.size.y, " ", site.mouth.x, " ", site.mouth.y)
	if plan.sites.size() == 2:
		var a: Dictionary = plan.sites[0]
		var b: Dictionary = plan.sites[1]
		if a.zone == b.zone or Plan.bounds(a).grow(Balance.SETTLEMENT_GAP).intersects(Plan.bounds(b)):
			return false
	factions.sort()
	var outcome := "+".join(factions)
	outcomes[outcome] = true
	print("PLAN ", key, " ", id, " ", plan.target, " ", plan.shortfall, " ", outcome)
	tested += 1
	return true


func _finish() -> bool:
	# Forced shortage, excluded zones, same-zone duplicates and close entrances.
	var first := {"zone": Balance.Z_DUST, "rect": Rect2i(10, 10, 12, 7), "mouth": Vector2i(27, 15)}
	var near := {"zone": Balance.Z_SPORE, "rect": Rect2i(40, 10, 12, 7), "mouth": Vector2i(34, 15)}
	var far := {"zone": Balance.Z_DUST, "rect": Rect2i(90, 10, 12, 7), "mouth": Vector2i(89, 15)}
	var banned := []
	for z in [Balance.Z_FIRST, Balance.Z_ENGINE]:
		var site := first.duplicate()
		site.zone = z
		banned.append(site)
	var exercised := false
	for key in 32:
		var empty := Plan.choose(key, "survey", banned)
		if empty.shortfall != empty.target or not empty.sites.is_empty():
			return false
		if Plan.choose(key, "survey", [first, far]).sites.size() != 1:
			return false
		var tight := Plan.choose(key, "survey", [first, near])
		if tight.sites.size() != 1 or tight.shortfall != tight.target - 1:
			return false
		exercised = exercised or tight.target == 2
	print("SELECTION ", tested, " ", outcomes.keys(), " zones=", seen_zones.keys(), " shortage=", exercised)
	return exercised and tested == 36 and seen_zones.size() == 4 and outcomes.has("molefolk") and outcomes.has("lizardfolk") and outcomes.has("lizardfolk+molefolk")
