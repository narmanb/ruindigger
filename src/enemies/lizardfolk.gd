class_name Lizardfolk
extends Node2D
## Lizardfolk guard (chunk F1). A territorial spear-carrier that keeps a post
## in its terrace village. It is an enemy (in `mine.enemies`), so drills,
## blasts, falling rock, gas, lava and steam all work on it as on wildlife.
##
## Rules (the village-wide part lives in Garrisons):
##  POST / PACE  stands at its post, now and then pacing a step or two.
##  WARN         you are near the village: it faces you and hisses.
##  CHASE        the village is provoked: it comes for you, but only within
##               the leash band around the village, and never near the
##               arrival deck, a lift or the relay. It cannot climb or dig.
##  WINDUP / JAB a visible spear draw-back, then one jab.
##  RETURN       the village calmed down: it walks back to its post.
##  STUNNED      falling rock, blasts, cryo and the like.
## Far from the player it keeps still; a calm guard that strayed is put back
## at its post while nobody is watching.

enum S { POST, PACE, CHASE, WARN, WINDUP, JAB, RETURN, STUNNED, DEAD }

const HALF := Vector2(6, 13)
const FRAMES := 24
## Sprite sheet layout (tools/assetgen/gen_lizardfolk.py): 64x48 frames, feet on
## row 47, torso centre on column 28 when facing right.
const SPR_W := 64
const SPR_FOOT := 47
const SPR_CX := 28
const F_IDLE := 0      # 8 frames
const F_WALK := 8      # 8 frames
const F_HISS := 16
const F_WINDUP := 17   # 2 frames
const F_JAB := 19      # 2 frames, then recover
const F_RECOVER := 21
const F_HURT := 22
const F_STUN := 23
const HISS := ["Hssss!", "Keep out!", "Hsss... turn back!"]
const SHOUT := ["Intruder!", "Hssss! Get it!", "Spears up!"]

var mine: Node
var grid: TerrainGrid
var garrison: Node
var faction := "lizardfolk"
var T: Dictionary = Balance.GUARD_TUNING["lizardfolk"]   # tuning for this faction
var village := -1
var post_x := 0.0
var gate_dir := 1          # which way the entrance is, seen from the post
var look := 0
var state := S.POST
var hp := 0.0
var facing := 1
var vel := Vector2.ZERO
var on_floor := false
var state_t := 0.0
var cd := 0.0
var stun_t := 0.0
var flash := 0.0
var anim_t := 0.0
var last_hit := ""
var asleep := false
var moving := false
var jabs := 0              # jabs that landed (tests)
var rng := RandomNumberGenerator.new()
var spr: Sprite2D
var mat: ShaderMaterial
var bubble: Label
var bubble_t := 0.0
var _pace_t := 0.0
var _pace_to := 0.0
var _stuck_t := 0.0
var seen_x := 0.0          # where it last saw you
var unseen_t := 99.0       # s since it last saw you


func setup(m: Node, g: Node, v: int, post: Vector2i, gate_x: int, seed_value: int) -> void:
	mine = m
	grid = m.grid
	garrison = g
	village = v
	rng.seed = seed_value
	T = Balance.GUARD_TUNING[faction]
	hp = float(T.hp)
	look = rng.randi_range(0, 1)
	position = post_pos(post)
	post_x = position.x
	gate_dir = 1 if gate_x > post.x else -1
	facing = gate_dir
	_pace_t = rng.randf_range(2.0, 6.0)


## Body centre for a guard standing in floor cell `c`.
static func post_pos(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * Balance.CELL, (c.y + 1) * Balance.CELL - HALF.y)


func _ready() -> void:
	z_index = -1
	spr = Sprite2D.new()
	var sheet := _sheet()
	spr.texture = load(String(sheet[0]))
	spr.hframes = int(sheet[1])
	spr.vframes = int(sheet[2])
	spr.centered = false
	mat = ShaderMaterial.new()
	mat.shader = load("res://src/fx/flash_unlit.gdshader")
	spr.material = mat
	add_child(spr)
	bubble = Label.new()
	bubble.add_theme_font_size_override("font_size", 8)
	bubble.add_theme_color_override("font_color", Color("ffb08a"))
	bubble.add_theme_color_override("font_outline_color", Color("161624"))
	bubble.add_theme_constant_override("outline_size", 3)
	bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bubble.size = Vector2(96, 12)
	bubble.position = Vector2(-48, -34)
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	bubble.material = unlit
	bubble.hide()
	add_child(bubble)
	_visual()


