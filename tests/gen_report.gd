extends Node
## Generation sweep report: every seed x contract, validity + GenMetrics.
##   godot --headless res://tests/gen_report.tscn -- seeds=125 out=/tmp/report.csv
## Prints aggregate min/mean/max per metric and lists any invalid seeds.

func _ready() -> void:
	var n := 125
	var version := MineGenerator.VERSION
	var out := ""
	var start := 1000
	var offset := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("version="):
			version = int(a.substr(8))
		elif a.begins_with("seeds="):
			n = int(a.substr(6))
		elif a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("offset="):
			offset = int(a.substr(7))
		elif a.begins_with("start="):
			start = int(a.substr(6))
	var rows: Array = []
	var keys: Array = []
	var invalid: Array = []
	var combos := {}
	var t_all := Time.get_ticks_msec()
	# Change only execution order for a resumed investigation. Preserve every
	# case, and restore the normal CSV order for paired comparisons.
	for sample in n:
		var i := posmod(sample + offset, n)
		for ci in Balance.CONTRACTS.size():
			var seed_value := start + i * 7919 + ci * 104729
			var gen := MineGenerator.new()
			var t0 := Time.get_ticks_msec()
			var d := gen.generate(seed_value, Balance.CONTRACTS[ci], version)
			d["gen_ms"] = Time.get_ticks_msec() - t0
			var m := GenMetrics.compute(d, gen.geo if gen.geo else Geology.new(seed_value, gen.world))
			m["seed"] = seed_value
			m["contract"] = Balance.CONTRACTS[ci]["id"]
			m["valid"] = 1 if d["valid"] else 0
			m["repairs"] = d["repairs"]
			m["water_leaks"] = d.get("water_leaks", []).size()
			m["settle_steps"] = d.get("settle_steps", 0)
			m["keepsakes"] = d.get("finds", []).size()
			var failed: Array = []
			if not d.valid or m.traps or d.repairs or m.keepsakes != Balance.ZONE_COUNT:
				failed.append("valid=%s repairs=%s traps=%s finds=%s" % [d.valid, d.repairs, m.traps, m.keepsakes])
			if version >= MineGenerator.WORKSHOP:
				var issue := preload("res://tests/settlement_audit.gd").check(gen)
				var sites := Settlements.sites(d)
				m["settlement_zone"] = sites[0].zone if not sites.is_empty() else -1
				m["settlements"] = sites.size()
				m["settlement_shortfall"] = d.get("settlement_shortfall", 0)
				var names := PackedStringArray()
				for site: Dictionary in sites:
					names.append("%s@%d" % [Settlements.faction(site), site.zone])
				combos[" ".join(names)] = combos.get(" ".join(names), 0) + 1
				if issue != "":
					failed.append("settlement " + issue)
			if version >= MineGenerator.EXPANDED:
				var missing := preload("res://tests/area_jump.gd").missing_landings(d)
				m["missing_landings"] = missing.size()
				if not missing.is_empty():
					failed.append("missing landings=%s" % str(missing))
			if version >= MineGenerator.COMPACT:
				for k in ["water_leaks", "capacity_errors", "overlaps", "chamber_fixes", "failed_edges"]:
					if m[k] != 0:
						failed.append("%s=%s" % [k, m[k]])
				if not m.at_rest or not m.spore_encounter or not m.descent or m.no_ladder_gates != 2:
					failed.append("rest=%s encounter=%s descent=%s gates=%s" % [m.at_rest, m.spore_encounter, m.descent, m.no_ladder_gates])
				if m.first_reward < 0 or m.first_reward > 90 or m.ore_value < 10000 or m.ore_value > 29500:  # V9 encounter veins add ~1k
					failed.append("reward=%s ore=%s" % [m.first_reward, m.ore_value])
			if not failed.is_empty():
				var msg := "%d/%s %s %s" % [seed_value, m.contract, failed, d.get("world_plan", {}).get("errors", [])]
				invalid.append(msg)
				print("FAIL ", msg)
			if (rows.size() + 1) % 20 == 0:
				print("Progress %d/%d, failures %d" % [rows.size() + 1, n * Balance.CONTRACTS.size(), invalid.size()])
			for k in m.keys():
				if not keys.has(k):
					keys.append(k)
			rows.append(m)
	if offset and n > 0:
		var split := posmod(-offset, n) * Balance.CONTRACTS.size()
		rows = rows.slice(split) + rows.slice(0, split)
	print("combos: %d  total %.1fs" % [rows.size(), (Time.get_ticks_msec() - t_all) / 1000.0])
	for k in keys:
		if k in ["seed", "contract", "factions"]:
			continue
		var lo := INF
		var hi := -INF
		var tot := 0.0
		var cnt := 0
		for r in rows:
			if r.has(k):
				var v := float(r[k])
				lo = minf(lo, v)
				hi = maxf(hi, v)
				tot += v
				cnt += 1
		print("%-18s min %9.2f  mean %9.2f  max %9.2f" % [k, lo, tot / maxi(cnt, 1), hi])
	if not combos.is_empty():
		var kinds := {}
		for combo: String in combos:
			for part in combo.split(" ", false):
				var f := part.get_slice("@", 0)
				var z := int(part.get_slice("@", 1))
				kinds[f] = kinds.get(f, 0) + combos[combo]
				kinds[Balance.STRATUM_NAMES[z]] = kinds.get(Balance.STRATUM_NAMES[z], 0) + combos[combo]
		print("settlement sites by faction and zone: ", kinds)
		var shapes := {}
		for combo: String in combos:
			var fs := PackedStringArray()
			for part in combo.split(" ", false):
				fs.append(part.get_slice("@", 0))
			fs.sort()
			var key := "+".join(fs) if not fs.is_empty() else "none"
			shapes[key] = shapes.get(key, 0) + combos[combo]
		print("settlement combinations: ", shapes)
	print("invalid or repaired: %d" % invalid.size())
	for s in invalid:
		print("  ", s)
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_line(",".join(PackedStringArray(keys)))
		for r in rows:
			var vals := PackedStringArray()
			for k in keys:
				vals.append(str(r.get(k, "")))
			f.store_line(",".join(vals))
		f.close()
	get_tree().quit(0 if invalid.is_empty() else 1)
