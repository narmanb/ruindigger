class_name Player
extends CharacterBody2D
## Exosuit miner: platforming (coyote, buffer, variable jump, jet burst, wall
## jump, ladders), short-range drill with aim assist, demolition charges.

signal died(cause: String)
signal hurt(amount: float)

const HALF := Vector2(5.5, 13.0)     # collision half extents (11 x 26)
const C := 16

var mine: Node = null                # Mine scene (grid, fx, entities)
var grid: TerrainGrid
var water: WaterSim
var water_drift := Vector2.ZERO

# stats (from upgrades)
var max_hp := 100.0
var hp := 100.0
var heat := 0.0
var heat_cap := 100.0
var drill_level := 0
var overheated := false
var invuln := 0.0
var dead := false
var controls_enabled := true
var input_override: Dictionary = {}  # tests drive the player through this

# movement state
var facing := 1
var coyote := 0.0
var buffer := 0.0
var jet_ready := true
var wall_lock := 0.0
var on_ladder := false
var ladder_regrab_blocked := false
var _platform_drop_time := 0.0
var _platform_drop_surface := 0.0
var _drop_bodies: Array[RID] = []
var was_on_floor := true
var jumping := false
var fall_peak := 0.0

# drill state
var drilling := false
var drill_dir := Vector2i(1, 0)
var drill_tick := 0.0
var cool_delay := 0.0
var targets: Array[Vector2i] = []
var drill_contact := Vector2.ZERO
var drill_blocked := false
var _diag_push := 0.0              # s left of the hop onto a step cut by diagonal drilling
var diag_hops := 0                 # steps climbed by diagonal drilling (tests)
var wade_steps := 0                # steps taken through shallow water (splashes)
var drill_regrow := 1.0            # 0 = drill just fired off as a rocket, 1 = fully grown back
var recoil := 0.0                  # px the drill arm is knocked back toward the shoulder (visual only)
var _recoil_v := 0.0
var _squash_t := 0.0               # landing squash, visual only
var _squash_amt := 0.0
var _anim_t := 0.0
var _step_t := 0.0
var _land_t := 0.0
var _hurt_t := 0.0
var _blocked_msg_t := 0.0
var _loop_name := ""

var body_sprite: Sprite2D
var drill_sprite: Sprite2D
var lamp: PointLight2D
var preview: Node2D
var meta: Dictionary
var flash_mat: ShaderMaterial


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 4.0
	floor_max_angle = deg_to_rad(50)
	safe_margin = 0.5
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = HALF * 2.0
	shape.shape = rect
	add_child(shape)
	meta = SpriteDB.meta().get("player", {})
	flash_mat = ShaderMaterial.new()
	flash_mat.shader = load("res://src/fx/flash.gdshader")
	body_sprite = Sprite2D.new()
	body_sprite.texture = load("res://assets/gen/player.png")
	body_sprite.hframes = 8
	body_sprite.vframes = 3
	# sprite feet (2 rows above the frame bottom) sit on the collider bottom
	body_sprite.offset = Vector2(0, 11.0 - (_frame_h() - 2.0) + _frame_h() / 2.0)
	body_sprite.material = flash_mat
	add_child(body_sprite)
	drill_sprite = Sprite2D.new()
	drill_sprite.texture = load("res://assets/gen/drill.png")
	drill_sprite.hframes = 4
	drill_sprite.vframes = 2
	drill_sprite.centered = false
	drill_sprite.offset = Vector2(-3, -8)
	drill_sprite.material = flash_mat
	add_child(drill_sprite)
	lamp = PointLight2D.new()
	lamp.texture = load("res://assets/gen/light.png")
	lamp.texture_scale = 1.55
	lamp.energy = 1.25
	lamp.color = Color(1.0, 0.9, 0.75)
	lamp.position = Vector2(4, -10)
	add_child(lamp)
	var fill := PointLight2D.new()
	fill.texture = lamp.texture
	fill.texture_scale = 0.55
	fill.energy = 0.55
	fill.color = Color(0.8, 1.0, 0.85)
	add_child(fill)
	preview = TargetPreview.new()
	preview.player = self
	preview.top_level = true
	preview.z_index = 5
	add_child(preview)


func setup_stats() -> void:
	drill_level = Progress.level("drill")
	heat_cap = Balance.heat_capacity(Progress.level("heat"))
	max_hp = Balance.hull(Progress.level("hull")) + (Balance.SPINE_HULL if Game.has_relic("spine") else 0.0)
	hp = max_hp
	# a run that continues into another stage keeps the hull it arrived with
	if Game.run.has("hp"):
		hp = clampf(float(Game.run["hp"]), 1.0, max_hp)


# ---------------------------------------------------------------------------
# input helpers (actions, or a dictionary injected by automated tests)
func _pressed(a: String) -> bool:
	if not input_override.is_empty():
		return bool(input_override.get(a, false))
	return controls_enabled and Input.is_action_pressed(a)


func _just(a: String) -> bool:
	if not input_override.is_empty():
		var v: bool = bool(input_override.get(a + "_just", false))
		input_override[a + "_just"] = false
		return v
	return controls_enabled and Input.is_action_just_pressed(a)


func _just_released(a: String) -> bool:
	if not input_override.is_empty():
		return not bool(input_override.get(a, false))
	return controls_enabled and Input.is_action_just_released(a)


