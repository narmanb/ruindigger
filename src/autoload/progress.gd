extends Node
## Persistent meta-progression (credits, upgrades, stats) in user://progress.json.
## Every field is validated on load; anything malformed falls back to defaults.

signal changed

const PATH := "user://progress.json"
const VERSION := 2
const TRACKS := ["drill", "heat", "cargo", "hull", "scaffold"]

var credits: int = 0
var upgrades: Dictionary = {"drill": 0, "heat": 0, "cargo": 0, "hull": 0}
## Explosives bought and waiting for the next run, by type. A dive takes what
## its two slots use; the rest stays here.
var explosives: Dictionary = {}
var demo: Dictionary = {}          # Demolitions upgrade levels: capacity, power, radius
var slots: Array = Balance.EXPLOSIVE_DEFAULT.duplicate()   # [main, backup]; "" = empty
var missions_done: Array = []      # ids of the missions you have completed
## Demo charges waiting for the next run (kept as a shortcut to explosives).
var charges: int:
	get:
		return int(explosives.get("charge", 0))
	set(v):
		explosives["charge"] = v
var stats: Dictionary = {}
var hints_seen: Array = []         # contextual hints already shown (once per save)
var codex: Array = []              # unlocked codex pages, "cat:id"
var mission_best: Dictionary = {}  # mission id -> fastest completion, seconds
var tutorial_done: bool = false
var visitors: Array = []          # freed captives on their way back: {look, dives}
var path: String = PATH


func _ready() -> void:
	load_progress()


func default_stats() -> Dictionary:
	return {"runs": 0, "extractions": 0, "deaths": 0, "relics": 0, "best_depth": 0, "lifetime_credits": 0,
		"kills": 0, "terrain_kills": 0, "ore_mined": 0, "best_haul": 0, "ladders_built": 0, "explosives_used": 0,
		"longest_run": 0, "most_kills": 0, "visitors": 0}


func reset() -> void:
	credits = 0
	upgrades = {"drill": 0, "heat": 0, "cargo": 0, "hull": 0}
	explosives = {}
	demo = {}
	missions_done = []
	slots = Balance.EXPLOSIVE_DEFAULT.duplicate()
	stats = default_stats()
	hints_seen = []
	codex = []
	mission_best = {}
	tutorial_done = false
	visitors = []


func level(track: String) -> int:
	return int(upgrades.get(track, 0))


func next_cost(track: String) -> int:
	var lv := level(track)
	var costs: Array = Balance.UPGRADES[track]["costs"]
	if lv >= costs.size():
		return -1
	return int(costs[lv])


func can_buy(track: String) -> bool:
	var c := next_cost(track)
	return c >= 0 and credits >= c


func buy(track: String) -> bool:
	if not can_buy(track):
		return false
	credits -= next_cost(track)
	upgrades[track] = level(track) + 1
	save_progress()
	changed.emit()
	return true


# --- explosives (Demolitions counter) ---------------------------------------
func demo_level(track: String) -> int:
	return int(demo.get(track, 0))


func demo_cost(track: String) -> int:
	var costs: Array = Balance.DEMO_UPGRADES[track]["costs"]
	var lv := demo_level(track)
	return int(costs[lv]) if lv < costs.size() else -1


func buy_demo(track: String) -> bool:
	var c := demo_cost(track)
	if c < 0 or credits < c:
		return false
	credits -= c
	demo[track] = demo_level(track) + 1
	save_progress()
	changed.emit()
	return true


## Most of a type you can hold.
func carry(kind: String) -> int:
	return Balance.explosive_carry(kind, demo_level("capacity"))


## Units of a type the next dive gets for free (the main slot only).
func free_units(kind: String) -> int:
	if kind == "" or slots[0] != kind:
		return 0
	return int(Balance.EXPLOSIVES[kind]["free"])


func stock(kind: String) -> int:
	return int(explosives.get(kind, 0))


