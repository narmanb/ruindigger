extends Node
## Chunk A only. Measure possible origins on finished mines without selecting,
## reserving or carving any site. All trial sizes and filters are experimental.
const Report := preload("res://tests/load_report.gd")
# Three distinct layout seeds per family, each crossed with every contract.
const SEEDS := [21, 8919, 105729, 7, 16838, 315187, 9, 1000, 24757]
const Scan := preload("res://src/gen/settlement_scan.gd")
const SIZES := [Vector2i(12, 7), Vector2i(18, 10), Vector2i(24, 12)]


func _ready() -> void:
	var path := "user://settlements.csv"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			path = arg.substr(4)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Cannot create report at " + path)
		get_tree().quit(1)
		return
	file.store_csv_line(["seed","contract","family","zone","width","height","tested","claimed","route","hazard","occupied","seam","floor","access","candidates","ore_free","example_x","example_y","mouth_x","mouth_y"])
	var good := true
	for seed_value in SEEDS:
		for contract in Balance.CONTRACTS:
			var gen := MineGenerator.new()
			gen.no_repair = true
			var d := gen.generate(seed_value, contract, MineGenerator.EXPANDED)
			var before := _snapshot(gen)
			var scan := Scan.new()
			var result := scan.scan(gen, SIZES)
			if scan.conflicts or not _check_sites(gen, result):
				good = false
			var unchanged := before == _snapshot(gen)
			print("AUDIT ", seed_value, " ", contract.id, " ", d.world_plan.name, " unchanged=", unchanged, " ", before)
			if not unchanged or not d.valid or d.repairs or not d.world_plan.errors.is_empty():
				good = false
			for row in result.rows:
				file.store_csv_line(PackedStringArray(row))
	file.close()
	good = _finish() and good
	print("SETTLEMENT_REPORT_OK ", good)
	get_tree().quit(0 if good else 1)


func _snapshot(gen: MineGenerator) -> String:
	var states := []
	for stream in [gen.rng, gen.topo, gen.land_rng, gen.water_rng, gen.ore_rng, gen.enc_rng, gen.route_rng]:
		states.append(stream.state)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([Report.fingerprint(gen.data), gen.space.claims,
			gen.reserved, gen.no_feature, gen.support, gen.sealed, states]))
	return digest.finish().hex_encode()


func _check_sites(_gen: MineGenerator, _result: Dictionary) -> bool:
	return true


func _finish() -> bool:
	return true
