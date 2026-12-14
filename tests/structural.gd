extends RefCounted


static func run(t: Node) -> void:
	t.section("Rock practice and progress isolation")
	Progress.credits = 520
	Progress.explosives["charge"] = 2
	var snapshot := Progress.to_dict()
	Progress.save_progress()
	var digest := FileAccess.get_sha256(Progress.path)
	await Game.goto("title", true)
	Settings.set_value("structural_physics", 2)
	Settings.set_value("perf_record", true)
	Game.current._settings()
	await t._frames(2)
	var launch: Button
	for button in Game.current.find_children("*", "Button", true, false):
		if button.text == "TRY ROCK STRESS":
			launch = button
	t.check(is_instance_valid(launch), "practice is available from title settings")
	if not launch:
		return
	launch.pressed.emit()
	await t.wait_for_load()
	await t._frames(12)
	var mine: Node = Game.current
	var pl: Player = mine.player
	var roof := RockPractice.FIRST
	var stress: StructuralStress = mine.collapse.stress
	pl.input_override = {"drill": true, "x": 1.0}
	for i in 70:
		await t._frames(1)
		if not mine.grid.is_solid(roof.x, roof.y + 1):
			break
	pl.input_override = {"x": -1.0}
	await t._frames(28)
	pl.input_override = {"x": 0.0}
	t.check(stress.warnings.has(roof) and stress.dropped == 0, "starter drill removes the post and gives time to retreat")
	await t._frames(86)
	t.check(stress.dropped == 1 and not mine.grid.is_solid(roof.x, roof.y), "one initial break at midspan")
	t.check(pl.hp == 100.0, "backing away during the warning avoids player damage")
	t.check(Perf.build_report().contains("rock stress mode 2"), "the in-game performance report includes rock stress")
	mine.abandon()
	while Game._busy:
		await t.get_tree().process_frame
	t.check(Game.current_name == "title" and Progress.to_dict() == snapshot and FileAccess.get_sha256(Progress.path) == digest, "practice leaves the player profile and save file unchanged")
	Settings.set_value("perf_record", false)
	await _supports(t)
	await _blast(t)
	await _erosion(t)
	await _boulders(t)
	await _basalt_wave(t)
	t.section("Queue saturation, deterministic replay and comparative timings")
	Settings.set_value("sand_physics", 0)
	await _burst(t, 0)
	await _burst(t, 1)
	var replay := await _burst(t, 2)
	var again := await _burst(t, 2)
	t.check(replay == again, "Full replay has identical cells, release ticks and overflow")
	Settings.set_value("sand_physics", 2)
	await Game.goto("title", true)
	t.check(Progress.to_dict() == snapshot and FileAccess.get_sha256(Progress.path) == digest, "all practice exits restore the original profile")
	await _generated(t)


const STEP := 1.0 / 60.0
const FIRST := RockPractice.FIRST
const SECOND := RockPractice.SECOND
const TUNNEL := RockPractice.TUNNEL


static func _gallery() -> Node:
	if Game.current_name == "title":
		Game.start_practice()
		while Game._busy:
			await Game.get_tree().process_frame
	else:
		await Game.goto("mine", true)
	var mine: Node = Game.current
	# Keep the gallery on a fixed clock between assertions. The first test
	# above already uses the full scene and real controller physics.
	mine.player.global_position = mine.grid.cell_center(FIRST + Vector2i(-6, 2))
	mine.collapse.set_physics_process(false)
	mine.anchored.clear()
	return mine


static func _step(mine: Node, ticks: int) -> void:
	for i in ticks:
		mine.collapse._physics_process(STEP)


static func _cut(mine: Node, roof: Vector2i) -> void:
	for i in [2, 1]:
		mine.damage_cell(roof + Vector2i(0, i), 2.0, 0, false, "drill")


