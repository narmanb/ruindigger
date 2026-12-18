extends Node2D
## Background art for one V7 village: a row of seeded building plots
## (Settlements.layout) plus street dressing. Cached draw calls only: no
## colliders, no per-frame work. Collision, drilling and water use TerrainGrid.
## Local space is the clear part of the room: x = 0 at the room's left column,
## floor at y = h. V6 sites keep the original workshop drawing.
const Workshop := preload("res://src/world/workshop.gd")

const INK := Color("161624")
const LAMP := Color("ffad46")
const LIGHT := Color("fff0ab")
const EMBER := Color("ff8a3a")
const FLAME := Color("ffe08a")
# Molefolk: timber, plaster, warm lamps and painted shingles.
const BEAM := Color("654536")
const RIM := Color("bc7950")
const METAL := Color("47616c")
const EDGE := Color("81a4a0")
const TEAL := Color("59d7c9")
const BRASS := Color("e7c27a")
const PLASTER := [Color("8f6e55"), Color("7d6a5c"), Color("94735a"), Color("6f5f52")]
const SHINGLE := [Color("8c4a32"), Color("4f6a5a"), Color("7a5a8a"), Color("9a7a3a")]
const FLAGS := [Color("d9703a"), Color("e8c45a"), Color("6fb5a5"), Color("c45a7a")]
const CAP := [Color("c4513a"), Color("d8a25a"), Color("5fd8c8")]
const STEM := Color("efe2c0")
# Lizardfolk: fitted sandstone, moss and jade.
const STONE := Color("7a7158")
const STONE_DK := Color("4a4536")
const STONE_LT := Color("b3a57a")
const MOSS := Color("5e8a3a")
const MOSS_LT := Color("a6cf5c")
const JADE := Color("4fd1a0")
const MUD := Color("6e5236")
const MUD_LT := Color("9a7650")
const EGG := Color("e9e2c8")
# Raiders: raw logs, scrap plates, rope and red rags.
const LOG := Color("6a4a2e")
const LOG_DK := Color("3b2819")
const LOG_LT := Color("9a7048")
const SCRAP := Color("6d6f73")
const SCRAP_DK := Color("4b4d52")
const RUST := Color("9c4a24")
const RAG := Color("b3322c")
const ROPE := Color("c9a66b")
const IRON := Color("3d4450")
const IRON_LT := Color("8a95a6")
const GOLD := Color("f2c84b")

var site: Dictionary
var faction := ""
var h := 0
var room_x := 0
var captive := false       # chunk G: a Rescues jail door draws the bars and door instead


static func make(s: Dictionary) -> Node2D:
	if s.has("plots"):
		return new(s)
	return Workshop.new(s)


func _init(s: Dictionary) -> void:
	site = s
	faction = Settlements.faction(s)
	var room: Rect2i = s.rect
	room_x = room.position.x
	h = (room.size.y - 2) * Balance.CELL
	# Buildings stand GROUND_SINK px into the floor, behind its front lip.
	position = Vector2(room.position + Vector2i.DOWN) * Balance.CELL + Vector2(0, Balance.GROUND_SINK)
	z_index = -8
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unlit


func _bar(x: float, y: float, bw: float, bh: float, colour: Color) -> void:
	draw_rect(Rect2(x, y, bw, bh), colour)


## Filled box with a one-pixel ink outline.
func _box(x: float, y: float, bw: float, bh: float, fill: Color) -> void:
	_bar(x - 1, y - 1, bw + 2, bh + 2, INK)
	_bar(x, y, bw, bh, fill)


## Retro Diffusion building art (tools/assetgen/gen_buildings.py): a strip of
## four variants per kind. Kinds without a file keep their procedural drawing.
static var _art_cache := {}


func _art(kind: String, x: int, w: int, v: int, mirror := false) -> bool:
	if not _art_cache.has(kind):
		var path := "res://assets/gen/buildings/%s.png" % kind
		_art_cache[kind] = load(path) if ResourceLoader.exists(path) else null
	var tex: Texture2D = _art_cache[kind]
	if tex == null:
		return false
	var fw := tex.get_width() / 4
	var fh := tex.get_height()
	var dest := Rect2(x + (w - fw) / 2, h - fh, fw, fh)
	if mirror:
		dest = Rect2(dest.end.x, dest.position.y, -fw, fh)
	draw_texture_rect_region(tex, dest, Rect2(fw * (v % 4), 0, fw, fh))
	return true


## Single-image art (gates, the jail cell): null when the file is missing.
static var _extra_cache := {}


func _extra(n: String) -> Texture2D:
	if not _extra_cache.has(n):
		var path := "res://assets/gen/buildings/%s.png" % n
		_extra_cache[n] = load(path) if ResourceLoader.exists(path) else null
	return _extra_cache[n]


func _px(cell_x: int) -> int:
	return (cell_x - room_x) * Balance.CELL


