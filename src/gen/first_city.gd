class_name FirstCity
extends RefCounted
## Plan the city before the monolith, ore, water and encounter passes.
## A district owns its envelope, rooms and named ports. Links own only the
## unclaimed ground between two ports. Coordinates are player feet cells.

const FORMS := [
	{"name": "The Hanging Gardens", "crown": "homes", "side": "garden", "works": "pumps", "hub": "station", "lower": "forge", "upper": "archive", "under": "", "bypass": "north"},
	{"name": "The Brass Kilns", "crown": "homes", "side": "lab", "works": "forge", "hub": "station", "lower": "pumps", "upper": "", "under": "archive", "bypass": "south"},
	{"name": "The Drowned Archive", "crown": "garden", "side": "lab", "works": "pumps", "hub": "archive", "lower": "station", "upper": "homes", "under": "forge", "bypass": "both"},
]
# Each production selects a ceiling profile, an accessible upper floor,
# furnishings, a type of service pit and a district-specific mineral.
const TYPES := {
	"homes": ["HEARTH TERRACES", "STILL HALL", "steps", "alcoves", "", Cell.ORE_COBALT],
	"garden": ["SEED CLOISTER", "CONDUIT", "arch", "trellis", "water", Cell.ORE_FOSSIL],
	"lab": ["LENS LAB", "ARCHIVE", "steps", "observatory", "", Cell.ORE_AETHER],
	"pumps": ["TIDAL WORKS", "CONDUIT", "saw", "impeller", "water", Cell.ORE_COBALT],
	"forge": ["CINDER FORGE", "HEAT WORKS", "saw", "bellows", "lava", Cell.ORE_AETHER],
	"station": ["RAIL EXCHANGE", "DEEP ROAD", "arch", "clock", "", Cell.ORE_COBALT],
	"archive": ["RECORD HOUSE", "ARCHIVE", "tier", "codex", "", Cell.ORE_AETHER],
	"temple": ["SHRINE OF DAWN", "FIRST HALL", "tier", "sundial", "", Cell.ORE_AETHER],
}
const SAFE := Cell.F_WATER_SAFE | Cell.F_NO_RUBBLE
const FIXED := SAFE | Cell.F_PROTECTED

var gen: RefCounted
var g: TerrainGrid
var rng := RandomNumberGenerator.new()
var form: Dictionary
var west: int
var east: int
var upper: int
var middle: int
var lower: int
var plant_left: bool
var arrival_x: int
var gate_x: int
var plant_rect: Rect2i
var nodes := {}
var links: Array[Dictionary] = []
var bays: Array[Dictionary] = []
var portals := {}
var rails: Array[Dictionary] = []
var bridges: Array[Dictionary] = []
var plugs := 0
var errors: Array[String] = []
var _streets := {}
var _shafts: Array[Dictionary] = []


func _init(generator: RefCounted, seed_value: int) -> void:
	gen = generator
	g = gen.g
	rng.seed = seed_value ^ 0x43495459
	form = FORMS[rng.randi_range(0, FORMS.size() - 1)]
	plant_left = rng.randi_range(0, 1) == 1
	west = _pick(Balance.CITY_SHAFT_INSET)
	east = g.w - _pick(Balance.CITY_SHAFT_INSET)
	upper = _pick(Balance.CITY_HIGH_FLOOR)
	middle = _pick(Balance.CITY_PLANT_FLOOR)
	lower = _pick(Balance.CITY_LOW_FLOOR)
	arrival_x = g.w / 2 + rng.randi_range(-12, 12)
	gate_x = g.w / 2 + rng.randi_range(-12, 12)
	var inset := rng.randi_range(8, 11)
	var x := inset if plant_left else g.w - inset - Balance.PLANT_W
	plant_rect = Rect2i(x, middle + 1 - Balance.PLANT_H, Balance.PLANT_W, Balance.PLANT_H)


func _pick(bounds: Array) -> int:
	return rng.randi_range(bounds[0], bounds[1])


