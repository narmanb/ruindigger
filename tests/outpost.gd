extends RefCounted
## The outpost hub: a factory you start in, a doorway, and a yard with the lift
## well clear of the right edge. Checks the layout, the indoor/outdoor swap and
## that every station can actually be reached on foot.


static func run(t: Node) -> void:
	t.section("Outpost layout")
	Progress.reset()
	await Game.goto("outpost", true)
	await t._frames(6)
	var op: Node = Game.current
	var C: int = op.C
	var g: TerrainGrid = op.grid
	var pl: Player = op.player
	# start: inside the factory, with the yard hidden
	t.check(pl.global_position.x < op.DOOR_COL * C and op.inside == 1.0, "you start inside the factory")
	t.check(op.interior.visible and not op.facade.visible and op.shade.visible, "inside shows the interior and hides the front and the outside")
	# walls and the doorway
	var door_ok := true
	for y in range(op.GROUND - 4, op.GROUND):
		for x in [op.DOOR_COL, op.DOOR_COL + 1]:
			if g.is_solid(x, y):
				door_ok = false
	t.check(door_ok, "the doorway is four rows high and two cells deep, all open")
	t.check(g.is_solid(op.DOOR_COL, op.GROUND - 5) and g.is_solid(op.DOOR_COL + 1, op.GROUND - 5), "there is wall above the doorway")
	t.check(g.is_solid(0, op.GROUND - 2) and g.is_solid(1, op.GROUND - 2), "the left wall is solid")
	t.check(g.is_solid(5, op.SLAB_ROW), "the ceiling is solid, so the digger cannot jump out of the building")
	# stations: five inside, the lift outside, in the order you meet them
	var inside_n := 0
	var lift_x := 0.0
	for s: Dictionary in op.stations:
		if String(s["name"]) == "lift":
			lift_x = float(s["x"])
		elif float(s["x"]) < op.DOOR_COL * C:
			inside_n += 1
	t.check(inside_n == 5 and lift_x > (op.DOOR_COL + 2) * C, "five counters are inside; the lift is out in the yard")
	# the lift can be centred on screen even on a very wide phone (20:9 is about 26 cells either side)
	var room: float = float(op.camera.limit_right) - lift_x
	t.check(room >= 27.0 * C, "there is %d px of yard right of the lift, enough to centre it on a 20:9 screen" % int(room))
	# walk out of the door to the lift
	pl.input_override = {"x": 1.0}
	var door_seen := false
	for i in 1800:
		await t._frames(1)
		if pl.global_position.x > (op.DOOR_COL + 2) * C + 24.0:
			door_seen = true
		if pl.global_position.x >= lift_x:
			break
	pl.input_override = {"x": 0.0}
	t.check(door_seen and pl.global_position.x >= lift_x - 4.0, "you can walk from the start, through the door, to the lift (x %d)" % int(pl.global_position.x))
	await t._frames(20)
	t.check(op.inside == 0.0 and op.facade.visible and not op.interior.visible, "outside shows the building's front and hides the interior")
	t.check(String(op.nearest_interactable(pl).get("kind", "")) == "lift", "the lift can be used where you stopped")
	var cam_x: float = op.camera.get_screen_center_position().x
	t.check(absf(cam_x - pl.global_position.x) < 24.0, "the camera is centred on the lift (off by %d px)" % int(absf(cam_x - pl.global_position.x)))
	# and back in again
	for i in 3000:
		# the lift sits in a pit: hop out of it, then run left
		pl.input_override = {"x": -1.0, "jump": i % 40 < 20, "jump_just": i % 40 == 0}
		await t._frames(1)
		if pl.global_position.x < 10.0 * C:
			break
	pl.input_override = {"x": 0.0}
	await t._frames(20)
	t.check(op.inside == 1.0 and op.interior.visible and not op.facade.visible, "walking back in swaps to the interior again")
	# every ground prop sits the same few pixels into the floor, so nothing hovers
	var floating := 0
	for n: Node in op.get_children() + op.interior.get_children():
		if n is Sprite2D and (n as Sprite2D).texture is AtlasTexture and not (n as Sprite2D).centered and (n as Sprite2D).position.y > op.GROUND * C - 30.0:
			if not is_equal_approx((n as Sprite2D).position.y, op.GROUND * C + Balance.GROUND_SINK) and not is_equal_approx((n as Sprite2D).position.y, op.GROUND * C + Balance.GROUND_SINK - 14.0) and not is_equal_approx((n as Sprite2D).position.y, op.GROUND * C + Balance.GROUND_SINK - 24.0):
				floating += 1
	t.check(floating == 0, "no prop floats above the floor (%d off)" % floating)
	await Game.goto("title", true)
	await _visitors(t)


## Captives come back: a mole freed on one dive waits in the yard after the
## next, hands over its gift once, and never returns.
static func _visitors(t: Node) -> void:
	t.section("Freed captives come back")
	Progress.reset()
	Progress.advance_visitors([12345])
	t.check(Progress.visitors.size() == 1 and Progress.visitor_here().is_empty(), "a mole freed this dive is still on its way")
	Progress.advance_visitors([])
	t.check(not Progress.visitor_here().is_empty(), "after the next dive it is at the outpost")
	var d := Progress.to_dict()
	Progress.from_dict(d)
	t.check(Progress.visitors.size() == 1 and int(Progress.visitors[0]["look"]) == 12345, "visitors survive a save and load")
	for i in 8:
		Progress.advance_visitors([i])
	t.check(Progress.visitors.size() == Balance.RESCUE_RETURN_MAX, "at most %d visitors wait" % Balance.RESCUE_RETURN_MAX)
	Progress.reset()
	Progress.advance_visitors([777])
	Progress.advance_visitors([])
	var gift := Progress.visitor_gift(Progress.visitor_here())
	t.check(gift == Progress.visitor_gift(Progress.visitor_here()), "a visitor's gift is the same every time you look")
	await Game.goto("outpost", true)
	await t._frames(6)
	var op: Node = Game.current
	var pl: Player = op.player
	t.check(op.visitor != null, "the visitor stands in the yard")
	var before_cr := Progress.credits
	pl.global_position = Vector2(op.VISITOR_X * op.C, pl.global_position.y)
	await t._frames(4)
	t.check(String(op.nearest_interactable(pl).get("kind", "")) == "visitor", "you can talk to it")
	op.player_interact(pl)
	var got := Progress.credits > before_cr if gift.has("credits") else Progress.stock(String(gift.get("kind", ""))) > 0
	t.check(got and Progress.visitors.is_empty() and int(Progress.stats.get("visitors", 0)) == 1, "it hands over its gift once (%s)" % str(gift))
	await t._frames(4)
	t.check(String(op.nearest_interactable(pl).get("kind", "")) != "visitor", "and has nothing more to give")
	await Game.goto("title", true)
	Progress.reset()
