extends RefCounted
## Chunk F2: mole raiders. A static audit of camp crews over many seeds, the
## faction table, then the live mine with the real player controller.
const Travel := preload("res://src/world/area_jump.gd")

const AUDIT_SEEDS := 40


static func run(t: Node) -> void:
	_factions(t)
	var seeds := _audit(t)
	t.check(seeds.size() >= 2, "the audit found raider camps to fight in (%s)" % [seeds])
	if seeds.size() >= 1:
		await _camp(t, seeds[0])
	if seeds.size() >= 2:
		await _dig(t, seeds[1])
	await _none(t)


static func _raider_index(d: Dictionary) -> int:
	var sites := Settlements.sites(d)
	for v in sites.size():
		if Settlements.faction(sites[v]) == "raiders":
			return v
	return -1


static func _factions(t: Node) -> void:
	t.section("Faction table")
	t.check(Factions.hostile("raiders", "player") and Factions.hostile("lizardfolk", "player"), "raiders and lizardfolk are hostile to the digger")
	t.check(not Factions.hostile("molefolk", "player"), "molefolk are not")
	var tr: Dictionary = Balance.GUARD_TUNING["raiders"]
	var tl: Dictionary = Balance.GUARD_TUNING["lizardfolk"]
	t.check(bool(tr.alarm_on_sight) and not bool(tl.alarm_on_sight), "raiders raise the alarm on sight; lizardfolk warn first")
	t.check(int(tr.leash) > int(tl.leash) and float(tr.chase) > float(tl.chase), "raiders roam further and chase faster")
	t.check(not (tr.dig as Dictionary).is_empty() and (tl.dig as Dictionary).is_empty(), "only raiders dig")
	t.check(not (tr.dig as Dictionary).has(Cell.HARD), "raiders cannot dig basalt")


## Posts are pure data: recompute them for many seeds. Returns the first
## seeds (Standard Survey contract) with a live camp to test.
static func _audit(t: Node) -> Array[int]:
	t.section("Raider camp crews x%d seeds" % AUDIT_SEEDS)
	var live: Array[int] = []
	var camps := 0
	var counts_ok := true
	var jail_ok := true
	var safe_ok := true
	var repeat_ok := true
	for s in range(1, AUDIT_SEEDS + 1):
		var gen := MineGenerator.new()
		var contract: Dictionary = Balance.CONTRACTS[s % 2 * 2]
		var d := gen.generate(s, contract, MineGenerator.VERSION)
		var points := Garrisons.safe_points_of(d)
		var sites := Settlements.sites(d)
		for v in sites.size():
			var site: Dictionary = sites[v]
			if Settlements.faction(site) != "raiders":
				continue
			camps += 1
			var posts := Garrisons.posts_for(d, v, site)
			repeat_ok = repeat_ok and posts == Garrisons.posts_for(d, v, site)
			if posts.size() < Balance.RAIDER_CREW_MIN or posts.size() > Balance.RAIDER_CREW_MAX:
				counts_ok = false
				t.check(false, "seed %d camp %d has %d raiders" % [s, v, posts.size()])
			var jail: Rect2i = site.get("jail", Rect2i())
			for x in posts:
				var c := Vector2i(x, int(site.mouth.y))
				if jail.has_area() and x >= jail.position.x and x < jail.end.x:
					jail_ok = false
					t.check(false, "seed %d camp %d post %s is in the jail bay" % [s, v, c])
				if not Garrisons.is_safe(points, c):
					safe_ok = false
			if s % 2 == 0 and live.size() < 2 and not (s in live):
				live.append(s)
	t.check(camps >= 6, "the sample has raider camps (%d)" % camps)
	t.check(counts_ok, "every camp gets %d to %d raiders" % [Balance.RAIDER_CREW_MIN, Balance.RAIDER_CREW_MAX])
	t.check(jail_ok, "no raider stands in the jail bay")
	t.check(safe_ok, "no post is near the arrival deck, a lift or the relay")
	t.check(repeat_ok, "posts are the same every time for a seed")
	return live


static func _start(t: Node, seed_value: int) -> Node:
	Game.contract = Balance.CONTRACTS[0].duplicate()
	Game.contract.seed = seed_value
	Game.start_run()
	await t.wait_for_load()
	await t._frames(4)
	return Game.current


static func _feet(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * Balance.CELL, (c.y + 1) * Balance.CELL - Player.HALF.y)


