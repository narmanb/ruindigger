extends RefCounted
## Regression coverage for city plans and the actual powered exit.
## godot --headless res://tests/test_runner.tscn -- suite=city
const Report := preload("res://tests/load_report.gd")


static func run(t: Node) -> void:
	if t.args.has("route_seed"):
		await _expedition(t, int(t.args.route_seed))
		return
	t.section("First Civilization V2 layouts")
	var families := {}
	# 166 and 222732 previously exhausted the random sluice search.
	for s in [1, 2, 3, 4, 5, 21, 166, 222732]:
		var gen := FirstCivGenerator.new()
		var d := gen.generate(FirstCivGenerator.deep_seed(s))
		var fp := Report.fingerprint(d)
		_plan(t, d, s)
		var again := gen.generate(FirstCivGenerator.deep_seed(s))
		t.check(fp == Report.fingerprint(again), "same terrain, room plan, links, reward sites and machinery on repeat generation")
		families[[d.city.name, d.city.plant_left]] = true
	t.check(families.size() == 6, "three city families with the plant in either wing")
	t.section("Walk the plant route, operate both valves and leave by the Transit Gate")
	for s in [1, 5, 4]:
		await _expedition(t, s)
	t.section("Working crossings and sealed rewards")
	await _optional(t, 2)


static func _plan(t: Node, d: Dictionary, s: int) -> void:
	var tag := "seed %d " % s
	var g: TerrainGrid = d.grid
	var city: Dictionary = d.city
	t.check(d.valid and d.repairs == 0 and city.errors.is_empty() and d.plan.overlaps.is_empty(), tag + "valid plan with disjoint claims")
	t.check(d.power_route.seconds > 0 and d.power_route.seconds <= Balance.DEEP_DIG_BUDGET, tag + "priced route includes both consoles and engine spin-up")
	var door: Vector2i = d.plant.door
	var stops: Array = d.power_route.consoles
	t.check(door.distance_squared_to(stops[0]) < door.distance_squared_to(stops[1]), tag + "use the near valve first in either orientation")
	var totals := 0
	for units in g.water:
		totals += units
	t.check(d.sluices > 0 and d.quench_pairs > 0 and totals == d.water_total, tag + "both service reservoirs exist and all water is accounted for")
	var reached := {"arrival": true}
	var connected := true
	var breach := false
	for edge in city.links:
		connected = connected and edge.a == city.nodes[edge.from].ports[edge.port] and edge.b == city.nodes[edge.to].ports[edge.from] and edge.a.y == edge.b.y
		for i in absi(edge.a.x - edge.b.x) + 1:
			var x: int = edge.a.x + i * signi(edge.b.x - edge.a.x)
			var y: int = edge.a.y
			if i == edge.plug:
				breach = true
				connected = connected and g.get_mat(x, y) == Cell.CRACKED and not g.has_flag(x, y, Cell.F_PROTECTED)
			else:
				connected = connected and RouteCheck.body_ok(g, x, y)
			connected = connected and not g.get_water(x, y) and not g.get_lava(x, y)
	for i in city.nodes.size():
		for edge in city.links:
			if reached.has(edge.from) or reached.has(edge.to):
				reached[edge.from] = true
				reached[edge.to] = true
	t.check(connected and breach, tag + "every link meets two ports, with dry headroom or a breakable wall")
	t.check(reached.size() == city.nodes.size() and city.links.size() > city.nodes.size(), tag + "a connected network with alternate routes")
	var walk := RouteCheck.reachable(g, d.spawn)
	t.check(walk.has(d.gate) and walk.has(d.first_light_seat) and walk.has(d.power_route.consoles[0]) and walk.has(d.power_route.consoles[1]), tag + "all objectives can be reached without digging")
	# Attack the foot of every shaft on a copy. The same ledges
	# must carry a stranded player up to the plant without any ladders.
	var damaged := TerrainGrid.from_dict(g.to_dict())
	for shaft in city.shafts:
		for y in range(shaft.top - 2, shaft.bottom + 1):
			damaged.set_mat(shaft.x, y, Cell.AIR)
	var back := RouteCheck.reachable(damaged, d.gate)
	t.check(back.has(d.spawn) and back.has(stops[0]) and back.has(stops[1]) and back.has(d.first_light_seat), tag + "all liftways lost, return from the cold gate to the plant via side ledges")
	var unique := {}
	var rewards := true
	var rooms := true
	for v in city.districts:
		unique[v.kind] = true
		rooms = rooms and v.rooms.size() >= 3 and v.ports.size() >= 1 and DeepDecor.RELIEFS.has(v.feature)
		if v.has("seal"):
			rewards = rewards and g.get_mat(v.seal.x, v.seal.y) == Cell.CRACKED and g.get_ore(v.seal.x, v.seal.y) == v.ore
			rewards = rewards and not walk.has(v.cache) and RouteCheck.body_ok(g, v.cache.x, v.cache.y)
	t.check(rooms and unique.size() == city.districts.size() and unique.has_all(["temple", "station", "forge", "archive", "pumps"]), tag + "distinct districts, upper galleries and central halls")
	t.check(rewards, tag + "sealed rooms require drilling and contain the planned mineral")
	t.check(d.bridges.size() >= 2 and d.finds[0].cell == d.first_light_seat, tag + "service basins and the First Light shrine")


