class_name WaterSim
extends RefCounted
## Cellular water on the terrain grid. Each open cell holds 0..WATER_MAX units.
## Only "active" cells (recently changed or next to a change) are simulated, so a
## settled lake costs nothing. Water is conserved except when a solid lands on
## it with nowhere to go (it is then squeezed out and lost).

var grid: TerrainGrid
var active: Dictionary = {}
var _acc := 0.0
var steps := 0
var last_moves := 0
var lost := 0
# Free-falling water leaves the grid as droplets so it pours as a continuous
# stream with momentum, then merges back in where it lands.
var drop_pos := PackedVector2Array()
var drop_vel := PackedVector2Array()
var drop_vol := PackedInt32Array()
var drop_src := PackedInt32Array()   # emitting cell index: lets the renderer join a stream
var splashes: Array[Vector2] = []   # landing points this frame (for FX)
var deposits := 0
var motion := WaterMotion.new()
var pressure: WaterPressure


# Only generation runs on fixed geometry. No scene consumes currents or
# splash positions until Mine creates a fresh runtime sim.
var _drops_rng: RandomNumberGenerator
# A repeatable live pour still needs dynamic passability, grid signals and currents.
var pour_rng: RandomNumberGenerator
var _passable := PackedByteArray()
var _sweep := PackedInt32Array()
const NEIGHBOURS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
const LEFT_FIRST := [-1, 1]
const RIGHT_FIRST := [1, -1]


static func for_generation(g: TerrainGrid, stage_seed: int) -> WaterSim:
	var rng := RandomNumberGenerator.new()
	rng.seed = stage_seed
	return WaterSim.new(g, rng)


func _init(g: TerrainGrid, drops_rng: RandomNumberGenerator = null) -> void:
	grid = g
	pressure = WaterPressure.new(g)
	_drops_rng = drops_rng
	if _drops_rng:
		_passable.resize(g.mat.size())
		for i in g.mat.size():
			_passable[i] = int(not Cell.is_solid(g.mat[i]) and g.lava[i] == 0 and g.sand[i] < Balance.SAND_MAX / 2)
	else:
		grid.cell_changed.connect(_on_cell_changed)


# Preserve the fixed missions' Godot 4.6 global randf and randf_range draws
# without seeding or consuming the shared RNG on a worker. RNG.randf() uses
# a different PCG draw count. Math::randf rounds to float32; RandomPCG::randd
# uses a leading-zero exponent followed by two words of significand.
func _unit() -> float:
	if pour_rng:
		return pour_rng.randf()
	if not _drops_rng:
		return randf()
	return Vector2(float(_drops_rng.randi()) / 4294967296.0, 0).x


func _range(low: float, high: float) -> float:
	if pour_rng:
		return pour_rng.randf_range(low, high)
	if not _drops_rng:
		return randf_range(low, high)
	var exponent := _drops_rng.randi()
	if exponent == 0:
		return low
	var scale := 1.0
	while exponent < 0x80000000:
		exponent <<= 1
		scale *= 0.5
	var hi := _drops_rng.randi() | 0x80000000
	var lo := _drops_rng.randi() | 1
	var fraction := (hi + lo / 4294967296.0) / 4294967296.0
	return fraction * scale * (high - low) + low


func total() -> int:
	var t := 0
	for v in grid.water:
		t += v
	for v in drop_vol:
		t += v
	return t


## Momentum flux at a point; rock masks stale history after terrain lands.
func sample_flow(pos: Vector2) -> Vector2:
	var c := grid.world_to_cell(pos)
	var flow := motion.sample(c)
	return Vector2.ZERO if flow != Vector2.ZERO and grid.is_solid(c.x, c.y) else flow


