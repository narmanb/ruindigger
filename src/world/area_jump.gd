extends RefCounted
## Debug travel only. Resolve on the live grid at selection time. Never carve,
## regenerate, reveal a destination, or grant a lift to make a jump possible.
const WORKSHOP := 100   # first settlement; site i is WORKSHOP + i
const NONE := Vector2i(-1, -1)


static func destinations(mine: Node) -> Dictionary:
	if not OS.is_debug_build() or mine.ending or mine.player.dead or not mine.player.controls_enabled:
		return {}
	if mine.stage == "deep":
		return {Balance.Z_FIRST: "FIRST CIVILIZATION"}
	if mine.stage != "mine":
		return {}
	var choices := {}
	for z in [Balance.Z_DUST, Balance.Z_SPORE, Balance.Z_AQUEDUCT, Balance.Z_CRYSTAL, Balance.Z_ENGINE]:
		choices[z] = Balance.STRATUM_NAMES[z]
	var sites := Settlements.sites(mine.data)
	for i in sites.size():
		choices[WORKSHOP + i] = Settlements.label(sites[i])
	if mine.descent:
		choices[Balance.Z_FIRST] = "ANCIENT DESCENT"
	return choices


static func _safe(g: TerrainGrid, feet: Vector2i, zone: int, mine: Node) -> bool:
	if feet.y < 1 or not g.in_bounds(feet.x, feet.y + 1) or g.get_stratum(feet.x, feet.y) != zone:
		return false
	var floor_mat := g.get_mat(feet.x, feet.y + 1)
	if not Cell.supports(floor_mat) or floor_mat in [Cell.GAS, Cell.LOOSE]:
		return false
	for y in range(feet.y - 1, feet.y + 1):
		if g.is_solid(feet.x, y) or g.get_water(feet.x, y) or g.get_lava(feet.x, y) or g.get_sand(feet.x, y):
			return false
		if mine and mine.steam and mine.steam.density(Vector2i(feet.x, y)) > 0.0:
			return false
	if mine == null:
		return true   # generation audit, before actors exist
	for y in range(feet.y - 3, feet.y + 2):
		if mine.collapse.warns(Vector2i(feet.x, y)):
			return false
	for rock in mine.collapse.falling:
		if rock.x == feet.x and rock.y <= (feet.y + 1) * Balance.CELL:
			return false
	var centre := g.cell_center(feet) + Vector2.UP * (Player.HALF.y - Balance.CELL * 0.5)
	var clearance := Rect2(centre - Player.HALF, Player.HALF * 2.0).grow(Balance.CELL)
	for enemy in mine.enemies:
		if is_instance_valid(enemy) and enemy.has_method("hit_rect") and clearance.intersects(enemy.hit_rect()):
			return false
	for prop in mine.debris.props:
		if is_instance_valid(prop) and clearance.has_point(prop.global_position):
			return false
	for cloud in mine.gas.clouds:
		if centre.distance_to(cloud.pos) <= cloud.r + Player.HALF.y:
			return false
	return true


static func landing(mine: Node, zone: int) -> Vector2i:
	if not destinations(mine).has(zone):
		return NONE
	if zone >= WORKSHOP:
		return site_floor(mine.data, zone - WORKSHOP, mine)
	return find_floor(mine.data, zone, mine)


## Land on the settlement floor near its centre, never inside a jail bay.
static func site_floor(d: Dictionary, index: int, mine: Node = null) -> Vector2i:
	var site: Dictionary = Settlements.sites(d)[index]
	var jail: Rect2i = site.get("jail", Rect2i())
	var tries: Array[Vector2i] = []
	if Factions.hostile(Settlements.faction(site), "player"):
		# Hostile villages: arrive in the gateway, where guards warn before
		# they fight, instead of in the middle of the street.
		var mouth: Vector2i = site.mouth
		for x in Settlements.gate_cols(site):
			tries.append(Vector2i(x, mouth.y))
		# Gateway blocked: just outside the entrance, before the street itself.
		var out := -1 if Settlements.gate_left(site) else 1
		for k in 3:
			tries.append(mouth + Vector2i(out * k, 0))
	for dx in [0, -1, 1, -2, 2, -3, 3]:
		tries.append(site.centre + Vector2i(dx, 0))
	for c in tries:
		if not jail.has_point(c) and _safe(d.grid, c, site.zone, mine):
			return c
	return NONE


static func find_floor(d: Dictionary, zone: int, mine: Node = null) -> Vector2i:
	var g: TerrainGrid = d.grid
	# The two wings join freely. Use the shallowest safe approach on the
	# guaranteed route, outside the sealed relic room, from either side.
	if zone == Balance.Z_ENGINE:
		var best := NONE
		var top: int = d.zones[zone].rect.position.y
		for c: Vector2i in d.route:
			if c.y < top or (best != NONE and c.y >= best.y) or d.relic_room.has_point(c):
				continue
			if _safe(g, c, zone, mine):
				best = c
		return best
	var anchor: Vector2i = d.spawn
	var reach := Balance.JUMP_STATION_RADIUS
	if zone == Balance.Z_SPORE:
		anchor = d.relay
	elif zone in [Balance.Z_AQUEDUCT, Balance.Z_CRYSTAL]:
		for gate in d.gates:
			if gate.zone == zone:
				anchor = gate.lift
	elif zone == Balance.Z_FIRST and d.get("stage", "mine") == "mine":
		# Stay within interaction range. Only the normal warning can change stages.
		anchor = d.get("descent", NONE)
		if anchor == NONE:
			return NONE
		zone = Balance.Z_ENGINE
		reach = 2
	for step in range(reach + 1):
		for dx in [step, -step]:
			var c := anchor + Vector2i(dx, 0)
			if _safe(g, c, zone, mine):
				return c
	return NONE