static func _supports(t: Node) -> void:
	t.section("Load paths, strength, settings and reinforcement")
	var m := await _gallery()
	var g: TerrainGrid = m.grid
	var s: StructuralStress = m.collapse.stress
	var pl: Player = m.player
	var off := StructuralStress.NONE
	for i in 200:
		s.tick(STEP)
	t.check(s.checks == 0 and not s.warned, "idle gameplay has no stress searches")
	t.check(s.weakest(FIRST + Vector2i.RIGHT) == off, "post splits a weak roof into two sound spans")
	_cut(m, FIRST)
	_cut(m, TUNNEL)
	_step(m, 1)
	t.check(s.warnings.keys() == [FIRST] and s.weakest(TUNNEL) == off, "thin bridge cracks at midspan and intact tunnel stays keyed in")
	_step(m, 37)
	t.check(s.warnings.get(FIRST, {}).get("stage") == 1, "second crack stage")
	_step(m, 34)
	t.check(s.warnings.get(FIRST, {}).get("stage") == 2 and not s.dropped, "last warning precedes the fall")
	pl.global_position = g.cell_center(FIRST + Vector2i.DOWN * 2)
	var bolts: int = Game.run.bolts
	pl.input_override = {"bolt": true}
	pl.fire_bolt(-1.0)
	t.check(m.is_anchored(FIRST) and s.warnings.is_empty() and Game.run.bolts == bolts - 1, "normal bolt use cancels a pending fall")
	_step(m, 130)
	t.check(not s.dropped and g.get_ore(FIRST.x, FIRST.y) == Cell.ORE_COPPER, "bolt holds the ore in place")
	m._tick_anchors(Balance.BOLT_TIME + 0.01)
	_step(m, 1)
	t.check(s.warnings.has(FIRST) and s.warnings[FIRST].remaining >= Balance.STRESS_TELEGRAPH, "expiry starts a fresh warning")
	Settings.set_value("structural_physics", 0)
	_step(m, 160)
	t.check(s.warnings.is_empty() and not s.backlog() and not s.dropped, "Classic clears warnings and queued work immediately")
	_cut(m, SECOND)
	_step(m, 160)
	t.check(not s.dropped and g.is_solid(SECOND.x, SECOND.y), "Classic retains the thin roof")
	var loose := TUNNEL + Vector2i(-6, -1)
	g.place(loose.x, loose.y, Cell.LOOSE, Cell.ORE_COPPER, Cell.max_hp(Cell.LOOSE))
	g.set_mat(loose.x, loose.y + 1, Cell.SOFT)
	var paid: int = Game.run.ore_mined
	m.damage_cell(loose + Vector2i.DOWN, 5.0, 0, false, "drill")
	t.check(m.collapse.pending.has(loose), "Classic keeps loose rubble warnings")
	_step(m, 90)
	t.check(not g.is_solid(loose.x, loose.y) and not g.get_ore(loose.x, loose.y) and Game.run.ore_mined == paid + 1, "loosened ore pays once when it falls")
	Settings.set_value("structural_physics", 2)
	s.disturb(FIRST)
	_step(m, 1)
	g.set_mat(FIRST.x, FIRST.y + 1, Cell.HARD)
	_step(m, 130)
	t.check(not s.dropped and s.warnings.is_empty(), "restoring a support before release prevents the break")
	for flag in [Cell.F_PROTECTED, Cell.F_NO_RUBBLE, Cell.F_WATER_SAFE]:
		g.set_flag(SECOND.x, SECOND.y, flag)
		t.check(s.weakest(SECOND) == off and s.weakest(SECOND + Vector2i.LEFT) == off, "reserved flag %d holds the bridge" % flag)
		g.set_flag(SECOND.x, SECOND.y, flag, false)
	for m_id in [Cell.BEDROCK, Cell.ALLOY, Cell.GAS]:
		g.set_mat(SECOND.x, SECOND.y, m_id)
		t.check(s.weakest(SECOND) == off, "non-susceptible material %d" % m_id)
	# Four-cell beam. A dry soft span holds, a wet or sand-loaded span fails.
	for x in range(SECOND.x - 3, SECOND.x + 4):
		g.set_mat(x, SECOND.y, Cell.SOFT if x >= SECOND.x - 2 and x <= SECOND.x + 1 else Cell.ALLOY)
	t.check(s.weakest(SECOND) == off, "four cells of dry sediment hold")
	for medium in ["water", "sand"]:
		for x in range(SECOND.x - 2, SECOND.x + 2):
			if medium == "water":
				g.set_water(x, SECOND.y - 1, Balance.WATER_MAX)
			else:
				g.set_sand(x, SECOND.y - 1, Balance.SAND_MAX)
		t.check(s.weakest(SECOND) != off, "%s load bends a short beam" % medium)
		for x in range(SECOND.x - 2, SECOND.x + 2):
			g.set_water(x, SECOND.y - 1, 0)
			g.set_sand(x, SECOND.y - 1, 0)
	g.set_mat(SECOND.x, SECOND.y, Cell.CRACKED)
	t.check(s.weakest(SECOND) == SECOND, "weak material concentrates failure")
	g.set_mat(SECOND.x, SECOND.y, Cell.HARD)
	t.check(s.weakest(SECOND) == off, "intact basalt bears the same load")
	m.damage_cell(SECOND, 3.0, 0, false, "drill")
	_step(m, 1)
	t.check(s.warnings.has(SECOND), "a damaged section loses capacity without breaking")
	m.damage_cell(SECOND, 2.0, 0, false, "drill")
	t.check(not s.warnings.has(SECOND), "manual removal cancels a stale warning")


