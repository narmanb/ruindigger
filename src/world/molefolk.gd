class_name Molefolk
extends Node2D
## A peaceful molefolk resident (chunk E). Lives on its village's floor row,
## walks between buildings, pops indoors, greets the player and steps aside.
## Not wildlife: never in `mine.enemies`, never targeted by creatures, never
## counted as a kill. Cannot die in this chunk.
##
## Blame: only deliberate player harm counts (drill contact, the player's own
## charge). Rubble, water, gas, lava and creature blasts are accidents. A hit
## makes the resident flinch, complain and hide at home; repeated hits raise
## the village alarm (Residents). Displaced residents (fallen, buried, flooded
## out) burrow home and resurface at their door when it is safe.

enum S { IDLE, WALK, INSIDE, GREET, FLINCH, FLEE, HIDE, FALL, BURROW }

const FRAMES := 19
## Sprite sheet layout (tools/assetgen/gen_molefolk.py): 48x32 frames, feet on
## row 31 centred on column 18 when facing right.
const SPR_W := 48
const SPR_H := 32
const SPR_CX := 18
const F_IDLE := 0      # 8 frames
const F_WALK := 8      # 8 frames
const F_WAVE := 16
const F_FLINCH := 17
const F_BURROW := 18
const GREETINGS := ["Hello, digger!", "Mind the drill!", "Welcome!", "Nice helmet!", "Watch the floor!"]
const OUCH := ["Hey!", "Ow! Stop that!", "Help!", "Not the drill!"]
const SCARED := ["Leave us alone!", "Everyone inside!"]
const WARN := ["Critter! Inside!", "Creature! Hide!", "Something's coming!"]

var mine: Node
var village: Dictionary        # the generated site this resident belongs to
var village_index := 0
var index := 0                 # resident number within the village
var outfit := 0                # sprite row
var home_x := 0                # door column of its house
var floor_y := 0               # feet row (air row above the village floor)
var lo_x := 0                  # walkable columns [lo_x, hi_x]
var hi_x := 0
var stops: Array[int] = []     # door columns it likes to visit
var state := S.IDLE
var timer := 1.0
var target_x := 0.0
var facing := 1
var wait := 0.0
var vy := 0.0
var greet_cd := 0.0
var anim := 0.0
var rng := RandomNumberGenerator.new()
var spr: Sprite2D
var bubble: Label
var bubble_t := 0.0
var hits := 0


func setup(m: Node, site: Dictionary, v_index: int, r_index: int, house: Dictionary, seed_value: int) -> void:
	mine = m
	village = site
	village_index = v_index
	index = r_index
	rng.seed = seed_value
	outfit = rng.randi_range(0, 2)
	var room: Rect2i = site.rect
	floor_y = site.mouth.y
	lo_x = room.position.x
	hi_x = room.end.x - 1
	var jail: Rect2i = site.get("jail", Rect2i())
	if jail.has_area():
		if jail.position.x == room.position.x:
			lo_x = jail.end.x
		else:
			hi_x = jail.position.x - 1
	home_x = int(house.x) + int(house.w) / 2
	for p: Dictionary in site.plots:
		if p.kind != "jail":
			stops.append(int(p.x) + int(p.w) / 2)
	position = _feet_pos(home_x)
	target_x = position.x
	timer = rng.randf_range(0.5, 3.0)


func _ready() -> void:
	z_index = -2
	spr = Sprite2D.new()
	spr.texture = load("res://assets/gen/molefolk.png")
	spr.hframes = FRAMES
	spr.vframes = 4
	spr.centered = false
	spr.position = Vector2(-SPR_CX, -SPR_H + Balance.GROUND_SINK)   # feet behind the ground lip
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
	bubble.size = Vector2(96, 12)
	bubble.position = Vector2(-48, -46)
	bubble.material = unlit
	bubble.hide()
	add_child(bubble)
	_visual()


func _feet_pos(column: int) -> Vector2:
	return Vector2((column + 0.5) * Balance.CELL, (floor_y + 1) * Balance.CELL)


func cell() -> Vector2i:
	return Vector2i(floori(position.x / Balance.CELL), floori((position.y - 1.0) / Balance.CELL))


func hidden() -> bool:
	return state in [S.INSIDE, S.HIDE, S.BURROW] and not visible


func hit_rect() -> Rect2:
	return Rect2(position + Vector2(-8, -18), Vector2(16, 18))


func say(text: String, seconds: float = 1.8) -> void:
	bubble.text = text
	bubble.show()
	bubble_t = seconds