## What a dive would start with for a type, if it is in a slot.
func packed(kind: String) -> int:
	return mini(carry(kind), stock(kind) + free_units(kind))


func can_buy_explosive(kind: String) -> bool:
	return Balance.EXPLOSIVES.has(kind) and credits >= int(Balance.EXPLOSIVES[kind]["price"]) and stock(kind) + free_units(kind) < carry(kind)


func buy_explosive(kind: String) -> bool:
	if not can_buy_explosive(kind):
		return false
	credits -= int(Balance.EXPLOSIVES[kind]["price"])
	explosives[kind] = stock(kind) + 1
	save_progress()
	changed.emit()
	return true


func buy_charge() -> bool:
	return buy_explosive("charge")


## Put a type in a slot (0 main, 1 backup; "" empties the backup). A type can
## only sit in one slot: picking the other slot's type swaps the two.
func set_slot(i: int, kind: String) -> bool:
	if i < 0 or i > 1 or (kind != "" and not Balance.EXPLOSIVES.has(kind)) or (i == 0 and kind == ""):
		return false
	var other := 1 - i
	if kind != "" and slots[other] == kind:
		slots[other] = slots[i]
	slots[i] = kind
	save_progress()
	changed.emit()
	return true


# --- missions ------------------------------------------------------------------
func mission_done(id: String) -> bool:
	return missions_done.has(id)


## Upgrade levels bought in total (the outpost terminal and Demolitions).
func upgrade_total() -> int:
	var n := 0
	for t in TRACKS:
		n += level(t)
	for t in Balance.DEMO_TRACKS:
		n += demo_level(t)
	return n


## What a mission still needs before it opens, as short lines for the
## terminal. Empty when it is available.
func mission_locks(id: String) -> Array:
	var out: Array = []
	var needs: Dictionary = Balance.mission(id).get("needs", {})
	for other: String in needs.get("after", []):
		if not mission_done(other):
			out.append("Complete %s" % String(Balance.mission(other).get("name", other)))
	var depth := int(needs.get("depth", 0))
	if depth > 0 and int(stats.get("best_depth", 0)) < depth:
		out.append("Reach %d m on a contract dive (best: %d m)" % [depth, int(stats.get("best_depth", 0))])
	var ups := int(needs.get("upgrades", 0))
	if ups > 0 and upgrade_total() < ups:
		out.append("Buy %d upgrade levels (have %d)" % [ups, upgrade_total()])
	return out


func mission_open(id: String) -> bool:
	return not Balance.mission(id).is_empty() and mission_locks(id).is_empty()


func complete_mission(id: String) -> bool:
	if Balance.mission(id).is_empty() or missions_done.has(id):
		return false
	missions_done.append(id)
	save_progress()
	changed.emit()
	return true


# --- hints, codex, records ------------------------------------------------------
func seen_hint(id: String) -> bool:
	return hints_seen.has(id)


## Marks a hint as shown. Returns false if it already was.
func mark_hint(id: String) -> bool:
	if hints_seen.has(id):
		return false
	hints_seen.append(id)
	save_progress()
	return true


func reset_hints() -> void:
	hints_seen.clear()
	save_progress()


func has_entry(key: String) -> bool:
	return codex.has(key)


## Opens a codex page. Returns true only the first time.
func unlock(key: String) -> bool:
	if codex.has(key) or not CodexData.is_key(key):
		return false
	codex.append(key)
	save_progress()
	changed.emit()
	return true


func add_stat(key: String, n: int = 1) -> void:
	stats[key] = int(stats.get(key, 0)) + n


func record_max(key: String, v: int) -> bool:
	if v <= int(stats.get(key, 0)):
		return false
	stats[key] = v
	return true


## Keeps the fastest time for a mission. Returns true on a new best.
func record_mission_time(id: String, seconds: float) -> bool:
	var s := int(ceil(seconds))
	if mission_best.has(id) and int(mission_best[id]) <= s:
		return false
	mission_best[id] = s
	return true


func charges_max() -> int:
	return carry("charge")


