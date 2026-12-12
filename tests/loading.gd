extends RefCounted
## Exercise the same worker and screen flow as a real dive.
const Report := preload("res://tests/load_report.gd")


static func run(t: Node) -> void:
	t.section("stage generation and handoff")
	# Guard the Godot 4.6 draw sequence used by fixed lake missions.
	var sim := WaterSim.for_generation(TerrainGrid.new(), 4107)
	seed(4107)
	var same := true
	for i in 4096:
		if sim._unit() != randf() or sim._range(-3.0, 3.0) != randf_range(-3.0, 3.0):
			same = false
			break
	t.check(same, "private droplet RNG matches legacy global draws")
	# Generate twice, changing the global RNG between runs. A change to *any*
	# layer, entity, mission goal, route, prop, or diagnostic breaks equality.
	for stage in ["mine", "deep", "lake", "dock", "lake2"]:
		var request := {"stage": stage, "seed": 515735, "contract": Balance.CONTRACTS[0].duplicate()}
		if stage != "mine" and stage != "deep":
			request.stage = "mission"
			request.mission = stage
			request.seed = Balance.mission(stage).seed
		var expected := Report.fingerprint(StageJob.new(request)._generate())
		var job := StageJob.new(request)
		request.contract.id = "changed"
		t.check(not job.matches(request), stage + ": nested inputs are isolated")
		seed(19)
		var first := randi()
		seed(19)
		job.start()
		job.start()
		var frames := 0
		while job.running():
			frames += 1
			await t.get_tree().process_frame
		var data := job.join()
		t.check(randi() == first, stage + ": generation leaves global RNG alone")
		t.check(frames > 1 and job.generation_us > 0, stage + ": main loop advanced during generation")
		t.check(not data.is_empty() and Report.fingerprint(data) == expected, stage + ": full worker fingerprint")
		t.check(job.join().is_empty(), stage + ": result handed off only once")
	var bad := StageJob.new({"stage": "mission", "mission": "missing"})
	bad.start()
	t.check(bad.join().is_empty(), "invalid mission cannot attach a partial world")

	t.section("interrupted and repeated transitions")
	Game.contract = Balance.CONTRACTS[0].duplicate()
	Game.contract.seed = 7
	Progress.charges = 1
	var runs := int(Progress.stats.runs)
	Game.start_run()
	t.check(Game._busy and Game._job != null, "started a real transition")
	Game.run.seed += 1
	while Game._busy:
		await t.get_tree().process_frame
	t.check(Game.current_name == "title" and not Game._job, "stale stage rejected and transition unlocked")
	t.check(Progress.charges == 1 and Progress.stats.runs == runs, "failed load keeps supplies and stats")
	for i in 2:
		Game.start_run()
		Game.start_run()
		Game.descend(10, 42)
		Game.goto("title", true)
		t.check(not Game.start_mission("lake"), "mission cannot replace a pending run")
		await t.wait_for_load()
		t.check(Game.current.stage == "mine" and Game.run.seed == 7, "only the initial request was accepted")
		t.check(Progress.charges == 0 and Progress.stats.runs == runs + i + 1, "one debit per successful dive")
		var sample := Perf.last_load
		t.check(sample.loading_frames > 1 and sample.construction_us > 0 and sample.generation_us > 0 \
				and sample.playable_us >= sample.generation_us + sample.construction_us, "non-overlapping load timings")
		Game.descend(70.0, Balance.MAP_H)
		await t.wait_for_load()
		t.check(Game.current.stage == "deep" and Progress.stats.runs == runs + i + 1, "descent continues the run")
		await Game.goto("title", true)
		t.check(not Game._job and not Game._busy, "no worker left after exit")
