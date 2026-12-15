class_name VaultGenerator
extends RefCounted
## Mission map "Bull in a China Shop": a sealed vault at the end of a long
## basalt hall, with a Shielded Brute kept in pens at the hall's far end. The
## vault door is ruin alloy nothing you carry can break, but a charging brute
## can: one full charge brings it down. Wake the brute, lead it down the hall,
## stand in front of the door and climb the ladder there when it braces. The lift inside powers up once the door is down. Built from a
## fixed seed with no simulation, so it is the same map every time. Same data
## contract as the other mission generators.
##
## Shape (W x H cells):
##   top-left  arrival room with the lift you came down in; a ladder shaft down
##             to a service corridor, which runs east to the drop into the hall
##   galleries Dustworks caves with ore and a few crawlers above the hall
##   hall      a long basalt hall nothing can dig into (the brute can't get
##             stuck); pens at its west end, the vault door at its east end,
##             ladders up into niches over the roof to dodge a charge
##   vault     an alloy shell with the mission lift inside
##
## PASS ORDER: 1 base rock and rim  2 gallery caves  3 hall shell and hall
## 4 vault and door  5 arrival, corridor and drop  6 dodge ladders  7 ore
## 8 basalt stabilisation  9 crawlers, brute, lamps and signs  10 hit points
## 11 check the way to the door and that the vault is sealed.

const W := 78
const H := 46
const GAL_Y0 := 9             # first row of the gallery caves
const COR_Y := 17             # service corridor rows COR_Y .. COR_Y + 1
const SHELL_Y0 := 24          # hall shell top row (protected basalt)
const HALL_Y0 := 27           # hall air rows HALL_Y0 .. FLOOR_Y - 1
const FLOOR_Y := 31           # the hall floor row (you walk in row FLOOR_Y - 1)
const SHELL_Y1 := 33          # hall shell bottom row
const HALL_X0 := 12           # hall interior columns HALL_X0 .. DOOR_X0 - 1
const DOOR_X0 := 60           # the door column
const VAULT_X1 := 71          # last vault interior column
const PEN_X := 15             # the brute starts here
const DROP_X := 46            # ladder from the corridor down into the hall
const DODGE_X := [36, 57]     # ladders up into niches over the roof (the drop is a third); 57 is by the door

var g: TerrainGrid
var data: Dictionary
var rng := RandomNumberGenerator.new()
var keep: Dictionary = {}     # cells later passes must leave alone


func generate(mission: Dictionary) -> Dictionary:
	var seed_value := int(mission.get("seed", 1))
	rng.seed = seed_value
	g = TerrainGrid.new(W, H)
	data = {"seed": seed_value, "stage": "mission", "mission": String(mission.get("id", "")), "entities": [], "grid": g,
		"route": [], "version": 1, "landmarks": [], "water_features": [], "water_props": [], "finds": [], "run_relics": []}
	data["zones"] = [{"id": 0, "name": String(mission.get("name", "MISSION")), "rect": Rect2i(2, 2, W - 4, H - 5), "color": Balance.ZONE_COLORS[0]}]
	_base(seed_value)
	_caves(seed_value)
	_hall()
	_vault()
	_arrival()
	_dodges()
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


## Basalt nothing can break.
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
	for y in range(GAL_Y0, SHELL_Y0 - 1):
		for x in range(20, W - 4):
			if n.get_noise_2d(x * 0.6, y * 1.5) > 0.3:
				g.put(x, y, Cell.AIR)
	for y in range(SHELL_Y1 + 2, H - 4):
		for x in range(4, W - 4):
			if n.get_noise_2d(x * 0.6, y * 1.5 + 90.0) > 0.38:
				g.put(x, y, Cell.AIR)