func _axis() -> float:
	if not input_override.is_empty():
		return float(input_override.get("x", 0.0))
	if not controls_enabled:
		return 0.0
	return Input.get_axis("move_left", "move_right")


func _aim_y() -> float:
	if not input_override.is_empty():
		return float(input_override.get("y", 0.0))
	if not controls_enabled:
		return 0.0
	return Input.get_axis("aim_up", "aim_down")


# ---------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	if dead:
		return
	_update_platform_drop(delta)
	invuln = maxf(0.0, invuln - delta)
	wall_lock = maxf(0.0, wall_lock - delta)
	_hurt_t = maxf(0.0, _hurt_t - delta)
	_blocked_msg_t = maxf(0.0, _blocked_msg_t - delta)
	_update_current(delta)
	var ax := _axis()
	var ay := _aim_y()
	if absf(ax) < 0.25:
		ax = 0.0
	if ax != 0.0 and wall_lock <= 0.0 and not drilling:
		facing = 1 if ax > 0 else -1
	elif ax != 0.0 and drilling and (absf(ay) < 0.5 or absf(ax) > 0.5):
		facing = 1 if ax > 0 else -1       # (a diagonal aim turns you too)
	if _diag_push > 0.0:
		_diag_push -= delta
		ax = float(facing) * 0.7           # carried forward onto the step just cut

	var on_floor := is_on_floor()
	if on_floor:
		coyote = Balance.COYOTE_TIME
		jet_ready = true
	else:
		coyote -= delta
	if _just("jump"):
		buffer = Balance.JUMP_BUFFER
	else:
		buffer -= delta
	if on_floor and ay > 0.5 and buffer > 0.0:
		_start_platform_drop()

	# --- ladders ---
	var ladder_here := _platform_drop_time <= 0.0 and _ladder_overlap()
	var grab_assist := bool(Settings.get_value("jump_grabs_ladders"))
	if not _ladder_overlap(C * 0.5):
		ladder_regrab_blocked = false
	if grab_assist and ladder_here and not on_ladder and not on_floor and velocity.y > 0.0 and buffer > 0.0 and not ladder_regrab_blocked:
		on_ladder = true
		ladder_regrab_blocked = true
		velocity = Vector2.ZERO
		buffer = 0.0
		jumping = false
	if ladder_here and not on_ladder and (ay < -0.5 or (ay > 0.5 and not on_floor)) and not (grab_assist and ladder_regrab_blocked):
		on_ladder = true
		velocity = Vector2.ZERO
	if on_ladder and not ladder_here:
		on_ladder = false
	if on_ladder:
		jet_ready = true
		# A mostly vertical finger push should climb without drifting off the rail.
		if InputSetup.last_device == "touch" and absf(ay) > 0.5 and absf(ax) < absf(ay) * Balance.TOUCH_LADDER_AXIS_RATIO:
			ax = 0.0
		velocity.y = ay * Balance.LADDER_SPEED if absf(ay) > 0.3 else 0.0
		velocity.x = ax * Balance.RUN_SPEED * 0.6
		if ladder_here:
			# gently centre on the ladder column for a clean climb
			var lc: float = (floorf(global_position.x / C) + 0.5) * C
			if absf(ax) < 0.1:
				global_position.x = move_toward(global_position.x, lc, 60.0 * delta)
		if buffer > 0.0:
			buffer = 0.0
			on_ladder = false
			ladder_regrab_blocked = grab_assist
			velocity.y = -Balance.JUMP_VELOCITY * 0.85
			jumping = true
			Audio.play("jump", -6.0)
		if on_floor and ay > 0.5 and not _ladder_below():
			on_ladder = false
	else:
		_move_normal(delta, ax, on_floor)

	_update_drill(delta, ax, ay)
	if _just("charge"):
		use_explosive(0, ay)
	if _just("charge2"):
		use_explosive(1, ay)
	if _just("interact") and mine:
		mine.player_interact(self)
	if _just("ladder") and mine:
		mine.build_ladder(self)
	if _just("gadget") and mine:
		mine.use_gadget(self)
	if _just("lure") and mine:
		throw_lure()
	if _just("shear") and mine:
		throw_shear(ay)
	if _just("bolt") and mine:
		fire_bolt(ay)

	move_and_slide()
	var now_floor := is_on_floor()
	if now_floor and not was_on_floor:
		var impact := fall_peak
		if impact > 200.0:
			_land_t = 0.12
			Audio.play_at("land", global_position, -4.0)
			_squash_amt = Settings.feel("squash") * clampf(impact / 600.0, 0.4, 1.0)
			_squash_t = Balance.SQUASH_TIME if _squash_amt > 0.0 else 0.0
			if mine:
				mine.fx.dust(global_position + Vector2(0, HALF.y), Color(0.8, 0.7, 0.55), 6)
				if impact > Balance.LAND_SHAKE_SPEED:
					mine.fx.dust(global_position + Vector2(facing * -6, HALF.y), Color(0.8, 0.7, 0.55), 6, Fx.DECOR)
					mine.impact_shake(global_position, Balance.LAND_SHAKE)
		fall_peak = 0.0
	if not now_floor:
		fall_peak = maxf(fall_peak, velocity.y)
	was_on_floor = now_floor
	_heat_and_audio(delta)
	_animate(delta, ax)