func add_credits(n: int) -> void:
	credits = maxi(0, credits + n)
	stats["lifetime_credits"] = int(stats.get("lifetime_credits", 0)) + maxi(n, 0)
	changed.emit()


func to_dict() -> Dictionary:
	return {"version": VERSION, "credits": credits, "upgrades": upgrades.duplicate(),
		"explosives": explosives.duplicate(), "demo": demo.duplicate(), "slots": slots.duplicate(),
		"missions_done": missions_done.duplicate(),
		"stats": stats.duplicate(), "hints_seen": hints_seen.duplicate(), "codex": codex.duplicate(),
		"mission_best": mission_best.duplicate(), "tutorial_done": tutorial_done,
		"visitors": visitors.duplicate(true)}


func from_dict(d: Variant) -> void:
	reset()
	if typeof(d) != TYPE_DICTIONARY:
		return
	credits = _int(d.get("credits"), 0, 0, 9999999)
	tutorial_done = d.get("tutorial_done") == true
	var up: Variant = d.get("upgrades")
	if typeof(up) == TYPE_DICTIONARY:
		for t in TRACKS:
			var maxlv: int = Balance.UPGRADES[t]["costs"].size()
			upgrades[t] = _int(up.get(t), 0, 0, maxlv)
	var md: Variant = d.get("missions_done")
	if typeof(md) == TYPE_ARRAY:
		for id in md:
			if typeof(id) == TYPE_STRING and not Balance.mission(id).is_empty() and not missions_done.has(id):
				missions_done.append(id)
	var dm: Variant = d.get("demo")
	if typeof(dm) == TYPE_DICTIONARY:
		for t in Balance.DEMO_TRACKS:
			demo[t] = _int(dm.get(t), 0, 0, (Balance.DEMO_UPGRADES[t]["costs"] as Array).size())
	var sl: Variant = d.get("slots")
	if typeof(sl) == TYPE_ARRAY and sl.size() == 2 and typeof(sl[0]) == TYPE_STRING and typeof(sl[1]) == TYPE_STRING \
			and Balance.EXPLOSIVES.has(sl[0]) and (sl[1] == "" or Balance.EXPLOSIVES.has(sl[1])) and sl[0] != sl[1]:
		slots = [String(sl[0]), String(sl[1])]
	# saves from before the Demolitions counter (version 1): the Charge Rack
	# becomes BIGGER RACK, packed charges carry over, and the retired STICKY
	# CHARGES upgrade is paid back in credits
	if _int(d.get("version"), 1, 1, 99) < 2:
		if typeof(up) == TYPE_DICTIONARY:
			demo["capacity"] = _int(up.get("charge_rack"), 0, 0, (Balance.DEMO_UPGRADES["capacity"]["costs"] as Array).size())
			if _int(up.get("sticky"), 0, 0, 1) > 0:
				credits += Balance.STICKY_REFUND
		explosives["charge"] = _int(d.get("charges"), 0, 0, carry("charge"))
	var ex: Variant = d.get("explosives")
	if typeof(ex) == TYPE_DICTIONARY:
		for kind: String in Balance.EXPLOSIVES:
			if ex.has(kind):
				explosives[kind] = _int(ex.get(kind), 0, 0, carry(kind))
	var st: Variant = d.get("stats")
	if typeof(st) == TYPE_DICTIONARY:
		for k in stats.keys():
			stats[k] = _int(st.get(k), 0, 0, 999999999)
	var hs: Variant = d.get("hints_seen")
	if typeof(hs) == TYPE_ARRAY:
		for id in hs:
			if typeof(id) == TYPE_STRING and CodexData.HINTS.has(id) and not hints_seen.has(id):
				hints_seen.append(id)
	var cx: Variant = d.get("codex")
	if typeof(cx) == TYPE_ARRAY:
		for key in cx:
			if typeof(key) == TYPE_STRING and CodexData.is_key(key) and not codex.has(key):
				codex.append(key)
	var mb: Variant = d.get("mission_best")
	if typeof(mb) == TYPE_DICTIONARY:
		for id in mb:
			if typeof(id) == TYPE_STRING and not Balance.mission(id).is_empty():
				mission_best[id] = _int(mb[id], 0, 1, 999999)
	var vs: Variant = d.get("visitors")
	if typeof(vs) == TYPE_ARRAY:
		for v: Variant in vs:
			if typeof(v) == TYPE_DICTIONARY and visitors.size() < Balance.RESCUE_RETURN_MAX:
				visitors.append({"look": _int(v.get("look"), 0, 0, 2147483647), "dives": _int(v.get("dives"), 0, 0, 99)})


