extends RefCounted
## Generator V9: encounter pockets. A few optional chambers (never on the
## route) become small set pieces that each show off one creature:
##   den        Dustworks: a pack of crawlers around a seam of ore
##   vein_guard a brute standing over a rich vein
##   nest       burrowers dug into a chamber with ore in its walls
##   eater      a bomb-eater lurking by an explosives cache
##   spores     spore pods choking the tunnel into a side chamber, ore inside
##   gas_room   a chamber walled with gas sacs around an explosives cache:
##              blast in there and the walls go up with it
##   eel_pool   eels in a pool with ore on its bed (any flooded pocket)
## At most Balance.GEN_ENCOUNTERS[zone] per zone and each kind once per zone,
## so they read as discoveries. Runs after the settlement pass: it adds
## creatures, a cache, ore and gas sacs (rock becomes gas, which is still solid
## rock to dig), so routes, supports, water and fairness are untouched. Its own
## RNG stream; older versions never call it.

const SALT := 0x6b636f70
## GenSpace kinds an encounter never sits in (villages, lift rooms, bedrock)
const HELD := ["settlement", "anchor", "void", "village_reserve", "gate"]
const KINDS := {
	"den": [Balance.Z_DUST],
	"vein_guard": [Balance.Z_SPORE, Balance.Z_ENGINE, Balance.Z_AQUEDUCT, Balance.Z_CRYSTAL],
	"nest": [Balance.Z_SPORE, Balance.Z_AQUEDUCT, Balance.Z_CRYSTAL],
	"eater": [Balance.Z_SPORE, Balance.Z_ENGINE, Balance.Z_AQUEDUCT, Balance.Z_CRYSTAL],
	"spores": [Balance.Z_SPORE],
	"eel_pool": [Balance.Z_SPORE, Balance.Z_ENGINE, Balance.Z_AQUEDUCT, Balance.Z_CRYSTAL],
	"gas_room": [Balance.Z_DUST, Balance.Z_SPORE, Balance.Z_ENGINE, Balance.Z_CRYSTAL],
}


static func place(gen) -> void:
	var g: TerrainGrid = gen.g
	var data: Dictionary = gen.data
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data["seed"]) ^ SALT ^ hash(str(gen.contract.get("id", "survey")))
	var out: Array = []
	data["encounters"] = out
	var used_chambers := {}
	var spawn: Vector2i = data["spawn"]
	var relay: Vector2i = data["relay"]
	var occupied: Array[Vector2i] = []
	for e: Dictionary in data["entities"]:
		occupied.append(e["cell"])
	for z in Balance.ZONE_COUNT:
		var kinds: Array = []
		for k: String in KINDS:
			if (KINDS[k] as Array).has(z):
				kinds.append(k)
		_shuffle(kinds, rng)
		var budget: int = Balance.GEN_ENCOUNTERS[z]
		for kind: String in kinds:
			if budget <= 0:
				break
			var made := {}
			if kind == "den" and _crawlers(data) + 3 > Balance.CRAWLER_CAP:
				continue
			if kind == "eel_pool":
				made = _eel_pool(gen, g, z, rng, spawn)
			else:
				made = _in_chamber(gen, g, z, kind, rng, spawn, relay, used_chambers, occupied)
			if made.is_empty() or not _clear_of_held(gen, made):
				continue
			out.append(made)
			for e: Dictionary in made["entities"]:
				data["entities"].append(e)
				occupied.append(e["cell"])
			budget -= 1


## Every creature and prop of an encounter sits outside villages, lift rooms,
## gates and bedrock.
static func _clear_of_held(gen, made: Dictionary) -> bool:
	for e: Dictionary in made["entities"]:
		if gen.space.kind_at(e["cell"]) in HELD:
			return false
	return true


static func _crawlers(data: Dictionary) -> int:
	var n := 0
	for e: Dictionary in data["entities"]:
		if e["type"] == "crawler":
			n += 1
	return n


static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t


static func _far(c: Vector2i, spawn: Vector2i, relay: Vector2i) -> bool:
	return absi(c.x - spawn.x) + absi(c.y - spawn.y) >= Balance.ENCOUNTER_SPAWN_DIST and absi(c.x - relay.x) + absi(c.y - relay.y) >= 12


static func _clear(g: TerrainGrid, x: int, y: int) -> bool:
	return g.in_bounds(x, y) and g.get_mat(x, y) == Cell.AIR and g.get_water(x, y) == 0 and g.get_lava(x, y) == 0


## Floor cells (air over solid) in a chamber; `wide` asks for room for a brute
## (two columns, two rows of headroom).
static func _floors(g: TerrainGrid, r: Rect2i, wide: bool) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(r.position.y, r.end.y + 1):
		for x in range(r.position.x, r.end.x):
			if not _clear(g, x, y) or not g.is_solid(x, y + 1) or not _clear(g, x, y - 1):
				continue
			if wide and not (_clear(g, x + 1, y) and _clear(g, x + 1, y - 1) and g.is_solid(x + 1, y + 1)):
				continue
			out.append(Vector2i(x, y))
	return out