static func _load(t: Node, s: int) -> Node:
	Game.contract = Balance.CONTRACTS[0].duplicate()
	Game.contract.seed = s
	Game.start_run(false)
	Game.run.stage = "deep"
	Game.run.depth_offset = Balance.MAP_H
	Game.run.no_pressure = true
	await Game.goto("mine", true)
	await t._frames(6)
	var m: Node = Game.current
	m.player.invuln = 1e9
	return m


# Follow the actual collision map from spawn. Only the optional feature
# fixtures below reposition the player. Fail at a bounded, named waypoint.
static func _walk(t: Node, p: Player, x: int, jump := false) -> bool:
	var target := (x + 0.5) * Balance.CELL
	var frames := 180 + absi(x - p.feet_cell().x) * 8
	var dir := signf(target - p.global_position.x)
	for i in frames:
		if t.args.has("trace") and (i % 45 == 0 or (jump and i < 65 and i % 3 == 0)):
			print("WAY ", x, " step ", i, " at ", p.global_position, " speed ", p.velocity, " grounded ", p.is_on_floor(), " wet ", p.in_water, " jet ", p.jet_ready)
		var remaining := dir * (target - p.global_position.x)
		if remaining < 5.0:
			p.input_override = {"x": 0.0}
			return true
		p.input_override = {"x": dir, "jump": jump, "jump_just": jump and i == 0}
		await t.get_tree().physics_frame
	t.check(false, "walk to column %d stopped at %s" % [x, p.feet_cell()])
	return false


static func _descend(t: Node, p: Player, x: int, y: int) -> bool:
	if not await _walk(t, p, x):
		return false
	var target := (y + 1) * Balance.CELL - Player.HALF.y - 0.5
	var used_ladder := false
	for frame in 740:
		if p.global_position.y >= target - 3.0:
			p.input_override = {"x": 0.0}
			t.check(used_ladder and p.feet_cell().y == y, "climbed to the landing at row %d" % y)
			return true
		p.input_override = {"y": 1.0}
		await t.get_tree().physics_frame
		used_ladder = used_ladder or p.on_ladder
	t.check(false, "could not descend shaft %d to %d from %s" % [x, y, p.feet_cell()])
	return false


static func _use(t: Node, m: Node, kind: String) -> bool:
	var p: Player = m.player
	p.input_override = {"x": 0.0}
	await t._frames(8)
	var it: Dictionary = m.nearest_interactable(p)
	var ok: bool = it.get("kind", "") == kind
	t.check(ok, "expected %s at %s, got %s" % [kind, p.feet_cell(), it.get("kind", "nothing")])
	if not ok:
		return false
	p.input_override = {"interact_just": true}
	await t._frames(2)
	return true


