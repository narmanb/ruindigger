extends Node
## Run with --fixed-fps 60. Use actual wall intervals, never simulated delta,
## for the host comparison. No per-frame disk writes in the measured loop.
## Repeat with -- low_effects=1 and compare the end-state hashes by scenario.
const SEED := 572950
const DT := 1.0 / 60.0
const N := 240
## Settlement scenes: contract seed and the faction to stand in. The player
## waits at the camp mouth so the crew sees them, chases and swings.
const TOWN_SEEDS := {"camp": [2, "raiders"], "village": [VILLAGE_SEED, "molefolk"]}
const VILLAGE_SEED := 22
var ok := true


func _ready() -> void:
	Progress.path = "user://profile_test.json"
	Settings.path = "user://profile_test.cfg"
	Progress.reset()
	Settings.values.perf_record = true
	Settings.values.camera_zoom = 1.4
	Settings.values.sand_physics = 2
	Settings.values.structural_physics = 2
	Settings.values.low_effects = "low_effects=1" in OS.get_cmdline_user_args()
	_run.call_deferred()


func _run() -> void:
	if not " ".join(OS.get_cmdline_user_args()).contains("only="):
		_kernels()
	if "kernels" not in OS.get_cmdline_user_args():
		var only := ""
		for a in OS.get_cmdline_user_args():
			if a.begins_with("only="):
				only = a.substr(5)
		for scenario in ["mine", "deep", "split", "weigh", "cast", "camp", "village"]:
			if only.is_empty() or scenario in only.split(","):
				await _scene(scenario)
		await Game.goto("title", true)
	print("PROFILE_OK ", ok)
	get_tree().quit(0 if ok else 1)


func _record(label: String, samples: Array[int], counters: Dictionary) -> void:
	var sorted := samples.duplicate()
	sorted.sort()
	var n := samples.size()
	var report := {"scenario": label, "low_effects": Settings.low_effects(), "n": n, "seed": SEED, "elapsed_us": samples,
		"median_us": sorted[ceili(n * 0.50) - 1], "p95_us": sorted[ceili(n * 0.95) - 1],
		"p99_us": sorted[ceili(n * 0.99) - 1], "max_us": sorted.back(), "counters": counters}
	print("PROFILE ", JSON.stringify(report))