func _update_current(delta: float) -> void:
	var target := Vector2.ZERO
	if water:
		target = water.sample_contact(global_position, HALF) * Balance.WATER_PLAYER_DRIFT_GAIN
		if on_ladder or (drilling and _touching_solid()):
			target *= Balance.WATER_GRIP_RESISTANCE
		elif is_on_floor():
			target *= Balance.WATER_GROUND_RESISTANCE
		target = target.limit_length(Balance.WATER_PLAYER_DRIFT_MAX)
	water_drift = water_drift.lerp(target, 1.0 - exp(-delta * Balance.WATER_PLAYER_SMOOTH))


func submerged() -> bool:
	if grid == null:
		return false
	var c := grid.world_to_cell(global_position)
	return grid.get_water(c.x, c.y) >= Balance.WATER_MAX / 2 or grid.get_water(c.x, c.y - 1) >= Balance.WATER_MAX / 4


var in_water := false


func _move_normal(delta: float, ax: float, on_floor: bool) -> void:
	var wet := submerged()
	if wet != in_water:
		in_water = wet
		if mine:
			for k in 3:
				mine.fx.splash(global_position + Vector2(randf_range(-6, 6), -4))
			Audio.play_at("land", global_position, -6.0, 0.2)
	if wet:
		_swim(delta, ax)
		return
	var target := ax * Balance.RUN_SPEED
	if grid.get_lava(feet_cell().x, feet_cell().y) >= Balance.LAVA_BURN_MIN:
		target *= Balance.LAVA_SLOW     # wading through molten rock
	if drilling and on_floor and drill_dir.y != 0:
		target *= 0.15
	target += water_drift.x
	var accel := Balance.GROUND_ACCEL if on_floor else Balance.AIR_ACCEL
	if wall_lock > 0.0:
		accel *= 0.15
	if absf(ax) > 0.0:
		velocity.x = move_toward(velocity.x, target, accel * delta)
	else:
		velocity.x = move_toward(velocity.x, water_drift.x, (Balance.GROUND_FRICTION if on_floor else Balance.AIR_ACCEL * 0.7) * delta)
	# gravity
	var grav := Balance.GRAVITY
	if velocity.y > 0.0:
		grav *= 1.15
	velocity.y = minf(velocity.y + (grav + water_drift.y * Balance.WATER_PLAYER_SMOOTH) * delta, Balance.MAX_FALL + maxf(0.0, water_drift.y))
	# wall slide
	var wall_dir := _wall_dir()
	var sliding := not on_floor and wall_dir != 0 and signi(int(ax)) == wall_dir and velocity.y > 0.0
	if sliding:
		velocity.y = minf(velocity.y, Balance.WALL_SLIDE_SPEED)
		jet_ready = true
	# jumping
	if buffer > 0.0:
		if coyote > 0.0:
			velocity.y = -Balance.JUMP_VELOCITY
			buffer = 0.0
			coyote = 0.0
			jumping = true
			Audio.play("jump", -6.0)
		elif wall_dir != 0 and not on_floor:
			velocity = Vector2(-wall_dir * Balance.WALL_JUMP_PUSH, -Balance.WALL_JUMP_VELOCITY)
			facing = -wall_dir
			wall_lock = Balance.WALL_JUMP_LOCK
			buffer = 0.0
			jumping = true
			Audio.play("jump", -5.0, 0.1)
			if mine:
				mine.fx.dust(global_position + Vector2(wall_dir * HALF.x, 4), Color(0.8, 0.7, 0.55), 4)
		elif jet_ready:
			velocity.y = -Balance.JET_VELOCITY
			jet_ready = false
			buffer = 0.0
			jumping = true
			Audio.play("jet", -3.0)
			if mine:
				mine.fx.jet(global_position + Vector2(-facing * 6, 4))
	if jumping and velocity.y < 0.0 and _just_released("jump"):
		velocity.y *= Balance.JUMP_CUT
		jumping = false
	if velocity.y >= 0.0:
		jumping = false


func _swim(delta: float, ax: float) -> void:
	velocity.x = move_toward(velocity.x, ax * Balance.RUN_SPEED * Balance.WATER_SPEED + water_drift.x, Balance.AIR_ACCEL * delta)
	velocity.y = minf(velocity.y + (Balance.GRAVITY * Balance.WATER_GRAVITY + water_drift.y * Balance.WATER_PLAYER_SMOOTH) * delta, Balance.WATER_MAX_FALL + maxf(0.0, water_drift.y))
	velocity.y = move_toward(velocity.y, water_drift.y, 120.0 * delta)
	jet_ready = true
	if _platform_drop_time <= 0.0 and (buffer > 0.0 or (_pressed("jump") and velocity.y > -40.0)):
		buffer = 0.0
		velocity.y = -Balance.WATER_SWIM
		if mine and randf() < 0.5:
			mine.fx.splash(global_position + Vector2(0, 8))


func _wall_dir() -> int:
	if not grid:
		return 0
	for d in [1, -1]:
		var px: float = global_position.x + d * (HALF.x + 2.0)
		if grid.solid_at(Vector2(px, global_position.y - 6)) and grid.solid_at(Vector2(px, global_position.y + 6)):
			return d
	return 0


## Enough scaffold energy to raise at least one ladder cell?
func can_build_ladder() -> bool:
	return int(Game.run.get("scaffold", 0)) >= Balance.SCAFFOLD_ACTIVATE_COST + Balance.SCAFFOLD_CELL_COST


