extends RefCounted
## suite=eco. Use a live mine so damage, collapse warnings, codex and orders
## take the real game path. Synchronous 60 Hz encounters don't depend on FPS.
const A := Vector2i(60, 50)
const B := Vector2i(68, 50)
const STEP := 1.0 / 60.0


static func run(t: Node) -> void:
	Game.contract = Balance.CONTRACTS[0].duplicate()
	Game.contract.seed = 7
	Game.start_run(false)
	Game.run.no_pressure = true
	await Game.goto("mine", true)
	await t._frames(5)
	var m: Node = Game.current
	m.player.invuln = 1e9
	m.player.input_override = {"x": 0.0}
	t.check(m.ecosystem != null and m.ecosystem.ambient, "main mine activates wildlife")
	_navigation(t, m)
	_schedule(t, m)
	_life(t, m)
	_alarms(t, m)
	_protection(t, m)
	_credit(t, m)
	for stage in ["practice", "mission", "deep"]:
		m.stage = stage
		t.check(Ecosystem.new(m).ambient == (stage == "deep"), stage + " wildlife policy")
	m.stage = "mine"
	await Game.goto("title", true)
	await t._frames(4)


static func _arena(m: Node) -> Ecosystem:
	for e in m.enemies:
		if is_instance_valid(e):
			e.free()
	m.enemies.clear()
	var g: TerrainGrid = m.grid
	for x in range(42, 92):
		for y in range(47, 53):
			g.set_flag(x, y, 255, false)
			g.set_water(x, y, 0)
			g.set_lava(x, y, 0)
			g.ore[g.idx(x, y)] = 0
			g.set_mat(x, y, Cell.BEDROCK if x in [42, 91] or y <= 48 or y > 50 else Cell.AIR)
	m.collapse.pending.clear()
	m.collapse.stress.warnings.clear()
	m.anchored.clear()
	m.player.global_position = g.cell_center(Vector2i(63, 34))
	m.ecosystem = Ecosystem.new(m)
	return m.ecosystem


static func _advance(m: Node, count: int) -> void:
	for i in count:
		m.ecosystem.advance()
		for e: Crawler in m.enemies.duplicate():
			e._physics_process(STEP)