func build() -> void:
	var sp: Vector2i = gen.data.spawn
	var gate: Vector2i = gen.data.gate
	var plant: Dictionary = gen.data.plant
	var a: Rect2i = gen.data.arrival
	var h: Rect2i = gen.data.gate_hall
	_node("arrival", sp, {"west": Vector2i(a.position.x - 1, sp.y), "east": Vector2i(a.end.x, sp.y)})
	_node("gate", gate, {"west": Vector2i(h.position.x - 1, gate.y), "east": Vector2i(h.end.x, gate.y)})
	_node("plant", plant.door, {"feed": plant.door})
	_shaft("west", west, sp.y, gate.y)
	_shaft("east", east, sp.y, gate.y)
	# The side opposite the engine has a shorter freight bypass. It joins
	# different platforms in each family, independent of the two main lines.
	var north := upper + rng.randi_range(-2, 2)
	var south := lower + rng.randi_range(-2, 2)
	var service := maxi(middle + rng.randi_range(-3, 3), north + 20)
	var n_link: bool = form.bypass != "south"
	var s_link: bool = form.bypass != "north"
	_shaft("freight", g.w - 6 if plant_left else 5, north if n_link else service, south if s_link else service)
	var home_side := "west" if plant_left else "east"
	var far_side := "east" if plant_left else "west"
	_wing("crown", form.crown, home_side, upper, false)
	_wing("north", form.side, far_side, north, n_link)
	_wing("works", form.works, far_side, service, true)
	_wing("south", form.lower, far_side, south, s_link)
	_wing("dawn", "temple", home_side, lower, false)
	_centre("hub", form.hub, middle)
	if form.upper != "":
		_centre("high", form.upper, upper + 2)
	if form.under != "":
		_centre("low", form.under, lower - 1)

	for v in bays:
		_build_bay(v)
	# A player can choose either shaft from the wreck and approach the
	# gate from either side. All transfers meet actual doors.
	for side in ["west", "east"]:
		_connect("arrival", side, side, "walk")
		_connect("gate", side, side, "rail")
	_connect("plant", "feed", home_side, "heat")
	for v in bays:
		for port: String in v.ports:
			var kind := "rail" if v.kind == "station" else "walk"
			if port == "freight" or (v.id == "crown" and form.bypass == "south"):
				kind = "breach"
			_connect(v.id, port, port, kind)
	for shaft in _shafts:
		_build_shaft(shaft)
	gen.data["plugs"] = plugs
	gen.data["transit_tunnels"] = rails.size()
	gen.data["transit_runs"] = rails
	gen.data["bridges"] = bridges
	gen.data["city"] = {"name": form.name, "districts": bays, "nodes": nodes, "links": links,
		"shafts": _shafts, "plant_left": plant_left, "errors": errors, "bypass": form.bypass}
	gen.data["route"] = _streets.keys()


func _node(id: String, cell: Vector2i, ports: Dictionary) -> void:
	nodes[id] = {"cell": cell, "ports": ports}


func _shaft(id: String, x: int, top: int, bottom: int) -> void:
	var shaft := {"id": id, "x": x, "top": top, "bottom": bottom, "stops": []}
	_shafts.append(shaft)
	_node(id, Vector2i(x, top), {})
	portals[id] = shaft


func _wing(id: String, kind: String, side: String, fy: int, bypass: bool) -> void:
	var w := _pick(Balance.CITY_BAY_WIDTH)
	var h := _pick(Balance.CITY_BAY_HEIGHT)
	var inset := rng.randi_range(12, 15)
	var left := side == "west"
	var x := inset if left else g.w - w - inset
	var ports := {side: Vector2i(x + w if left else x - 1, fy)}
	if bypass:
		ports.freight = Vector2i(x - 1 if left else x + w, fy)
	_plan(id, kind, Rect2i(x, fy - h + 1, w, h), ports)


func _centre(id: String, kind: String, fy: int) -> void:
	var w := _pick(Balance.CITY_BAY_WIDTH) + rng.randi_range(1, 5)
	var h := mini(_pick(Balance.CITY_BAY_HEIGHT), fy - 20) if id == "high" else _pick(Balance.CITY_BAY_HEIGHT)
	var x := (g.w - w) / 2 + rng.randi_range(-6, 6)
	_plan(id, kind, Rect2i(x, fy - h + 1, w, h),
		{"west": Vector2i(x - 1, fy), "east": Vector2i(x + w, fy)})


func _plan(id: String, kind: String, r: Rect2i, ports: Dictionary) -> void:
	var spec: Array = TYPES[kind]
	var claim := Rect2i(r.position - Vector2i.ONE, r.size + Vector2i(2, 5))
	if not gen.space.fits(claim, 0):
		errors.append("footprint " + id)
		return
	gen.space.claim(claim, "chamber", id)
	var floor_y := r.end.y - 1
	var cx := r.get_center().x
	var v := {"id": id, "rect": r, "kind": kind, "name": spec[0], "theme": spec[1], "profile": spec[2],
		"feature": spec[3], "pit": spec[4], "ore": spec[5], "band": gen.band_of(floor_y),
		"ports": ports, "rooms": [], "basin": [], "damaged": rng.randi_range(0, 1) == 1}
	_node(id, Vector2i(cx, floor_y), ports)
	bays.append(v)
	gen.vaults.append(v)
	gen.data.landmarks.append({"kind": "great_vault", "rect": r, "name": v.name, "district": id})