## A dive ended: visitors already on their way get one dive closer, then the
## captives freed on this dive (their look seeds) set off.
func advance_visitors(freed: Array) -> void:
	for v: Dictionary in visitors:
		v["dives"] = maxi(0, int(v["dives"]) - 1)
	for look: Variant in freed:
		if visitors.size() < Balance.RESCUE_RETURN_MAX:
			visitors.append({"look": absi(int(look)), "dives": Balance.RESCUE_RETURN_DIVES})


## The first freed captive waiting at the outpost, or {}.
func visitor_here() -> Dictionary:
	for v: Dictionary in visitors:
		if int(v["dives"]) <= 0:
			return v
	return {}


## What a visitor brings, decided by its look: {credits} or {kind, units}.
## Explosives fall back to credits when there is no room in the rack.
func visitor_gift(v: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(v["look"]) ^ 0x6769
	var cr := rng.randi_range(int(Balance.RESCUE_RETURN_CREDITS[0]), int(Balance.RESCUE_RETURN_CREDITS[1]))
	if rng.randf() < Balance.RESCUE_RETURN_EXPLOSIVE:
		var kinds: Array = Balance.RESCUE_RETURN_UNITS.keys()
		var kind: String = kinds[rng.randi_range(0, kinds.size() - 1)]
		var room := carry(kind) - stock(kind)
		if room > 0:
			return {"kind": kind, "units": mini(room, int(Balance.RESCUE_RETURN_UNITS[kind]))}
	return {"credits": cr}


## Hand over a waiting visitor's gift (once). Returns the gift, or {}.
func greet_visitor() -> Dictionary:
	var v := visitor_here()
	if v.is_empty():
		return {}
	var gift := visitor_gift(v)
	visitors.erase(v)
	if gift.has("credits"):
		add_credits(int(gift["credits"]))
	else:
		explosives[gift["kind"]] = stock(gift["kind"]) + int(gift["units"])
	add_stat("visitors")
	save_progress()
	changed.emit()
	return gift


func _int(v: Variant, def: int, lo: int, hi: int) -> int:
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		var f := float(v)
		if is_nan(f) or is_inf(f):
			return def
		return clampi(int(f), lo, hi)
	return def


# Practice owns temporary values until the scene is gone. Preserve the exact
# in-memory profile, including unsaved changes, without creating a second save.
var _before_practice := {}


func begin_practice() -> void:
	_before_practice = to_dict()
	reset()
	tutorial_done = true


func end_practice() -> void:
	for key in _before_practice:
		if key != "version":
			set(key, _before_practice[key])
	_before_practice.clear()


func save_progress() -> void:
	if not _before_practice.is_empty():
		return
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		push_warning("Progress: cannot write save")
		return
	f.store_string(JSON.stringify(to_dict(), "\t"))
	f.close()
	# atomic-ish replace so a crash mid-write never corrupts the real file
	var dir := DirAccess.open("user://")
	if dir:
		if FileAccess.file_exists(path):
			dir.remove(path.get_file())
		dir.rename((path + ".tmp").get_file(), path.get_file())


func load_progress() -> void:
	reset()
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text()
	f.close()
	var j := JSON.new()
	if j.parse(txt) != OK:
		push_warning("Progress: save file unreadable, using defaults")
		return
	from_dict(j.data)
