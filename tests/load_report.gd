extends Node
## RD_PROFILE=1 godot --headless res://tests/load_report.tscn
## Measure instant screen changes without the cosmetic fade-out. Hash before
## the first physics tick, excluding timers, object identities and dirty queues.

var frames := 0

func _process(_delta: float) -> void:
	frames += 1


static func fingerprint(data: Dictionary) -> String:
	var g: TerrainGrid = data.grid
	var fields := data.duplicate()
	fields.erase("grid")
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([g.w, g.h, g.mat, g.hp, g.ore, g.flags, g.stratum,
			g.water, g.lava, g.sand, fields]))
	return digest.finish().hex_encode()


func _ready() -> void:
	print("BOOT %d" % Time.get_ticks_usec())
	Progress.path = "user://load_report.json"
	Settings.path = "user://load_report.cfg"
	Progress.reset()
	_run.call_deferred()


func _run() -> void:
	var seeds := [515735, 572950, 7, 1000, 8919, 4242, 16838, 24657, 314159, 999999, 1234, 86753]
	for stage in ["mine", "deep", "mission"]:
		for i in seeds.size():
			Game.contract = Balance.CONTRACTS[i % Balance.CONTRACTS.size()].duplicate()
			Game.contract.seed = seeds[i]
			Game.start_run(false)
			Game.run.stage = stage
			var id: String = Game.contract.id
			if stage == "mission":
				var m: Dictionary = Balance.MISSIONS[i % Balance.MISSIONS.size()]
				id = m.id
				Game.run.mission = id
				Game.run.seed = m.seed
				Game.run.contract = {"id": "mission", "name": m.name}
				Game.run.orders = []
				Game.run.mission_fill = 0
			frames = 0
			var start := Time.get_ticks_usec()
			await Game.goto("mine", true)
			var elapsed := Time.get_ticks_usec() - start
			var d: Dictionary = Game.current.data
			print("LOAD %s %d %s %d %d %d %d %d %d %s" % [stage, Game.run.seed, id,
					Game.current.generation_us, Game.current.construction_us, elapsed,
					frames, d.get("settle_steps", 0), d.get("water_leaks", []).size(), fingerprint(d)])
			await Game.goto("title", true)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.path))
	get_tree().quit()