## Cross-section average: a one-cell jet touches only part of a tall body.
func sample_contact(pos: Vector2, half: Vector2) -> Vector2:
	if motion.cells.is_empty():
		return Vector2.ZERO
	var sum := Vector2.ZERO
	for oy in [-0.75, 0.0, 0.75]:
		for ox in [-0.65, 0.65]:
			sum += sample_flow(pos + Vector2(half.x * ox, half.y * oy))
	return sum / 6.0


## Geometric immersion: a partial cell occupies its lower portion only.
func immersion(pos: Vector2, half: Vector2) -> float:
	var wet := 0.0
	for oy in [-0.75, 0.0, 0.75]:
		for ox in [-0.65, 0.65]:
			var p := pos + Vector2(half.x * ox, half.y * oy)
			var c := grid.world_to_cell(p)
			var level := float(grid.get_water(c.x, c.y)) / Balance.WATER_MAX
			if not grid.is_solid(c.x, c.y) and level > 0.0 and p.y >= (c.y + 1.0 - level) * Balance.CELL:
				wet += 1.0
	return wet / 6.0


func _transfer_flow(a: Vector2i, b: Vector2i, amount: int) -> void:
	if _drops_rng:
		return
	var velocity := Vector2(b - a) * (Balance.CELL / Balance.WATER_TICK)
	var f := float(amount) / Balance.WATER_MAX * 0.5
	motion.record(a, velocity, f)
	motion.record(b, velocity, f)


func drop_count() -> int:
	return drop_pos.size()


func wake(x: int, y: int) -> void:
	var center := Vector2i(x, y)
	for d: Vector2i in NEIGHBOURS:
		var c := center + d
		if grid.in_bounds(c.x, c.y):
			active[c] = true


func wake_all() -> void:
	var levels := grid.water
	var width := grid.w
	for i in levels.size():
		if levels[i] > 0:
			active[Vector2i(i % width, i / width)] = true


## Open to water: not rock, and not lava. Lava is far denser, so water rests
## on its surface (where LavaSim reacts the two) instead of sinking through it.
func _open(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= grid.w or y >= grid.h:
		return false
	var i := y * grid.w + x
	if _drops_rng:
		return _passable[i] != 0
	return not Cell.is_solid(grid.mat[i]) and grid.lava[i] == 0 and grid.sand[i] < Balance.SAND_MAX / 2


func _on_cell_changed(x: int, y: int, _old: int, new_m: int) -> void:
	pressure.surfaces.clear()
	if Cell.is_solid(new_m):
		var v := grid.get_water(x, y)
		if v > 0:
			# displace: up first, then sideways, otherwise squeezed out
			for d in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)]:
				var n := Vector2i(x + d.x, y + d.y)
				if _open(n.x, n.y):
					var room := Balance.WATER_MAX - grid.get_water(n.x, n.y)
					var mv := mini(room, v)
					grid.set_water(n.x, n.y, grid.get_water(n.x, n.y) + mv)
					v -= mv
					if v <= 0:
						break
			lost += maxi(v, 0)
			grid.set_water(x, y, 0)
	wake(x, y)
	wake(x, y - 1)


func update(delta: float) -> void:
	_acc += delta
	var n := 0
	while _acc >= Balance.WATER_TICK and n < 3:
		_acc -= Balance.WATER_TICK
		step()
		n += 1
	update_drops(delta)


func _emit(x: int, y: int, amount: int) -> void:
	# spill sideways momentum: water leaves away from the fuller side
	var lw := grid.get_water(x - 1, y) if _open(x - 1, y) else -1
	var rw := grid.get_water(x + 1, y) if _open(x + 1, y) else -1
	var vx := 0.0
	if lw > rw + 2:
		vx = 38.0
	elif rw > lw + 2:
		vx = -38.0
	var cx := x * 16.0 + 8.0
	var left := mini(amount, (Balance.WATER_MAX_DROPS - drop_count()) * Balance.WATER_DROP_UNITS)
	while left > 0:
		var v := mini(Balance.WATER_DROP_UNITS, left)
		left -= v
		# spread releases over the tick so the stream is continuous, not pulsed
		var lag := _unit()
		var vy0 := 30.0 + 60.0 * (1.0 - lag)
		drop_pos.append(Vector2(cx + _range(-3.0, 3.0) + vx * Balance.WATER_TICK * (1.0 - lag), (y + 1) * 16.0 + 0.5 + vy0 * Balance.WATER_TICK * (1.0 - lag)))
		drop_vel.append(Vector2(vx + _range(-4.0, 4.0), vy0))
		drop_vol.append(v)
		drop_src.append(y * grid.w + x)