static func _blast(t: Node) -> void:
	t.section("Blast, ladder, falling debris, enemy and loot")
	var m := await _gallery()
	var g: TerrainGrid = m.grid
	var s: StructuralStress = m.collapse.stress
	var c := FIRST + Vector2i.DOWN * 2
	var ladder := c + Vector2i.RIGHT
	for y in [ladder.y - 1, ladder.y]:
		g.set_mat(ladder.x, y, Cell.LADDER)
		g.set_flag(ladder.x, y, Cell.F_PLAYER_BUILT)
	var paid: int = Game.run.ore_mined
	m.explode(g.cell_center(c), 1.05, 5.0, 0.0, "charge")
	t.check(m.ladders_broken == 2 and g.get_mat(ladder.x, ladder.y - 1) == Cell.AIR and g.get_mat(c.x - 5, c.y) == Cell.LADDER, "blast destroys the struck ladder and its unsupported top, spare exit survives")
	var victim := Crawler.new()
	victim.mine = m
	victim.position = g.cell_center(c)
	m.entity_root.add_child(victim)
	m.enemies.append(victim)
	_step(m, 90)
	t.check(s.warnings.has(FIRST) and s.dropped == 0 and Game.run.ore_mined == paid, "blast-triggered fracture still warns before payout")
	_step(m, 20)
	t.check(s.dropped == 1 and Game.run.ore_mined == paid + 1 and g.get_ore(FIRST.x, FIRST.y) == 0, "one drop, one ore deposit")
	t.check(victim.last_hit == "rubble" and victim.hp < Balance.CRAWLER_HP, "the falling section crushes a live enemy")
	t.check(s.warnings.size() == 2, "load transfers to both cantilever roots after the centre fails")
	_step(m, 650)
	t.check(s.dropped == 7 and s.warned == 7 and s.highest_generation == Balance.STRESS_MAX_DEPTH, "a seven-cell span breaks in four bounded waves")
	t.check(m.collapse.landed + m.collapse.shattered == 7 and m.collapse.falling.is_empty(), "one debris resolution per lost cell")
	t.check(not s.backlog() and not s.warnings.size() and g.is_solid(FIRST.x - 4, FIRST.y) and g.is_solid(FIRST.x + 4, FIRST.y), "the cascade stops at its anchors")
	m.damage_cell(FIRST, 5.0, 0, true, "blast")
	t.check(Game.run.ore_mined == paid + 1, "hitting the void cannot pay again")


