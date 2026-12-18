extends RefCounted
## Chunk G: jail rescues. A static audit of which raider camps hold captives,
## then live rescues with the real mine: drilling the lock, waiting out the
## hunt, walking out, blocked exits, broken floors, flooding, leaving and
## coming back, and ending the run.
const Travel := preload("res://src/world/area_jump.gd")

const AUDIT_SEEDS := 40


static func run(t: Node) -> void:
	var seeds := _audit(t)
	t.check(seeds.size() >= 1, "the audit found a survey seed with a captive (%s)" % [seeds])
	if seeds.is_empty():
		return
	var s: int = seeds[0]
	await _rescue(t, s)
	await _blocked(t, s, "blocked")
	await _blocked(t, s, "pit")
	await _blocked(t, s, "flood")
	await _blocked(t, s, "away")
	await _end_run(t, s)
	await _empty(t)


static func _audit(t: Node) -> Array[int]:
	t.section("Captives x%d seeds" % AUDIT_SEEDS)
	var live: Array[int] = []
	var camps := 0
	var jailed := 0
	var only_raiders := true
	var repeat_ok := true
	for s in range(1, AUDIT_SEEDS + 1):
		var gen := MineGenerator.new()
		var d := gen.generate(s, Balance.CONTRACTS[s % 2 * 2], MineGenerator.VERSION)
		var sites := Settlements.sites(d)
		for v in sites.size():
			var site: Dictionary = sites[v]
			var has := Rescues.has_captive(d, v, site)
			repeat_ok = repeat_ok and has == Rescues.has_captive(d, v, site)
			if Settlements.faction(site) != "raiders":
				only_raiders = only_raiders and not has
				continue
			camps += 1
			if has:
				jailed += 1
				if s % 2 == 0 and live.is_empty():
					live.append(s)
	t.check(only_raiders, "only raider camps hold captives")
	t.check(jailed > 0 and jailed < camps, "a subset of raider camps hold captives (%d of %d)" % [jailed, camps])
	t.check(repeat_ok, "the choice is the same every time for a seed")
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


static func _jailed(m: Node) -> int:
	var r: Rescues = m.rescues
	for v: int in r.camps():
		return v
	return -1


## Kill the crew without it being the player's doing.
static func _clear_crew(m: Node, v: int) -> void:
	var gar: Garrisons = m.garrisons
	for g in gar.of_village(v):
		g.last_hit = "gas"
		g.hit(9999.0, g.global_position, false)


## Stand outside the jail door facing the lock and drill until it breaks.
static func _drill_lock(t: Node, m: Node, v: int) -> int:
	var r: Rescues = m.rescues
	var p: Player = m.player
	var lock := r.lock_rect(v)
	var site: Dictionary = r.jails[v].site
	var door_left := Settlements.gate_left(site)
	var floor_y: int = site.mouth.y
	var col := floori((lock.position.x - 6.0) / Balance.CELL) if door_left else floori((lock.end.x + 6.0) / Balance.CELL)
	p.velocity = Vector2.ZERO
	p.global_position = _feet(Vector2i(col, floor_y))
	await t._frames(2)
	var frames := 0
	p.facing = 1 if door_left else -1
	p.input_override = {"x": 0.0, "drill": true}
	for i in 240:
		await t._frames(1)
		frames += 1
		if not r.locked(v):
			break
	p.input_override = {}
	return frames


