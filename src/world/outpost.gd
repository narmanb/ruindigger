extends Node2D
## Surface outpost hub: walk between the upgrade terminal, contract board,
## supply locker and the lift headframe. Reuses the real player + terrain.

const C := 16
const GW := 108            # the factory is the first 52 cells, then the yard and the lift
const GH := 24
const GROUND := 17
const BLD_W := 52          # building width in cells (walls included)
const SLAB_ROW := 6        # ceiling slab; the free interior is the 10 rows below it
const DOOR_COL := 50       # the doorway is cols 50-51, the 4 rows above the floor
const EXTERIOR_TINT := Color(0.92, 0.78, 0.72)
const INTERIOR_TINT := Color(0.8, 0.72, 0.76)
const LIFT_CELL := 78      # the lift sits well clear of the right edge so it can be centred on screen

var grid: TerrainGrid
var view: TerrainView
var player: Player
var fx: Fx
var camera: Camera2D
var glow_root: Node2D
var hud: CanvasLayer
var ui_root: Control
var prompt: Label
var credits_label: Label
var toast_label: Label
var hints: HintStrip
var _toast_t := 0.0
var cm: CanvasModulate
var interior: Node2D        # everything seen from inside the building
var facade: Node2D          # the building's front, seen from the yard
var shade: Node2D           # darkness around the building while you are inside
var inside := 1.0           # 1 inside the factory, 0 in the yard; eases through the doorway
var _glow_in: Array = []
var _glow_out: Array = []
var stations: Array = []   # {name, x, label}
var panel: Control
var touch: TouchControls
var lifts: Array = []
var relic = null
var enemies: Array = []
var ending := false
var visitor: OutpostVisitor   # a freed captive come to say thanks (Progress.visitors)
var _dust_t := 0.0


func _ready() -> void:
	Game.run = {"charges": 0, "cargo": {}}
	Audio.music("amb_outpost")
	_build()
	if not Progress.tutorial_done:
		toast("Welcome, digger. Head out the door on the right to the LIFT.")


func _build() -> void:
	# sky + skyline parallax (the yard)
	var sky := Sprite2D.new()
	sky.texture = load("res://assets/gen/outpost_sky.png")
	sky.centered = false
	var sky_p := Parallax2D.new()
	sky_p.scroll_scale = Vector2(0.05, 0.0)
	sky_p.repeat_size = Vector2(640, 0)
	sky_p.repeat_times = 3
	sky_p.z_index = -60
	sky_p.add_child(sky)
	add_child(sky_p)
	for layer in [["outpost_far.png", 0.2, 100.0], ["outpost_mid.png", 0.45, 150.0]]:
		var p := Parallax2D.new()
		p.scroll_scale = Vector2(layer[1], 0.0)
		p.repeat_size = Vector2(640, 0)
		p.repeat_times = 3
		p.z_index = -55
		var s := Sprite2D.new()
		s.texture = load("res://assets/gen/" + layer[0])
		s.centered = false
		s.position = Vector2(0, layer[2])
		p.add_child(s)
		add_child(p)
	cm = CanvasModulate.new()
	cm.color = EXTERIOR_TINT
	add_child(cm)
	var gl := CanvasLayer.new()
	gl.layer = 1
	gl.follow_viewport_enabled = true
	add_child(gl)
	glow_root = Node2D.new()
	gl.add_child(glow_root)
	grid = TerrainGrid.new(GW, GH)
	for y in GH:
		for x in GW:
			var m := Cell.AIR
			if y >= GROUND or x == 0 or x == GW - 1:
				m = Cell.SOFT if y < GROUND + 3 else Cell.HARD
			if y >= GH - 1:
				m = Cell.BEDROCK
			grid.put(x, y, m)
			grid.set_flag(x, y, Cell.F_PROTECTED)
	# the building: a ceiling slab, a thick left wall and a thick right wall with the doorway
	for x in BLD_W:
		grid.put(x, SLAB_ROW, Cell.HARD)
	for y in range(SLAB_ROW, GROUND):
		for x in [0, 1]:
			grid.put(x, y, Cell.HARD)
		for x in [DOOR_COL, DOOR_COL + 1]:
			grid.put(x, y, Cell.HARD if y < GROUND - 4 else Cell.AIR)
	# the lift shaft: a dug pit with a hard floor
	var lc := LIFT_CELL
	for x in range(lc - 3, lc + 3):
		grid.put(x, GROUND, Cell.AIR)
		grid.put(x, GROUND + 1, Cell.AIR)
		grid.set_flag(x, GROUND, Cell.F_DUG)
		grid.set_flag(x, GROUND + 1, Cell.F_DUG)
		grid.put(x, GROUND + 2, Cell.HARD)
	view = TerrainView.new()
	# the building draws its own walls and floor; the terrain only collides there
	view.hide_rect = Rect2i(0, 0, BLD_W, GROUND + 3)
	add_child(view)
	view.setup(grid, glow_root)
	fx = Fx.new()
	add_child(fx)
	fx.setup(glow_root)
	_build_building()
	_build_yard(lc)
	var tp := [["UPGRADES", 17.0], ["CONTRACTS", 25.0], ["DEMO", 31.5], ["MISSIONS", 9.0]]
	for e: Array in tp:
		_terminal(Vector2(float(e[1]) * C, GROUND * C), String(e[0]))
	stations = [
		{"name": "missions", "x": 9.0 * C, "label": "MISSIONS"},
		{"name": "upgrades", "x": 17.0 * C, "label": "UPGRADE TERMINAL"},
		{"name": "contracts", "x": 25.0 * C, "label": "CONTRACT BOARD"},
		{"name": "demolitions", "x": 31.5 * C, "label": "DEMOLITIONS"},
		{"name": "supply", "x": 38.0 * C, "label": "SUPPLY LOCKER"},
		{"name": "lift", "x": float(lc) * C, "label": "DESCEND"},
	]
	_spawn_visitor()
	player = Player.new()
	player.mine = self
	player.grid = grid
	player.position = Vector2(4.5 * C, GROUND * C - Player.HALF.y - 1)
	player.z_index = 2          # above the shade, so the doorway never dims the digger
	add_child(player)
	player.setup_stats()
	player.lamp.energy = 0.6
	camera = Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.limit_left = 0
	camera.limit_right = (GW - 1) * C
	camera.limit_bottom = GH * C - 8
	add_child(camera)
	_set_inside(1.0)
	_build_ui()


