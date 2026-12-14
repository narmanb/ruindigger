class_name StructuralStress
extends RefCounted
## Local roof beams. No simulation at rest and no copy of mutable terrain.
## Only a cut, a damaged section or a released anchor starts a new search.
signal marks_changed

const NONE := Vector2i(-1, -1)
const SAFE := Cell.F_PROTECTED | Cell.F_NO_RUBBLE | Cell.F_WATER_SAFE
enum Section { GAP, PIER, BEAM }

var mine: Node
var grid: TerrainGrid
var level := 0
var warnings := {}  # cell -> {remaining, duration, stage, depth, material}
var _jobs: Array[Vector2i] = []
var _depth := {}
var _sites: Array[Rect2i] = []
var _corridor := {}
var _cue_time := 0.0
var _generation := 0
var _allowed := true
var checks := 0
var dropped := 0
var cancelled := 0
var overflow := 0
var peak_queue := 0
var peak_warnings := 0
var peak_checks := 0
var peak_drops := 0
var highest_generation := 0
var warned := 0
var _loads := PackedInt32Array()


## Keep just the local strength multiplier from the V4 worker. A full grade
## map costs one byte per cell. Never put live cell HP or material in it.
static func grades(geo: Geology) -> PackedByteArray:
	var result := PackedByteArray()
	result.resize(geo.hardness.size())
	for i in result.size():
		result[i] = clampi(Balance.STRESS_NEUTRAL + roundi(geo.hardness[i] * Balance.STRESS_HARDNESS - geo.fracture[i] * Balance.STRESS_FRACTURE), 1, 255)
	return result


func _init(owner: Node) -> void:
	mine = owner
	grid = mine.grid
	_loads.resize(2 * Balance.STRESS_RADIUS + 1)
	_allowed = mine.stage != "mission" and (mine.stage != "mine" or mine.data.get("version", MineGenerator.VERSION) >= MineGenerator.COMPACT)
	# Keep the arrival, thermal plant, vault interiors and return passages
	# outside the stress simulation. Their own hazards still run as before.
	if mine.stage == "deep":
		for c: Vector2i in mine.data.get("route", []):
			for y in range(c.y - 1, c.y + 2):
				for x in range(c.x - 1, c.x + 2):
					_corridor[Vector2i(x, y)] = true
		for key in ["arrival", "gate_hall"]:
			if mine.data.has(key):
				_sites.append((mine.data[key] as Rect2i).grow(1))
	for landmark: Dictionary in mine.data.get("landmarks", []):
		if landmark.has("rect") and (mine.stage == "deep" or landmark.kind == "ancient_descent"):
			_sites.append((landmark.rect as Rect2i).grow(1))
	configure()


func configure() -> void:
	level = int(Settings.get_value("structural_physics")) if _allowed else 0
	if not level:
		_jobs.clear()
		_depth.clear()
		cancelled += warnings.size()
		warnings.clear()
		marks_changed.emit()
	elif warnings.size() > Balance.STRESS_WARNINGS[level]:
		# On a downshift retain the oldest warnings, already closest to release.
		for c in warnings.keys().slice(Balance.STRESS_WARNINGS[level]):
			cancel(c)


func cancel(c: Vector2i) -> void:
	if warnings.erase(c):
		cancelled += 1
		marks_changed.emit()


func backlog() -> int:
	return _jobs.size()


func _enqueue(c: Vector2i, depth: int) -> void:
	if _depth.has(c):
		_depth[c] = mini(_depth[c], depth)
		return
	if not Balance.STRESS_STRENGTH.has(grid.get_mat(c.x, c.y)):
		return
	if _jobs.size() >= Balance.STRESS_QUEUE:
		# In overload leave the rock in place. Never force an unverified fall.
		overflow += 1
		return
	_depth[c] = depth
	_jobs.append(c)
	peak_queue = maxi(peak_queue, _jobs.size())


