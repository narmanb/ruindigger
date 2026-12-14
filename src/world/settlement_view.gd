extends Node2D
## Background art for one settlement. Cached draw calls only: no colliders,
## no per-frame work. Collision, drilling and water use TerrainGrid as usual.
## Local space is the clear part of the room (floor at y = height), with the
## inner end on the right; rooms entered from the right are mirrored.
const Workshop := preload("res://src/world/workshop.gd")
const Molefolk := preload("res://src/world/molefolk_view.gd")

const INK := Color("161624")
# Lizardfolk: fitted sandstone, moss and jade glyphs.
const STONE := Color("7a7158")
const STONE_DK := Color("4a4536")
const STONE_LT := Color("b3a57a")
const MOSS := Color("5e8a3a")
const MOSS_LT := Color("a6cf5c")
const JADE := Color("4fd1a0")
const EMBER := Color("ff8a3a")
const FLAME := Color("ffe08a")
# Raiders: raw logs, scrap plates, rope and red rags.
const LOG := Color("6a4a2e")
const LOG_DK := Color("3b2819")
const LOG_LT := Color("9a7048")
const SCRAP := Color("6d6f73")
const RUST := Color("9c4a24")
const RAG := Color("b3322c")
const ROPE := Color("c9a66b")
const IRON := Color("3d4450")
const IRON_LT := Color("8a95a6")

var site: Dictionary
var w := 0
var h := 0


static func make(s: Dictionary) -> Node2D:
	match Settlements.faction(s):
		"molefolk":
			return Molefolk.new(s)
		"lizardfolk", "raiders":
			return new(s)
	return Workshop.new(s)


func _init(s: Dictionary) -> void:
	site = s
	var room: Rect2i = s.rect
	w = room.size.x * Balance.CELL
	h = (room.size.y - 2) * Balance.CELL
	position = Vector2(room.position + Vector2i.DOWN) * Balance.CELL
	if s.mouth.x >= room.end.x:
		scale.x = -1.0
		position.x += w
	z_index = -8
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unlit


func _bar(x: float, y: float, bw: float, bh: float, colour: Color) -> void:
	draw_rect(Rect2(x, y, bw, bh), colour)


func _draw() -> void:
	if Settlements.faction(site) == "lizardfolk":
		_terraces()
	else:
		_stockade()


# --- Lizardfolk: three stepped terraces rising away from the entrance --------
func _terraces() -> void:
	var step := 22
	for i in 3:
		var x0 := 40 + i * 52
		var top := h - step * (i + 1)
		_bar(x0 - 2, top - 2, w - x0 + 2, h - top + 2, INK)
		_bar(x0, top, w - x0, h - top, STONE_DK if i % 2 else STONE)
		# Fitted blocks: mortar rows every 8 px, staggered joints.
		for row in range(top + 7, h, 8):
			_bar(x0, row, w - x0, 1, STONE_DK.darkened(0.35))
			var off := 0 if (row / 8) % 2 else 12
			for jx in range(x0 + off, w, 24):
				_bar(jx, row - 7, 1, 7, STONE_DK.darkened(0.35))
		_bar(x0, top, w - x0, 2, STONE_LT)
		# Moss lip with short drips.
		for mx in range(x0 + 2, w - 2, 5):
			var drip := 2 + (mx * 7 + i * 3) % 5
			_bar(mx, top + 2, 3, drip, MOSS)
			_bar(mx, top + 2, 3, 1, MOSS_LT)
		_brazier(x0 + 14, top)
	# Carved pillars framing the threshold.
	for px in [6, 26]:
		_bar(px - 1, 6, 12, h - 6, INK)
		_bar(px, 8, 10, h - 8, STONE)
		_bar(px + 2, 8, 2, h - 8, STONE_LT)
		_bar(px - 3, 4, 16, 6, STONE_LT)
		_bar(px - 3, 9, 16, 2, STONE_DK)
		for gy in range(18, h - 8, 14):
			_bar(px + 3, gy, 4, 4, JADE)
	# Sun-serpent disc on the highest wall.
	var cx := w - 40
	var cy := h - step * 3 - 18
	for r in [14, 11, 8]:
		_bar(cx - r, cy - r, r * 2, r * 2, INK if r == 14 else (JADE if r == 11 else STONE_DK))
	for k in 6:
		_bar(cx - 6 + k * 2, cy - 2 + (k % 2) * 3, 2, 2, FLAME)
	# Hanging roots from the ceiling.
	for vx in range(48, w, 19):
		var long := 6 + (vx * 13) % 14
		_bar(vx, 0, 2, long, MOSS.darkened(0.3))
		_bar(vx - 1, long, 4, 2, MOSS_LT)