static func _erosion(t: Node) -> void:
	t.section("Eroded supports, water, sand and lava")
	var m := await _gallery()
	var g: TerrainGrid = m.grid
	var s: StructuralStress = m.collapse.stress
	var wet := FIRST + Vector2i.DOWN * 2
	m.damage_cell(wet, 2.0, 0, false, "drill")
	g.set_water(wet.x, wet.y, Balance.WATER_MAX)
	for i in 75:
		m.water.motion.record(wet, Vector2(180, 0), 1.0)
		m.erosion.update(Balance.EROSION_TICK)
		if not g.is_solid(wet.x, wet.y - 1):
			break
	_step(m, 1)
	t.check(m.erosion.total_edits > 0 and s.warnings.has(FIRST), "sustained flow erodes the last support through the live damage handler")
	_step(m, 120)
	t.check(s.dropped == 1 and m.collapse.shattered == 1 and g.get_water(wet.x, wet.y) == Balance.WATER_MAX, "rubble does not displace resting water")
	m.lava = LavaSim.new(g, m.water)
	_cut(m, SECOND)
	m.lava.crust[SECOND] = true
	t.check(s.weakest(SECOND) == StructuralStress.NONE, "cooling crust remains under lava simulation control")
	m.lava.crust.clear()
	m.lava.keep_out[SECOND] = true
	t.check(s.weakest(SECOND) == StructuralStress.NONE, "lava keep-out cells stay intact")
	var landing := SECOND + Vector2i.DOWN * 2
	g.set_lava(landing.x, landing.y, 40)
	m.collapse._land(landing.x, landing.y, 0, true)
	g.set_sand(landing.x - 1, landing.y, Balance.SAND_MAX)
	m.collapse._land(landing.x - 1, landing.y, 0, true)
	t.check(g.get_sand(landing.x - 1, landing.y) == Balance.SAND_MAX and g.get_lava(landing.x, landing.y) == 40 and m.collapse.shattered == 3, "sand and lava are conserved on impact")
	var ladder := SECOND + Vector2i(-5, 2)
	m.collapse._land(ladder.x, ladder.y, 0, true)
	t.check(g.get_mat(ladder.x, ladder.y) == Cell.LADDER, "falling rock cannot bury the escape ladder")
	Settings.set_value("sand_physics", 0)
	m.collapse._land(landing.x + 1, landing.y, 0, true)
	t.check(g.get_mat(landing.x + 1, landing.y) == Cell.AIR, "no hard plug is created when piles are disabled")
	Settings.set_value("sand_physics", 2)


static func _boulders(t: Node) -> void:
	t.section("Moving ore, claims and boulder ownership")
	var m := await _gallery()
	var g: TerrainGrid = m.grid
	var col: Hazards.Collapse = m.collapse
	# Isolated, hanging deposit. The floor of the corridor has already paid
	# for a different vein and must not suppress the incoming ore.
	var cell := FIRST + Vector2i(-6, -1)
	var floor_cell := cell + Vector2i(0, 3)
	var neck := cell + Vector2i.UP
	g.set_mat(neck.x, neck.y, Cell.SOFT)
	g.place(cell.x, cell.y, Cell.HARD, Cell.ORE_COBALT, 2.5)
	g.set_flag(floor_cell.x, floor_cell.y, Cell.F_CLAIMED)
	m.damage_cell(neck, 2.0, 0, false, "drill")
	_step(m, 2)
	t.check(col.boulder_pending.size() == 1 and not col.stress.warnings.has(cell), "basalt ownership excludes structural debris")
	m.player.global_position = g.cell_center(floor_cell)
	t.check(m.fire_bolt(m.player, Vector2i.UP), "bolt a shaking boulder")
	_step(m, 60)
	t.check(not col.boulders_dropped and g.get_ore(cell.x, cell.y) == Cell.ORE_COBALT, "pending boulder rechecks its bolt")
	m.player.global_position = g.cell_center(SECOND + Vector2i(-6, 2))
	m._tick_anchors(Balance.BOLT_TIME + 0.01)
	_step(m, 100)
	t.check(col.boulders_dropped == 1 and col.boulders_landed == 1 and col.stress.dropped == 0, "boulder drops once when its bolt expires")
	t.check(g.get_ore(cell.x, cell.y) == 0 and g.get_ore(floor_cell.x, floor_cell.y) == Cell.ORE_COBALT and is_equal_approx(g.hp[g.idx(floor_cell.x, floor_cell.y)], 2.5), "the original HP and ore move with the boulder")
	var paid: int = Game.run.ore_mined
	for c in [cell, floor_cell, floor_cell]:
		m.damage_cell(c, 99.0, 0, false, "drill")
	t.check(Game.run.ore_mined == paid + 1, "mining the source and landing twice yields exactly one deposit")
	g.place(cell.x, cell.y, Cell.HARD, Cell.ORE_COPPER, 4.0)
	g.set_flag(floor_cell.x, floor_cell.y, Cell.F_NO_RUBBLE)
	col.on_opened(neck.x, neck.y)
	_step(m, 100)
	t.check(Game.run.ore_mined == paid + 2 and not g.is_solid(floor_cell.x, floor_cell.y), "shattering on a protected exit pays the carried ore once")
	g.place(cell.x, cell.y, Cell.HARD, Cell.ORE_COPPER, 4.0)
	m.player.global_position = g.cell_center(floor_cell)
	col.on_opened(neck.x, neck.y)
	_step(m, 100)
	t.check(Game.run.ore_mined == paid + 3 and not g.get_ore(cell.x, cell.y) and col.boulders_landed == 2, "shattering against an actor also preserves the deposit")


