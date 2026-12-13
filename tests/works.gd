extends RefCounted
## Reproduce the proof on a real dive with collision, movement, interaction,
## the stage worker, live hazards, profile save and the extraction sequence.
const Report := preload("res://tests/load_report.gd")
const Walk := preload("res://tests/city.gd")


static func run(t: Node) -> void:
	t.section("Relay Works candidate proofs")
	for info: Dictionary in Balance.WORKS:
		_proofs(t, info)
	t.section("Walk to the levers, release, retry, extract and reload")
	Settings.values.sand_physics = 0
	Progress.explosives["charge"] = 2
	var packed := Progress.explosives.duplicate()
	await _exit_early(t)
	await _attempt(t, "weigh", 6721, 0, true)
	await _attempt(t, "weigh", 6721, 1, false)
	await _attempt(t, "split", 4317, 0, false)
	await _attempt(t, "cast", 16290, 0, true)
	t.check(packed == Progress.explosives, "locker supplies unchanged by start, reset and exit")
	t.check(int(Progress.stats.runs) == 5 and int(Progress.stats.best_depth) == 0, "retries and mission depths never inflate dive records")
	t.check(SandSim.min_level == 0 and not SandSim.enabled(), "player sand setting restored")
	t.check(not Game.retry_works(), "retry unavailable on the results screen")
	await Game.goto("title", true)


static func _proofs(t: Node, info: Dictionary) -> void:
	var kind: String = info.id
	var d := WorksPlan.generate(kind, info.seed)
	if d.is_empty():
		t.check(false, "no valid " + kind)
		return
	var p: Dictionary = d.works
	t.check(Report.fingerprint(d) == Report.fingerprint(WorksPlan.generate(kind, info.seed)), kind + " map and witnesses reproduce")
	var alt := WorksPlan.generate(kind, Balance.WORKS_SEED_MAX)
	t.check(not alt.is_empty() and p != alt.works, "seed varies plan")
	t.check(WorksPlan.generate(kind, -1).is_empty(), "reject invalid seed")
	var lose := WorksPlan.replay(d, p.initial)
	t.check(not lose.won and lose.ticks == Balance.WORKS_TICKS and lose.conserved, kind + " unchanged machine fails within budget without loss")
	for w in d.witnesses:
		var proof := WorksPlan.replay(d, w.mask)
		t.check(w.won and w.ticks <= Balance.WORKS_TICKS and w.ticks == proof.ticks and proof.held == w.held, "same measured result on a fresh grid")
		t.check(w.before == w.after and w.conserved and w.boiled == w.frozen, "quenching, reservoir and loose grains accounted for")
	if kind == "weigh":
		var wins := []
		for mask in 16:
			var result := WorksPlan.replay(d, mask)
			t.check(result.conserved, "scale conserves sand at setting %d" % mask)
			if result.won:
				wins.append(mask)
		t.check(wins == [d.witnesses[0].mask, d.witnesses[1].mask], "both exact loads win, no overshoot wins")
		t.check(not WorksPlan.satisfied(p, 15, [p.targets[0] * Balance.SAND_MAX] as Array[int]), "a passing exact reading cannot win with more sand in flight")
	var g: TerrainGrid = d.grid
	p.loads[0] += 1
	t.check(WorksPlan.validate(d).is_empty(), "reject an inaccurate load label")
	p.loads[0] -= 1
	var rock: Vector2i = p.drops[0]
	g.put(rock.x, rock.y + 2, Cell.ALLOY)
	t.check(WorksPlan.validate(d).is_empty(), "reject blocked drop")
	g.put(rock.x, rock.y + 2, Cell.AIR)
	g.put(12, WorksPlan.BASE + 1, Cell.AIR)
	t.check(WorksPlan.validate(d).is_empty(), "reject a leak into the walk")
	g.put(12, WorksPlan.BASE + 1, Cell.BEDROCK)
	g.put(7, WorksPlan.WALK, Cell.ALLOY)
	t.check(WorksPlan.validate(d).is_empty(), "reject obstructed escape")


