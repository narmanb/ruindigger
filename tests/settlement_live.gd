extends RefCounted

const Travel := preload("res://src/world/area_jump.gd")
const MenuTest := preload("res://tests/area_jump.gd")


static func run(t: Node) -> void:
	t.section("V6 single workshop on the live player controller")
	for seed_value in [7, 9, 21]:
		Game.contract = Balance.CONTRACTS[0].duplicate()
		Game.contract.seed = seed_value
		Game.start_run()
		await t.wait_for_load()
		await t._frames(4)
		var m: Node = Game.current
		var p: Player = m.player
		var g: TerrainGrid = m.grid
		var tag := "seed %d " % seed_value
		t.check(m.data.has("settlement"), tag + "prototype exists")
		if not m.data.has("settlement"):
			continue
		var site: Dictionary = m.data.settlement
		var room: Rect2i = site.rect
		var mouth: Vector2i = site.mouth
		var centre: Vector2i = site.centre
		print(tag, site)
		var menu: Node = m.pause_menu
		menu.open()
		menu.jump_btn.pressed.emit()
		await t._frames(3)
		var button := MenuTest._button(menu, "WORKSHOP")
		t.check(button != null, tag + "debug destination")
		for dx in range(-2, 3):
			g.set_water(centre.x + dx, centre.y, 8)
		t.check(not m.jump_to_area(Travel.WORKSHOP), tag + "reject flooded landing")
		for dx in range(-2, 3):
			g.set_water(centre.x + dx, centre.y, 0)
		MenuTest._click(t, button)
		t.check(not menu.is_open and room.has_point(p.feet_cell()), tag + "pointer jump")
		if menu.is_open:
			menu.close()
		# Only the start is positioned. Drive the unmodified controller across
		# the threshold and back without any drill, jump or ladder actions.
		p.relocate(mouth)
		p.input_override = {"x": 0.0}
		await t._frames(5)
		var far := room.end.x - 2 if mouth.x < room.position.x else room.position.x + 1
		await _cross(t, p, far, tag + "enter")
		await _cross(t, p, mouth.x, tag + "leave")
		var drilled := false
		for x in range(room.position.x + 1, room.end.x - 1):
			var c := Vector2i(x, room.end.y)
			if g.get_mat(x, c.y) == Cell.SOFT:
				drilled = m.damage_cell(c, 999.0, 0, false, "drill").broken
				break
		print(tag, "undercut=", drilled)
		if seed_value == 7:
			t.check(drilled, tag + "drilled sediment beneath the retained floor")
		await t._frames(90)
		var stable := true
		for x in range(room.position.x, room.end.x):
			stable = stable and g.is_solid(x, mouth.y + 1) and not g.get_water(x, mouth.y)
			stable = stable and m.collapse.stress.preserved(Vector2i(x, mouth.y + 1))
		t.check(stable, tag + "floor remains dry and supported after disturbance")
		await _cross(t, p, centre.x, tag + "re-enter")
		await _cross(t, p, mouth.x, tag + "return")
		await Game.goto("title", true)


static func _cross(t: Node, p: Player, column: int, tag: String) -> void:
	var goal := (column + 0.5) * Balance.CELL
	var start_y := p.global_position.y
	var side := signf(goal - p.global_position.x)
	p.input_override = {"x": side}
	for tick in 220:
		if (goal - p.global_position.x) * side <= 1:
			break
		await t._frames(1)
	p.input_override = {"x": 0.0}
	t.check(absf(goal - p.global_position.x) < 5 and absf(p.global_position.y - start_y) < 2 and p.is_on_floor(), tag)
