extends RefCounted
## Only the start of each controller probe is positioned. The player crosses
## the structure and returns under normal collision and movement rules.
const Report := preload("res://tests/load_report.gd")
const BUILD_45 := [
	[515735, 0, "e3a628c8045c15a2cc797dabe0f0155bbc611928c95bd28a8e06b8700004f121"],
	[572950, 1, "516b0b5f7cf5110865f81962db5e726a3137ccfe528b46637531e991c5583e54"],
	[7, 2, "233f82a38c63de1e2ffff73a811cc52d81da4f14a4b602dbe681b13c77891579"],
	[1000, 3, "d7cfe18c68e60b0efedaafeaf6ecebca33047d5cb169a66b1e0383b8a71fcfc1"]
]
# V7 (build 72, before the V8 deep-village hold): one or two villages.
const BUILD_72 := [
	[7, 0, "14db0c48d2964768b73c5b96f0588e10bc4f15313b231ec2d7c84ae0b3dd8e7c"],
	[9, 2, "53676c133c53f2b4fca807ae747da7e49e7f433c592fa72a1f3350950893b25e"],
	[21, 1, "69b88b9937f5ce635861a60a4e9110cd805423fd7a1fc894e9ab8b8509d2ae73"],
	[1000, 3, "0b918bafe67683433e1e26a495a298c7643bb42b4d1d61d69ddfb967a6dbe943"],
	[8919, 0, "6f37fc9d67defd181f70c9b8665cba03d45dc4bd8c19126523255fa22ac43f08"],
	[22, 0, "4df2e5f582cc9ea3116091de471594c3e5391fbe6f34c9dd8f3313c52a65bc99"]
]
const LEGACY := [
	[7, 0, "eb4be92f43160eab3743d227b16a695e07da8da9b9b3a5b660e35cc705a15d48"],
	[103947, 1, "f453074fc644ae9dcb9f61e7e405f3ac73357c4e8f06670e2246d05c8482da46"],
	[515735, 2, "430524d2b81a982f8a8229f30d8f37cb0872add55d6137542343a4e5c6ae7135"],
	[8919, 3, "77eca89a17df325edfa8fb11107417e38979f8a8b45862f84bdc6540a79e598a"]
]


static func run(t: Node) -> void:
	t.section("V2 replay and progress")
	Progress.from_dict({"version": 2, "credits": 518, "upgrades": {"drill": 2}, "missions_done": ["lake"]})
	Progress.save_progress()
	Progress.reset()
	Progress.load_progress()
	t.check(Progress.credits == 518 and Progress.level("drill") == 2 and Progress.mission_done("lake"), "pre-V4 progress remains usable")
	Progress.reset()
	for fixture in LEGACY:
		var request := {"seed": fixture[0], "contract": Balance.CONTRACTS[fixture[1]], "generation_version": 2}
		var old := StageJob.new(request)
		request.generation_version = 4
		t.check(not old.matches(request), "generation version participates in stale-job rejection")
		var d := old._generate()
		t.check(d.version == 2 and Report.fingerprint(d) == fixture[2], "V2 seed %d matches its full 8A fingerprint" % fixture[0])
	t.check(MineGenerator.new().generate(7, {}, 3).is_empty(), "unrecognized generator versions cannot silently change a dive")
	t.section("V4 compact replay")
	for fixture in BUILD_45:
		var request := {"seed": fixture[0], "contract": Balance.CONTRACTS[fixture[1]], "generation_version": 4}
		var old := StageJob.new(request)
		request.erase("generation_version")
		t.check(not old.matches(request), "a compact job cannot replace an expanded dive")
		var d := old._generate()
		t.check(d.version == 4 and d.grid.h == 236 and Report.fingerprint(d) == fixture[2], "V4 seed %d matches build 45" % fixture[0])
	t.section("V7 settlement replay")
	for fixture in BUILD_72:
		var d := StageJob.new({"seed": fixture[0], "contract": Balance.CONTRACTS[fixture[1]], "generation_version": MineGenerator.SETTLEMENTS})._generate()
		t.check(d.version == 7 and Report.fingerprint(d) == fixture[2], "V7 seed %d matches build 72" % fixture[0])
		t.check(not d.has("village_reserve"), "V7 seed %d holds no deep village site" % fixture[0])
	t.section("Expanded region envelopes and graph witnesses")
	for s in [21, 7, 9, 41]:
		var gen := MineGenerator.new()
		var d := gen.generate(s)
		_audit(t, gen, d)
		var job := StageJob.new({"stage": "mine", "seed": s})
		t.check(Report.fingerprint(job._generate()) == Report.fingerprint(d), "full expanded replay for seed %d" % s)
		var other := MineGenerator.new()
		var rich := other.generate(s, Balance.CONTRACTS[1])
		t.check(rich.zones == d.zones and rich.gates == d.gates and rich.world_plan.nodes == d.world_plan.nodes and other.geo.mineral == gen.geo.mineral, "region graph and geology are independent of contract rewards")
	t.section("dry return to the lift and relay")
	for pair in [[1099168, 3], [80190, 0], [175218, 0], [552757, 3], [671542, 3], [766570, 3], [644221, 1], [555330, 0]]:
		var gen := MineGenerator.new()
		gen.no_repair = true
		var d := gen.generate(pair[0], Balance.CONTRACTS[pair[1]])
		t.check(d.valid and not d.repairs and d.world_plan.errors.is_empty(), "dry return to the stations on seed %d" % pair[0])
		var check := DigCheck.new(d.grid, gen.door_open_cells())
		check.allow_ladder = true
		var reference := check.costs_from(d.door_outside)
		check.escape_set(d.lift, 1, true)
		t.check(reference == check.costs_from(d.door_outside), "cached traversal preserves every cost")
	t.section("Expanded real movement")
	for s in [9, 7, 21]:
		Game.contract = Balance.CONTRACTS[0].duplicate()
		Game.contract.seed = s
		Game.start_run()
		await t.wait_for_load()
		await t._frames(10)
		var mine: Node = Game.current
		var p: Player = mine.player
		p.invuln = 1e9
		var plan: Dictionary = mine.data.world_plan
		if s == 9:
			for cut in plan.crossings:
				await _walk(t, p, cut)
		elif s == 7:
			await _drop(t, p, plan.fault)
		else:
			for gate in mine.data.gates:
				await _climb(t, p, gate)
				await _station_steps(t, p, gate)
		_breach(t, mine)
		await Game.goto("title", true)