func _physics_process(delta: float) -> void:
	var g: TerrainGrid = mine.grid
	var pl: Player = mine.player
	var c0 := cell()
	var displaced := visible and (c0.y != floor_y or c0.x < lo_x or c0.x > hi_x)
	var near := pl != null and pl.global_position.distance_to(position) < Balance.MOLEFOLK_AWAKE * Balance.CELL
	if not near and not displaced and state in [S.IDLE, S.WALK, S.INSIDE, S.GREET]:
		return   # nobody watching: the village keeps still
	anim += delta
	greet_cd = maxf(0.0, greet_cd - delta)
	if bubble_t > 0.0:
		bubble_t -= delta
		if bubble_t <= 0.0:
			bubble.hide()
	var c := cell()
	# Environment first: falling, floods, gas and lava are never the player's crime.
	if visible and state not in [S.BURROW, S.FALL] and not g.is_solid(c.x, c.y) and not Cell.supports(g.get_mat(c.x, c.y + 1)):
		state = S.FALL
		vy = 0.0
	if visible and state != S.BURROW and _danger(g, c):
		_go_home_by_tunnel()
	elif displaced and state not in [S.BURROW, S.FALL]:
		_go_home_by_tunnel()   # pushed, carried or teleported out of the village
	match state:
		S.FALL:
			vy = minf(vy + Balance.GRAVITY * delta, 600.0)
			position.y += vy * delta
			var below := cell()
			if g.is_solid(below.x, below.y):
				_go_home_by_tunnel()
			elif Cell.supports(g.get_mat(below.x, below.y + 1)) and fmod(position.y, Balance.CELL) < 4.0:
				position.y = (below.y + 1) * Balance.CELL
				vy = 0.0
				# Landed somewhere. Off the village floor means a burrow home.
				state = S.IDLE if below.y == floor_y and below.x >= lo_x and below.x <= hi_x else S.BURROW
				timer = 0.6
		S.BURROW:
			timer -= delta
			if visible and timer <= 0.0:
				visible = false
				timer = Balance.MOLEFOLK_BURROW_TIME
			elif not visible and timer <= 0.0:
				if _door_safe(g, home_x) and not mine.residents.threatened(village_index):
					position = _feet_pos(home_x)
					visible = true
					state = S.IDLE
					timer = 1.0
				else:
					timer = 2.0   # door blocked or flooded: wait underground
		S.INSIDE, S.HIDE:
			timer -= delta
			if timer <= 0.0 and mine.residents.safe(village_index):
				if _door_safe(g, home_x if state == S.HIDE else int(round(position.x / Balance.CELL - 0.5))):
					visible = true
					state = S.IDLE
					timer = rng.randf_range(1.0, 3.0)
				else:
					timer = 2.0
		S.FLINCH:
			timer -= delta
			if timer <= 0.0:
				state = S.FLEE
				target_x = _feet_pos(home_x).x
		S.FLEE:
			if _walk(g, delta, Balance.MOLEFOLK_FLEE_SPEED, false):
				visible = false
				state = S.HIDE
				timer = Balance.MOLEFOLK_HIDE_TIME
		S.GREET:
			timer -= delta
			facing = 1 if pl.global_position.x > position.x else -1
			if timer <= 0.0:
				state = S.IDLE
				timer = rng.randf_range(1.0, 2.0)
		S.IDLE:
			timer -= delta
			if _maybe_greet(pl):
				pass
			elif timer <= 0.0:
				_next_errand()
		S.WALK:
			if _maybe_greet(pl):
				pass
			elif _walk(g, delta, Balance.MOLEFOLK_SPEED, true):
				state = S.IDLE
				timer = rng.randf_range(1.5, 4.0)
				# Sometimes pop indoors at a door it walked to.
				if rng.randf() < 0.35 and int(round(position.x / Balance.CELL - 0.5)) in stops:
					visible = false
					state = S.INSIDE
					timer = rng.randf_range(3.0, 8.0)
	_visual()