const VISITOR_X := 62.5    # cells: in the yard, just past the door clutter


func _spawn_visitor() -> void:
	var v := Progress.visitor_here()
	if v.is_empty():
		return
	visitor = OutpostVisitor.new()
	visitor.look = int(v["look"])
	visitor.position = Vector2(VISITOR_X * C, GROUND * C)
	visitor.z_index = 1
	add_child(visitor)
	stations.append({"name": "visitor", "x": VISITOR_X * C, "label": "TALK"})


func _greet_visitor() -> void:
	var gift := Progress.greet_visitor()
	for s: Dictionary in stations:
		if s["name"] == "visitor":
			stations.erase(s)
			break
	if visitor and is_instance_valid(visitor):
		visitor.thank()
	if gift.has("credits"):
		toast("A MOLE YOU FREED - they brought you %d CR" % int(gift["credits"]))
	elif not gift.is_empty():
		toast("A MOLE YOU FREED - they brought you %d %sS" % [int(gift["units"]), String(Balance.EXPLOSIVES[gift["kind"]]["name"])])
	Audio.play("lift_ding", -4.0)


## A prop standing on the floor: p.x is its centre, the bottom sinks into the
## ground a few pixels like the digger does, so nothing hovers.
func _build_building() -> void:
	var bw := float(BLD_W * C)
	# the floor slab shows from both sides, so it is always there
	var floor_art := OutpostArt.Floor.new()
	floor_art.w = bw
	floor_art.floor_y = float(GROUND * C)
	floor_art.z_index = -3
	add_child(floor_art)
	# inside
	interior = Node2D.new()
	interior.z_index = -6
	add_child(interior)
	var inner := OutpostArt.Interior.new()
	inner.w = bw
	inner.top = float(SLAB_ROW * C)
	inner.floor_y = float(GROUND * C)
	inner.door_y = float((GROUND - 4) * C)
	inner.door_x = float(DOOR_COL * C)
	interior.add_child(inner)
	_prop("crate", Vector2(13.0 * C, GROUND * C), interior)
	_prop("crate", Vector2(14.0 * C, GROUND * C), interior)
	_prop("crate", Vector2(13.5 * C, GROUND * C - 14), interior)
	_machine("gen_breaker", 21.0, float(GROUND * C) - 36.0)
	_machine("gen_manifold", 6.0, float(GROUND * C))
	_machine("gen_generator", 42.0, float(GROUND * C))
	_machine("gen_tank", 47.5, float(GROUND * C))
	_prop("sign", Vector2(28.0 * C, GROUND * C - 24), interior)
	var lk := TerminalProp.new()
	lk.kind = "supply"
	lk.title = "SUPPLY"
	lk.outpost = self
	lk.art = OutpostArt.tex("supply")
	lk.position = Vector2(38.0 * C, GROUND * C)
	interior.add_child(lk)
	_prop("crate", Vector2(44.5 * C, GROUND * C), interior)
	for lx in [6.0, 14.0, 22.0, 30.0, 38.0, 46.0]:
		var chain := Line2D.new()
		chain.add_point(Vector2(lx * C, (SLAB_ROW + 1) * C))
		chain.add_point(Vector2(lx * C, (SLAB_ROW + 3) * C + 2))
		chain.width = 1.0
		chain.default_color = Color("17131c")
		interior.add_child(chain)
		var lamp := Entities.Lamp.new()
		lamp.mine = self
		lamp.position = Vector2(lx * C, (SLAB_ROW + 3) * C + 4)
		interior.add_child(lamp)
		_reg_glow(lamp.glow, _glow_in)
	# the front, seen from the yard
	facade = Node2D.new()
	facade.z_index = -4
	add_child(facade)
	var front := OutpostArt.Facade.new()
	front.w = bw
	front.top = float((SLAB_ROW - 1) * C)
	front.floor_y = float(GROUND * C)
	front.door_y = float((GROUND - 4) * C)
	front.door_x = float(DOOR_COL * C)
	facade.add_child(front)
	var door_light := PointLight2D.new()
	door_light.texture = load("res://assets/gen/light.png")
	door_light.color = Color(1.0, 0.78, 0.5)
	door_light.texture_scale = 1.1
	door_light.energy = 0.9
	door_light.position = Vector2((DOOR_COL + 2) * C + 6, (GROUND - 4) * C)
	facade.add_child(door_light)
	# darkness around the building while you are in it
	shade = OutpostArt.Shade.new()
	shade.rect = Rect2(0, SLAB_ROW * C, bw, float(GROUND + 3 - SLAB_ROW) * C)
	shade.z_index = 1
	add_child(shade)


