class_name Garrisons
extends Node2D
## Guards of the hostile villages in one dive (chunk F1: lizardfolk; F2: mole
## raiders). Per-faction tuning is Balance.GUARD_TUNING.
## Built once when the mine scene is built, from the generated villages, so
## leaving and coming back never duplicates anyone; killed guards stay dead.
## Each guard's rng is seeded from (seed, village, guard): generation streams
## are untouched.
##
## Per village:
##  - territory: the open rows of the room minus the entrance columns.
##    Stepping in provokes the whole village.
##  - warn zone: up to LIZARD_WARN cells outside it. Guards face you and hiss.
##  - leash: LIZARD_LEASH cells past the room. Guards chase only inside it,
##    and calm down once you have been beyond it for LIZARD_CALM seconds.
##  - safe zones: LIZARD_SAFE_R cells around the arrival deck, every lift and
##    the relay. Guards never step into them and posts are never placed there.
## Raider camps differ (F2): any raider that sees you in the watch zone rouses
## the whole camp (no hiss first), the leash is longer, crews dig through soft
## ground, and they never enter another village.
## Relationship state is local to the run.

var mine: Node
var guards: Array[Lizardfolk] = []
var safe_points: Array[Vector2i] = []
var _v := {}              # village index -> state Dictionary
var _rooms: Array[Rect2i] = []   # every village room, by index


func build(m: Node) -> void:
	mine = m
	if mine.stage != "mine":
		return
	var d: Dictionary = mine.data
	safe_points = safe_points_of(d)
	var sites := Settlements.sites(d)
	for v in sites.size():
		var site: Dictionary = sites[v]
		var f := Settlements.faction(site)
		if Balance.GUARD_TUNING.has(f) and site.has("plots") and Factions.hostile(f, "player"):
			_garrison(v, site, f)
	for v in sites.size():
		_rooms.append(sites[v].rect)


