class_name FuseGenerator
extends RefCounted
## Mission map "The Long Fuse": an old blasting works. A low corridor runs east
## to the mission lift, shut by five alloy seals that only an explosion opens.
## Right above it, behind a basalt floor, runs the fuse gallery: a line of
## dormant mines the old crews laid, one over each seal and links between.
## Two links are missing and one is a pocket of gas in the gallery roof. You
## bring two charges and two mines and nothing else: too few to blast five
## seals one by one. Lay your mines in the gaps, then set the line off from
## its west end and watch it run. Built from a fixed seed with no simulation,
## so it is the same map every time. Same data contract as the other mission
## generators.
##
## Shape (W x H cells):
##   top-left  arrival room; a ladder shaft down to the landing
##   galleries Dustworks caves with ore and a few crawlers above the works
##   landing   where the fuse gallery (upper) and the corridor (lower) start
##   works     protected basalt around the fuse gallery and the corridor
##   chamber   the lift chamber past the last seal
##
## PASS ORDER: 1 base rock and rim  2 gallery caves  3 works block, gallery,
## corridor and seals  4 fuse line  5 lift chamber  6 arrival and landing
## 7 ore  8 basalt stabilisation  9 crawlers, lamps and signs  10 hit points
## 11 check the way to the first seal, that the lift is shut away, and that
## the fuse line carries a blast from end to end once the gaps are filled.

const W := 66
const H := 52
const GAL_Y0 := 10
const BLOCK_Y0 := 30          # protected works block rows BLOCK_Y0 .. BLOCK_Y1
const BLOCK_Y1 := 43
const FUSE_Y := 33            # fuse gallery rows FUSE_Y .. FUSE_Y + 1; roof FUSE_Y - 1
const FUSE_FLOOR := 35        # gallery floor = corridor roof
const COR_Y := 36             # corridor rows COR_Y .. COR_Y + 1
const COR_FLOOR := 38
const X0 := 16                # gallery and corridor start
const FUSE_X1 := 55           # last gallery column
const SEALS := [22, 30, 38, 46, 54]
## The fuse line: dormant mines on the gallery floor. 25 and 43 are the
## missing links, 48-49 is the gas pocket in the roof.
const LINE := [19, 22, 27, 30, 33, 35, 38, 41, 46, 52, 54]
const GAPS := [25, 43]
const GAS := [48, 49]
const CH_X0 := 57             # lift chamber columns CH_X0 .. CH_X0 + 4
const CH_FLOOR := 40

var g: TerrainGrid
var data: Dictionary
var rng := RandomNumberGenerator.new()
var keep: Dictionary = {}


func generate(mission: Dictionary) -> Dictionary:
	var seed_value := int(mission.get("seed", 1))
	rng.seed = seed_value
	g = TerrainGrid.new(W, H)
	data = {"seed": seed_value, "stage": "mission", "mission": String(mission.get("id", "")), "entities": [], "grid": g,
		"route": [], "version": 1, "landmarks": [], "water_features": [], "water_props": [], "finds": [], "run_relics": []}
	data["zones"] = [{"id": 0, "name": String(mission.get("name", "MISSION")), "rect": Rect2i(2, 2, W - 4, H - 5), "color": Balance.ZONE_COLORS[0]}]
	_base(seed_value)
	_caves(seed_value)
	_works()
	_fuse_line()
	_chamber()
	_arrival()
	_ore()
	_stabilize()
	_inhabitants(int(mission.get("crawlers", 2)))
	for i in g.mat.size():
		g.hp[i] = Cell.max_hp(g.mat[i])
	_measure()
	return data


func _rim(x: int, y: int) -> bool:
	return x < 2 or x >= W - 2 or y < 2 or y >= H - 3


func _bedrock(x: int, y: int) -> void:
	g.put(x, y, Cell.BEDROCK)
	g.set_flag(x, y, Cell.F_PROTECTED)
	keep[Vector2i(x, y)] = true


func _wall(x: int, y: int, m: int = Cell.HARD) -> void:
	g.put(x, y, m)
	g.set_flag(x, y, Cell.F_PROTECTED)
	keep[Vector2i(x, y)] = true


func _air(x: int, y: int, flags: int = 0) -> void:
	g.set_flag(x, y, Cell.F_PROTECTED, false)
	g.put(x, y, Cell.AIR)
	if flags != 0:
		g.set_flag(x, y, flags)
	keep[Vector2i(x, y)] = true


func _free(x: int, y: int) -> bool:
	return g.in_bounds(x, y) and not _rim(x, y) and not keep.has(Vector2i(x, y)) and g.get_mat(x, y) != Cell.BEDROCK


# --- 1 base ------------------------------------------------------------------
func _base(seed_value: int) -> void:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = 0.08
	n.fractal_octaves = 3
	for y in H:
		for x in W:
			g.stratum[g.idx(x, y)] = 0
			if _rim(x, y):
				_bedrock(x, y)
			else:
				g.put(x, y, Cell.HARD if n.get_noise_2d(x, y) > 0.32 else Cell.SOFT)