func _build_yard(lc: int) -> void:
	var gy := float(GROUND * C)
	# the headframe over the lift, and the cage on the pit floor
	var hf := OutpostArt.tex("headframe")
	var cg := OutpostArt.tex("lift_cage")
	var hs := Sprite2D.new()
	hs.texture = hf
	hs.centered = false
	hs.position = Vector2(lc * C - hf.get_width() / 2.0, gy + Balance.GROUND_SINK - hf.get_height())
	hs.z_index = -2
	add_child(hs)
	var cable := Line2D.new()
	var cage_top := float((GROUND + 2) * C) - cg.get_height()
	cable.add_point(Vector2(lc * C, hs.position.y + 34.0))
	cable.add_point(Vector2(lc * C, cage_top + 2.0))
	cable.width = 1.0
	cable.default_color = Color(0.1, 0.09, 0.12)
	cable.z_index = -1
	add_child(cable)
	var cs := Sprite2D.new()
	cs.texture = cg
	cs.centered = false
	cs.position = Vector2(lc * C - cg.get_width() / 2.0, cage_top)
	add_child(cs)
	# yard clutter: a little near the door, a lot of open room to the right of the lift
	for e: Array in [["yard_crate", 56.0], ["yard_barrel", 58.8], ["yard_pipes", 61.0], ["yard_cache", 64.5], ["yard_sign", 67.0],
			["yard_cart", 70.5], ["pebbles", 83.0], ["yard_barrel", 87.0], ["yard_crate", 88.5], ["yard_pipes", 91.5],
			["yard_crate", 93.5], ["yard_cart", 96.0], ["yard_sign", 99.0], ["pebbles", 101.0], ["bones", 104.0]]:
		var nm := String(e[0])
		if nm.begins_with("yard_"):
			_yard_prop(nm, Vector2(float(e[1]) * C, gy))
		else:
			_prop(nm, Vector2(float(e[1]) * C, gy))
	_yard_prop("yard_crate", Vector2(56.0 * C, gy - 22))
	_yard_prop("yard_crate", Vector2(93.5 * C, gy - 22))
	for lx in [54.0, 66.0, 74.0, 83.0, 98.0]:
		_lamp_post(Vector2(lx * C, gy))


func _yard_prop(n: String, p: Vector2) -> void:
	var t := OutpostArt.tex(n)
	var s := Sprite2D.new()
	s.texture = t
	s.centered = false
	s.position = Vector2(p.x - t.get_width() / 2.0, p.y + Balance.GROUND_SINK - t.get_height())
	add_child(s)


func _reg_glow(g: Sprite2D, list: Array) -> void:
	g.set_meta("a", g.modulate.a)
	list.append(g)


## Ease between the factory (1) and the yard (0): which art is shown, the
## ambient light, and the glow sprites that belong to each side.
func _set_inside(v: float) -> void:
	inside = v
	interior.visible = v > 0.02
	interior.modulate.a = v
	facade.visible = v < 0.98
	facade.modulate.a = 1.0 - v
	shade.visible = v > 0.02
	shade.modulate.a = v
	cm.color = EXTERIOR_TINT.lerp(INTERIOR_TINT, v)
	# the ground's front lip draws above everything; fade it with the yard
	for lip: Node2D in view.lip_chunks.values():
		lip.modulate.a = 1.0 - v
	for g: Sprite2D in _glow_in:
		g.modulate.a = float(g.get_meta("a", 0.4)) * v
	for g: Sprite2D in _glow_out:
		g.modulate.a = float(g.get_meta("a", 0.5)) * (1.0 - v)


func _prop(n: String, p: Vector2, parent: Node = null) -> Sprite2D:
	var s := Sprite2D.new()
	var t := SpriteDB.prop_texture(n)
	s.texture = t
	s.centered = false
	s.offset = Vector2(-t.region.size.x / 2.0, -t.region.size.y)
	s.position = Vector2(p.x, p.y + Balance.GROUND_SINK)
	(parent if parent != null else self).add_child(s)
	return s


func _lamp_post(p: Vector2) -> void:
	var art := OutpostArt.tex("yard_lamp")
	var s := Sprite2D.new()
	s.texture = art
	s.centered = false
	s.position = Vector2(p.x - art.get_width() / 2.0, p.y + Balance.GROUND_SINK - art.get_height())
	add_child(s)
	var lamp := Entities.Lamp.new()
	lamp.mine = self
	lamp.show_sprite = false
	lamp.position = s.position + Vector2(16.0, 16.5)    # the lantern in the art
	add_child(lamp)
	_reg_glow(lamp.glow, _glow_out)


func _machine(art: String, cell: float, y: float) -> void:
	var m := TerminalProp.new()
	m.kind = art
	m.art = OutpostArt.tex(art)
	m.position = Vector2(cell * C, y)
	interior.add_child(m)
	if art == "gen_breaker":      # wall-mounted: a conduit runs up to the ceiling so it is not floating
		var conduit := Line2D.new()
		conduit.add_point(Vector2(cell * C, y - m.art.get_height()))
		conduit.add_point(Vector2(cell * C, float((SLAB_ROW + 1) * C)))
		conduit.width = 2.0
		conduit.default_color = Color("17131c")
		interior.add_child(conduit)
		interior.move_child(conduit, m.get_index())


func _terminal(p: Vector2, title: String) -> void:
	var n := TerminalProp.new()
	n.title = title
	n.outpost = self
	n.kind = String(ART.get(title, ""))
	n.art = OutpostArt.tex(n.kind)
	n.gear = OutpostArt.tex("upgrades_gear") if n.kind == "upgrades" else null
	n.position = p
	interior.add_child(n)
	var g := Sprite2D.new()
	g.texture = load("res://assets/gen/glow.png")
	var gl: Array = GLOWS.get(n.kind, [Vector2(0, 0), 0.0, Color(0.3, 1.0, 0.8, 0.35)])
	g.modulate = gl[2]
	g.scale = Vector2.ONE * float(gl[1])
	if n.art != null:
		g.position = p + Vector2(-n.art.get_width() / 2.0, -n.art.get_height()) + Vector2(gl[0])
	else:
		g.position = p + Vector2(0, -26)
		g.scale = Vector2.ONE * 0.45
	glow_root.add_child(g)
	_reg_glow(g, _glow_in)


