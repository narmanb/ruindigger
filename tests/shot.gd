extends Node
## Screenshot harness (needs a display, e.g. xvfb-run):
## godot --path . res://tests/shot.tscn -- screen=mine seed=7 frames=90 out=/tmp/a.png [drill_down=1] [teleport=x,y] [pause jump] [area=0..5]

var args := {}
var frame := 0
var target := 90
var wall_times: Array[float] = []
var physics_times: Array[float] = []
var previous_us := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	target = int(args.get("frames", "90"))
	var screen: String = args.get("screen", "mine")
	if screen == "results":
		Game.last_result = {"extracted": args.get("ok", "1") == "1", "cause": "burrow crawler", "cargo": {1: 9, 2: 4, 3: 2, 5: 3},
			"credits": 200, "relic": true, "relic_bonus": 260, "depth": 388, "kills": 3, "time": 612.0, "seed": 4242, "contract": "STANDARD SURVEY",
			"summary": ["Killed by burrow crawler in Forgotten Engine, 10:12 in.", "Last 10 s: burrow crawler 18, falling rubble 9.", "Damage taken: 61 (burrow crawler 30, toxic gas 22, falling rubble 9)."] if args.get("ok", "1") != "1" else ["Out in 10:12.", "Damage taken: 61 (burrow crawler 30, toxic gas 22, falling rubble 9)."],
			"records": ["best haul", "best depth"] if args.get("ok", "1") == "1" else []}
	# hintdemo=1: a fresh save's hints, shown at once; codex=1: the codex screen
	if args.has("hintdemo") or args.has("codex"):
		Progress.hints_seen.clear()
		Progress.codex.clear()
		for k in ["creature:crawler", "creature:brute", "creature:eel", "hazard:water", "hazard:gas", "explosive:charge", "relic:charm", "zone:0", "zone:1"]:
			Progress.codex.append(k)
	# slots=charge,rocket: pack these explosives (second may be empty)
	if args.has("slots"):
		var sl: PackedStringArray = String(args["slots"]).split(",")
		Progress.slots = [sl[0], sl[1] if sl.size() > 1 else ""]
		for k: String in Progress.slots:
			if k != "":
				Progress.explosives[k] = 3
	# perf=1: record performance (the pause menu shows the report buttons)
	if args.has("perf"):
		Settings.set_value("perf_record", true)
	# visitor=1: a freed captive waits in the outpost yard
	if args.has("visitor"):
		Progress.visitors = [{"look": int(args["visitor"]), "dives": 0}]
	if screen == "practice":
		Settings.path = "user://practice_shot.cfg"
		Settings.set_value("structural_physics", int(args.get("stress", 2)))
		await get_tree().process_frame
		await Game.goto("title", true)
		Game.start_practice()
	elif screen == "mission":
		for need: String in Balance.mission(String(args.get("mission", "lake"))).get("needs", {}).get("after", []):
			if not Progress.mission_done(need):
				Progress.missions_done.append(need)
		Game.start_mission.call_deferred(String(args.get("mission", "lake")), int(args.get("seed", 0)))
	elif screen == "mine":
		Game.contract = Game.contract_offers[0]
		Game.contract["seed"] = int(args.get("seed", "7"))
		Game.start_run.call_deferred()
	else:
		Game.goto.call_deferred(screen, true)


var _deep_started := false


