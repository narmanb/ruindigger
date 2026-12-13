class_name Crawler
extends Node2D
## Burrow Crawler. Moves cell-to-cell along open cells that touch terrain
## (floors, walls and ceilings), so it always respects the current grid.
##
## Rules (documented in README):
##  PATROL      wander along surfaces near home.
##  INVESTIGATE heard drilling/blasts within hearing range -> path to the noise.
##  CHASE       player within sight range with grid line-of-sight -> path to player,
##              re-planned every CRAWLER_REPATH s (BFS, bounded radius).
##  ATTACK      adjacent to player -> lunge for contact damage, then cooldown.
##  TUNNEL      chasing but no open path -> chew through one SEDIMENT cell toward
##              the player (slow, audible). Never chews basalt/alloy.
##  STUNNED     hit by falling rubble or a blast -> stops for a few seconds.
##  Loses interest after CRAWLER_FORGET s with no sight and no fresh noise.

enum S { PATROL, INVESTIGATE, CHASE, ATTACK, TUNNEL, STUNNED, DEAD, FLEE }

var mine: Node
var grid: TerrainGrid
var eco: Ecosystem
var habitat: Habitat
var rng := RandomNumberGenerator.new()
var slot: int
var species: String
var chew_cd := 0.0
var investigating := false
var cell := Vector2i.ZERO
var next_cell := Vector2i.ZERO
var move_t := 1.0
var state := S.PATROL
var hp := Balance.CRAWLER_HP
# per-kind numbers (subclasses such as Flier change them in _ready)
var max_hp := Balance.CRAWLER_HP
var speed_patrol := Balance.CRAWLER_SPEED_PATROL
var speed_chase := Balance.CRAWLER_SPEED_CHASE
var bite := Balance.CRAWLER_DAMAGE
var sight := Balance.CRAWLER_SIGHT
var bite_name := "burrow crawler"
var water_hurts := true     # crawlers drown; eels and slag salamanders handle water themselves
var path: Array[Vector2i] = []
var repath_t := 0.0
var target_cell := Vector2i(-1, -1)
var forget_t := 0.0
var attack_cd := 0.0
var stun_t := 0.0
var tunnel_t := 0.0
var tunnel_cell := Vector2i(-1, -1)
var home := Vector2i.ZERO
var flash := 0.0
var facing := 1
var asleep := false
var _sleep_acc := 0.0
var spr: Sprite2D
var eye_glow: Sprite2D
var anim_t := 0.0
var mat: ShaderMaterial
var up_dir := Vector2.UP
var hitstun := 0.0
var windup := 0.0
var water_travel := Vector2.ZERO
var last_hit := ""          # what hurt it last: drill, charge, rubble, gas, lava, prop, water...


func _ready() -> void:
	grid = mine.grid
	cell = grid.world_to_cell(global_position)
	next_cell = cell
	home = cell
	eco = mine.ecosystem
	species = mine.codex_kind(self)
	slot = eco.slots
	eco.slots += 1
	rng.seed = hash([mine.seed_value, home, slot, species])
	if eco.ambient and species in ["crawler", "flier"]:
		habitat = Habitat.new(self)
	global_position = grid.cell_center(cell)
	spr = Sprite2D.new()
	spr.texture = load("res://assets/gen/crawler.png")
	spr.hframes = 4
	spr.vframes = 3
	spr.offset = Vector2(-2, -2)
	mat = ShaderMaterial.new()
	mat.shader = load("res://src/fx/flash.gdshader")
	spr.material = mat
	add_child(spr)
	eye_glow = Sprite2D.new()
	eye_glow.texture = load("res://assets/gen/glow.png")
	eye_glow.scale = Vector2(0.22, 0.22)
	mine.glow_root.add_child(eye_glow)


func _exit_tree() -> void:
	if is_instance_valid(eye_glow):
		eye_glow.queue_free()


func hit_rect() -> Rect2:
	return Rect2(global_position - Vector2(9, 7), Vector2(18, 14))


func walkable(c: Vector2i) -> bool:
	if not grid.in_bounds(c.x, c.y):
		return false
	var w := grid.w
	var i := c.y * w + c.x
	var mat := grid.mat
	if Cell.is_solid(mat[i]):
		return false
	# Outside the grid is bedrock, so every open boundary cell has
	# support. Check before applying flat offsets to avoid row wrapping.
	if c.x == 0 or c.y == 0 or c.x == w - 1 or c.y == grid.h - 1:
		return true
	return Cell.is_solid(mat[i + w]) or Cell.is_solid(mat[i + 1]) \
		or Cell.is_solid(mat[i - 1]) or Cell.is_solid(mat[i - w])