func _emit_jet(c: Vector2i, side: int, amount: int, speed: float) -> void:
	var p := Vector2((c.x + (1 if side > 0 else 0)) * Balance.CELL + side * 0.5, (c.y + 0.5) * Balance.CELL)
	var left := amount
	while left > 0:
		var units := mini(Balance.WATER_DROP_UNITS, left)
		left -= units
		drop_pos.append(p + Vector2(0, _range(-2.0, 2.0)))
		drop_vel.append(Vector2(side * speed, _range(-6.0, 6.0)))
		drop_vol.append(units)
		drop_src.append(grid.idx(c.x, c.y))
	if not _drops_rng:
		motion.record(c, Vector2(side * speed, 0), float(amount) / Balance.WATER_MAX * 0.5)
		motion.record(c + Vector2i(side, 0), Vector2(side * speed, 0), float(amount) / Balance.WATER_MAX)
	pressure.jets += 1
	pressure.discharge += amount
	if speed > pressure.peak_speed:
		pressure.peak_speed = speed
		pressure.peak_at = p
		pressure.peak_side = side


func update_drops(delta: float) -> void:
	splashes.clear()
	var i := drop_count() - 1
	while i >= 0:
		var p := drop_pos[i]
		var v := drop_vel[i]
		var origin := grid.world_to_cell(p)
		if not _open(origin.x, origin.y):
			# Falling terrain may overwrite a droplet between frames, and a sand
			# pile can rise around one (a cell at least half full of sand holds
			# no water). Displace only into an immediate open neighbour, never
			# through solid rock; from there it falls and settles as usual.
			var displaced := false
			for d in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
				var n: Vector2i = origin + d
				if _open(n.x, n.y):
					origin = n
					p = grid.cell_center(n)
					v = Vector2.ZERO
					displaced = true
					break
			if not displaced:
				lost += drop_vol[i]  # same explicit squeeze policy as grid water
				_remove_drop(i)
				i -= 1
				continue
		v.y = minf(v.y + Balance.WATER_DROP_GRAVITY * delta, Balance.WATER_DROP_MAX_FALL)
		var distance := v.length() * delta
		var samples := maxi(1, ceili(distance / Balance.WATER_DROP_SWEEP))
		var dt := delta / samples
		var land := Vector2i(-1, -1)
		for k in samples:
			var np := p + v * dt
			var c := grid.world_to_cell(np)
			# No terrain writes occur within one droplet's sweep. The
			# preceding sample already established that this cell is open.
			if c != origin:
				if not _open(c.x, c.y):
					land = origin
					break
				origin = c
			p = np
			if not _drops_rng:
				motion.record(c, v, float(drop_vol[i]) / Balance.WATER_MAX * dt / Balance.WATER_TICK)
			if grid.water[c.y * grid.w + c.x] >= Balance.WATER_MAX / 3 or (
					p.y > c.y * 16.0 + 12.0 and not _open(c.x, c.y + 1)):
				land = c
				break
		if land.x >= 0:
			var remaining := _deposit(land, drop_vol[i])
			if remaining == 0:
				if _unit() < 0.35:
					splashes.append(p)
				_remove_drop(i)
			else:
				# An obstructed full column retains overflow in its droplets until
				# a connected cell has room. No water vanishes at a landing.
				drop_vol[i] = remaining
				drop_pos[i] = p
				drop_vel[i] = Vector2.ZERO
		else:
			drop_pos[i] = p
			drop_vel[i] = v
		i -= 1