static func _start(t: Node, id: String, number: int) -> Node:
	t.check(Game.start_mission(id, number), "start " + id)
	await t.wait_for_load()
	await t._frames(6)
	var m: Node = Game.current
	t.check(m.works.state == WorksRig.READY and m.data.seed == number and m.works.ticks == 0, "worker accepted selected seed and pour is still armed")
	t.check(Game.slot_kind(0) == "" and Game.run.no_pressure and m.lifts[0].active and m.lifts[1].locked, "free escape with no pressure or packed gear")
	return m


static func _press(t: Node, m: Node, x: int, label: String) -> bool:
	if not await Walk._walk(t, m.player, x):
		return false
	await t._frames(9)
	var it: Dictionary = m.nearest_interactable(m.player)
	var ok: bool = it.get("label") == label and it.get("x", x) == x
	t.check(ok, "walk to %d, expect %s, see %s" % [x, label, it])
	if ok:
		m.player.input_override = {"interact_just": true}
		await t._frames(2)
	return ok


static func _results(t: Node) -> void:
	for i in 480:
		if Game.current_name == "results" and not Game._busy:
			break
		await t._frames(1)
	# Let the results screen finish laying out the return button before leaving.
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	t.check(Game.current_name == "results" and Game.last_result.extracted, "rode the lift to the results screen")


static func _button(panel: Node, caption: String) -> Button:
	for b in panel.find_children("*", "Button", true, false):
		if b.text == caption:
			return b
	return null


static func _terminal(t: Node) -> Node:
	Settings.values.touch_mode = 1
	await Game.goto("outpost", true)
	var hub: Node = Game.current
	# Back during the same frame, before the pending focus callback runs.
	hub._open_panel(hub._works_panel())
	hub._close_panel()
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	t.check(hub.panel == null and hub.touch.visible and hub.player.controls_enabled, "rapid back cancels pending focus and restores movement")
	await hub._open_panel(hub._missions_panel())
	var start := _button(hub.panel, "RELAY WORKS")
	t.check(start != null, "separate terminal entry from fixed missions")
	start.pressed.emit()
	await t._frames(4)
	t.check(not hub.touch.visible, "open terminal owns touch input")
	_button(hub.panel, "BACK").pressed.emit()
	await t._frames(4)
	hub._close_panel()
	t.check(hub.touch.visible, "walking controls return on close")
	await hub._open_panel(hub._works_panel())
	var field: LineEdit = hub.panel.find_children("*", "LineEdit", true, false)[0]
	var launch := _button(hub.panel, "START")
	for input in ["", "0", "oops"]:
		field.text = input
		field.text_changed.emit(input)
		t.check(launch.disabled, "invalid seed cannot start")
	field.text = "1"
	field.text_changed.emit(field.text)
	t.check(not launch.disabled and hub.panel.size.x <= 640 and hub.panel.size.y <= 360, "valid seed and terminal fit base resolution")
	launch.pressed.emit()
	await t.wait_for_load()
	await t._frames(6)
	var m: Node = Game.current
	t.check(m.data.seed == 1 and m.works.plan.kind == "split", "selected seed arrives through worker")
	return m


static func _touch_turn(t: Node, m: Node) -> void:
	await Walk._walk(t, m.player, m.works.plan.switches[0])
	await t._frames(12)
	var touch: TouchControls = m.hud.touch
	var old: int = m.works.mask
	t.check(touch.visible and not touch.show_bar and touch.buttons.size() == 1 and touch.interact_label == "TURN", "contextual button and stick ready")
	var pos := touch._btn_pos(touch.buttons[0])
	m.player.input_override = {}
	t._touch(touch, 1, pos, true)
	await t._frames(3)
	t._touch(touch, 1, pos, false)
	await t._frames(2)
	t.check(m.works.mask == (old ^ 1) and not Input.is_action_pressed("interact"), "press, hold and release flips exactly one valve")


static func _exit_early(t: Node) -> void:
	var before := Progress.credits
	var m := await _terminal(t)
	await _touch_turn(t, m)
	await _press(t, m, WorksPlan.LIFT, "NO POWER")
	t.check(not m.ending and not Game.mission_goal_met(), "east lift requires a working machine")
	await _press(t, m, 5, "EXTRACT")
	await _results(t)
	t.check(not Game.last_result.mission_won and Progress.credits == before and not Progress.mission_done("split"), "take west lift freely without a payout")