func feet_cell() -> Vector2i:
	return grid.world_to_cell(global_position + Vector2(0, HALF.y - 1.0))


func _ladder_overlap(margin: float = 0.0) -> bool:
	if not grid:
		return false
	for ox in [-margin, 0.0, margin]:
		for oy in [-8.0, 6.0]:
			var c := grid.world_to_cell(global_position + Vector2(ox, oy))
			if grid.get_mat(c.x, c.y) == Cell.LADDER:
				return true
	return false


func _ladder_below() -> bool:
	var c := grid.world_to_cell(global_position + Vector2(0, HALF.y + 4))
	return grid.get_mat(c.x, c.y) == Cell.LADDER


func _start_platform_drop() -> void:
	if not mine:
		return
	var platforms: Array[RID] = []
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var body := hit.get_collider_rid()
		if hit.get_normal().dot(up_direction) > 0.0:
			for platform: RID in mine.view.platform_row_bodies(body):
				if not platforms.has(platform):
					platforms.append(platform)
	if platforms.is_empty():
		return
	for body in _drop_bodies:
		PhysicsServer2D.body_remove_collision_exception(get_rid(), body)
	for body in platforms:
		PhysicsServer2D.body_add_collision_exception(get_rid(), body)
	_drop_bodies = platforms
	_platform_drop_time = Balance.PLATFORM_DROP_TIME
	_platform_drop_surface = global_position.y + HALF.y
	buffer = 0.0
	coyote = 0.0
	on_ladder = false
	ladder_regrab_blocked = true
	jumping = false
	velocity.y = maxf(velocity.y, Balance.PLATFORM_DROP_SPEED)


## Cancel motion from the old location, including any one-way collision
## exceptions. Hull, heat, drill cooldown and equipment belong to the run.
func relocate(feet: Vector2i) -> void:
	_update_platform_drop(_platform_drop_time)
	global_position = Vector2(feet.x * C + C * 0.5, (feet.y + 1) * C - HALF.y - safe_margin)
	reset_physics_interpolation()
	velocity = Vector2.ZERO
	water_drift = Vector2.ZERO
	fall_peak = 0.0
	coyote = 0.0
	buffer = 0.0
	wall_lock = 0.0
	_diag_push = 0.0
	on_ladder = false
	ladder_regrab_blocked = false
	jumping = false
	was_on_floor = true
	drilling = false
	drill_blocked = false
	targets.clear()


func _update_platform_drop(delta: float) -> void:
	if _platform_drop_time <= 0.0:
		return
	_platform_drop_time -= delta
	if _platform_drop_time <= 0.0 or global_position.y - HALF.y >= _platform_drop_surface + Balance.PLATFORM_DEPTH:
		for body in _drop_bodies:
			PhysicsServer2D.body_remove_collision_exception(get_rid(), body)
		_drop_bodies.clear()
		_platform_drop_time = 0.0


# ---------------------------------------------------------------------------
# Drill
func _update_drill(delta: float, ax: float, ay: float) -> void:
	var overdrive := overheated and Game.has_relic("overdrive")
	drill_regrow = minf(1.0, drill_regrow + delta / Balance.ROCKET_REGROW)
	# no drilling while the arm is growing a new drill
	var diag_btn := _pressed("drill_diag")
	var want := (_pressed("drill") or diag_btn) and (not overheated or overdrive) and drill_regrow >= 1.0
	if diag_btn or (ay < -0.5 and absf(ax) > 0.5):
		drill_dir = Vector2i(facing, -1)   # diagonal: up and forward
	elif ay < -0.5:
		drill_dir = Vector2i(0, -1)
	elif ay > 0.5:
		drill_dir = Vector2i(0, 1)
	else:
		drill_dir = Vector2i(facing, 0)
	targets = compute_targets(drill_dir)
	drilling = want
	drill_blocked = false
	if not drilling:
		drill_tick = 0.0
		return
	cool_delay = Balance.HEAT_COOL_DELAY
	# aim assist: when drilling vertically, slide onto the target column
	if drill_dir.x == 0 and drill_dir.y != 0 and targets.size() > 0 and absf(ax) < 0.2:
		var cx := (targets[0].x + 0.5) * C
		global_position.x = move_toward(global_position.x, cx, 70.0 * delta)
	elif drill_dir.x != 0 and drill_dir.y < 0:
		_diag_climb(delta)
	elif drill_dir.y == 0 and is_on_floor() and mine and _facing_step():
		mine.hint("diag")
	drill_tick -= delta
	var heat_mult := 0.25
	for t0 in targets:
		var m0 := grid.get_mat(t0.x, t0.y)
		if Cell.is_solid(m0):
			heat_mult = maxf(heat_mult, float(Balance.MATERIAL.get(m0, {"heat": 1.0})["heat"]))
	if drill_tick <= 0.0:
		drill_tick = Balance.DRILL_TICK
		var power := Balance.OVERDRIVE_MULT if overdrive else 1.0
		var dmg := Balance.drill_power(drill_level) * Balance.DRILL_TICK * power
		var hit_any := false
		for t in targets:
			var m := grid.get_mat(t.x, t.y)
			if not Cell.is_solid(m):
				if mine and grid.get_sand(t.x, t.y) > 0 and mine.has_method("dig_sand"):
					mine.dig_sand(t)      # loose sand comes away in one bite
					hit_any = true
				continue
			hit_any = true
			if mine:
				mine.drill_cell(t, dmg, drill_level, self)
			if Cell.tier(m) > drill_level or grid.has_flag(t.x, t.y, Cell.F_PROTECTED) or m == Cell.BEDROCK:
				drill_blocked = true
		if mine:
			mine.drill_enemies(drill_hit_rect(), Balance.DRILL_ENEMY_DPS * Balance.DRILL_TICK * power, self)
			if hit_any:
				mine.noise(global_position, Balance.CRAWLER_HEARING * (0.5 if Game.has_relic("muffled") else 1.0))
		if drill_blocked and _blocked_msg_t <= 0.0 and mine:
			_blocked_msg_t = 2.0
			mine.toast("Too tough - needs DRILL Mk.IV" if grid.get_mat(targets[0].x, targets[0].y) == Cell.ALLOY else "Indestructible")
			var bm := grid.get_mat(targets[0].x, targets[0].y)
			mine.hint("bedrock" if bm == Cell.BEDROCK or grid.has_flag(targets[0].x, targets[0].y, Cell.F_PROTECTED) else "tier")
		if drill_dir.y > 0 and hit_any:
			velocity.y = minf(velocity.y, 30.0)
	# drill bite: while the bit is in rock above or beside you, it holds your
	# weight, so you can tunnel upward and cling to walls
	if _touching_solid() and not is_on_floor() and drill_dir.y <= 0:
		velocity.y = minf(velocity.y, 0.0 if drill_dir.y < 0 else 25.0)
		jet_ready = true
	if mine and mine.has_passive("coolant"):
		heat_mult *= Balance.COOLANT_MULT
	heat = minf(heat_cap, heat + Balance.HEAT_PER_SEC * heat_mult * delta)
	if heat >= heat_cap and not overheated:
		overheated = true
		Audio.play("overheat")
		var keeps := Game.has_relic("overdrive")
		if not keeps:
			drilling = false
		if mine:
			mine.toast("DRILL OVERHEAT - Overdrive keeps it cutting at half power" if keeps else "DRILL OVERHEAT - venting")
			mine.fx.steam(global_position + Vector2(facing * 10, -6))
	elif overdrive and mine and randf() < 0.05:
		mine.fx.steam(global_position + Vector2(facing * 10, -6))   # still venting while it works