# Each mode gets the same 42 posts, plus a burst of duplicate notifications.
# Time the same 1800 full collapse updates. Also measure the active tail until
# quiescence. Never use wall time to change which sections fall.
static func _burst(t: Node, level: int) -> Array:
	Settings.set_value("structural_physics", level)
	var m := await _gallery()
	var g: TerrainGrid = m.grid
	var col: Hazards.Collapse = m.collapse
	var s := col.stress
	var spans: Array[Vector2i] = []
	for y in [4, 9, 14, 30, 35, 40]:
		for x in range(6, 76, 10):
			spans.append(Vector2i(x, y))
			for dx in range(-3, 4):
				g.set_mat(x + dx, y - 1, Cell.AIR)
				g.set_mat(x + dx, y, Cell.SOFT)
				g.set_mat(x + dx, y + 1, Cell.SOFT if dx == 0 else Cell.AIR)
				g.set_mat(x + dx, y + 2, Cell.AIR)
	var start_us := Time.get_ticks_usec()
	for roof in spans:
		m.damage_cell(roof + Vector2i.DOWN, 2.0, 0, false, "drill")
	var cuts_us := Time.get_ticks_usec() - start_us
	for repeat in 10:
		for roof in spans:
			for dx in range(-3, 4):
				s.disturb(roof + Vector2i(dx, 0))
	var times: Array[int] = []
	var peak_falling := 0
	var total := 0
	var elapsed := 0
	var last_active := 0
	var events := []
	var unique := {}
	var order: Array[Vector2i] = []
	g.cell_changed.connect(func(x: int, y: int, old: int, next: int) -> void:
		if old == Cell.SOFT and next == Cell.AIR:
			var c := Vector2i(x, y)
			order.append(c)
			unique[c] = true)
	for i in 12000:
		var before := s.dropped
		var now := Time.get_ticks_usec()
		col._physics_process(STEP)
		var usec := Time.get_ticks_usec() - now
		if i < 1800:
			times.append(usec)
			total += usec
		elapsed += 1
		if before != s.dropped:
			events.append([i, s.dropped])
		peak_falling = maxi(peak_falling, col.falling.size())
		if s.backlog() or not s.warnings.is_empty() or not col.falling.is_empty():
			last_active = i + 1
		elif i >= 1799:
			break
	times.sort()
	var mode: String = ["Classic", "Lite", "Full"][level]
	print("BURST %s cuts=%d notifications=%d cuts_us=%d mean_us=%.2f median_us=%d p95_us=%d p99_us=%d max_us=%d last_active=%d checks=%d peak_checks=%d peak_queue=%d overflow=%d peak_warnings=%d peak_drops=%d peak_falling=%d dropped=%d generation=%d" % [
			mode, spans.size(), 70 * spans.size(), cuts_us, total / 1800.0, times[900], times[1710], times[1782], times.back(),
			last_active, s.checks, s.peak_checks, s.peak_queue, s.overflow, s.peak_warnings, s.peak_drops, peak_falling, s.dropped, s.highest_generation])
	t.check(s.peak_queue <= Balance.STRESS_QUEUE and s.peak_checks <= Balance.STRESS_JOBS[level], mode + " respects queue and search budgets")
	t.check(s.peak_warnings <= Balance.STRESS_WARNINGS[level] and s.peak_drops <= Balance.STRESS_DROPS[level] and peak_falling <= Balance.COLLAPSE_MAX_FALLING, mode + " bounds warnings and falling work")
	t.check(s.highest_generation <= Balance.STRESS_MAX_DEPTH and elapsed < 12000 and not s.backlog() and not s.warnings.size() and not col.falling.size(), mode + " drains the entire chain")
	t.check(unique.size() == s.dropped and order.size() == unique.size() and col.landed + col.shattered == s.dropped, mode + " consumes each section once")
	if level:
		t.check(s.dropped >= spans.size() and s.overflow > 0, mode + " handles a burst larger than the queue")
	else:
		t.check(s.checks == 0 and s.dropped == 0, "Classic ignores the same edits")
	var n := s.checks
	_step(m, 180)
	t.check(s.checks == n, mode + " remains idle after draining")
	return [order, events, s.overflow]