static func _overload(t: Node, m: Node) -> Node:
	var plan: Dictionary = m.works.plan.duplicate(true)
	var runs: int = Progress.stats.runs
	for x in plan.switches:
		await _press(t, m, x, "TURN")
	await _press(t, m, WorksPlan.LAUNCH[1], "RUN")
	await t._frames(Balance.WORKS_TICKS + 2)
	t.check(m.works.state == WorksRig.FAILED and m.lifts[1].locked and not Game.mission_goal_met(), "live overload fails and stays retryable")
	await _press(t, m, WorksPlan.LAUNCH[1], "RETRY")
	await t.wait_for_load()
	await t._frames(6)
	m = Game.current
	t.check(m.works.plan == plan and m.works.mask == plan.initial and m.works.held == [0] and Progress.stats.runs == runs, "same plan after retry, clear state and no extra run")
	# Reset a valid pour while it is in flight. Its delayed completion must
	# never unlock the lift on the replacement attempt.
	for x in m.data.witnesses[0].turns:
		await _press(t, m, x, "TURN")
	await _press(t, m, WorksPlan.LAUNCH[1], "RUN")
	await t._frames(20)
	t.check(m.works.state == WorksRig.FLOW, "pause mid-pour")
	m.pause_menu.open()
	var retry := _button(m.pause_menu.panel, "RETRY SAME SEED")
	t.check(retry != null, "retry available through Pause")
	if retry:
		retry.pressed.emit()
		await t.wait_for_load()
		await t._frames(6)
		m = Game.current
		t.check(not t.get_tree().paused and not Game.mission_goal_met() and m.lifts[1].locked and m.works.plan == plan and m.works.state == WorksRig.READY, "pause reset returns to same playable puzzle")
	return m


static func _attempt(t: Node, id: String, number: int, solution: int, earn: bool) -> void:
	var before := Progress.credits
	var first := not Progress.mission_done(id)
	var m := await _start(t, id, number)
	if id == "weigh" and first:
		m = await _overload(t, m)
	var r: WorksRig = m.works
	var w: Dictionary = m.data.witnesses[solution]
	for x in w.turns:
		if not await _press(t, m, x, "TURN"):
			return
	t.check(r.mask == w.mask and r.state == WorksRig.READY, "input sequence produced witnessed setting")
	await _press(t, m, w.trigger if first else WorksPlan.LAUNCH[0], "RUN")
	for i in Balance.WORKS_TICKS + 1:
		if r.state != WorksRig.FLOW:
			break
		await t._frames(1)
	print("RELAY ", id, " ", number, " mask ", r.mask, " ticks ", r.ticks, "/", w.ticks, " held ", r.held, "/", w.held)
	t.check(r.state == WorksRig.WON and r.ticks == w.ticks and r.held == w.held, "live outcome matches the validator tick for tick")
	t.check(Game.mission_goal_met() and m.lifts[1].active and m.mission_fill() == 100, "stable result unlocks exit")
	if r.state != WorksRig.WON:
		return
	var lever: int = w.bonus if earn else WorksPlan.PLATES[(WorksPlan.PLATES.find(w.bonus) + 1) % 3]
	await _press(t, m, lever, "DROP")
	await t._frames(Balance.WORKS_DROP_TICKS + 2)
	var reward: int = Balance.mission(id).reward / (1 if first else 2) + (Balance.WORKS_BONUS if earn else 0)
	t.check(m.collapse.landed == 2 and r.lock == (WorksRig.PAID if earn else WorksRig.MISSED), "only the marked pair pays, two physical impacts")
	r.use(w.bonus)
	t.check(Progress.credits == before and Game.run.orders[0].reward == reward and m.lifts[1].active, "one bonus at most, base pay safe, banking deferred")
	await _press(t, m, WorksPlan.LIFT, "EXTRACT")
	await _results(t)
	t.check(Game.last_result.orders_bonus == reward and Game.last_result.mission_first == first and Game.last_result.seed == number, "correct result, repeat rate and replay seed")
	Progress.load_progress()
	t.check(Progress.credits == before + reward and Progress.mission_done(id) and Progress.mission_best.has(id), "credits, clear and fastest time survive reload")