static func _expedition(t: Node, s: int) -> void:
	var m := await _load(t, s)
	var d: Dictionary = m.data
	print("CITY expedition ", s, " ", d.city.name, " west plant=", d.city.plant_left)
	var p: Player = m.player
	var shaft: int = d.city.shafts[0 if d.city.plant_left else 1].x
	var ctrl: Array = d.power_route.consoles
	if not await _descend(t, p, shaft, ctrl[0].y):
		return
	if not await _walk(t, p, ctrl[0].x) or not await _use(t, m, "valve"):
		return
	t.check(m.valves[1].open and not m.gate.powered, "coolant alone cannot wake the gate")
	if not await _walk(t, p, ctrl[1].x, true) or not await _use(t, m, "valve"):
		return
	t.check(m.valves[0].open, "heat valve opens on the opposite side of the machine")
	# Jump back over the engine and walk across the permeable intake.
	if not await _walk(t, p, ctrl[0].x, true):
		return
	if not await _descend(t, p, shaft, d.gate.y) or not await _walk(t, p, d.gate.x):
		return
	t.check(m.engine.online and m.gate.powered and not m.gate.online, "flowing coolant and lava powered the gate on the return trip")
	print("CITY route seed=", s, " time=", Game.run.time, " heat=", m.engine.heat_ready(), " coolant=", m.engine.cool_ready(), " at=", p.feet_cell())
	if not await _use(t, m, "gate"):
		return
	t.check(m.gate.online and not m.ending, "first press wakes the gate")
	if not await _use(t, m, "gate"):
		return
	for i in 400:
		if Game.current_name == "results":
			break
		await t.get_tree().physics_frame
	t.check(Game.current_name == "results" and Game.last_result.get("deep_exit", false) and Game.last_result.get("deep_bonus", 0) == Balance.DEEP_EXIT_BONUS, "second press extracts the player and awards the deep bonus")
	await t._frames(6)


static func _stand(p: Player, c: Vector2i) -> void:
	p.global_position = Vector2((c.x + 0.5) * Balance.CELL, (c.y + 1) * Balance.CELL - Player.HALF.y - 0.5)
	p.velocity = Vector2.ZERO
	p.on_ladder = false
	p.input_override = {"x": 0.0}


static func _optional(t: Node, s: int) -> void:
	var m := await _load(t, s)
	var g: TerrainGrid = m.grid
	var p: Player = m.player
	var shrine: Dictionary
	for v in m.data.city.districts:
		if v.kind == "temple":
			shrine = v
	var screen: MapScreen = m.hud.map_screen
	m.hud.open_map()
	screen.view._pick(screen.view.to_screen(Vector2(shrine.rect.get_center())))
	t.check(screen.view._picked.is_empty(), "the survey cannot reveal an unseen shrine")
	screen.close()
	for b in m.data.bridges:
		var side := int(b.hot)
		_stand(p, b.controls[side])
		var water: int = m.water.total()
		var lava: int = m.lava.total()
		var obstacle: Vector2i = b.deck[2]
		g.set_mat(obstacle.x, obstacle.y, Cell.LADDER)
		await _use(t, m, "bridge")
		t.check(g.get_mat(obstacle.x, obstacle.y) == Cell.LADDER and g.get_mat(b.deck[0].x, b.deck[0].y) == Cell.AIR, "a blocked deck leaves all cells alone")
		g.set_mat(obstacle.x, obstacle.y, Cell.AIR)
		await _use(t, m, "bridge")
		var complete := true
		for c in b.deck:
			complete = complete and g.get_mat(c.x, c.y) == Cell.PLATFORM and g.has_flag(c.x, c.y, Cell.F_PROTECTED)
		t.check(complete and water == m.water.total() and lava == m.lava.total(), "deploying a full crossing conserves both fluids")
		await _walk(t, p, b.controls[1 - side].x)
		await t._frames(6)
		t.check(p.feet_cell().y == b.controls[1 - side].y and m.nearest_interactable(p).get("kind") != "bridge", "walked across and both levers retired")
	var hit: Dictionary = m.damage_cell(shrine.seal, 99.0, 0, false, "drill")
	m.damage_cell(shrine.seal + Vector2i.UP, 99.0, 0, false, "drill")
	t.check(hit.broken and hit.ore == shrine.ore and not m.damage_cell(shrine.seal, 99.0, 0, false, "drill").broken, "starter drill releases the shrine seam exactly once")
	_stand(p, shrine.cache)
	Game.run.charges = 0
	p.hp = 20
	await _use(t, m, "cache")
	t.check(Game.run.charges == Balance.CITY_CACHE_CHARGES and p.hp > 20 and m.nearest_interactable(p).get("kind") != "cache", "cache repairs and restocks once")
	_stand(p, m.data.first_light_seat)
	await _use(t, m, "find")
	t.check(Game.run.finds.count(Balance.Z_FIRST) == 1, "collected First Light from its shrine")
	m.hud.open_map()
	screen.view._pick(screen.view.to_screen(Vector2(shrine.rect.get_center())))
	t.check(screen.view._picked == shrine.name, "tap a surveyed district to see its name")
	screen.close()
	_stand(p, m.data.gate)
	await _use(t, m, "gate")
	t.check(not m.gate.online and not m.ending, "using bridge controls never bypasses plant power")
	await Game.goto("title", true)
