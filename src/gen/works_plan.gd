class_name WorksPlan
extends RefCounted
## Pure data on the stage worker. A successful probe never mutates the
## candidate. All openings are inside sealed cells above the service walk.
const W := 59
const H := 32
const WALK := 18
const HUB := 21
const LAUNCH := [11, 31]
const LIFT := 35
const PLATES := [41, 46, 51]
const SHUTTER := 8
const BASE := 13
const PAIRS := [3, 5, 6]
const DT := 1.0 / 60.0


static func generate(kind: String, number: int) -> Dictionary:
	if number < 1 or number > Balance.WORKS_SEED_MAX or kind not in ["split", "weigh", "cast"]:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = number ^ 0x517a
	for attempt in Balance.WORKS_ATTEMPTS:
		var d := _candidate(kind, number, rng)
		var checks := validate(d)
		if checks.is_empty():
			continue
		d.witnesses = checks
		d.attempts = attempt + 1
		d.valid = true
		return d
	return {}


static func _shuffle(a: Array, rng: RandomNumberGenerator) -> Array:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: int = a[i]
		a[i] = a[j]
		a[j] = tmp
	return a


static func _carve(g: TerrainGrid, rect: Rect2i, fluid := "") -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			g.put(x, y, Cell.AIR)
			g.set_flag(x, y, Cell.F_DUG)
			match fluid:
				"water": g.set_water(x, y, Balance.WATER_MAX)
				"sand": g.set_sand(x, y, Balance.SAND_MAX)
				"lava": g.set_lava(x, y, Balance.LAVA_MAX)


static func _candidate(kind: String, number: int, rng: RandomNumberGenerator) -> Dictionary:
	var g := TerrainGrid.new(W, H)
	for y in H:
		for x in W:
			g.put(x, y, Cell.BEDROCK)
			g.set_flag(x, y, Cell.F_PROTECTED | Cell.F_WATER_SAFE)
	_carve(g, Rect2i(2, WALK - 3, W - 4, 4))
	var entities := [{"type": "lift", "id": "surface", "cell": Vector2i(5, WALK)},
		{"type": "lift", "id": "works", "locked": true, "cell": Vector2i(LIFT, WALK)}]
	for x in [8, 13, 17, 25, 29, 38, 49, 54]:
		entities.append({"type": "lamp", "cell": Vector2i(x, WALK - 3)})
	var p := {"kind": kind, "initial": 0, "switches": [], "gates": [], "loads": [],
		"targets": [], "beds": [], "pair": PAIRS[rng.randi_range(0, 2)],
		"cables": _shuffle(PAIRS.duplicate(), rng), "drops": []}
	match kind:
		"split": _sluices(g, p, rng)
		"weigh": _scales(g, p, rng)
		"cast": _foundry(g, p, rng)
	for gate: Array in p.gates:
		for cell: Vector2i in gate:
			g.put(cell.x, cell.y, Cell.ALLOY)
	# An optional pressure lock beyond the exit. Three independent shafts.
	for x in PLATES:
		var y := rng.randi_range(5, 8)
		p.drops.append(Vector2i(x, y))
		_carve(g, Rect2i(x, y, 1, BASE - y + 1))
		g.put(x, y, Cell.LOOSE)
		g.set_flag(x, y, Cell.F_PROTECTED, false)
		g.put(x, y + 1, Cell.ALLOY)
		g.set_flag(x, BASE, Cell.F_PROTECTED, false)
	return {"valid": false, "stage": "mission", "mission": kind, "seed": number, "grid": g,
		"spawn": Vector2i(8, WALK), "entities": entities, "version": 1, "landmarks": [],
		"zones": [{"id": 0, "name": "RELAY WORKS", "rect": Rect2i(2, 2, W - 4, H - 4), "color": Balance.ZONE_COLORS[0]}],
		"finds": [], "water_props": [], "run_relics": [], "water_features": [], "route": [],
		"bed": Rect2i(HUB - 7, 9, 15, 5), "mission_lift": Vector2i(LIFT, WALK), "works": p}