func _put(c: Vector2i, m: int, flags: int = SAFE, ore: int = 0) -> void:
	g.put(c.x, c.y, m, ore)
	g.set_flag(c.x, c.y, flags)
	gen.no_feature[c] = true


func _route(c: Vector2i) -> void:
	_streets[c] = true


func _entity(kind: String, c: Vector2i, extra: Dictionary = {}) -> void:
	var e := {"type": kind, "cell": c}
	e.merge(extra)
	gen.data.entities.append(e)


func _rise(v: Dictionary, dx: int, width: int, height: int) -> int:
	var edge := mini(dx, width - 1 - dx)
	match v.profile:
		"arch":
			var t := float(2 * dx - width + 1) / width
			return roundi((height - 5) * (1.0 - sqrt(1.0 - t * t)))
		"steps":
			return maxi(0, 3 - edge / 4) * 2
		"saw":
			return (dx % 9) / 3 + (3 if edge < 4 else 0)
		_:
			return 5 if edge < width / 4 else (2 if edge < width / 3 else 0)


func _build_bay(v: Dictionary) -> void:
	var r: Rect2i = v.rect
	var fy := r.end.y - 1
	var cx := r.get_center().x
	var span := r.size.x
	var shell := Rect2i(r.position - Vector2i.ONE, r.size + Vector2i(2, 5))
	gen._mark_no_feature(shell)
	# Backfill only the rock inside our claim. A stepped or vaulted
	# ceiling follows the occupied rooms.
	gen._fill(shell, Cell.SOFT)
	for dx in span:
		var x := r.position.x + dx
		var top := r.position.y + _rise(v, dx, span, r.size.y)
		_put(Vector2i(x, top - 1), Cell.ALLOY)
		for y in range(top, fy + 1):
			_put(Vector2i(x, y), Cell.AIR)
		_put(Vector2i(x, fy + 1), Cell.ALLOY, FIXED)
		_route(Vector2i(x, fy))
	for c: Vector2i in v.ports.values():
		for dy in range(-2, 1):
			_put(c + Vector2i(0, dy), Cell.AIR)
		_put(c + Vector2i.DOWN, Cell.ALLOY, FIXED)
		_route(c)
	# Two upper side rooms face a tall nave. A broken side ends in a
	# drillable seal with a buried mineral seam and a supply cache.
	var wing := clampi(span / 4, 7, 10)
	var seal_side := -1 if rng.randi_range(0, 1) == 0 else 1
	var secret: bool = v.kind in ["lab", "archive", "temple"] or v.damaged
	v.rooms.append({"role": "nave", "rect": Rect2i(r.position.x + wing, r.position.y + 3, span - wing * 2, r.size.y - 3)})
	for side in [-1, 1]:
		var outer := r.position.x if side < 0 else r.end.x - 1
		var inner: int = outer - side * (wing - 1)
		var deck := fy - (4 if v.kind in ["homes", "lab"] else 5)
		var ladder: int = inner - side
		var hidden: bool = secret and side == seal_side
		var end := mini(outer, inner)
		for x in range(end, end + wing):
			_put(Vector2i(x, deck + 1), Cell.ALLOY)
			for dy in range(-2, 1):
				_put(Vector2i(x, deck + dy), Cell.AIR)
		for y in range(deck - 1, fy + 1):
			_put(Vector2i(ladder, y), Cell.LADDER)
		var room := Rect2i(end, deck - 2, wing, 3)
		v.rooms.append({"role": "reliquary" if hidden else "gallery", "rect": room, "port": Vector2i(inner, deck), "ladder": Vector2i(ladder, fy)})
		if hidden:
			# Close the roof over the gallery. Its entrance is the cracked
			# vertical panel facing the ladder, even under high arches.
			for x in range(end, end + wing):
				_put(Vector2i(x, deck - 3), Cell.ALLOY)
			for dy in range(-2, 1):
				_put(Vector2i(inner, deck + dy), Cell.CRACKED, SAFE, int(v.ore) if dy == 0 else 0)
			v["seal"] = Vector2i(inner, deck)
			v["cache"] = Vector2i(inner + side * 4, deck)
			_entity("cache", v.cache, {"charges": Balance.CITY_CACHE_CHARGES, "repair": Balance.CITY_CACHE_REPAIR})
		else:
			# Narrow windows between pillars.
			gen._decor("gallery", Vector2i(end, deck), wing, 3, side < 0, int(v.damaged))
		if v.kind == "homes":
			for k in [2, 5]:
				_put(Vector2i(outer - side * k, deck + 2), Cell.ALLOY)
	if v.pit != "":
		_service_pit(v)
	elif v.kind == "station":
		# Elevated concourse, interrupted where a tram has fallen through.
		var left := r.position.x + wing + 1
		var right := r.end.x - wing - 1
		for x in range(left, right):
			if not v.damaged or absi(cx - x) > 1:
				_put(Vector2i(x, fy - 4), Cell.PLATFORM)
		v.rooms.append({"role": "concourse", "rect": Rect2i(left, fy - 7, right - left, 3)})
	elif v.kind == "temple":
		# Tiered balconies on either side of the unbroken processional aisle.
		for side in [-1, 1]:
			for j in range(3, 7):
				_put(Vector2i(cx + side * j, fy - 1 - j / 3), Cell.PLATFORM)
	elif v.kind == "archive":
		# High reading rooms above each gallery, reached in two short jumps.
		for x in [cx - 6, cx + 3]:
			for j in range(3):
				_put(Vector2i(x + j, fy - 6), Cell.PLATFORM)
			v.rooms.append({"role": "reading loft", "rect": Rect2i(x, fy - 9, 3, 3)})
	elif v.kind == "lab":
		# A sample cradle between the galleries. Only the specimen breaks.
		for x in range(cx - 2, cx + 3):
			_put(Vector2i(x, fy - 3), Cell.PLATFORM)
		_put(Vector2i(cx, fy - 4), Cell.CRACKED, SAFE, Cell.ORE_FOSSIL)
		v.rooms.append({"role": "specimen", "rect": Rect2i(cx - 2, fy - 6, 5, 3)})
	# Silhouettes are recessed into the back wall. A district's emblem
	# is visible above its machinery, clear of valves and pickups.
	var landmark := Vector2i(cx - 3, fy - 3)
	gen._decor(v.feature, landmark, 6, 6, false, int(v.damaged))
	_entity("lamp", Vector2i(cx - 4, fy - 6), {"color": "f3aa61" if v.kind in ["forge", "temple"] else "74dfce"})
	_entity("sign", Vector2i(r.position.x + 2, fy), {"text": v.name})
	if v.kind == "temple":
		# This is a deliberate safe location inside the sanctuary.
		gen.data["first_light_seat"] = Vector2i(cx, fy)
		gen._decor("dais", Vector2i(cx - 2, fy), 5, 3)
	if v.kind == "station":
		_entity("lamp", Vector2i(cx + 4, fy - 2), {"color": "ffbe64"})