# --- 3 hall ------------------------------------------------------------------
func _hall() -> void:
	for y in range(SHELL_Y0, SHELL_Y1 + 1):
		for x in range(HALL_X0 - 3, DOOR_X0):
			_wall(x, y)
	for y in range(HALL_Y0, FLOOR_Y):
		for x in range(HALL_X0, DOOR_X0):
			_air(x, y, Cell.F_NO_RUBBLE)
	data["landmarks"].append({"kind": "vault_hall", "rect": Rect2i(HALL_X0, HALL_Y0, DOOR_X0 - HALL_X0, FLOOR_Y - HALL_Y0)})
	data["landmarks"].append({"kind": "brute_pens", "rect": Rect2i(HALL_X0, HALL_Y0, 8, FLOOR_Y - HALL_Y0)})
	# the pens: a low rail of beams marks them out
	for x in range(HALL_X0, HALL_X0 + 8, 3):
		data["entities"].append({"type": "beam", "cell": Vector2i(x, HALL_Y0)})


# --- 4 vault and door --------------------------------------------------------
func _vault() -> void:
	for y in range(SHELL_Y0, SHELL_Y1 + 1):
		for x in range(DOOR_X0, VAULT_X1 + 3):
			_wall(x, y, Cell.ALLOY)
	for y in range(HALL_Y0, FLOOR_Y):
		for x in range(DOOR_X0 + 1, VAULT_X1 + 1):
			_air(x, y, Cell.F_NO_RUBBLE)
	var door: Array[Vector2i] = []
	for y in range(HALL_Y0, FLOOR_Y):
		door.append(Vector2i(DOOR_X0, y))
	data["ram_cells"] = door
	data["goal_cells"] = door.duplicate()
	var lift := Vector2i(VAULT_X1 - 2, FLOOR_Y - 1)
	data["entities"].append({"type": "lift", "id": "mission", "cell": lift, "locked": true})
	data["mission_lift"] = lift
	data["door_front"] = Vector2i(DOOR_X0 - 1, FLOOR_Y - 1)
	data["landmarks"].append({"kind": "vault", "rect": Rect2i(DOOR_X0 + 1, HALL_Y0, VAULT_X1 - DOOR_X0, FLOOR_Y - HALL_Y0)})
	data["landmarks"].append({"kind": "vault_door", "rect": Rect2i(DOOR_X0, HALL_Y0, 1, FLOOR_Y - HALL_Y0)})


# --- 5 arrival, corridor and drop -------------------------------------------
func _arrival() -> void:
	var room := Rect2i(4, 4, 12, 4)              # interior
	for y in range(room.position.y - 1, room.end.y + 1):
		for x in range(room.position.x - 1, room.end.x + 1):
			var inside := room.has_point(Vector2i(x, y))
			g.put(x, y, Cell.AIR if inside else Cell.HARD)
			g.set_flag(x, y, Cell.F_NO_RUBBLE if inside else Cell.F_PROTECTED)
			keep[Vector2i(x, y)] = true
	var fy := room.end.y - 1
	# a ladder shaft from the room down to the service corridor
	var sx := room.end.x - 2
	for y in range(room.end.y, COR_Y + 2):
		for x in [sx, sx + 1]:
			_air(x, y, Cell.F_NO_RUBBLE)
		g.put(sx, y, Cell.LADDER)
	# the corridor east, with a sediment floor and roof so it holds its shape
	for x in range(sx, DROP_X + 2):
		for y in [COR_Y, COR_Y + 1]:
			_air(x, y, Cell.F_NO_RUBBLE)
		for y in [COR_Y - 1, COR_Y + 2]:
			if not keep.has(Vector2i(x, y)):
				g.put(x, y, Cell.SOFT)
				keep[Vector2i(x, y)] = true
	# the drop: a ladder from the corridor through the hall roof
	for y in range(COR_Y, FLOOR_Y):
		_air(DROP_X, y, Cell.F_NO_RUBBLE)
		g.put(DROP_X, y, Cell.LADDER)
	data["spawn"] = Vector2i(room.position.x + 3, fy)
	data["lift"] = Vector2i(room.position.x + 1, fy)
	data["entities"].append({"type": "lift", "id": "surface", "cell": data["lift"]})
	data["entities"].append({"type": "lamp", "cell": Vector2i(room.position.x + 6, room.position.y), "color": "ffb347"})
	data["entities"].append({"type": "crate", "cell": Vector2i(room.position.x + 6, fy)})
	data["entities"].append({"type": "sign", "cell": Vector2i(room.position.x + 8, fy), "text": "VAULT HALL"})
	data["landmarks"].append({"kind": "arrival_room", "rect": room})