## Diagonal drilling: stay centred in your column, and once the step ahead
## is cut (the cell in front is solid with two open cells above it, and you
## have headroom), hop up onto it.
## The drill met rock: knock the arm back a little (visual only; the
## Game Feel setting sets how much, Off is none). kind: "soft", "hard",
## "blocked" or "break". The biggest knock wins, so three targets per tick
## never add up past RECOIL_MAX.
func drill_kick(kind: String) -> void:
	var k := Settings.feel("recoil")
	if k <= 0.0:
		return
	match kind:
		"soft": k *= Balance.RECOIL_SOFT
		"blocked": k *= Balance.RECOIL_BLOCKED
		"break": k *= Balance.RECOIL_BREAK
	recoil = clampf(maxf(recoil, k), 0.0, Balance.RECOIL_MAX)


## Spring the arm back to rest: critically damped (no overshoot), stepped in
## small slices so 30 and 60 FPS look the same, and never past rest, so the
## drill tip never pokes beyond where it really cuts.
func _step_recoil(delta: float) -> void:
	if recoil <= 0.0 and _recoil_v == 0.0:
		return
	var kspr := Balance.RECOIL_SPRING
	var damp := 2.0 * sqrt(kspr)
	var left := minf(delta, 0.1)
	while left > 0.0:
		var dt := minf(left, 1.0 / 120.0)
		left -= dt
		_recoil_v += (-kspr * recoil - damp * _recoil_v) * dt
		recoil += _recoil_v * dt
		if recoil <= 0.01:
			recoil = 0.0
			_recoil_v = 0.0
			break


## A one-cell step in front of the feet, with room to stand on it.
func _facing_step() -> bool:
	var f := feet_cell()
	var fx := f.x + facing
	return grid.is_solid(fx, f.y) and not grid.is_solid(fx, f.y - 1) and not grid.is_solid(fx, f.y - 2) and not grid.is_solid(f.x, f.y - 2)


func _diag_climb(delta: float) -> void:
	var f := feet_cell()
	var cxp := (f.x + 0.5) * C
	if _diag_push <= 0.0:
		global_position.x = move_toward(global_position.x, cxp, 60.0 * delta)
	if not is_on_floor() or _diag_push > 0.0:
		return
	var fx := f.x + facing
	var step := grid.is_solid(fx, f.y) or grid.get_mat(fx, f.y) == Cell.PLATFORM
	var room := not grid.is_solid(fx, f.y - 1) and not grid.is_solid(fx, f.y - 2)
	var head := not grid.is_solid(f.x, f.y - 2)
	if step and room and head:
		velocity.y = -Balance.DIAG_HOP
		_diag_push = Balance.DIAG_HOP_PUSH
		diag_hops += 1


func _touching_solid() -> bool:
	for t in targets:
		if grid.is_solid(t.x, t.y):
			return true
	return false