static func _navigation(t: Node, m: Node) -> void:
	t.section("Live edits, route copies, sensory cache and budget")
	var eco := _arena(m)
	var g: TerrainGrid = m.grid
	var probes := {}
	var goal := Vector2i(5, 5)
	var wall := Vector2i(3, 3)
	var can_enter := func(cell: Vector2i) -> bool:
		probes[cell] = int(probes.get(cell, 0)) + 1
		return cell != wall and g.in_bounds(cell.x, cell.y)
	var route := GridPath.find(g, Vector2i(2, 2), goal, 4, can_enter, true)
	t.check(route.back() == goal and probes[wall] == 1 and probes[goal] == 1,
		"an exact search checks a shared wall and target once each")
	GridPath.find(g, Vector2i(2, 2), goal, 4, can_enter, true)
	t.check(probes[wall] == 2, "a later search rechecks the wall")
	var c: Crawler = m.spawn_crawler(A)
	var d: Crawler = m.spawn_crawler(A)
	var a := g.cell_center(A)
	var b := g.cell_center(B)
	t.check(eco.visible(a, b) and eco.plan(c, B) and c.path.size() == 7, "open gallery reaches player approach cell")
	c.path.clear()
	t.check(eco.plan(d, B) and d.path.size() == 7 and eco.hits == 1, "consumers cannot corrupt a route")
	g.set_mat(102, 50, Cell.SOFT)
	t.check(eco.plan(d, B) and eco.hits == 2, "distant changes preserve local routes")
	for y in [49, 50]:
		g.set_mat(64, y, Cell.SOFT)
	t.check(not eco.visible(a, b) and eco.plan(c, B) and c.path.is_empty(), "wall invalidates sight and path immediately")
	t.check(eco.plan(d, B) and d.path.is_empty() and eco.hits == 3, "unreachable destinations are cached")
	m.damage_cell(Vector2i(64, 50), 99.0, 0, false, "drill")
	t.check(eco.visible(a, b) and eco.plan(c, B) and not c.path.is_empty(), "breach invalidates a negative result")
	t.check(not eco.plan(d, B + Vector2i.RIGHT) and eco.deferred == 1, "excess work waits")
	eco.advance()
	t.check(eco.plan(d, B + Vector2i.RIGHT) and not d.path.is_empty(), "a delayed route can run next tick")
	var f: Flier = m.spawn_flier(A)
	t.check(eco.plan(f, B) and eco.used == 2, "a flight path cannot reuse the surface cache")
	t.check(eco.plan(f, B, true) and f.path.back() == B, "exact goals do not stop at attack range")
	c._step(STEP)
	var blocked := c.next_cell
	g.set_mat(blocked.x, blocked.y, Cell.HARD)
	c._step(1.0)
	t.check(c.cell == A and c.next_cell == A and c.path.is_empty() and c.global_position == a, "solidifying a destination mid-step cancels the crossing")
	g.set_mat(blocked.x, blocked.y, Cell.AIR)
	eco.advance()
	for i in Balance.ECO_ROUTES + 12:
		eco.advance()
		eco.plan(c, Vector2i(44 + i % 42, 49 + (i / 42) % 2), i >= 84)
		eco.visible(a, g.cell_center(Vector2i(i % 80, i / 80)))
	t.check(eco.routes.size() == Balance.ECO_ROUTES and eco.peak == Balance.ECO_SEARCHES, "bounded route table and hard per-tick search cap")
	for i in Balance.ECO_RAYS + 1:
		eco.visible(a, g.cell_center(Vector2i(i % 80, i / 80)))
	t.check(eco.rays.size() <= Balance.ECO_RAYS, "sight cache is bounded")
	for x in range(44, 75):
		g.set_mat(x, 50, Cell.SOFT)
		m.damage_cell(Vector2i(x, 50), 99.0, 0, false, "drill")
	t.check(eco.openings.size() == Balance.ECO_OPENINGS and not eco.openings.has(Vector2i(44, 50)), "only recent tunnel mouths survive a blast")
	for i in Balance.ECO_OPEN_TICKS + Balance.ECO_IDLE_TICKS:
		eco.advance()
	t.check(eco.openings.is_empty(), "old openings expire")


static func _schedule(t: Node, m: Node) -> void:
	t.section("Staggered decisions, drilling and deterministic replay")
	var eco := _arena(m)
	var g: TerrainGrid = m.grid
	var phases := {}
	for i in 36:
		var c: Crawler = m.spawn_crawler(Vector2i(45 + i % 12, A.y))
		phases[c.habitat.danger_due] = true
	t.check(phases.size() == Balance.ECO_SENSOR_TICKS, "environment checks occupy all scheduling slots")
	for i in 20:
		m.noise(g.cell_center(B), 28.0)
	t.check(eco.searches == 0 and m.enemies[0].state == Crawler.S.INVESTIGATE, "sound is immediate, search is deferred")
	for i in 30:
		m.noise(g.cell_center(B), 28.0)
		_advance(m, 1)
	var moved := 0
	for i in 36:
		var c: Crawler = m.enemies[i]
		moved += int(c.cell.x > 45 + i % 12)
	t.check(moved == 36 and eco.peak <= Balance.ECO_SEARCHES and eco.hits >= 24 and eco.searches <= 12, "36 investigators make progress without starvation or per-pulse BFS (%d moved, %d searches)" % [moved, eco.searches])
	var c: Crawler = m.enemies[0]
	c.lure(g.cell_center(A))
	t.check(c.target_cell == A and c.state == Crawler.S.INVESTIGATE, "a lure retargets an active investigation")
	eco = _arena(m)
	for y in [49, 50]:
		g.set_mat(64, y, Cell.BEDROCK)
	for i in 12:
		m.spawn_crawler(Vector2i(50 + i, 50))
	for i in 8:
		m.noise(g.cell_center(B + Vector2i(i, 0)), 32.0)
		_advance(m, 1)
	t.check(eco.searches == 12 and m.enemies.back().repath_t > 0.0, "shifting noise behind a sealed wall cannot monopolise the queue")
	eco = _arena(m)
	c = m.spawn_crawler(A)
	m.player.global_position = g.cell_center(Vector2i(10, 10))
	c.hear(g.cell_center(B), 10.0)
	_advance(m, 180)
	t.check(c.asleep and eco.searches == 0, "sleeping creatures never search")
	var first := _replay(m, 7)
	var again := _replay(m, 7)
	var different := _replay(m, 8)
	print("ECO replay ", first, " / ", again, " alternate ", different)
	t.check(first == again and first != different, "same seed replays patrols despite unrelated global RNG calls")
	m.seed_value = 7


