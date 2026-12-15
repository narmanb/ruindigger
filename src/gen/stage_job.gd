class_name StageJob
extends RefCounted
## Single-use stage request. The owner snapshots inputs on the main thread,
## then only polls the thread until join. No scene refs cross this boundary.

var version: int
var stage: String
var seed_value: int
var contract: Dictionary
var mission: Dictionary
var generation_us := 0
var _worker := Thread.new()
var _started := false
var _fallback: Dictionary


func _init(run: Dictionary) -> void:
	version = run.get("generation_version", MineGenerator.VERSION)
	stage = run.get("stage", "mine")
	seed_value = run.get("seed", 1234)
	contract = run.get("contract", {}).duplicate(true)
	if stage == "mission":
		mission = Balance.mission(run.get("mission", "")).duplicate(true)
		if mission.get("map") == "works":
			mission.seed = seed_value


func matches(run: Dictionary) -> bool:
	return version == run.get("generation_version", MineGenerator.VERSION) and stage == run.get("stage", "mine") and seed_value == run.get("seed", 1234) \
			and contract == run.get("contract", {}) and mission.get("id", "") == run.get("mission", "")


func start() -> void:
	if _started:
		return
	_started = true
	if _worker.start(_generate) != OK:
		push_warning("Cannot start generation thread; loading synchronously")
		_fallback = _generate()


func running() -> bool:
	return _worker.is_alive()


func join() -> Dictionary:
	var result: Variant = _worker.wait_to_finish() if _worker.is_started() else _fallback
	_fallback = {}
	if result is Dictionary and result.get("valid", false) and result.get("grid") is TerrainGrid \
			and result.get("spawn") is Vector2i and result.get("entities") is Array:
		return result
	return {}


func _generate() -> Dictionary:
	var t := Time.get_ticks_usec()
	var data := {}
	match stage:
		"practice":
			data = RockPractice.generate()
		"mine":
			var generator := MineGenerator.new()
			data = generator.generate(seed_value, contract, version)
			if generator.geo and data.get("valid", false):
				generator.g.support_grade = StructuralStress.grades(generator.geo)
		"deep":
			data = FirstCivGenerator.new().generate(FirstCivGenerator.deep_seed(seed_value), contract)
		"mission":
			if not mission.is_empty():
				data = mission_map(mission)
	generation_us = Time.get_ticks_usec() - t
	return data


static func mission_map(m: Dictionary) -> Dictionary:
	if m.get("map") == "works":
		return WorksPlan.generate(m.id, m.seed)
	if String(m.get("map", "lake")) == "dock":
		return DockGenerator.new().generate(m)
	if String(m.get("map", "")) == "vault":
		return VaultGenerator.new().generate(m)
	if String(m.get("map", "")) == "fuse":
		return FuseGenerator.new().generate(m)
	return LakeGenerator.new().generate(m)