static func _taken(c: Vector2i, occupied: Array[Vector2i], gap: int) -> bool:
	for o in occupied:
		if absi(o.x - c.x) + absi(o.y - c.y) < gap:
			return true
	return false


## Solid wall cells around a chamber that can take ore, nearest the middle first.
static func _vein(gen, g: TerrainGrid, r: Rect2i, n: int, ore: int, rng: RandomNumberGenerator) -> int:
	var cand: Array[Vector2i] = []
	var rr := r.grow(1)
	for y in range(rr.position.y, rr.end.y):
		for x in range(rr.position.x, rr.end.x):
			if not g.in_bounds(x, y) or not gen._ore_ok(x, y):
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if _clear(g, x + d.x, y + d.y):
					cand.append(Vector2i(x, y))
					break
	if cand.is_empty():
		return 0
	# one contiguous run: start somewhere, then take the nearest neighbours
	var start: Vector2i = cand[rng.randi_range(0, cand.size() - 1)]
	cand.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.distance_squared_to(start) < b.distance_squared_to(start))
	var made := 0
	for c in cand.slice(0, n):
		g.ore[g.idx(c.x, c.y)] = ore
		made += 1
	return made


static func _rich_ore(z: int, rng: RandomNumberGenerator) -> int:
	match z:
		Balance.Z_DUST:
			return Cell.ORE_COBALT if rng.randf() < 0.5 else Cell.ORE_COPPER
		Balance.Z_SPORE:
			return Cell.ORE_AETHER if rng.randf() < 0.35 else Cell.ORE_COBALT
		_:
			return Cell.ORE_AETHER if rng.randf() < 0.6 else Cell.ORE_COBALT


static func _in_chamber(gen, g: TerrainGrid, z: int, kind: String, rng: RandomNumberGenerator, spawn: Vector2i, relay: Vector2i, used: Dictionary, occupied: Array[Vector2i]) -> Dictionary:
	var order: Array = []
	for i in gen.chambers.size():
		var c: Dictionary = gen.chambers[i]
		if int(c["stratum"]) != z or c["backbone"] or c.get("vents", false) or used.has(i):
			continue
		order.append(i)
	_shuffle(order, rng)
	for i: int in order:
		var r: Rect2i = gen.chambers[i]["rect"]
		var wide := kind == "vein_guard"
		var floors := _floors(g, r, wide)
		var spots: Array[Vector2i] = []
		for f in floors:
			if _far(f, spawn, relay) and not _taken(f, occupied, 4) and gen.space.kind_at(f) not in HELD:
				spots.append(f)
		var need := {"den": 3, "vein_guard": 1, "nest": 2, "eater": 2, "spores": 1, "gas_room": 2}[kind] as int
		var mouth: Array[Vector2i] = []
		if kind == "spores":
			mouth = _mouth(g, r, gen, spawn, relay, occupied)
			if mouth.size() < 2:
				continue
		if kind == "gas_room" and _gas_walls(gen, g, r).size() < Balance.ENCOUNTER_GAS_MIN:
			continue
		if spots.size() < need + 1:
			continue
		_shuffle(spots, rng)
		var ents: Array = []
		var picked: Array[Vector2i] = []
		for s in spots:
			if picked.size() >= need:
				break
			if _taken(s, picked, 3):
				continue
			picked.append(s)
		if picked.size() < need:
			continue
		match kind:
			"den":
				for s in picked:
					ents.append({"type": "crawler", "cell": s})
			"vein_guard":
				ents.append({"type": "brute", "cell": picked[0]})
			"nest":
				for s in picked:
					ents.append({"type": "kin", "kind": "burrower", "cell": s})
			"eater":
				ents.append({"type": "cache", "cell": picked[0], "charges": Balance.ENCOUNTER_CACHE_CHARGES})
				ents.append({"type": "kin", "kind": "eater", "cell": picked[1]})
			"spores":
				for c in mouth.slice(0, Balance.ENCOUNTER_SPORES):
					ents.append({"type": "kin", "kind": "spore", "cell": c})
			"gas_room":
				ents.append({"type": "cache", "cell": picked[0], "charges": Balance.ENCOUNTER_CACHE_CHARGES})
				ents.append({"type": "sign", "cell": picked[1], "text": "GAS"})
				var walls := _gas_walls(gen, g, r)
				_shuffle(walls, rng)
				for w in walls.slice(0, Balance.ENCOUNTER_GAS):
					g.put(w.x, w.y, Cell.GAS)
					gen.no_feature[w] = true
		var ore_n := 0
		if kind in ["den", "vein_guard", "nest", "spores", "gas_room"]:
			ore_n = _vein(gen, g, r, Balance.ENCOUNTER_VEIN[kind], _rich_ore(z, rng), rng)
		used[i] = true
		return {"kind": kind, "zone": z, "rect": r, "cell": picked[0], "ore": ore_n, "entities": ents}
	return {}