static func _generated(t: Node) -> void:
	t.section("Worker grades, live expanded mine cuts, escape routes and compatibility")
	var total_falls := 0
	for number in [7, 9, 21]:
		Game.contract = Balance.CONTRACTS[0].duplicate()
		Game.contract.seed = number
		Game.start_run(false)
		await Game.goto("mine", true)
		var mine: Node = Game.current
		var g: TerrainGrid = mine.grid
		var s: StructuralStress = mine.collapse.stress
		var geo := Geology.new(number, WorldPlan.new(number, MineGenerator.VERSION))
		var expected := StructuralStress.grades(geo)
		t.check(s.level == 2 and g.support_grade == expected and expected.size() == g.w * g.h, "worker transfers one deterministic grade per expanded cell")
		var kept := {}
		var cuts: Array[Vector2i] = []
		var max_grade := 0
		var min_grade := 255
		for y in range(2, g.h - 1):
			for x in range(1, g.w - 1):
				var c := Vector2i(x, y)
				var mat := g.get_mat(x, y)
				if s.preserved(c) or mat in [Cell.ALLOY, Cell.BEDROCK, Cell.LADDER, Cell.PLATFORM]:
					kept[c] = mat
					continue
				if mat != Cell.SOFT:
					continue
				var grade := int(g.support_grade[g.idx(x, y)])
				min_grade = mini(min_grade, grade)
				max_grade = maxi(max_grade, grade)
				if g.get_mat(x, y - 1) != Cell.SOFT or s.preserved(c + Vector2i.UP):
					continue
				if g.is_solid(x, y - 2) and g.is_solid(x, y - 3):
					continue
				if g.is_solid(x - 1, y) and g.is_solid(x + 1, y):
					continue
				if cuts.is_empty() or cuts.back().distance_squared_to(c) >= 36:
					cuts.append(c)
		t.check(min_grade < 128 and max_grade > 128, "fractures weaken and hardness strengthens live sediment")
		for c in cuts:
			mine.damage_cell(c, 2.0, 0, false, "drill")
			_step(mine, 8)
		_step(mine, 1400)
		var lost := 0
		for c: Vector2i in kept:
			if g.get_mat(c.x, c.y) != kept[c]:
				lost += 1
		t.check(not cuts.is_empty() and not lost, "seed %d preserves mandatory cells, routes, alloy, platforms and ladders" % number)
		t.check(not s.backlog() and s.warnings.is_empty() and s.overflow == 0, "normal spread of edits drains without saturation")
		var doors := {}
		for c in mine.data.door_cells:
			doors[c] = true
		var dc := DigCheck.new(g, doors)
		dc.allow_ladder = true
		var escape := dc.escape_set(mine.data.lift, 1, true)
		var down := dc.costs_from(mine.data.spawn)
		var traps := 0
		for i in down.size():
			if down[i] < DigCheck.UNREACHED and not escape[i]:
				traps += 1
		var outside: Vector2i = mine.data.door_outside
		var forward := GenMetrics._near(dc, down, outside)
		var back := dc.costs_from(outside)
		var up := GenMetrics._near(dc, back, mine.data.lift)
		for gate in mine.data.gates:
			t.check(GenMetrics._near(dc, down, gate.lift) >= 0.0, "both wings remain accessible after cuts")
		t.check(traps == 0 and forward >= 0 and forward <= Balance.FAIR_DIG_BUDGET_DOWN and up >= 0 and up <= Balance.FAIR_DIG_BUDGET_UP, "post-collapse descent and lift escape stay within budget")
		t.check(GenMetrics._near(dc, back, mine.data.relic) >= 0 and GenMetrics._near(dc, back, mine.data.relay) >= 0, "relic and relay remain reachable")
		print("NATURAL seed=%d family=%s grade=%d..%d cuts=%d warnings=%d dropped=%d overflow=%d kept=%d lost=%d traps=%d down=%.2f up=%.2f" % [
			number, mine.data.world_plan.name, min_grade, max_grade, cuts.size(), s.warned, s.dropped, s.overflow, kept.size(), lost, traps, forward, up])
		total_falls += s.dropped
	t.check(total_falls > 0, "a cut in generated rock can cause an actual collapse")
	Game.start_run(false)
	Game.run.stage = "deep"
	await Game.goto("mine", true)
	var deep: Node = Game.current
	var deep_stress: StructuralStress = deep.collapse.stress
	var intact := true
	for room in deep.data.landmarks:
		if not deep_stress.preserved(room.rect.get_center()):
			intact = false
	for c in deep.data.route:
		if not deep_stress.preserved(c):
			intact = false
	t.check(intact and deep_stress.level == 2 and deep.grid.support_grade.is_empty(), "First Civilization rooms, route, plant and gate are reserved in an active simulation")
	for version in ["mission", "legacy"]:
		Game.start_run(false)
		if version == "mission":
			Game.run.stage = "mission"
			Game.run.mission = "lake"
			Game.run.orders = []
		else:
			Game.run.generation_version = MineGenerator.LEGACY
		await Game.goto("mine", true)
		var old: Node = Game.current
		t.check(old.collapse.stress.level == 0 and old.grid.support_grade.is_empty(), "%s preserves classic collapse rules" % version)
	await Game.goto("title", true)


