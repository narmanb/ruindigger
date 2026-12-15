extends RefCounted
## Missions added in 0.36.0: Bull in a China Shop (vault) and The Long Fuse.
##   godot --headless res://tests/test_runner.tscn -- suite=missions


static func run(t: Node) -> void:
	vault_map(t)
	fuse_map(t)
	var saved := Progress.to_dict()
	await vault_live(t)
	await fuse_live(t)
	Progress.from_dict(saved)
	Game.goto("title", true)
	await _settle(t)


static func _settle(t: Node) -> void:
	await t._frames(3)
	var guard := 0
	while Game._busy and guard < 600:
		guard += 1
		await t._frames(1)


static func _map(id: String) -> Dictionary:
	return StageJob.mission_map(Balance.mission(id))


static func _start(t: Node, id: String) -> Node:
	await _settle(t)
	t.check(Game.start_mission(id), id + ": it starts from the terminal")
	await _settle(t)
	await t._frames(20)
	return Game.current


static func _finish(t: Node, mine: Node, id: String) -> void:
	var lift: Entities.Lift = null
	for l in mine.lifts:
		if l.id == "mission":
			lift = l
	t.check(lift != null and not lift.locked, id + ": the mission lift has power")
	if lift == null:
		return
	mine.player.global_position = lift.global_position + Vector2(0, -14)
	var cr0 := Progress.credits
	mine.extract(lift)
	for k in 300:
		await t._frames(1)
		if Game.current_name == "results":
			break
	await _settle(t)
	t.check(Game.last_result.get("mission_won", false) and Progress.mission_done(id) and Progress.credits >= cr0 + int(Balance.mission(id)["reward"]),
		"%s: riding it out completes the mission and pays (+%d CR)" % [id, Progress.credits - cr0])


# --- Bull in a China Shop ------------------------------------------------------
static func vault_map(t: Node) -> void:
	t.section("missions: bull in a china shop map")
	var d := _map("vault")
	var g: TerrainGrid = d["grid"]
	t.check(bool(d["valid"]), "the door and the pens can be reached, and the lift is shut in the vault (door %.0f s, pens %.0f s, lift %.0f)" % [d["dig_to_door_s"], d["dig_to_pens_s"], d["dig_to_lift_s"]])
	var door_ok := true
	for c: Vector2i in d["ram_cells"]:
		if g.get_mat(c.x, c.y) != Cell.ALLOY or not g.has_flag(c.x, c.y, Cell.F_PROTECTED):
			door_ok = false
	t.check(door_ok and (d["ram_cells"] as Array).size() == VaultGenerator.FLOOR_Y - VaultGenerator.HALL_Y0, "the door is one column of protected alloy, the hall's full height")
	var brutes := 0
	for e: Dictionary in d["entities"]:
		if String(e["type"]) == "brute":
			brutes += 1
	t.check(brutes == 1, "one brute waits in the pens")
	var lx: int = VaultGenerator.DODGE_X[VaultGenerator.DODGE_X.size() - 1]
	t.check(g.get_mat(lx, VaultGenerator.FLOOR_Y - 1) == Cell.LADDER and VaultGenerator.DOOR_X0 - lx <= 3, "a ladder by the door lets you climb out of the charge")
	var d2 := _map("vault")
	t.check(hash((d2["grid"] as TerrainGrid).mat) == hash(g.mat), "the map is the same every time")


static func vault_live(t: Node) -> void:
	t.section("missions: playing bull in a china shop")
	Progress.reset()
	t.check(not Progress.mission_open("vault"), "it opens after the dry dock")
	Progress.missions_done = ["lake", "dock"]
	var mine: Node = await _start(t, "vault")
	if mine == null or mine.get("player") == null:
		return
	var pl: Player = mine.player
	pl.invuln = 1e9
	var g: TerrainGrid = mine.grid
	var door: Array = mine.data["ram_cells"]
	var dc: Vector2i = door[door.size() - 1]
	# nothing you carry opens it
	mine.charge_blast(g.cell_center(dc) + Vector2(-16, 0))
	await t._frames(5)
	t.check(g.is_solid(dc.x, dc.y) and mine.mission_fill() == 0, "a charge against the door does nothing")
	var r: Dictionary = mine.damage_cell(dc, 999.0, 3, false, "drill")
	t.check(not r["broken"] and g.is_solid(dc.x, dc.y), "nor does the drill")
	# a killed brute is replaced from the pens
	var br: Brute = null
	for e in mine.enemies:
		if e is Brute:
			br = e
	t.check(br != null, "the brute is in the pens")
	br.die()
	var back: Brute = null
	for k in int((Balance.MISSION_BRUTE_BACK + 2.0) * 60.0):
		await t._frames(1)
		for e in mine.enemies:
			if e is Brute and is_instance_valid(e) and e != br and e.state != Brute.S.DEAD:
				back = e
		if back:
			break
	t.check(back != null, "kill it and another lumbers out of the pens")
	if back == null:
		return
	# lead it to the door: you in front of it, it a few cells behind you
	var floor_y := VaultGenerator.FLOOR_Y
	pl.global_position = Vector2((VaultGenerator.DOOR_X0 - 2) * 16 + 8, floor_y * 16 - Player.HALF.y - 0.5)
	back.global_position = Vector2((VaultGenerator.DOOR_X0 - 10) * 16, floor_y * 16 - Brute.HALF.y)
	back.facing = 1
	back.charge_cd = 0.0
	back._go(Brute.S.HUNT)
	var braced := false
	var lx: int = VaultGenerator.DODGE_X[VaultGenerator.DODGE_X.size() - 1]
	for k in 600:
		await t._frames(1)
		if not braced and back.state == Brute.S.BRACE:
			braced = true
			# climb the ladder by the door, above the charge
			pl.global_position = Vector2(lx * 16 + 8, (VaultGenerator.SHELL_Y0 - 1) * 16 - Player.HALF.y + 15.0)
			pl.velocity = Vector2.ZERO
			pl.set_physics_process(false)   # holding on to the ladder
		if OS.has_environment("RD_DBG") and k % 10 == 0:
			print("k %d state %d x %.1f y %.1f facing %d fill %d" % [k, back.state, back.global_position.x / 16.0, back.global_position.y / 16.0, back.facing, mine.mission_fill()])
		if mine.mission_fill() >= 100:
			break
	t.check(braced, "it braces to charge when you stand in front of the door")
	t.check(mine.mission_fill() >= 100 and not g.is_solid(dc.x, dc.y), "its charge brings the door down")
	t.check(back.state == Brute.S.STUNNED, "and stuns it")
	pl.set_physics_process(true)
	await t._frames(30)
	await _finish(t, mine, "vault")


