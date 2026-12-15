extends RefCounted

const Travel := preload("res://src/world/area_jump.gd")
const MenuTest := preload("res://tests/area_jump.gd")
# V7 fixtures (Standard Survey): every faction, two-site dives, mirrored rooms.
#  1: raider camp entered from the right, jail on the left (Spore Veins)
#     + lizardfolk terraces entered from the right (Dustworks)
#  8: lizardfolk terraces (Spore Veins) + a five-building molefolk village
# 22: molefolk village entered from the right, with a mushroom farm
const V7_SEEDS := [1, 8, 22]
# V8 fixtures (Standard Survey), villages on a held deep-zone site:
#  2: raider camp in the Drowned Aqueducts + molefolk village (Dustworks)
#  4: lizardfolk terraces in the Crystal Hollows + molefolk village (Dustworks)
# 37: molefolk village in the Crystal Hollows
const V8_SEEDS := [2, 4, 37]


static func run(t: Node) -> void:
	t.section("V6 single workshop on the live player controller")
	for seed_value in [7, 9, 21]:
		await _dive(t, seed_value, MineGenerator.WORKSHOP)
	t.section("V7 faction settlements on the live player controller")
	var factions := {}
	for seed_value in V7_SEEDS:
		for f in await _dive(t, seed_value, MineGenerator.SETTLEMENTS):
			factions[f] = true
	t.check(factions.size() == Balance.SETTLEMENT_FACTIONS.size(), "fixtures cover every faction")
	t.section("V8 deep-zone villages on the live player controller")
	var deep := {}
	for seed_value in V8_SEEDS:
		for f in await _dive(t, seed_value, MineGenerator.VERSION):
			deep[f] = true
		var d := MineGenerator.new().generate(seed_value, Balance.CONTRACTS[0], MineGenerator.VERSION)
		var held: Dictionary = d.get("village_reserve", {})
		var first: Dictionary = Settlements.sites(d)[0] if not Settlements.sites(d).is_empty() else {}
		t.check(not held.is_empty() and not first.is_empty() and first.zone == held.zone and first.zone in Balance.SETTLEMENT_DEEP_ZONES,
				"seed %d: the first village stands on the held deep site" % seed_value)
	t.check(deep.size() == Balance.SETTLEMENT_FACTIONS.size(), "deep fixtures cover every faction")


static func _dive(t: Node, seed_value: int, version: int) -> Array:
	Game.contract = Balance.CONTRACTS[0].duplicate()
	Game.contract.seed = seed_value
	Game.contract.generation_version = version
	Game.start_run()
	await t.wait_for_load()
	await t._frames(4)
	var m: Node = Game.current
	var tag := "v%d seed %d " % [version, seed_value]
	var sites := Settlements.sites(m.data)
	t.check(m.data.version == version and not sites.is_empty(), tag + "settlement exists")
	var found := []
	for i in sites.size():
		await _site(t, m, i, "%s%s " % [tag, Settlements.label(sites[i]).to_lower()], seed_value == 7 and version == MineGenerator.WORKSHOP)
		found.append(Settlements.faction(sites[i]))
	var art := m.get_tree().get_nodes_in_group("settlement_art")
	t.check(art.size() == sites.size(), tag + "one background per site")
	await Game.goto("title", true)
	return found


static func _site(t: Node, m: Node, index: int, tag: String, undercut: bool) -> void:
	var p: Player = m.player
	var g: TerrainGrid = m.grid
	var site: Dictionary = Settlements.sites(m.data)[index]
	var room: Rect2i = site.rect
	var mouth: Vector2i = site.mouth
	var centre: Vector2i = site.centre
	print(tag, site)
	var menu: Node = m.pause_menu
	menu.open()
	menu.jump_btn.pressed.emit()
	await t._frames(3)
	var button := MenuTest._button(menu, Settlements.label(site))
	t.check(button != null, tag + "debug destination")
	# Every cell travel may try: the street centre, and for hostile villages
	# the gateway and the approach just outside it first.
	var tries: Array[Vector2i] = []
	for dx in range(-3, 4):
		tries.append(centre + Vector2i(dx, 0))
	if Factions.hostile(Settlements.faction(site), "player"):
		for x in Settlements.gate_cols(site):
			tries.append(Vector2i(x, mouth.y))
		for k in 3:
			tries.append(mouth + Vector2i(k * (-1 if Settlements.gate_left(site) else 1), 0))
	for c in tries:
		g.set_water(c.x, c.y, 8)
	t.check(not m.jump_to_area(Travel.WORKSHOP + index), tag + "reject flooded landing")
	for c in tries:
		g.set_water(c.x, c.y, 0)
	if button:
		MenuTest._click(t, button)
	var jail: Rect2i = site.get("jail", Rect2i())
	t.check(not menu.is_open and room.has_point(p.feet_cell()) and not jail.has_point(p.feet_cell()), tag + "pointer jump")
	if menu.is_open:
		menu.close()
	if site.has("jail"):
		t.check(room.encloses(jail) and (jail.position.x == room.position.x) == (mouth.x >= room.end.x), tag + "jail bay at the inner end")
	# Only the start is positioned. Drive the unmodified controller across
	# the threshold and back without any drill, jump or ladder actions.
	p.relocate(mouth)
	p.input_override = {"x": 0.0}
	await t._frames(5)
	var far := room.end.x - 2 if mouth.x < room.position.x else room.position.x + 1
	await _cross(t, p, far, tag + "enter")
	t.check(m._visited_sites.has(index), tag + "discovery banner")
	await _cross(t, p, mouth.x, tag + "leave")
	var drilled := false
	for x in range(room.position.x + 1, room.end.x - 1):
		var c := Vector2i(x, room.end.y)
		if g.get_mat(x, c.y) == Cell.SOFT:
			drilled = m.damage_cell(c, 999.0, 0, false, "drill").broken
			break
	print(tag, "undercut=", drilled)
	if undercut:
		t.check(drilled, tag + "drilled sediment beneath the retained floor")
	await t._frames(90)
	var stable := true
	for x in range(room.position.x, room.end.x):
		stable = stable and g.is_solid(x, mouth.y + 1) and not g.get_water(x, mouth.y)
		stable = stable and m.collapse.stress.preserved(Vector2i(x, mouth.y + 1))
	t.check(stable, tag + "floor remains dry and supported after disturbance")
	await _cross(t, p, centre.x, tag + "re-enter")
	await _cross(t, p, mouth.x, tag + "return")


static func _cross(t: Node, p: Player, column: int, tag: String) -> void:
	var goal := (column + 0.5) * Balance.CELL
	var start_y := p.global_position.y
	var side := signf(goal - p.global_position.x)
	p.input_override = {"x": side}
	for tick in 260:
		if (goal - p.global_position.x) * side <= 1:
			break
		await t._frames(1)
	p.input_override = {"x": 0.0}
	t.check(absf(goal - p.global_position.x) < 5 and absf(p.global_position.y - start_y) < 2 and p.is_on_floor(), tag)
