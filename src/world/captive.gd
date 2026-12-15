class_name Captive
extends Node2D
## A molefolk held in a raider camp's jail bay (chunk G). Peaceful and
## unkillable, like the residents: never in `mine.enemies`, never a kill.
## Stages, kept by Rescues in Game.run:
##   captive  - behind a padlocked door; calls for help when you come close.
##   released - you broke the lock. It waits, cowering, while the camp is
##              hunting you, then walks out through the camp entrance.
##   rescued  - it got out (or burrowed out where the way was blocked or
##              flooded) and left its reward. Paid once.
## Moves on the cell grid like a resident: gravity, one-cell steps, no climbing.
## Drawn from the prisoner row of the molefolk sheet: ragged, hatless, shackled.

enum S { HELD, THANKS, WAIT, ESCAPE, BURROW, GONE }

const PRISONER_ROW := 3     # molefolk.png row drawn for captives
const THANKS := ["Free! Thank you!", "You came for me!", "The lock's broken!"]
const HELP := ["Help! Over here!", "Get me out!", "Break the lock!"]
const WAIT_LINES := ["I'll wait till it's quiet!", "Not with them about!"]
const GIFT := ["Take these, digger!", "For you. Thank you!"]

var mine: Node
var rescues: Node
var village := 0
var floor_y := 0
var exit_x := 0.0          # px: just outside the camp entrance
var state := S.HELD
var timer := 0.0
var facing := 1
var outfit := 0
var vy := 0.0
var anim := 0.0
var call_cd := 1.0
var best := 0.0            # closest distance to the exit so far (stuck check)
var stuck_t := 0.0
var exit_kind := ""        # "walked", "dug" (blocked, buried or flooded) or "away" (off-screen)
var spr: Sprite2D
var bubble: Label
var bubble_t := 0.0
var rng := RandomNumberGenerator.new()


func setup(m: Node, r: Node, v: int, site: Dictionary, column: int, seed_value: int) -> void:
	mine = m
	rescues = r
	village = v
	rng.seed = seed_value
	outfit = PRISONER_ROW
	floor_y = site.mouth.y
	var out := -1 if Settlements.gate_left(site) else 1
	# One step past the entrance, unless the approach climbs right there (a
	# wall at the street row): the entrance cell is already outside the camp,
	# and a captive cannot climb more than one cell.
	var g: TerrainGrid = m.grid
	var past: int = site.mouth.x + out
	if g.is_solid(past, floor_y) or g.is_solid(past, floor_y - 1):
		past = site.mouth.x
	exit_x = (past + 0.5) * Balance.CELL
	facing = 1 if exit_x > (column + 0.5) * Balance.CELL else -1
	position = Vector2((column + 0.5) * Balance.CELL, (floor_y + 1) * Balance.CELL)


func _ready() -> void:
	z_index = -2
	spr = Sprite2D.new()
	spr.texture = load("res://assets/gen/molefolk.png")
	spr.hframes = Molefolk.FRAMES
	spr.vframes = 4
	spr.centered = false
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	spr.material = unlit
	add_child(spr)
	bubble = Label.new()
	bubble.add_theme_font_size_override("font_size", 8)
	bubble.add_theme_color_override("font_color", Color("fff0ab"))
	bubble.add_theme_color_override("font_outline_color", Color("161624"))
	bubble.add_theme_constant_override("outline_size", 3)
	bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bubble.size = Vector2(110, 12)
	bubble.position = Vector2(-55, -46)
	bubble.material = unlit
	bubble.hide()
	add_child(bubble)
	_visual()


func cell() -> Vector2i:
	return Vector2i(floori(position.x / Balance.CELL), floori((position.y - 1.0) / Balance.CELL))


func hit_rect() -> Rect2:
	return Rect2(position + Vector2(-8, -18), Vector2(16, 18))


func say(text: String, seconds: float = 2.0) -> void:
	bubble.text = text
	bubble.show()
	bubble_t = seconds


func _pick(lines: Array) -> String:
	return String(lines[rng.randi_range(0, lines.size() - 1)])


## The lock broke (Rescues).
func release() -> void:
	if state != S.HELD:
		return
	state = S.THANKS
	timer = 1.4
	say(_pick(THANKS))
	best = absf(exit_x - position.x)


## Straight to the escape stage (a run restored after the lock was broken).
func resume_released() -> void:
	state = S.WAIT
	timer = 0.0
	best = absf(exit_x - position.x)


func _player() -> Player:
	return mine.player as Player