# --- The Long Fuse -------------------------------------------------------------
static func fuse_map(t: Node) -> void:
	t.section("missions: the long fuse map")
	var d := _map("fuse")
	var g: TerrainGrid = d["grid"]
	t.check(bool(d["valid"]), "the fuse line and the first seal can be reached, and the lift is shut away (%.0f s, %.0f s)" % [d["dig_to_line_s"], d["dig_to_first_seal_s"]])
	t.check(bool(d["chain_full"]) and int(d["chain_open"]) < FuseGenerator.LINE.size(), "the line carries a blast end to end once the gaps are filled, and stops early without (%d of %d)" % [d["chain_open"], FuseGenerator.LINE.size()])
	var seals_ok := true
	for c: Vector2i in d["seal_cells"]:
		if g.get_mat(c.x, c.y) != Cell.ALLOY or not g.has_flag(c.x, c.y, Cell.F_PROTECTED):
			seals_ok = false
	t.check(seals_ok and (d["seal_cells"] as Array).size() == FuseGenerator.SEALS.size() * 2, "five two-cell seals of protected alloy")
	var laid := 0
	for e: Dictionary in d["entities"]:
		if String(e["type"]) == "laid_mine":
			laid += 1
	t.check(laid == FuseGenerator.LINE.size(), "%d dormant mines lie along the gallery" % laid)
	var kit: Dictionary = Balance.mission("fuse")["loadout"]
	t.check(int(kit["charges"]) + int(kit["charges2"]) < FuseGenerator.SEALS.size(), "the kit is too small to blast every seal by itself")
	var d2 := _map("fuse")
	t.check(hash((d2["grid"] as TerrainGrid).mat) == hash(g.mat), "the map is the same every time")


static func fuse_live(t: Node) -> void:
	t.section("missions: playing the long fuse")
	Progress.reset()
	Progress.missions_done = ["lake", "dock"]
	Progress.explosives["charge"] = 3
	Progress.explosives["mine"] = 2
	var mine: Node = await _start(t, "fuse")
	if mine == null or mine.get("player") == null:
		return
	t.check(int(Progress.explosives["charge"]) == 3 and int(Progress.explosives["mine"]) == 2, "your own explosives stay at the outpost")
	t.check(Game.slot_kind(0) == "charge" and Game.slot_kind(1) == "mine" and Game.slot_ammo(0) == 2 and Game.slot_ammo(1) == 2, "you carry the mission's two charges and two mines")
	var pl: Player = mine.player
	pl.invuln = 1e9
	var g: TerrainGrid = mine.grid
	var dormant: Array = []
	for pm in mine.mines:
		if pm.dormant:
			dormant.append(pm)
	t.check(dormant.size() == FuseGenerator.LINE.size(), "the old fuse line is laid")
	# walking by a dormant mine does nothing
	var near: Node2D = dormant[1]
	pl.global_position = near.global_position + Vector2(-10, -Player.HALF.y + 4.0)
	await t._frames(90)
	t.check(near.tripped < 0.0, "walking past a dormant mine does not set it off")
	# fill the gaps with your own mines, then light the line from its west end
	for x: int in FuseGenerator.GAPS:
		mine.spawn_mine(Vector2(x * 16 + 8, (FuseGenerator.FUSE_FLOOR) * 16 - 4))
	var land: Vector2i = mine.data["landing"]
	pl.global_position = Vector2(land.x * 16 + 8, (land.y + 1) * 16 - Player.HALF.y - 0.5)
	await t._frames(80)
	var first: Node2D = dormant[0]
	mine.charge_blast(first.global_position + Vector2(-8, 0))
	for k in 900:
		await t._frames(1)
		if mine.mission_fill() >= 100:
			break
	var left := 0
	for c: Vector2i in mine.data["seal_cells"]:
		if g.is_solid(c.x, c.y):
			left += 1
	t.check(left == 0 and mine.mission_fill() >= 100, "one charge sets off the whole line and every seal blows (%d cells left)" % left)
	await t._frames(30)
	await _finish(t, mine, "fuse")
	t.check(int(Progress.explosives["charge"]) == 3 and int(Progress.explosives["mine"]) == 2, "and your stock is still there afterwards")
