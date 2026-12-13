extends Node
## Run independently of the normal deep suite with distinct contract seeds.
func _ready() -> void:
	var n := 12
	var start := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seeds="):
			n = int(a.substr(6))
		if a.begins_with("start="):
			start = int(a.substr(6))
	var failures := 0
	print("seed result family plant districts links quench sluice repairs sealed pockets gate_s powered_s gen_ms")
	for s in range(start, start + n):
		var gen := FirstCivGenerator.new()
		var t0 := Time.get_ticks_msec()
		var d := gen.generate(FirstCivGenerator.deep_seed(s))
		var ms := Time.get_ticks_msec() - t0
		var pockets := RouteCheck.sealed_pockets(d.grid, d.spawn).filter(func(c): return not gen._in_container(c))
		var walk := RouteCheck.reachable(d.grid, d.spawn)
		var reached := walk.has(d.gate) and walk.has(d.get("first_light_seat"))
		for c in d.get("power_route", {}).get("consoles", []):
			reached = reached and walk.has(c)
		var ok: bool = d.valid and d.repairs == 0 and d.quench_pairs and d.sluices and pockets.is_empty() and reached
		print("CITY %d %s %s %s %d %d %d %d %d %d %d %.2f %.2f %d" % [s, "PASS" if ok else "FAIL", d.city.name.replace(" ", "_"), "west" if d.city.plant_left else "east", d.city.districts.size(), d.city.links.size(), d.quench_pairs, d.sluices, d.repairs, d.get("traps_sealed", 0), pockets.size(), d.get("dig_to_gate_s", -1), d.get("power_route", {}).get("seconds", -1), ms])
		if not ok:
			failures += 1
			print("  objectives on foot=", reached, " errors=", d.city.errors.slice(0, 5), " overlaps=", d.plan.overlaps, " pockets=", pockets.slice(0, 5))
	print("City plans checked %d, failed %d" % [n, failures])
	get_tree().quit(int(failures != 0))
