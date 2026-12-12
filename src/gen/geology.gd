class_name Geology
extends RefCounted
## Formation history, sampled once per dive. All later passes share these
## continuous fields. They never record runtime material or fluid changes.
var fold := PackedFloat32Array()
var bed := PackedFloat32Array()
var fracture := PackedFloat32Array()
var hardness := PackedFloat32Array()
var erosion := PackedFloat32Array()
var mineral := PackedFloat32Array()
var aquifer := PackedFloat32Array()
var dip: float
var source := RandomNumberGenerator.new()


func _init(seed_value: int, plan: WorldPlan) -> void:
	source.seed = seed_value ^ 0x67656f6c
	var warp := FastNoiseLite.new()
	warp.seed = source.randi()
	warp.frequency = 0.032
	warp.fractal_octaves = 2
	var lens := FastNoiseLite.new()
	lens.seed = source.randi()
	lens.frequency = 0.069
	lens.fractal_octaves = 2
	var phase := source.randf() * TAU
	dip = source.randf_range(0.25, 0.65) * (-1 if source.randi() & 1 else 1)
	var offset := source.randf() * Balance.GEN_FAULT_SPACING
	for field in [fold, bed, fracture, hardness, erosion, mineral, aquifer]:
		field.resize(Balance.MAP_W * Balance.MAP_H)
	for z in plan.zones:
		var r: Rect2i = z.rect
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var i := y * Balance.MAP_W + x
				var w := warp.get_noise_2d(x, y)
				var uplift := Balance.GEN_FOLD_AMPLITUDE * (w + 0.4 * sin(x * 0.12 + phase))
				var d := absf(fposmod(x - dip * y + uplift + offset, Balance.GEN_FAULT_SPACING) - Balance.GEN_FAULT_SPACING * 0.5)
				if plan.scarp.has_point(Vector2i(x, y)):
					d = 0.0
				var fault := 1.0 - smoothstep(0.0, Balance.GEN_FAULT_WIDTH, d)
				var layer := sin((y + uplift) * 0.56 + phase)
				var host := lens.get_noise_2d(x * 0.7, (y + uplift) * 1.3)
				fold[i] = uplift
				bed[i] = layer
				fracture[i] = fault
				hardness[i] = clampf(0.45 * layer + host * 0.6 - fault * 0.55, -1.0, 1.0)
				erosion[i] = clampf(0.65 * fault - hardness[i] * 0.6 + w * 0.35 - 0.12, -1.0, 1.0)
				# Mineral-rich fluids travel up faults and precipitate at contacts.
				mineral[i] = clampf(0.25 + fault * 0.5 + host * 0.5 + 0.25 * (1 - absf(layer)), 0, 1)
				aquifer[i] = clampf(0.42 + 0.35 * fault - w * 0.5 - 0.18 * layer, 0, 1)


func sample(gen: MineGenerator, r: RandomNumberGenerator, field: PackedFloat32Array, z: int, mx: int, top: int, bottom: int, min_y: int) -> Vector2i:
	var best := Vector2i.ZERO
	var score := -INF
	for k in Balance.GEN_FIELD_SAMPLES:
		var c := gen._zone_cell(r, z, mx, top, bottom, min_y)
		var v := field[gen.g.idx(c.x, c.y)]
		if v > score:
			score = v
			best = c
	return best