func _physics_process(delta: float) -> void:
	if state == S.DEAD:
		return
	var pl: Player = mine.player
	var dist := pl.global_position.distance_to(global_position) if pl else 9999.0
	# far away: low-frequency update, no pathfinding
	asleep = dist > 34.0 * Balance.CELL
	if asleep:
		_sleep_acc += delta
		if _sleep_acc < 0.5:
			return
		delta = _sleep_acc
		_sleep_acc = 0.0
	flash = maxf(0.0, flash - delta * 5.0)
	chew_cd = maxf(0.0, chew_cd - delta)
	attack_cd = maxf(0.0, attack_cd - delta)
	hitstun = maxf(0.0, hitstun - delta)
	if water_hurts and grid.get_water(cell.x, cell.y) >= Balance.WATER_MAX / 2:
		last_hit = "water"
		hit(Balance.WATER_CRAWLER_DPS * delta, global_position, false)
		if state == S.DEAD:
			return
	anim_t += delta
	if grid.is_solid(cell.x, cell.y):
		# terrain changed under us (rubble landed): pop to a free neighbour
		_unstick()
	elif _falls(delta):
		_visual()
		return
	if asleep:
		# Advance damage, falls and status clocks, never a distant search.
		if state in [S.CHASE, S.INVESTIGATE, S.TUNNEL]:
			forget_t -= delta
			if forget_t <= 0.0:
				state = S.PATROL
				path.clear()
		if state != S.STUNNED:
			_current(delta)
			return
	if habitat and state != S.STUNNED:
		habitat.sense()
	match state:
		S.STUNNED:
			stun_t -= delta
			if stun_t <= 0.0:
				state = S.CHASE if _sees_player() else S.PATROL
		S.PATROL:
			if _sees_player():
				_alert()
			elif _arrived():
				if habitat:
					habitat.patrol()
				else:
					_wander()
		S.INVESTIGATE:
			if _sees_player():
				_alert()
			else:
				forget_t -= delta
				repath_t -= delta
				if forget_t <= 0.0:
					state = S.PATROL
					path.clear()
				elif _arrived():
					if investigating and repath_t <= 0.0:
						if _plan(target_cell):
							investigating = false
							repath_t = Balance.CRAWLER_REPATH
					# Pause to listen after an empty search. A stream of new
					# sounds must not let early actors monopolise the budget.
					if not investigating and repath_t <= 0.0 and (cell == target_cell or path.is_empty()):
						state = S.PATROL
		S.CHASE, S.TUNNEL:
			if _sees_player():
				forget_t = Balance.CRAWLER_FORGET
				target_cell = grid.world_to_cell(pl.global_position)
			else:
				forget_t -= delta
				if mine.has_method("cloaked") and mine.cloaked():
					forget_t = minf(forget_t, Balance.DUST_CLOAK_FORGET)
				if forget_t <= 0.0:
					state = S.INVESTIGATE
					forget_t = 2.0
					investigating = true
			repath_t -= delta
			if state == S.CHASE and repath_t <= 0.0 and _arrived() and _plan(target_cell):
				repath_t = Balance.CRAWLER_REPATH
				if path.is_empty() and chew_cd <= 0.0:
					_begin_tunnel()
			if state == S.TUNNEL:
				_tunnel(delta)
			# bites are telegraphed: rear up for CRAWLER_WINDUP, then strike if
			# still in reach. A drill hit during the wind-up cancels it.
			if pl and dist < 22.0 and attack_cd <= 0.0 and windup <= 0.0 and hitstun <= 0.0 and not pl.dead:
				windup = Balance.CRAWLER_WINDUP
				Audio.play_at("crawler_alert", global_position, -8.0, 0.2, 0.3)
			if windup > 0.0:
				windup -= delta
				if windup <= 0.0:
					queue_redraw()
					attack_cd = Balance.CRAWLER_ATTACK_COOLDOWN
					if pl and not pl.dead and global_position.distance_to(pl.global_position) < 26.0 and hitstun <= 0.0:
						pl.take_damage(bite, global_position, bite_name)
						Audio.play_at("crawler_bite", global_position)
	_step(delta)
	_current(delta)
	_visual()