# --- 2 gallery caves ---------------------------------------------------------
func _caves(seed_value: int) -> void:
	var n := FastNoiseLite.new()
	n.seed = seed_value + 41
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_octaves = 2
	n.frequency = 0.06
	for y in range(GAL_Y0, BLOCK_Y0 - 1):
		for x in range(20, W - 4):
			if n.get_noise_2d(x * 0.6, y * 1.5) > 0.3:
				g.put(x, y, Cell.AIR)


# --- 3 works block, gallery, corridor and seals ------------------------------
func _works() -> void:
	for y in range(BLOCK_Y0, BLOCK_Y1 + 1):
		for x in range(3, W - 3):
			_wall(x, y)
	for x in range(X0, FUSE_X1 + 1):
		for y in [FUSE_Y, FUSE_Y + 1]:
			_air(x, y, Cell.F_NO_RUBBLE)
	for x in range(X0, CH_X0):
		for y in [COR_Y, COR_Y + 1]:
			_air(x, y, Cell.F_NO_RUBBLE)
	var seals: Array[Vector2i] = []
	for x: int in SEALS:
		for y in [COR_Y, COR_Y + 1]:
			_wall(x, y, Cell.ALLOY)
			seals.append(Vector2i(x, y))
	data["seal_cells"] = seals
	data["goal_cells"] = seals.duplicate()
	data["landmarks"].append({"kind": "fuse_gallery", "rect": Rect2i(X0, FUSE_Y, FUSE_X1 - X0 + 1, 2)})
	data["landmarks"].append({"kind": "seal_corridor", "rect": Rect2i(X0, COR_Y, CH_X0 - X0, 2)})


# --- 4 fuse line -------------------------------------------------------------
func _fuse_line() -> void:
	for x: int in LINE:
		data["entities"].append({"type": "laid_mine", "cell": Vector2i(x, FUSE_Y + 1)})
	for x: int in GAS:
		g.set_flag(x, FUSE_Y - 1, Cell.F_PROTECTED, false)
		g.put(x, FUSE_Y - 1, Cell.GAS)
	for x: int in GAPS:
		data["entities"].append({"type": "sign", "cell": Vector2i(x, FUSE_Y + 1), "text": "GAP"})
	data["fuse_line"] = LINE.duplicate()
	data["fuse_gaps"] = GAPS.duplicate()


# --- 5 lift chamber ----------------------------------------------------------
func _chamber() -> void:
	for x in range(CH_X0, CH_X0 + 5):
		for y in range(COR_Y - 2, CH_FLOOR):
			_air(x, y, Cell.F_NO_RUBBLE)
	var lift := Vector2i(CH_X0 + 3, CH_FLOOR - 1)
	data["entities"].append({"type": "lift", "id": "mission", "cell": lift, "locked": true})
	data["entities"].append({"type": "lamp", "cell": Vector2i(CH_X0 + 1, COR_Y - 2), "color": "6ff3d0"})
	data["mission_lift"] = lift
	data["landmarks"].append({"kind": "lift_chamber", "rect": Rect2i(CH_X0, COR_Y - 2, 5, CH_FLOOR - COR_Y + 2)})


# --- 6 arrival and landing ---------------------------------------------------
func _arrival() -> void:
	var room := Rect2i(4, 4, 11, 4)
	for y in range(room.position.y - 1, room.end.y + 1):
		for x in range(room.position.x - 1, room.end.x + 1):
			var inside := room.has_point(Vector2i(x, y))
			g.put(x, y, Cell.AIR if inside else Cell.HARD)
			g.set_flag(x, y, Cell.F_NO_RUBBLE if inside else Cell.F_PROTECTED)
			keep[Vector2i(x, y)] = true
	var fy := room.end.y - 1
	# the landing: both the gallery and the corridor start here
	for x in range(5, X0):
		for y in range(FUSE_Y - 1, COR_FLOOR):
			_air(x, y, Cell.F_NO_RUBBLE)
	for y in range(FUSE_Y, COR_FLOOR):
		g.put(X0 - 1, y, Cell.LADDER)
	# a ladder shaft from the room down to the landing
	var sx := 9
	for y in range(room.end.y, FUSE_Y - 1):
		for x in [sx, sx + 1]:
			_air(x, y, Cell.F_NO_RUBBLE)
		g.put(sx, y, Cell.LADDER)
	data["spawn"] = Vector2i(room.position.x + 4, fy)
	data["lift"] = Vector2i(room.position.x + 1, fy)
	data["landing"] = Vector2i(8, COR_FLOOR - 1)
	data["entities"].append({"type": "lift", "id": "surface", "cell": data["lift"]})
	data["entities"].append({"type": "lamp", "cell": Vector2i(room.position.x + 6, room.position.y), "color": "ffb347"})
	data["entities"].append({"type": "sign", "cell": Vector2i(room.position.x + 8, fy), "text": "FUSE WORKS"})
	data["entities"].append({"type": "lamp", "cell": Vector2i(7, FUSE_Y - 1), "color": "ffb347"})
	data["entities"].append({"type": "sign", "cell": Vector2i(12, COR_FLOOR - 1), "text": "SEALS"})
	data["landmarks"].append({"kind": "arrival_room", "rect": room})
	data["landmarks"].append({"kind": "landing", "rect": Rect2i(5, FUSE_Y - 1, X0 - 5, COR_FLOOR - FUSE_Y + 1)})