func _draw() -> void:
	var room: Rect2i = site.rect
	var width := room.size.x * Balance.CELL
	var gate_left: bool = site.mouth.x < room.position.x
	var gate_x := 0 if gate_left else width - Balance.SETTLEMENT_GATE_W * Balance.CELL
	match faction:
		"molefolk":
			_mole_street(width)
		"lizardfolk":
			_lizard_backdrop(width)
		"raiders":
			_raider_palisade(width)
	for plot: Dictionary in site.plots:
		var x := _px(plot.x)
		var w: int = plot.w * Balance.CELL
		var v: int = plot.v
		if _art(String(plot.kind), x, w, v, String(plot.kind) == "terrace" and not gate_left):
			continue
		match String(plot.kind):
			"house": _mole_house(x, w, v)
			"workshop": _mole_workshop(x, w, v)
			"store": _mole_store(x, w, v)
			"farm": _mole_farm(x, w, v)
			"tavern": _mole_tavern(x, w, v)
			"pump": _mole_pump(x, w, v)
			"lift": _mole_lift(x, w, v)
			"terrace": _lizard_terrace(x, w, v, gate_left)
			"shrine": _lizard_shrine(x, w, v)
			"hatchery": _lizard_hatchery(x, w, v)
			"sunstone": _lizard_sunstone(x, w, v)
			"totem": _lizard_totem(x, w, v)
			"shack": _raider_shack(x, w, v)
			"tower": _raider_tower(x, w, v)
			"loot": _raider_loot(x, w, v)
			"forge": _raider_forge(x, w, v)
			"jail": _raider_jail(x, w)
	_gate(gate_x, gate_left)
	var zone := int(site.get("zone", -1))
	if zone == Balance.Z_CRYSTAL:
		_crystal_dressing(width)      # crystal lanterns stand in for lamp posts
	elif faction == "molefolk":
		_mole_lamps()
	if zone == Balance.Z_AQUEDUCT:
		_aqueduct_dressing(width, gate_left)


# --- Deep-zone dressing (0.36.0) --------------------------------------------
const WOOD := Color("5a4030")
const WOOD_LT := Color("8a6446")
const WATER := Color("4fa8d8")
const WATER_LT := Color("9ad8f0")
const SHARD := [Color("59d7c9"), Color("9a7ae8"), Color("7fd0ff")]
const SHARD_LT := Color("e6fbff")


## Drowned Aqueducts: a wooden flume runs along the top of the village and
## pours onto a turning waterwheel at the far end from the gate. Puddles and
## drips along the street.
func _aqueduct_dressing(width: int, gate_left: bool) -> void:
	var fy := 10
	# the wheel stands in the widest alley, or high up at the far end if none fits
	var plots: Array = site.plots
	var best := 0
	var wheel := Vector2(width - 18 if gate_left else 18, fy + 18)
	var r := 11.0
	for i in plots.size() - 1:
		var a: int = _px(plots[i].x + plots[i].w)
		var b: int = _px(plots[i + 1].x)
		if b - a >= 28 and b - a > best:
			best = b - a
			r = minf(16.0, (b - a) / 2.0 - 2.0)
			wheel = Vector2((a + b) / 2.0, h - r - 6.0)
	var gate_w := Balance.SETTLEMENT_GATE_W * Balance.CELL
	var x0 := gate_w if not gate_left else gate_w
	var x1 := width - gate_w
	if gate_left:
		x1 = width - 4
	else:
		x0 = 4
	# trestles under the flume
	for x in range(x0 + 12, x1 - 4, 44):
		_bar(x - 1, fy + 6, 3, 12, INK)
		_bar(x, fy + 6, 1, 12, WOOD)
	# the trough: planks with a water strip on top
	_bar(x0, fy - 1, x1 - x0, 8, INK)
	_bar(x0, fy, x1 - x0, 6, WOOD)
	_bar(x0, fy + 1, x1 - x0, 2, WATER)
	_bar(x0, fy + 1, x1 - x0, 1, WATER_LT)
	for x in range(x0 + 4, x1, 9):
		_bar(x, fy + 3, 1, 3, WOOD_LT)
	# a downspout from the trough onto the top of the wheel
	var top := wheel.y - r - 2.0
	if top > fy + 6:
		_bar(wheel.x - 3, fy + 6, 6, top - fy - 6, INK)
		_bar(wheel.x - 2, fy + 6, 4, top - fy - 6, WATER)
		_bar(wheel.x - 1, fy + 6, 1, top - fy - 6, WATER_LT)
	# puddles on the street
	for x in range(20, width - 20, 70):
		_bar(x, h - 2, 14, 1, WATER)
		_bar(x + 3, h - 2, 6, 1, WATER_LT)
	var ww := Waterwheel.new()
	ww.r = r
	ww.stand = wheel.y < h - 30.0
	ww.position = wheel
	add_child(ww)


## A slow wooden waterwheel: the one moving thing in a village's art.
class Waterwheel:
	extends Node2D
	var a := 0.0
	var r := 16.0
	var stand := false       # hung high: no legs to the street

	func _process(delta: float) -> void:
		a += delta * 0.9
		queue_redraw()

	func _draw() -> void:
		draw_arc(Vector2.ZERO, r, 0, TAU, 28, Color("161624"), 4.0)
		draw_arc(Vector2.ZERO, r, 0, TAU, 28, Color("8a6446"), 2.0)
		draw_arc(Vector2.ZERO, r * 0.45, 0, TAU, 16, Color("5a4030"), 2.0)
		for k in 8:
			var d := Vector2.from_angle(a + k * TAU / 8.0)
			draw_line(d * 3.0, d * r, Color("5a4030"), 2.0)
			var p := d * r
			var t := d.orthogonal() * 3.5
			draw_line(p - t, p + t + d * 2.0, Color("8a6446"), 3.0)
		draw_circle(Vector2.ZERO, 3.0, Color("e7c27a"))
		if not stand:       # legs down to the street
			draw_line(Vector2(-r * 0.5, r + 6.0), Vector2(0, 0), Color("161624"), 3.0)
			draw_line(Vector2(r * 0.5, r + 6.0), Vector2(0, 0), Color("161624"), 3.0)