static func _rescue(t: Node, seed_value: int) -> void:
	t.section("Jail rescue, survey seed %d" % seed_value)
	var m: Node = await _start(t, seed_value)
	var tag := "seed %d " % seed_value
	var r: Rescues = m.rescues
	var gar: Garrisons = m.garrisons
	var p: Player = m.player
	var v := _jailed(m)
	t.check(v >= 0 and r.stage(v) == "captive" and r.locked(v), tag + "a raider camp holds a captive behind a locked door")
	var c := r.captive(v)
	var site: Dictionary = r.jails[v].site
	var jail: Rect2i = site.jail
	t.check(c != null and jail.has_point(c.cell()) and not (c in m.enemies), tag + "the captive is in the jail bay and is not an enemy")
	print("  jail of camp %d at %s, lock %s" % [v, jail, r.lock_rect(v)])
	# Calls for help when you come close.
	await _drill_lock_setup(t, m, v)
	var called := false
	for i in 120:
		await t._frames(1)
		called = called or (c.bubble.visible and c.state == Captive.S.HELD)
	t.check(called, tag + "the captive calls for help when you come close")
	# A blast does not break the iron padlock.
	m.explode(r.lock_rect(v).get_center(), 1.5, 5.0, 5.0, "charge", false)
	await t._frames(2)
	t.check(r.locked(v) and r.stage(v) == "captive", tag + "a blast does not break the lock")
	gar._v[v].aggro = false
	# Drill the lock with the crew alive: the noise rouses the camp, and the
	# freed captive waits while they hunt you.
	var hp_keep := p.hp
	var frames := await _drill_lock(t, m, v)
	t.check(not r.locked(v) and r.stage(v) == "released", tag + "drilling the lock frees the captive (%d frames)" % frames)
	t.check(frames <= int(Balance.RESCUE_LOCK_HP / Balance.DRILL_ENEMY_DPS * 60.0) + 30, tag + "the lock takes about %.1f s of drilling" % (Balance.RESCUE_LOCK_HP / Balance.DRILL_ENEMY_DPS))
	t.check(gar.aggro(v), tag + "drilling the lock is loud: the camp comes for you")
	t.check(int(Game.run.get("rescues", 0)) == 0, tag + "nothing is paid on release")
	var waited := true
	for i in 120:
		await t._frames(1)
		p.hp = hp_keep
		waited = waited and c.state in [Captive.S.THANKS, Captive.S.WAIT] and jail.grow(1).has_point(c.cell())
	t.check(waited, tag + "the captive waits in the jail while the raiders hunt you")
	# Drilling the open door again does nothing more.
	await _drill_lock(t, m, v)
	t.check(r.stage(v) == "released", tag + "drilling the broken lock again changes nothing")
	# Clear the crew (or let them calm down): it walks out of the camp.
	_clear_crew(m, v)
	# Watch from the street, so it walks rather than slipping away off-screen.
	p.global_position = _feet(site.mouth)
	var walked := false
	var out_at := Vector2.ZERO
	var done := -1
	for i in 900:
		await t._frames(1)
		var cc := r.captive(v)
		if cc:
			out_at = cc.position
		if cc and cc.state == Captive.S.ESCAPE:
			walked = true
		if r.stage(v) == "rescued":
			done = i
			break
	t.check(walked, tag + "once the camp is quiet the captive walks out")
	t.check(done >= 0 and r.exits.get(v, "") == "walked", tag + "it walks out of the camp and the rescue completes (%d frames, %s)" % [done, r.exits.get(v, "")])
	await t._frames(4)
	# count only the gift where it got out (sluice water nearby can wash ore loose elsewhere)
	t.check(int(Game.run.get("rescues", 0)) == 1 and _pickups(m, out_at, 40.0) == Balance.RESCUE_REWARD.size(), tag + "the rescue pays its reward once")
	t.check((Game.run.get("freed", []) as Array).size() == 1, tag + "the freed mole will visit the outpost later")
	t.check(r.captive(v) == null and m.get_tree().get_nodes_in_group("captives").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()).is_empty(), tag + "the rescued captive is gone")
	# Leave and come back: no new captive, no second reward, door open.
	var pause: Node = m.pause_menu
	pause.open()
	m.jump_to_area(Balance.Z_SPORE if site.zone == Balance.Z_DUST else Balance.Z_DUST)
	await t._frames(10)
	m.jump_to_area(Travel.WORKSHOP + v)
	pause.close()
	await t._frames(60)
	t.check(int(Game.run.get("rescues", 0)) == 1 and r.stage(v) == "rescued" and not r.locked(v), tag + "coming back does not reset or repay the rescue")
	# Rebuilding the scene from the run (as a resume would) keeps the stage.
	var r2 := Rescues.new()
	m.add_child(r2)
	r2.build(m)
	t.check(r2.captive(v) == null and not r2.locked(v), tag + "a rebuilt mine remembers the rescue")
	r2.queue_free()
	await Game.goto("title", true)


static func _drill_lock_setup(t: Node, m: Node, v: int) -> void:
	var r: Rescues = m.rescues
	var p: Player = m.player
	var site: Dictionary = r.jails[v].site
	var lock := r.lock_rect(v)
	var door_left := Settlements.gate_left(site)
	var col := floori((lock.position.x - 40.0) / Balance.CELL) if door_left else floori((lock.end.x + 40.0) / Balance.CELL)
	p.input_override = {}
	p.velocity = Vector2.ZERO
	p.global_position = _feet(Vector2i(col, int(site.mouth.y)))
	await t._frames(2)