func compute_targets(dir: Vector2i) -> Array[Vector2i]:
	## Cells the drill bit touches: the body-adjacent column/row only, so the
	## drill can never reach through a wall.
	var out: Array[Vector2i] = []
	if not grid:
		return out
	var p := global_position
	if dir.x != 0 and dir.y < 0:
		# diagonal: the cell ahead at chest height, the one above it (the
		# room over the step), and the headroom over you (for the hop)
		var f := feet_cell()
		var fx := f.x + dir.x
		for c in [Vector2i(fx, f.y - 1), Vector2i(fx, f.y - 2), Vector2i(f.x, f.y - 2)]:
			out.append(c)
		return out
	if dir.x != 0:
		var x := p.x + dir.x * (HALF.x + 5.0)
		for oy in [-HALF.y + 5.0, HALF.y - 5.0]:
			var c := grid.world_to_cell(Vector2(x, p.y + oy))
			if not out.has(c):
				out.append(c)
		# feet cell first so tunnels are dug at walking height
		out.reverse()
	elif dir.y > 0:
		out.append(grid.world_to_cell(Vector2(p.x, p.y + HALF.y + 5.0)))
	else:
		# the head sits ~6 px below the top of a 2-cell tunnel, so probe a cell
		# above the head (still only the first solid cell, never through rock)
		var head := grid.world_to_cell(Vector2(p.x, p.y - HALF.y - 2.0))
		if grid.is_solid(head.x, head.y):
			out.append(head)
		else:
			out.append(Vector2i(head.x, head.y - 1) if p.y - HALF.y - (head.y * C) < 9.0 else head)
	return out


func drill_hit_rect() -> Rect2:
	var p := global_position
	if drill_dir.x != 0 and drill_dir.y < 0:
		return Rect2(p.x + (HALF.x - 4.0 if drill_dir.x > 0 else -HALF.x - 14.0), p.y - HALF.y - 12.0, 18, 22)
	if drill_dir.x != 0:
		return Rect2(p.x + (HALF.x if drill_dir.x > 0 else -HALF.x - 18), p.y - 10, 18, 20)
	if drill_dir.y > 0:
		return Rect2(p.x - 8, p.y + HALF.y - 2, 16, 16)
	return Rect2(p.x - 8, p.y - HALF.y - 14, 16, 16)


func _heat_and_audio(delta: float) -> void:
	if not drilling:
		cool_delay -= delta
		if cool_delay <= 0.0:
			heat = maxf(0.0, heat - Balance.heat_cooling(Progress.level("heat")) * delta * (1.4 if overheated else 1.0) * (Balance.WATER_COOLING if in_water else 1.0))
	if overheated and heat <= heat_cap * Balance.HEAT_RECOVER_FRACTION:
		overheated = false
		Audio.play("ui_confirm", -6.0)
	var loop := ""
	if drilling:
		loop = "drill_idle"
		for t in targets:
			var m := grid.get_mat(t.x, t.y)
			if Cell.is_solid(m):
				loop = "drill_" + Cell.sound_class(m)
				break
	if loop != _loop_name:
		if _loop_name != "":
			Audio.loop(_loop_name, false)
		_loop_name = loop
	if loop != "":
		Audio.loop(loop, true, -7.0 if loop == "drill_idle" else -3.0, 1.0 + heat / heat_cap * 0.25)


func stop_sounds() -> void:
	if _loop_name != "":
		Audio.loop(_loop_name, false)
		_loop_name = ""


# ---------------------------------------------------------------------------
func throw_shear(ay: float) -> void:
	if not mine or dead or not mine.has_method("spawn_shear"):
		return
	if int(Game.run.get("shears", 0)) <= 0:
		mine.toast("No shear charges left")
		Audio.play("ui_deny")
		return
	Game.run["shears"] = int(Game.run["shears"]) - 1
	var v := Vector2(Balance.CHARGE_THROW.x * facing, Balance.CHARGE_THROW.y)
	if ay > 0.5:
		v = Vector2(0, 40)          # drop at feet
	elif ay < -0.5:
		v = Vector2(40 * facing, -260)   # up at the ceiling
	v += velocity * 0.4
	mine.spawn_shear(global_position + Vector2(facing * 6, -6), v)
	Audio.play("throw")


## Aim up (or with no aim) bolts the ceiling; aim sideways bolts the wall.
func fire_bolt(ay: float) -> void:
	if not mine or dead or not mine.has_method("fire_bolt"):
		return
	if int(Game.run.get("bolts", 0)) <= 0:
		mine.toast("No anchor bolts left")
		Audio.play("ui_deny")
		return
	var ax := _axis()
	var aim := Vector2i.UP
	if ay > 0.5:
		aim = Vector2i.DOWN
	elif absf(ax) > 0.5 and ay > -0.5:
		aim = Vector2i(signi(int(signf(ax))), 0)
	if mine.fire_bolt(self, aim):
		Game.run["bolts"] = int(Game.run["bolts"]) - 1


func throw_lure() -> void:
	if not mine or dead or not mine.has_method("spawn_lure"):
		return
	if int(Game.run.get("lures", 0)) <= 0:
		mine.toast("No lures left")
		Audio.play("ui_deny")
		return
	Game.run["lures"] = int(Game.run["lures"]) - 1
	var v := Vector2(Balance.LURE_THROW.x * facing, Balance.LURE_THROW.y) + velocity * 0.4
	mine.spawn_lure(global_position + Vector2(facing * 6, -6), v)
	Audio.play("throw")