## Crystal Hollows: crystal lanterns in the alleys, shards hanging from the
## ceiling and clusters growing out of the street.
func _crystal_dressing(width: int) -> void:
	var plots: Array = site.plots
	var spots: Array[int] = []
	for i in plots.size() - 1:
		var end_x: int = _px(plots[i].x + plots[i].w)
		var next_x: int = _px(plots[i + 1].x)
		if next_x - end_x >= 2 * Balance.CELL:
			spots.append((end_x + next_x) / 2)
	if spots.is_empty():
		spots = [width / 3, width * 2 / 3]
	for k in spots.size():
		_crystal_lantern(spots[k], k)
	# hanging shards along the ceiling, seeded by position so they never shift
	for x in range(10, width - 10, 23):
		var n := (x * 7 + room_x * 13) % 5
		var c: Color = SHARD[(x / 23) % SHARD.size()]
		_shard(x, 0, 3 + n, 8 + n * 3, c, true)
	# little clusters at the foot of walls and between buildings
	for x in range(16, width - 16, 57):
		var c: Color = SHARD[(x / 57 + 1) % SHARD.size()]
		_shard(x, h, 3, 9, c, false)
		_shard(x + 4, h, 2, 6, c, false)
		_shard(x - 3, h, 2, 5, c, false)


func _crystal_lantern(x: int, k: int) -> void:
	var c: Color = SHARD[k % SHARD.size()]
	draw_circle(Vector2(x, h - 44), 13.0, Color(c.r, c.g, c.b, 0.12))
	draw_circle(Vector2(x, h - 44), 7.0, Color(c.r, c.g, c.b, 0.22))
	_bar(x - 1, h - 36, 3, 36, INK)
	_bar(x, h - 35, 1, 35, STONE_DK)
	_bar(x - 4, h - 3, 9, 3, STONE_DK)
	_shard(x, h - 36, 4, 14, c, false)
	_shard(x - 3, h - 37, 2, 7, c, false)
	_shard(x + 3, h - 37, 2, 8, c, false)


## One crystal: a pointed column `w` wide and `ln` long from (x, y), up from a
## floor or down from a ceiling. Ink edge, base colour, a bright face.
func _shard(x: int, y: int, w: int, ln: int, c: Color, down: bool) -> void:
	var dir := 1 if down else -1
	var pts := PackedVector2Array([Vector2(x - w, y), Vector2(x + w, y), Vector2(x + w * 0.4, y + dir * ln * 0.8), Vector2(x, y + dir * ln), Vector2(x - w * 0.4, y + dir * ln * 0.8)])
	var edge := PackedVector2Array()
	for p in pts:
		edge.append(p)
	edge.append(pts[0])
	draw_colored_polygon(pts, c)
	draw_polyline(edge, INK, 1.0)
	draw_line(Vector2(x - w * 0.3, y + dir * 1), Vector2(x - w * 0.1, y + dir * ln * 0.75), SHARD_LT, 1.0)


# --- Molefolk ---------------------------------------------------------------
func _mole_street(width: int) -> void:
	# Bunting strung along the whole street, sagging between hooks.
	var hooks := range(0, width + 1, 48)
	for i in hooks.size() - 1:
		var a: int = hooks[i]
		for k in 48 / 4:
			var x := a + k * 4
			var sag := int(5.0 * sin(PI * float(k) / 12.0))
			_bar(x, 6 + sag, 4, 1, BEAM)
			if k % 2 == 1:
				var c: Color = FLAGS[(x / 8) % FLAGS.size()]
				_bar(x, 7 + sag, 3, 3, c)
				_bar(x + 1, 10 + sag, 1, 1, c)


## Lamp posts in every alley two or more cells wide.
func _mole_lamps() -> void:
	var plots: Array = site.plots
	for i in plots.size() - 1:
		var end_x: int = _px(plots[i].x + plots[i].w)
		var next_x: int = _px(plots[i + 1].x)
		if next_x - end_x >= 2 * Balance.CELL:
			_lamp_post((end_x + next_x) / 2)


func _lamp_post(x: int) -> void:
	_bar(x - 1, h - 38, 3, 38, INK)
	_bar(x, h - 37, 1, 37, BEAM)
	_bar(x - 4, h - 44, 9, 8, INK)
	_bar(x - 3, h - 43, 7, 6, LAMP)
	_bar(x - 2, h - 42, 5, 3, LIGHT)
	_bar(x - 3, h - 2, 7, 2, BEAM)


func _round_window(cx: int, cy: int) -> void:
	_bar(cx - 5, cy - 7, 10, 14, INK)
	_bar(cx - 7, cy - 5, 14, 10, INK)
	_bar(cx - 4, cy - 6, 8, 12, LAMP)
	_bar(cx - 6, cy - 4, 12, 8, LAMP)
	_bar(cx - 4, cy - 6, 8, 4, LIGHT)
	_bar(cx - 1, cy - 6, 2, 12, BEAM)
	_bar(cx - 6, cy - 1, 12, 2, BEAM)


func _round_door(x: int, y: int, colour: Color) -> void:
	# 14 wide, 22 tall, arched top, from (x, y) down to the floor.
	_bar(x - 1, y + 3, 16, h - y - 3, INK)
	_bar(x + 2, y - 1, 10, 4, INK)
	_bar(x, y + 3, 14, h - y - 3, colour)
	_bar(x + 2, y, 10, 3, colour)
	_bar(x + 6, y, 2, h - y, colour.darkened(0.3))
	_bar(x + 10, y + 12, 2, 2, BRASS)