static func _camp(t: Node, seed_value: int) -> void:
	t.section("Raider camp, survey seed %d" % seed_value)
	var m: Node = await _start(t, seed_value)
	var tag := "seed %d " % seed_value
	var v := _raider_index(m.data)
	var site: Dictionary = Settlements.sites(m.data)[v]
	var gar: Garrisons = m.garrisons
	var posts := Garrisons.posts_for(m.data, v, site)
	var crew := gar.of_village(v)
	t.check(crew.size() == posts.size() and gar.faction_of(v) == "raiders", tag + "one raider per post")
	var all_raiders := true
	for g in crew:
		all_raiders = all_raiders and g is Raider and g in m.enemies
	t.check(all_raiders and m.get_tree().get_nodes_in_group("raiders").size() == crew.size(), tag + "the crew are raiders and count as enemies")
	t.check(not gar.aggro(v), tag + "the camp starts calm")
	# Peaceful molefolk elsewhere stay peaceful: the residents never fight.
	var p: Player = m.player
	var pause: Node = m.pause_menu
	pause.open()
	t.check(m.jump_to_area(Travel.WORKSHOP + v), tag + "debug travel to the camp")
	pause.close()
	var hp0 := p.hp
	# The first raider that sees you calls the whole crew. No warning.
	var roused_at := -1
	for i in 240:
		await t._frames(1)
		if gar.aggro(v):
			roused_at = i
			break
	if roused_at < 0:
		# Out of sight from the gateway: step in. That provokes them anyway.
		var terr := gar.territory(v)
		await _walk_to(t, p, terr.position.x + 2 if Settlements.gate_left(site) else terr.end.x - 3)
	t.check(gar.aggro(v), tag + "a raider spots you and the camp is roused (frame %d)" % roused_at)
	t.check(not gar.warned(v), tag + "raiders do not hiss a warning first")
	await t._frames(20)
	var chasing := 0
	for g in gar.of_village(v):
		if g.state in [Lizardfolk.S.CHASE, Lizardfolk.S.WINDUP, Lizardfolk.S.JAB] or g.asleep:
			chasing += 1
	t.check(chasing == gar.of_village(v).size(), tag + "the whole crew comes for you (%d/%d)" % [chasing, gar.of_village(v).size()])
	var saw_windup := false
	var hurt := false
	var leashed := true
	for i in 600:
		await t._frames(1)
		for g in gar.of_village(v):
			saw_windup = saw_windup or g.state == Lizardfolk.S.WINDUP
			leashed = leashed and gar.allowed(v, g.global_position)
		if p.hp < hp0:
			hurt = true
			break
	t.check(hurt and saw_windup, tag + "a raider raises its club, then swings")
	t.check(hp0 - p.hp <= Balance.RAIDER_DAMAGE + 0.01, tag + "one swing does one swing's damage (%.0f)" % (hp0 - p.hp))
	t.check(leashed, tag + "raiders stay inside their leash")
	# Kill one with the drill: scrap, a kill, a codex page.
	var victim: Lizardfolk = gar.of_village(v)[0]
	var kills0 := int(Game.run.get("kills", 0))
	var drops0 := _pickups(m)
	for i in 40:
		victim.last_hit = "drill"
		m.drill_enemies(victim.hit_rect(), 10.0, p)
		if victim.state == Lizardfolk.S.DEAD:
			break
	t.check(victim.state == Lizardfolk.S.DEAD and victim not in m.enemies, tag + "the drill kills a raider")
	t.check(int(Game.run.get("kills", 0)) == kills0 + 1 and _pickups(m) - drops0 == Balance.RAIDER_DROPS.size(), tag + "it counts as a kill and drops its scrap")
	t.check("creature:raider" in Progress.codex and m.codex_kind(victim) == "raider", tag + "the codex has a raider page")
	# Retreat to the arrival deck: sanctuary, and they lose you.
	p.input_override = {}
	p.global_position = _feet(m.data.spawn)
	p.velocity = Vector2.ZERO
	var kept_out := true
	var calm_at := -1
	for i in 1200:
		await t._frames(1)
		for g in gar.of_village(v):
			kept_out = kept_out and gar.safe_cell(g.cell())
		if calm_at < 0 and not gar.aggro(v):
			calm_at = i
		if calm_at >= 0 and _home(gar, v):
			break
	t.check(calm_at >= 0 and calm_at <= int((Balance.RAIDER_CALM + 0.5) * 60.0), tag + "they lose you at the arrival deck and calm down (%d frames)" % calm_at)
	t.check(kept_out, tag + "raiders never enter the arrival deck's safe zone")
	t.check(_home(gar, v), tag + "raiders go back to their posts")
	t.check(gar.guards.size() <= Balance.LIZARD_GUARDS_MAX * 2 + Balance.RAIDER_CREW_MAX * 2, tag + "guards stay within the cap")
	# Off-screen: far away, they sleep and stay put; coming back keeps them.
	var ids: Array[int] = []
	for g in gar.of_village(v):
		ids.append(g.get_instance_id())
	pause.open()
	m.jump_to_area(Balance.Z_SPORE if site.zone == Balance.Z_DUST else Balance.Z_DUST)
	await t._frames(20)
	var slept := true
	for g in gar.of_village(v):
		slept = slept and g.asleep
	t.check(slept, tag + "raiders far off-screen sleep")
	m.jump_to_area(Travel.WORKSHOP + v)
	pause.close()
	await t._frames(4)
	var same := gar.of_village(v).size() == ids.size() and m.get_tree().get_nodes_in_group("raiders").size() == ids.size()
	for g in gar.of_village(v):
		same = same and g.get_instance_id() in ids
	t.check(same, tag + "leaving and coming back keeps the same crew; the dead stay dead")
	# Harm that is not yours does not rouse them.
	p.global_position = _feet(m.data.spawn)
	await t._frames(4)
	gar._v[v].aggro = false
	var left := gar.of_village(v)
	left[0].last_hit = "gas"
	left[0].hit(1.0, left[0].global_position, false)
	await t._frames(4)
	t.check(not gar.aggro(v), tag + "harm while you are away is not blamed on you")
	await Game.goto("title", true)