## Walk toward target_x. Returns true on arrival. Steps aside for the player:
## waits, then turns back if they keep blocking. Terrain in the way stops it.
func _walk(g: TerrainGrid, delta: float, speed: float, polite: bool) -> bool:
	var dx := target_x - position.x
	if absf(dx) < 1.5:
		position.x = target_x
		return true
	facing = 1 if dx > 0.0 else -1
	var ahead := int(floor((position.x + facing * 8.0) / Balance.CELL))
	var blocked := g.is_solid(ahead, floor_y) or g.is_solid(ahead, floor_y - 1) or not Cell.supports(g.get_mat(ahead, floor_y + 1))
	var pl: Player = mine.player
	if polite and pl and not pl.dead:
		var rel := pl.global_position - position
		if rel.x * facing > 0.0 and absf(rel.x) < Balance.MOLEFOLK_PERSONAL * Balance.CELL and absf(rel.y + 12.0) < 24.0:
			blocked = true
	if blocked:
		wait += delta
		if wait > 1.2:
			wait = 0.0
			# Turn around and pick somewhere on the other side.
			target_x = _feet_pos(lo_x if facing > 0 else hi_x).x
			target_x = lerpf(position.x, target_x, rng.randf_range(0.3, 0.9))
			target_x = (floorf(target_x / Balance.CELL) + 0.5) * Balance.CELL
			if not polite:
				# Fleeing and blocked: dive into the ground instead.
				_go_home_by_tunnel()
		return false
	wait = 0.0
	position.x += facing * speed * delta
	if (target_x - position.x) * facing < 0.0:
		position.x = target_x
	return false


func _next_errand() -> void:
	var roll := rng.randf()
	if roll < 0.65 and not stops.is_empty():
		var col: int = stops[rng.randi_range(0, stops.size() - 1)]
		col = clampi(col + rng.randi_range(-1, 1), lo_x, hi_x)
		target_x = _feet_pos(col).x
		state = S.WALK
	elif roll < 0.8:
		facing = -facing
		timer = rng.randf_range(1.0, 2.5)
	else:
		timer = rng.randf_range(1.5, 3.5)


func _maybe_greet(pl: Player) -> bool:
	if greet_cd > 0.0 or pl == null or pl.dead or mine.residents.grievance(village_index) > 0:
		return false
	if pl.global_position.distance_to(position + Vector2(0, -12)) > Balance.MOLEFOLK_GREET * Balance.CELL:
		return false
	greet_cd = Balance.MOLEFOLK_GREET_CD
	state = S.GREET
	timer = 1.4
	say(GREETINGS[rng.randi_range(0, GREETINGS.size() - 1)])
	return true


## Deliberate harm from the player (drill contact or their own charge).
func harmed(push: Vector2) -> void:
	if hidden() or state == S.BURROW:
		return
	hits += 1
	mine.residents.blame(village_index, self)
	if mine.residents.alarmed(village_index):
		say(SCARED[rng.randi_range(0, SCARED.size() - 1)])
	else:
		say(OUCH[rng.randi_range(0, OUCH.size() - 1)])
	state = S.FLINCH
	timer = 0.5
	facing = 1 if push.x < 0.0 else -1
	position.x = clampf(position.x + signf(push.x) * 4.0, (lo_x + 0.5) * Balance.CELL, (hi_x + 0.5) * Balance.CELL)


## Village alarm: go home and stay in.
func take_cover() -> void:
	if state in [S.BURROW, S.FALL] or not visible:
		state = S.HIDE if state not in [S.BURROW, S.FALL] else state
		return
	state = S.FLEE
	target_x = _feet_pos(home_x).x


func _go_home_by_tunnel() -> void:
	state = S.BURROW
	timer = 0.6
	vy = 0.0


func _danger(g: TerrainGrid, c: Vector2i) -> bool:
	for y in [c.y, c.y - 1]:
		if g.get_water(c.x, y) >= Balance.WATER_MAX / 4 or g.get_lava(c.x, y) > 0 or g.get_mat(c.x, y) == Cell.GAS:
			return true
	return mine.steam != null and mine.steam.density(c) > 0.0


func _door_safe(g: TerrainGrid, column: int) -> bool:
	for y in [floor_y, floor_y - 1]:
		if g.is_solid(column, y) or g.get_water(column, y) > 0 or g.get_lava(column, y) > 0 or g.get_mat(column, y) == Cell.GAS:
			return false
	return Cell.supports(g.get_mat(column, floor_y + 1))


func _visual() -> void:
	if spr == null:
		return
	var col := F_IDLE + int(anim * 6.0) % 8
	match state:
		S.WALK, S.FLEE:
			col = F_WALK + int(anim * (14.0 if state == S.FLEE else 9.0)) % 8
		S.GREET:
			col = F_WAVE
		S.FLINCH:
			col = F_FLINCH
		S.BURROW, S.FALL:
			col = F_BURROW if state == S.BURROW else F_FLINCH
	spr.frame = outfit * FRAMES + col
	spr.flip_h = facing < 0
	spr.position.x = -SPR_CX if facing > 0 else -(SPR_W - 1 - SPR_CX)