## A burrow cottage: shingled dome roof, round door, round window, chimney.
func _mole_house(x: int, w: int, v: int) -> void:
	var wall: Color = PLASTER[v]
	var roof: Color = SHINGLE[(v + 1) % SHINGLE.size()]
	var top := h - 38
	_box(x + 4, top, w - 8, h - top, wall)
	for post in [x + 4, x + w - 9]:
		_bar(post, top, 5, h - top, BEAM)
		_bar(post, top, 1, h - top, RIM)
	_bar(x + 4, top + 16, w - 8, 3, BEAM)
	# Dome roof: rows narrow towards the crown, tile lines every other row.
	for i in 10:
		var inset := int(pow(float(i) / 10.0, 2.0) * float(w) * 0.42)
		var y := top - i * 2 - 2
		_bar(x + inset - 1, y - 1, w - inset * 2 + 2, 3, INK)
		_bar(x + inset, y, w - inset * 2, 2, roof if i % 2 else roof.darkened(0.2))
	_bar(x, top - 2, w, 3, roof.lightened(0.15))
	# Chimney on the left or right shoulder.
	var cx := x + (10 if v % 2 else w - 16)
	_box(cx, top - 22, 6, 14, BEAM.darkened(0.2))
	_bar(cx - 1, top - 23, 8, 2, RIM)
	var door_x := x + (w - 14) / 2 + (8 if v >= 2 else -8)
	_round_door(door_x, h - 22, BEAM.lightened(0.1 * (v % 2)))
	var win_x := x + w - 16 if door_x < x + w / 2 else x + 16
	_round_window(win_x, top + 9)
	if v != 1:
		# Flower box under the window.
		_bar(win_x - 7, top + 18, 14, 3, BEAM)
		for f in 4:
			_bar(win_x - 6 + f * 4, top + 16, 2, 2, FLAGS[(f + v) % FLAGS.size()])


## Sawtooth-roofed works with a riveted shutter and a gear sign.
func _mole_workshop(x: int, w: int, v: int) -> void:
	var top := h - 46
	_box(x + 2, top, w - 4, h - top, Color("353142"))
	for k in range(top + 4, h - 2, 6):
		_bar(x + 3, k, w - 6, 1, Color("262334"))
	for post in [x + 2, x + w - 7]:
		_bar(post, top, 5, h - top, BEAM)
		_bar(post, top, 1, h - top, RIM)
	# Sawtooth roof.
	var teeth := 3
	var tw := (w - 4) / teeth
	for t in teeth:
		for i in 10:
			_bar(x + 2 + t * tw + i * tw / 10, top - i - 1, tw - i * tw / 10, 1, INK if i == 9 else METAL)
		_bar(x + 2 + t * tw, top - 10, 2, 10, EDGE)
	# Flue.
	_box(x + w - 18, top - 26, 8, 16, METAL)
	_bar(x + w - 19, top - 26, 10, 2, RIM)
	# Big lit window and the shutter.
	_box(x + 10, top + 8, 26, 14, LAMP)
	_bar(x + 10, top + 8, 26, 5, LIGHT)
	for m in [18, 27]:
		_bar(x + m, top + 8, 2, 14, BEAM)
	_box(x + w - 40, h - 30, 30, 30, METAL.darkened(0.42))
	for y in range(h - 28, h, 4):
		_bar(x + w - 39, y, 28, 1, METAL.darkened(0.2))
	# Gear sign.
	var gx := x + w / 2 + 2
	var gy := top + 4
	_bar(gx - 5, gy - 5, 10, 10, INK)
	_bar(gx - 4, gy - 4, 8, 8, TEAL if v % 2 else BRASS)
	_bar(gx - 1, gy - 1, 2, 2, INK)
	for d in [Vector2i(-6, -1), Vector2i(4, -1), Vector2i(-1, -6), Vector2i(-1, 4)]:
		_bar(gx + d.x, gy + d.y, 2, 2, TEAL if v % 2 else BRASS)


## Storehouse: striped awning, double doors, crates and sacks out front.
func _mole_store(x: int, w: int, v: int) -> void:
	var top := h - 40
	_box(x + 4, top, w - 8, h - top, PLASTER[(v + 2) % PLASTER.size()].darkened(0.1))
	_bar(x + 2, top - 6, w - 4, 6, INK)
	_bar(x + 3, top - 5, w - 6, 4, BEAM)
	# Awning.
	var stripe: Color = FLAGS[v]
	for s in range((w - 8) / 4):
		_bar(x + 4 + s * 4, top + 4, 4, 6, stripe if s % 2 == 0 else Color("efe2c0"))
	_bar(x + 4, top + 10, w - 8, 1, INK)
	# Double doors.
	_box(x + w / 2 - 10, h - 22, 20, 22, BEAM)
	_bar(x + w / 2 - 1, h - 22, 2, 22, INK)
	for d in [x + w / 2 - 6, x + w / 2 + 4]:
		_bar(d, h - 13, 2, 2, BRASS)
	# Crates and a sack.
	_box(x + 2, h - 10, 10, 10, LOG_LT)
	_bar(x + 2, h - 6, 10, 1, BEAM)
	_box(x + 4, h - 18, 7, 7, LOG_LT.darkened(0.1))
	_box(x + w - 11, h - 9, 9, 9, Color("c9b27a"))
	_bar(x + w - 8, h - 11, 3, 2, ROPE)


## Mushroom farm: raised beds, glowing caps and a trellis of bulbs.
func _mole_farm(x: int, w: int, v: int) -> void:
	# Trellis arch.
	_bar(x + 3, h - 50, 3, 50, BEAM)
	_bar(x + w - 6, h - 50, 3, 50, BEAM)
	_bar(x + 3, h - 52, w - 6, 3, BEAM)
	for b in range(x + 10, x + w - 8, 10):
		_bar(b, h - 49, 1, 4, INK)
		_bar(b - 1, h - 45, 3, 3, TEAL if (b / 10 + v) % 2 else LAMP)
	# Two raised beds with mushrooms of different sizes.
	for bed in 2:
		var bx := x + 6 + bed * (w - 12) / 2
		var bw := (w - 12) / 2 - 2
		var by := h - 10 - bed * 0
		_box(bx, by, bw, 10, BEAM)
		_bar(bx, by, bw, 2, RIM)
		for m in 3:
			var mx := bx + 3 + m * (bw - 6) / 2
			var tall := 5 + ((m + bed + v) * 3) % 7
			var cap: Color = CAP[(m + bed + v) % CAP.size()]
			_bar(mx, by - tall, 2, tall, STEM)
			_bar(mx - 3, by - tall - 3, 8, 3, cap)
			_bar(mx - 2, by - tall - 4, 6, 1, cap.lightened(0.25))
	# Watering can.
	_box(x + w / 2 - 3, h - 6, 6, 6, METAL)
	_bar(x + w / 2 + 3, h - 8, 4, 1, METAL)