## Chase through dug ground: a raider digs a sediment plug, not a basalt one,
## and never a cell outside its leash, near a safe zone or in another village.
static func _dig(t: Node, seed_value: int) -> void:
	t.section("Raiders dig, survey seed %d" % seed_value)
	var m: Node = await _start(t, seed_value)
	var tag := "seed %d " % seed_value
	var v := _raider_index(m.data)
	var site: Dictionary = Settlements.sites(m.data)[v]
	var gar: Garrisons = m.garrisons
	var g: TerrainGrid = m.grid
	var crew := gar.of_village(v)
	var r: Raider = crew[0]
	var floor_y := gar.floor_row(v)
	var p: Player = m.player
	# Static rules first.
	var far := Vector2i(gar.leash(v).end.x + 2, floor_y)
	t.check(not r.diggable(far), tag + "nothing outside the leash is diggable")
	var other_ok := true
	var sites := Settlements.sites(m.data)
	for i in sites.size():
		if i == v:
			continue
		var room: Rect2i = sites[i].rect
		for x in range(room.position.x, room.end.x):
			for y in range(room.position.y, room.end.y):
				if g.is_solid(x, y) and r.diggable(Vector2i(x, y)):
					other_ok = false
	t.check(other_ok, tag + "raiders never dig into another village")
	var safe_ok := true
	for sp in gar.safe_points:
		for dx in range(-3, 4):
			for dy in range(-3, 4):
				var c := sp + Vector2i(dx, dy)
				if g.is_solid(c.x, c.y) and r.diggable(c):
					safe_ok = false
	t.check(safe_ok, tag + "raiders never dig near the arrival deck, a lift or the relay")
	# Live: outside the camp, in its leash, a sediment tunnel. The player is at
	# the far end; a raider is cut off behind a plug. Sediment gets dug;
	# basalt stops it. (The camp street itself is water-safe: never dug.)
	var tun := _tunnel(m, gar, v, r)
	t.check(tun.size() == 3, tag + "found room for a test tunnel beside the camp")
	if tun.size() < 3:
		await Game.goto("title", true)
		return
	var start: Vector2i = tun[0]
	var plug_x: int = tun[1].x
	var goal_x: int = tun[2].x
	var row: int = start.y
	var cells: Array[Vector2i] = [Vector2i(plug_x, row - 1), Vector2i(plug_x, row)]
	var results := {}
	for mat in [Cell.HARD, Cell.SOFT]:
		p.input_override = {"x": 0.0}
		p.velocity = Vector2.ZERO
		p.global_position = _feet(Vector2i(goal_x, row))
		for c in cells:
			g.set_mat(c.x, c.y, mat)
		r.global_position = Lizardfolk.post_pos(start)
		r.vel = Vector2.ZERO
		r.dug = 0
		r._go(Lizardfolk.S.POST)
		gar._v[v].aggro = false
		await t._frames(2)
		var hp_keep := p.hp
		gar.provoke(v)
		var opened := false
		for i in 360:
			await t._frames(1)
			p.hp = hp_keep
			p.global_position = _feet(Vector2i(goal_x, row))
			if not g.is_solid(plug_x, row) and not g.is_solid(plug_x, row - 1):
				opened = true
				break
		var why: Array = []
		for c in cells:
			why.append([c, g.get_mat(c.x, c.y), r.diggable(c), m.enemy_can_dig(c), gar.cell_ok(v, c)])
		results[mat] = [opened, r.dug, r.cell(), r.state, why]
	var soft: Array = results[Cell.SOFT]
	var hard: Array = results[Cell.HARD]
	t.check(not hard[0] and hard[1] == 0, tag + "a basalt plug stops the raider (%s)" % [hard])
	t.check(soft[0] and int(soft[1]) >= 1, tag + "a sediment plug gets dug through (%s)" % [soft])
	# It comes through and keeps chasing.
	var reached := false
	for i in 240:
		await t._frames(1)
		p.global_position = _feet(Vector2i(goal_x, row))
		if absi(r.cell().x - goal_x) <= 2:
			reached = true
			break
	t.check(reached, tag + "the raider comes through the hole after you (%s)" % r.cell())
	# Peaceful molefolk are not made hostile by any of this.
	t.check(m.get_tree().get_nodes_in_group("molefolk").all(func(n: Node) -> bool: return not (n in m.enemies)), tag + "molefolk residents are never enemies")
	await Game.goto("title", true)