func _physics_process(delta: float) -> void:
	if state == S.GONE:
		return
	anim += delta
	if bubble_t > 0.0:
		bubble_t -= delta
		if bubble_t <= 0.0:
			bubble.hide()
	_fall(delta)
	var pl := _player()
	var far := pl == null or pl.global_position.distance_to(position) > Balance.RAIDER_AWAKE * Balance.CELL
	match state:
		S.HELD:
			call_cd -= delta
			if pl and not pl.dead and call_cd <= 0.0 and pl.global_position.distance_to(position) < Balance.RESCUE_CALL_R * Balance.CELL:
				call_cd = Balance.RESCUE_CALL_CD
				facing = 1 if pl.global_position.x > position.x else -1
				say(_pick(HELP))
		S.THANKS:
			timer -= delta
			if timer <= 0.0:
				state = S.WAIT
		S.WAIT:
			if far:
				_burrow(true)
			elif not rescues.camp_hunting(village):
				state = S.ESCAPE
				stuck_t = 0.0
				best = absf(exit_x - position.x)
			elif bubble_t <= 0.0 and rng.randf() < delta * 0.25:
				say(_pick(WAIT_LINES))
		S.ESCAPE:
			if far:
				_burrow(true)
			elif rescues.camp_hunting(village):
				state = S.WAIT
			else:
				_escape(delta)
		S.BURROW:
			timer -= delta
			if timer <= 0.0:
				state = S.GONE
				hide()
				rescues.rescued(village, self)
	_visual()


## Simple gravity on the cell grid: stand on any solid cell, fall otherwise.
func _fall(delta: float) -> void:
	var g: TerrainGrid = mine.grid
	var c := cell()
	if g.is_solid(c.x, c.y + 1) and vy >= 0.0 and fmod(position.y, Balance.CELL) < 0.5:
		vy = 0.0
		return
	vy = minf(vy + Balance.GRAVITY * delta, Balance.MAX_FALL)
	var ny := position.y + vy * delta
	var land := (c.y + 1) * Balance.CELL
	if ny >= land and g.is_solid(c.x, c.y + 1):
		position.y = land
		vy = 0.0
	elif g.in_bounds(c.x, c.y + 2):
		position.y = ny
	else:
		vy = 0.0


func _escape(delta: float) -> void:
	var dx := exit_x - position.x
	if absf(dx) < 3.0:
		exit_kind = "walked"
		_burrow(false)
		return
	facing = 1 if dx > 0.0 else -1
	var g: TerrainGrid = mine.grid
	var c := cell()
	var water: bool = g.get_water(c.x, c.y) >= Balance.WATER_MAX / 2 or g.get_water(c.x, c.y - 1) >= Balance.WATER_MAX / 2
	if vy == 0.0 and not water:
		var nx := position.x + facing * Balance.RESCUE_WALK_SPEED * delta
		var front := floori((nx + facing * 5.0) / Balance.CELL)
		if not g.is_solid(front, c.y) and not g.is_solid(front, c.y - 1):
			position.x = nx
		elif not g.is_solid(front, c.y - 1) and not g.is_solid(front, c.y - 2) and not g.is_solid(c.x, c.y - 2):
			position = Vector2(nx, position.y - Balance.CELL)     # one-cell step
	var d := absf(exit_x - position.x)
	if d < best - 0.5:
		best = d
		stuck_t = 0.0
	else:
		stuck_t += delta
	if stuck_t >= Balance.RESCUE_STUCK or water:
		exit_kind = "dug"
		_burrow(false)      # blocked, buried or flooded: molefolk dig their own way out


func _burrow(instant: bool) -> void:
	if instant:
		exit_kind = "away"
		state = S.BURROW
		timer = 0.0
		return
	state = S.BURROW
	timer = 0.9
	say(_pick(GIFT), 2.4)
	Audio.play_at("hit_soft", position, -8.0, 0.2, 0.05)


func _visual() -> void:
	if spr == null:
		return
	var col := Molefolk.F_IDLE + int(anim * 6.0) % 8
	match state:
		S.HELD:
			col = Molefolk.F_WAVE if bubble.visible and int(anim * 3.0) % 2 == 0 else col
		S.THANKS:
			col = Molefolk.F_WAVE
		S.WAIT:
			col = Molefolk.F_FLINCH
		S.ESCAPE:
			col = Molefolk.F_WALK + int(anim * 10.0) % 8
		S.BURROW:
			col = Molefolk.F_BURROW
	spr.frame = outfit * Molefolk.FRAMES + col
	spr.flip_h = facing < 0
	spr.position = Vector2(-Molefolk.SPR_CX if facing > 0 else -(Molefolk.SPR_W - 1 - Molefolk.SPR_CX), -Molefolk.SPR_H + Balance.GROUND_SINK)
