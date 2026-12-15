class_name ZoneKeepsake
extends Node2D
## A small glowing zone souvenir, recovered with the normal USE interaction.

var mine: Node
var id := 0
var used := false
var _time := 0.0
var _glow: Sprite2D


func _ready() -> void:
	var color := Color(Balance.KEEPSAKES[id]["color"])
	_glow = Sprite2D.new()
	_glow.texture = load("res://assets/gen/glow.png")
	_glow.modulate = Color(color, 0.5)
	_glow.scale = Vector2(0.35, 0.35)
	add_child(_glow)
	var light := PointLight2D.new()
	light.texture = load("res://assets/gen/light.png")
	light.color = color
	light.energy = 0.6
	light.range_item_cull_mask = 1     # lights the cave around it, not its own sprite
	light.texture_scale = 0.25
	add_child(light)
	var spr := Sprite2D.new()           # keepsakes.png: one frame per Balance.KEEPSAKES entry
	spr.texture = load("res://assets/gen/objects/keepsakes.png")
	spr.hframes = 6
	spr.frame = clampi(id, 0, 5)
	spr.light_mask = 2
	var own := PointLight2D.new()       # a soft light on the item itself (layer 2 only)
	own.texture = light.texture
	own.color = color
	own.energy = Balance.KEEPSAKE_SELF_LIGHT
	own.texture_scale = 0.12
	own.range_item_cull_mask = 2
	add_child(own)
	add_child(spr)


func _process(delta: float) -> void:
	_time += delta
	_glow.modulate.a = 0.45 + 0.1 * sin(_time * 3.0)


func _draw() -> void:
	draw_line(Vector2(-7, 7), Vector2(7, 7), Color("6e617b"), 2)


func take() -> void:
	if used or mine.ending:
		return
	used = true
	var finds: Array = Game.run["finds"]
	if not finds.has(id):
		finds.append(id)
		Audio.play("pickup", -3.0)
		mine.toast("RECOVERED: %s - extract to bank %d CR" % [Balance.KEEPSAKES[id]["name"], Balance.KEEPSAKES[id]["value"]])
		mine.hud.pulse_cargo()
	mine.keepsakes.erase(self)
	hide()
	queue_free()