## Use the explosive in a slot (0 main, 1 backup). What happens depends on
## its type: thrown charges, a drill rocket fired the way you aim, a remote
## charge (press again to set it off), or a mine laid at your feet.
func use_explosive(slot: int, ay: float) -> void:
	if not mine or dead:
		return
	var kind := Game.slot_kind(slot)
	if kind == "":
		return
	if kind == "remote" and mine.has_method("remotes_out") and mine.remotes_out() >= Balance.REMOTE_MAX_OUT:
		mine.detonate_remotes()
		return
	var key := Game.slot_key(slot)
	if int(Game.run.get(key, 0)) <= 0:
		mine.toast("No %s left" % String(Balance.EXPLOSIVES[kind]["name"]).to_lower())
		Audio.play("ui_deny")
		return
	Game.run[key] = int(Game.run[key]) - 1
	Progress.add_stat("explosives_used")
	mine.hint("x_" + kind)
	mine.codex_unlock("explosive:" + kind)
	match kind:
		"rocket":
			var dir := Vector2i(facing, 0)
			if ay < -0.5:
				dir = Vector2i(0, -1)
			elif ay > 0.5:
				dir = Vector2i(0, 1)
			# the drill itself flies off the arm; a new one grows back
			mine.spawn_rocket(global_position + Vector2(dir.x * 8, -6 + dir.y * 10), dir)
			drill_regrow = 0.0
			drill_dir = dir
		"mine":
			mine.spawn_mine(global_position + Vector2(0, HALF.y - 5.0))
		_:
			var v := Vector2(Balance.CHARGE_THROW.x * facing, Balance.CHARGE_THROW.y)
			if ay > 0.5:
				v = Vector2(0, 40)          # drop at feet
			elif ay < -0.5:
				v = Vector2(40 * facing, -260)
			v += velocity * 0.4
			mine.spawn_charge(global_position + Vector2(facing * 6, -6), v, kind)
	Audio.play("throw")


func take_damage(amount: float, from: Vector2 = Vector2.INF, cause: String = "hazard") -> void:
	if dead or invuln > 0.0 or amount <= 0.0:
		return
	if Game.run.get("contract", {}).get("one_hit", false):
		amount = maxf(amount, hp)        # GLASS HULL
	Game.note_damage(minf(amount, hp), cause)
	hp -= amount
	invuln = Balance.INVULN_TIME
	_hurt_t = 0.3
	hurt.emit(amount)
	Audio.play("hurt")
	if from != Vector2.INF:
		var d := signf(global_position.x - from.x)
		if d == 0.0:
			d = -facing
		velocity = Vector2(d * 140.0, -150.0)
	if mine:
		mine.shake(0.35)
		mine.fx.burst(global_position, Color(1.0, 0.5, 0.2), 8)
	if hp <= 0.0:
		hp = 0.0
		die(cause)


func heal(amount: float) -> void:
	hp = minf(max_hp, hp + amount)


func die(cause: String) -> void:
	if dead:
		return
	dead = true
	stop_sounds()
	Audio.play("death")
	velocity = Vector2.ZERO
	died.emit(cause)


# ---------------------------------------------------------------------------
## The visible ground is rough: lower the sprites onto the rock under the
## feet (the collider still stands on the cell top). Uses the higher foot.
var _sink := 0.0


func _foot_sink() -> float:
	if not is_on_floor() or on_ladder or mine == null:
		return 0.0
	var view = mine.get("view")
	if not (view is TerrainView):
		return 0.0
	var feet_y := global_position.y + HALF.y + 1.0
	var cy := int(floor(feet_y / Balance.CELL))
	# only when the collider really stands on that cell's top
	if absf(cy * Balance.CELL - (global_position.y + HALF.y)) > 1.5:
		return 0.0
	var best := 99
	for fx in [-3.0, 0.0, 3.0]:
		var wx: float = global_position.x + fx
		var c: Vector2i = grid.world_to_cell(Vector2(wx, feet_y))
		if not grid.is_solid(c.x, c.y):
			continue
		best = mini(best, (view as TerrainView).surface_depth(wx, cy))
	return 0.0 if best == 99 else float(clampi(best, Balance.GROUND_SINK, Balance.GROUND_LIP))