# --- 7 ore -------------------------------------------------------------------
func _ore() -> void:
	var made := 0
	var tries := 0
	while made < 18 and tries < 4000:
		tries += 1
		var x := rng.randi_range(4, W - 5)
		var y := rng.randi_range(GAL_Y0, H - 5)
		if not _free(x, y) or not (g.get_mat(x, y) in [Cell.SOFT, Cell.HARD]) or g.get_ore(x, y) != 0:
			continue
		var open := false
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not g.is_solid(x + d.x, y + d.y):
				open = true
		if not open:
			continue
		g.put(x, y, g.get_mat(x, y), Cell.ORE_COPPER if rng.randf() < 0.7 else Cell.ORE_COBALT)
		made += 1
	data["ore_cells"] = made


# --- 8 basalt ----------------------------------------------------------------
func _stabilize() -> void:
	for y in range(2, H - 4):
		for x in range(2, W - 2):
			if g.get_mat(x, y) == Cell.HARD and not g.is_solid(x, y + 1) and not g.has_flag(x, y, Cell.F_PROTECTED):
				for c in Boulders.unsupported_mass(g, Vector2i(x, y)):
					if not g.has_flag(c.x, c.y, Cell.F_PROTECTED):
						g.put(c.x, c.y, Cell.SOFT, g.get_ore(c.x, c.y))


# --- 9 inhabitants -----------------------------------------------------------
func _inhabitants(count: int) -> void:
	var made := 0
	var tries := 0
	var spawn: Vector2i = data["spawn"]
	while made < count and tries < 2000:
		tries += 1
		var c := Vector2i(rng.randi_range(22, W - 7), rng.randi_range(GAL_Y0, BLOCK_Y0 - 3))
		if absi(c.x - spawn.x) + absi(c.y - spawn.y) < 20 or keep.has(c):
			continue
		if g.get_mat(c.x, c.y) != Cell.AIR or g.get_mat(c.x, c.y - 1) != Cell.AIR or not g.is_solid(c.x, c.y + 1):
			continue
		data["entities"].append({"type": "kin", "kind": "crawler", "cell": c})
		made += 1
	data["crawlers"] = made
	for x in [24, 36, 50]:
		data["entities"].append({"type": "lamp", "cell": Vector2i(x, FUSE_Y), "color": "ff9a4a"})


# --- 11 checks ---------------------------------------------------------------
## The fuse line carries a blast end to end (with both gaps filled, and with
## the gas pocket as a link), and with a gap left open it stops there.
static func chain_reaches(line: Array, extra: Array, gas_link: Array) -> int:
	var reach := (Balance.CHARGE_RADIUS_CELLS * Balance.CELL + 4.0) / Balance.CELL
	var gas_reach := Balance.GAS_IGNITE_RADIUS * (1.0 + gas_link.size() * 0.15) / Balance.CELL
	var xs: Array = line + extra
	xs.sort()
	var last := float(xs[0])
	var n := 1
	for i in range(1, xs.size()):
		var x := float(xs[i])
		var ok := x - last <= reach
		if not ok and not gas_link.is_empty():
			var gx := (float(gas_link[0]) + float(gas_link[gas_link.size() - 1])) * 0.5
			ok = gx > last and gx < x and Vector2(gx - last, 1.5).length() <= reach + 1.25 and Vector2(x - gx, 1.5).length() <= gas_reach
		if not ok:
			break
		last = x
		n += 1
	return n


func _measure() -> void:
	var dc := DigCheck.new(g)
	dc.allow_ladder = true
	var from_spawn := dc.costs_from(data["spawn"])
	data["dig_to_first_seal_s"] = GenMetrics._near(dc, from_spawn, Vector2i(SEALS[0] - 1, COR_Y + 1))
	data["dig_to_line_s"] = GenMetrics._near(dc, from_spawn, Vector2i(LINE[0], FUSE_Y + 1))
	data["dig_to_lift_s"] = GenMetrics._near(dc, from_spawn, data["mission_lift"])
	data["chain_full"] = chain_reaches(LINE, GAPS, GAS) == LINE.size() + GAPS.size()
	data["chain_open"] = chain_reaches(LINE, [], GAS)
	data["valid"] = float(data["dig_to_first_seal_s"]) >= 0.0 and float(data["dig_to_line_s"]) >= 0.0 \
		and float(data["dig_to_lift_s"]) < 0.0 and bool(data["chain_full"])