## Glow round the screen only: [screen centre in sprite pixels, scale, colour]
const GLOWS := {
	"missions": [Vector2(23, 17), 0.55, Color(0.3, 1.0, 0.85, 0.35)],
	"upgrades": [Vector2(10, 6), 0.26, Color(0.4, 1.0, 0.5, 0.3)],
	"contracts": [Vector2(10.5, 18), 0.3, Color(0.4, 1.0, 0.5, 0.3)],
	"demolitions": [Vector2(26, 23), 0.26, Color(1.0, 0.2, 0.15, 0.35)],
}
const ART := {"MISSIONS": "missions", "UPGRADES": "upgrades", "CONTRACTS": "contracts", "DEMO": "demolitions"}


class TerminalProp extends Node2D:
	var title := ""
	var art: Texture2D = null
	var kind := ""
	var outpost: Node = null     # for the player's position: labels fade in as you walk up
	var gear: Texture2D = null
	var t := 0.0

	func _process(d: float) -> void:
		t += d
		queue_redraw()

	func _draw() -> void:
		var top := -40.0
		if art != null:
			var sz := art.get_size()
			draw_texture(art, Vector2(-sz.x * 0.5, -sz.y))
			top = -sz.y
			_animate(Vector2(-sz.x * 0.5, -sz.y))
		else:
			draw_rect(Rect2(-14, -40, 28, 40), Color("2a2238"))
			draw_rect(Rect2(-14, -40, 28, 2), Color("7c6ca6"))
			draw_rect(Rect2(-11, -36, 22, 15), Color("08261f"))
			for i in 4:
				var w := 6.0 + fmod(t * 7.0 + i * 3.7, 12.0)
				draw_rect(Rect2(-9, -34 + i * 3, w, 1), Color(0.4, 1.0, 0.8, 0.8))
			draw_rect(Rect2(-14, -18, 28, 3), Color("574a78"))
			draw_rect(Rect2(-4, -12, 8, 12), Color("1a1424"))
		if title == "" or outpost == null or outpost.get("player") == null:
			return
		var dx := absf((outpost.player as Node2D).global_position.x - global_position.x)
		var a := clampf((Balance.OUTPOST_LABEL_FAR - dx) / Balance.OUTPOST_LABEL_FADE, 0.0, 1.0)
		if a <= 0.0:
			return
		var f := UIKit.font_head()
		var tw := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		draw_rect(Rect2(-tw * 0.5 - 3, top - 14, tw + 6, 11), Color(0.05, 0.04, 0.07, 0.9 * a))
		draw_string(f, Vector2(-tw * 0.5, top - 5), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1.0, 0.7, 0.28, a))

	## Live bits drawn over the still art: scrolling screens, blinking lamps, a sweep.
	## o is the sprite's top-left; rects are in sprite pixels.
	func _animate(o: Vector2) -> void:
		var blink := 0.5 + 0.5 * sin(t * 4.0)
		match kind:
			"missions":
				var sx := 13.0 + fmod(t * 7.0, 21.0)
				for k in 4:
					draw_rect(Rect2(o.x + sx - k, o.y + 10, 1, 16), Color(0.6, 1.0, 0.9, 0.28 - k * 0.07))
				var pins := [Vector2(16, 14), Vector2(30, 11), Vector2(22, 18), Vector2(28, 21)]
				for i in pins.size():
					var a := 0.5 + 0.5 * sin(t * 3.0 + i * 1.7)
					draw_rect(Rect2(o + pins[i], Vector2(2, 2)), Color(1.0, 0.95, 0.6, 0.55 * a))
			"upgrades":
				for i in 3:
					var w := 2.0 + fmod(t * 5.0 + i * 2.3, 4.0)
					draw_rect(Rect2(o.x + 7, o.y + 4 + i * 2, w, 1), Color(0.75, 1.0, 0.7, 0.8))
				draw_rect(Rect2(o.x + 23, o.y + 4, 11, 2), Color(1.0, 0.8, 0.3, 0.15 + 0.5 * blink))
				if gear != null:
					draw_set_transform(o + Vector2(29.5, 17.5), t * 1.1)
					draw_texture(gear, -gear.get_size() * 0.5)
					draw_set_transform(Vector2.ZERO)
				draw_rect(Rect2(o.x + 36, o.y + 30, 2, 2), Color(0.4, 1.0, 0.5, 0.3 + 0.7 * blink))
			"contracts":
				for i in 3:
					var w := 3.0 + fmod(t * 6.0 + i * 3.1, 6.0)
					draw_rect(Rect2(o.x + 6, o.y + 16 + i * 2, w, 1), Color(0.5, 1.0, 0.6, 0.8))
				draw_rect(Rect2(o.x + 9, o.y + 3, 5, 2), Color(1.0, 0.8, 0.3, 0.2 + 0.8 * blink))
				var feed := clampf(fmod(t, 4.0) * 3.0, 0.0, 4.0)
				draw_rect(Rect2(o.x + 11, o.y + 33, 4, feed), Color("e8dcc0"))
			"demolitions":
				var tick := int(t * 2.0) % 10
				draw_rect(Rect2(o.x + 22, o.y + 21, 8, 5), Color(0.25, 0.02, 0.02, 0.9))
				for i in 2:
					var d := (tick + i * 3) % 10
					for r in range(0, 4):
						if (d + r) % 3 != 0:
							draw_rect(Rect2(o.x + 23 + i * 3.5, o.y + 22 + r, 2, 1), Color(1.0, 0.25 + 0.1 * r, 0.2, 0.95))
				draw_rect(Rect2(o.x + 29, o.y + 18, 2, 1), Color(1.0, 0.3, 0.2, 0.2 + 0.8 * blink))
			"supply":
				draw_rect(Rect2(o.x + 13, o.y + 2, 2, 2), Color(0.4, 1.0, 0.5, 0.3 + 0.7 * blink))
			"gen_generator":
				draw_rect(Rect2(o.x + 25, o.y + 26, 3, 2), Color(0.5, 1.0, 0.6, 0.25 + 0.5 * blink))
				for i in 3:
					var u := fmod(t * 0.6 + i * 0.33, 1.0)
					draw_circle(o + Vector2(28.0 + sin(u * 7.0 + i) * 2.0, 3.0 - u * 18.0), 1.5 + u * 2.5, Color(0.6, 0.57, 0.62, 0.4 * (1.0 - u)))
			"gen_tank":
				var puff := fmod(t, 5.0)
				if puff < 1.2:
					var u := puff / 1.2
					draw_circle(o + Vector2(11.5, -u * 10.0), 2.0 + u * 3.0, Color(0.85, 0.85, 0.9, 0.5 * (1.0 - u)))
			"gen_breaker":
				draw_rect(Rect2(o.x + 12, o.y + 21, 3, 3), Color(1.0, 0.35, 0.25, 0.15 + 0.7 * blink))