func disturb(c: Vector2i) -> void:
	if level == 0 or _generation > Balance.STRESS_MAX_DEPTH:
		return
	_enqueue(c + Vector2i.UP, _generation)
	_enqueue(c + Vector2i.LEFT, _generation)
	_enqueue(c + Vector2i.RIGHT, _generation)
	_enqueue(c, _generation)
	# A cut from above can also unkey the underside of a two-layer roof.
	if grid.is_solid(c.x, c.y + 1):
		var below := c + Vector2i.DOWN
		if grid.is_solid(c.x, c.y + 2):
			below.y += 1
		if not grid.is_solid(c.x, below.y + 1):
			_enqueue(below, _generation)


func preserved(c: Vector2i) -> bool:
	if grid.has_flag(c.x, c.y, SAFE) or _corridor.has(c):
		return true
	if mine.stage == "mine" and c.y < Balance.STRESS_START_ROW:
		return true
	if mine.lava and (mine.lava.crust.has(c) or mine.lava.keep_out.has(c)):
		return true
	for site in _sites:
		if site.has_point(c):
			return true
	return false


## Trace contiguous cells along the underside of a bridge or tunnel.
## Rock seated on a pier, bolted, or keyed into two intact rows above
## transmits load into the wall. A gap transmits no reaction.
func _section(c: Vector2i) -> Section:
	var m := grid.get_mat(c.x, c.y)
	if not Cell.is_solid(m):
		return Section.GAP
	if not Balance.STRESS_STRENGTH.has(m) or preserved(c) or mine.is_anchored(c):
		return Section.PIER
	if grid.is_solid(c.x, c.y + 1):
		return Section.PIER
	if grid.is_solid(c.x, c.y - 1) and (grid.is_solid(c.x, c.y - 2) or grid.has_flag(c.x, c.y - 1, SAFE) or mine.is_anchored(c + Vector2i.UP)):
		return Section.PIER
	return Section.BEAM


func _weight(x: int, y: int) -> int:
	var w: int = Balance.STRESS_WEIGHT[grid.get_mat(x, y)]
	if grid.is_solid(x, y - 1):
		return w + Balance.STRESS_COVER
	var water := float(grid.get_water(x, y - 1)) / Balance.WATER_MAX
	var sand := float(grid.get_sand(x, y - 1)) / Balance.SAND_MAX
	return w + roundi(Balance.STRESS_FLUID * maxf(water, sand))


func capacity(c: Vector2i) -> float:
	var i := grid.idx(c.x, c.y)
	var grade := Balance.STRESS_NEUTRAL if grid.support_grade.is_empty() else int(grid.support_grade[i])
	var strength: float = Balance.STRESS_STRENGTH[grid.mat[i]]
	return strength * grade / Balance.STRESS_NEUTRAL * grid.hp_frac(c.x, c.y)


## Sum point-load bending moments in one pass using running left/right
## totals. With one support the reaction is a cantilever. At the radius
## limit assume bedding so a distant unknown wall can never cause a fall.
## Recheck only the warned cell. Any replacement must get its own warning.
func weakest(at: Vector2i, exact := false) -> Vector2i:
	if _section(at) != Section.BEAM:
		return NONE
	var lo := at.x
	var hi := at.x
	var left := true
	var right := true
	for k in Balance.STRESS_RADIUS:
		var edge := _section(Vector2i(lo - 1, at.y))
		if edge != Section.BEAM:
			left = edge == Section.PIER
			break
		lo -= 1
	for k in Balance.STRESS_RADIUS:
		var edge := _section(Vector2i(hi + 1, at.y))
		if edge != Section.BEAM:
			right = edge == Section.PIER
			break
		hi += 1
	var length := hi - lo + 2
	var weight := 0
	var moment := 0
	for x in range(lo, hi + 1):
		var load_at := _weight(x, at.y)
		_loads[x - lo] = load_at
		weight += load_at
		moment += (x - lo + 1) * load_at
	var best := NONE
	var worst := 1.0
	var passed := 0
	var lever := 0
	for x in range(lo, hi + 1):
		var i := x - lo + 1
		passed += _loads[x - lo]
		lever += i * _loads[x - lo]
		if exact and x != at.x:
			continue
		var c := Vector2i(x, at.y)
		var demand := INF  # a detached strip has no support
		if left and right:
			# Left loads exert w*j*(L-i)/L. Right loads exert w*i*(L-j)/L.
			demand = float(lever * (length - i) + i * ((weight - passed) * length - (moment - lever))) / length
		elif left:
			demand = float(moment - lever - (weight - passed) * (i - 1) + _loads[x - lo])
		elif right:
			demand = float(passed * (i + 1) - lever)
		var ratio := demand / maxf(0.01, capacity(c))
		if ratio > worst or (ratio == worst and best != NONE and absi(x - at.x) < absi(best.x - at.x)):
			worst = ratio
			best = c
	return best