## Sprite sheet: [path, hframes, vframes]. Raiders use their own.
func _sheet() -> Array:
	return ["res://assets/gen/lizardfolk.png", FRAMES, 2]


## What hurt you, for the damage log.
func _weapon() -> String:
	return "lizardfolk spear"


func _burst_color() -> Color:
	return Color(0.45, 0.75, 0.4)


## Called when the way ahead is rock it cannot step onto. Lizardfolk just stop;
## raiders dig. Returns true while it is working on the rock.
func _blocked(_ahead: Vector2, _delta: float) -> bool:
	return false


func hit_rect() -> Rect2:
	return Rect2(global_position - HALF, HALF * 2.0)


func cell() -> Vector2i:
	return grid.world_to_cell(global_position + Vector2(0, HALF.y - 1.0))


func say(text: String, seconds: float = 1.6) -> void:
	if bubble == null:
		return
	bubble.text = text
	bubble.show()
	bubble_t = seconds


func hiss() -> void:
	say(HISS[rng.randi_range(0, HISS.size() - 1)], 2.5)


func shout() -> void:
	say(SHOUT[rng.randi_range(0, SHOUT.size() - 1)])


func _go(s: S) -> void:
	state = s
	state_t = 0.0


func _physics_process(delta: float) -> void:
	if state == S.DEAD:
		return
	var pl: Player = mine.player
	var dist := pl.global_position.distance_to(global_position) if pl else 9999.0
	asleep = dist > int(T.awake) * Balance.CELL
	if asleep:
		if not garrison.aggro(village) and state != S.STUNNED:
			_reset_home()
		return
	flash = maxf(0.0, flash - delta * 5.0)
	cd = maxf(0.0, cd - delta)
	state_t += delta
	anim_t += delta
	if bubble_t > 0.0:
		bubble_t -= delta
		if bubble_t <= 0.0:
			bubble.hide()
	var aggro: bool = garrison.aggro(village)
	var want := 0.0
	match state:
		S.POST, S.PACE, S.WARN:
			if aggro:
				_go(S.CHASE)
			elif garrison.warned(village):
				if state != S.WARN:
					_go(S.WARN)
				facing = 1 if pl.global_position.x > global_position.x else -1
			elif state == S.WARN:
				_go(S.RETURN)
			else:
				want = _idle(delta)
		S.CHASE:
			if not aggro:
				_go(S.RETURN)
			else:
				want = _chase(pl, delta)
		S.WINDUP:
			if state_t >= float(T.windup):
				cd = float(T.cooldown)
				if pl and not pl.dead and _reach_rect().intersects(_player_rect(pl)):
					pl.take_damage(float(T.damage), global_position, _weapon())
					jabs += 1
					Audio.play_at("hit_soft", global_position, 0.0, 0.1, 0.0)
				else:
					Audio.play_at("jump", global_position, -10.0, 0.2, 0.0)
				_go(S.JAB)
		S.JAB:
			if state_t >= float(T.recover):
				_go(S.CHASE if aggro else S.RETURN)
		S.RETURN:
			if aggro:
				_go(S.CHASE)
			else:
				want = _walk_to(post_x, float(T.ret), delta)
				if want == 0.0:
					facing = gate_dir
					_go(S.POST)
		S.STUNNED:
			stun_t -= delta
			if stun_t <= 0.0:
				_go(S.CHASE if aggro else S.RETURN)
	_move(want, delta)
	_visual()


## Stand guard; pace a step or two now and then.
func _idle(delta: float) -> float:
	if state == S.PACE:
		var w := _walk_to(_pace_to, float(T.speed), delta)
		if w == 0.0:
			_go(S.POST)
			facing = gate_dir
			_pace_t = rng.randf_range(3.0, 7.0)
		return w
	_pace_t -= delta
	if _pace_t <= 0.0:
		_pace_to = post_x + rng.randf_range(-2.0, 2.0) * Balance.CELL
		_go(S.PACE)
	return 0.0