## Each tank drains to the left or the right of a solid divider. Edge
## outlets lead to waste sumps. Each minimum allows a little residual water.
static func _sluices(g: TerrainGrid, p: Dictionary, rng: RandomNumberGenerator) -> void:
	for i in 3:
		var x := HUB + (i - 1) * 6
		var h := rng.randi_range(2, 4)
		_carve(g, Rect2i(x - 1, SHUTTER - h, 3, h), "water")
		p.loads.append(3 * h)
		p.switches.append(x)
		p.gates.append([Vector2i(x - 1, SHUTTER), Vector2i(x + 1, SHUTTER)])
	for x in [HUB - 5, HUB + 1]:
		var bed := Rect2i(x, SHUTTER + 1, 5, BASE - SHUTTER)
		_carve(g, bed)
		p.beds.append(bed)
	for x in [HUB - 9, HUB + 7]:
		_carve(g, Rect2i(x, SHUTTER + 1, 3, BASE - SHUTTER))
	var big := rng.randi_range(0, 1)
	for i in 2:
		p.targets.append(p.loads[i * 2] + (p.loads[1] if i == big else 0) - 1)
	p.initial = rng.randi_range(4, 7)  # east tank initially spills outside


## A four-bin scale with two distinct exact combinations. Full-width
## hatches leave no hidden grains behind in the neck of a hopper.
static func _scales(g: TerrainGrid, p: Dictionary, rng: RandomNumberGenerator) -> void:
	var a := rng.randi_range(1, 2)
	var b := rng.randi_range(a + 2, 4)
	var sizes := _shuffle([a, a + 1, b, b + 1], rng)
	p.targets = [(a + b + 1) * 2]
	var bed := Rect2i(HUB - 7, SHUTTER + 1, 16, BASE - SHUTTER)
	_carve(g, bed)
	p.beds.append(bed)
	for i in 4:
		var x := HUB - 6 + 4 * i
		var h: int = sizes[i]
		_carve(g, Rect2i(x, SHUTTER - h, 2, h), "sand")
		p.loads.append(2 * h)
		p.switches.append(x)
		p.gates.append([Vector2i(x, SHUTTER), Vector2i(x + 1, SHUTTER)])


## Three coolant manifolds. Each wheel reverses its own set of shutters.
## A single independent valve plus two different pairs spans all states.
static func _foundry(g: TerrainGrid, p: Dictionary, rng: RandomNumberGenerator) -> void:
	var pairs := _shuffle(PAIRS.duplicate(), rng)
	p.links = _shuffle([1 << rng.randi_range(0, 2), pairs[0], pairs[1]], rng)
	p.initial = rng.randi_range(0, 6)
	for i in 3:
		var x := HUB + (i - 1) * 6
		var width := rng.randi_range(2, 4)
		var left := x - width / 2
		var h := rng.randi_range(2, 3)
		_carve(g, Rect2i(left, SHUTTER - h, width, h), "water")
		_carve(g, Rect2i(left, SHUTTER + 1, width, BASE - SHUTTER - 1))
		var bed := Rect2i(left, BASE, width, 1)
		_carve(g, bed, "lava")
		p.beds.append(bed)
		p.targets.append(width)
		p.loads.append(h * width)
		p.switches.append(x)
		var gate := []
		for dx in width:
			gate.append(Vector2i(left + dx, SHUTTER))
		p.gates.append(gate)


static func toggle(p: Dictionary, mask: int, i: int) -> int:
	return mask ^ (int(p.links[i]) if p.kind == "cast" else 1 << i)


static func release(g: TerrainGrid, p: Dictionary, mask: int, sand: SandSim) -> void:
	for i in p.gates.size():
		var on: bool = (mask & (1 << i)) != 0
		var gate: Array = p.gates[i]
		if p.kind == "split":
			gate = [gate[int(on)]]
		elif not on:
			continue
		for c: Vector2i in gate:
			g.set_mat(c.x, c.y, Cell.AIR)
			sand.wake(c.x, c.y)


static func measure(g: TerrainGrid, p: Dictionary) -> Array[int]:
	var result: Array[int] = []
	for bed: Rect2i in p.beds:
		var units := 0
		for y in range(bed.position.y, bed.end.y):
			for x in range(bed.position.x, bed.end.x):
				match p.kind:
					"split": units += g.get_water(x, y)
					"weigh": units += g.get_sand(x, y)
					"cast": units += int(g.get_mat(x, y) == Cell.HARD)
		result.append(units)
	return result