func _current(delta: float) -> void:
	if mine.get("water") == null:
		return
	var flow: Vector2 = mine.water.sample_contact(global_position, Vector2(6, 5))
	if flow.length() < Balance.WATER_CRAWLER_THRESHOLD:
		water_travel = water_travel.move_toward(Vector2.ZERO, Balance.CELL * delta)
		return
	water_travel += flow * Balance.WATER_CRAWLER_DRAG * minf(delta, Balance.WATER_TICK)
	var d := Vector2i.ZERO
	if absf(water_travel.x) >= Balance.CELL:
		d.x = 1 if water_travel.x > 0 else -1
	elif absf(water_travel.y) >= Balance.CELL:
		d.y = 1 if water_travel.y > 0 else -1
	if d == Vector2i.ZERO:
		return
	water_travel = Vector2.ZERO
	var n := cell + d
	if grid.is_solid(n.x, n.y):
		return
	cell = n
	next_cell = n
	move_t = 1.0
	_blocked()
	windup = 0.0
	global_position = grid.cell_center(n)


var fall_cells := 0
var _fall_t := 0.0


## Nothing left to cling to (the rock it was on collapsed or was dug away):
## it drops until it finds a surface again, and a long drop hurts. Returns
## true while it is falling. Enemies that fly or swim are walkable in open
## space, so this never applies to them.
func _falls(delta: float) -> bool:
	if move_t < 1.0 or walkable(cell) or grid.is_solid(cell.x, cell.y):
		if fall_cells > 0 and move_t >= 1.0:
			var n := fall_cells
			fall_cells = 0
			if n >= Balance.CRAWLER_FALL_SAFE:
				last_hit = "fall"
				mine.fx.dust(global_position + Vector2(0, 6), Color(0.8, 0.7, 0.55), 5)
				hit(float(n - Balance.CRAWLER_FALL_SAFE + 1) * Balance.CRAWLER_FALL_DAMAGE, global_position + Vector2(0, 8), false)
		return false
	if not grid.in_bounds(cell.x, cell.y + 1) or grid.is_solid(cell.x, cell.y + 1):
		return false
	path.clear()
	windup = 0.0
	_fall_t += delta
	if _fall_t >= Balance.CRAWLER_FALL_STEP:
		_fall_t = 0.0
		cell.y += 1
		next_cell = cell
		fall_cells += 1
		global_position = grid.cell_center(cell)
	return true


func _arrived() -> bool:
	return move_t >= 1.0


func _sees_player() -> bool:
	var pl: Player = mine.player
	if pl == null or pl.dead:
		return false
	var d := pl.global_position.distance_to(global_position)
	if d > sight * Balance.CELL:
		return false
	if d > Balance.DUST_CLOAK_NEAR * Balance.CELL and mine.has_method("cloaked") and mine.cloaked():
		return false
	return eco.visible(global_position, pl.global_position + Vector2(0, -4))


func _alert() -> void:
	if habitat:
		habitat.interrupt()
	if state != S.CHASE:
		Audio.play_at("crawler_alert", global_position, -2.0)
	state = S.CHASE
	forget_t = Balance.CRAWLER_FORGET
	target_cell = grid.world_to_cell(mine.player.global_position)
	repath_t = 0.0


func hear(pos: Vector2, radius_cells: float) -> void:
	if state in [S.DEAD, S.STUNNED, S.CHASE, S.TUNNEL, S.FLEE]:
		return
	if pos.distance_to(global_position) <= radius_cells * Balance.CELL:
		_investigate(grid.world_to_cell(pos))


## React immediately but coalesce repeated drilling while crossing a cell.
func _investigate(goal: Vector2i) -> void:
	if habitat:
		habitat.interrupt()
	if state != S.INVESTIGATE:
		repath_t = 0.0
		path.clear()
		investigating = true
	elif target_cell != goal or path.is_empty():
		investigating = true
	state = S.INVESTIGATE
	if windup > 0.0:
		queue_redraw()
	windup = 0.0
	forget_t = Balance.CRAWLER_FORGET + 2.0
	target_cell = goal


func lure(pos: Vector2) -> void:
	if state not in [S.DEAD, S.STUNNED, S.FLEE]:
		_investigate(grid.world_to_cell(pos))


func _wander() -> void:
	var opts: Array[Vector2i] = []
	for d: Vector2i in GridPath.STEPS:
		var n: Vector2i = cell + d
		if walkable(n) and (n - home).length() < 10:
			opts.append(n)
	if opts.is_empty():
		return
	# prefer continuing forward along the surface
	var fwd := cell + Vector2i(facing, 0)
	if opts.has(fwd) and rng.randf() < 0.7:
		path = [fwd]
	else:
		path = [opts[rng.randi() % opts.size()]]


func _plan(goal: Vector2i) -> bool:
	return eco.plan(self, goal)