## Two-storey tavern with a balcony and a hanging mug sign.
func _mole_tavern(x: int, w: int, v: int) -> void:
	var top := h - 62
	var mid := h - 30
	_box(x + 3, mid, w - 6, h - mid, STONE_DK.lerp(PLASTER[v], 0.4))
	for row in range(mid + 6, h, 6):
		_bar(x + 3, row, w - 6, 1, INK.lerp(STONE_DK, 0.5))
	_box(x + 5, top, w - 10, mid - top, PLASTER[v])
	for post in [x + 5, x + w / 2 - 2, x + w - 10]:
		_bar(post, top, 5, mid - top, BEAM)
	# Pitched roof.
	var roof: Color = SHINGLE[v]
	for i in 12:
		_bar(x + i * 3 - 1, top - i - 1, w - i * 6 + 2, 2, INK if i == 11 else roof.darkened(0.15 * (i % 2)))
	# Windows on both floors.
	for wx in [x + 14, x + w - 28]:
		_box(wx, top + 8, 14, 12, LAMP)
		_bar(wx, top + 8, 14, 4, LIGHT)
		_bar(wx + 6, top + 8, 2, 12, BEAM)
	_box(x + 12, mid + 8, 16, 10, LAMP)
	_bar(x + 12, mid + 8, 16, 3, LIGHT)
	# Balcony rail.
	_bar(x + 2, mid - 2, w - 4, 3, BEAM)
	for r in range(x + 4, x + w - 3, 5):
		_bar(r, mid - 8, 1, 6, BEAM)
	_bar(x + 2, mid - 9, w - 4, 2, RIM)
	# Door, barrels and the mug sign.
	_box(x + w - 26, h - 22, 14, 22, BEAM)
	_bar(x + w - 15, h - 12, 2, 2, BRASS)
	_box(x + w - 9, h - 10, 7, 10, LOG)
	_bar(x + w - 9, h - 6, 7, 1, IRON)
	_bar(x + w / 2 - 1, mid - 18, 1, 6, INK)
	_box(x + w / 2 - 7, mid - 13, 14, 10, BEAM)
	_bar(x + w / 2 - 3, mid - 11, 5, 6, BRASS)
	_bar(x + w / 2 + 2, mid - 10, 2, 3, BRASS)
	_bar(x + w / 2 - 3, mid - 12, 5, 2, LIGHT)


## Water tower and hand pump.
func _mole_pump(x: int, w: int, v: int) -> void:
	for leg in [x + 6, x + w - 9]:
		_bar(leg, h - 34, 3, 34, BEAM)
	_bar(x + 6, h - 20, w - 12, 2, BEAM)
	_box(x + 3, h - 56, w - 6, 22, METAL)
	for band in [h - 52, h - 44, h - 38]:
		_bar(x + 3, band, w - 6, 2, EDGE)
	_bar(x + 5, h - 60, w - 10, 4, METAL.darkened(0.3))
	# Pipe down to a trough with a valve wheel.
	_bar(x + w / 2 - 1, h - 34, 3, 26, EDGE)
	_box(x + w / 2 - 5, h - 26, 10, 10, INK)
	_bar(x + w / 2 - 4, h - 25, 8, 8, RIM if v % 2 else TEAL)
	_bar(x + w / 2 - 1, h - 25, 2, 8, INK)
	_box(x + 4, h - 7, w - 8, 7, BEAM)
	_bar(x + 5, h - 6, w - 10, 2, TEAL.darkened(0.3))


## Lattice lift tower with a cage and pulley.
func _mole_lift(x: int, w: int, v: int) -> void:
	var l := x + 6
	var r := x + w - 9
	for rail in [l, r]:
		_bar(rail, 0, 3, h, INK)
		_bar(rail + 1, 0, 1, h, METAL)
	for y in range(6, h - 4, 12):
		for i in 12:
			var t := float(i) / 11.0
			_bar(l + 2 + int(t * float(r - l - 2)), y + i, 2, 1, METAL)
	# Pulley at the top, cable, and the cage near the floor.
	_bar(x + w / 2 - 6, 0, 12, 8, INK)
	_bar(x + w / 2 - 5, 1, 10, 6, BRASS if v % 2 else EDGE)
	_bar(x + w / 2 - 1, 1, 2, 6, INK)
	_bar(x + w / 2, 8, 1, h - 30, INK)
	var cage_y := h - 24 - (v % 3) * 6
	_box(l + 2, cage_y, r - l - 2, 22, INK.lerp(METAL, 0.3))
	for b in range(l + 4, r, 4):
		_bar(b, cage_y, 1, 22, EDGE)
	_bar(l + 2, cage_y, r - l - 2, 2, BRASS)


# --- Lizardfolk -------------------------------------------------------------
func _lizard_backdrop(width: int) -> void:
	for vx in range(10, width, 17):
		var long := 6 + (vx * 13) % 16
		_bar(vx, 0, 2, long, MOSS.darkened(0.3))
		_bar(vx - 1, long, 4, 2, MOSS_LT)


func _stone_block(x: int, top: int, w: int, colour: Color) -> void:
	_box(x, top, w, h - top, colour)
	for row in range(top + 7, h, 8):
		_bar(x, row, w, 1, STONE_DK.darkened(0.35))
		var off := 0 if (row / 8) % 2 else 6
		for jx in range(x + off + 4, x + w, 12):
			_bar(jx, row - 7, 1, 7, STONE_DK.darkened(0.35))
	_bar(x, top, w, 2, STONE_LT)
	for mx in range(x + 1, x + w - 2, 5):
		var drip := 1 + (mx * 7) % 4
		_bar(mx, top + 2, 3, drip, MOSS)
		_bar(mx, top + 2, 3, 1, MOSS_LT)