static func _basalt_wave(t: Node) -> void:
	t.section("Boulder work cap and mass splitting")
	var m := await _gallery()
	var col: Hazards.Collapse = m.collapse
	var g: TerrainGrid = m.grid
	# Cutting the middle of a three-cell cluster during the warning leaves
	# two new masses. Neither should inherit a nearly expired countdown.
	var centre := FIRST + Vector2i.UP * 3
	g.set_mat(centre.x, centre.y - 1, Cell.SOFT)
	for dx in range(-1, 2):
		g.set_mat(centre.x + dx, centre.y, Cell.HARD)
	m.damage_cell(centre + Vector2i.UP, 4.0, 0, false, "drill")
	_step(m, 34)
	t.check(col.boulder_pending.size() == 1, "one connected mass starts one timer")
	m.damage_cell(centre, 10.0, 0, false, "drill")
	_step(m, 18)
	t.check(col.boulder_pending.size() == 2 and not col.boulders_dropped, "both halves rewarn before falling")
	_step(m, 75)
	t.check(col.boulders_landed == 2 and col._claimed.is_empty(), "a split mass leaves no orphan claims")
	m = await _gallery()
	col = m.collapse
	g = m.grid
	for x in range(4, 76, 3):
		for y in range(8, 14):
			for dx in range(-1, 2):
				g.set_mat(x + dx, y, Cell.AIR)
		g.set_mat(x, 9, Cell.SOFT)
		g.set_mat(x, 10, Cell.HARD)
		m.damage_cell(Vector2i(x, 9), 8.0, 0, false, "drill")
	var peak := 0
	for i in 300:
		_step(m, 1)
		peak = maxi(peak, col.boulders.size() + col.boulder_pending.size())
	t.check(peak == Balance.BOULDER_MAX_ACTIVE and col.boulders_landed == 24 and col._boulder_checks.is_empty(), "three waves of basalt share the active cap and drain")
	t.check(not col.stress.warned and not col.stress.dropped and col._claimed.is_empty(), "queued basalt has no duplicate warnings or debris")
	# Clear the layer above a previously keyed tunnel from the top.
	for dx in range(-3, 4):
		for dy in range(5, 2, -1):
			g.set_mat(TUNNEL.x + dx, TUNNEL.y - dy, Cell.AIR)
	_cut(m, TUNNEL)
	_step(m, 5)
	t.check(not col.stress.warned, "three-layer tunnel remains intact")
	for dx in range(-3, 4):
		m.damage_cell(TUNNEL + Vector2i(dx, -2), 3.0, 0, false, "drill")
	_step(m, 5)
	t.check(col.stress.warnings.has(TUNNEL), "top-down cuts also reach the loaded underside")