func _build_ui() -> void:
	hud = CanvasLayer.new()
	hud.layer = 10
	add_child(hud)
	ui_root = Control.new()
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.theme = UIKit.theme()
	hud.add_child(ui_root)
	var top := PanelContainer.new()
	top.position = Vector2(6, 6)
	ui_root.add_child(top)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	top.add_child(hb)
	hb.add_child(UIKit.label("OUTPOST 7", 11, UIKit.AMBER, true))
	credits_label = UIKit.label("", 11, UIKit.TEAL, true)
	hb.add_child(credits_label)
	prompt = UIKit.label("", 12, UIKit.AMBER, true)
	prompt.anchor_left = 0.0
	prompt.anchor_right = 1.0
	prompt.anchor_top = 1.0
	prompt.anchor_bottom = 1.0
	prompt.offset_top = -24
	prompt.offset_bottom = -8
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui_root.add_child(prompt)
	toast_label = UIKit.label("", 12, UIKit.TEXT)
	toast_label.anchor_right = 1.0
	toast_label.offset_top = 40
	toast_label.offset_bottom = 60
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui_root.add_child(toast_label)
	hints = HintStrip.new()
	hints.top = 66.0
	ui_root.add_child(hints)
	hints.hint("outpost")
	touch = TouchControls.new()
	touch.mine = self
	touch.show_bar = false
	ui_root.add_child(touch)
	var menu_btn := Button.new()
	menu_btn.text = "MENU"
	menu_btn.focus_mode = Control.FOCUS_NONE
	menu_btn.anchor_left = 1.0
	menu_btn.anchor_right = 1.0
	menu_btn.offset_left = -60
	menu_btn.offset_right = -6
	menu_btn.offset_top = 6
	menu_btn.offset_bottom = 30
	menu_btn.pressed.connect(func() -> void: Game.goto("title"))
	ui_root.add_child(menu_btn)


func _process(delta: float) -> void:
	credits_label.text = "%d CR" % Progress.credits
	camera.global_position = player.global_position + Vector2(0, -30)
	_toast_t -= delta
	toast_label.modulate.a = clampf(_toast_t * 2.0, 0.0, 1.0)
	var it := nearest_interactable(player)
	if not it.is_empty():
		var h: String = {"contracts": "contracts", "demolitions": "demo", "missions": "missions"}.get(String(it["kind"]), "")
		if h != "":
			hints.hint(h)
	if not it.is_empty() and panel == null:
		var key := "Y" if InputSetup.last_device == "gamepad" else ("USE" if InputSetup.last_device == "touch" else "E")
		prompt.text = "[%s] %s" % [key, it["label"]]
	else:
		prompt.text = ""
	# step through the doorway and the building swaps for its front (and back again)
	var door_mid := float((DOOR_COL + 2) * C) + 6.0
	var target := clampf((door_mid - player.global_position.x) / 28.0, 0.0, 1.0)
	if not is_equal_approx(inside, target):
		_set_inside(move_toward(inside, target, delta * 5.0))
	_dust_t -= delta
	if _dust_t <= 0.0:
		_dust_t = 0.6
		if inside < 0.5:
			fx.dust(Vector2(randf_range(BLD_W * C, GW * C), GROUND * C - 4), Color(0.9, 0.7, 0.5))


func _unhandled_input(event: InputEvent) -> void:
	if panel != null and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		_close_panel()
		get_viewport().set_input_as_handled()
	elif panel == null and event.is_action_pressed("pause"):
		Game.goto("title")


# --- the "mine" interface the Player expects -------------------------------
func drill_cell(c: Vector2i, _a: float, _t: int, _by: Player) -> void:
	var pos := grid.cell_center(c)
	fx.sparks(pos, (player.global_position - pos).normalized())
	Audio.play_at("hit_hard", pos, -10.0, 0.1, 0.1)


func drill_enemies(_r: Rect2, _d: float, _b: Player) -> void:
	pass


func has_passive(_id: String) -> bool:
	return false


func use_gadget(_pl: Node) -> void:
	pass


func noise(_p: Vector2, _r: float) -> void:
	pass


func shake(_a: float) -> void:
	pass


func spawn_charge(_p: Vector2, _v: Vector2, _k: String = "charge") -> void:
	pass


func cargo_cap() -> int:
	return Balance.cargo_capacity(Progress.level("cargo"))


func toast(text: String) -> void:
	toast_label.text = text
	_toast_t = 3.0


func nearest_interactable(pl: Player) -> Dictionary:
	if panel != null:
		return {}
	for s in stations:
		if absf(pl.global_position.x - s["x"]) < 22.0:
			return {"kind": s["name"], "label": s["label"]}
	return {}


func player_interact(pl: Player) -> void:
	var it := nearest_interactable(pl)
	if it.is_empty():
		return
	Audio.play("ui_confirm", -4.0)
	match it["kind"]:
		"upgrades":
			_open_panel(_upgrade_panel())
		"contracts":
			_open_panel(_contract_panel())
		"supply":
			_open_panel(_supply_panel())
		"demolitions":
			_open_panel(_demolitions_panel())
		"missions":
			_open_panel(_missions_panel())
		"lift":
			_open_panel(_launch_panel())
		"visitor":
			_greet_visitor()