func _service_pit(v: Dictionary) -> void:
	var r: Rect2i = v.rect
	var hot: bool = v.pit == "lava"
	var width: int = Balance.CITY_HOT_SPAN if hot else Balance.CITY_WET_SPAN
	var x0 := r.get_center().x - width / 2
	var floor_y := r.end.y
	var pit := Rect2i(x0, floor_y + 1, width, 1 if hot else 2)
	var deck: Array[Vector2i] = []
	for x in range(x0, pit.end.x):
		g.set_flag(x, floor_y, Cell.F_PROTECTED, false)
		_put(Vector2i(x, floor_y), Cell.AIR)
		deck.append(Vector2i(x, floor_y))
		for y in range(pit.position.y, pit.end.y):
			_put(Vector2i(x, y), Cell.AIR)
			v.basin.append(Vector2i(x, y))
			if hot:
				g.set_lava(x, y, Balance.LAVA_MAX)
			else:
				g.set_water(x, y, Balance.WATER_MAX)
		_put(Vector2i(x, pit.end.y), Cell.ALLOY, FIXED)
		# A broken inspection walk can be jumped even without the bridge.
		if x != x0 + width / 2:
			_put(Vector2i(x, floor_y - 3), Cell.PLATFORM, FIXED)
	for x in [x0 - 1, pit.end.x]:
		for y in range(floor_y, pit.end.y + 1):
			_put(Vector2i(x, y), Cell.ALLOY, FIXED)
	var spec := {"kind": "lava_pit" if hot else "cooling_basin", "rect": pit, "cells": pit.get_area(),
		"volume": pit.get_area() * (Balance.LAVA_MAX if hot else Balance.WATER_MAX)}
	var features: Array = gen.data.lava_features if hot else gen.data.water_features
	features.append(spec)
	if hot:
		gen.data.landmarks.append({"kind": "lava_pit", "rect": pit})
	var controls := [Vector2i(x0 - 2, floor_y - 1), Vector2i(pit.end.x + 1, floor_y - 1)]
	for c: Vector2i in controls:
		_entity("bridge_switch", c, {"deck": deck, "hot": hot})
	bridges.append({"id": v.id, "controls": controls, "deck": deck, "pit": pit, "hot": hot})