func _brazier(x: int, floor_y: int) -> void:
	_bar(x - 6, floor_y - 9, 14, 5, INK)
	_bar(x - 5, floor_y - 8, 12, 3, STONE_DK)
	_bar(x - 1, floor_y - 4, 4, 4, INK)
	_bar(x - 3, floor_y - 16, 8, 7, EMBER)
	_bar(x - 1, floor_y - 19, 4, 6, FLAME)


## Three stepped tiers rising away from the entrance.
func _lizard_terrace(x: int, w: int, v: int, gate_left: bool) -> void:
	var step := 18 + (v % 2) * 4
	var tier_w := w / 3
	# Widest tier first; each higher tier is narrower on the entrance side.
	for i in 3:
		var tx := x + i * tier_w if gate_left else x
		_stone_block(tx, h - step * (i + 1), w - i * tier_w, STONE if i % 2 == 0 else STONE.darkened(0.12))
	var hx := x + (w - 14 if gate_left else 14)
	_brazier(hx, h - step * 3)


## Stone arch with a jade disc and an idol on a plinth.
func _lizard_shrine(x: int, w: int, v: int) -> void:
	var top := h - 70
	for px in [x + 4, x + w - 14]:
		_box(px, top, 10, h - top, STONE)
		_bar(px + 2, top, 2, h - top, STONE_LT)
		for gy in range(top + 10, h - 6, 12):
			_bar(px + 3, gy, 4, 4, JADE)
	_box(x + 1, top - 8, w - 2, 9, STONE_LT)
	_bar(x + 1, top - 1, w - 2, 2, STONE_DK)
	# Jade sun disc hanging in the arch.
	var cx := x + w / 2
	_bar(cx, top + 1, 1, 6, INK)
	for r in [9, 7, 4]:
		_bar(cx - r, top + 16 - r, r * 2, r * 2, INK if r == 9 else (JADE if r == 7 else FLAME))
	# Idol: a lizard head on a plinth, candles either side.
	_box(cx - 8, h - 10, 16, 10, STONE_DK)
	_box(cx - 5, h - 24, 10, 14, STONE if v % 2 else JADE.darkened(0.4))
	_bar(cx - 5, h - 24, 14, 5, STONE if v % 2 else JADE.darkened(0.4))
	_bar(cx + 2, h - 22, 2, 2, FLAME)
	for c in [cx - 13, cx + 11]:
		_bar(c, h - 6, 3, 6, EGG)
		_bar(c, h - 9, 3, 3, FLAME)


## Mud domes and a reed nest of speckled eggs under a heat lamp.
func _lizard_hatchery(x: int, w: int, v: int) -> void:
	for dome in 2:
		var dw := w / 2 + 4
		var dx := x + dome * (w - dw)
		var dh := 26 - dome * 6
		for i in dh:
			var t := float(i) / float(dh)
			var inset := int((1.0 - sqrt(1.0 - t * t)) * float(dw) * 0.5)
			_bar(dx + inset, h - i - 1, dw - inset * 2, 1, MUD if i % 5 else MUD_LT)
		_bar(dx + dw / 2 - 4, h - 10, 8, 10, INK)
	# Nest with eggs.
	var nx := x + w / 2 - 12
	_bar(nx, h - 5, 24, 5, ROPE.darkened(0.3))
	for e in 3:
		var ex := nx + 3 + e * 7
		_bar(ex, h - 12, 6, 8, INK)
		_bar(ex + 1, h - 11, 4, 7, EGG)
		_bar(ex + 2, h - 9, 1, 1, MOSS)
		_bar(ex + 3, h - 7, 1, 1, JADE if v % 2 else MOSS)
	# Heat lamp on a crooked pole.
	_bar(x + w - 6, h - 44, 2, 44, STONE_DK)
	_bar(x + w / 2, h - 44, w / 2 - 4, 2, STONE_DK)
	_bar(x + w / 2 - 4, h - 42, 8, 5, INK)
	_bar(x + w / 2 - 3, h - 41, 6, 3, EMBER)


## Basking stone: a glowing amber crystal over flat warm slabs.
func _lizard_sunstone(x: int, w: int, v: int) -> void:
	var cx := x + w / 2
	var glow: Color = LAMP if v % 2 else JADE
	var core: Color = FLAME if v % 2 else LIGHT
	# Pedestal.
	_box(cx - 9, h - 22, 18, 22, STONE_DK)
	_bar(cx - 11, h - 24, 22, 3, STONE_LT)
	# A tall crystal seated on the pedestal, widest a third of the way up.
	var tall := 30
	for i in tall:
		var t := float(i) / float(tall)
		var half := int(round(7.0 * (1.0 - absf(t - 0.65) / 0.65)))
		if half <= 0:
			continue
		var y := h - 24 - tall + i
		_bar(cx - half - 1, y, half * 2 + 2, 1, INK)
		_bar(cx - half, y, half * 2, 1, glow)
		_bar(cx - half, y, maxi(half - 2, 1), 1, core)
	# Rays.
	for d in [-1, 1]:
		for i in 3:
			_bar(cx + d * (13 + i * 4) - 1, h - 44 - i * 4, 2, 2, glow)
	# Flat basking slabs either side.
	for s in [x + 1, x + w - 13]:
		_box(s, h - 5, 12, 5, STONE)
		_bar(s, h - 5, 12, 1, STONE_LT)


## Carved totem pole of stacked heads with jade eyes.
func _lizard_totem(x: int, w: int, v: int) -> void:
	var cx := x + w / 2
	var top := h - 58 - (v % 2) * 10
	_box(cx - 6, top, 12, h - top, STONE)
	for y in range(top + 2, h - 6, 14):
		_bar(cx - 6, y + 10, 12, 2, STONE_DK)
		_bar(cx - 4, y + 3, 3, 3, JADE)
		_bar(cx + 1, y + 3, 3, 3, JADE)
		_bar(cx - 3, y + 8, 6, 1, INK)
	_bar(cx - 9, top - 3, 18, 4, STONE_LT)


