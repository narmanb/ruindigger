extends Node
## Same script runs against the parent revision. Real enemies in a synthetic
## gallery, one simulated physics tick per sample. Excludes rendering, world
## generation and unrelated physics. Use a fresh process per comparison.

const ACTORS := 48
const FRAMES := 600
const WARMUP := 60
const SEED := 572950
const STEP := 1.0 / 60.0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Progress.path = "user://bench_progress.json"
	Settings.path = "user://bench_config.cfg"
	var passed := true
	for scenario in ["patrol", "drill", "chase"]:
		if not _measure(scenario):
			passed = false
	get_tree().quit(0 if passed else 1)


func _measure(scenario: String) -> bool:
	seed(SEED)
	var m: Node = load("res://src/world/mine.gd").new()
	var g := TerrainGrid.new(64, 32)
	for x in g.w:
		g.set_mat(x, 17, Cell.HARD)
		g.set_mat(x, 9, Cell.HARD)
	m.grid = g
	m.seed_value = SEED
	m.player = Player.new()
	m.player.invuln = 1e9
	m.glow_root = Node2D.new()
	m.entity_root = Node2D.new()
	add_child(m.glow_root)
	add_child(m.entity_root)
	# Include the real contact sampler on request. Keep the original benchmark
	# available for comparison with 8B.1.
	var currents := "currents" in OS.get_cmdline_user_args()
	var digest := HashingContext.new()
	if currents:
		m.water = WaterSim.new(g)
		digest.start(HashingContext.HASH_SHA256)
	var eco = null
	if "ecosystem" in m:
		eco = load("res://src/enemies/ecosystem.gd").new(m)
		m.ecosystem = eco
	for i in ACTORS:
		# Both surfaces and free flight, with shared and distinct starts.
		var x := 24 + i % 16
		if i < 16:
			m.spawn_flier(Vector2i(x, 14))
		else:
			m.spawn_crawler(Vector2i(x, 16))
	var times: Array[int] = []
	var steps := 0
	var active := 0
	var windups := 0
	var valid := true
	for frame in range(-WARMUP, FRAMES):
		var side := 1 if posmod(frame, 180) < 90 else -1
		var goal := Vector2i(32 + side * 7, 16)
		m.player.global_position = g.cell_center(goal if scenario == "chase" else Vector2i(32, 31))
		if currents:
			if frame == 100:
				for x in range(24, 40):
					m.water.motion.record(Vector2i(x, 16), Vector2(160, 0), 1.0)
			if frame >= 100 and frame % 4 == 0:
				m.water.motion.advance(Balance.WATER_TICK)
		var before := Time.get_ticks_usec()
		if eco != null:
			eco.advance()
		if scenario == "drill":
			if frame % 90 == 0:
				g.set_mat(32, 14, Cell.HARD if side > 0 else Cell.AIR, true)
			if frame % 5 == 0:
				m.noise(g.cell_center(goal), 20.0)
		for e: Crawler in m.enemies:
			var cell := e.cell
			var old := e.windup
			e._physics_process(STEP)
			steps += int(cell != e.cell)
			windups += int(e.windup > 0 and old <= 0)
		if frame >= 0:
			times.append(Time.get_ticks_usec() - before)
		for e: Crawler in m.enemies:
			if currents:
				digest.update(var_to_bytes([e.cell, e.next_cell, e.global_position, e.path,
					e.state, e.windup, e.hp, e.water_travel, e.rng.state]))
			active += int(not e.asleep)
			if g.is_solid(e.cell.x, e.cell.y) or e.state == Crawler.S.DEAD:
				valid = false
	times.sort()
	var stats := {"scenario": scenario, "seed": SEED, "actors": m.enemies.size(),
		"frames": times.size(), "median_us": times[FRAMES / 2], "p95_us": times[FRAMES * 95 / 100 - 1],
		"p99_us": times[FRAMES * 99 / 100 - 1], "worst_us": times.back(),
		"steps": steps, "windups": windups, "active_ticks": active, "valid": valid}
	if eco != null:
		stats.merge({"searches": eco.searches, "max_per_tick": eco.peak, "hits": eco.hits,
			"deferred": eco.deferred, "routes": eco.routes.size()})
	if currents:
		stats["sha256"] = digest.finish().hex_encode()
	print("ENCOUNTER ", JSON.stringify(stats))
	m.entity_root.free()
	m.glow_root.free()
	m.player.free()
	m.free()
	return valid and steps > 0 and active == (WARMUP + FRAMES) * ACTORS and (scenario != "chase" or windups > 0)
