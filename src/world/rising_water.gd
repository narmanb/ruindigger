class_name RisingWater
extends Node
## RISING WATER dive modifier. After a grace period, cracks open in the rock
## near the digger and pour water for a while. Leaks come more often the longer
## the dive goes on. The total water added per stage is capped, so the fluid
## sim never runs away (and a long dive can't drown the whole mine).

var mine: Node
var t := 0.0
var next_t := Balance.RISING_GRACE
var added := 0
var leaks: Array = []        # {cell: Vector2i, left: float, acc: float}
var opened := 0
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = hash([int(Game.run.get("seed", 0)), String(Game.run.get("stage", "mine")), "rising"])


func _physics_process(delta: float) -> void:
	var pl: Player = mine.player
	if pl == null or pl.dead or mine.ending:
		return
	t += delta
	if t >= next_t and added < Balance.RISING_CAP:
		var k := clampf((t - Balance.RISING_GRACE) / Balance.RISING_RAMP, 0.0, 1.0)
		next_t = t + lerpf(float(Balance.RISING_INTERVAL[0]), float(Balance.RISING_INTERVAL[1]), k) * rng.randf_range(0.8, 1.2)
		_open_leak(mine.grid.world_to_cell(pl.global_position))
	var g: TerrainGrid = mine.grid
	for i in range(leaks.size() - 1, -1, -1):
		var l: Dictionary = leaks[i]
		l.left = float(l.left) - delta
		var c: Vector2i = l.cell
		if float(l.left) <= 0.0 or g.is_solid(c.x, c.y) or added >= Balance.RISING_CAP:
			leaks.remove_at(i)
			continue
		l.acc = float(l.acc) + Balance.RISING_RATE * delta
		var room := Balance.WATER_MAX - g.get_water(c.x, c.y)
		var n := mini(int(l.acc), room)
		if n > 0:
			l.acc = float(l.acc) - n
			g.set_water(c.x, c.y, g.get_water(c.x, c.y) + n)
			mine.water.wake(c.x, c.y)
			added += n
		if rng.randf() < delta * 3.0:
			mine.fx.dust(Vector2(c.x * 16 + 8, c.y * 16 + 1), Color(0.55, 0.75, 0.95), 1)


## A crack: an open cell right under rock, some distance from the digger and
## never in lava. Tried a few times; no leak this round if none fits.
func _open_leak(at: Vector2i) -> bool:
	var g: TerrainGrid = mine.grid
	for _i in 40:
		var d := rng.randi_range(int(Balance.RISING_DIST[0]), int(Balance.RISING_DIST[1]))
		var a := rng.randf() * TAU
		var c := at + Vector2i(roundi(cos(a) * d), roundi(sin(a) * d * 0.6))
		if not g.in_bounds(c.x, c.y) or g.is_solid(c.x, c.y) or not g.is_solid(c.x, c.y - 1):
			continue
		if g.get_lava(c.x, c.y) > 0 or g.has_flag(c.x, c.y - 1, Cell.F_PROTECTED):
			continue
		leaks.append({"cell": c, "left": Balance.RISING_POUR, "acc": 0.0})
		opened += 1
		Perf.note("leak %s" % c)
		mine.fx.burst(Vector2(c.x * 16 + 8, c.y * 16), Color(0.6, 0.8, 1.0), 6)
		Audio.play_at("hit_hard", Vector2(c.x * 16 + 8, c.y * 16), -4.0, 0.1, 0.0)
		if opened == 1 and mine.has_method("toast"):
			mine.toast("RISING WATER - the rock has started to leak")
		return true
	return false
