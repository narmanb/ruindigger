class_name WorldPlan
extends RefCounted
## Spatial contract for a dive. Decide the graph and its rights of way before
## touching terrain. Only plain descriptors cross the StageJob boundary.
enum Family { SPLIT, SCARP, CROSSINGS }
const NAMES := ["Split galleries", "Fault descent", "Twin crossings"]
var family := Family.SPLIT
var zones: Array = []
var gates: Array[int] = []
var divider := Rect2i()
var crossings: Array[Rect2i] = []
var scarp := Rect2i()
var shortcut_side := 0
var edges: Array = []
var nodes := {}
var voids: Array[Rect2i] = []


# Keep geometry local to the worker so old and new jobs can overlap.
var rects: Array
var chamber_counts: Array
var spore_y: int
var shelf_y: int
var wing_y: int
var vault_y: int
var height: int


func _init(seed_value: int, version: int) -> void:
	var legacy := version == MineGenerator.LEGACY
	var compact := version <= MineGenerator.COMPACT
	rects = Balance.COMPACT_RECTS if compact else Balance.ZONE_RECTS
	chamber_counts = Balance.COMPACT_CHAMBERS if compact else Balance.GEN_CHAMBERS
	spore_y = rects[Balance.Z_SPORE].position.y
	shelf_y = rects[Balance.Z_SPORE].end.y
	wing_y = rects[Balance.Z_AQUEDUCT].position.y
	vault_y = rects[Balance.Z_ENGINE].position.y
	height = rects[Balance.Z_ENGINE].end.y + 6
	var r := RandomNumberGenerator.new()
	r.seed = seed_value ^ 0x776f726c64
	var shift := 0
	gates = [Balance.CORE_X0 + 4, Balance.CORE_X1 - 6]
	if not legacy:
		family = r.randi_range(0, NAMES.size() - 1) as Family
		shift = r.randi_range(-Balance.GEN_DIVIDER_SHIFT, Balance.GEN_DIVIDER_SHIFT)
		if family == Family.SCARP:
			shortcut_side = -1 if r.randi() & 1 else 1
			# An outside fault gives a second way down from the relay. Keep
			# one gallery on the inner side of the landing for the normal fork.
			var x := gates[0] if shortcut_side < 0 else gates[1]
			var top: int = spore_y + 12
			scarp = Rect2i(x, top, 2, shelf_y - top)
		for k in 2:
			var side := k * 2 - 1
			if side != shortcut_side:
				gates[k] -= side * r.randi_range(0, Balance.GEN_GATE_INSET)
	divider = Rect2i(Balance.DIVIDER_X0 + shift, wing_y,
		Balance.DIVIDER_X1 - Balance.DIVIDER_X0, vault_y - wing_y)
	for z in Balance.ZONE_COUNT:
		var rect: Rect2i = rects[z]
		if z == Balance.Z_AQUEDUCT:
			rect.size.x += shift
		elif z == Balance.Z_CRYSTAL:
			rect.position.x += shift
			rect.size.x -= shift
		zones.append({"id": z, "name": Balance.STRATUM_NAMES[z], "rect": rect, "color": Balance.ZONE_COLORS[z]})
	voids = [Rect2i(0, 0, Balance.CORE_X0, wing_y),
		Rect2i(Balance.CORE_X1, 0, Balance.MAP_W - Balance.CORE_X1, wing_y),
		Rect2i(Balance.CORE_X0, shelf_y, Balance.CORE_X1 - Balance.CORE_X0, wing_y - shelf_y)]
	var y := divider.position.y
	if family == Family.CROSSINGS:
		var rows := Balance.COMPACT_CROSSINGS if compact else Balance.GEN_CROSSING_ROWS
		for offset in rows:
			var row := wing_y + int(offset) + r.randi_range(-2, 2)
			var reach := r.randi_range(8, 12)
			crossings.append(Rect2i(divider.position.x - reach, row, divider.size.x + reach * 2, 3))
			voids.append(Rect2i(divider.position.x, y, divider.size.x, row - y))
			y = row + 3
	voids.append(Rect2i(divider.position.x, y, divider.size.x, divider.end.y - y))
	if not legacy:
		_graph()


func reserve(space: GenSpace) -> void:
	for i in voids.size():
		space.claim(voids[i], "void", ["flank_w", "flank_e", "shelf", "divider"][mini(3, i)])
	for cut in crossings:
		space.claim(cut, "passage")
	if shortcut_side:
		space.claim(scarp, "anchor", "fault")


func zone_at(x: int, y: int) -> int:
	if y < divider.position.y or y >= divider.end.y:
		return Balance.zone_of(x, y, rects)
	if x < 2 or x >= Balance.MAP_W - 2:
		return -1
	if x < divider.position.x:
		return Balance.Z_AQUEDUCT
	if x >= divider.end.x:
		return Balance.Z_CRYSTAL
	for cut in crossings:
		if cut.has_point(Vector2i(x, y)):
			return Balance.Z_AQUEDUCT if x < divider.get_center().x else Balance.Z_CRYSTAL
	return -1