## Free the captive with the street blocked, the jail floor blasted out, or the
## jail flooded: it still gets out (burrowing) and pays once.
static func _blocked(t: Node, seed_value: int, how: String) -> void:
	t.section("Rescue with %s, survey seed %d" % [how, seed_value])
	var m: Node = await _start(t, seed_value)
	var tag := "seed %d %s: " % [seed_value, how]
	var r: Rescues = m.rescues
	var v := _jailed(m)
	var g: TerrainGrid = m.grid
	var site: Dictionary = r.jails[v].site
	var jail: Rect2i = site.jail
	var floor_y: int = site.mouth.y
	var door_left := Settlements.gate_left(site)
	var out := -1 if door_left else 1    # towards the camp entrance
	_clear_crew(m, v)
	var c := r.captive(v)
	match how:
		"blocked":
			# A basalt wall across the street just outside the jail door.
			var x := (jail.position.x - 3) if door_left else (jail.end.x + 2)
			for y in range(floor_y - 3, floor_y + 1):
				g.set_mat(x, y, Cell.HARD)
		"pit":
			var cc := c.cell()
			for dy in [1, 2, 3]:
				m.damage_cell(cc + Vector2i(0, dy), 9999.0, 99, true, "blast")
		"flood":
			for x in range(jail.position.x, jail.end.x):
				g.set_water(x, floor_y, Balance.WATER_MAX)
				g.set_water(x, floor_y - 1, Balance.WATER_MAX)
	await t._frames(30)
	if how == "pit":
		t.check(is_instance_valid(c) and c.cell().y > floor_y, tag + "the captive drops into the pit (%s)" % c.cell())
	t.check(r.stage(v) == "captive", tag + "still held")
	var frames := await _drill_lock(t, m, v)
	t.check(r.stage(v) == "released", tag + "the lock can still be drilled (%d frames)" % frames)
	var want := "dug"
	if how == "away":
		# Far off-screen: it slips out without being simulated step by step.
		want = "away"
		m.player.global_position = _feet(m.data.spawn)
		var far: bool = m.player.global_position.distance_to(c.position) > Balance.RAIDER_AWAKE * Balance.CELL
		if not far:
			m.player.global_position = Vector2(c.position.x + (Balance.RAIDER_AWAKE + 4) * Balance.CELL * -out, m.player.global_position.y)
	else:
		m.player.global_position = _feet(site.mouth)    # close by: no off-screen shortcut
	var done := -1
	for i in 900:
		await t._frames(1)
		if r.stage(v) == "rescued":
			done = i
			break
	t.check(done >= 0 and int(Game.run.get("rescues", 0)) == 1 and r.exits.get(v, "") == want, tag + "the captive burrows out and the rescue pays once (%d frames, %s)" % [done, r.exits.get(v, "")])
	await Game.goto("title", true)


## Free the captive, then end the run before it gets out: no reward, and the
## next run starts with the captive back in its cell.
static func _end_run(t: Node, seed_value: int) -> void:
	t.section("Ending the run mid-rescue, survey seed %d" % seed_value)
	var m: Node = await _start(t, seed_value)
	var r: Rescues = m.rescues
	var v := _jailed(m)
	await _drill_lock(t, m, v)      # the crew is alive and hunting: it waits
	t.check(r.stage(v) == "released" and int(Game.run.get("rescues", 0)) == 0, "freed but not yet out")
	Game.end_run(false, "test")
	for i in 600:
		if not Game._busy:
			break
		await t._frames(1)
	t.check(int(Game.last_result.get("rescues", -1)) == 0, "the run ends with no rescue counted")
	await Game.goto("title", true)
	var m2: Node = await _start(t, seed_value)
	var r2: Rescues = m2.rescues
	t.check(r2.stage(v) == "captive" and r2.locked(v) and r2.captive(v) != null, "a new run starts with the captive locked up again")
	await Game.goto("title", true)


static func _empty(t: Node) -> void:
	t.section("Camps without captives")
	# Find a survey seed whose raider camp has an empty jail.
	for s in range(2, 41, 2):
		var gen := MineGenerator.new()
		var d := gen.generate(s, Balance.CONTRACTS[0], MineGenerator.VERSION)
		var sites := Settlements.sites(d)
		var empty := -1
		for v in sites.size():
			if Settlements.faction(sites[v]) == "raiders" and not Rescues.has_captive(d, v, sites[v]):
				empty = v
		if empty < 0:
			continue
		var m: Node = await _start(t, s)
		var r: Rescues = m.rescues
		t.check(not (empty in r.camps()) and r.stage(empty) == "", "seed %d camp %d: an empty jail has no captive and no lock" % [s, empty])
		var art_ok := true
		for a in m.get_tree().get_nodes_in_group("settlement_art"):
			if a.get("site") == sites[empty] or (a.get("site") is Dictionary and (a.get("site") as Dictionary).get("id", -1) == empty):
				art_ok = art_ok and not bool(a.get("captive"))
		t.check(art_ok, "seed %d: its jail is drawn with the door hanging open" % s)
		await Game.goto("title", true)
		return
	t.check(false, "found a survey seed with an empty jail")


static func _pickups(m: Node, near := Vector2.INF, r := 0.0) -> int:
	var n := 0
	for c in m.entity_root.get_children():
		if c is Entities.Pickup and not c.is_queued_for_deletion():
			if near == Vector2.INF or (c as Node2D).position.distance_to(near) <= r:
				n += 1
	return n