# --- Raiders ----------------------------------------------------------------
func _raider_palisade(width: int) -> void:
	var x := 0
	var k := 0
	while x < width:
		var tall := 40 + (k * 11) % 14
		var top := h - tall
		_bar(x - 1, top, 11, tall, LOG_DK)
		_bar(x, top + 1, 9, tall - 1, LOG.darkened(0.15))
		_bar(x + 1, top + 1, 2, tall - 1, LOG)
		for t in 4:
			_bar(x + t, top - 4 + t, 9 - t * 2, 1, LOG_DK)
		x += 10
		k += 1
	for band in [h - 34, h - 14]:
		_bar(0, band, width, 2, ROPE.darkened(0.25))


func _raider_shack(x: int, w: int, v: int) -> void:
	var top := h - 40 - (v % 2) * 6
	_box(x + 2, top, w - 4, h - top, SCRAP_DK)
	for s in range(x + 2, x + w - 2, 4):
		_bar(s, top, 2, h - top, SCRAP if (s / 4) % 2 else SCRAP_DK)
	# Slanted corrugated roof.
	for i in 6:
		var y := top - 6 + i
		_bar(x - 2, y - (6 - i), w + 4, 1, RUST if i % 2 else RUST.darkened(0.25))
	_bar(x - 2, top - 7, w + 4, 1, INK)
	# Rusty patches and rivets.
	_box(x + 6, top + 6, 12, 9, RUST)
	_bar(x + 7, top + 7, 1, 1, INK)
	_bar(x + 16, top + 13, 1, 1, INK)
	# Rag curtain door and a lantern.
	_box(x + w - 22, h - 24, 14, 24, INK)
	_bar(x + w - 21, h - 23, 12, 20, RAG.darkened(0.25 * (v % 2)))
	for f in 3:
		_bar(x + w - 21 + f * 4, h - 3, 2, 3, RAG)
	_bar(x + 8, h - 26, 1, 4, INK)
	_bar(x + 6, h - 22, 5, 6, LAMP)
	_bar(x + 7, h - 21, 3, 3, LIGHT)


func _raider_tower(x: int, w: int, v: int) -> void:
	var deck := h - 50 - (v % 2) * 8
	for leg in [x + 4, x + w - 8]:
		_bar(leg, deck, 4, h - deck, LOG_DK)
		_bar(leg + 1, deck, 2, h - deck, LOG)
	for i in (h - deck) / 2:
		_bar(x + 6 + i * (w - 14) * 2 / (h - deck), deck + 4 + i * 2, 2, 2, LOG_DK)
	_box(x, deck - 4, w, 4, LOG_LT)
	# Hut on top with a rag flag.
	_box(x + 4, deck - 20, w - 8, 16, SCRAP)
	_bar(x + 8, deck - 16, w - 16, 5, INK)
	_bar(x + 2, deck - 22, w - 4, 2, RUST)
	_bar(x + w / 2, deck - 36, 2, 14, LOG_DK)
	_bar(x + w / 2 + 2, deck - 36, 12, 7, RAG)
	_bar(x + w / 2 + 10, deck - 29, 4, 2, RAG)
	# Ladder.
	for r in range(deck + 4, h, 6):
		_bar(x + w / 2 - 4, r, 8, 1, ROPE)


func _raider_loot(x: int, w: int, v: int) -> void:
	_box(x + 2, h - 12, 14, 12, LOG_LT)
	_bar(x + 2, h - 7, 14, 1, LOG_DK)
	_box(x + 8, h - 22, 11, 10, LOG_LT.darkened(0.15))
	_box(x + w - 16, h - 10, 14, 10, Color("8f7a52"))
	_bar(x + w - 12, h - 12, 4, 2, ROPE)
	# Scrap and a tarp over the top.
	_bar(x + 18, h - 16, 10, 3, IRON_LT)
	for i in 8:
		_bar(x + 4 + i * 2, h - 26 + absi(i - 4), w - 10 - i * 4, 1, RAG.darkened(0.35) if v % 2 else SCRAP_DK)
	# Coins catching the light.
	for c in 5:
		_bar(x + 6 + c * 7, h - 2 - (c % 2) * 2, 2, 2, GOLD)


func _raider_forge(x: int, w: int, v: int) -> void:
	# Beehive furnace of rough stone, narrowing to a chimney stub.
	var body := w - 16
	var bx := x + 2
	for i in 34:
		var inset := 0 if i < 20 else (i - 20) * 2 / 3 + (i - 20) / 3
		_bar(bx + inset - 1, h - i - 1, body - inset * 2 + 2, 1, INK)
		_bar(bx + inset, h - i - 1, body - inset * 2, 1, STONE_DK if (i / 6 + (inset % 2)) % 2 else STONE_DK.lightened(0.1))
	# Arched fire mouth.
	var mx := bx + body / 2 - 9
	_bar(mx - 1, h - 18, 20, 18, INK)
	_bar(mx + 2, h - 21, 14, 3, INK)
	_bar(mx + 1, h - 17, 16, 17, EMBER.darkened(0.25))
	_bar(mx + 3, h - 20, 12, 3, EMBER.darkened(0.25))
	_bar(mx + 3, h - 12, 12, 12, EMBER)
	_bar(mx + 6, h - 9, 6, 9, FLAME)
	# Chimney from the crown to the ceiling, banded with rust.
	var cx := bx + body / 2 - 3
	_bar(cx, 0, 6, h - 33, IRON)
	_bar(cx + 1, 0, 2, h - 33, IRON_LT)
	for band in range(8, h - 36, 14):
		_bar(cx - 1, band, 8, 2, RUST)
	# Anvil with a horn, and a quench bucket.
	var ax := x + w - 13
	_bar(ax, h - 12, 12, 3, IRON)
	_bar(ax - 3, h - 11, 3, 2, IRON)
	_bar(ax + 3, h - 9, 6, 9, IRON)
	_bar(ax, h - 12, 12, 1, IRON_LT if v % 2 else EMBER)
	_box(x + w - 6, h - 6, 5, 6, LOG)


