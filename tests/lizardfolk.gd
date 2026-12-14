extends RefCounted
## Chunk F1: lizardfolk guards. A static audit of guard posts over many seeds,
## then the live mine with the real player controller.
const Travel := preload("res://src/world/area_jump.gd")

# Standard Survey seeds with a lizardfolk village (V7):
#  1: Dustworks, 22 wide, entrance on the right, close to the arrival deck
#  8: Spore Veins, 22 wide, entrance on the left
const SEEDS := [1, 8]
const AUDIT_SEEDS := 24


static func run(t: Node) -> void:
	_audit(t)
	for s in SEEDS:
		await _village(t, s)
	await _none(t)


static func _lizard_index(d: Dictionary) -> int:
	var sites := Settlements.sites(d)
	for v in sites.size():
		if Settlements.faction(sites[v]) == "lizardfolk":
			return v
	return -1


## Posts are pure data: recompute them for many seeds.
static func _audit(t: Node) -> void:
	t.section("Lizardfolk guard posts x%d seeds" % AUDIT_SEEDS)
	var villages := 0
	var counts_ok := true
	var placed_ok := true
	var safe_ok := true
	var repeat_ok := true
	for s in range(1, AUDIT_SEEDS + 1):
		var gen := MineGenerator.new()
		var d := gen.generate(s, Balance.CONTRACTS[s % 2 * 2], MineGenerator.VERSION)
		var points := Garrisons.safe_points_of(d)
		var sites := Settlements.sites(d)
		for v in sites.size():
			var site: Dictionary = sites[v]
			if Settlements.faction(site) != "lizardfolk":
				continue
			villages += 1
			var posts := Garrisons.posts_for(d, v, site)
			repeat_ok = repeat_ok and posts == Garrisons.posts_for(d, v, site)
			if posts.size() < Balance.LIZARD_GUARDS_MIN or posts.size() > Balance.LIZARD_GUARDS_MAX:
				counts_ok = false
				t.check(false, "seed %d village %d has %d guards" % [s, v, posts.size()])
			var terr := Settlements.territory(site)
			var gates := Settlements.gate_cols(site)
			var g: TerrainGrid = d.grid
			for i in posts.size():
				var c := Vector2i(posts[i], int(site.mouth.y))
				var ok := terr.has_point(c) and absi(posts[i] - gates[gates.size() - 1]) >= Balance.LIZARD_GATE_CLEAR \
					and not g.is_solid(c.x, c.y) and not g.is_solid(c.x, c.y - 1) and g.is_solid(c.x, c.y + 1) \
					and (i == 0 or posts[i] - posts[i - 1] >= 2)
				if not ok:
					placed_ok = false
					t.check(false, "seed %d village %d post %s is misplaced" % [s, v, c])
				if not Garrisons.is_safe(points, c):
					safe_ok = false
	t.check(villages >= 6, "the sample has lizardfolk villages (%d)" % villages)
	t.check(counts_ok, "every village gets %d to %d guards" % [Balance.LIZARD_GUARDS_MIN, Balance.LIZARD_GUARDS_MAX])
	t.check(placed_ok, "posts stand on the village floor, inside, clear of the entrance and apart")
	t.check(safe_ok, "no post is near the arrival deck, a lift or the relay")
	t.check(repeat_ok, "posts are the same every time for a seed")


static func _start(t: Node, seed_value: int) -> Node:
	Game.contract = Balance.CONTRACTS[0].duplicate()
	Game.contract.seed = seed_value
	Game.start_run()
	await t.wait_for_load()
	await t._frames(4)
	return Game.current


static func _feet(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * Balance.CELL, (c.y + 1) * Balance.CELL - Player.HALF.y)