static func _replay(m: Node, s: int) -> int:
	_arena(m)
	m.seed_value = s
	var c: Crawler = m.spawn_crawler(A)
	var log := [c.habitat.guard]
	for i in 90:
		randi()
		_advance(m, 6)
		log.append([c.cell, c.state, c.habitat.intent])
	return hash(log)


static func _life(t: Node, m: Node) -> void:
	t.section("Territory, new tunnels and feeding")
	var eco := _arena(m)
	var g: TerrainGrid = m.grid
	var c: Crawler = m.spawn_crawler(A)
	c.habitat.guard = true
	c.home = B
	_advance(m, 1)
	t.check(c.habitat.intent == Habitat.Intent.RETURN and c.next_cell.x > A.x, "territorial crawler heads home")
	_advance(m, 312)
	t.check(c.cell.distance_to(B) < 2, "the nest is reached by walking")
	eco = _arena(m)
	c = m.spawn_crawler(A)
	c.habitat.guard = false
	g.set_mat(B.x, B.y, Cell.SOFT)
	m.damage_cell(B, 99.0, 0, false, "drill")
	_advance(m, 1)
	t.check(c.home == A and c.habitat.intent == Habitat.Intent.MOVE, "fresh cave attracts a migrant without teleporting it")
	_advance(m, 312)
	t.check(c.home == B and not eco.openings.has(B) and c.habitat.rest_until > eco.tick, "migration consumes the opening only on arrival")
	_arena(m)
	c = m.spawn_crawler(A)
	c.habitat.guard = false
	g.set_mat(B.x, B.y, Cell.SOFT)
	m.damage_cell(B, 99.0, 0, false, "drill")
	_advance(m, 5)
	g.set_mat(B.x, B.y, Cell.HARD)
	_advance(m, 330)
	t.check(c.home == A and c.cell != B, "sealed openings are abandoned")
	_arena(m)
	var f: Flier = m.spawn_flier(A)
	c = m.spawn_crawler(A)
	var kills := int(Game.run.get("kills", 0))
	var n: int = m.entity_root.get_child_count()
	_advance(m, 1)
	t.check(f.habitat.intent == Habitat.Intent.FEED and c.hp == c.max_hp, "flier telegraphs before feeding")
	_advance(m, Balance.ECO_FEED_TICKS)
	t.check(c.hp == c.max_hp - Balance.ECO_FEED_DAMAGE and c.state == Crawler.S.FLEE and f.habitat.rest_until > f.eco.tick, "one meal starts a retreat and then satiates the flier")
	_advance(m, 300)
	t.check(m.enemies.size() == 2 and m.entity_root.get_child_count() == n and int(Game.run.get("kills", 0)) == kills and not Progress.has_entry("creature:crawler"), "no spawning, drops, kill credit or discovery from wildlife feeding")
	_arena(m)
	f = m.spawn_flier(A)
	c = m.spawn_crawler(A)
	_advance(m, 1)
	f.hear(g.cell_center(B), 12.0)
	_advance(m, Balance.ECO_FEED_TICKS + 1)
	t.check(c.hp == c.max_hp and f.state == Crawler.S.INVESTIGATE, "drilling interrupts feeding")