## Arrival deck, main lift, relay and wing-gate lifts.
static func safe_points_of(d: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for key in ["spawn", "lift", "relay"]:
		if d.has(key) and d[key] is Vector2i:
			out.append(d[key])
	for gate: Dictionary in d.get("gates", []):
		if gate.has("lift"):
			out.append(gate.lift)
	return out


static func is_safe(points: Array[Vector2i], c: Vector2i) -> bool:
	for p in points:
		if Vector2(c - p).length() <= Balance.LIZARD_SAFE_R:
			return false
	return true


## Guard post columns for hostile village `v`. Pure: the same data always
## gives the same posts, so audits can recompute them without a live mine.
## Raiders never stand in the jail bay (chunk G).
static func posts_for(d: Dictionary, v: int, site: Dictionary) -> Array[int]:
	var faction := Settlements.faction(site)
	var tune: Dictionary = Balance.GUARD_TUNING[faction]
	var points := safe_points_of(d)
	var floor_y: int = site.mouth.y
	var gates := Settlements.gate_cols(site)
	var inner_gate: int = gates[gates.size() - 1]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(d.seed), v, faction])
	var cands: Array[int] = []
	for p: Dictionary in site.plots:
		if String(p.get("kind", "")) == "jail":
			continue
		var cx := int(p.x) + int(p.w) / 2
		if absi(cx - inner_gate) < Balance.LIZARD_GATE_CLEAR:
			# Too close to the entrance: stand a little further in instead.
			cx = inner_gate + (Balance.LIZARD_GATE_CLEAR if Settlements.gate_left(site) else -Balance.LIZARD_GATE_CLEAR)
		if cx in cands:
			continue
		if is_safe(points, Vector2i(cx, floor_y)):
			cands.append(cx)
	for i in range(cands.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := cands[i]
		cands[i] = cands[j]
		cands[j] = tmp
	var want := clampi((site.plots.size() + 2) / 2, int(tune.crew_min), int(tune.crew_max))
	var posts: Array[int] = []
	for cx in cands:
		if posts.size() >= want:
			break
		var spaced := true
		for other in posts:
			spaced = spaced and absi(other - cx) >= 2
		if spaced:
			posts.append(cx)
	if posts.size() < int(tune.crew_min):
		_fill_posts(d, site, posts, int(tune.crew_min), points, rng)
	posts.sort()
	return posts


## Too few plots for the minimum crew (small raider camps): add posts on open
## street floor, clear of the entrance and the jail bay, two columns apart.
static func _fill_posts(d: Dictionary, site: Dictionary, posts: Array[int], want: int, points: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	var g: TerrainGrid = d.grid
	var floor_y: int = site.mouth.y
	var gates := Settlements.gate_cols(site)
	var inner_gate: int = gates[gates.size() - 1]
	var terr := Settlements.territory(site)
	var jail: Rect2i = site.get("jail", Rect2i())
	var free: Array[int] = []
	for x in range(terr.position.x, terr.end.x):
		if absi(x - inner_gate) < Balance.LIZARD_GATE_CLEAR or (jail.has_area() and x >= jail.position.x and x < jail.end.x):
			continue
		if g.is_solid(x, floor_y) or g.is_solid(x, floor_y - 1) or not g.is_solid(x, floor_y + 1):
			continue
		if is_safe(points, Vector2i(x, floor_y)):
			free.append(x)
	for i in range(free.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := free[i]
		free[i] = free[j]
		free[j] = tmp
	for x in free:
		if posts.size() >= want:
			return
		var spaced := true
		for other in posts:
			spaced = spaced and absi(other - x) >= 2
		if spaced:
			posts.append(x)


func _garrison(v: int, site: Dictionary, faction: String) -> void:
	var tune: Dictionary = Balance.GUARD_TUNING[faction]
	var room: Rect2i = site.rect
	var floor_y: int = site.mouth.y
	var gates := Settlements.gate_cols(site)
	var inner_gate: int = gates[gates.size() - 1]
	var st := {
		"site": site, "floor": floor_y, "guards": [], "faction": faction, "tune": tune,
		"aggro": false, "warned": false, "calm_t": 0.0, "hiss_cd": 0.0,
		"territory": Settlements.territory(site),
		"warn": room.grow_individual(int(tune.warn), 2, int(tune.warn), 2),
		"leash": room.grow_individual(int(tune.leash), int(tune.leash_y), int(tune.leash), int(tune.leash_y)),
		"band": Vector2((room.position.x - int(tune.leash)) * Balance.CELL, (room.end.x + int(tune.leash)) * Balance.CELL),
	}
	_v[v] = st
	var posts := posts_for(mine.data, v, site)
	for i in posts.size():
		var g: Lizardfolk = Raider.new() if faction == "raiders" else Lizardfolk.new()
		g.setup(mine, self, v, Vector2i(posts[i], floor_y), inner_gate, hash([int(mine.data.seed), v, i, "guard"]))
		g.name = ("Raider%d_%d" if faction == "raiders" else "Lizardfolk%d_%d") % [v, i]
		g.add_to_group(faction)
		mine.entity_root.add_child(g)
		mine.enemies.append(g)
		guards.append(g)
		st.guards.append(g)


## Far enough from every arrival deck, lift and the relay.
func safe_cell(c: Vector2i) -> bool:
	return is_safe(safe_points, c)


func villages() -> Array:
	return _v.keys()


func of_village(v: int) -> Array[Lizardfolk]:
	var out: Array[Lizardfolk] = []
	if _v.has(v):
		for g in _v[v].guards:
			if is_instance_valid(g) and (g as Lizardfolk).state != Lizardfolk.S.DEAD:
				out.append(g as Lizardfolk)
	return out


func aggro(v: int) -> bool:
	return _v.has(v) and bool(_v[v].aggro)


func warned(v: int) -> bool:
	return _v.has(v) and bool(_v[v].warned)


func floor_row(v: int) -> int:
	return int(_v[v].floor)


func territory(v: int) -> Rect2i:
	return _v[v].territory


func leash(v: int) -> Rect2i:
	return _v[v].leash


func faction_of(v: int) -> String:
	return String(_v[v].faction) if _v.has(v) else ""


## May a guard of village `v` stand with its body centre at `p`?
func allowed(v: int, p: Vector2) -> bool:
	var band: Vector2 = _v[v].band
	if p.x < band.x or p.x > band.y:
		return false
	var c: Vector2i = mine.grid.world_to_cell(p + Vector2(0, Lizardfolk.HALF.y - 1.0))
	if _v[v].faction == "raiders" and not cell_ok(v, c):
		return false
	return safe_cell(c)


## Raiders roam (and dig) only inside their leash and never into another
## village or a safe zone.
func cell_ok(v: int, c: Vector2i) -> bool:
	if not leash(v).has_point(c) or not safe_cell(c):
		return false
	for i in _rooms.size():
		if i != v and _rooms[i].grow(1).has_point(c):
			return false
	return true


## Is another guard of the same village standing just ahead of `g`?
func friend_ahead(g: Lizardfolk, dir: int) -> bool:
	for o in of_village(g.village):
		if o == g:
			continue
		var ahead := (o.global_position.x - g.global_position.x) * dir
		if ahead > 0.0 and ahead <= Lizardfolk.HALF.x * 2.0 + 2.0 and absf(o.global_position.y - g.global_position.y) < 8.0:
			return true
	return false


func _player_cell() -> Vector2i:
	var pl: Player = mine.player
	return pl.feet_cell() if pl else Vector2i(-999, -999)


func _player_near(v: int) -> bool:
	var pl: Player = mine.player
	if pl == null or pl.dead:
		return false
	var c := pl.feet_cell()
	return leash(v).has_point(c) and safe_cell(c)


## The whole village turns on you.
func provoke(v: int) -> void:
	var st: Dictionary = _v[v]
	st.calm_t = 0.0
	if st.aggro:
		return
	st.aggro = true
	st.warned = false
	var crew := of_village(v)
	if not crew.is_empty():
		var caller: Lizardfolk = crew[0]
		if st.has("spotter") and is_instance_valid(st.spotter):
			caller = st.spotter
		caller.shout()
		Audio.play_at("crawler_alert", caller.global_position, 0.0, 0.0, 0.0)
	if mine.has_method("tell_once"):
		if st.faction == "raiders":
			mine.tell_once("raider_fight", "RAIDERS - one sees you, they all come. They dig through soft ground. Watch for the raised club.")
		else:
			mine.tell_once("lizardfolk_fight", "LIZARDFOLK - they jab after drawing back the spear. Step away, then strike.")


## A guard was hurt. Only deliberate harm counts, as with the molefolk: the
## drill, or an explosive blast with the digger close by. Falling rock,
## floating debris, gas, lava, steam and water are nobody's fault.
func hurt(g: Lizardfolk, _from: Vector2) -> void:
	if _v.has(g.village) and g.last_hit in ["drill", "charge"] and _player_near(g.village):
		provoke(g.village)


## Drilling or a blast in their village.
func heard(v: int, pos: Vector2) -> void:
	if not _v.has(v) or aggro(v):
		return
	var c: Vector2i = mine.grid.world_to_cell(pos)
	if territory(v).grow(1).has_point(c) and _player_near(v):
		provoke(v)


func lost(g: Lizardfolk) -> void:
	guards.erase(g)
	if _v.has(g.village):
		_v[g.village].guards.erase(g)


func _physics_process(delta: float) -> void:
	var pl: Player = mine.player if mine else null
	if pl == null or _v.is_empty():
		return
	var c := _player_cell()
	for v: int in _v:
		var st: Dictionary = _v[v]
		st.hiss_cd = maxf(0.0, float(st.hiss_cd) - delta)
		var crew := of_village(v)
		if crew.is_empty():
			st.aggro = false
			st.warned = false
			continue
		if not pl.dead and territory(v).has_point(c):
			provoke(v)
		if st.aggro:
			# The arrival deck, lifts and relay are sanctuary even inside the leash.
			if pl.dead or not leash(v).has_point(c) or not safe_cell(c):
				st.calm_t = float(st.calm_t) + delta
				if st.calm_t >= float(st.tune.calm):
					st.aggro = false
					st.calm_t = 0.0
			else:
				st.calm_t = 0.0
			continue
		var r: Rect2i = st.warn
		st.warned = not pl.dead and r.has_point(c)
		if bool(st.tune.alarm_on_sight):
			# Raiders don't warn: whoever sees you first rouses the whole camp.
			if st.warned and safe_cell(c):
				for g in crew:
					if g._sees(pl):
						st.spotter = g
						provoke(v)
						break
			st.warned = false
			continue
		if st.warned and st.hiss_cd <= 0.0:
			st.hiss_cd = Balance.LIZARD_HISS_CD
			var near: Lizardfolk = crew[0]
			for g in crew:
				if g.global_position.distance_to(pl.global_position) < near.global_position.distance_to(pl.global_position):
					near = g
			near.hiss()
			Audio.play_at("gas_hiss", near.global_position, -8.0, 0.2, 0.0)
			if mine.has_method("tell_once"):
				mine.tell_once("lizardfolk_warn", "LIZARDFOLK - they guard their terraces. Step inside and they attack.")