static func _village(t: Node, seed_value: int) -> void:
	t.section("Lizardfolk guards, survey seed %d" % seed_value)
	var m: Node = await _start(t, seed_value)
	var tag := "seed %d " % seed_value
	var v := _lizard_index(m.data)
	var site: Dictionary = Settlements.sites(m.data)[v]
	var gar: Garrisons = m.garrisons
	var posts := Garrisons.posts_for(m.data, v, site)
	var crew := gar.of_village(v)
	var floor_y: int = site.mouth.y
	t.check(crew.size() == posts.size() and crew.size() >= Balance.LIZARD_GUARDS_MIN, tag + "one guard per post")
	var placed := true
	for i in crew.size():
		placed = placed and crew[i] in m.enemies and crew[i].global_position.distance_to(Lizardfolk.post_pos(Vector2i(posts[i], floor_y))) < 1.0
	t.check(placed and m.get_tree().get_nodes_in_group("lizardfolk").size() == crew.size(), tag + "guards start at their posts and count as enemies")
	t.check(not gar.aggro(v), tag + "the village starts calm")
	# Debug travel lands in the gateway: a warning, not a fight.
	var p: Player = m.player
	var pause: Node = m.pause_menu
	pause.open()
	t.check(m.jump_to_area(Travel.WORKSHOP + v), tag + "debug travel to the village")
	pause.close()
	t.check(_at_entrance(site, p.feet_cell()), tag + "travel lands at the entrance (%s)" % p.feet_cell())
	var hp0 := p.hp
	var hissed := false
	for i in 60:
		await t._frames(2)
		for g in crew:
			hissed = hissed or (g.bubble.visible and g.state == Lizardfolk.S.WARN)
	t.check(gar.warned(v) and hissed, tag + "guards face you and hiss at the gate")
	t.check(not gar.aggro(v) and p.hp == hp0, tag + "standing in the gateway is only a warning")
	# Step inside: the whole village comes for you, with a visible wind-up.
	var terr := gar.territory(v)
	var inside := terr.position.x + 2 if Settlements.gate_left(site) else terr.end.x - 3
	await _walk_to(t, p, inside)
	await t._frames(2)
	t.check(gar.aggro(v), tag + "stepping inside provokes the village")
	var saw_windup := false
	var hurt := false
	var leashed := true
	for i in 480:
		await t._frames(1)
		for g in gar.of_village(v):
			saw_windup = saw_windup or g.state == Lizardfolk.S.WINDUP
			leashed = leashed and gar.allowed(v, g.global_position)
		if p.hp < hp0:
			hurt = true
			break
	t.check(hurt and saw_windup, tag + "a guard draws back its spear, then jabs")
	t.check(hp0 - p.hp <= Balance.LIZARD_DAMAGE + 0.01, tag + "one jab does one jab's damage (%.0f)" % (hp0 - p.hp))
	# Kill one with the drill: loot, a kill, a codex page; it stays dead.
	var victim: Lizardfolk = gar.of_village(v)[0]
	var kills0 := int(Game.run.get("kills", 0))
	var drops0 := _pickups(m)
	for i in 40:
		victim.last_hit = "drill"
		m.drill_enemies(victim.hit_rect(), 10.0, p)
		if victim.state == Lizardfolk.S.DEAD:
			break
	t.check(victim.state == Lizardfolk.S.DEAD and victim not in m.enemies, tag + "the drill kills a guard")
	t.check(int(Game.run.get("kills", 0)) == kills0 + 1 and _pickups(m) - drops0 == Balance.LIZARD_DROPS.size(), tag + "it counts as a kill and drops its loot")
	t.check("creature:lizardfolk" in Progress.codex, tag + "the codex has a lizardfolk page")
	var left := gar.of_village(v)
	var ids: Array[int] = []
	for g in left:
		ids.append(g.get_instance_id())
	# Retreat to the arrival deck: sanctuary, even where it lies inside the leash.
	p.input_override = {}
	p.global_position = _feet(m.data.spawn)
	p.velocity = Vector2.ZERO
	var kept_out := true
	var calm_at := -1
	for i in 900:
		await t._frames(1)
		for g in gar.of_village(v):
			kept_out = kept_out and gar.safe_cell(g.cell())
		if calm_at < 0 and not gar.aggro(v):
			calm_at = i
		if calm_at >= 0 and _home(gar, v):
			break
	t.check(calm_at >= 0 and calm_at <= int((Balance.LIZARD_CALM + 0.5) * 60.0), tag + "the village calms down while you shelter at the arrival deck (%d frames)" % calm_at)
	t.check(kept_out, tag + "guards never enter the arrival deck's safe zone")
	t.check(_home(gar, v), tag + "guards go back to their posts")
	# Hurt from afar by something else: not your doing.
	if not left.is_empty():
		left[0].last_hit = "gas"
		left[0].hit(1.0, left[0].global_position, false)
		await t._frames(4)
		t.check(not gar.aggro(v), tag + "harm while you are away is not blamed on you")
	t.check(m.garrisons.guards.size() <= Balance.LIZARD_GUARDS_MAX * 2, tag + "guards stay within the cap")
	# Changed terrain: blast a pit where one guard stands. It drops in and
	# stays there; nobody is duplicated or teleported out of the hole.
	var pitted: Lizardfolk = left[left.size() - 1] if not left.is_empty() else null
	var pit := Vector2i(-1, -1)
	if pitted:
		pit = Vector2i(floori(pitted.post_x / Balance.CELL), floor_y)
		for dy in [1, 2]:
			m.damage_cell(pit + Vector2i(0, dy), 9999.0, 99, true, "blast")
	# Come back: same guards, the dead one stays dead, and the village is calm.
	pause.open()
	m.jump_to_area(Balance.Z_SPORE if site.zone == Balance.Z_DUST else Balance.Z_DUST)
	await t._frames(20)
	m.jump_to_area(Travel.WORKSHOP + v)
	pause.close()
	await t._frames(20)
	var same := gar.of_village(v).size() == ids.size() and m.get_tree().get_nodes_in_group("lizardfolk").size() == ids.size()
	for g in gar.of_village(v):
		same = same and g.get_instance_id() in ids
	t.check(same, tag + "leaving and coming back keeps the same guards; the dead stay dead")
	t.check(not gar.aggro(v), tag + "returning to the entrance does not restart the fight")
	if pitted:
		await t._frames(30)
		var dug: bool = not m.grid.is_solid(pit.x, pit.y + 1)
		t.check(dug and is_instance_valid(pitted) and pitted.cell().y > floor_y and pitted.cell().x == pit.x, tag + "a guard whose floor is blasted away drops into the pit and stays there (%s)" % (pitted.cell() if is_instance_valid(pitted) else Vector2i.ZERO))
	var calm_crew := gar.of_village(v)
	var was_calm := not gar.aggro(v)
	if not calm_crew.is_empty():
		calm_crew[0].last_hit = "drill"
		calm_crew[0].hit(1.0, p.global_position)
	t.check(was_calm and gar.aggro(v), tag + "drilling a guard provokes the village")
	await Game.goto("title", true)


## In the gateway, or on the approach just outside it.
static func _at_entrance(site: Dictionary, c: Vector2i) -> bool:
	var mouth: Vector2i = site.mouth
	if c.y != mouth.y:
		return false
	if c.x in Settlements.gate_cols(site):
		return true
	var out := -1 if Settlements.gate_left(site) else 1
	return (c.x - mouth.x) * out >= 0 and absi(c.x - mouth.x) <= 2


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
	t.section("Dives without lizardfolk")
	# Seed 22: molefolk only. Seed 7 V6: neutral workshop.
	var m: Node = await _start(t, 22)
	t.check(_lizard_index(m.data) < 0 and m.garrisons.guards.is_empty() and m.get_tree().get_nodes_in_group("lizardfolk").is_empty(), "no guards without a lizardfolk village")
	await Game.goto("title", true)
	Game.contract = Balance.CONTRACTS[0].duplicate()
	Game.contract.seed = 7
	Game.contract.generation_version = MineGenerator.WORKSHOP
	Game.start_run()
	await t.wait_for_load()
	await t._frames(4)
	t.check(Game.current.garrisons.guards.is_empty(), "the V6 workshop has no guards")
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