func _animate(delta: float, ax: float) -> void:
	_anim_t += delta
	var anims: Dictionary = meta.get("anims", {})
	var anim := "idle"
	var speed := 6.0
	var on_floor := is_on_floor()
	if _hurt_t > 0.0:
		anim = "hurt"
	elif on_ladder:
		anim = "climb"
		speed = 8.0 if absf(velocity.y) > 1.0 else 0.0
	elif not on_floor:
		if _wall_dir() != 0 and velocity.y > 0.0 and signi(int(ax)) == _wall_dir():
			anim = "wall"
		else:
			anim = "jump" if velocity.y < -40.0 else "fall"
	elif _land_t > 0.0:
		anim = "land"
		_land_t -= delta
	elif absf(velocity.x) > 12.0:
		anim = "run"
		speed = 13.0 * absf(velocity.x) / Balance.RUN_SPEED
		_step_t -= delta
		if _step_t <= 0.0:
			_step_t = 0.28
			Audio.play_at("step", global_position + Vector2(0, 12), -10.0, 0.15, 0.1)
			# wading: every step through shallow water splashes
			var fc := feet_cell()
			if mine and not in_water and grid.get_water(fc.x, fc.y) > 0:
				mine.fx.splash(global_position + Vector2(facing * 3, HALF.y - 2.0))
				Audio.play_at("step", global_position + Vector2(0, 12), -6.0, 0.5, 0.05)
				wade_steps += 1
	var a: Array = anims.get(anim, [0, 1])
	var frame_i: int = int(a[0]) + (int(_anim_t * speed) % int(a[1]) if speed > 0.0 else 0)
	body_sprite.frame = frame_i
	body_sprite.flip_h = facing < 0
	var vib := Vector2.ZERO
	if drilling:
		vib = Vector2(randf_range(-0.6, 0.6), randf_range(-0.5, 0.5)).round()
	_sink = move_toward(_sink, _foot_sink(), delta * 60.0)
	vib.y += round(_sink)
	body_sprite.position = vib
	# drill arm at the shoulder point of this frame
	var shoulders: Array = meta.get("shoulders", [])
	var sh := Vector2(19, 13 + _frame_h() - 32.0)
	if frame_i < shoulders.size():
		sh = Vector2(shoulders[frame_i][0], shoulders[frame_i][1])
	var local := Vector2(sh.x - 16, sh.y - _frame_h() / 2.0 + body_sprite.offset.y)
	if facing < 0:
		local.x = -local.x
	_step_recoil(delta)
	var axis := Vector2(drill_dir).normalized() if drill_dir != Vector2i.ZERO else Vector2(facing, 0)
	drill_sprite.position = local + vib - (axis * recoil).round()
	var spin := int(_anim_t * 30.0) % 4 if drilling else 0
	drill_sprite.frame = spin + (4 if drilling else 0)
	if drill_dir.y < 0 and drill_dir.x != 0:
		# diagonal: the arm points up and forward
		drill_sprite.rotation = -PI / 4 * float(facing)
		drill_sprite.flip_h = false
		drill_sprite.flip_v = false
		drill_sprite.scale.x = float(facing)
	elif drill_dir.y < 0:
		drill_sprite.rotation = -PI / 2
		drill_sprite.flip_v = facing < 0
		drill_sprite.flip_h = false
	elif drill_dir.y > 0:
		drill_sprite.rotation = PI / 2
		drill_sprite.flip_v = facing > 0
		drill_sprite.flip_h = false
	else:
		drill_sprite.rotation = 0.0
		drill_sprite.flip_h = false
		drill_sprite.flip_v = false
		drill_sprite.scale.x = float(facing)
	if drill_dir.y != 0 and drill_dir.x == 0:
		drill_sprite.scale.x = 1.0
	# a fired drill grows back out of the arm: nothing for a moment, then it
	# pushes out from the shoulder with a little overshoot
	var grow := clampf((drill_regrow - 0.2) / 0.8, 0.0, 1.0)
	grow = grow * (1.0 + 0.25 * sin(grow * PI))
	drill_sprite.visible = drill_regrow > 0.2
	drill_sprite.scale = Vector2(drill_sprite.scale.x * grow, grow)
	# landing squash: wider and shorter for a moment, feet kept on the ground
	if _squash_t > 0.0:
		_squash_t = maxf(0.0, _squash_t - delta)
		var sq := _squash_amt * smoothstep(0.0, 1.0, _squash_t / Balance.SQUASH_TIME)
		body_sprite.scale = Vector2(1.0 + sq, 1.0 - sq)
		body_sprite.position.y += 16.0 * sq
	else:
		body_sprite.scale = Vector2.ONE
	lamp.position = Vector2(6 * facing, -10)
	# hurt / invulnerability flicker
	var fl := 0.0
	if _hurt_t > 0.0:
		fl = 0.45 if Settings.reduced_flashing() else 0.9
	flash_mat.set_shader_parameter("flash", fl)
	flash_mat.set_shader_parameter("flash_color", Color(1, 0.35, 0.3) if Settings.reduced_flashing() else Color(1, 1, 1))
	var blink := invuln > 0.0 and int(invuln * 14.0) % 2 == 0 and not Settings.reduced_flashing()
	var tint := Color(0.62, 0.82, 1.0) if in_water else Color.WHITE   # submerged look
	body_sprite.modulate = Color(tint.r, tint.g, tint.b, 0.55 if blink else 1.0)
	drill_sprite.modulate = body_sprite.modulate
	preview.queue_redraw()


class TargetPreview extends Node2D:
	var player: Player

	func _draw() -> void:
		if player.grid == null or player.dead:
			return
		var t := Time.get_ticks_msec() / 1000.0
		for c in player.targets:
			if not player.grid.is_solid(c.x, c.y):
				continue
			var r := Rect2(c.x * 16, c.y * 16, 16, 16)
			var blocked := player.grid.has_flag(c.x, c.y, Cell.F_PROTECTED) or Cell.tier(player.grid.get_mat(c.x, c.y)) > player.drill_level
			var col := Color(1.0, 0.3, 0.25, 0.8) if blocked else Color(1.0, 0.85, 0.35, 0.85 if player.drilling else 0.35)
			var k := 3.0 + (sin(t * 10.0) * 0.8 if player.drilling else 0.0)
			# corner brackets
			for corner in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
				var sx := 1.0 if corner.x == r.position.x else -1.0
				var sy := 1.0 if corner.y == r.position.y else -1.0
				draw_line(corner, corner + Vector2(sx * k, 0), col, 1.0)
				draw_line(corner, corner + Vector2(0, sy * k), col, 1.0)


## Height of one body frame in the player sheet (32, or 34 with headroom).
func _frame_h() -> float:
	return float(meta.get("fh", 32))