## Wanted x speed toward `x`, or 0 on arrival (or when it cannot get there).
func _walk_to(x: float, speed: float, delta: float) -> float:
	var dx := x - global_position.x
	if absf(dx) < 2.0:
		_stuck_t = 0.0
		return 0.0
	facing = 1 if dx > 0.0 else -1
	if not moving and state_t > 0.3:
		_stuck_t += delta
		if _stuck_t > 3.0:
			_stuck_t = 0.0
			return 0.0      # blocked: give up here; it is reset home off-screen
	else:
		_stuck_t = 0.0
	return facing * speed


## Go for where it last saw you. Out of sight for T.forget seconds, it
## holds its ground and hisses until the village calms down or it sees you.
func _chase(pl: Player, delta: float) -> float:
	if pl == null or pl.dead:
		return 0.0
	if _sees(pl):
		seen_x = pl.global_position.x
		unseen_t = 0.0
	else:
		unseen_t += delta
	if state_t < delta * 1.5 and unseen_t > float(T.forget):
		seen_x = pl.global_position.x     # just provoked: it knows where you went in
		unseen_t = float(T.forget) * 0.5
	if cd <= 0.0 and unseen_t == 0.0 and _reach_rect().intersects(_player_rect(pl)):
		_go(S.WINDUP)
		Audio.play_at("crawler_alert", global_position, -6.0, 0.15, 0.0)
		return 0.0
	var dx := seen_x - global_position.x
	if unseen_t == 0.0 and absf(dx) > 3.0:
		facing = 1 if dx > 0.0 else -1
	if unseen_t > float(T.forget):
		return 0.0
	if absf(dx) < HALF.x + Player.HALF.x + 2.0:
		return 0.0    # right under or over you: wait for an opening
	facing = 1 if dx > 0.0 else -1
	if garrison.friend_ahead(self, facing):
		return 0.0    # queue behind another guard rather than stand inside it
	return facing * float(T.chase)


func _sees(pl: Player) -> bool:
	var d := pl.global_position.distance_to(global_position)
	if d > int(T.sight) * Balance.CELL:
		return false
	return mine.ecosystem.visible(global_position + Vector2(0, -HALF.y + 3.0), pl.global_position + Vector2(0, -4))


func _player_rect(pl: Player) -> Rect2:
	return Rect2(pl.global_position - Player.HALF, Player.HALF * 2.0)


func _reach_rect() -> Rect2:
	var r := hit_rect()
	if facing > 0:
		return Rect2(r.end.x - 2.0, r.position.y + 4.0, float(T.reach) + 2.0, r.size.y - 4.0)
	return Rect2(r.position.x - float(T.reach), r.position.y + 4.0, float(T.reach) + 2.0, r.size.y - 4.0)


## Is the body rect at `p` clear of solid cells?
func _free(p: Vector2) -> bool:
	var r := Rect2(p - HALF + Vector2(0.5, 0.5), HALF * 2.0 - Vector2(1, 1))
	var c0 := grid.world_to_cell(r.position)
	var c1 := grid.world_to_cell(r.end)
	for y in range(c0.y, c1.y + 1):
		for x in range(c0.x, c1.x + 1):
			if not grid.in_bounds(x, y) or grid.is_solid(x, y):
				return false
	return true


func _move(want: float, delta: float) -> void:
	moving = false
	if vel.y >= 0.0 and not _free(global_position + Vector2(0, 1.0)):
		vel.y = 0.0
		on_floor = true      # standing: no gravity step, so walking is smooth
	else:
		on_floor = false
		vel.y = minf(vel.y + Balance.GRAVITY * delta, Balance.MAX_FALL)
		var ny := global_position + Vector2(0, vel.y * delta)
		if _free(ny):
			global_position = ny
		else:
			if vel.y > 0.0:
				var foot := global_position.y + HALF.y
				var snap := floorf((foot + vel.y * delta) / Balance.CELL) * Balance.CELL - HALF.y
				if snap >= global_position.y - 0.5 and _free(Vector2(global_position.x, snap)):
					global_position.y = snap
				on_floor = true
			vel.y = 0.0
	if want == 0.0 or state in [S.STUNNED, S.DEAD] or not on_floor:
		return
	var c := cell()
	if grid.get_water(c.x, c.y) >= Balance.WATER_MAX / 2:
		want *= 0.6
	var nx := global_position + Vector2(want * delta, 0)
	if not garrison.allowed(village, nx):
		return
	if _free(nx):
		global_position = nx
		moving = true
		return
	# One-cell ledges are fine; anything taller stops it.
	var up := nx + Vector2(0, -Balance.CELL)
	if _free(up) and _free(global_position + Vector2(0, -Balance.CELL)) and garrison.allowed(village, up):
		global_position = up
		moving = true
		return
	_blocked(nx, delta)