## The pathfinder stops at the first walkable cell near the goal, which can
## be a cell or two short of it (two cells over your head, for something
## coming from above): out of biting reach. Enemies that can enter the goal
## cell itself (fliers, pool dwellers) call this after planning to walk the
## last steps straight to it.
func _finish_approach(goal: Vector2i) -> void:
	if not walkable(goal):
		return
	var at: Vector2i = path[path.size() - 1] if not path.is_empty() else cell
	for guard in 6:
		if at == goal:
			break
		var step := Vector2i(0, signi(goal.y - at.y)) if at.y != goal.y else Vector2i(signi(goal.x - at.x), 0)
		if not walkable(at + step):
			step = Vector2i(signi(goal.x - at.x), 0) if step.x == 0 else Vector2i(0, signi(goal.y - at.y))
			if step == Vector2i.ZERO or not walkable(at + step):
				break
		at += step
		path.append(at)


func _begin_tunnel() -> void:
	var pl: Player = mine.player
	if pl == null:
		return
	var to := grid.world_to_cell(pl.global_position) - cell
	var step := Vector2i(signi(to.x), 0) if absi(to.x) >= absi(to.y) else Vector2i(0, signi(to.y))
	var c := cell + step
	if grid.get_mat(c.x, c.y) == Cell.SOFT and mine.enemy_can_dig(c):
		state = S.TUNNEL
		tunnel_cell = c
		tunnel_t = Balance.CRAWLER_TUNNEL_TIME


func _tunnel(delta: float) -> void:
	if tunnel_cell.x < 0 or grid.get_mat(tunnel_cell.x, tunnel_cell.y) != Cell.SOFT \
			or not mine.enemy_can_dig(tunnel_cell) or cell.distance_squared_to(tunnel_cell) != 1:
		state = S.CHASE
		return
	tunnel_t -= delta
	if randf() < 0.2:
		mine.fx.chips(grid.cell_center(tunnel_cell), Vector2(cell - tunnel_cell), Cell.debris_color(Cell.SOFT, grid.get_stratum(cell.x, cell.y)))
	if tunnel_t <= 0.0:
		chew_cd = Balance.ECO_CHEW_REST
		mine.damage_cell(tunnel_cell, 99.0, 0, false, "crawler")
		Audio.play_at("break_soft", grid.cell_center(tunnel_cell), -4.0)
		path = [tunnel_cell]
		state = S.CHASE
		repath_t = 0.2


## Cells per second right now (subclasses may slow down, e.g. on a ladder).
func move_speed() -> float:
	return speed_chase if state in [S.CHASE, S.INVESTIGATE, S.FLEE] else speed_patrol


func _step(delta: float) -> void:
	var speed := move_speed()
	if state in [S.STUNNED, S.TUNNEL] or hitstun > 0.0 or windup > 0.0:
		speed = 0.0
	if move_t < 1.0 and grid.is_solid(next_cell.x, next_cell.y):
		next_cell = cell
		move_t = 1.0
		_blocked()
	if move_t < 1.0:
		move_t = minf(1.0, move_t + speed * delta)
		if move_t >= 1.0:
			cell = next_cell
			if habitat and state == S.PATROL:
				# Let wildlife reconsider moving prey and changing hazards.
				global_position = grid.cell_center(cell)
				return
	# a chase is re-planned every CRAWLER_REPATH seconds: when a re-plan is
	# due, wait at this cell for it instead of starting the next step of the
	# old route (otherwise the route is only renewed once it runs out)
	if (state == S.CHASE or (state == S.INVESTIGATE and investigating)) and repath_t <= 0.0 and move_t >= 1.0:
		pass
	elif move_t >= 1.0 and not path.is_empty() and speed > 0.0:
		var n: Vector2i = path.pop_front()
		if n == cell:
			_blocked()
		elif walkable(n) and (absi(n.x - cell.x) + absi(n.y - cell.y)) == 1:
			next_cell = n
			move_t = 0.0
			if n.x != cell.x:
				facing = signi(n.x - cell.x)
			if habitat and habitat.intent == Habitat.Intent.MOVE:
				queue_redraw()
		else:
			_blocked()
	var a := grid.cell_center(cell)
	var b := grid.cell_center(next_cell)
	global_position = a.lerp(b, move_t)


func _blocked() -> void:
	path.clear()
	repath_t = 0.0
	investigating = state == S.INVESTIGATE


func _unstick() -> void:
	_blocked()
	for d in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1)]:
		if not grid.is_solid(cell.x + d.x, cell.y + d.y):
			cell += d
			next_cell = cell
			move_t = 1.0
			return


