extends Node
## Screen flow (title -> outpost -> mine -> results) and current-run state.

signal run_changed

# Resolve the mine script and its dependencies before any generation thread
# starts. Only instance creation, never parsing, is part of the handoff.
const MINE_SCRIPT := preload("res://src/world/mine.gd")
const SCREENS := {
	"title": "res://src/ui/title_screen.gd",
	"outpost": "res://src/world/outpost.gd",
	"results": "res://src/ui/results_screen.gd",
}

var current: Node = null
var current_name := ""
var contract: Dictionary = {}
var contract_offers: Array = []
var modifiers: Array = []          # ids chosen on the contract board for the next dive
var loadout: Dictionary = Balance.GADGET_DEFAULT.duplicate()   # gadgets packed at the supply locker
var run: Dictionary = {}
var last_result: Dictionary = {}
var _fade: ColorRect
var _fade_layer: CanvasLayer
var _busy := false
var _job: StageJob
var _fade_in: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 100
	add_child(_fade_layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.03, 0.02, 0.05, 1.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_layer.add_child(_fade)
	roll_contracts()


func roll_contracts() -> void:
	contract_offers.clear()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var pool: Array = Balance.CONTRACTS.duplicate()
	# Standard survey is always offered so new players have a baseline.
	var first: Dictionary = pool.pop_front()
	pool.shuffle()
	for c in [first, pool[0], pool[1]]:
		var d: Dictionary = c.duplicate()
		d["seed"] = rng.randi_range(1000, 999999)
		d["reward"] = int(Balance.RELIC_BONUS * float(d["bonus"]))
		contract_offers.append(d)
	contract = contract_offers[0]


func toggle_modifier(id: String) -> bool:
	if modifiers.has(id):
		modifiers.erase(id)
		run_changed.emit()
		return true
	if modifiers.size() >= Balance.MODIFIER_MAX or Balance.modifier(id).is_empty():
		return false
	modifiers.append(id)
	run_changed.emit()
	return true


## The contract with the chosen modifiers folded in, and their total bonus.
func modded_contract(base: Dictionary, mods: Array) -> Dictionary:
	var c := base.duplicate()
	var bonus := 0.0
	var dark := 1.0
	for id in mods:
		var m := Balance.modifier(String(id))
		for k in Balance.MODIFIER_KEYS:
			if m.has(k):
				c[k] = float(c.get(k, 1.0)) * float(m[k])
		dark = minf(dark, float(m.get("dark", 1.0)))
		bonus += float(m.get("bonus", 0.0))
		for f in Balance.MODIFIER_FLAGS:
			if m.get(f, false):
				c[f] = true
		if m.has("pressure_floor"):
			c["pressure_floor"] = maxf(float(c.get("pressure_floor", 0.0)), float(m["pressure_floor"]))
	c["dark"] = dark
	c["mod_bonus"] = bonus
	return c


## Extra pay on ore credits from this run's modifiers.
func modifier_pay(cargo: Dictionary) -> int:
	var b := float(run.get("contract", {}).get("mod_bonus", 0.0))
	return int(round(cargo_value(cargo) * b))


func choose_contract(i: int) -> void:
	if i >= 0 and i < contract_offers.size():
		contract = contract_offers[i]
		run_changed.emit()


func _exit_tree() -> void:
	# Godot requires every started thread to be joined, even at shutdown.
	if _job:
		_job.join()
		_job = null


func _show_loading(job: StageJob) -> Control:
	var caption: String = job.contract.get("name", "STANDARD SURVEY")
	if job.stage == "deep":
		caption = "THE FIRST CIVILIZATION"
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.theme = UIKit.theme()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	center.add_child(box)
	var title := UIKit.label(caption, 16, UIKit.AMBER, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var scan := UIKit.Scanline.new()
	scan.custom_minimum_size.x = 190
	box.add_child(scan)
	var status := UIKit.label("DESCENDING", 11, UIKit.TEAL, true)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(status)
	_fade.add_child(center)
	_fade.color.a = 1.0
	return center


func goto(screen: String, instant: bool = false) -> void:
	if _busy:
		return
	var requested := Time.get_ticks_usec()
	_busy = true
	get_tree().paused = false
	if _fade_in and _fade_in.is_valid():
		_fade_in.kill()
	if not instant and current != null:
		var tw := create_tween()
		tw.tween_property(_fade, "color:a", 1.0, 0.25)
		await tw.finished
	if current != null:
		current.queue_free()
		current = null
		current_name = ""
		await get_tree().process_frame
	var data := {}
	var generation_us := 0
	var loading_frames := 0
	var failed := false
	if screen == "mine":
		_job = StageJob.new(run)
		var loading := _show_loading(_job)
		_job.start()
		while _job.running():
			loading_frames += 1
			await get_tree().process_frame
		loading.queue_free()
		data = _job.join()
		generation_us = _job.generation_us
		failed = data.is_empty() or not _job.matches(run)
		_job = null
		if failed:
			screen = "title"
	if screen != "mine" and run.get("stage") == "practice":
		Progress.end_practice()
		run = {}
	var script: GDScript = MINE_SCRIPT if screen == "mine" else load(SCREENS[screen])
	current = script.new()
	current.name = screen.capitalize().replace(" ", "")
	current_name = screen
	if screen == "mine":
		# Only consume the packed supplies once a new dive has a valid map.
		# An interrupted load costs nothing; descent continues the same run.
		if run.get("stage") not in ["deep", "practice"] and not run.get("works_retry", false) and not run.get("fixed_loadout", false):
			for kind: String in run.slots:
				if kind != "":
					Progress.explosives[kind] = 0
			Progress.stats["runs"] = int(Progress.stats.get("runs", 0)) + 1
			Progress.save_progress()
		current.data = data
		current.generation_us = generation_us
	get_tree().root.add_child(current)
	if screen == "mine":
		Perf.record_load(current.generation_us, current.construction_us, Time.get_ticks_usec() - requested, loading_frames)
	if failed:
		var dialog := AcceptDialog.new()
		dialog.dialog_text = "Unable to load this dive. Please try again."
		current.add_child(dialog)
		dialog.popup_centered()
	_fade_in = create_tween()
	_fade_in.tween_property(_fade, "color:a", 0.0, 0.35)
	_busy = false


func start_practice() -> void:
	if _busy or current_name != "title":
		return
	Progress.begin_practice()
	start_run(false)
	run.stage = "practice"
	run.seed = 7
	run.contract = {"name": "ROCK PRACTICE"}
	run.modifiers = []
	run.orders = []
	run.no_pressure = true
	goto("mine")


func start_run(go: bool = true) -> void:
	if _busy:
		return
	# the two explosive slots: what was bought (plus the main slot's free
	# units) goes down with you; stock of other types waits at the outpost
	var slots: Array = Progress.slots.duplicate()
	var ammo: Array = [0, 0]
	for i in 2:
		var kind: String = slots[i]
		if kind != "":
			ammo[i] = Progress.packed(kind)
	run = {
		"generation_version": int(contract.get("generation_version", MineGenerator.VERSION)),
		"seed": int(contract.get("seed", 1234)),
		"contract": modded_contract(contract, modifiers),
		"modifiers": modifiers.duplicate(),
		"slots": slots,           # explosive type per slot: [main, backup]
		"charges": ammo[0],       # units left in the main slot
		"charges2": ammo[1],      # units left in the backup slot
		"lures": Balance.LURES_PER_RUN,
		"shears": Balance.SHEARS_PER_RUN,
		"bolts": Balance.BOLTS_PER_RUN,
		"relics": [],
		"loadout": loadout.duplicate(),
		"gadget_cd": 0.0,
		"cargo": {},
		"finds": [],
		"banked": {},
		"relic": false,
		"max_depth": 0,
		"kills": 0,
		"time": 0.0,
		"ore_mined": 0,
		"scaffold": 0 if modded_contract(contract, modifiers).get("no_scaffold", false) else Balance.scaffold_capacity(Progress.level("scaffold")),
		"ladders_built": 0,
		"stage": "mine",          # "mine" (five zones) or "deep" (The First Civilization)
		"depth_offset": 0,        # cells already descended in earlier stages
		"deep_exit": false,
	}
	if go:
		goto("mine")


## Fixed missions retain their published seeds. The Works accepts a replay seed.
func start_mission(id: String, works_seed := 0) -> bool:
	return _start_mission(id, works_seed, false)


func retry_works() -> bool:
	if _busy or current_name != "mine" or not current.get("works") or current.ending:
		return false
	# A retry can come from player movement. Stop the pour now and retire the
	# body after move_and_slide has finished the current physics tick.
	current.ending = true
	current.set_physics_process(false)
	current.set_process(false)
	current.set_deferred("process_mode", Node.PROCESS_MODE_DISABLED)
	return _start_mission(run.mission, run.seed, true)


func _start_mission(id: String, works_seed: int, retry: bool) -> bool:
	if _busy:
		return false
	var m := Balance.mission(id)
	if m.is_empty() or not Progress.mission_open(id):
		return false
	start_run(false)
	run["stage"] = "mission"
	run["mission"] = id
	run["seed"] = int(m["seed"])
	run["contract"] = {"id": "mission", "name": m["name"]}
	run["modifiers"] = []
	run["no_pressure"] = not bool(m.get("pressure", true))
	if m.get("map") == "works":
		if works_seed != 0:
			run.seed = clampi(works_seed, 1, Balance.WORKS_SEED_MAX)
		run.works_retry = retry
		run.no_pressure = true
		run.slots = ["", ""]
		run.loadout = {}
		for item in ["charges", "charges2", "bolts", "lures", "shears", "scaffold"]:
			run[item] = 0
	# a mission with its own kit (The Long Fuse): the outpost stock is untouched
	var kit: Dictionary = m.get("loadout", {})
	if not kit.is_empty():
		run.fixed_loadout = true
		run.slots = (kit.get("slots", ["", ""]) as Array).duplicate()
		run.charges = int(kit.get("charges", 0))
		run.charges2 = int(kit.get("charges2", 0))
		for item in ["shears", "bolts"]:
			run[item] = int(kit.get(item, 0))
	run["mines_friendly"] = bool(m.get("mines_friendly", false))
	run["mission_fill"] = 0
	run["orders"] = [{"kind": "mission", "goal": m["goal"], "text": m["goal"], "need": int(round(float(m["target"]) * 100.0)),
		"have": 0, "done": false, "reward": int(m["reward"]) / (2 if Progress.mission_done(id) else 1)}]
	goto("mine")
	return true


func in_mission() -> bool:
	return run.get("stage", "mine") == "mission"


## Has this run's mission goal been met?
func mission_goal_met() -> bool:
	for o: Dictionary in run.get("orders", []):
		if String(o["kind"]) == "mission":
			return bool(o["done"])
	return false


## One-way descent into The First Civilization. The SAME run continues: cargo,
## relic, finds, charges, scaffold, hull and the contract all carry over.
func descend(hull_now: float, from_depth_cells: int) -> void:
	if _busy:
		return
	if run.get("stage", "mine") == "deep":
		return
	run["stage"] = "deep"
	run["hp"] = hull_now
	run["pressure"] = float(run.get("pressure", 0.0)) * Balance.PRESSURE_DESCENT_KEEP
	run["depth_offset"] = from_depth_cells
	run["max_depth"] = maxi(int(run.get("max_depth", 0)), from_depth_cells)
	goto("mine")


## Explosive type in a slot of this run (0 main, 1 backup); "" when empty.
func slot_kind(i: int) -> String:
	var s: Array = run.get("slots", Balance.EXPLOSIVE_DEFAULT)
	return String(s[i]) if i >= 0 and i < s.size() else ""


func slot_key(i: int) -> String:
	return "charges" if i == 0 else "charges2"


func slot_ammo(i: int) -> int:
	return int(run.get(slot_key(i), 0))


func has_explosive(kind: String) -> bool:
	return slot_kind(0) == kind or slot_kind(1) == kind


func has_relic(id: String) -> bool:
	return (run.get("relics", []) as Array).has(id)


## A relic id this run does not hold yet: `preferred` if it is free, else the
## next free one in the list. -1 when the run already holds every relic.
## Relics marked "deep" are only offered when `deep_ok` (The First Civilization).
func unowned_relic_id(preferred: int, deep_ok: bool = true) -> int:
	var n: int = Balance.RUN_RELICS.size()
	for k in n:
		var id := (preferred + k) % n
		var info: Dictionary = Balance.RUN_RELICS[id]
		if bool(info.get("deep", false)) and not deep_ok:
			continue
		if not has_relic(String(info["id"])):
			return id
	return -1


func in_deep() -> bool:
	return run.get("stage", "mine") == "deep"


func cargo_count() -> int:
	var n := 0
	for k in run.get("cargo", {}).keys():
		n += int(run["cargo"][k])
	return n


func cargo_value(cargo: Dictionary) -> int:
	var v := 0
	for k in cargo.keys():
		v += Balance.ore_value(int(k)) * int(cargo[k])
	return v


## Cheapest key in the rack, or -1 when empty.
func cheapest_cargo() -> int:
	var best := -1
	var bv := 1 << 30
	for k in run.get("cargo", {}).keys():
		if int(run["cargo"][k]) <= 0:
			continue
		var v := Balance.ore_value(int(k))
		if v < bv:
			bv = v
			best = int(k)
	return best


## Can this ore key go into a rack of `cap`? Yes if there is room, or if it is
## worth more than the cheapest thing carried (it will be swapped in).
func can_take(key: int, cap: int) -> bool:
	if cargo_count() < cap:
		return true
	var c := cheapest_cargo()
	return c >= 0 and Balance.ore_value(key) > Balance.ore_value(c)


func finds_value(finds: Array) -> int:
	var value := 0
	var seen: Dictionary = {}
	for id in finds:
		if typeof(id) == TYPE_INT and id >= 0 and id < Balance.KEEPSAKES.size() and not seen.has(id):
			seen[id] = true
			value += int(Balance.KEEPSAKES[id]["value"])
	return value


## Blood Bargain: extra pay on ore credits, scaled by the hull you were
## missing when you extracted.
func bargain_pay_for(ore_credits: int) -> int:
	if not has_relic("bargain"):
		return 0
	var missing := clampf(1.0 - float(run.get("hull_frac", 1.0)), 0.0, 1.0)
	return int(round(float(ore_credits) * missing * Balance.BARGAIN_MAX))


## Log damage to the digger for the run summary. Hits from the same cause
## within a second are merged (gas and steam burn every frame).
func note_damage(amount: float, cause: String) -> void:
	if run.is_empty() or amount <= 0.0:
		return
	var t := float(run.get("time", 0.0))
	var hlog: Array = run.get("hurt_log", [])
	if not hlog.is_empty() and String(hlog[-1][2]) == cause and t - float(hlog[-1][0]) < 1.0:
		hlog[-1][0] = t
		hlog[-1][1] = float(hlog[-1][1]) + amount
	else:
		hlog.append([t, amount, cause])
	run["hurt_log"] = hlog


## A few plain lines on how the dive went: what got you, and from where.
func run_summary(extracted: bool, cause: String) -> Array:
	var out: Array = []
	var t := float(run.get("time", 0.0))
	var zone := int(run.get("zone", -1))
	var where := ""
	if in_mission():
		where = ""
	elif zone >= 0 and zone < Balance.STRATUM_NAMES.size():
		where = " in %s" % String(Balance.STRATUM_NAMES[zone]).capitalize()
	var hlog: Array = run.get("hurt_log", [])
	var total := 0.0
	var by_cause: Dictionary = {}
	var recent: Dictionary = {}
	for e: Array in hlog:
		total += float(e[1])
		by_cause[e[2]] = float(by_cause.get(e[2], 0.0)) + float(e[1])
		if t - float(e[0]) <= Balance.SUMMARY_RECENT:
			recent[e[2]] = float(recent.get(e[2], 0.0)) + float(e[1])
	if not extracted:
		if cause == "abandoned contract":
			out.append("You called the dive off%s, %s in." % [where, _clock(t)])
		else:
			out.append("Killed by %s%s, %s in." % [cause if cause != "" else "something", where, _clock(t)])
			if not recent.is_empty():
				out.append("Last %d s: %s." % [int(Balance.SUMMARY_RECENT), _causes(recent)])
	else:
		out.append("Out in %s%s." % [_clock(t), " with no damage taken" if total <= 0.0 else ""])
	if total > 0.0 and (extracted or by_cause.size() > recent.size()):
		out.append("Damage taken: %d (%s)." % [int(round(total)), _causes(by_cause)])
	return out


func _causes(d: Dictionary) -> String:
	var keys: Array = d.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return float(d[a]) > float(d[b]))
	var parts: Array = []
	for k in keys.slice(0, 3):
		parts.append("%s %d" % [k, int(round(float(d[k])))])
	return ", ".join(parts)


func _clock(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]


func end_run(extracted: bool, cause: String = "") -> void:
	if _busy:
		return
	if run.get("stage") == "practice":
		goto("title")
		return
	var cargo: Dictionary = run.get("cargo", {}).duplicate()
	var credits := 0
	var relic_bonus := 0
	var finds: Array = run.get("finds", []).duplicate()
	var finds_bonus := finds_value(finds) if extracted else 0
	var deep: bool = run.get("stage", "mine") == "deep"
	var deep_bonus := Balance.DEEP_EXIT_BONUS if (extracted and deep and run.get("deep_exit", false)) else 0
	var orders: Array = []
	var orders_bonus := 0
	for o: Dictionary in run.get("orders", []):
		var met := Orders.satisfied(o, run)
		orders.append({"text": o.get("text", ""), "met": met, "reward": int(o.get("reward", 0))})
	var mod_pay := 0
	var bargain_pay := 0
	if extracted:
		orders_bonus = Orders.payout(run)
		credits = cargo_value(cargo)
		mod_pay = modifier_pay(cargo)
		bargain_pay = bargain_pay_for(credits)
		if run.get("relic", false):
			relic_bonus = int(contract.get("reward", Balance.RELIC_BONUS))
		Progress.stats["extractions"] = int(Progress.stats.get("extractions", 0)) + 1
		if run.get("relic", false):
			Progress.stats["relics"] = int(Progress.stats.get("relics", 0)) + 1
	else:
		Progress.stats["deaths"] = int(Progress.stats.get("deaths", 0)) + 1
	var depth_m := int(run.get("max_depth", 0) * Balance.METERS_PER_CELL)
	var mission_id := String(run.get("mission", ""))
	var mission_won := mission_id != "" and extracted and mission_goal_met()
	var depth_record := false
	if mission_id == "":
		# a mission's map has its own depths: they do not count as how deep
		# you have been in the mine
		depth_record = depth_m > int(Progress.stats.get("best_depth", 0))
		Progress.stats["best_depth"] = maxi(int(Progress.stats.get("best_depth", 0)), depth_m)
	var mission_first := Progress.complete_mission(mission_id) if mission_won else false
	var mission_best := Progress.record_mission_time(mission_id, float(run.get("time", 0.0))) if mission_won else false
	var earned := credits + relic_bonus + finds_bonus + deep_bonus + orders_bonus + mod_pay + bargain_pay
	var records: Array = []
	if extracted and Progress.record_max("best_haul", earned) and earned > 0:
		records.append("best haul")
	if depth_record:
		records.append("best depth")
	if Progress.record_max("most_kills", int(run.get("kills", 0))):
		records.append("most kills")
	Progress.record_max("longest_run", int(run.get("time", 0.0)))
	if mission_best:
		records.append("fastest mission")
	Progress.add_credits(earned)
	Progress.advance_visitors(run.get("freed", []))
	Progress.tutorial_done = true
	Progress.save_progress()
	last_result = {
		"generation_version": run.get("generation_version", MineGenerator.VERSION),
		"extracted": extracted, "cause": cause, "cargo": cargo, "credits": credits,
		"relic": run.get("relic", false), "relic_bonus": relic_bonus, "depth": depth_m,
		"finds": finds, "finds_bonus": finds_bonus, "orders": orders, "orders_bonus": orders_bonus,
		"modifiers": run.get("modifiers", []).duplicate(), "mod_pay": mod_pay,
		"bargain": has_relic("bargain") and extracted, "bargain_pay": bargain_pay,
		"deep": deep, "deep_exit": extracted and deep and run.get("deep_exit", false), "deep_bonus": deep_bonus,
		"kills": run.get("kills", 0), "time": run.get("time", 0.0), "seed": run.get("seed", 0),
		"rescues": run.get("rescues", 0),
		"contract": String(run.get("contract", {}).get("name", contract.get("name", ""))) if mission_id != "" else contract.get("name", ""),
		"mission": mission_id, "mission_won": mission_won, "mission_first": mission_first,
		"records": records, "summary": run_summary(extracted, cause),
	}
	roll_contracts()
	goto("results")
