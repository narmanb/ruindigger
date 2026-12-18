extends RefCounted
## Dive modifiers added in 0.36.0: ROTTEN ROCK, RESTLESS and the extreme ones
## (PITCH BLACK, GLASS HULL, NO SCAFFOLD, RISING WATER). suite=modifiers


static func _settle(t: Node) -> void:
	await t._frames(3)
	var guard := 0
	while Game._busy and guard < 600:
		guard += 1
		await t._frames(1)


static func _start(t: Node, mods: Array) -> Node:
	Game.modifiers = mods.duplicate()
	Game.contract = Balance.CONTRACTS[0].duplicate()
	Game.contract["seed"] = 7
	await _settle(t)
	Game.start_run()
	await _settle(t)
	await t._frames(10)
	return Game.current


static func _loose(d: Dictionary) -> int:
	var g: TerrainGrid = d["grid"]
	var n := 0
	for i in g.mat.size():
		if g.mat[i] == Cell.LOOSE:
			n += 1
	return n


static func run(t: Node) -> void:
	t.section("New dive modifiers")
	var c := Game.modded_contract(Balance.CONTRACTS[0], ["pitch", "glass"])
	t.check(c.get("no_lamps", false) and c.get("one_hit", false) and float(c["dark"]) < 0.3 and is_equal_approx(float(c["mod_bonus"]), 1.6), "flags and pay fold into the contract")
	var extreme := 0
	for m: Dictionary in Balance.MODIFIERS:
		if m.get("extreme", false):
			extreme += 1
	t.check(extreme == 4 and Balance.MODIFIERS.size() == 12, "twelve modifiers, four of them extreme")
	# ROTTEN ROCK: more loose rock, same old maps without it
	var plain := MineGenerator.new().generate(11, Balance.CONTRACTS[0])
	var rotten := MineGenerator.new().generate(11, Game.modded_contract(Balance.CONTRACTS[0], ["rotten"]))
	t.check(_loose(rotten) > _loose(plain) * 2 and rotten.valid and not rotten.repairs, "ROTTEN ROCK maps have much more loose rock (%d vs %d) and stay valid" % [_loose(rotten), _loose(plain)])
	# PITCH BLACK
	var m: Node = await _start(t, ["pitch"])
	var lamps := 0
	for n: Node in m.entity_root.get_children():
		if n is Entities.Lamp:
			lamps += 1
	t.check(lamps == 0, "PITCH BLACK: no lamps in the mine")
	# GLASS HULL
	var pl: Player = m.player
	m = await _start(t, ["glass"])
	pl = m.player
	pl.take_damage(1.0, Vector2.INF, "test")
	t.check(pl.dead or pl.hp <= 0.0, "GLASS HULL: a 1-point scratch wrecks the digger")
	# NO SCAFFOLD
	m = await _start(t, ["no_scaffold"])
	m.add_scaffold(20)
	t.check(int(Game.run.get("scaffold", -1)) == 0 and m.scaffold_cap() == 0, "NO SCAFFOLD: the rubble ladder never fills")
	# RESTLESS
	m = await _start(t, ["restless"])
	await t._frames(5)
	t.check(m.pressure.value >= 32.0 and m.pressure.tier >= 1, "RESTLESS: the mine starts and stays RUMBLING (%.0f)" % m.pressure.value)
	# RISING WATER: skip the grace period and watch it pour
	m = await _start(t, ["rising"])
	var rw: RisingWater = m.rising
	t.check(rw != null, "RISING WATER: the leak system runs")
	var w0: int = m.water.total()
	rw.t = Balance.RISING_GRACE - 0.1
	rw.next_t = Balance.RISING_GRACE
	await t._frames(120)
	t.check(rw.opened >= 1 and rw.added > 0 and m.water.total() > w0, "a leak opens near you and pours water (%d units)" % rw.added)
	rw.added = Balance.RISING_CAP
	var before: int = rw.opened
	rw.next_t = rw.t
	await t._frames(10)
	t.check(rw.opened == before, "no more leaks once the stage's cap is reached")
	m = await _start(t, [])
	t.check(m.rising == null and int(Game.run.get("scaffold", 0)) > 0, "a plain dive has none of this")
	Game.modifiers = []
	Game.goto("title", true)
	await _settle(t)
