class_name Raider
extends Lizardfolk
## Mole raider (chunk F2): a camp crew member. Shares the guard brain with
## Lizardfolk (posts, leash, safe zones, windup-then-strike, sleeping when
## far), tuned by Balance.GUARD_TUNING["raiders"]. What differs:
##  - Garrisons: the first raider to see you in the watch zone rouses the
##    whole camp. No hiss first.
##  - Longer leash, faster chase, a quicker but weaker club swing.
##  - Digging: when sediment or rubble blocks the way during a chase, it digs
##    through the two cells in front of its body. That is never the floor it
##    stands on, and never basalt, ore, water-adjacent, protected or anchored
##    cells (Mine.enemy_can_dig). It never digs outside its leash, near a safe
##    zone or into another village (Garrisons.cell_ok). The cells break
##    through Mine.damage_cell, so cave-ins and debris work as usual.
## Art: Retro Diffusion source, laid out by tools/assetgen/gen_raiders.py.

const R_FRAMES := 20
const R_SPR_W := 48
const R_SPR_FOOT := 31
const R_SPR_CX := 18
const RF_IDLE := 0      # 8 frames
const RF_WALK := 8      # 8 frames
const RF_WINDUP := 16   # club raised
const RF_SWING := 17
const RF_HURT := 18
const RF_STUN := 19
const R_SHOUT := ["Intruder!", "Get 'em, crew!", "Fresh loot!", "Over here!"]
const R_JEER := ["Can't outdig a mole!", "Nowhere to hide!"]

var dig_cell := Vector2i(-1, -1)
var dig_t := 0.0
var dug := 0               # cells dug (tests)
var _digging := false


func _init() -> void:
	faction = "raiders"


func _sheet() -> Array:
	return ["res://assets/gen/raider.png", R_FRAMES, 2]


func _weapon() -> String:
	return "raider club"


func _burst_color() -> Color:
	return Color(0.6, 0.42, 0.3)


func hiss() -> void:
	say(R_JEER[rng.randi_range(0, R_JEER.size() - 1)], 2.0)


func shout() -> void:
	say(R_SHOUT[rng.randi_range(0, R_SHOUT.size() - 1)])


func _blocked(ahead: Vector2, delta: float) -> bool:
	if state != S.CHASE:
		dig_cell = Vector2i(-1, -1)
		return false
	var feet := cell()
	var front_x := grid.world_to_cell(ahead + Vector2(facing * (HALF.x - 0.5), 0)).x
	var target := Vector2i(-1, -1)
	for y in [feet.y - 1, feet.y]:
		var c := Vector2i(front_x, y)
		if grid.is_solid(c.x, c.y):
			if not diggable(c):
				dig_cell = Vector2i(-1, -1)
				return false     # basalt, ore or a protected cell: it can't get through
			if target.x < 0:
				target = c
	if target.x < 0:
		return false
	_dig(target, delta)
	return true


func diggable(c: Vector2i) -> bool:
	if not grid.in_bounds(c.x, c.y) or not Balance.RAIDER_DIG.has(grid.get_mat(c.x, c.y)):
		return false
	return mine.enemy_can_dig(c) and garrison.cell_ok(village, c)


func _dig(c: Vector2i, delta: float) -> void:
	_digging = true
	if c != dig_cell:
		dig_cell = c
		dig_t = 0.0
	var m := grid.get_mat(c.x, c.y)
	var need: float = Balance.RAIDER_DIG.get(m, 1.0)
	dig_t += delta
	var res: Dictionary = mine.damage_cell(c, (9999.0 if dig_t >= need else Cell.max_hp(m) * delta / need * 0.9), 99, true, "raider")
	var pos := grid.cell_center(c)
	if rng.randf() < 0.4:
		mine.fx.dust(pos + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6)), Cell.debris_color(m, maxi(0, grid.get_stratum(c.x, c.y))), 2, Fx.ESSENTIAL)
	if rng.randf() < 0.12:
		Audio.play_at("hit_" + Cell.sound_class(m), pos, -6.0, 0.2, 0.08)
	if res["broken"]:
		dug += 1
		dig_cell = Vector2i(-1, -1)


## Digging only lasts while it is blocked and pushing on: any frame without a
## dig clears it (the damage already done stays on the cell).
func _physics_process(delta: float) -> void:
	_digging = false
	super._physics_process(delta)
	if not _digging:
		dig_cell = Vector2i(-1, -1)


func _visual() -> void:
	if spr == null:
		return
	var col := RF_IDLE + int(anim_t * 7.0) % 8
	match state:
		S.WARN:
			col = RF_IDLE
		S.WINDUP:
			col = RF_WINDUP
		S.JAB:
			col = RF_SWING
		S.STUNNED:
			col = RF_STUN
		_:
			if dig_cell.x >= 0:
				col = RF_SWING if int(anim_t * 6.0) % 2 == 0 else RF_WINDUP
			elif moving:
				col = RF_WALK + int(anim_t * (14.0 if state == S.CHASE else 9.0)) % 8
	if flash > 0.5:
		col = RF_HURT
	spr.frame = look * R_FRAMES + col
	spr.flip_h = facing < 0
	spr.position = Vector2(-R_SPR_CX if facing > 0 else -(R_SPR_W - 1 - R_SPR_CX), HALF.y - R_SPR_FOOT)
	if on_floor:
		spr.position.y += Balance.GROUND_SINK   # tuck the feet behind the ground lip
	mat.set_shader_parameter("flash", clampf(flash, 0.0, 0.6 if Settings.reduced_flashing() else 1.0))
	queue_redraw()