## Raider jail bay. Without a captive the door hangs open. With one (chunk G)
## only the cage is drawn here: Rescues draws the bars, the padlocked door
## and, once you break the lock, the door swung open, in front of the captive.
func _raider_jail(x0: int, jw: int) -> void:
	var cell := _extra("jail")
	if cell != null:
		draw_texture(cell, Vector2(x0, h - cell.get_height()))
		if not captive:
			jail_bars(self, x0, jw, h, site.mouth.x < site.rect.position.x, true)
		return
	var top := h - 58
	_bar(x0, top - 3, jw, 4, IRON)
	_bar(x0, top - 3, jw, 1, IRON_LT)
	_bar(x0 + 2, top + 1, jw - 4, h - top - 1, INK.lerp(LOG_DK, 0.35))
	for sx in range(x0 + 4, x0 + jw - 4, 3):
		_bar(sx, h - 3 - (sx % 2), 2, 3, ROPE.darkened(0.2))
	_bar(x0, top, 3, h - top, IRON)
	_bar(x0 + jw - 3, top, 3, h - top, IRON)
	_bar(x0, top + 20, jw, 3, IRON)
	if captive:
		return
	var door_left: bool = site.mouth.x < site.rect.position.x
	jail_bars(self, x0, jw, h, door_left, true)


## Bars of a jail bay (shared with Rescues' door). `open`: the camp-side half
## is a door swung back towards the camp; otherwise it is shut.
static func jail_bars(c: CanvasItem, x0: int, jw: int, h: int, door_left: bool, open: bool) -> void:
	var top := h - 58
	var fixed_from := x0 + jw / 2 if door_left else x0
	for bx in range(fixed_from, fixed_from + jw / 2, 7):
		c.draw_rect(Rect2(bx, top, 2, h - top), IRON)
		c.draw_rect(Rect2(bx, top, 1, h - top), IRON_LT)
	if open:
		var dx := x0 - 10 if door_left else x0 + jw + 1
		c.draw_rect(Rect2(dx, top + 4, 9, h - top - 6), INK)
		for bx in [dx + 1, dx + 6]:
			c.draw_rect(Rect2(bx, top + 5, 2, h - top - 8), IRON_LT)
		c.draw_rect(Rect2(dx, top + 22, 9, 2), IRON_LT)
		return
	var door_from := x0 if door_left else x0 + jw / 2
	for bx in range(door_from + 3, door_from + jw / 2, 7):
		c.draw_rect(Rect2(bx, top, 2, h - top), IRON)
		c.draw_rect(Rect2(bx, top, 1, h - top), IRON_LT)
	# Hinged frame and a padlock on the camp side.
	var edge := door_from + 1 if door_left else door_from + jw / 2 - 3
	c.draw_rect(Rect2(edge, top, 2, h - top), IRON_LT)
	var lx := edge - 3
	var ly := h - 36
	c.draw_rect(Rect2(lx + 1, ly - 5, 6, 6), INK)
	c.draw_rect(Rect2(lx + 2, ly - 4, 4, 5), GOLD.darkened(0.35))
	c.draw_rect(Rect2(lx + 3, ly - 3, 2, 4), INK)
	c.draw_rect(Rect2(lx - 1, ly, 10, 10), INK)
	c.draw_rect(Rect2(lx, ly + 1, 8, 8), GOLD)
	c.draw_rect(Rect2(lx, ly + 1, 8, 2), GOLD.lightened(0.35))
	c.draw_rect(Rect2(lx + 3, ly + 4, 2, 3), INK)


# --- Entrances --------------------------------------------------------------
func _gate(x: int, gate_left: bool) -> void:
	var gw := Balance.SETTLEMENT_GATE_W * Balance.CELL
	var art := _extra("gate_" + faction)
	if art != null:
		var dest := Rect2(x, h - art.get_height(), art.get_width(), art.get_height())
		if gate_left:         # the art is drawn for an entrance on the right
			dest = Rect2(dest.end.x, dest.position.y, -art.get_width(), art.get_height())
		draw_texture_rect(art, dest, false)
		return
	var post := x + (gw - 6 if gate_left else 2)
	match faction:
		"molefolk":
			# Signpost with a paw.
			_bar(post, h - 34, 3, 34, BEAM)
			_box(post - 8, h - 34, 18, 10, BEAM.lightened(0.1))
			_bar(post - 3, h - 30, 5, 4, BRASS)
			for dx in [-5, -1, 3]:
				_bar(post + dx, h - 33, 2, 2, BRASS)
		"lizardfolk":
			for px in [x + 4, x + gw - 12]:
				_box(px, 8, 8, h - 8, STONE)
				_bar(px + 2, 8, 2, h - 8, STONE_LT)
				_bar(px - 2, 6, 12, 4, STONE_LT)
				for gy in range(18, h - 8, 14):
					_bar(px + 2, gy, 4, 4, JADE)
		"raiders":
			for px in [x + 2, x + gw - 7]:
				_bar(px, 4, 5, h - 4, LOG_DK)
				_bar(px + 1, 4, 2, h - 4, LOG)
			_box(x + 7, 10, gw - 14, 16, RAG)
			for t in 6:
				_bar(x + 10 + t, 13 + t, 2, 2, ROPE)
				_bar(x + gw - 12 - t, 13 + t, 2, 2, ROPE)