func _edge(a: String, b: String, kind: String, side := 0) -> void:
	edges.append({"a": a, "b": b, "kind": kind, "side": side})


func _graph() -> void:
	_edge("surface", "relay", "trunk")
	_edge("relay", "fork", "trunk")
	for side in [-1, 1]:
		var key := "west" if side < 0 else "east"
		_edge("fork", key, "fork")
		_edge(key, key + "_lift", "gate", side)
		if side == shortcut_side:
			_edge("relay", "lip", "access")
			_edge("lip", key, "fault", side)
		var prev := key + "_lift"
		for k in crossings.size():
			var stop := key + str(k)
			_edge(prev, stop, "wing", side)
			prev = stop
		_edge(prev, "door", "wing", side)
	for k in crossings.size():
		_edge("west" + str(k), "east" + str(k), "crossing")
	_edge("door", "relic", "vault")


func mouth(cut: Rect2i, side: int) -> Vector2i:
	return Vector2i(cut.position.x if side < 0 else cut.end.x - 2, cut.end.y - 1)


func bind(data: Dictionary) -> void:
	nodes = {"surface": data.lift, "relay": data.relay, "fork": data.trunk_end,
		"door": data.door_outside, "relic": data.relic}
	if shortcut_side:
		nodes.lip = scarp.position
	for gate in data.gates:
		var key := "west" if gate.side < 0 else "east"
		nodes[key] = gate.top
		nodes[key + "_lift"] = gate.lift
		for k in crossings.size():
			nodes[key + str(k)] = mouth(crossings[k], gate.side)
	data.world_plan = {"version": data.version, "family": family, "name": NAMES[family],
		"regions": zones, "divider": divider, "voids": voids, "fault": scarp,
		"crossings": crossings, "nodes": nodes, "edges": edges}


## Verify both directions on final cells. No compulsory swims or gas. Only
## the vault edge can use the open door. DigCheck's priced full-map searches
## separately enforce the starting-gear time budgets.
func audit(dc: DigCheck, data: Dictionary, reach: PackedFloat32Array, escape: PackedByteArray) -> bool:
	var g := dc.g
	var original := dc.kind.duplicate()
	for i in g.mat.size():
		if g.water[i] or g.mat[i] == Cell.GAS:
			dc.kind[i] = DigCheck.BLOCKED
	for p in data.door_cells:
		dc.kind[g.idx(p.x, p.y)] = DigCheck.BLOCKED
	var errors: Array = []
	for e in edges:
		var a: Vector2i = nodes[e.a]
		var b: Vector2i = nodes[e.b]
		var bounds := Rect2i(0, 0, g.w, shelf_y)
		var exclude := Rect2i()
		match e.kind:
			"gate":
				bounds = Rect2i(a.x - 8, a.y - 3, 17, b.y - a.y + 4)
			"wing":
				bounds = Rect2i(0, divider.position.y, g.w, g.h - divider.position.y)
				exclude = Rect2i(divider.position.x, divider.position.y, g.w - divider.position.x, divider.size.y) if e.side < 0 else Rect2i(0, divider.position.y, divider.end.x, divider.size.y)
			"crossing":
				bounds = Rect2i(a.x, a.y, b.x - a.x + 1, 1)
			"access":
				bounds.size.y = b.y + 8
			"fault":
				bounds = scarp.grow_individual(2, 2, 2, 0)
			"fork", "trunk":
				if shortcut_side:
					exclude = scarp.grow_individual(0, -5, 0, -5)
			"vault":
				for p in data.door_cells:
					dc.kind[g.idx(p.x, p.y)] = DigCheck.OPEN
				bounds = (data.relic_room as Rect2i).grow(1)
		e.down = dc.connected(a, b, bounds, exclude)
		e.up = dc.connected(b, a, bounds, exclude)
		if not e.down or not e.up:
			errors.append("%s-%s %s/%s" % [e.a, e.b, e.down, e.up])
	dc.kind = original
	# Landmarks are optional discoveries, some submerged. Record feet cells
	# inside each footprint with a proven path from spawn and back to the lift.
	var discoveries: Array = []
	for lm in data.landmarks:
		var r: Rect2i = lm.rect
		var p := Vector2i(-1, -1)
		var best := DigCheck.UNREACHED
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var i := y * g.w + x
				if reach[i] < best and escape[i] and dc.kind[i] == DigCheck.OPEN:
					best = reach[i]
					p = Vector2i(x, y)
		if p.x < 0:
			errors.append(lm.kind)
		else:
			discoveries.append({"kind": lm.kind, "cell": p, "region": g.get_stratum(p.x, p.y), "seconds": best})
	data.world_plan.discoveries = discoveries
	data.world_plan.errors = errors
	return errors.is_empty()