func _visual() -> void:
	# orient to the surface we are clinging to
	var c := cell
	var target_up := Vector2.UP
	if grid.is_solid(c.x, c.y + 1):
		target_up = Vector2.UP
	elif grid.is_solid(c.x, c.y - 1):
		target_up = Vector2.DOWN
	elif grid.is_solid(c.x + 1, c.y):
		target_up = Vector2.LEFT
	elif grid.is_solid(c.x - 1, c.y):
		target_up = Vector2.RIGHT
	up_dir = up_dir.lerp(target_up, 0.25).normalized()
	spr.rotation = Vector2.UP.angle_to(up_dir)
	spr.flip_h = facing < 0
	var anims: Dictionary = SpriteDB.meta().get("crawler", {}).get("anims", {})
	var anim := "walk"
	match state:
		S.STUNNED:
			anim = "stun"
		S.CHASE:
			anim = "attack" if (windup > 0.0 or attack_cd > Balance.CRAWLER_ATTACK_COOLDOWN - 0.25) else "walk"
		S.INVESTIGATE:
			anim = "alert"
	if flash > 0.5:
		anim = "hurt"
	var a: Array = anims.get(anim, [0, 4])
	spr.frame = int(a[0]) + int(anim_t * (10.0 if state == S.CHASE else 6.0)) % int(a[1])
	mat.set_shader_parameter("flash", clampf(flash, 0.0, 0.6 if Settings.reduced_flashing() else 1.0))
	spr.position = Vector2(randf_range(-1, 1), 0).round() if state == S.TUNNEL else Vector2.ZERO
	if state == S.STUNNED:
		spr.position.y = sin(anim_t * 20.0)
	if windup > 0.0:
		queue_redraw()
	eye_glow.global_position = global_position + Vector2(facing * 10, -4).rotated(spr.rotation)
	var alert := state in [S.CHASE, S.TUNNEL]
	eye_glow.modulate = Color(1.0, 0.25, 0.2, 0.8) if alert else Color(1.0, 0.6, 0.2, 0.45)


func hit(dmg: float, from: Vector2, knock: bool = true) -> void:
	if state == S.DEAD:
		return
	hp -= dmg
	flash = 1.0
	queue_redraw()
	if knock:
		Audio.play_at("crawler_hit", global_position, -3.0, 0.1, 0.12)
		mine.fx.burst(global_position, Color(0.8, 0.3, 0.4), 6)
		hitstun = Balance.DRILL_HITSTUN
		windup = 0.0
		_knockback(from)
	if (state == S.PATROL or state == S.INVESTIGATE) and last_hit != "water":
		_alert()
	if hp <= 0.0:
		die()


func _knockback(from: Vector2) -> void:
	if move_t < 1.0:
		return
	var away := global_position - from
	var step := Vector2i(signi(int(away.x)), 0) if absf(away.x) >= absf(away.y) else Vector2i(0, signi(int(away.y)))
	var n := cell + step
	if step != Vector2i.ZERO and walkable(n):
		next_cell = n
		move_t = 0.35   # snap most of the way so the shove reads instantly
		path.clear()


func _draw() -> void:
	if habitat and state in [S.PATROL, S.FLEE]:
		habitat.draw()
	if hp < max_hp and state != S.DEAD:
		var w := 18.0
		var f := clampf(hp / max_hp, 0.0, 1.0)
		draw_rect(Rect2(-w * 0.5 - 1, -17, w + 2, 4), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(-w * 0.5, -16, w * f, 2), Color(1.0, 0.35, 0.3))
	if windup > 0.0:
		draw_arc(Vector2.ZERO, 12.0 + windup * 10.0, 0, TAU, 20, Color(1.0, 0.3, 0.2, 0.7), 1.0)


func stun(t: float) -> void:
	if state == S.DEAD:
		return
	if habitat:
		habitat.interrupt()
	windup = 0.0
	queue_redraw()
	state = S.STUNNED
	stun_t = t
	path.clear()


func crushed() -> void:
	stun(Balance.RUBBLE_STUN)
	last_hit = "rubble"
	hit(Balance.RUBBLE_ENEMY_DAMAGE, global_position + Vector2(0, -16))
	if state != S.DEAD:
		mine.toast("Crawler crushed by rubble!")


func die() -> void:
	if state == S.DEAD:
		return
	state = S.DEAD
	Audio.play_at("crawler_die", global_position)
	mine.fx.burst(global_position, Color(0.55, 0.5, 0.6), 14)
	mine.fx.burst(global_position, Color(0.85, 0.35, 0.45), 10)
	mine.spawn_ore(global_position, 5)
	mine.on_enemy_killed(self)
	var tw := create_tween()
	tw.tween_property(spr, "scale", Vector2(1.3, 0.2), 0.18)
	tw.parallel().tween_property(spr, "modulate:a", 0.0, 0.25)
	tw.tween_callback(queue_free)