static func unit(kind: String) -> int:
	return Balance.WATER_MAX if kind == "split" else (Balance.SAND_MAX if kind == "weigh" else 1)


static func progress(p: Dictionary, held: Array[int]) -> int:
	var percent := 0.0
	for i in held.size():
		var need: int = p.targets[i] * unit(p.kind)
		percent += minf(1.0, float(held[i]) / need)
	return floori(percent * 100.0 / held.size())


## A sand scale must include every selected grain, even those in transit.
static func satisfied(p: Dictionary, mask: int, held: Array[int]) -> bool:
	if p.kind == "weigh":
		return _selected(p, mask) == p.targets[0] and held[0] == p.targets[0] * Balance.SAND_MAX
	for i in held.size():
		if held[i] < p.targets[i] * unit(p.kind):
			return false
	return true


static func _selected(p: Dictionary, mask: int) -> int:
	var amount := 0
	for i in p.loads.size():
		if mask & (1 << i):
			amount += p.loads[i]
	return amount


## Eliminate impossible settings before running expensive simulation.
static func _possible(p: Dictionary, mask: int) -> bool:
	match p.kind:
		"weigh": return _selected(p, mask) == p.targets[0]
		"cast": return mask == 7
		"split":
			for i in 2:
				var supply: int = (p.loads[i] if mask & (1 << i) else 0) + (0 if mask & (2 << i) else p.loads[i + 1])
				if supply < p.targets[i]:
					return false
			return true
	return false


## Check the physical affordances used by the witness, including the losing
## path. All controls are on a single uninterrupted, permanently dry floor.
static func _safe(d: Dictionary) -> bool:
	var p: Dictionary = d.works
	var g: TerrainGrid = d.grid
	if d.spawn != Vector2i(8, WALK) or d.mission_lift != Vector2i(LIFT, WALK):
		return false
	var exits := []
	for entity: Dictionary in d.entities:
		if entity.type == "lift":
			exits.append([entity.id, entity.cell, entity.get("locked", false)])
	if exits != [["surface", Vector2i(5, WALK), false], ["works", Vector2i(LIFT, WALK), true]]:
		return false
	var n := 4 if p.kind == "weigh" else 3
	if p.switches.size() != n or p.gates.size() != n or p.loads.size() != n or p.drops.size() != 3:
		return false
	if p.beds.size() != p.targets.size() or p.beds.is_empty() or p.pair not in PAIRS:
		return false
	if p.kind == "cast" and p.links.size() != n:
		return false
	for pair in PAIRS:
		if p.cables.count(pair) != 1:
			return false
	var last: int = LAUNCH[0]
	for i in n:
		var x: int = p.switches[i]
		if x - last < 3 or LAUNCH[1] - x < 3 or p.gates[i].is_empty():
			return false
		last = x
		# An advertised tank must have its full load above the shutter.
		var gates: Array = p.gates[i]
		var width := 3 if p.kind == "split" else gates.size()
		if width < 2 or width > 4 or (p.kind == "split" and gates.size() != 2):
			return false
		var start: int = gates[0].x
		if x < start or x >= start + width or gates[-1].x != start + width - 1:
			return false
		var amount := 0
		for tx in range(start, start + width):
			for y in range(2, SHUTTER):
				amount += g.get_sand(tx, y) if p.kind == "weigh" else g.get_water(tx, y)
		if amount == 0 or amount != p.loads[i] * (Balance.SAND_MAX if p.kind == "weigh" else Balance.WATER_MAX):
			return false
		for gate: Vector2i in gates:
			if gate.y != SHUTTER or g.get_mat(gate.x, gate.y) != Cell.ALLOY:
				return false
	if p.beds.size() != {"split": 2, "cast": 3, "weigh": 1}[p.kind]:
		return false
	for i in p.beds.size():
		var bed: Rect2i = p.beds[i]
		if p.targets[i] <= 0 or p.targets[i] > bed.get_area() or bed.end.y != BASE + 1:
			return false
		if not Rect2i(12, SHUTTER + 1, 20, BASE - SHUTTER).encloses(bed):
			return false
		for x in range(bed.position.x, bed.end.x):
			for y in range(bed.position.y, bed.end.y):
				if g.is_solid(x, y) or g.get_sand(x, y) + g.get_water(x, y) > 0:
					return false
				if g.get_lava(x, y) != (Balance.LAVA_MAX if p.kind == "cast" else 0):
					return false
	for x in range(2, W - 2):
		for y in [WALK + 1, BASE + 1]:
			if g.get_mat(x, y) != Cell.BEDROCK or not g.has_flag(x, y, Cell.F_PROTECTED):
				return false
		for y in range(WALK - 3, WALK + 1):
			if g.is_solid(x, y) or g.get_water(x, y) + g.get_sand(x, y) + g.get_lava(x, y) > 0:
				return false
	return true