func _warn(c: Vector2i, depth: int) -> void:
	if c == NONE or warnings.has(c) or mine.collapse.owns(c):
		return
	var duration := Balance.STRESS_TELEGRAPH + warnings.size() * Balance.STRESS_STAGGER
	warnings[c] = {"remaining": duration, "duration": duration, "stage": 0, "depth": depth, "material": grid.get_mat(c.x, c.y)}
	warned += 1
	marks_changed.emit()
	peak_warnings = maxi(peak_warnings, warnings.size())
	_cue(c)


func _cue(c: Vector2i) -> void:
	var pos := grid.cell_center(c)
	if not mine.player or mine.player.global_position.distance_to(pos) > Balance.CELL * Balance.STRESS_CUE_RADIUS:
		return
	mine.fx.dust(pos + Vector2(0, 14), Cell.debris_color(Cell.LOOSE, grid.get_stratum(c.x, c.y)), 3, Fx.ESSENTIAL)
	if _cue_time <= 0.0:
		_cue_time = Balance.STRESS_CUE_COOLDOWN
		Audio.play_at("rumble", pos, -3.0)
		mine.toast("CRACKS! Move or use BOLT")
		mine.discover("collapse")


func tick(delta: float) -> void:
	if not level:
		return
	_cue_time = maxf(0.0, _cue_time - delta)
	if warnings.is_empty() and _jobs.is_empty():
		return
	var work := 0
	var falls := 0
	for c: Vector2i in warnings.keys():
		var w: Dictionary = warnings[c]
		if grid.get_mat(c.x, c.y) != w.material or mine.collapse.owns(c) or mine.is_anchored(c):
			cancel(c)
			continue
		w.remaining -= delta
		var next := mini(3, int(3.0 * (1.0 - w.remaining / w.duration)))
		if next <= w.stage or work >= Balance.STRESS_JOBS[level]:
			continue
		if next == 3 and (falls >= Balance.STRESS_DROPS[level] or mine.collapse.falling.size() >= Balance.COLLAPSE_MAX_FALLING):
			continue
		work += 1
		if weakest(c, true) == NONE:
			cancel(c)
			continue
		if next < 3:
			w.stage = next
			marks_changed.emit()
			_cue(c)
			continue
		warnings.erase(c)
		marks_changed.emit()
		_generation = w.depth + 1
		var result: Dictionary = mine.damage_cell(c, 999.0, 0, false, "stress")
		_generation = 0
		if result.broken:
			mine.collapse.release_rubble(c, true)
			dropped += 1
			highest_generation = maxi(highest_generation, w.depth)
			falls += 1
	while work < Balance.STRESS_JOBS[level] and not _jobs.is_empty() and warnings.size() < Balance.STRESS_WARNINGS[level]:
		var c: Vector2i = _jobs.pop_front()
		var depth: int = _depth[c]
		_depth.erase(c)
		work += 1
		_warn(weakest(c), depth)
	checks += work
	peak_checks = maxi(peak_checks, work)
	peak_drops = maxi(peak_drops, falls)
