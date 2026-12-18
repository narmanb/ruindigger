class_name ZoneEvents
extends Node2D
## Deep-zone hazard events (0.36.0), built with the mine at runtime from a seeded
## RNG (never a generation stream), so maps stay the same.
##   Drowned Aqueducts: sluice outlets in the walls beside the main route. Each
##   runs on its own timer: quiet, then a warning (lamp flashes, gears grind),
##   then a few seconds of water blasting out. Time your crossing.
##   Crystal Hollows: resonance. Heavy drilling and blasts make the crystals hum;
##   when the hum peaks, ceiling rock near you shakes loose and comes down after
##   a short warning. The hum fades when you ease off.

var mine: Node
var sluices: Array[Sluice] = []
var resonance := 0.0
var _hum_warned := false
var rng := RandomNumberGenerator.new()


func build(m: Node) -> void:
	mine = m
	rng.seed = hash([int(mine.data.get("seed", 0)), "zone_events"])
	if mine.stage != "mine":
		return
	_place_sluices()


# --- Sluices -------------------------------------------------------------------
func _place_sluices() -> void:
	var g: TerrainGrid = mine.grid
	var route: Array = mine.data.get("route", [])
	var cands: Array = []
	var seen := {}
	for rc: Vector2i in route:
		if g.get_stratum(rc.x, rc.y) != Balance.Z_AQUEDUCT or g.is_solid(rc.x, rc.y) or not g.is_solid(rc.x, rc.y + 1):
			continue
		for side in [-1, 1]:
			# the nearest wall along the floor row, a few cells away
			for d in range(2, Balance.SLUICE_REACH + 1):
				var w := Vector2i(rc.x + side * d, rc.y)
				if not g.in_bounds(w.x, w.y):
					break
				if g.is_solid(w.x, w.y):
					var mouth := w - Vector2i(side, 0)
					if seen.has(w) or g.has_flag(w.x, w.y, Cell.F_PROTECTED) or g.get_water(mouth.x, mouth.y) > 0 or g.is_solid(mouth.x, mouth.y):
						break
					seen[w] = true
					cands.append([w, -side])
					break
				if g.is_solid(w.x, w.y + 1) == false:
					break      # the floor drops away: not a corridor
	# spread them out along the route
	var picked: Array = []
	for i in range(cands.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = cands[i]
		cands[i] = cands[j]
		cands[j] = tmp
	for c: Array in cands:
		if picked.size() >= Balance.SLUICES_PER_MAP:
			break
		var ok := true
		for p: Array in picked:
			if (p[0] as Vector2i).distance_to(c[0]) < Balance.SLUICE_SPACING:
				ok = false
		if ok:
			picked.append(c)
	for p: Array in picked:
		var s := Sluice.new()
		s.events = self
		s.cell = p[0]
		s.side = p[1]
		# the outlet is machinery: its own water must not wear it away
		mine.grid.set_flag(s.cell.x, s.cell.y, Cell.F_PROTECTED)
		s.t = rng.randf_range(4.0, Balance.SLUICE_IDLE[1])
		s.position = Vector2(s.cell.x * Balance.CELL + (Balance.CELL if s.side > 0 else 0), (s.cell.y + 0.5) * Balance.CELL)
		add_child(s)
		sluices.append(s)


## One outlet in a wall. States: idle -> warn -> gush -> idle.
class Sluice:
	extends Node2D
	var events: ZoneEvents
	var cell: Vector2i
	var side := 1             # the way the water comes out
	var state := 0            # 0 idle, 1 warn, 2 gush
	var t := 10.0
	var poured := 0
	var _flash := 0.0

	func _ready() -> void:
		z_index = 1           # over the rock face it is set into

	func _physics_process(delta: float) -> void:
		var mine: Node = events.mine
		var g: TerrainGrid = mine.grid
		if not g.is_solid(cell.x, cell.y):
			queue_free()      # its wall was dug or blown away
			return
		var pl: Player = mine.player
		var near := pl != null and pl.global_position.distance_to(global_position) < Balance.SLUICE_WAKE * Balance.CELL
		t -= delta
		_flash += delta
		match state:
			0:
				if t <= 0.0 and near:
					state = 1
					t = Balance.SLUICE_WARN
					Audio.play_at("gas_warn", global_position, -6.0, 0.1, 0.0)
			1:
				if t <= 0.0:
					state = 2
					t = Balance.SLUICE_GUSH
					Audio.play_at("jet", global_position, -2.0, 0.1, 0.0)
					Perf.note("sluice opens %s" % cell)
					mine.shake_at(global_position, 0.25)
			2:
				var w: WaterSim = mine.water
				if poured < Balance.SLUICE_CAP and w.drop_count() < Balance.WATER_MAX_DROPS - 8:
					var n := int(Balance.SLUICE_RATE * delta)
					w._emit_jet(cell, side, n, Balance.SLUICE_SPEED)
					poured += n
				if t <= 0.0:
					state = 0
					t = events.rng.randf_range(float(Balance.SLUICE_IDLE[0]), float(Balance.SLUICE_IDLE[1]))
		queue_redraw()

	func _draw() -> void:
		# a bronze frame and grate set in the rock, lamp above: dark, amber, red
		# the node sits on the wall's face; the grate is set into the wall behind it
		var r := Rect2(Vector2(-7.0 if side > 0 else 0.0, -8.0), Vector2(7, 16))
		draw_rect(r.grow(1.0), Color("2a2220"))
		draw_rect(r, Color("6b4a2c"))
		for i in 4:
			draw_rect(Rect2(r.position + Vector2(1, 2 + i * 3.5), Vector2(5, 1.5)), Color("1c1614"))
		var lamp := Color("3a2a20")
		if state == 1:
			lamp = Color("ff4a3a") if int(_flash * 8.0) % 2 == 0 else Color("5a1a14")
		elif state == 0:
			lamp = Color("e8a83a")
		elif state == 2:
			lamp = Color("ff4a3a")
		draw_rect(Rect2(r.position + Vector2(2, -4), Vector2(3, 3)), lamp)
		if state == 1 and int(_flash * 8.0) % 2 == 0:
			draw_circle(r.position + Vector2(3.5, -2.5), 4.0, Color(1.0, 0.3, 0.2, 0.25))


# --- Resonance ----------------------------------------------------------------
## Drill hits and blasts in the Crystal Hollows feed the hum.
func on_drill(c: Vector2i, amount: float) -> void:
	if mine.grid.get_stratum(c.x, c.y) == Balance.Z_CRYSTAL:
		resonance += amount * Balance.RESONANCE_DRILL


func on_blast(pos: Vector2) -> void:
	var c: Vector2i = mine.grid.world_to_cell(pos)
	if mine.grid.get_stratum(c.x, c.y) == Balance.Z_CRYSTAL:
		resonance += Balance.RESONANCE_BLAST


func _physics_process(delta: float) -> void:
	if mine == null or mine.stage != "mine":
		return
	resonance = maxf(0.0, resonance - Balance.RESONANCE_DECAY * delta)
	if resonance >= Balance.RESONANCE_WARN and not _hum_warned:
		_hum_warned = true
		mine.toast("The crystals are humming. Ease off the drill.")
		Audio.play("rumble", -8.0)
	elif resonance < Balance.RESONANCE_WARN * 0.5:
		_hum_warned = false
	if resonance >= 100.0:
		resonance = 0.0
		_hum_warned = false
		_shake_loose()


## Like a pressure tremor: a few ceiling cells near you loosen and fall after a warning.
func _shake_loose() -> bool:
	var g: TerrainGrid = mine.grid
	var pl: Player = mine.player
	if pl == null:
		return false
	var pc: Vector2i = g.world_to_cell(pl.global_position)
	var cells: Array[Vector2i] = []
	var r := Balance.RESONANCE_RADIUS
	for _a in 240:
		if cells.size() >= Balance.RESONANCE_CELLS:
			break
		var c := pc + Vector2i(rng.randi_range(-r, r), rng.randi_range(-r, 1))
		if absi(c.x - pc.x) <= 1:
			continue          # never straight overhead
		if not g.in_bounds(c.x, c.y) or not (g.get_mat(c.x, c.y) in [Cell.SOFT, Cell.HARD]) or g.get_ore(c.x, c.y) != 0:
			continue
		if g.has_flag(c.x, c.y, Cell.F_PROTECTED) or g.is_solid(c.x, c.y + 1) or cells.has(c) or mine.is_anchored(c) or mine.collapse.pending.has(c):
			continue
		cells.append(c)
	if cells.is_empty():
		return false
	for c in cells:
		g.set_mat(c.x, c.y, Cell.LOOSE)
		mine.collapse.pending[c] = Balance.RESONANCE_WARN_T * rng.randf_range(0.9, 1.3)
	Audio.play("rumble", 0.0)
	mine.shake(0.45)
	Perf.note("resonance %d cells" % cells.size())
	mine.toast("RESONANCE - the crystals shake the ceiling loose!")
	return true