## Put a calm guard back at its post while nobody is looking.
func _reset_home() -> void:
	var post := grid.world_to_cell(Vector2(post_x, 0))
	post.y = garrison.floor_row(village)
	var home := post_pos(post)
	if global_position.distance_to(home) < 1.0:
		return
	if not _free(home) or not grid.is_solid(post.x, post.y + 1):
		return      # the post itself is gone: stay where it is
	global_position = home
	vel = Vector2.ZERO
	facing = gate_dir
	_go(S.POST)


func hear(pos: Vector2, _radius_cells: float) -> void:
	if state != S.DEAD:
		garrison.heard(village, pos)


func hit(dmg: float, from: Vector2, knock: bool = true) -> void:
	if state == S.DEAD:
		return
	flash = 1.0
	if knock:
		Audio.play_at("crawler_hit", global_position, -3.0, 0.1, 0.0)
		mine.fx.burst(global_position, _burst_color(), 6)
	hp -= dmg
	garrison.hurt(self, from)
	if hp <= 0.0:
		die()


func stun(t: float) -> void:
	if state == S.DEAD or t < Balance.LIZARD_STUN_MIN:
		return
	stun_t = maxf(stun_t if state == S.STUNNED else 0.0, t)
	_go(S.STUNNED)


func crushed() -> void:
	last_hit = "rubble"
	hit(float(T.hp) * 0.6, global_position + Vector2(0, -20), false)
	stun(Balance.RUBBLE_STUN)


func die() -> void:
	state = S.DEAD
	bubble.hide()
	Audio.play_at("crawler_die", global_position, 0.0, 0.1, 0.0)
	mine.fx.burst(global_position, _burst_color().darkened(0.1), 14)
	for ore: int in T.drops:
		mine.spawn_ore(global_position + Vector2(rng.randf_range(-8, 8), rng.randf_range(-8, 2)), ore)
	mine.on_enemy_killed(self)
	garrison.lost(self)
	var tw := create_tween()
	tw.tween_property(spr, "scale", Vector2(1.2, 0.3), 0.2)
	tw.parallel().tween_property(spr, "modulate:a", 0.0, 0.3)
	tw.tween_callback(queue_free)


func _visual() -> void:
	if spr == null:
		return
	var col := F_IDLE + int(anim_t * 7.0) % 8
	match state:
		S.WARN:
			col = F_HISS
		S.WINDUP:
			col = F_WINDUP + (1 if state_t > float(T.windup) * 0.4 else 0)
		S.JAB:
			if state_t < float(T.recover) * 0.25:
				col = F_JAB
			elif state_t < float(T.recover) * 0.7:
				col = F_JAB + 1
			else:
				col = F_RECOVER
		S.STUNNED:
			col = F_STUN
		_:
			if moving:
				col = F_WALK + int(anim_t * (14.0 if state == S.CHASE else 9.0)) % 8
			elif state == S.CHASE:
				col = F_HISS     # can't reach you: hisses up at you
	if flash > 0.5:
		col = F_HURT
	spr.frame = look * FRAMES + col
	spr.flip_h = facing < 0
	spr.position = Vector2(-SPR_CX if facing > 0 else -(SPR_W - 1 - SPR_CX), HALF.y - SPR_FOOT)
	if on_floor:
		spr.position.y += Balance.GROUND_SINK   # tuck the feet behind the ground lip
	mat.set_shader_parameter("flash", clampf(flash, 0.0, 0.6 if Settings.reduced_flashing() else 1.0))
	queue_redraw()


func _draw() -> void:
	if hp < float(T.hp) and state != S.DEAD:
		var w := 18.0
		var f := clampf(hp / float(T.hp), 0.0, 1.0)
		draw_rect(Rect2(-w * 0.5 - 1, -HALF.y - 9, w + 2, 4), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(-w * 0.5, -HALF.y - 8, w * f, 2), Color(1.0, 0.35, 0.3))
