extends Node
## Deterministic 8B.2 workloads. Copy this scene and script to the parent
## revision for comparison. Read back the physics server outside timed spans.

const SEED := 299084
const DT := 1.0 / 60.0
var valid := true


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_pour()
	_over_budget()
	_terrain()
	print("SIM_OK ", valid)
	get_tree().quit(0 if valid else 1)


func _digest() -> HashingContext:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	return h


func _record(label: String, times: Array[int], h: HashingContext, counts: Dictionary) -> void:
	var sorted := times.duplicate()
	sorted.sort()
	var n := times.size()
	print("SIM ", JSON.stringify({"scenario": label, "seed": SEED, "elapsed_us": times,
		"median_us": sorted[ceili(n * 0.5) - 1], "p95_us": sorted[ceili(n * 0.95) - 1],
		"p99_us": sorted[ceili(n * 0.99) - 1], "max_us": sorted.back(),
		"sha256": h.finish().hex_encode(), "counts": counts}))


func _snapshot(h: HashingContext, w: WaterSim) -> void:
	h.update(w.grid.water)
	h.update(var_to_bytes([w.active.keys(), w.drop_pos, w.drop_vel, w.drop_vol, w.drop_src,
		w.splashes, w.motion.cells, w.pressure.surfaces, w.pressure.work, w.pressure.jets,
		w.pressure.discharge, w.last_moves, w.deposits, w.lost]))


func _pour() -> void:
	# A side breach and stepped spillway. Exercise supported pressure, falling
	# drops, a moving obstruction, half-full sand and adjacent hot cells.
	var g := TerrainGrid.new(64, 40)
	for x in g.w:
		g.set_mat(x, 37, Cell.HARD)
		if x <= 20:
			g.set_mat(x, 15, Cell.HARD)
		if x >= 28 and x <= 42:
			g.set_mat(x, 24, Cell.HARD)
	for y in range(4, 15):
		g.set_mat(20, y, Cell.HARD)
		for x in 20:
			g.set_water(x, y, Balance.WATER_MAX)
	var w := WaterSim.new(g)
	w.pour_rng = RandomNumberGenerator.new()
	w.pour_rng.seed = SEED
	var initial := w.total()
	var peak := 0
	var jets := 0
	var h := _digest()
	var times: Array[int] = []
	for frame in 360:
		match frame:
			0, 120:
				g.set_mat(20, 14, Cell.AIR)
			90:
				g.set_mat(20, 14, Cell.HARD)
			140:
				g.set_sand(23, 36, Balance.SAND_MAX / 2)
				g.set_lava(24, 36, Balance.LAVA_MAX)
			190:
				g.set_sand(23, 36, 0)
				g.set_lava(24, 36, 0)
				w.wake(23, 36)
			240:
				g.set_mat(20, 13, Cell.AIR)
		var tick := w.steps
		var start := Time.get_ticks_usec()
		w.update(DT)
		times.append(Time.get_ticks_usec() - start)
		if w.steps != tick:
			jets += w.pressure.jets
		peak = maxi(peak, w.drop_count())
		valid = valid and w.total() + w.lost == initial
		_snapshot(h, w)
	valid = valid and peak > 0 and jets > 0 and w.deposits > 0
	_record("breach", times, h, {"units": initial, "peak": peak, "jets": jets,
		"lost": w.lost, "deposits": w.deposits, "steps": w.steps})


func _over_budget() -> void:
	# Exercise both sweep directions, deferred work and bottom-edge keys.
	var g := TerrainGrid.new(68, 42)
	var w := WaterSim.new(g)
	w.pour_rng = RandomNumberGenerator.new()
	w.pour_rng.seed = SEED
	for i in g.water.size():
		g.set_water(i % g.w, i / g.w, 1 + i % 7)
	var total := w.total()
	var h := _digest()
	var times: Array[int] = []
	for tick in 6:
		w.wake_all()
		valid = valid and w.active.size() > Balance.WATER_BUDGET
		var start := Time.get_ticks_usec()
		w.step()
		times.append(Time.get_ticks_usec() - start)
		valid = valid and w.total() + w.lost == total
		_snapshot(h, w)
	_record("saturated", times, h, {"units": total, "remaining": w.active.size()})


func _shapes(body: RID, h: HashingContext) -> void:
	var count := PhysicsServer2D.body_get_shape_count(body)
	h.update(var_to_bytes(count))
	for i in count:
		var shape := PhysicsServer2D.body_get_shape(body, i)
		h.update(var_to_bytes([PhysicsServer2D.shape_get_type(shape),
			PhysicsServer2D.shape_get_data(shape), PhysicsServer2D.body_get_shape_transform(body, i)]))


func _terrain() -> void:
	var g := TerrainGrid.new(35, 19)
	for x in g.w:
		g.set_mat(x, 14, Cell.HARD)
		g.set_mat(x, 18, Cell.HARD)
		if x % 3 == 0:
			g.set_mat(x, 5, Cell.PLATFORM)
			g.set_mat(x, 8, Cell.SOFT)
	var v := TerrainView.new()
	var glow := Node2D.new()
	add_child(glow)
	add_child(v)
	v.setup(g, glow)
	var h := _digest()
	var times: Array[int] = []
	var peak := 0
	for tick in 96:
		var x := tick % g.w
		g.set_sand(x, 13, (tick * 7) % (Balance.SAND_MAX + 1))
		g.set_sand(x, 17, Balance.SAND_MAX if tick % 2 else 0)
		g.set_sand(x, 16, tick % 9)
		if tick % 8 == 0:
			g.set_mat(x, 5, Cell.AIR if x % 3 == 0 else Cell.PLATFORM)
			g.set_mat(x, 8, Cell.AIR if x % 3 == 0 else Cell.HARD)
		var start := Time.get_ticks_usec()
		v._physics_process(1.0 / Balance.SAND_COLLISION_HZ)
		times.append(Time.get_ticks_usec() - start)
		for key: Vector2i in v.bodies:
			_shapes(v.bodies[key], h)
			peak = maxi(peak, v.shape_count(key))
		for key: Vector2i in v.platform_bodies:
			h.update(var_to_bytes(key))
			_shapes(v.platform_bodies[key], h)
	valid = valid and peak > 0 and v.collision_rebuilds > times.size()
	_record("terrain", times, h, {"rebuilds": v.collision_rebuilds, "peak_shapes": peak})
	v.free()
	glow.free()