static func _alarms(t: Node, m: Node) -> void:
	t.section("Rising water, structural warnings and species exceptions")
	_arena(m)
	var g: TerrainGrid = m.grid
	var c: Crawler = m.spawn_crawler(A)
	c.windup = Balance.CRAWLER_WINDUP
	c.state = Crawler.S.CHASE
	g.set_water(A.x, A.y, Balance.WATER_MAX / 4)
	_advance(m, 2)
	t.check(c.state == Crawler.S.FLEE and c.windup == 0.0 and c.hp == c.max_hp, "rising water interrupts attack before drowning damage")
	g.set_water(A.x, A.y, Balance.WATER_MAX)
	_advance(m, 24)
	t.check(c.hp < c.max_hp and c.cell != A and g.get_water(c.cell.x, c.cell.y) == 0, "water still hurts during a successful escape")
	_arena(m)
	var roof := A + Vector2i.UP * 2
	c = m.spawn_crawler(A)
	g.set_mat(roof.x, roof.y, Cell.HARD)
	m.collapse._boulder_checks.clear()
	m.collapse.check_boulder(roof)
	m.collapse.pending[roof + Vector2i.RIGHT] = 1.0
	t.check(m.collapse.owns(roof) and not c.eco.unsafe(A), "unrelated warning cannot turn an inspection into a false alarm")
	m.collapse.pending.clear()
	m.collapse.pending[roof] = 1.0
	_advance(m, 24)
	t.check(c.cell.x != A.x, "loose roof provokes lateral flight")
	_arena(m)
	var f: Flier = m.spawn_flier(A)
	m.collapse.stress.warnings[roof] = {"remaining": 1.0}
	_advance(m, 24)
	t.check(f.cell.x != A.x, "structural crack warning also prompts escape")
	_arena(m)
	var eel: Eel = m.spawn_kin("eel", A)
	g.set_water(A.x, A.y, Balance.WATER_MAX)
	_advance(m, 30)
	t.check(eel.habitat == null and eel.wet() and eel.hp == eel.max_hp, "water still shelters eels")
	for kind in ["slag", "spore", "eater", "burrower"]:
		var specialist: Crawler = m.spawn_kin(kind, B)
		t.check(specialist.species == kind and specialist.habitat == null, "retain specialized behavior for " + kind)


