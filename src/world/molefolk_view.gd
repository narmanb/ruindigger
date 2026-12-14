extends "res://src/world/workshop.gd"
## The warm workshop, lived in: bunting, a paw sign and mushroom planters.
const PAW := Color("e7c27a")
const FLAGS := [Color("d9703a"), Color("e8c45a"), Color("6fb5a5"), Color("c45a7a")]
const CAP := Color("c4513a")
const STEM := Color("efe2c0")


func _init(s: Dictionary) -> void:
	super(s)
	if s.mouth.x >= s.rect.end.x:
		scale.x = -1.0
		position.x += s.rect.size.x * Balance.CELL


func _draw() -> void:
	super()
	# Bunting strung between the flues.
	for i in 22:
		var x := 36 + i * 5
		var sag := int(6.0 * sin(PI * float(i) / 21.0))
		_bar(x, 20 + sag, 5, 1, BEAM)
		if i % 2 == 0:
			var c: Color = FLAGS[(i / 2) % FLAGS.size()]
			_bar(x + 1, 21 + sag, 3, 3, c)
			_bar(x + 2, 24 + sag, 1, 2, c)
	# Paw-print shingle above the shutter.
	_bar(88, 40, 16, 8, INK)
	_bar(89, 41, 14, 6, BEAM)
	_bar(94, 43, 4, 3, PAW)
	for dx in [91, 95, 99]:
		_bar(dx, 41, 2, 2, PAW)
	# Mushroom planters by the doors.
	for x in [56, 122]:
		_bar(x, 74, 10, 6, INK)
		_bar(x + 1, 75, 8, 5, BEAM)
		_bar(x + 3, 69, 2, 5, STEM)
		_bar(x + 1, 66, 6, 3, CAP)
		_bar(x + 6, 71, 2, 3, STEM)
		_bar(x + 5, 69, 4, 2, CAP)