func _process(_d: float) -> void:
	if Game._busy or not Game.current:
		if args.has("loading") and Game._job and Game._job.running():
			frame += 1
			if frame == target:
				get_viewport().get_texture().get_image().save_png(args["loading"])
				frame = 0
				args.erase("loading")
		return
	# deep=1: descend first, then restart the frame count in the deep stage
	if args.has("deep"):
		var cur: Node = Game.current
		if not _deep_started:
			if cur and cur.get("player") != null:
				_deep_started = true
				Game.descend(100.0, Balance.MAP_H)
			return
		if cur == null or cur.get("stage") != "deep" or cur.get("player") == null:
			return
	frame += 1
	if args.has("profile"):
		var now := Time.get_ticks_usec()
		if frame > 30 and previous_us > 0:
			wall_times.append((now - previous_us) / 1000.0)
			physics_times.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		previous_us = now
	var mine: Node = Game.current
	# gif=DIR: scripted walk, drill and jump; saves a crop around the player
	# every second frame from frame 30 to frame 210 as DIR/fNNN.png.
	if args.has("gif") and mine and mine.get("player") != null and frame >= 30:
		var t := frame - 30
		var o := {"x": 0.0}
		if t < 40:
			o = {"x": -1.0}
		elif t < 75:
			o = {"x": -1.0, "drill": true}
		elif t < 100:
			o = {"x": 1.0}
		elif t < 125:
			o = {"drill": true, "y": -1.0}
		elif t < 150:
			o = {"x": 1.0, "jump": t < 135, "jump_just": t == 125}
		else:
			o = {"drill": true, "y": 1.0}
		mine.player.input_override = o
		mine.player.invuln = 99.0
		if t % 2 == 0 and t <= 180:
			var img := get_viewport().get_texture().get_image()
			var sp: Vector2 = get_viewport().get_canvas_transform() * mine.player.global_position
			sp *= Vector2(img.get_size()) / get_viewport().get_visible_rect().size
			var r := Rect2i(Vector2i(sp) - Vector2i(110, 90), Vector2i(220, 150)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
			img.get_region(r).save_png("%s/f%03d.png" % [args["gif"], t])
		if t > 180:
			get_tree().quit()
		return
	if args.has("relay") and frame == 4:
		mine._open_panel(mine._works_panel())
	if args.has("pour") and frame == 6:
		var rig: WorksRig = mine.works
		for x in mine.data.witnesses[0].turns:
			rig.use(x)
		rig.use(WorksPlan.LAUNCH[1])
		if args.has("bonus"):
			mine.player.position.x = 46.5 * Balance.CELL
	if args.has("wildlife") and frame == 24:
		_wildlife(mine, args.wildlife)
	if args.has("wildlife") and frame == target:
		for e: Crawler in mine.enemies:
			print("WILDLIFE ", e.species, " ", Habitat.Intent.keys()[e.habitat.intent], " ", e.cell)
	if args.has("cut") and mine.get("stage") == "practice":
		var roof := RockPractice.FIRST
		if frame >= int(args.cut):
			if mine.grid.is_solid(roof.x, roof.y + 1):
				mine.player.input_override = {"drill": true, "x": 1.0}
			elif mine.player.global_position.x > (roof.x - 2) * Balance.CELL:
				mine.player.input_override = {"x": -1.0}
			else:
				mine.player.input_override = {"x": 0.0}
		if frame == target:
			var stress: StructuralStress = mine.collapse.stress
			print("PRACTICE mode=%d checks=%d warnings=%s drops=%d hp=%.1f" % [stress.level, stress.checks, stress.warnings, stress.dropped, mine.player.hp])
	# allrelics=1: hold every run relic; cargo_open=1: show the cargo manifest
	if frame == 15 and mine and mine.get("player") != null and args.has("allrelics"):
		for info: Dictionary in Balance.RUN_RELICS:
			(Game.run["relics"] as Array).append(info["id"])
	if frame == 18 and mine and mine.get("hud") != null and args.has("cargo_open"):
		mine.hud.open_cargo()
	if frame == 30 and mine and mine.get("hud") != null and args.has("cargo_open") and args.has("cargo_end"):
		var cs: Node = mine.hud.cargo_screen
		if cs and cs.get("scroll") != null:
			cs.scroll.scroll_vertical = 100000
	# brute=N / flier=N: put one N cells to the right of the digger (flier: and 3 up)
	if frame == 22 and mine and mine.get("player") != null and mine.has_method("spawn_brute"):
		var pcell: Vector2i = mine.grid.world_to_cell(mine.player.global_position)
		if args.has("brute"):
			var bx := pcell.x + int(args["brute"])
			for x in range(pcell.x + 1, bx + 4):
				for y in range(pcell.y - 3, pcell.y + 1):
					mine.grid.set_mat(x, y, Cell.AIR)
				mine.grid.set_mat(x, pcell.y + 1, Cell.HARD)
			var br: Brute = mine.spawn_brute(Vector2i(bx, pcell.y))
			br.facing = -1
			if args.has("brute_state"):
				br.set_physics_process(false)
				br.state = int(args["brute_state"])
				br.state_t = 0.3
				br._visual()
		# pooldemo=1: an eel in a small pool and a slag salamander beside it
		if args.has("pooldemo"):
			for x in range(pcell.x + 1, pcell.x + 12):
				for y in range(pcell.y - 4, pcell.y + 1):
					mine.grid.set_mat(x, y, Cell.AIR)
				for y in range(pcell.y + 1, pcell.y + 4):
					mine.grid.set_flag(x, y, Cell.F_PROTECTED, false)
					mine.grid.set_mat(x, y, Cell.HARD)
			for x in range(pcell.x + 3, pcell.x + 7):
				for y in range(pcell.y + 1, pcell.y + 3):
					mine.grid.set_mat(x, y, Cell.AIR)
					mine.grid.set_water(x, y, Balance.WATER_MAX)
			var ee: Crawler = mine.spawn_kin("eel", pcell + Vector2i(5, 1))
			ee.facing = -1
			ee.set_physics_process(false)
			ee._visual()
			var ss: Crawler = mine.spawn_kin("slag", pcell + Vector2i(9, 0))
			ss.facing = -1
			ss.set_physics_process(false)
			ss._visual()
		# kin=burrower,eater,spore: line them up to the right of the digger
		if args.has("kin"):
			var names: PackedStringArray = String(args["kin"]).split(",")
			for x in range(pcell.x + 1, pcell.x + 3 + names.size() * 3):
				for y in range(pcell.y - 4, pcell.y + 1):
					mine.grid.set_mat(x, y, Cell.AIR)
				mine.grid.set_mat(x, pcell.y + 1, Cell.HARD)
			for i in names.size():
				var kc := pcell + Vector2i(3 + i * 3, -2 if names[i] == "spore" else 0)
				var kn: Crawler = mine.spawn_kin(names[i], kc)
				kn.facing = -1
				kn.set_physics_process(false)
				if names[i] == "eater":
					kn.carrying = true
				kn._visual()
				kn.queue_redraw()
		if args.has("flier"):
			mine.spawn_flier(pcell + Vector2i(int(args["flier"]), -3)).set_physics_process(false)
	# sluice=1: the nearest Aqueduct sluice starts its cycle at once
	if frame == 20 and mine and args.has("sluice") and mine.get("zone_events") != null:
		for sl in mine.zone_events.sluices:
			sl.t = 0.0
	# cx=X cy=Y: stand on cell (X, Y) (the cell your feet are in)
	if frame == 18 and mine and mine.get("player") != null and args.has("cx"):
		mine.player.global_position = Vector2(int(args["cx"]) * 16 + 8, (int(args["cy"]) + 1) * 16 - Player.HALF.y - 0.5)
		mine.player.velocity = Vector2.ZERO
		# explosives=1: a row of every explosive and gadget, frozen in air beside the digger
	if frame == 20 and mine and mine.get("player") != null and args.has("explosives"):
		var ep: Vector2 = mine.player.global_position + Vector2(-60, -34)
		var row: Array[Node] = []
		for kind: String in ["charge", "sticky", "remote"]:
			row.append(mine.spawn_charge(ep + Vector2(row.size() * 20, 0), Vector2.ZERO, kind))
		mine.spawn_shear(ep + Vector2(row.size() * 20, 0), Vector2.ZERO)
		row.append(mine.entity_root.get_child(mine.entity_root.get_child_count() - 1))
		row.append(mine.spawn_mine(ep + Vector2(row.size() * 20, 0)))
		row.append(mine.spawn_lure(ep + Vector2(row.size() * 20, 0), Vector2.ZERO))
		var cr := Hazards.Cryo.new()
		cr.mine = mine
		cr.position = ep + Vector2(row.size() * 20, 0)
		mine.entity_root.add_child(cr)
		row.append(cr)
		row.append(mine.spawn_rocket(ep + Vector2(row.size() * 20 + 10, 0), Vector2i(1, 0)))
		for n: Node in row:
			n.set_physics_process(false)
		# objects=1 adds a row of the outpost-less objects below it
		if args.has("objects"):
			var op: Vector2 = ep + Vector2(0, -40)
			var v := Entities.Valve.new()
			v.mine = mine
			v.position = op
			mine.entity_root.add_child(v)
			var v2 := Entities.Valve.new()
			v2.mine = mine
			v2.system = "coolant"
			v2.open = true
			v2.position = op + Vector2(22, 0)
			mine.entity_root.add_child(v2)
			var lv := Entities.BridgeSwitch.new()
			lv.mine = mine
			lv.hot = true
			lv.position = op + Vector2(46, 0)
			mine.entity_root.add_child(lv)
			for k in 6:
				var ks := ZoneKeepsake.new()
				ks.mine = mine
				ks.id = k
				ks.position = op + Vector2(72 + k * 18, -8)
				mine.entity_root.add_child(ks)
				ks.set_process(false)
			for k in 4:
				var wp := WaterProp.new()
				wp.mine = mine
				wp.configure(["crate", "canister", "stone", "scrap"][k])
				wp.position = op + Vector2(186 + k * 16, -6)
				wp.freeze = true
				mine.entity_root.add_child(wp)
			var bo := Hazards.Bolt.new()
			bo.mine = mine
			bo.dir = Vector2i.UP
			bo.position = op + Vector2(260, -6)
			mine.entity_root.add_child(bo)
	# at_green=N: stand by the Nth greenery patch; at_bed=1: on the lift ledge
	if frame == 20 and mine and mine.get("player") != null and (args.has("at_green") or args.has("at_bed")):
		var spot := Vector2.ZERO
		if args.has("at_bed"):
			spot = mine.grid.cell_center(mine.data["mission_lift"]) + Vector2(-4, 0)
		else:
			var k := 0
			for e in mine.data.get("entities", []):
				if e["type"] == "greenery":
					if k == int(args["at_green"]):
						spot = mine.grid.cell_center(e["cell"])
					k += 1
		if spot != Vector2.ZERO:
			mine.player.global_position = spot + (Vector2(-20, 0) if args.has("at_green") else Vector2.ZERO)
			mine.camera.global_position = mine.player.global_position
			mine.camera.reset_smoothing()
	# diagdemo=N: a sediment wall ahead of the digger, climbed with the DIAG
	# drill from frame 25 to frame N
	if mine and mine.get("player") != null and args.has("diagdemo"):
		var dp: Player = mine.player
		if frame == 22:
			var f := dp.feet_cell()
			for x in range(f.x - 3, f.x + 14):
				for y in range(f.y - 12, f.y + 3):
					mine.grid.set_flag(x, y, Cell.F_PROTECTED, false)
					mine.grid.set_mat(x, y, Cell.AIR if (y <= f.y and x <= f.x) else Cell.SOFT)
			dp.facing = 1
		if frame >= 25 and frame < int(args["diagdemo"]):
			dp.input_override = {"drill_diag": true}
			dp.heat = 0.0
		elif frame >= int(args["diagdemo"]):
			dp.input_override = {"drill_diag": true}
	if frame == 20 and args.has("area") and mine.get("pause_menu") != null:
		mine.pause_menu.open()
		mine.pause_menu.jump_btn.pressed.emit()
		mine.pause_menu._jump(int(args.area))
		print("Area arrival ", mine.presented_zone, " at ", mine.player.feet_cell())
	if frame == 20 and mine and mine.get("player") != null and args.has("teleport"):
		var p: PackedStringArray = args["teleport"].split(",")
		mine.player.global_position = Vector2(float(p[0]) * 16 + 8, float(p[1]) * 16)
		mine.camera.reset_smoothing()
	# town=raiders|molefolk|lizardfolk [town_at=mouth|center|inner]: stand in that faction's first
	# settlement (frame 20) and draw nothing else of note. Seeds: raiders 2, molefolk 22.
	if frame == 20 and mine and mine.get("player") != null and args.has("town"):
		for site: Dictionary in Settlements.sites(mine.data):
			if Settlements.faction(site) == args["town"]:
				var room: Rect2i = site.rect
				var c := Vector2i(room.get_center().x, room.end.y - 1)
				match String(args.get("town_at", "center")):
					"mouth": c = site.mouth
					"inner": c = Vector2i(room.end.x - 3 if site.mouth.x < room.position.x else room.position.x + 3, room.end.y - 1)
				mine.player.global_position = Vector2((c.x + 0.5) * 16, (c.y + 1) * 16 - Player.HALF.y)
				mine.player.velocity = Vector2.ZERO
				mine.player.invuln = 1e9
				mine.camera.reset_smoothing()
				break
	# hold=key:value;key:value from frame hold_at (default 25): keep player input
	# pressed, e.g. hold=drill:1;y:1 to drill straight down, hold=x:1 to run right.
	if mine and mine.get("player") != null and args.has("hold") and frame >= int(args.get("hold_at", "25")):
		var o := {}
		for part: String in String(args["hold"]).split(";"):
			var kv := part.split(":")
			o[kv[0]] = true if kv[0] in ["drill", "drill_diag", "jump"] and kv[1] == "1" else float(kv[1])
		mine.player.input_override = o
		mine.player.invuln = 99.0
	# rescue=N (chunk G): clear the raider crews at frame 21, free the captives at frame N.
	if mine and args.has("rescue") and mine.get("rescues") != null:
		if frame == 21:
			for g in mine.garrisons.guards.duplicate():
				g.last_hit = "gas"
				g.hit(9999.0, g.global_position, false)
		if frame == int(args["rescue"]):
			for v in mine.rescues.camps():
				mine.rescues.jails[v].lock_hp = 0.0
				mine.rescues._release(v, mine.player)
	if frame == 20 and mine and args.has("deep") and mine.get("data") != null:
		var names: Array = []
		for lm in mine.data.get("landmarks", []):
			if lm.has("name"):
				names.append(lm["name"])
		print("VAULTS ", names, " furnished ", mine.data.get("furnished", 0))
		for district in mine.data.get("city", {}).get("districts", []):
			if district.kind != args.get("district", ""):
				continue
			var r: Rect2i = district.rect
			var at := Vector2i(r.get_center().x - 3, r.end.y - 1)
			for bridge in mine.data.bridges:
				if bridge.id == district.id:
					at = bridge.controls[0]
			mine.player.global_position = Vector2((at.x + 0.5) * 16, (at.y + 1) * 16 - Player.HALF.y - 0.5)
			mine.player.velocity = Vector2.ZERO
			mine.player.invuln = 1e9
			mine.camera.reset_smoothing()
	if frame == 32 and mine and args.has("deploy"):
		mine.player_interact(mine.player)
	if frame == 20 and mine and args.has("runrelic") and mine.get("data") != null and not mine.data.get("run_relics", []).is_empty():
		var rc: Vector2i = mine.data["run_relics"][int(args["runrelic"]) % mine.data["run_relics"].size()]["cell"]
		mine.player.global_position = Vector2((rc.x - 2) * 16 + 8, (rc.y + 1) * 16 - Player.HALF.y - 0.5)
		mine.player.invuln = 1e9
		mine.camera.reset_smoothing()
	if frame == 20 and mine and args.has("decor") and mine.get("data") != null:
		var nth := int(args.get("nth", "0"))
		for e in mine.data["entities"]:
			if e["type"] == "decor" and e["kind"] == args["decor"]:
				if nth > 0:
					nth -= 1
					continue
				var dc: Vector2i = e["cell"]
				print("DECOR at ", dc, " w ", e["w"], " h ", e["h"])
				mine.player.global_position = Vector2((dc.x + int(e["w"]) / 2) * 16 + 8, (dc.y + 1) * 16 - Player.HALF.y - 0.5)
				mine.player.invuln = 1e9
				mine.camera.reset_smoothing()
				break
	if frame == 20 and mine and args.has("at") and mine.get("data") != null:
		var key: String = args["at"]
		var c: Vector2i = mine.data[key] if mine.data.has(key) else Vector2i(10, 10)
		if key.begins_with("lm:") or key.begins_with("ch:"):
			var want := key.substr(3)
			var pool: Array = mine.data.get("landmarks", []) if key.begins_with("lm:") else mine.data.get("plan", {}).get("chambers", [])
			for item in pool:
				if item.get("kind", item.get("arch", "")) == want or item.get("name", "") == want.replace("_", " "):
					var rr: Rect2i = item["rect"]
					c = Vector2i(rr.position.x + rr.size.x / 2, rr.end.y - 1)
					# stand on the first open cell above solid ground near the centre
					for dy in range(-12, 12):
						var t := Vector2i(c.x, c.y + dy)
						if not mine.grid.is_solid(t.x, t.y) and not mine.grid.is_solid(t.x, t.y - 1) and mine.grid.is_solid(t.x, t.y + 1):
							c = t
							break
					break
		if key == "spring":
			for wf in mine.data.get("water_features", []):
				if wf.get("catch", "") == "spring":
					c = wf.outlet + Vector2i(1, 2)
					break
		if key == "crossing" and mine.data.has("world_plan"):
			var links: Array = mine.data.world_plan.crossings
			if not links.is_empty():
				var cut: Rect2i = links[int(args.get("i", "0"))]
				c = Vector2i(cut.get_center().x, cut.end.y - 1)
		if key == "hall":
			var r: Rect2i = mine.data["halls"][0]
			c = Vector2i(r.position.x - 2, r.end.y - 2)
		if key == "pocket":
			var pr: Rect2i = mine.data["water_pockets"][int(args.get("i", "0"))]
			c = Vector2i(pr.position.x - 3, pr.end.y - 1)
			for yy in range(c.y - 2, c.y + 1):
				for xx in range(c.x - 2, c.x + 1):
					mine.grid.set_mat(xx, yy, Cell.AIR, true)
		if key == "crawler":
			for e in mine.data["entities"]:
				if e["type"] == "crawler":
					c = e["cell"] + Vector2i(4, 0)
					break
		mine.player.global_position = Vector2(c.x * 16 + 8, (c.y + 1) * 16 - 14)
		mine.player.invuln = 999.0
		mine.camera.reset_smoothing()
	# at=spring camera_zoom=1 hide_hud=1 [breach=36] shows the same dam
	# before and after the first drill hit, with the upper pool in view.
	if mine and args.has("hide_hud") and frame == 20 and mine.get("hud") != null:
		mine.hud.hide()
	if mine and args.get("at", "") == "spring" and frame == int(args.get("breach", "-1")):
		for wf in mine.data.water_features:
			if wf.get("catch", "") == "spring":
				mine.damage_cell(wf.outlet, 2.0, 0, false, "drill")
				break
	if mine and args.has("settings") and frame == 25:
		if mine.has_method("_settings"):
			mine._settings()
		elif mine.get("pause_menu") != null:
			mine.pause_menu.open()
			mine.pause_menu._settings()
	if mine and args.has("stress_settings") and frame == 30:
		for button in mine.find_children("*", "Button", true, false):
			if button.text == "TRY ROCK STRESS":
				button.grab_focus()
	if mine and args.has("waterfall") and frame == 20:
		var g: TerrainGrid = mine.grid
		var ox := 22
		var oy := 100
		for y in range(oy - 10, oy + 12):
			for x in range(ox - 12, ox + 16):
				g.set_flag(x, y, Cell.F_PROTECTED | Cell.F_NO_RUBBLE, false)
				var m := Cell.AIR
				if y >= oy + 10 or x <= ox - 11 or x >= ox + 15 or y <= oy - 9:
					m = Cell.HARD
				if y >= oy and y <= oy + 1 and x <= ox:
					m = Cell.HARD   # shelf
				g.set_mat(x, y, m, true)
				g.set_water(x, y, 0)
		g.set_mat(ox, oy - 1, Cell.HARD)
		g.set_mat(ox, oy - 2, Cell.HARD)
		g.set_mat(ox, oy - 3, Cell.HARD)
		if args.has("ledge"):
			for x in range(ox - 10, ox):
				g.set_water(x, oy - 1, 20)
		else:
			for y in range(oy - 5, oy):
				for x in range(ox - 10, ox):
					g.set_water(x, y, Balance.WATER_MAX)
		mine.water.wake_all()
		if args.has("physics"):
			mine.debris.spawn_prop("crate", g.cell_center(Vector2i(ox - 5, oy - 3)))
			mine.debris.spawn_prop("canister", g.cell_center(Vector2i(ox - 8, oy - 2)))
			mine.debris.spawn_prop("stone", g.cell_center(Vector2i(ox + 5, oy + 5)))
			for x in range(ox + 2, ox + 5):
				g.set_mat(x, oy + 5, Cell.SOFT)
		mine.player.global_position = Vector2((ox + 8) * 16, (oy + 10) * 16 - 14)
		mine.player.invuln = 999.0
		mine.camera.reset_smoothing()
	if mine and args.has("waterfall") and frame == 40:
		mine.damage_cell(Vector2i(22, 99), 99.0, 0, false, "shot")
		mine.damage_cell(Vector2i(22, 98), 99.0, 0, false, "shot")
		mine.damage_cell(Vector2i(22, 97), 99.0, 0, false, "shot")
	if mine and args.has("charge") and frame == 40:
		mine.player.input_override = {"charge_just": true, "x": 0.0}
	if frame == 2:
		for k in ["move_control", "touch_mode", "camera_zoom", "stick_size", "gadget_bar_open", "touch_scale", "touch_diag", "game_feel"]:
			if args.has(k):
				Settings.values[k] = Settings._sanitize(k, float(args[k]) if k in ["camera_zoom", "stick_size", "touch_scale"] else int(args[k]))
		Settings.changed.emit()
	if mine and args.has("map") and frame == target - 6 and mine.get("hud") != null:
		for y in range(0, mine.grid.h):
			for x in range(0, mine.grid.w):
				if (x + y * 3) % 7 != 0 and y < int(args["map"]):
					mine.grid.set_flag(x, y, Cell.F_EXPLORED)
					mine.hud.minimap.img.set_pixel(x, y, Minimap.cell_color(mine.grid, x, y))
		mine.hud.open_map()
		if args.has("mapzoom"):
			mine.hud.map_screen.view.zoom_by(float(args["mapzoom"]) / 2.0, Vector2(320, 180))
	# quench=1: open a viewing pocket beside the first quench pair and drill out
	# its divider, so the water pours onto the lava (deep stage)
	if mine and args.has("quench") and frame == 20 and mine.get("data") != null:
		for lm in mine.data.get("landmarks", []):
			if lm["kind"] == "quench_pair":
				var qr: Rect2i = lm["rect"]
				var vx := qr.end.x + 4
				var vy := qr.end.y - 1
				for yy in range(qr.position.y, qr.end.y + 1):
					for xx in range(qr.end.x + 1, qr.end.x + 9):
						mine.grid.set_mat(xx, yy, Cell.AIR if yy < qr.end.y else Cell.HARD, true)
				mine.player.global_position = Vector2(vx * 16 + 8, (vy + 1) * 16 - Player.HALF.y - 0.5)
				mine.player.invuln = 1e9
				mine.camera.global_position = Vector2((qr.get_center().x + 3) * 16, qr.get_center().y * 16)
				mine.camera.reset_smoothing()
				for xx in range(qr.position.x + 1, qr.end.x - 1):
					for dy in [4, 5]:
						mine.damage_cell(Vector2i(xx, qr.position.y + dy), 99.0, 0, false, "shot")
				break
	if mine and args.has("valves") and frame == 22 and mine.get("valves") != null:
		for v in mine.valves:
			v.toggle()
		mine.player.invuln = 1e9
	# sluice=1: open a viewing pocket beside the first sluice and drill a hole
	# in its divider, so the lava pours down into the water pool (deep stage)
	if mine and args.has("sluice") and frame == 20 and mine.get("data") != null:
		for lm in mine.data.get("landmarks", []):
			if lm["kind"] == "sluice":
				var sr: Rect2i = lm["rect"]
				for yy in range(sr.position.y, sr.end.y + 1):
					for xx in range(sr.end.x + 1, sr.end.x + 9):
						mine.grid.set_mat(xx, yy, Cell.AIR if yy < sr.end.y else Cell.HARD, true)
				var vx := sr.end.x + 4
				mine.player.global_position = Vector2(vx * 16 + 8, sr.end.y * 16 - Player.HALF.y - 0.5)
				mine.player.invuln = 1e9
				var cx := sr.position.x + sr.size.x / 2
				for dy in [3, 4]:
					mine.damage_cell(Vector2i(cx, sr.position.y + dy), 99.0, 0, false, "shot")
				break
	# pourtest=1: a lava reservoir over a water pool; pourtest=2: water over a
	# wide lava pool. A purpose-built chamber in the deep stage, so the pour can
	# be watched; a hole is drilled in the divider at frame 30.
	if mine and args.has("pourtest") and frame == 20 and mine.get("lava") != null:
		var g: TerrainGrid = mine.grid
		var ox := 88
		var oy := 58
		var lava_top: bool = args["pourtest"] == "1"
		for y in range(oy, oy + 21):
			for x in range(ox, ox + 24):
				g.set_flag(x, y, Cell.F_PROTECTED | Cell.F_NO_RUBBLE, false)
				g.set_water(x, y, 0)
				g.set_lava(x, y, 0)
				var edge := x == ox or x == ox + 23 or y == oy or y == oy + 20
				g.set_mat(x, y, Cell.BEDROCK if edge else Cell.AIR)
		for x in range(ox + 1, ox + 23):
			g.set_mat(x, oy + 5, Cell.HARD)          # divider under the top reservoir
		for y in range(oy + 11, oy + 20):
			g.set_mat(ox + 3, y, Cell.HARD)
			g.set_mat(ox + 16, y, Cell.HARD)
		for x in range(ox + 17, ox + 23):
			g.set_mat(x, oy + 13, Cell.HARD)          # viewing ledge
		for y in range(oy + 6, oy + 13):
			g.set_mat(ox + 3, y, Cell.HARD)
		for x in range(ox + 1, ox + 3):
			for y in range(oy + 6, oy + 20):
				g.set_mat(x, y, Cell.HARD)
		for x in range(ox + 4, ox + 16):
			for y in range(oy + 2, oy + 5):
				if lava_top:
					g.set_lava(x, y, Balance.LAVA_MAX)
				else:
					g.set_water(x, y, Balance.WATER_MAX)
			for y in range(oy + 13, oy + 20):
				if lava_top:
					g.set_water(x, y, Balance.WATER_MAX)
				elif y >= oy + 16:
					g.set_lava(x, y, Balance.LAVA_MAX)
		mine.lava.wake_all()
		mine.water.wake_all()
		mine.player.global_position = Vector2((ox + 19) * 16 + 8, (oy + 13) * 16 - Player.HALF.y - 0.5)
		mine.player.invuln = 1e9
		mine.player.input_override = {"x": 0.0}
		for e in mine.enemies.duplicate():
			if Rect2(Vector2(ox - 4, oy - 4) * 16, Vector2(32, 30) * 16).has_point(e.global_position):
				mine.enemies.erase(e)
				e.queue_free()
	if mine and args.has("pourtest") and frame == 30:
		mine.grid.set_mat(98, 63, Cell.AIR)
		mine.grid.set_mat(99, 63, Cell.AIR)
	if mine and args.has("pourtest") and frame == target - 1:
		if args.has("hide"):
			for ch in mine.get_children():
				var nm: String = ch.get_script().get_global_name() if ch.get_script() != null else ch.get_class()
				if nm in str(args["hide"]).split(","):
					ch.visible = false
					print("hid ", nm)
		print("POUR formed=%d sunk=%d swapped=%d boiled=%d frozen=%d steam_peak=%d" % [mine.lava.rock_formed, mine.lava.sunk, mine.lava.swapped, mine.lava.water_boiled, mine.lava.lava_frozen, mine.steam.peak_cells])
	if mine and args.has("gadget") and frame == target - 12:
		if args["gadget"] != "1":
			Game.run["loadout"]["active"] = String(args["gadget"])
		mine.use_gadget(mine.player)
	if mine and args.has("feet") and frame == target - 1:
		var pl: Player = mine.player
		print("FEET bottom=%.2f cell_top=%.2f sink=%.2f floor=%s" % [pl.global_position.y + Player.HALF.y, floor((pl.global_position.y + Player.HALF.y + 1.0) / 16.0) * 16.0, pl._sink, str(pl.is_on_floor())])
	# sandtest=1: a corridor; sand pours onto the floor from above and piles up,
	# then the digger walks over it
	if mine and args.has("sandtest") and frame == 20:
		var g: TerrainGrid = mine.grid
		var pl: Player = mine.player
		var pc: Vector2i = g.world_to_cell(pl.global_position)
		for x in range(pc.x - 2, pc.x + 16):
			for y in range(pc.y - 6, pc.y + 1):
				g.set_flag(x, y, Cell.F_PROTECTED | Cell.F_NO_RUBBLE, false)
				g.set_water(x, y, 0)
				g.set_mat(x, y, Cell.AIR)
			g.set_mat(x, pc.y + 1, Cell.HARD)
			g.set_mat(x, pc.y - 7, Cell.HARD)
		g.set_mat(pc.x + 16, pc.y, Cell.HARD)
		pl.invuln = 1e9
		set_meta("sand_pc", pc)
	if mine and args.has("sandtest") and frame >= 22 and frame < 60 and frame % 3 == 0:
		var pc2: Vector2i = get_meta("sand_pc")
		mine.sand.add(Vector2i(pc2.x + 6, pc2.y - 5), Balance.SAND_MAX)
		if frame % 6 == 0:
			mine.sand.add(Vector2i(pc2.x + 11, pc2.y - 5), Balance.SAND_MAX)
	if mine and args.has("sandtest") and frame == int(args.get("walkat", "100000")):
		mine.player.input_override = {"x": 1.0}
	# kitdemo=1: a soft-roofed room; a bolt in the roof, a breaker gnawing
	if mine and args.has("kitdemo") and frame == 20:
		var g: TerrainGrid = mine.grid
		var pl: Player = mine.player
		var pc: Vector2i = g.world_to_cell(pl.global_position)
		for x in range(pc.x - 1, pc.x + 12):
			for y in range(pc.y - 8, pc.y + 2):
				g.set_flag(x, y, Cell.F_PROTECTED | Cell.F_NO_RUBBLE, false)
				g.set_water(x, y, 0)
				if y == pc.y + 1 or x == pc.x - 1 or x == pc.x + 11:
					g.set_mat(x, y, Cell.HARD)
				elif y <= pc.y - 5:
					g.set_mat(x, y, Cell.SOFT)
				else:
					g.set_mat(x, y, Cell.AIR)
		pl.invuln = 1e9
		pl.global_position = Vector2((pc.x + 2) * 16 + 8, (pc.y + 1) * 16 - Player.HALF.y - 0.5)
		set_meta("kit_pc", pc)
	if mine and args.has("kitdemo") and frame == 24:
		var pc2: Vector2i = get_meta("kit_pc")
		mine.fire_bolt(mine.player, Vector2i.UP)
		mine.player.global_position = Vector2((pc2.x + 7) * 16 + 8, (pc2.y + 1) * 16 - Player.HALF.y - 0.5)
		var br: Node = mine.spawn_crawler(Vector2i(pc2.x + 3, pc2.y), true)
		set_meta("kit_br", br)
	if mine and args.has("kitdemo") and frame == 28:
		var br2: Node = get_meta("kit_br")
		br2.try_gnaw()
	if mine and args.has("ladder") and frame == target - 30:
		mine.build_ladder(mine.player)
	if mine and args.has("layout") and frame == target - 6:
		get_tree().root.add_child(load("res://src/ui/layout_editor.gd").new())
	# eaterdemo=1: a counting-down bomb-eater climbing a bare ladder toward a ledge
	if mine and args.has("eaterdemo") and frame == 20 and mine.get("player") != null:
		var g: TerrainGrid = mine.grid
		var pc: Vector2i = g.world_to_cell(mine.player.global_position)
		for e in mine.enemies.duplicate():
			if is_instance_valid(e):
				e.queue_free()
		mine.enemies.clear()
		for x in range(pc.x - 6, pc.x + 14):
			for y in range(pc.y - 9, pc.y + 3):
				g.set_flag(x, y, Cell.F_PROTECTED, false)
				g.set_mat(x, y, Cell.AIR if y <= pc.y else Cell.BEDROCK)
				g.set_water(x, y, 0)
		for x in range(pc.x + 4, pc.x + 12):
			g.set_mat(x, pc.y - 6, Cell.BEDROCK)
		for y in range(pc.y - 7, pc.y + 1):
			g.set_mat(pc.x + 3, y, Cell.LADDER)
		mine.player.global_position = Vector2((pc.x + 8) * 16 + 8, (pc.y - 6) * 16 - Player.HALF.y - 0.5)
		mine.player.invuln = 1e9
		var be: BombEater = mine.spawn_kin("eater", Vector2i(pc.x + 3, pc.y))
		be.carrying = true
		be.fuse_t = float(args.get("fuse", "2.0"))
		be.speed_chase = Balance.EATER_RUSH
	# ladderblast=1: a tall ladder blown in the middle a few frames before the shot
	if mine and args.has("ladderblast") and frame == 20 and mine.get("player") != null:
		var g: TerrainGrid = mine.grid
		var pc: Vector2i = g.world_to_cell(mine.player.global_position) + Vector2i(0, 26)
		for x in range(pc.x - 12, pc.x + 12):
			for y in range(pc.y - 14, pc.y + 3):
				g.set_flag(x, y, Cell.F_PROTECTED, false)
				g.set_mat(x, y, Cell.AIR if y <= pc.y else Cell.BEDROCK)
				g.set_water(x, y, 0)
		for y in range(pc.y - 13, pc.y + 1):
			g.set_mat(pc.x - 3, y, Cell.LADDER)
		mine.player.global_position = Vector2((pc.x + 5) * 16 + 8, (pc.y + 1) * 16 - Player.HALF.y - 0.5)
		mine.player.invuln = 1e9
	if mine and args.has("ladderblast") and frame == int(args.get("boom", "40")):
		var g: TerrainGrid = mine.grid
		var pc: Vector2i = g.world_to_cell(mine.player.global_position)
		mine.explode(g.cell_center(Vector2i(pc.x - 7, pc.y - 4)), 2.0, 1.0, 0.0, "charge", false)
	# dockpour=1: stand on the dock's west rim and open every hopper plug
	if mine and args.has("dockpour") and frame == 20 and mine.get("player") != null:
		mine.player.global_position = Vector2(float(args.get("px", "33")) * 16 + 8, DockGenerator.RIM_Y * 16 - Player.HALF.y - 0.5)
		mine.player.invuln = 1e9
	if mine and args.has("dockpour") and frame == 24 and mine.get("data") != null and args.get("dockpour", "1") != "0":
		for lm: Dictionary in mine.data["landmarks"]:
			if String(lm["kind"]) == "hopper":
				for dx in 2:
					mine.damage_cell(lm["plug"] + Vector2i(dx, 0), 999.0, 9, true, "drill")
	# rockwall=HARD|SOFT|ALLOY: a wall of that rock right in front of the digger
	if mine and args.has("rockwall") and frame == 20 and mine.get("player") != null:
		var g: TerrainGrid = mine.grid
		var pc: Vector2i = g.world_to_cell(mine.player.global_position)
		var mat: int = {"HARD": Cell.HARD, "SOFT": Cell.SOFT, "ALLOY": Cell.ALLOY}.get(String(args["rockwall"]), Cell.HARD)
		for x in range(pc.x + 1, pc.x + 4):
			for y in range(pc.y - 2, pc.y + 1):
				g.set_flag(x, y, Cell.F_PROTECTED, false)
				g.set_mat(x, y, mat)
		mine.player.facing = 1
	# boomat=N: a charge goes off 3 cells in front of the digger at frame N
	if mine and args.has("boomat") and frame == int(args["boomat"]) and mine.get("player") != null:
		mine.player.invuln = 1e9
		mine.charge_blast(mine.player.global_position + Vector2(48, -6))
	if mine and args.has("hintdemo") and frame == 20 and mine.get("hud") != null:
		mine.hud.hints._gap = 0.0
	if mine and args.has("codex") and frame == target - 5 and mine.get("hud") != null:
		var cp := CodexPanel.new()
		mine.hud.add_child(cp)
		if args.has("tab"):
			cp.ready.connect(func() -> void: cp.show_tab(String(args["tab"])))
	if mine and args.has("pause") and frame == target - 5 and mine.get("pause_menu") != null:
		mine.pause_menu.open()
		if args.has("jump") and mine.pause_menu.jump_btn:
			mine.pause_menu.jump_btn.pressed.emit()
	if mine and args.has("panel") and frame == 30 and mine.has_method("_upgrade_panel"):
		Progress.credits = 400
		mine._open_panel(mine.call("_" + args["panel"] + "_panel"))
	if mine and args.has("panel") and args.has("panel_end") and frame == 40 and mine.get("panel") != null:
		for sc in mine.panel.find_children("*", "ScrollContainer", true, false):
			(sc as ScrollContainer).scroll_vertical = 100000
	if mine and mine.get("player") != null and mine.player and not args.has("charge"):
		var ov := {}
		if args.has("drill_down") and frame > 25:
			ov = {"drill": true, "y": 1.0}
		if args.has("drill_right") and frame > 25:
			ov = {"drill": true, "x": 1.0}
		if args.has("drill_left") and frame > 25 and frame < int(args.get("stopat", "100000")):
			ov = {"drill": true, "x": -1.0}
		if args.has("drill_left") and frame >= int(args.get("stopat", "100000")):
			ov = {"x": 1.0 if frame < int(args.get("stopat", "100000")) + int(args.get("back", "0")) else 0.0}
		if args.has("walk") and frame > 25:
			ov = {"x": float(args["walk"]) if frame < int(args.get("walkstop", "100000")) else 0.0}
		if not ov.is_empty():
			mine.player.input_override = ov
	if frame == target:
		if args.has("profile") and not wall_times.is_empty():
			wall_times.sort()
			physics_times.sort()
			var p95 := mini(wall_times.size() - 1, int(wall_times.size() * 0.95))
			print("GL software scene: frame median %.2f ms, p95 %.2f ms; physics median %.2f ms, p95 %.2f ms" % [wall_times[wall_times.size() / 2], wall_times[p95], physics_times[physics_times.size() / 2], physics_times[p95]])
			if args.has("cut"):
				var p99 := int(wall_times.size() * 0.99)
				print("PRACTICE samples=%d wall p99 %.2f ms worst %.2f ms, physics p99 %.2f ms worst %.2f ms" % [wall_times.size(), wall_times[p99], wall_times.back(), physics_times[p99], physics_times.back()])
			if mine and mine.has_method("water_diagnostics"):
				print("WATER DIAGNOSTICS: ", mine.water_diagnostics(), "; total erosion calls: ", mine.erosion.total_edits)
		if args.has("quench") and mine and mine.get("lava") != null:
			print("QUENCH rock_formed=%d boiled=%d steam_cells=%d steam_peak=%d player=%s" % [mine.lava.rock_formed, mine.lava.water_boiled, mine.steam.cells.size(), mine.steam.peak_cells, str(mine.grid.world_to_cell(mine.player.global_position))])
		var img := get_viewport().get_texture().get_image()
		img.save_png(args.get("out", "/tmp/claude-0/shot.png"))
		get_tree().quit()


## Staged sightlines for checking intent glyphs at handheld scale. The
## creatures decide what to do through their normal physics updates.
func _wildlife(m: Node, scene: String) -> void:
	var g: TerrainGrid = m.grid
	var floor_cell: Vector2i = m.data.spawn + Vector2i(0, 12)
	for e in m.enemies:
		if is_instance_valid(e):
			e.queue_free()
	m.enemies.clear()
	for dx in range(-10, 15):
		for dy in range(-5, 2):
			var c := floor_cell + Vector2i(dx, dy)
			g.set_flag(c.x, c.y, Cell.F_PROTECTED | Cell.F_WATER_SAFE | Cell.F_NO_RUBBLE, false)
			g.set_mat(c.x, c.y, Cell.HARD if dy in [-5, 1] else Cell.AIR, true)
			g.set_water(c.x, c.y, 0)
	m.ecosystem.openings.clear()
	m.player.global_position = g.cell_center(floor_cell) + Vector2(0, 7.5 - Player.HALF.y)
	m.player.invuln = 1e9
	m.player.input_override = {"x": 0.0}
	m.cloak_t = 3.0
	m.camera.global_position = m.player.global_position
	m.camera.reset_smoothing()
	var guard: Crawler = m.spawn_crawler(floor_cell + Vector2i(-5, 0))
	guard.habitat.guard = true
	guard.home = floor_cell + Vector2i(-9, 0)
	guard.habitat.idle_due = 0
	var rover: Crawler = m.spawn_crawler(floor_cell + Vector2i(5, 0))
	rover.habitat.guard = false
	rover.habitat.idle_due = 0
	if scene == "move":
		var cut := floor_cell + Vector2i(11, 0)
		g.set_mat(cut.x, cut.y, Cell.SOFT)
		m.damage_cell(cut, 99.0, 0, false, "drill")
	else:
		var roof := guard.cell + Vector2i(0, -5)
		g.set_mat(roof.x, roof.y, Cell.LOOSE)
		m.collapse.pending[roof] = 1.5
		guard.habitat.danger_due = 0
		var f: Flier = m.spawn_flier(rover.cell + Vector2i(1, -1))
		f.habitat.idle_due = 0