static func _water_in(g: TerrainGrid, r: Rect2i) -> int:
	var units := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			units += g.get_water(x, y)
	return units


## Exercise the live damage handler and water simulator, including droplets.
## Break just the lowest cracked tile. No other digging changes the basin.
static func _breach(t: Node, mine: Node) -> void:
	var g: TerrainGrid = mine.grid
	var sim: WaterSim = mine.water
	for wf in mine.data.water_features:
		if wf.get("catch", "") != "spring":
			continue
		var c: Vector2i = wf.outlet
		var before := sim.total()
		t.check(_water_in(g, wf.channel) == 0 and _water_in(g, wf.rect) == wf.volume, "the undisturbed spring has a dry lower basin")
		var hit: Dictionary = mine.damage_cell(c, 2.0, 0, false, "drill")
		t.check(hit.broken, "the starter drill can open the lowest tile of the dam")
		var steps := sim.settle(600)
		var caught := _water_in(g, wf.channel)
		var left := _water_in(g, wf.rect) + g.get_water(c.x, c.y)
		print("  spring %d, %d steps, %d caught, %d residual, %d total units" % [mine.data.seed, steps, caught, left, wf.volume])
		t.check(caught > wf.volume / 2 and caught + left == wf.volume, "the lower basin receives the discharge without spilling outside")
		t.check(sim.total() == before and sim.drop_count() == 0, "the breach conserves water including droplets")
		return
	t.check(false, "the live mine has a spring to breach")


static func _audit(t: Node, gen: MineGenerator, d: Dictionary) -> void:
	var wp: Dictionary = d.world_plan
	var g: TerrainGrid = d.grid
	var tag := "%s %d " % [wp.name, d.seed]
	t.check(d.version == MineGenerator.VERSION and d.valid and not d.repairs and wp.errors.is_empty(), tag + "valid without fallback")
	t.check(wp.family == {21: 0, 7: 1, 9: 2, 41: 2}[d.seed] and wp.edges.size() == [9, 11, 15][wp.family], tag + "expected topology")
	t.check(g.w == 128 and g.h == 336, tag + "expanded dimensions")
	for region in wp.regions:
		var rect: Rect2i = region.rect
		var old: Rect2i = Balance.COMPACT_RECTS[region.id]
		t.check(rect.size.y >= old.size.y * 1.4 and rect == d.zones[region.id].rect, tag + "expanded zone %d" % region.id)
	var both := true
	for e in wp.edges:
		both = both and e.down and e.up and wp.nodes.has(e.a) and wp.nodes.has(e.b)
	t.check(both and wp.discoveries.size() == d.landmarks.size(), tag + "all links and discoveries have cell witnesses")
	var protected := true
	for y in range(wp.divider.position.y, wp.divider.end.y):
		for x in range(wp.divider.position.x, wp.divider.end.x):
			if gen.world.zone_at(x, y) < 0:
				protected = protected and g.get_mat(x, y) == Cell.BEDROCK and g.has_flag(x, y, Cell.F_PROTECTED)
			else:
				protected = protected and not g.is_solid(x, y) and g.has_flag(x, y, Cell.F_WATER_SAFE)
	t.check(protected, tag + "only the planned crossings interrupt the protected divider")
	for gate in d.gates:
		var region: Rect2i = wp.regions[gate.zone].rect
		t.check(region.size.x >= 54 and region.size.y == 80 and region.has_point(gate.lift) and g.get_stratum(gate.lift.x, gate.lift.y) == gate.zone, tag + "bounded wing with its own lift and biome")
	var spring := false
	for wf in d.water_features:
		if wf.get("catch", "") == "spring":
			spring = wf.capacity >= wf.volume and wf.settled_volume == wf.volume and g.get_mat(wf.outlet.x, wf.outlet.y) == Cell.CRACKED
	t.check(spring and d.water_at_rest and d.water_leaks.is_empty(), tag + "contained spring and dry catch basin of sufficient capacity")
	if wp.family == WorldPlan.Family.SCARP:
		var regular := true
		for x in range(wp.fault.position.x, wp.fault.end.x):
			for y in range(wp.fault.position.y + 1, wp.fault.end.y - 2):
				var expected := Cell.PLATFORM if (wp.fault.end.y - 1 - y) % RouteCheck.JUMP_CELLS == 0 else Cell.AIR
				regular = regular and g.get_mat(x, y) == expected
		t.check(regular, "incidental planks cannot catch the player between fault ledges")
	if wp.family == WorldPlan.Family.CROSSINGS:
		var dc := DigCheck.new(g)
		var cut: Rect2i = wp.crossings[0]
		var a: Vector2i = wp.nodes.west0
		var b: Vector2i = wp.nodes.east0
		t.check(dc.connected(a, b, cut), tag + "upper crossing works without generated ladders")
		for y in range(cut.position.y, cut.end.y):
			dc.kind[g.idx(cut.get_center().x, y)] = DigCheck.BLOCKED
		t.check(not dc.connected(a, b, cut), tag + "the other crossing cannot mask a blocked link")