func _remove_drop(i: int) -> void:
	# Keep emission order: the existing renderer connects successive droplets.
	drop_pos.remove_at(i)
	drop_vel.remove_at(i)
	drop_vol.remove_at(i)
	drop_src.remove_at(i)


func _deposit(c: Vector2i, vol: int) -> int:
	deposits += 1
	# Only overflow needs a search. Retain the same breadth-first order
	# and budget (including the landing cell) in the fallback.
	if not _open(c.x, c.y):
		return vol
	var here := grid.water[c.y * grid.w + c.x]
	if here + vol <= Balance.WATER_MAX:
		grid.set_water(c.x, c.y, here + vol)
		wake(c.x, c.y)
		return 0
	var queue: Array[Vector2i] = [c]
	var seen: Dictionary = {c: true}
	var i := 0
	while vol > 0 and i < queue.size():
		var cell := queue[i]
		i += 1
		if not _open(cell.x, cell.y):
			continue
		var room := Balance.WATER_MAX - grid.get_water(cell.x, cell.y)
		var mv := mini(room, vol)
		if mv > 0:
			grid.set_water(cell.x, cell.y, grid.get_water(cell.x, cell.y) + mv)
			vol -= mv
			wake(cell.x, cell.y)
		if vol > 0:
			# Only contiguous open neighbours, never past a rock ceiling/wall.
			for d in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT]:
				var n: Vector2i = cell + d
				if not seen.has(n) and queue.size() < Balance.WATER_DEPOSIT_BUDGET and _open(n.x, n.y):
					seen[n] = true
					queue.append(n)
	return vol