## Open cells of the tunnel into a chamber: air just outside its rect that
## touches the inside, then one or two cells further out along the tunnel.
## Ordered mouth first. Empty when the chamber has no usable mouth.
static func _mouth(g: TerrainGrid, r: Rect2i, gen, spawn: Vector2i, relay: Vector2i, occupied: Array[Vector2i]) -> Array[Vector2i]:
	var ring: Array[Vector2i] = []
	for y in range(r.position.y - 1, r.end.y + 1):
		for x in [r.position.x - 1, r.end.x]:
			ring.append(Vector2i(x, y))
	for x in range(r.position.x, r.end.x):
		for y in [r.position.y - 1, r.end.y]:
			ring.append(Vector2i(x, y))
	for c in ring:
		if not _clear(g, c.x, c.y) or not _far(c, spawn, relay) or _taken(c, occupied, 4) or gen.space.kind_at(c) in HELD:
			continue
		if gen.reserved.has(c):
			continue              # never block the guaranteed route
		var out: Array[Vector2i] = [c]
		var d := Vector2i(-1 if c.x < r.position.x else (1 if c.x >= r.end.x else 0), -1 if c.y < r.position.y else (1 if c.y >= r.end.y else 0))
		var n := c
		for _k in 2:
			n += d
			if _clear(g, n.x, n.y) and not gen.reserved.has(n):
				out.append(n)
		if out.size() >= 2:
			return out
	return []


## Rock in the chamber walls that can turn to gas: diggable, touching the
## chamber's air, off the route and its supports and seals.
static func _gas_walls(gen, g: TerrainGrid, r: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var rr := r.grow(1)
	for y in range(rr.position.y, rr.end.y):
		for x in range(rr.position.x, rr.end.x):
			var c := Vector2i(x, y)
			if not g.in_bounds(x, y) or not gen._ore_ok(x, y) or gen.support.has(c) or gen.sealed.has(c) or gen._near_route(x, y, 2):
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if _clear(g, x + d.x, y + d.y) and r.has_point(c + d):
					out.append(c)
					break
	return out


## A flooded pocket in the zone: eels in it, ore on its bed.
static func _eel_pool(gen, g: TerrainGrid, z: int, rng: RandomNumberGenerator, spawn: Vector2i) -> Dictionary:
	var seen := {}
	var pools: Array = []
	for y in g.h:
		for x in g.w:
			var c := Vector2i(x, y)
			if seen.has(c) or g.get_water(x, y) < Balance.WATER_MAX / 2 or g.get_stratum(x, y) != z:
				continue
			var cells: Array[Vector2i] = []
			var stack: Array[Vector2i] = [c]
			seen[c] = true
			while not stack.is_empty() and cells.size() < 600:
				var p: Vector2i = stack.pop_back()
				cells.append(p)
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n: Vector2i = p + d
					if not seen.has(n) and g.in_bounds(n.x, n.y) and g.get_water(n.x, n.y) >= Balance.WATER_MAX / 2:
						seen[n] = true
						stack.append(n)
			if cells.size() >= Balance.ENCOUNTER_POOL_MIN and gen.space.kind_at(c) not in HELD and absi(c.x - spawn.x) + absi(c.y - spawn.y) >= Balance.ENCOUNTER_SPAWN_DIST:
				pools.append(cells)
	if pools.is_empty():
		return {}
	var pool: Array = pools[rng.randi_range(0, pools.size() - 1)]
	# eels in the deeper half, apart from each other
	var deep: Array[Vector2i] = []
	for p: Vector2i in pool:
		if gen.space.kind_at(p) in HELD:
			continue
		if g.get_water(p.x, p.y - 1) >= Balance.WATER_MAX / 2 and g.get_water(p.x, p.y + 1) >= Balance.WATER_MAX / 2 or g.is_solid(p.x, p.y + 1):
			deep.append(p)
	_shuffle(deep, rng)
	var ents: Array = []
	var picked: Array[Vector2i] = []
	for p in deep:
		if picked.size() >= 2:
			break
		if not _taken(p, picked, 4):
			picked.append(p)
	if picked.is_empty():
		return {}
	for p in picked:
		ents.append({"type": "kin", "kind": "eel", "cell": p})
	# ore on the bed: solid cells right under the water
	var bed: Array[Vector2i] = []
	for p: Vector2i in pool:
		if g.is_solid(p.x, p.y + 1) and gen._ore_ok(p.x, p.y + 1) and gen.space.kind_at(p + Vector2i.DOWN) not in HELD:
			bed.append(Vector2i(p.x, p.y + 1))
	_shuffle(bed, rng)
	var ore := _rich_ore(z, rng)
	var made := 0
	for b in bed.slice(0, Balance.ENCOUNTER_VEIN["eel_pool"]):
		g.ore[g.idx(b.x, b.y)] = ore
		made += 1
	var lo := Vector2i(999999, 999999)
	var hi := Vector2i(-1, -1)
	for p: Vector2i in pool:
		lo = Vector2i(mini(lo.x, p.x), mini(lo.y, p.y))
		hi = Vector2i(maxi(hi.x, p.x), maxi(hi.y, p.y))
	return {"kind": "eel_pool", "zone": z, "rect": Rect2i(lo, hi - lo + Vector2i.ONE), "cell": picked[0], "ore": made, "entities": ents}
