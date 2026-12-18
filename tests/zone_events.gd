extends RefCounted
## Deep-zone hazard events: Aqueduct sluices and Crystal Hollows resonance.
## suite=zone_events


static func _settle(t: Node) -> void:
	await t._frames(3)
	var guard := 0
	while Game._busy and guard < 600:
		guard += 1
		await t._frames(1)


static func _start(t: Node, seed_v: int) -> Node:
	Game.modifiers = []
	Game.contract = Balance.CONTRACTS[0].duplicate()
	Game.contract["seed"] = seed_v
	await _settle(t)
	Game.start_run()
	await _settle(t)
	await t._frames(10)
	return Game.current


static func _teleport(m: Node, c: Vector2i) -> void:
	var pl: Player = m.player
	pl.global_position = Vector2(c.x * 16 + 8, (c.y + 1) * 16 - Player.HALF.y - 0.5)
	pl.velocity = Vector2.ZERO


static func run(t: Node) -> void:
	t.section("Deep-zone events")
	var placed := 0
	for seed_v in [7, 21, 44]:
		var m: Node = await _start(t, seed_v)
		var ze: ZoneEvents = m.zone_events
		var ok := true
		for s: ZoneEvents.Sluice in ze.sluices:
			var g: TerrainGrid = m.grid
			var mouth := s.cell + Vector2i(s.side, 0)
			if g.get_stratum(s.cell.x, s.cell.y) != Balance.Z_AQUEDUCT or not g.is_solid(s.cell.x, s.cell.y) or g.is_solid(mouth.x, mouth.y):
				ok = false
		placed += ze.sluices.size()
		t.check(ok and ze.sluices.size() <= Balance.SLUICES_PER_MAP, "seed %d: %d sluices, set in Aqueduct walls facing open air" % [seed_v, ze.sluices.size()])
	t.check(placed >= 6, "sluices turn up on most maps (%d over 3 seeds)" % placed)
	# a sluice cycles when you are near: warn, then gush water
	var m: Node = await _start(t, 7)
	var ze: ZoneEvents = m.zone_events
	if not ze.sluices.is_empty():
		var s: ZoneEvents.Sluice = ze.sluices[0]
		_teleport(m, s.cell + Vector2i(s.side * 5, 0))
		s.t = 0.05
		await t._frames(10)
		t.check(s.state == 1, "a sluice flashes a warning before it opens")
		await t._frames(int(Balance.SLUICE_WARN * 60) + 40)
		t.check(is_instance_valid(s) and s.state == 2 and s.poured > 0, "then it gushes water (%d units)" % s.poured)
		await t._frames(int(Balance.SLUICE_GUSH * 60) + 10)
		t.check(is_instance_valid(s) and s.state == 0 and s.poured <= Balance.SLUICE_CAP, "and closes again, its wall intact")
	# resonance: heavy drilling in the Crystal Hollows brings the ceiling down
	var g: TerrainGrid = m.grid
	var crystal := Vector2i(-1, -1)
	for rc: Vector2i in m.data["route"]:
		if g.get_stratum(rc.x, rc.y) == Balance.Z_CRYSTAL and not g.is_solid(rc.x, rc.y) and g.is_solid(rc.x, rc.y + 1):
			crystal = rc
			break
	t.check(crystal.x >= 0, "the route crosses the Crystal Hollows")
	_teleport(m, crystal)
	await t._frames(4)
	ze.on_drill(crystal + Vector2i(0, 1), 100.0 / Balance.RESONANCE_DRILL * 0.7)
	await t._frames(2)
	t.check(ze.resonance >= Balance.RESONANCE_WARN and ze._hum_warned, "drilling there makes the crystals hum (%.0f)" % ze.resonance)
	var pend0: int = m.collapse.pending.size()
	ze.resonance = 105.0
	await t._frames(2)
	t.check(m.collapse.pending.size() > pend0 and ze.resonance < 10.0, "at the peak, ceiling rock nearby shakes loose (%d cells)" % (m.collapse.pending.size() - pend0))
	ze.on_drill(Vector2i(5, 12), 1000.0)
	t.check(ze.resonance < 20.0, "drilling outside the Crystal Hollows doesn't feed it")
	await t._frames(60)
	ze.resonance = 50.0
	await t._frames(60)
	t.check(ze.resonance < 50.0, "the hum fades when you ease off")
	Game.goto("title", true)
	await _settle(t)
