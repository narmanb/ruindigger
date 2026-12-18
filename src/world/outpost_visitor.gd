class_name OutpostVisitor
extends Node2D
## A molefolk you freed from a raider jail, back at the outpost yard to say
## thank you (Progress.visitors). Waves until you talk to it, hands over its
## gift, then walks off to the right and is gone. Never comes back.

const HELLO := ["Digger! Over here!", "You got me out!", "Remember me?"]
const BYE := ["Safe digging!", "We won't forget!", "Mind the raiders!"]

var look := 0
var spr: Sprite2D
var bubble: Label
var anim := 0.0
var leaving := false
var call_t := 1.0
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = look
	spr = Sprite2D.new()
	spr.texture = load("res://assets/gen/molefolk.png")
	spr.hframes = Molefolk.FRAMES
	spr.vframes = 4
	spr.centered = false
	add_child(spr)
	bubble = Label.new()
	bubble.add_theme_font_size_override("font_size", 8)
	bubble.add_theme_color_override("font_color", Color("fff0ab"))
	bubble.add_theme_color_override("font_outline_color", Color("161624"))
	bubble.add_theme_constant_override("outline_size", 3)
	bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bubble.size = Vector2(110, 12)
	bubble.position = Vector2(-55, -46)
	bubble.hide()
	add_child(bubble)
	_draw_frame()


func say(text: String) -> void:
	bubble.text = text
	bubble.show()


## The player talked to it: says goodbye and leaves.
func thank() -> void:
	leaving = true
	say(BYE[rng.randi_range(0, BYE.size() - 1)])


func _process(delta: float) -> void:
	anim += delta
	if leaving:
		position.x += Balance.RESCUE_WALK_SPEED * delta
		modulate.a = clampf(modulate.a - delta * 0.35, 0.0, 1.0)
		if modulate.a <= 0.0:
			queue_free()
	else:
		call_t -= delta
		if call_t <= 0.0:
			call_t = 6.0
			say(HELLO[rng.randi_range(0, HELLO.size() - 1)])
		elif call_t < 4.0:
			bubble.hide()
	_draw_frame()


func _draw_frame() -> void:
	var col := Molefolk.F_IDLE + int(anim * 6.0) % 8
	if leaving:
		col = Molefolk.F_WALK + int(anim * 10.0) % 8
	elif bubble.visible and int(anim * 3.0) % 2 == 0:
		col = Molefolk.F_WAVE
	var facing := 1 if leaving else -1
	spr.frame = (look % 3) * Molefolk.FRAMES + col
	spr.flip_h = facing < 0
	spr.position = Vector2(-Molefolk.SPR_CX if facing > 0 else -(Molefolk.SPR_W - 1 - Molefolk.SPR_CX), -Molefolk.SPR_H + Balance.GROUND_SINK)
