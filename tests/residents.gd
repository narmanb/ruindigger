extends RefCounted
## Chunk E: molefolk residents on the live mine.
const Travel := preload("res://src/world/area_jump.gd")

# Standard Survey seeds with molefolk villages (V7).
#  8: second site, five buildings (three houses)
# 22: first site, entered from the right, three houses
const SEEDS := [[8, 1], [22, 0]]


static func run(t: Node) -> void:
	for pair in SEEDS:
		await _village(t, pair[0], pair[1])
	await _no_molefolk(t)


static func _start(t: Node, seed_value: int) -> Node:
	Game.contract = Balance.CONTRACTS[0].duplicate()
	Game.contract.seed = seed_value
	Game.start_run()
	await t.wait_for_load()
	await t._frames(4)
	return Game.current


static func _village(t: Node, seed_value: int, v: int) -> void:
	t.section("Molefolk residents, survey seed %d" % seed_value)
	var m: Node = await _start(t, seed_value)
	var tag := "seed %d " % seed_value
	var site: Dictionary = Settlements.sites(m.data)[v]
	var room: Rect2i = site.rect
	var houses: int = site.plots.filter(func(p: Dictionary) -> bool: return p.kind == "house").size()
	var folk: Array[Molefolk] = m.residents.of_village(v)
	t.check(folk.size() == mini(houses, Balance.MOLEFOLK_RESIDENTS_MAX) and folk.size() >= 2, tag + "one resident per house, capped")
	var distinct := true
	for r in folk:
		distinct = distinct and r not in m.enemies
	t.check(distinct and m.residents.all.size() == folk.size(), tag + "residents are not wildlife and belong to this village")
	# Travel there; ordinary presence must stay peaceful.
	var p: Player = m.player
	var pause: Node = m.pause_menu
	pause.open()
	t.check(m.jump_to_area(Travel.WORKSHOP + v), tag + "debug travel to the village")
	pause.close()
	var start: Array[float] = []
	for r in folk:
		start.append(r.position.x)
	var greeted := false
	for i in 40:
		await t._frames(15)
		for r in folk:
			greeted = greeted or r.bubble.visible
	var moved := false
	var on_floor := true
	for i in folk.size():
		var r: Molefolk = folk[i]
		moved = moved or absf(r.position.x - start[i]) > Balance.CELL
		var c := r.cell()
		on_floor = on_floor and (not r.visible or (c.y == site.mouth.y and room.has_point(Vector2i(c.x, room.position.y + 1))))
	t.check(moved, tag + "residents walk between buildings on their own")
	t.check(on_floor, tag + "residents stay on their village floor")
	t.check(greeted, tag + "someone greets the player")
	# Walk the whole street and back without touching the drill.
	p.relocate(site.mouth)
	await t._frames(5)
	var far := room.end.x - 2 if site.mouth.x < room.position.x else room.position.x + 1
	await _walk_to(t, p, far)
	await _walk_to(t, p, site.mouth.x)
	t.check(m.residents.grievance(v) == 0.0 and not m.residents.alarmed(v), tag + "walking through the village is not a crime")
	# Accidents are never the player's fault.
	var victim: Molefolk = null
	for r in folk:
		if r.visible:
			victim = r
			break
	t.check(victim != null, tag + "a resident is outside")
	if victim == null:
		await Game.goto("title", true)
		return
	m.explode(victim.position + Vector2(0, -8), 2.0, 0.0, 5.0, "eater", false)
	await t._frames(2)
	t.check(m.residents.grievance(v) == 0.0, tag + "a creature blast is not blamed on the player")
	await t._frames(240)
	# Deliberate drill contact: flinch, complain, hide; repeated hits alarm.
	victim = null
	for i in 120:
		for r in folk:
			if r.visible and r.state in [Molefolk.S.IDLE, Molefolk.S.WALK, Molefolk.S.GREET]:
				victim = r
		if victim:
			break
		await t._frames(5)
	t.check(victim != null, tag + "a resident comes back out")
	if victim == null:
		await Game.goto("title", true)
		return
	p.relocate(victim.cell() + Vector2i(-1, 0))
	await t._frames(2)
	m.drill_enemies(victim.hit_rect(), 5.0, p)
	t.check(m.residents.grievance(v) >= 1.0 and victim.state == Molefolk.S.FLINCH and victim.bubble.visible, tag + "a drill hit makes them flinch and complain")
	t.check(victim not in m.enemies and int(Game.run.get("kills", 0)) == 0, tag + "a hit resident is not a kill")
	for i in 240:
		await t._frames(2)
		if victim.hidden():
			break
	if not victim.hidden():
		print(tag, "victim state=", victim.state, " x=", victim.position.x / Balance.CELL, " home=", victim.home_x, " visible=", victim.visible)
	t.check(victim.hidden(), tag + "the hit resident runs home and hides")
	for r in folk:
		if r.visible:
			m.drill_enemies(r.hit_rect(), 5.0, p)
	while m.residents.grievance(v) < Balance.MOLEFOLK_ALARM_AT:
		m.residents.blame(v, victim)
	t.check(m.residents.alarmed(v), tag + "repeated harm raises the village alarm")
	for i in 150:
		await t._frames(2)
	var all_in := true
	for r in folk:
		all_in = all_in and (r.hidden() or r.state == Molefolk.S.FLEE)
	t.check(all_in, tag + "the alarmed village goes indoors")
	# Forgiveness: grievances fade with time and residents come back out.
	m.residents._grievance[v] = 0.01
	await t._frames(30)
	t.check(not m.residents.alarmed(v), tag + "the alarm lifts once grievances fade")
	var back := false
	for i in 200:
		await t._frames(3)
		for r in folk:
			back = back or r.visible
		if back:
			break
	t.check(back, tag + "residents come back out after forgiveness")
	# Displaced resident burrows home; flooded door waits.
	var lost: Molefolk = folk[0]
	lost.visible = true
	lost.state = Molefolk.S.IDLE
	lost.position = Vector2(m.data.spawn + Vector2i(0, 1)) * Balance.CELL + Vector2(8, 0)
	var home := lost.home_x
	var came_home := false
	for i in 200:
		await t._frames(3)
		if lost.visible and lost.cell() == Vector2i(home, site.mouth.y):
			came_home = true
			break
	t.check(came_home, tag + "a displaced resident burrows home and resurfaces at its door")
	# A creature in the village sends everyone indoors without any blame;
	# they come back once it is gone.
	for i in 60:
		await t._frames(3)
	var before: float = m.residents.grievance(v)
	var critter: Crawler = m.spawn_crawler(Vector2i(room.position.x + room.size.x / 2, site.mouth.y))
	critter.process_mode = Node.PROCESS_MODE_DISABLED   # keep it parked in the street
	await t._frames(20)
	t.check(m.residents.threatened(v) and m.residents.grievance(v) == before, tag + "a creature in the village is noticed and never blamed on the player")
	var sheltered := false
	for i in 150:
		await t._frames(2)
		sheltered = true
		for r in folk:
			sheltered = sheltered and r.hidden()
		if sheltered:
			break
	t.check(sheltered, tag + "residents shelter indoors from a creature")
	for i in 60:
		await t._frames(3)
	var stayed := true
	for r in folk:
		stayed = stayed and r.hidden()
	t.check(stayed, tag + "nobody comes out while the creature is still there")
	m.enemies.erase(critter)
	critter.queue_free()
	var out := false
	for i in 200:
		await t._frames(3)
		for r in folk:
			out = out or r.visible
		if out:
			break
	t.check(not m.residents.threatened(v) and out, tag + "residents come back out once the creature is gone")
	# Leaving and revisiting never duplicates anyone.
	var ids: Array[int] = []
	for r in m.residents.all:
		ids.append(r.get_instance_id())
	pause.open()
	m.jump_to_area(Balance.Z_DUST if site.zone != Balance.Z_DUST else Balance.Z_SPORE)
	await t._frames(30)
	m.jump_to_area(Travel.WORKSHOP + v)
	pause.close()
	await t._frames(30)
	var same: bool = m.residents.all.size() == ids.size() and m.get_tree().get_nodes_in_group("molefolk").size() == ids.size()
	for r in m.residents.all:
		same = same and r.get_instance_id() in ids
	t.check(same, tag + "leaving and coming back keeps the same residents")
	await Game.goto("title", true)


static func _no_molefolk(t: Node) -> void:
	t.section("Villages without molefolk and older dives")
	# Seed 1: raiders + lizardfolk only. Seed 7 V6: neutral workshop.
	var m: Node = await _start(t, 1)
	t.check(m.residents.all.is_empty(), "no residents without a molefolk village")
	await Game.goto("title", true)
	Game.contract = Balance.CONTRACTS[0].duplicate()
	Game.contract.seed = 7
	Game.contract.generation_version = MineGenerator.WORKSHOP
	Game.start_run()
	await t.wait_for_load()
	await t._frames(4)
	t.check(Game.current.residents.all.is_empty(), "the V6 workshop stays empty")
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