func _open_panel(p: Control) -> void:
	_close_panel()
	panel = p
	touch.set_menu_open(true)
	player.controls_enabled = false
	ui_root.add_child(p)
	p.anchor_left = 0.5
	p.anchor_top = 0.5
	p.anchor_right = 0.5
	p.anchor_bottom = 0.5
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	await get_tree().process_frame
	# A touch or cancel action can replace the panel before layout finishes.
	if not is_instance_valid(p) or panel != p:
		return
	_fit_panel(p)
	var btn := _first_button(p)
	if btn:
		btn.grab_focus()


## Shrink a panel that is wider or taller than the screen (16:9 handhelds
## show less width than a phone) so nothing is cut off at the edges.
func _fit_panel(p: Control) -> void:
	if not is_instance_valid(p):
		return
	var avail := get_viewport().get_visible_rect().size - Vector2(12, 12)
	var sz := p.get_combined_minimum_size()
	var k := minf(1.0, minf(avail.x / maxf(sz.x, 1.0), avail.y / maxf(sz.y, 1.0)))
	p.pivot_offset = p.size * 0.5
	p.scale = Vector2(k, k)


func _first_button(n: Node) -> Button:
	for c in n.get_children():
		if c is Button and not c.disabled:
			return c
		var b := _first_button(c)
		if b:
			return b
	return null


func _close_panel() -> void:
	if panel:
		panel.queue_free()
		panel = null
		touch.set_menu_open(false)
	player.controls_enabled = true


func _frame(title: String) -> Array:
	var p := PanelContainer.new()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	v.add_child(UIKit.header(title))
	v.add_child(UIKit.Scanline.new())
	return [p, v]


func _upgrade_panel() -> Control:
	var fr := _frame("UPGRADE TERMINAL")
	var v: VBoxContainer = fr[1]
	v.add_child(UIKit.label("CREDITS: %d" % Progress.credits, 11, UIKit.TEAL, true))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(400, 200)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	for track in Progress.TRACKS:
		var info: Dictionary = Balance.UPGRADES[track]
		var lv := Progress.level(track)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var left := VBoxContainer.new()
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pips := ""
		for i in info["costs"].size():
			pips += "#" if i < lv else "-"
		left.add_child(UIKit.label("%s  [%s]" % [info["name"], pips], 11, UIKit.AMBER, true))
		var now_d: String = info["desc"][lv]
		var nxt: String = info["desc"][lv + 1] if lv + 1 < info["desc"].size() else "MAXED"
		left.add_child(UIKit.label("%s  ->  %s" % [now_d, nxt], 9, UIKit.TEXT))
		row.add_child(left)
		var cost := Progress.next_cost(track)
		var b := UIKit.button("MAX" if cost < 0 else "%d CR" % cost, func() -> void:
			if Progress.buy(track):
				Audio.play("ui_buy")
				_open_panel(_upgrade_panel())
			else:
				Audio.play("ui_deny"), 88)
		b.disabled = cost < 0 or Progress.credits < cost
		row.add_child(b)
		list.add_child(row)
	v.add_child(UIKit.button("CLOSE", _close_panel))
	return fr[0]


func _contract_panel() -> Control:
	var fr := _frame("CONTRACT BOARD")
	var v: VBoxContainer = fr[1]
	for i in Game.contract_offers.size():
		var c: Dictionary = Game.contract_offers[i]
		var chosen: bool = c == Game.contract
		var b := UIKit.button("%s%s  -  bonus %d CR" % ["> " if chosen else "", c["name"], c["reward"]], func() -> void:
			Game.choose_contract(i)
			Audio.play("ui_confirm")
			_open_panel(_contract_panel()), 360)
		v.add_child(b)
		v.add_child(UIKit.label("   " + c["desc"] + "   (seed %d)" % c["seed"], 9, UIKit.MUTED))
	v.add_child(UIKit.label("DIVE MODIFIERS - up to %d. Harder dives pay more for ore; red ones are extreme." % Balance.MODIFIER_MAX, 9, UIKit.TEAL, true))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	v.add_child(grid)
	var picked: Array = []
	for m: Dictionary in Balance.MODIFIERS:
		var id: String = m["id"]
		var on: bool = Game.modifiers.has(id)
		var pay := ("+%d%%" % int(round(float(m.get("bonus", 0.0)) * 100.0))) if float(m.get("bonus", 0.0)) > 0.0 else "+ORE"
		var mb := UIKit.button("%s%s %s" % ["> " if on else "", m["name"], pay], func() -> void:
			if Game.toggle_modifier(id):
				Audio.play("ui_confirm")
			else:
				Audio.play("ui_deny")
			_open_panel(_contract_panel()), 116)
		mb.tooltip_text = String(m["desc"])
		if m.get("extreme", false):
			mb.add_theme_color_override("font_color", Color("ff7a66"))
			mb.add_theme_color_override("font_hover_color", Color("ffa090"))
		grid.add_child(mb)
		if on:
			picked.append("%s: %s" % [m["name"], m["desc"]])
	var info := UIKit.label("   " + ("  ".join(picked) if not picked.is_empty() else "None chosen: a standard dive."), 9, UIKit.MUTED)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = 360
	v.add_child(info)
	v.add_child(UIKit.button("CLOSE", _close_panel))
	return fr[0]


