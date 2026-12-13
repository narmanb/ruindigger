extends Node
## Bounded proof timings, seed, exact control sequence and fluid accounting.
func _ready() -> void:
	var count := 32
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("seeds="):
			count = int(arg.substr(6))
	var failures := 0
	for info: Dictionary in Balance.WORKS:
		for i in count:
			var number: int = 1 + (info.seed - 1 + i * 7919) % Balance.WORKS_SEED_MAX
			var start := Time.get_ticks_usec()
			var d := WorksPlan.generate(info.id, number)
			var us := Time.get_ticks_usec() - start
			if d.is_empty():
				failures += 1
				print("FAIL ", info.id, " ", number)
				continue
			print("WORKS ", JSON.stringify({"id": info.id, "seed": number, "us": us, "attempts": d.attempts,
				"initial": d.works.initial, "loads": d.works.loads, "targets": d.works.targets,
				"links": d.works.get("links", []), "cables": d.works.cables, "pair": d.works.pair,
				"solutions": d.witnesses}))
	print("MACHINES ", count * Balance.WORKS.size(), " failures ", failures)
	get_tree().quit(int(failures != 0))