static func _position(p: Player, feet: Vector2i) -> void:
	p.global_position = Vector2((feet.x + 0.5) * Balance.CELL, (feet.y + 1) * Balance.CELL - Player.HALF.y - 0.5)
	p.velocity = Vector2.ZERO
	p.on_ladder = false
	p.input_override = {"x": 0.0}


static func _walk(t: Node, p: Player, r: Rect2i) -> void:
	var a := Vector2i(r.position.x, r.end.y - 1)
	_position(p, a)
	await t._frames(5)
	var y := p.global_position.y
	for side in [1, -1]:
		var goal: float = (r.end.x - 1.5 if side > 0 else a.x + 0.5) * Balance.CELL
		p.input_override = {"x": float(side)}
		for frame in 270:
			if (goal - p.global_position.x) * side <= 1:
				break
			await t._frames(1)
		t.check(absf(goal - p.global_position.x) <= 5 and absf(p.global_position.y - y) < 2, "walk across row %d, direction %d, without drilling or jumping" % [a.y, side])
	p.input_override = {"x": 0.0}


static func _drop(t: Node, p: Player, r: Rect2i) -> void:
	_position(p, r.position)
	await t._frames(30)
	t.check(p.is_on_floor(), "reach the first fault ledge before pressing down and jump")
	var start := p.global_position.y
	for k in 3:
		p.input_override = {"y": 1.0, "jump": true, "jump_just": true}
		await t._frames(2)
		p.input_override = {"y": 0.0}
		await t._frames(30)
	t.check(p.is_on_floor() and p.global_position.y - start >= 8 * Balance.CELL, "drop through three fault ledges")
	for k in 3:
		p.input_override = {"jump": true, "jump_just": true}
		await t._frames(22)
		p.input_override = {"jump": false}
		await t._frames(32)
	t.check(p.is_on_floor() and p.global_position.y <= start + 2, "jump back up the fault ledges")


static func _climb(t: Node, p: Player, gate: Dictionary) -> void:
	_position(p, Vector2i(gate.x, gate.top.y))
	p.input_override = {"y": 1.0}
	await t._frames(145)
	t.check(p.global_position.y >= gate.lift.y * Balance.CELL, "descend gate %d to its lift" % gate.side)
	p.input_override = {"y": -1.0}
	await t._frames(132)
	t.check(p.global_position.y < (gate.top.y + 1) * Balance.CELL, "climb back through gate %d" % gate.side)


static func _station_steps(t: Node, p: Player, gate: Dictionary) -> void:
	var top := Vector2i(gate.lift.x + gate.side * -8, gate.lift.y)
	_position(p, top)
	await t._frames(6)
	t.check(p.is_on_floor() and p.feet_cell() == top, "stand at wing station %d" % gate.side)
	p.input_override = {"y": 1.0, "jump": true, "jump_just": true}
	await t._frames(2)
	p.input_override = {"y": 0.0}
	await t._frames(30)
	t.check(p.is_on_floor() and p.feet_cell() == top + Vector2i.DOWN * RouteCheck.JUMP_CELLS, "drop one landing beside the lift")
	p.input_override = {"jump": true, "jump_just": true}
	await t._frames(1)
	p.input_override = {"jump": true}
	await t._frames(48)
	t.check(p.is_on_floor() and p.feet_cell() == top, "jump back to the station without jet or ladder")
	p.input_override = {"x": 0.0}