func _supply_panel() -> Control:
	var fr := _frame("SUPPLY LOCKER")
	var v: VBoxContainer = fr[1]
	v.add_child(UIKit.label("Explosives are bought and packed at the DEMOLITIONS counter.", 10, UIKit.MUTED))
	v.add_child(UIKit.label("GADGETS - one active (GADGET button, G) and one passive", 10, UIKit.TEAL, true))
	for kind in ["active", "passive"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		v.add_child(row)
		for id: String in Balance.GADGETS.keys():
			var gd: Dictionary = Balance.GADGETS[id]
			if gd["kind"] != kind:
				continue
			var on: bool = Game.loadout.get(kind, "") == id
			var gb := UIKit.button(("> " if on else "") + String(gd["name"]), func() -> void:
				Game.loadout[kind] = id
				Audio.play("ui_confirm")
				_open_panel(_supply_panel()), 112)
			gb.tooltip_text = String(gd["desc"])
			row.add_child(gb)
	var desc := UIKit.label("   %s: %s\n   %s: %s" % [Balance.GADGETS[Game.loadout["active"]]["name"], Balance.GADGETS[Game.loadout["active"]]["desc"], Balance.GADGETS[Game.loadout["passive"]]["name"], Balance.GADGETS[Game.loadout["passive"]]["desc"]], 9, UIKit.MUTED)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.x = 360
	v.add_child(desc)
	v.add_child(UIKit.button("CLOSE", _close_panel))
	return fr[0]


## Demolitions counter: pick the two explosives you take down (each gets its
## own button in the mine), buy units of them, and buy the blast upgrades.
func _demolitions_panel() -> Control:
	var fr := _frame("DEMOLITIONS")
	var v: VBoxContainer = fr[1]
	v.add_child(UIKit.label("CREDITS: %d" % Progress.credits, 11, UIKit.TEAL, true))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(446, 222)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	UIKit.touch_scrollbar(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	scroll.add_child(list)
	for slot in 2:
		list.add_child(UIKit.label("MAIN SLOT - comes with free units" if slot == 0 else "BACKUP SLOT - optional, gets its own button", 9, UIKit.TEAL, true))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		list.add_child(row)
		var kinds: Array = Balance.EXPLOSIVE_ORDER.duplicate()
		if slot == 1:
			kinds.push_front("")
		for kind: String in kinds:
			var on: bool = Progress.slots[slot] == kind
			var nm: String = "NONE" if kind == "" else String(Balance.EXPLOSIVES[kind]["short"])
			var sb := UIKit.button(("> " if on else "") + nm, func() -> void:
				if Progress.set_slot(slot, kind):
					Audio.play("ui_confirm")
				else:
					Audio.play("ui_deny")
				_open_panel(_demolitions_panel()), 64 if slot == 1 else 78)
			if kind != "":
				sb.tooltip_text = String(Balance.EXPLOSIVES[kind]["desc"])
			row.add_child(sb)
	list.add_child(UIKit.Scanline.new())
	for kind: String in Progress.slots:
		if kind == "":
			continue
		var info: Dictionary = Balance.EXPLOSIVES[kind]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var left := VBoxContainer.new()
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var free := Progress.free_units(kind)
		left.add_child(UIKit.label("%s   packed %d / %d%s" % [info["name"], Progress.packed(kind), Progress.carry(kind), ("  (%d free)" % free) if free > 0 else ""], 11, UIKit.AMBER, true))
		var d := UIKit.label(String(info["desc"]), 9, UIKit.TEXT)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size.x = 290
		left.add_child(d)
		row.add_child(left)
		var full := Progress.stock(kind) + free >= Progress.carry(kind)
		var bb := UIKit.button("FULL" if full else "BUY %d CR" % int(info["price"]), func() -> void:
			if Progress.buy_explosive(kind):
				Audio.play("ui_buy")
			else:
				Audio.play("ui_deny")
			_open_panel(_demolitions_panel()), 96)
		bb.disabled = not Progress.can_buy_explosive(kind)
		row.add_child(bb)
		list.add_child(row)
	list.add_child(UIKit.Scanline.new())
	for track: String in Balance.DEMO_TRACKS:
		var info: Dictionary = Balance.DEMO_UPGRADES[track]
		var lv := Progress.demo_level(track)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var left := VBoxContainer.new()
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pips := ""
		for i in (info["costs"] as Array).size():
			pips += "#" if i < lv else "-"
		left.add_child(UIKit.label("%s  [%s]" % [info["name"], pips], 11, UIKit.AMBER, true))
		var detail := String(info["desc"])
		if info.has("levels"):
			var lvls: Array = info["levels"]
			detail += "  %s -> %s" % [lvls[lv], lvls[lv + 1] if lv + 1 < lvls.size() else "MAXED"]
		elif info.has("mult"):
			detail += "  Now x%s" % String.num(Balance.demo_mult(track, lv), 2)
		var dl := UIKit.label(detail, 9, UIKit.TEXT)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.custom_minimum_size.x = 290
		left.add_child(dl)
		row.add_child(left)
		var cost := Progress.demo_cost(track)
		var ub := UIKit.button("MAX" if cost < 0 else "%d CR" % cost, func() -> void:
			if Progress.buy_demo(track):
				Audio.play("ui_buy")
			else:
				Audio.play("ui_deny")
			_open_panel(_demolitions_panel()), 96)
		ub.disabled = cost < 0 or Progress.credits < cost
		row.add_child(ub)
		list.add_child(row)
	v.add_child(UIKit.button("CLOSE", _close_panel))
	return fr[0]


var _mission_pick := ""


## Missions terminal: fixed maps with their own goal. Free to start, and
## separate from contracts. A mission opens when the ones before it are done,
## or when you have gone deep enough or upgraded enough.
func _missions_panel() -> Control:
	var fr := _frame("MISSIONS")
	var v: VBoxContainer = fr[1]
	if _mission_pick == "" or Balance.mission(_mission_pick).is_empty():
		_mission_pick = String(Balance.MISSIONS[0]["id"])
	# a grid of short names: the full name and the rest show below
	var row := GridContainer.new()
	row.columns = 3
	row.add_theme_constant_override("h_separation", 4)
	row.add_theme_constant_override("v_separation", 4)
	v.add_child(row)
	for m: Dictionary in Balance.MISSIONS:
		var id: String = m["id"]
		var mark := "DONE " if Progress.mission_done(id) else ("" if Progress.mission_open(id) else "LOCKED ")
		var b := UIKit.button(("> " if id == _mission_pick else "") + mark + String(m.get("short", m["name"])), func() -> void:
			_mission_pick = id
			Audio.play("ui_click")
			_open_panel(_missions_panel()), 134)
		row.add_child(b)
	var m: Dictionary = Balance.mission(_mission_pick)
	v.add_child(UIKit.label(String(m["name"]), 12, UIKit.AMBER, true))
	var d := UIKit.label(String(m["desc"]), 10, UIKit.TEXT)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size.x = 410
	v.add_child(d)
	v.add_child(UIKit.label("GOAL: %s     REWARD: %d CR%s" % [m["goal"], int(m["reward"]), "  (first time)" if not Progress.mission_done(_mission_pick) else "  (done: half on repeats)"], 10, UIKit.TEAL))
	var kit_note := "Your explosives, gadgets and upgrades go with you."
	if m.has("loadout"):
		kit_note = "You get the mission's own explosives; yours stay at the outpost."
	var free := UIKit.label("Free to start. " + kit_note + " Cargo is lost if you die." + ("" if bool(m.get("pressure", true)) else " The mine stays calm here."), 9, UIKit.MUTED)
	free.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	free.custom_minimum_size.x = 410
	v.add_child(free)
	var locks := Progress.mission_locks(_mission_pick)
	for l: String in locks:
		v.add_child(UIKit.label("LOCKED: " + l, 10, UIKit.RED))
	var go := HBoxContainer.new()
	go.add_theme_constant_override("separation", 8)
	v.add_child(go)
	var start := UIKit.button("START MISSION", func() -> void:
		if Game.start_mission(_mission_pick):
			Audio.play("lift_ding")
		else:
			Audio.play("ui_deny"), 160)
	start.disabled = not locks.is_empty()
	go.add_child(start)
	go.add_child(UIKit.button("RELAY WORKS", func() -> void: _open_panel(_works_panel()), 132))
	go.add_child(UIKit.button("CLOSE", _close_panel, 110))
	return fr[0]


var _works_id := "split"
var _works_number := 0


func _works_panel() -> Control:
	if _works_number == 0:
		_works_number = randi_range(1, Balance.WORKS_SEED_MAX)
	var fr := _frame("RELAY WORKS")
	var v: VBoxContainer = fr[1]
	var row := HBoxContainer.new()
	v.add_child(row)
	for entry: Dictionary in Balance.WORKS:
		var id: String = entry.id
		row.add_child(UIKit.button(("> " if id == _works_id else "") + entry.name, func() -> void:
			_works_id = id
			_open_panel(_works_panel()), 145))
	var m := Balance.mission(_works_id)
	var desc := UIKit.label(m.desc, 11)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.x = 430
	v.add_child(desc)
	v.add_child(UIKit.label("Walk to each wheel and use TURN. Use either RUN switch to release.", 10))
	v.add_child(UIKit.label("West lift always open. Retry from Pause. Packed supplies stay here.", 10, UIKit.MUTED))
	var done := Progress.mission_done(_works_id)
	v.add_child(UIKit.label("%d CR %s     +%d CR optional pressure lock" % [m.reward / (2 if done else 1),
		"on repeat" if done else "first clear", Balance.WORKS_BONUS], 11, UIKit.TEAL))
	var seed_row := HBoxContainer.new()
	v.add_child(seed_row)
	seed_row.add_child(UIKit.label("SEED ", 10, UIKit.AMBER, true))
	var field := LineEdit.new()
	field.text = str(_works_number)
	field.max_length = 6
	field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	field.custom_minimum_size.x = 82
	seed_row.add_child(field)
	seed_row.add_child(UIKit.button("NEW SEED", func() -> void:
		_works_number = randi_range(1, Balance.WORKS_SEED_MAX)
		field.text = str(_works_number)
		field.text_changed.emit(field.text), 96))
	var start := UIKit.button("START", func() -> void:
		if not Game.start_mission(_works_id, _works_number):
			Audio.play("ui_deny"), 102)
	seed_row.add_child(start)
	field.text_changed.connect(func(value: String) -> void:
		start.disabled = not value.is_valid_int() or int(value) < 1
		if not start.disabled:
			_works_number = int(value))
	seed_row.add_child(UIKit.button("BACK", func() -> void: _open_panel(_missions_panel()), 74))
	return fr[0]


func _launch_panel() -> Control:
	var fr := _frame("LIFT CONTROL")
	var v: VBoxContainer = fr[1]
	var c: Dictionary = Game.contract
	v.add_child(UIKit.label("CONTRACT: " + str(c.get("name", "")), 11, UIKit.AMBER, true))
	v.add_child(UIKit.label(str(c.get("desc", "")), 10))
	if not Game.modifiers.is_empty():
		var mc := Game.modded_contract(c, Game.modifiers)
		var names: Array = []
		for id in Game.modifiers:
			names.append(String(Balance.modifier(String(id))["name"]))
		v.add_child(UIKit.label("MODIFIERS: %s  (+%d%% ore pay)" % [", ".join(names), int(round(float(mc["mod_bonus"]) * 100.0))], 10, UIKit.TEAL))
	var packed: Array = []
	for kind: String in Progress.slots:
		if kind != "":
			packed.append("%d %s" % [Progress.packed(kind), Balance.EXPLOSIVES[kind]["short"]])
	v.add_child(UIKit.label("Relic bonus: %d CR    Explosives: %s    Cargo: %d" % [c.get("reward", 0), " + ".join(packed), cargo_cap()], 10, UIKit.TEAL))
	v.add_child(UIKit.label("Death loses unbanked cargo. Upgrades are permanent.", 9, UIKit.MUTED))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(UIKit.button("DESCEND", func() -> void:
		Audio.play("lift_ding")
		Game.start_run(), 140))
	row.add_child(UIKit.button("NOT YET", _close_panel, 110))
	v.add_child(row)
	return fr[0]