func _brazier(x: int, floor_y: int) -> void:
	_bar(x - 6, floor_y - 9, 14, 5, INK)
	_bar(x - 5, floor_y - 8, 12, 3, STONE_DK)
	_bar(x - 1, floor_y - 4, 4, 4, INK)
	_bar(x - 3, floor_y - 16, 8, 7, EMBER)
	_bar(x - 1, floor_y - 19, 4, 6, FLAME)


# --- Raiders: sharpened log wall, scrap patches and the empty jail bay -------
func _stockade() -> void:
	var jail_w := Balance.SETTLEMENT_JAIL_W * Balance.CELL
	var wall_end := w - jail_w - 4
	var x := 2
	var k := 0
	while x < wall_end:
		var tall := 52 + (k * 11) % 14
		var top := h - tall
		_bar(x - 1, top, 11, tall, LOG_DK)
		_bar(x, top + 1, 9, tall - 1, LOG)
		_bar(x + 1, top + 1, 2, tall - 1, LOG_LT)
		# Sharpened point.
		for t in 4:
			_bar(x + t, top - 4 + t, 9 - t * 2, 1, LOG_DK)
		x += 10
		k += 1
	# Lashing bands.
	for band in [h - 44, h - 18]:
		_bar(2, band, wall_end - 2, 3, ROPE)
		_bar(2, band + 2, wall_end - 2, 1, LOG_DK)
	# Scrap plates nailed over gaps.
	for p in [[22, h - 40, 26, 16], [74, h - 34, 20, 22], [130, h - 46, 30, 14]]:
		if p[0] + p[2] > wall_end:
			continue
		_bar(p[0] - 1, p[1] - 1, p[2] + 2, p[3] + 2, INK)
		_bar(p[0], p[1], p[2], p[3], SCRAP if p[0] % 3 else RUST)
		_bar(p[0], p[1], p[2], 2, IRON_LT)
		for nx in [p[0] + 2, p[0] + p[2] - 4]:
			_bar(nx, p[1] + 3, 2, 2, INK)
	# Ragged banners on two poles, crossed picks stitched on.
	for bx in [44, 108]:
		if bx > wall_end - 10:
			continue
		_bar(bx, 4, 3, h - 4, LOG_DK)
		_bar(bx + 3, 8, 18, 22, INK)
		_bar(bx + 3, 9, 17, 20, RAG)
		for t in 3:
			_bar(bx + 4 + t * 6, 29, 3, 3 + t % 2 * 3, RAG)
		for t in 8:
			_bar(bx + 7 + t, 12 + t, 2, 2, ROPE)
			_bar(bx + 15 - t, 12 + t, 2, 2, ROPE)
	# Fire barrel by the gate.
	_bar(14, h - 18, 14, 18, INK)
	_bar(15, h - 17, 12, 17, RUST)
	_bar(15, h - 12, 12, 2, IRON)
	_bar(17, h - 26, 8, 8, EMBER)
	_bar(19, h - 29, 4, 6, FLAME)
	# Crates.
	for c in [[60, 14], [74, 10]]:
		var cx: int = c[0]
		var s: int = c[1]
		if cx + s > wall_end:
			continue
		_bar(cx, h - s, s, s, LOG_DK)
		_bar(cx + 1, h - s + 1, s - 2, s - 2, LOG_LT)
		_bar(cx + 1, h - s / 2, s - 2, 1, LOG_DK)
	_jail(w - jail_w, jail_w)


## Reserved for chunk G. Empty, door hanging open: nothing to rescue yet.
func _jail(x0: int, jw: int) -> void:
	var top := h - 58
	_bar(x0, top - 3, jw, 4, IRON)
	_bar(x0, top - 3, jw, 1, IRON_LT)
	_bar(x0 + 2, top + 1, jw - 4, h - top - 1, INK.lerp(LOG_DK, 0.35))
	# Straw on the floor.
	for sx in range(x0 + 4, x0 + jw - 4, 3):
		_bar(sx, h - 3 - (sx % 2), 2, 3, ROPE.darkened(0.2))
	# Fixed bars on the inner half; the door half stands open.
	for bx in range(x0 + jw / 2, x0 + jw, 7):
		_bar(bx, top, 2, h - top, IRON)
		_bar(bx, top, 1, h - top, IRON_LT)
	_bar(x0, top, 3, h - top, IRON)
	_bar(x0, top + 20, jw, 3, IRON)
	# The open door, swung back against the wall.
	_bar(x0 - 10, top + 4, 9, h - top - 6, INK)
	for bx in [x0 - 9, x0 - 4]:
		_bar(bx, top + 5, 2, h - top - 8, IRON_LT)
	_bar(x0 - 10, top + 22, 9, 2, IRON_LT)
