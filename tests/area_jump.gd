extends RefCounted

const Travel := preload("res://src/world/area_jump.gd")


static func _click(t: Node, button: Button) -> void:
	# Android emulates the primary pointer on GUI controls.
	var viewport := t.get_viewport()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		viewport.push_input(event, true)


static func _button(menu: Node, title: String) -> Button:
	for b in menu.jump_panel.find_children("*", "Button", true, false):
		if b.text == title:
			return b
	return null


static func missing_landings(d: Dictionary) -> Array[int]:
	var missing: Array[int] = []
	for z in Balance.BIOME_COUNT:
		if Travel.find_floor(d, z) == Travel.NONE:
			missing.append(z)
	for i in Settlements.sites(d).size():
		if Travel.site_floor(d, i) == Travel.NONE:
			missing.append(Travel.WORKSHOP + i)
	return missing


static func run(t: Node) -> void:
	t.section("Paused area travel in each topology")
	for s in [7, 9, 21]:
		Game.contract = Balance.CONTRACTS[0].duplicate()
		Game.contract.seed = s
		Settings.values["perf_record"] = s == 9
		Game.start_run()
		await t.wait_for_load()
		await t._frames(5)
		var m: Node = Game.current
		var menu: Node = m.pause_menu
		var p: Player = m.player
		var g: TerrainGrid = m.grid
		var run := Game.run
		p.hp = 69.0
		p.heat = 21.0
		run.cargo = {1: 2}
		run.charges = 1
		var marker := m.data.spawn as Vector2i
		g.set_mat(marker.x - 1, marker.y, Cell.SOFT)
		t.check(not m.jump_to_area(1), "travel requires Pause")
		menu.open()
		await t._frames(3)
		t.check(menu.jump_btn != null and menu.resume_btn.has_focus(), "debug menu available with Resume focused")
		t.check(menu.root.get_global_rect().encloses(menu.panel.get_global_rect()), "Pause fits with or without the performance report")
		_click(t, menu.jump_btn)
		await t._frames(3)
		t.check(menu.jump_panel.visible and menu.jump_back.has_focus(), "pointer opens chooser with Back focused")
		for b in menu.jump_panel.find_children("*", "Button", true, false):
			t.check(menu.root.get_global_rect().encloses(b.get_global_rect()), b.text + " fits the viewport")
		var cancel := InputEventAction.new()
		cancel.action = "ui_cancel"
		cancel.pressed = true
		t.get_viewport().push_input(cancel, true)
		t.check(menu.is_open and menu.panel.visible and menu.jump_btn.has_focus(), "cancel returns to Pause")
		# Activate the focused button with the same UI action as Enter / pad A.
		for down in [true, false]:
			var accept := InputEventAction.new()
			accept.action = "ui_accept"
			accept.pressed = down
			t.get_viewport().push_input(accept, true)
		t.check(menu.jump_panel.visible, "focus activation opens chooser")
		var before := p.position
		var relay: Vector2i = m.data.relay
		for dx in range(-Balance.JUMP_STATION_RADIUS, Balance.JUMP_STATION_RADIUS + 1):
			g.set_water(relay.x + dx, relay.y, 8)
		menu._jump(Balance.Z_SPORE)
		t.check(p.position == before and menu.is_open and menu.jump_panel.visible and menu.jump_note.text.contains("safe"), "flooded deck refuses travel and stays paused")
		for dx in range(-Balance.JUMP_STATION_RADIUS, Balance.JUMP_STATION_RADIUS + 1):
			if dx != 0:
				g.set_water(relay.x + dx, relay.y, 0)
		var choices := Travel.destinations(m)
		t.check(choices.size() == 6 + Settlements.sites(m.data).size() and not m.jump_to_area(88), "five zones plus the one-way lift")
		for z in [1, 3, 4, 2, 0, 5]:
			if not menu.is_open:
				menu.open()
				menu.jump_btn.pressed.emit()
			await t._frames(3)
			p.on_ladder = true
			p.fall_peak = 600.0
			p.velocity = Vector2(150, 600)
			p.water_drift = Vector2(60, 0)
			var hp := p.hp
			var heat := p.heat
			var run_time: float = run.time
			var label: String = choices[z]
			var b := _button(menu, label)
			t.check(b != null, "button for " + label)
			if b == null:
				menu.close()
				continue
			_click(t, b)
			var c := p.feet_cell()
			var biome: int = Balance.Z_ENGINE if z == Balance.Z_FIRST else z
			print("  seed %d %s at %s" % [s, label, c])
			t.check(not t.get_tree().paused and not menu.is_open and m.presented_zone == biome, label + " updates the HUD and resumes")
			t.check(Travel._safe(g, c, biome, m) and (z != 1 or c != relay), label + " uses a safe deck on the live grid")
			t.check(not p.on_ladder and p.velocity == Vector2.ZERO and p.water_drift == Vector2.ZERO and p.fall_peak == 0, "no motion carries over")
			t.check(is_same(Game.run, run) and m.grid == g and run.seed == s and hp == p.hp and heat == p.heat and run.time == run_time, "same dive, hull, heat and clock")
			t.check(run.cargo == {1: 2} and run.charges == 1 and g.get_mat(marker.x - 1, marker.y) == Cell.SOFT, "cargo, ammunition and terrain edit retained")
			if menu.is_open:
				menu.close()
			await t._frames(5)
			t.check(p.is_on_floor() and p.hp == hp and p.feet_cell() == c, label + " settles without impact")
			if z == Balance.Z_FIRST:
				t.check(m.nearest_interactable(p).get("kind") == "descent" and m.stage == "mine", "one-way transition still needs confirmation")
				m.player_interact(p)
				t.check(m.descent_prompt.is_open, "the normal warning appears")
				m.descent_prompt.close()
		if s == 21:
			Game.descend(p.hp, g.h)
			await t.wait_for_load()
			await t._frames(4)
			m = Game.current
			menu = m.pause_menu
			menu.open()
			t.check(Travel.destinations(m).keys() == [Balance.Z_FIRST] and not m.jump_to_area(0), "deep stage cannot go back up")
			t.check(m.jump_to_area(Balance.Z_FIRST) and m.grid.w == 200 and m.grid.h == 120 and m.depth_offset == 336, "deep arrival keeps the stage and cumulative depth")
			menu.close()
		await Game.goto("title", true)
	t.section("No area jumps in practice or missions")
	for stage in ["practice", "mission"]:
		if stage == "practice":
			Game.start_practice()
		else:
			t.check(Game.start_mission("lake"), "lake opened")
		await t.wait_for_load()
		var m: Node = Game.current
		m.pause_menu.open()
		t.check(m.stage == stage and not m.pause_menu.jump_btn and not m.jump_to_area(0), stage + " is excluded")
		m.pause_menu.close()
		await Game.goto("title", true)