static func _protection(t: Node, m: Node) -> void:
	t.section("Terrain and deposits stay under mine authority")
	_arena(m)
	var g: TerrainGrid = m.grid
	var c: Crawler = m.spawn_crawler(A)
	var b: Burrower = m.spawn_kin("burrower", B)
	var wall := A + Vector2i.RIGHT
	m.player.global_position = g.cell_center(B)
	g.set_mat(wall.x, wall.y, Cell.SOFT)
	for flag in [Cell.F_PROTECTED, Cell.F_WATER_SAFE, Cell.F_NO_RUBBLE]:
		g.set_flag(wall.x, wall.y, flag)
		c._begin_tunnel()
		t.check(c.state != Crawler.S.TUNNEL and not b.diggable(wall), "protected flag %d stops both diggers" % flag)
		g.set_flag(wall.x, wall.y, flag, false)
	g.set_water(wall.x + 1, wall.y, 1)
	t.check(not m.enemy_can_dig(wall), "water dam is left alone")
	g.set_water(wall.x + 1, wall.y, 0)
	g.set_lava(wall.x + 1, wall.y, 1)
	t.check(not m.enemy_can_dig(wall), "lava dam is left alone")
	g.set_lava(wall.x + 1, wall.y, 0)
	g.set_flag(wall.x, wall.y, Cell.F_WATER_SAFE)
	var hp := g.hp[g.idx(wall.x, wall.y)]
	_strike(m, wall)
	t.check(g.hp[g.idx(wall.x, wall.y)] == hp, "sentry fire spares a reserved wall")
	g.set_flag(wall.x, wall.y, Cell.F_WATER_SAFE, false)
	_strike(m, wall)
	t.check(g.hp[g.idx(wall.x, wall.y)] < hp, "ordinary sediment still takes bolt damage")
	c._begin_tunnel()
	t.check(c.state == Crawler.S.TUNNEL, "ordinary sediment remains chewable")
	m.anchored[wall] = 5.0
	c._tunnel(Balance.CRAWLER_TUNNEL_TIME)
	t.check(g.is_solid(wall.x, wall.y) and c.state == Crawler.S.CHASE, "last-second bolt stops a chew")
	m.anchored.clear()
	c._begin_tunnel()
	g.ore[g.idx(wall.x, wall.y)] = Cell.ORE_COPPER
	c._tunnel(Balance.CRAWLER_TUNNEL_TIME)
	t.check(g.get_ore(wall.x, wall.y) == Cell.ORE_COPPER and g.is_solid(wall.x, wall.y) and not b.diggable(wall), "ore is rechecked at impact")
	g.ore[g.idx(wall.x, wall.y)] = 0
	c._begin_tunnel()
	c._tunnel(Balance.CRAWLER_TUNNEL_TIME)
	t.check(not g.is_solid(wall.x, wall.y) and c.chew_cd > 0.0, "a legal chew creates one opening and a cooldown")


static func _strike(m: Node, c: Vector2i) -> void:
	var bolt := Sentry.Bolt.new()
	bolt.mine = m
	bolt.position = m.grid.cell_center(c)
	m.entity_root.add_child(bolt)
	bolt._physics_process(STEP)


static func _credit(t: Node, m: Node) -> void:
	t.section("Kills, terrain credit, species discovery and trapped wildlife")
	var eco := _arena(m)
	var g: TerrainGrid = m.grid
	var kills := int(Game.run.get("kills", 0))
	var terrain := int(Game.run.get("terrain_kills", 0))
	var records := int(Progress.stats.get("terrain_kills", 0))
	var c: Crawler = m.spawn_crawler(A)
	for d: Vector2i in Ecosystem.DIRECTIONS:
		g.set_mat(A.x + d.x, A.y + d.y, Cell.HARD)
	g.set_water(A.x, A.y, Balance.WATER_MAX)
	_advance(m, 380)
	t.check(c.state == Crawler.S.DEAD and c.last_hit == "water" and not m.enemies.has(c), "sealed crawler drowns")
	t.check(eco.searches <= 1 + 380 / Balance.ECO_ESCAPE_RETRY, "no repeated search every tick in a sealed pocket")
	c.die()
	t.check(int(Game.run.kills) == kills + 1 and int(Game.run.terrain_kills) == terrain + 1 and Progress.has_entry("creature:crawler"), "water awards one kill, terrain objective and codex page exactly once")
	var f: Flier = m.spawn_flier(B)
	f.hp = 1.0
	f.crushed()
	t.check(f.last_hit == "rubble" and Progress.has_entry("creature:flier") and int(Progress.stats.terrain_kills) == records + 2, "rubble counts for records and unlocks the correct species")
	var b: Burrower = m.spawn_kin("burrower", B)
	b.last_hit = "drill"
	b.hit(b.hp + 1, b.global_position, false)
	t.check(int(Game.run.kills) == kills + 3 and int(Game.run.terrain_kills) == terrain + 2 and Progress.has_entry("creature:burrower"), "direct kill leaves terrain credit unchanged")
