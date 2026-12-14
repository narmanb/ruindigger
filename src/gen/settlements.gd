class_name Settlements
extends RefCounted
## Read access to generated settlement sites for every consumer (art, travel,
## collectibles, discovery, audits). V6 stores one neutral site under
## `settlement`; V7 stores a list under `settlements`. Never mutates the data,
## so V6 replay fingerprints stay byte-identical.


static func sites(d: Dictionary) -> Array:
	if d.has("settlements"):
		return d.settlements
	if d.has("settlement"):
		return [d.settlement]
	return []


static func bounds(d: Dictionary) -> Array:
	var boxes := []
	for site: Dictionary in sites(d):
		boxes.append(site.bounds)
	return boxes


static func faction(site: Dictionary) -> String:
	return String(site.get("faction", ""))


static func label(site: Dictionary) -> String:
	return String(Balance.SETTLEMENT_NAMES.get(faction(site), "SETTLEMENT"))


## True when the entrance is on the room's left side.
static func gate_left(site: Dictionary) -> bool:
	var room: Rect2i = site.rect
	var mouth: Vector2i = site.mouth
	return mouth.x < room.position.x


## Open entrance columns inside the room, outermost first.
static func gate_cols(site: Dictionary) -> Array[int]:
	var room: Rect2i = site.rect
	var out: Array[int] = []
	for i in Balance.SETTLEMENT_GATE_W:
		out.append(room.position.x + i if gate_left(site) else room.end.x - 1 - i)
	return out


## Cells that count as inside a village: the open rows, minus the entrance
## columns (standing in the gateway is not yet trespassing).
static func territory(site: Dictionary) -> Rect2i:
	var room: Rect2i = site.rect
	var r := Rect2i(room.position.x, room.position.y + 1, room.size.x - Balance.SETTLEMENT_GATE_W, room.size.y - 2)
	if gate_left(site):
		r.position.x += Balance.SETTLEMENT_GATE_W
	return r


## Inner end of a room, away from the mouth. Raiders reserve it as a jail bay.
static func jail_rect(room: Rect2i, mouth: Vector2i) -> Rect2i:
	var w := Balance.SETTLEMENT_JAIL_W
	# The carve clears every column of the room, so the bay touches the wall.
	var x := room.end.x - w if mouth.x < room.position.x else room.position.x
	return Rect2i(x, room.position.y + 1, w, room.size.y - 2)


## Seeded row of buildings for one V7 room. Pure: the same inputs always give
## the same plots, so audits can recompute them. Each plot is
## {kind, x (absolute cell column), w (cells), v (variant 0-3)}. Columns at the
## entrance stay open; raiders always end with the jail plot at the inner end.
static func layout(faction: String, room: Rect2i, mouth: Vector2i, seed_value: int) -> Array:
	var spec: Dictionary = Balance.SETTLEMENT_PLOTS[faction]
	var widths: Dictionary = spec.w
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var from_left := mouth.x < room.position.x
	var lo := room.position.x
	var hi := room.end.x
	if from_left:
		lo += Balance.SETTLEMENT_GATE_W
	else:
		hi -= Balance.SETTLEMENT_GATE_W
	var plots := []
	if faction == "raiders":
		var jail := jail_rect(room, mouth)
		plots.append({"kind": "jail", "x": jail.position.x, "w": jail.size.x, "v": 0})
		if from_left:
			hi = jail.position.x - 1
		else:
			lo = jail.end.x + 1
	var span := hi - lo
	var kinds: Array = spec.need.duplicate()
	var used := 0
	for k: String in kinds:
		used += int(widths[k]) + 1
	# Optional buildings while they fit, one cell of alley between each.
	while true:
		var room_left := span - used   # columns left after one more alley
		var bag := []
		var total := 0
		for k: String in spec.odds:
			if int(widths[k]) > room_left or (k in spec.once and k in kinds):
				continue
			bag.append(k)
			total += int(spec.odds[k])
		if bag.is_empty():
			break
		var roll := rng.randi_range(1, total)
		for k: String in bag:
			roll -= int(spec.odds[k])
			if roll <= 0:
				kinds.append(k)
				used += int(widths[k]) + 1
				break
	# Shuffle the street order, then spread spare columns as wider alleys.
	for i in range(kinds.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: String = kinds[i]
		kinds[i] = kinds[j]
		kinds[j] = tmp
	var spare := span - used + 1
	var gaps := []
	for i in kinds.size():
		gaps.append(1 if i > 0 else 0)
	while spare > 0 and not gaps.is_empty():
		gaps[rng.randi_range(0, gaps.size() - 1)] += 1
		spare -= 1
	var x := lo
	for i in kinds.size():
		x += int(gaps[i])
		var w := int(widths[kinds[i]])
		plots.append({"kind": kinds[i], "x": x, "w": w, "v": rng.randi_range(0, 3)})
		x += w
	plots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.x < b.x)
	return plots