func _tunnel_ok(c: Vector2i) -> bool:
	return gen.writable(c.x, c.y) and gen.space.kind_at(c) != "chamber"


func _connect(id: String, port: String, shaft_id: String, kind: String) -> void:
	var a: Vector2i = nodes[id].ports[port]
	var shaft: Dictionary = portals[shaft_id]
	var b := Vector2i(shaft.x, a.y)
	var dir := signi(b.x - a.x)
	var gap := absi(a.x - b.x)
	if gap < 3 or a.y < shaft.top or a.y > shaft.bottom:
		errors.append("port " + id + "/" + port)
		return
	shaft.stops.append(a.y)
	nodes[shaft_id].ports[id] = b
	var crack := gap / 2 if kind == "breach" and gap >= 5 else -1
	for i in range(1, gap - 1):
		var c := a + Vector2i(dir * i, 0)
		for dy in range(-2, 2):
			var tc := c + Vector2i(0, dy)
			if not _tunnel_ok(tc):
				errors.append("blocked " + id + " " + str(tc))
				continue
			if dy == 1:
				_put(tc, Cell.ALLOY if kind == "rail" or i % 5 == 0 else Cell.HARD, FIXED)
			elif crack == i:
				_put(tc, Cell.CRACKED)
			else:
				_put(tc, Cell.AIR)
		_route(c)
	if crack >= 0:
		plugs += 1
	if kind == "rail":
		rails.append({"x0": mini(a.x + dir, b.x - dir * 2), "x1": maxi(a.x + dir, b.x - dir * 2) + 1, "y": a.y})
	if gap >= 7:
		var label := ""
		if id == "arrival":
			label = "PLANT" if (shaft_id == "west") == plant_left else "FREIGHT"
		elif id == "plant":
			label = "THERMAL"
		elif id == "gate":
			label = "GATE"
		if label != "":
			_entity("sign", a + Vector2i(dir * (gap - 4), 0), {"text": label})
		if kind == "heat":
			gen._decor("pipes", Vector2i(mini(a.x, b.x) + 2, a.y - 2), gap - 3, 1, false, 1)
	links.append({"from": id, "to": shaft_id, "port": port, "a": a, "b": b, "kind": kind, "plug": crack})


func _build_shaft(s: Dictionary) -> void:
	var x: int = s.x
	# Continuous climbing spine with fixed one-way landings on either side.
	# Side platforms let a climber step off at a floor or stop partway.
	var stops: Array = s.stops
	stops.sort()
	# Detonations can shear even a protected ladder. Divide *each*
	# inter-storey span evenly so every hop stays within a starter jump.
	var steps := {s.top + 1: true}
	var last: int = s.top
	for stop: int in stops:
		var gap := stop - last
		var count := ceili(float(gap) / Balance.CITY_RUNG_GAP)
		for j in range(1, count + 1):
			steps[last + roundi(float(gap * j) / count) + 1] = true
		last = stop
	for y in range(s.top - 2, s.bottom + 2):
		for dx in [-1, 0, 1]:
			var c := Vector2i(x + dx, y)
			if not _tunnel_ok(c):
				errors.append("shaft " + s.id + " " + str(c))
				continue
			if y > s.bottom:
				_put(c, Cell.ALLOY, FIXED)
			elif dx == 0:
				_put(c, Cell.LADDER)
				_route(c)
			elif steps.has(y):
				_put(c, Cell.PLATFORM, FIXED)
			else:
				_put(c, Cell.AIR)
	for y in range(s.top, s.bottom, 12):
		gen._decor("hoist", Vector2i(x - 1, mini(y + 11, s.bottom)), 3, mini(12, s.bottom - y + 1))