# --- 6 dodge ladders ---------------------------------------------------------
## Ladders from the hall floor up through the roof into small niches, so you
## can climb out of a charging brute's way. The drop shaft works as one too.
func _dodges() -> void:
	for x: int in DODGE_X:
		for y in range(SHELL_Y0 - 2, FLOOR_Y):
			_air(x, y, Cell.F_NO_RUBBLE)
			g.put(x, y, Cell.LADDER)
		for y in range(SHELL_Y0 - 2, SHELL_Y0):
			for nx in [x - 1, x + 1]:
				_air(nx, y, Cell.F_NO_RUBBLE)
		# a basalt cap over the niche
		for nx in range(x - 2, x + 3):
			_wall(nx, SHELL_Y0 - 3)
		for y in range(SHELL_Y0 - 2, SHELL_Y0):
			for nx in [x - 2, x + 2]:
				_wall(nx, y)


# --- 7 ore -------------------------------------------------------------------
func _ore() -> void:
	var made := 0
	var tries := 0
	while made < 22 and tries < 4000:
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
		g.put(x, y, g.get_mat(x, y), Cell.ORE_COBALT if (y > SHELL_Y1 and rng.randf() < 0.5) else Cell.ORE_COPPER)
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
	data["entities"].append({"type": "brute", "cell": Vector2i(PEN_X, FLOOR_Y - 1)})
	var made := 0
	var tries := 0
	var spawn: Vector2i = data["spawn"]
	while made < count and tries < 2000:
		tries += 1
		var c := Vector2i(rng.randi_range(22, W - 7), rng.randi_range(GAL_Y0, SHELL_Y0 - 4))
		if absi(c.x - spawn.x) + absi(c.y - spawn.y) < 20 or keep.has(c):
			continue
		if g.get_mat(c.x, c.y) != Cell.AIR or g.get_mat(c.x, c.y - 1) != Cell.AIR or not g.is_solid(c.x, c.y + 1):
			continue
		data["entities"].append({"type": "kin", "kind": "crawler", "cell": c})
		made += 1
	data["crawlers"] = made
	for x in [20, 30, 42, 50, 55]:
		data["entities"].append({"type": "lamp", "cell": Vector2i(x, HALL_Y0), "color": "ffb347"})
	data["entities"].append({"type": "lamp", "cell": Vector2i(VAULT_X1 - 4, HALL_Y0), "color": "6ff3d0"})
	data["entities"].append({"type": "sign", "cell": Vector2i(HALL_X0 + 9, FLOOR_Y - 1), "text": "PENS"})
	data["entities"].append({"type": "sign", "cell": Vector2i(DOOR_X0 - 5, FLOOR_Y - 1), "text": "VAULT"})


# --- 11 checks ---------------------------------------------------------------
func _measure() -> void:
	var dc := DigCheck.new(g)
	dc.allow_ladder = true
	var from_spawn := dc.costs_from(data["spawn"])
	data["dig_to_door_s"] = GenMetrics._near(dc, from_spawn, data["door_front"])
	data["dig_to_pens_s"] = GenMetrics._near(dc, from_spawn, Vector2i(PEN_X + 3, FLOOR_Y - 1))
	data["dig_to_lift_s"] = GenMetrics._near(dc, from_spawn, data["mission_lift"])
	data["valid"] = float(data["dig_to_door_s"]) >= 0.0 and float(data["dig_to_pens_s"]) >= 0.0 and float(data["dig_to_lift_s"]) < 0.0