## A carved test tunnel beside camp `v`, inside its leash: [start, plug, goal]
## cells on its floor row, or [] when the rock there is unsuitable.
static func _tunnel(m: Node, gar: Garrisons, v: int, _r: Raider) -> Array[Vector2i]:
	var g: TerrainGrid = m.grid
	var site: Dictionary = gar._v[v].site
	var room: Rect2i = site.rect
	var away := 1 if Settlements.gate_left(site) else -1
	for side in [away, -away]:
		var x0: int = room.end.x + 2 if side > 0 else room.position.x - 3
		for dy in [0, -3, 3, -6, 6]:
			var y: int = gar.floor_row(v) + dy
			var ok := true
			for k in range(-1, 11):
				var x: int = x0 + side * k
				for yy in range(y - 2, y + 2):
					var c := Vector2i(x, yy)
					ok = ok and g.in_bounds(x, yy) and m.enemy_can_dig(c) and gar.cell_ok(v, c) \
						and g.get_mat(x, yy) != Cell.BEDROCK and not g.has_flag(x, yy, Cell.F_PROTECTED)
			if not ok:
				continue
			for k in range(-1, 11):
				var x: int = x0 + side * k
				g.set_mat(x, y - 2, Cell.HARD)
				g.set_mat(x, y + 1, Cell.HARD)
				var wall := k == -1 or k == 10
				g.set_mat(x, y - 1, Cell.HARD if wall else Cell.AIR)
				g.set_mat(x, y, Cell.HARD if wall else Cell.AIR)
			return [Vector2i(x0, y), Vector2i(x0 + side * 3, y), Vector2i(x0 + side * 8, y)]
	return []


static func _home(gar: Garrisons, v: int) -> bool:
	for g in gar.of_village(v):
		if absf(g.global_position.x - g.post_x) > 3.0 or g.state not in [Lizardfolk.S.POST, Lizardfolk.S.PACE, Lizardfolk.S.WARN]:
			return false
	return true


static func _pickups(m: Node) -> int:
	var n := 0
	for c in m.entity_root.get_children():
		if c is Entities.Pickup and not c.is_queued_for_deletion():
			n += 1
	return n


static func _none(t: Node) -> void:
	t.section("Dives without raiders")
	# Seed 22: molefolk only.
	var m: Node = await _start(t, 22)
	t.check(_raider_index(m.data) < 0 and m.get_tree().get_nodes_in_group("raiders").is_empty(), "no raiders without a raider camp")
	await Game.goto("title", true)


static func _walk_to(t: Node, p: Player, column: int) -> void:
	var goal := (column + 0.5) * Balance.CELL
	var side := signf(goal - p.global_position.x)
	p.input_override = {"x": side}
	for tick in 300:
		if (goal - p.global_position.x) * side <= 1:
			break
		await t._frames(1)
	p.input_override = {"x": 0.0}