func step() -> void:
	motion.advance(Balance.WATER_TICK)
	pressure.begin_step()
	if active.is_empty():
		last_moves = 0
		return
	steps += 1
	# Native integer sort avoids a script callback for every comparison.
	# y == grid.h is possible for a wake just below the bottom row. Keep
	# it in order so even empty cells consume the same sweep budget.
	var flip := steps % 2 == 0
	var width := grid.w
	var bottom := grid.h
	_sweep.resize(active.size())
	var n := 0
	for cell: Vector2i in active:
		_sweep[n] = (bottom - cell.y) * width + (cell.x if flip else width - 1 - cell.x)
		n += 1
	_sweep.sort()
	active.clear()
	var moves := 0
	var budget := Balance.WATER_BUDGET
	for key in _sweep:
		var x := key % width
		if not flip:
			x = width - 1 - x
		var y := bottom - key / width
		var c := Vector2i(x, y)
		budget -= 1
		if budget <= 0:
			active[c] = true
			continue
		if y >= bottom:
			continue
		var lv := int(grid.water[y * width + x])
		if lv <= 0 or not _open(x, y):
			continue
		var changed := false
		# Head-driven free outflow. Remove the exact emitted volume first.
		for side: int in (LEFT_FIRST if flip else RIGHT_FIRST):
			if lv < Balance.WATER_PRESSURE_MIN_FILL:
				break
			var speed := pressure.outlet_speed(c, side)
			if speed <= 0.0:
				continue
			var slots := Balance.WATER_MAX_DROPS - drop_count()
			var out := mini(mini(lv, Balance.WATER_JET_DISCHARGE), slots * Balance.WATER_DROP_UNITS)
			if out <= 0:
				continue
			lv -= out
			grid.set_water(x, y, lv)
			_emit_jet(c, side, out, speed)
			changed = true
			moves += out
		# 1) fall: into open air as droplets, into water cell-to-cell
		var open_below := _open(x, y + 1)
		var below := int(grid.water[(y + 1) * width + x]) if open_below else 0
		if open_below and below == 0 and drop_pos.size() < Balance.WATER_MAX_DROPS:
			var out := mini(mini(lv, Balance.WATER_EMIT_PER_TICK), (Balance.WATER_MAX_DROPS - drop_count()) * Balance.WATER_DROP_UNITS)
			_emit(x, y, out)
			_transfer_flow(c, c + Vector2i.DOWN, out)
			lv -= out
			grid.set_water(x, y, lv)
			changed = true
			moves += out
		elif open_below:
			if below < Balance.WATER_MAX:
				var mv := mini(lv, Balance.WATER_MAX - below)
				below += mv
				grid.set_water(x, y + 1, below)
				_transfer_flow(c, c + Vector2i.DOWN, mv)
				lv -= mv
				grid.set_water(x, y, lv)
				changed = true
				moves += mv
		# 2) spread sideways toward lower neighbours (only once resting)
		if lv > 0 and (not open_below or below >= Balance.WATER_MAX):
			# sheet flow: water lying on a floor runs toward the nearest edge it
			# can pour over, instead of only levelling out neighbour by neighbour
			var run_dir := _drop_dir(x, y) if not open_below else 0
			var left_first := run_dir < 0 or (run_dir == 0 and flip)
			for side: int in (LEFT_FIRST if left_first else RIGHT_FIRST):
				if lv <= 0:
					break
				var nx := x + side
				if not _open(nx, y):
					continue
				var ln := int(grid.water[y * width + nx])
				var diff := lv - ln
				var spills := _open(nx, y + 1)
				var below_n := int(grid.water[(y + 1) * width + nx]) if spills else 0
				# a lone unit only spills into genuinely empty space below; this stops
				# single-unit films from flip-flopping at the rim of a near-full pool
				var drop_off := spills and (below_n == 0 if lv == 1 else below_n < Balance.WATER_MAX)
				var mv2 := 0
				if side == run_dir and not spills and lv >= 2 and ln <= lv and ln < Balance.WATER_MAX:
					# sheet flow runs only along a floor (receiver also on solid), so
					# it keeps flowing the same way instead of being levelled back
					mv2 = mini(maxi(1, (lv + 1) / 2), Balance.WATER_MAX - ln)
				elif drop_off and ln < Balance.WATER_MAX:
					# the neighbour pours away below: water runs over the lip
					# quickly instead of dribbling out one unit per tick
					mv2 = mini(maxi(1, (lv + 1) / 2), Balance.WATER_MAX - ln)
				elif diff >= 2:
					mv2 = maxi(1, diff / 2)
				if mv2 > 0:
					grid.set_water(nx, y, ln + mv2)
					_transfer_flow(c, Vector2i(nx, y), mv2)
					lv -= mv2
					grid.set_water(x, y, lv)
					changed = true
					moves += mv2
					active[Vector2i(nx, y)] = true
					active[Vector2i(nx, y + 1)] = true
		if changed:
			wake(x, y)
			active[Vector2i(x, y + 1)] = true
	last_moves = moves


const RUN_SCAN := 12


## Direction (-1/+1) of the nearest edge along this floor where water can pour
## down, within RUN_SCAN cells; 0 if none.
func _drop_dir(x: int, y: int) -> int:
	var best := RUN_SCAN + 1
	var dir := 0
	for s: int in LEFT_FIRST:
		for k in range(1, best):
			var cx: int = x + s * k
			if not _open(cx, y):
				break
			if _open(cx, y + 1) and grid.get_water(cx, y + 1) < Balance.WATER_MAX:
				best = k
				dir = s
				break
	return dir


## Runs the simulation until nothing moves (used by the generator to settle lakes).
func settle(max_steps: int = 400) -> int:
	wake_all()
	for i in max_steps:
		step()
		for k in 4:
			update_drops(Balance.WATER_TICK / 4.0)
		if (active.is_empty() or last_moves == 0) and drop_pos.is_empty():
			return i
	return max_steps