func _kernels() -> void:
	# Standard map dimensions. Cycle all materials and retain a varying
	# mixture of near-still and changing depths across the whole view.
	var g := TerrainGrid.new(Balance.MAP_W, Balance.MAP_H)
	for i in g.mat.size():
		g.mat[i] = i % 12
		g.water[i] = (i * 17) % (Balance.WATER_MAX + 1)
		g.lava[i] = (i * 31) % (Balance.LAVA_MAX + 1)
	var w := WaterRenderer.new()
	var l := LavaRenderer.new()
	w.grid = g
	l.grid = g
	w.disp.resize(g.mat.size())
	l.disp.resize(g.mat.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for kind in ["still", "moving"]:
		var window := Rect2(240, 320, 640, 360)
		var times: Array[int] = []
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		for frame in range(-30, N):
			if kind == "moving":
				window.position.x = float((frame + 30) * 4)
				for j in 128:
					var idx := rng.randi_range(16, 50) * g.w + rng.randi_range(8, 120)
					g.water[idx] = rng.randi_range(0, Balance.WATER_MAX)
					g.lava[idx] = rng.randi_range(0, Balance.LAVA_MAX)
			var start := Time.get_ticks_usec()
			w._ease(DT, window)
			l._ease(DT, window)
			var us := Time.get_ticks_usec() - start
			if frame >= 0:
				times.append(us)
				digest.update(w.disp.to_byte_array())
				digest.update(l.disp.to_byte_array())
		_record(kind, times, {"display_sha256": digest.finish().hex_encode()})
	w.free()
	l.free()
	var setup_times: Array[int] = []
	var mask_ok := true
	for trial in range(-2, 12):
		var host := Node2D.new()
		var water := WaterRenderer.new()
		host.add_child(water)
		var sim := WaterSim.new(g)
		var start := Time.get_ticks_usec()
		water.setup(g, sim, host)
		var elapsed := Time.get_ticks_usec() - start
		if trial >= 0:
			setup_times.append(elapsed)
		var mask := water.mask_img.get_data()
		for i in g.mat.size():
			if mask[i] != (255 if Cell.is_solid(g.mat[i]) else 0):
				mask_ok = false
		g.set_mat(0, 0, Cell.HARD)
		mask_ok = mask_ok and water.mask_img.get_data()[0] == 255
		g.set_mat(0, 0, Cell.AIR)
		mask_ok = mask_ok and water.mask_img.get_data()[0] == 0
		host.free()
	ok = ok and mask_ok
	_record("water_setup", setup_times, {"mask_ok": mask_ok})


func _scene(label: String) -> void:
	seed(SEED)
	if label in ["mine", "deep", "camp", "village"]:
		Game.contract = Balance.CONTRACTS[0].duplicate()
		Game.contract.seed = int(TOWN_SEEDS[label][0]) if label in TOWN_SEEDS else SEED
		Game.start_run(false)
		Game.run.stage = "mine" if label in TOWN_SEEDS else label
		Game.run.no_pressure = true
		await Game.goto("mine", true)
	else:
		if not Game.start_mission(label, SEED):
			ok = false
			return
		while Game._busy:
			await get_tree().process_frame
	var m: Node = Game.current
	var pl: Player = m.player
	pl.invuln = 1e9
	pl.input_override = {"x": 0.0}
	if label in TOWN_SEEDS:
		var found := false
		for site: Dictionary in Settlements.sites(m.data):
			if Settlements.faction(site) == TOWN_SEEDS[label][1]:
				var room: Rect2i = site.rect
				var c: Vector2i = site.mouth if label == "camp" else Vector2i(room.get_center().x, room.end.y - 1)
				pl.global_position = Vector2((c.x + 0.5) * Balance.CELL, (c.y + 1) * Balance.CELL - Player.HALF.y)
				found = true
				break
		ok = ok and found
	for frame in 30:
		await get_tree().process_frame
	if m.works:
		var proof: Dictionary = m.data.witnesses[0]
		for x in proof.turns:
			m.works.use(x)
		m.works.use(proof.trigger)
	var base: Dictionary = Perf._sys_total.duplicate()
	var counters := {"load": Perf.last_load.duplicate(), "start_bytes": OS.get_static_memory_usage()}
	var changes: int = m.grid.edits
	var collisions: int = m.view.collision_rebuilds
	var redraws: int = m.view.redraw_count
	var times: Array[int] = []
	var begin := Time.get_ticks_usec()
	for frame in N:
		if label == "mine":
			pl.input_override = {"drill": frame < 150, "y": 1.0}
		await get_tree().process_frame
		var end := Time.get_ticks_usec()
		times.append(end - begin)
		begin = end
	counters.end_bytes = OS.get_static_memory_usage()
	# Hash outside the timed window. This catches quality settings changing
	# terrain or airborne liquid even if a puzzle still reports success.
	var grid: TerrainGrid = m.grid
	var water: WaterSim = m.water
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([grid.mat, grid.hp, grid.ore, grid.water, grid.lava, grid.sand,
			water.drop_pos, water.drop_vel, water.drop_src, water.drop_vol]))
	counters.terrain_sha256 = digest.finish().hex_encode()
	counters.enemies = m.enemies.size()
	counters.edits = m.grid.edits - changes
	counters.rebuilds = m.view.collision_rebuilds - collisions
	counters.redraws = m.view.redraw_count - redraws
	counters.system_us = {}
	for k in base:
		counters.system_us[k] = Perf._sys_total[k] - base[k]
	if m.works:
		var proof: Dictionary = m.data.witnesses[0]
		counters.won = Game.mission_goal_met() and m.works.ticks == proof.ticks and m.works.held == proof.held
		ok = ok and counters.won
	_record(label, times, counters)
