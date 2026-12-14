extends Node2D
## One cached background drawing, 192 x 80 world pixels. No extra colliders.
const INK := Color("161624")
const WALL := Color("353142")
const BEAM := Color("654536")
const RIM := Color("bc7950")
const METAL := Color("47616c")
const EDGE := Color("81a4a0")
const LIGHT := Color("fff0ab")
const LAMP := Color("ffad46")
const TEAL := Color("59d7c9")


func _init(site: Dictionary) -> void:
	position = Vector2(site.rect.position + Vector2i.DOWN) * Balance.CELL
	z_index = -8
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unlit


func _bar(x: int, y: int, w: int, h: int, colour: Color) -> void:
	draw_rect(Rect2(x, y, w, h), colour)


func _window(x: int, y: int) -> void:
	_bar(x - 2, y - 2, 22, 17, INK)
	_bar(x, y, 18, 12, Color("cd662e"))
	_bar(x, y, 18, 8, LAMP)
	_bar(x, y, 18, 3, LIGHT)
	_bar(x, y + 5, 18, 1, BEAM)
	for i in [5, 12]:
		_bar(x + i, y, 2, 12, BEAM)
	_bar(x - 3, y + 13, 24, 2, RIM)


func _bay(x: int, y: int, w: int) -> void:
	_bar(x, y, w, 80 - y, INK)
	_bar(x + 3, y, w - 6, 78 - y, WALL)
	for k in range(y + 4, 77, 6):
		_bar(x + 3, k, w - 6, 1, Color("262334"))
	for k in [x + 2, x + w - 7]:
		_bar(k, y, 5, 80 - y, BEAM)
		_bar(k, y, 1, 80 - y, RIM)
		for j in [y + 8, 71]:
			_bar(k - 1, j, 7, 6, METAL)
			_bar(k, j + 1, 2, 2, EDGE)
	for i in 5:
		var u := x - 3 + i * 2
		var v := y + 2 - 3 * i
		_bar(u, v, w + 6 - i * 4, 5, INK)
		_bar(u + 1, v, w + 4 - i * 4, 3, METAL)
		for j in range(u + 3 + i % 2 * 4, u + w - 4 * i, 9):
			_bar(j, v, 2, 2, WALL)
	_bar(x + 5, y - 11, w - 10, 2, EDGE)
	_bar(x - 3, y + 3, w + 6, 2, RIM)


func _draw() -> void:
	# Twin flues, suspended cable and a sawtooth roofline.
	for x in [27, 151, 164]:
		_bar(x, 3, 8, 41, INK)
		_bar(x + 2, 3, 4, 41, METAL)
		for y in [4, 14, 24]:
			_bar(x - 1, y, 10, 3, BEAM)
			_bar(x - 1, y, 10, 1, RIM)
	for x in 192:
		var t := (x % 64 - 32) / 32.0
		_bar(x, int(17 - 14 * t * t), 1, 2, INK)
	_bay(4, 37, 62)
	_bay(126, 38, 62)
	_bay(61, 23, 70)
	for x in [14, 38, 136, 160]:
		_window(x, 47)
	_window(87, 31)
	# Riveted shutter with a diamond maker's mark.
	_bar(78, 49, 36, 31, INK)
	for y in range(52, 80, 4):
		_bar(81, y, 30, 3, METAL.darkened(0.42))
	for i in 7:
		_bar(96 - i, 56 + i, 2, 2, TEAL)
		_bar(96 + i, 56 + i, 2, 2, TEAL)
		_bar(96 - i, 68 - i, 2, 2, TEAL)
		_bar(96 + i, 68 - i, 2, 2, TEAL)
	for x in [73, 119]:
		_bar(x - 1, 28, 2, 13, INK)
		_bar(x - 4, 40, 8, 12, INK)
		_bar(x - 3, 42, 6, 8, LAMP)
		_bar(x - 2, 43, 4, 5, LIGHT)
	for x in [12, 27, 159]:
		_bar(x, 67, 16, 13, INK)
		_bar(x + 1, 68, 14, 11, BEAM)
		_bar(x + 1, 68, 14, 1, RIM)
		for i in 11:
			_bar(x + i + 2, 78 - i, 2, 1, RIM)