static func validate(d: Dictionary) -> Array:
	var p: Dictionary = d.works
	var g: TerrainGrid = d.grid
	if not _safe(d):
		return []
	var bonus := _probe_lock(g, p)
	if bonus < 0:
		return []
	var solutions := []
	for actions in range(1, 1 << p.switches.size()):
		var mask: int = p.initial
		var turns := []
		for i in p.switches.size():
			if actions & (1 << i):
				mask = toggle(p, mask, i)
				turns.append(p.switches[i])
		if not _possible(p, mask):
			continue
		var report := replay(d, mask)
		if report.won and report.conserved:
			report.turns = turns
			report.trigger = LAUNCH[1]
			report.bonus = PLATES[bonus]
			solutions.append(report)
			if solutions.size() == (2 if p.kind == "weigh" else 1):
				return solutions
	return []


## Trace both real falling pieces to the marked plates before accepting.
static func _probe_lock(g: TerrainGrid, p: Dictionary) -> int:
	for i in PLATES.size():
		var c: Vector2i = p.drops[i]
		if c.x != PLATES[i] or c.y < 5 or c.y > 8:
			return -1
		if g.get_mat(c.x, c.y) != Cell.LOOSE or g.has_flag(c.x, c.y, Cell.F_PROTECTED) \
				or g.get_mat(c.x, c.y + 1) != Cell.ALLOY or g.has_flag(c.x, BASE, Cell.F_NO_RUBBLE | Cell.F_PROTECTED):
			return -1
		var f := {"y": float(c.y * Balance.CELL), "vy": 0.0}
		var landed := false
		var warning := ceili(Balance.COLLAPSE_TELEGRAPH * 1.25 / DT)
		for frame in Balance.WORKS_DROP_TICKS - warning:
			var below := Hazards.Collapse.advance_piece(f, DT)
			if below > c.y + 1 and g.is_solid(c.x, below):
				landed = below == BASE + 1
				break
		if not landed:
			return -1
	return p.cables.find(p.pair)


static func configure(water: WaterSim, sand: SandSim, number: int) -> void:
	water.pour_rng = RandomNumberGenerator.new()
	water.pour_rng.seed = number
	sand.fixed_level = Balance.WORKS_SAND_LEVEL


## Same moving grid, drop random stream, step order and win condition as
## live play. Sand uses a fixed budget here and never reads global Settings.
static func replay(d: Dictionary, mask: int) -> Dictionary:
	var g := TerrainGrid.from_dict(d.grid.to_dict())
	var p: Dictionary = d.works
	var water := WaterSim.new(g)
	var sand := SandSim.new(g, water)
	configure(water, sand, d.seed)
	var steam := SteamField.new(g)
	var lava := LavaSim.new(g, water, steam)
	lava.wake_all()
	var start := [water.total(), sand.total(), lava.total()]
	release(g, p, mask, sand)
	var stable := 0
	var ticks := 0
	var held: Array[int] = []
	for i in Balance.WORKS_TICKS:
		if p.kind == "cast":
			lava.update(DT)
			steam.update(DT)
		sand.update(DT)
		water.update(DT)
		held = measure(g, p)
		stable = stable + 1 if satisfied(p, mask, held) else 0
		ticks = i + 1
		if stable >= Balance.WORKS_HOLD:
			break
	var finish := [water.total() + lava.water_boiled, sand.total(), lava.total() + lava.lava_frozen]
	return {"mask": mask, "ticks": ticks, "held": held, "won": stable >= Balance.WORKS_HOLD,
		"conserved": start == finish and water.lost == 0 and lava.lava_lost == 0,
		"before": start, "after": finish, "boiled": lava.water_boiled, "frozen": lava.lava_frozen}
