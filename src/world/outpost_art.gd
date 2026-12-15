class_name OutpostArt
extends RefCounted
## Code-drawn art for the outpost building (chunk: new start area). All sizes
## are in pixels at the game's 16 px cell. Real art from Retro Diffusion, when
## present in assets/gen/outpost/, replaces the matching code-drawn piece.

const C := 16

# Palette: dull steel and plaster, warm lamps, one hazard yellow.
const WALL := Color("2d2733")
const WALL_LIGHT := Color("3b3342")
const WALL_DARK := Color("221d29")
const PANEL_SEAM := Color("1c1822")
const STEEL := Color("4a4558")
const STEEL_LIGHT := Color("6c6580")
const BEAM := Color("352f3f")
const HAZARD := Color("f2c230")
const HAZARD_DARK := Color("1a1410")
const FLOOR_TOP := Color("7a6a5e")
const FLOOR := Color("4a4048")
const FLOOR_DARK := Color("2f2830")
const LAMP := Color("ffd08a")


static var _tex_cache := {}


static func tex(name: String) -> Texture2D:
	if _tex_cache.has(name):
		return _tex_cache[name]
	var path := "res://assets/gen/outpost/%s.png" % name
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	_tex_cache[name] = t
	return t


static func _hazard(n: CanvasItem, r: Rect2, step := 4.0) -> void:
	n.draw_rect(r, HAZARD_DARK)
	var x := r.position.x
	var i := 0
	while x < r.end.x:
		if i % 2 == 0:
			var w := minf(step, r.end.x - x)
			n.draw_rect(Rect2(x, r.position.y, w, r.size.y), HAZARD)
		x += step
		i += 1


## The inside of the factory: back wall, ceiling beams, side walls, door.
class Interior extends Node2D:
	var w := 832.0          # building width in pixels
	var top := 96.0         # top of the ceiling slab
	var floor_y := 272.0
	var door_y := 208.0     # top of the doorway
	var door_x := 800.0
	var t := 0.0

	func _process(d: float) -> void:
		t += d
		queue_redraw()

	func _draw() -> void:
		var back := OutpostArt.tex("wall_tile")
		# back wall
		draw_rect(Rect2(0, top, w, floor_y - top), OutpostArt.WALL)
		if back:
			var x := 0.0
			while x < w:
				draw_texture_rect(back, Rect2(x, top + 16, back.get_width(), floor_y - top - 16), false)
				x += back.get_width()
		else:
			# upper panels: vertical seams every 32 px, a lighter strip below the ceiling
			for x in range(0, int(w), 32):
				draw_rect(Rect2(x, top + 16, 1, floor_y - top - 16), OutpostArt.PANEL_SEAM)
				draw_rect(Rect2(x + 1, top + 16, 1, floor_y - top - 16), OutpostArt.WALL_LIGHT)
				for ry in [top + 40.0, floor_y - 84.0]:
					draw_rect(Rect2(x + 4, ry, 2, 2), OutpostArt.PANEL_SEAM)
					draw_rect(Rect2(x + 26, ry, 2, 2), OutpostArt.PANEL_SEAM)
			# lower wainscot with a hazard rail
			draw_rect(Rect2(0, floor_y - 56, w, 56), OutpostArt.WALL_DARK)
			draw_rect(Rect2(0, floor_y - 56, w, 2), OutpostArt.STEEL)
			OutpostArt._hazard(self, Rect2(0, floor_y - 54, w, 3), 4.0)
			for x in range(0, int(w), 16):
				draw_rect(Rect2(x, floor_y - 48, 1, 48), OutpostArt.PANEL_SEAM)
		# ceiling slab and girders
		var ceil_t := OutpostArt.tex("ceiling_tile")
		var gird := OutpostArt.tex("ceil_girder")
		if ceil_t != null and gird != null:
			var cx := 0.0
			while cx < w:
				draw_texture_rect_region(ceil_t, Rect2(cx, top, minf(96.0, w - cx), 16), Rect2(0, 0, minf(96.0, w - cx), 16), Color(0.7, 0.68, 0.75))
				cx += 96.0
			for gx in range(0, int(w), 96):
				draw_texture(gird, Vector2(gx - 7, top + 16))
		else:
			draw_rect(Rect2(0, top, w, 16), OutpostArt.BEAM)
			draw_rect(Rect2(0, top + 14, w, 2), OutpostArt.PANEL_SEAM)
			for gx in range(0, int(w), 96):
				draw_rect(Rect2(gx, top + 16, 6, 14), OutpostArt.STEEL)
				draw_rect(Rect2(gx, top + 16, 2, 14), OutpostArt.STEEL_LIGHT)
				draw_rect(Rect2(gx - 4, top + 28, 14, 3), OutpostArt.STEEL)
		# a ceiling pipe run with valves, and a sagging cable
		draw_rect(Rect2(0, top + 34, w, 5), Color("5c3a2a"))
		draw_rect(Rect2(0, top + 34, w, 1), Color("8f5a3c"))
		for vx in range(40, int(w), 140):
			draw_rect(Rect2(vx, top + 31, 5, 11), OutpostArt.STEEL_LIGHT)
			draw_rect(Rect2(vx - 2, top + 30, 9, 2), OutpostArt.STEEL)
		for cx in range(0, int(w) - 96, 96):
			var pts := PackedVector2Array()
			for i in 13:
				var u := i / 12.0
				pts.append(Vector2(cx + u * 96.0, top + 44.0 + sin(u * PI) * 7.0))
			draw_polyline(pts, Color("17131c"), 1.5)
		# side walls
		draw_rect(Rect2(0, top, 32, floor_y - top), OutpostArt.WALL_DARK)
		draw_rect(Rect2(30, top + 16, 2, floor_y - top - 16), OutpostArt.PANEL_SEAM)
		draw_rect(Rect2(w - 32, top, 32, door_y - top), OutpostArt.WALL_DARK)
		draw_rect(Rect2(w - 32, top + 16, 2, door_y - top - 16), OutpostArt.PANEL_SEAM)
		# doorway: the dusk outside, deep purple at the top to a hot orange at the ground
		var dh := floor_y - door_y
		var steps := 16
		for i in steps:
			var u := i / float(steps - 1)
			draw_rect(Rect2(door_x, door_y + i * (dh / steps), 32, dh / steps + 1), Color("4a2552").lerp(Color("e8803c"), u * u))
		draw_rect(Rect2(door_x, floor_y - 10, 32, 10), Color("3a1f2a"))
		draw_rect(Rect2(door_x - 4, door_y - 4, 4, dh + 4), OutpostArt.STEEL)
		draw_rect(Rect2(door_x - 4, door_y - 6, 40, 6), OutpostArt.STEEL_LIGHT)
		draw_rect(Rect2(door_x + 32, door_y - 4, 4, dh + 4), OutpostArt.STEEL)
		OutpostArt._hazard(self, Rect2(door_x - 4, door_y - 12, 40, 5), 4.0)


## The floor slab: top surface the digger stands on, plates below.
class Floor extends Node2D:
	var w := 832.0
	var floor_y := 272.0

	func _draw() -> void:
		var f := OutpostArt.tex("floor_tile")
		draw_rect(Rect2(0, floor_y, w, 48), OutpostArt.FLOOR)
		if f:
			var x := 0.0
			while x < w:
				draw_texture_rect(f, Rect2(x, floor_y, f.get_width(), 48), false)
				x += f.get_width()
		else:
			draw_rect(Rect2(0, floor_y, w, 7), OutpostArt.FLOOR_TOP)
			draw_rect(Rect2(0, floor_y + 7, w, 1), OutpostArt.FLOOR_DARK)
			for x in range(0, int(w), 32):
				draw_rect(Rect2(x, floor_y + 8, 1, 40), OutpostArt.FLOOR_DARK)
				draw_rect(Rect2(x + 3, floor_y + 11, 2, 2), OutpostArt.FLOOR_DARK)
				draw_rect(Rect2(x + 27, floor_y + 11, 2, 2), OutpostArt.FLOOR_DARK)
			draw_rect(Rect2(0, floor_y + 24, w, 1), OutpostArt.FLOOR_DARK)
			for x in range(8, int(w), 64):
				draw_rect(Rect2(x, floor_y + 2, 24, 1), OutpostArt.STEEL_LIGHT)
		OutpostArt._hazard(self, Rect2(w - 64, floor_y + 1, 64, 3), 4.0)


## The building seen from outside: the wall, windows, sign, roof and door.
class Facade extends Node2D:
	var w := 832.0
	var top := 80.0
	var floor_y := 272.0
	var door_y := 208.0
	var door_x := 800.0
	var t := 0.0

	func _process(d: float) -> void:
		t += d
		queue_redraw()

	## Tile a texture across a rect without stretching it.
	func _tile(tx: Texture2D, r: Rect2) -> void:
		var ts := tx.get_size()
		var y := r.position.y
		while y < r.end.y:
			var h := minf(ts.y, r.end.y - y)
			var x := r.position.x
			while x < r.end.x:
				var cw := minf(ts.x, r.end.x - x)
				draw_texture_rect_region(tx, Rect2(x, y, cw, h), Rect2(0, 0, cw, h))
				x += ts.x
			y += ts.y

	func _draw() -> void:
		var wall := OutpostArt.tex("facade_wall")
		if wall == null:
			_draw_plain()
			return
		var roof_y := top + 16.0
		_tile(wall, Rect2(0, roof_y, w, floor_y - 16.0 - roof_y))
		_tile(OutpostArt.tex("facade_parapet"), Rect2(-6, top, w + 12, 16))
		_tile(OutpostArt.tex("facade_found"), Rect2(0, floor_y - 16, w, 16))
		# roof units and the chimney
		var vent := OutpostArt.tex("facade_vent")
		for vx in [96.0, 300.0, 560.0]:
			draw_texture(vent, Vector2(vx, top - vent.get_height() + 2))
		draw_rect(Rect2(690, top - 46, 22, 46), Color("4a3b36"))
		draw_rect(Rect2(690, top - 46, 22, 3), Color("7a625a"))
		draw_rect(Rect2(686, top - 50, 30, 6), Color("2a2022"))
		for i in 3:
			var u := fmod(t * 0.35 + i * 0.33, 1.0)
			draw_circle(Vector2(701 + sin(u * 6.0 + i) * 6.0, top - 56 - u * 40.0), 4.0 + u * 7.0, Color(0.62, 0.55, 0.58, 0.35 * (1.0 - u)))
		# windows (one bay has a louvre instead) and the sign
		var win := OutpostArt.tex("facade_window")
		var lou := OutpostArt.tex("facade_louver")
		var wx := 40.0
		var bay := 0
		while wx < door_x - 120.0:
			if bay == 3:
				draw_texture(lou, Vector2(wx - 20, roof_y + 40))
			else:
				draw_texture(win, Vector2(wx + 2, roof_y + 44))
			wx += 120.0
			bay += 1
		var sign_t := OutpostArt.tex("facade_sign")
		var sx := door_x - sign_t.get_width() - 24.0
		draw_texture(sign_t, Vector2(sx, roof_y + 4))
		var f := UIKit.font_head()
		var label := "OUTPOST 7"
		var fs := 16
		var sw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		while sw > sign_t.get_width() - 20 and fs > 8:
			fs -= 1
			sw = f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(sx + (sign_t.get_width() - sw) * 0.5, roof_y + 4 + sign_t.get_height() * 0.5 + fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("ffb347"))
		# the door unit, over a dark opening that glows a little at the floor
		var dh := floor_y - door_y
		var dt := OutpostArt.tex("facade_door")
		draw_texture(dt, Vector2(door_x - 6, floor_y - dt.get_height()))
		draw_rect(Rect2(door_x, door_y, 32, dh), Color("120f16"))
		for i in 6:
			draw_rect(Rect2(door_x + 2, door_y + dh - 6 - i * 3, 28, 3), Color(0.9, 0.55, 0.25, 0.05 * (6 - i)))

	func _draw_plain() -> void:
		var roof_y := top + 16.0
		# wall: corrugated steel, ribs every 4 px
		draw_rect(Rect2(0, roof_y, w, floor_y - roof_y), Color("3f3a4c"))
		for x in range(0, int(w), 4):
			draw_rect(Rect2(x, roof_y, 1, floor_y - roof_y), Color("524c61"))
			draw_rect(Rect2(x + 2, roof_y, 1, floor_y - roof_y), Color("332e3f"))
		for y in [roof_y + 32.0, floor_y - 72.0]:
			draw_rect(Rect2(0, y, w, 3), Color("2a2533"))
			draw_rect(Rect2(0, y, w, 1), Color("6c6580"))
		# roof: parapet with a lit edge, vents and a chimney
		draw_rect(Rect2(-6, top, w + 12, 16), Color("2a2533"))
		draw_rect(Rect2(-6, top, w + 12, 3), Color("6c6580"))
		draw_rect(Rect2(-6, top + 13, w + 12, 3), Color("17131c"))
		for vx in [96.0, 300.0, 560.0]:
			draw_rect(Rect2(vx, top - 14, 24, 14), Color("3b3342"))
			draw_rect(Rect2(vx, top - 14, 24, 2), Color("6c6580"))
			for i in 3:
				draw_rect(Rect2(vx + 3 + i * 7, top - 11, 4, 9), Color("17131c"))
		draw_rect(Rect2(690, top - 46, 22, 46), Color("4a3b36"))
		draw_rect(Rect2(690, top - 46, 22, 3), Color("7a625a"))
		draw_rect(Rect2(686, top - 50, 30, 6), Color("2a2022"))
		# smoke puffs from the chimney
		for i in 3:
			var u := fmod(t * 0.35 + i * 0.33, 1.0)
			draw_circle(Vector2(701 + sin(u * 6.0 + i) * 6.0, top - 56 - u * 40.0), 4.0 + u * 7.0, Color(0.62, 0.55, 0.58, 0.35 * (1.0 - u)))
		# windows: lit amber panes with cross bars
		var wx := 40.0
		while wx < door_x - 120.0:
			var wy := roof_y + 44.0
			draw_rect(Rect2(wx - 3, wy - 3, 70, 46), Color("17131c"))
			draw_rect(Rect2(wx, wy, 64, 40), Color("c98a3e"))
			draw_rect(Rect2(wx, wy, 64, 14), Color("e8b25c"))
			draw_rect(Rect2(wx, wy + 26, 64, 14), Color("a06a30"))
			draw_rect(Rect2(wx + 31, wy, 2, 40), Color("17131c"))
			draw_rect(Rect2(wx, wy + 19, 64, 2), Color("17131c"))
			draw_rect(Rect2(wx + 5, wy + 5, 10, 2), Color(1, 0.95, 0.8, 0.6))
			wx += 120.0
		# sign over the door side
		var f := UIKit.font_head()
		var label := "OUTPOST 7"
		var sw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var sx := door_x - sw - 40.0
		draw_rect(Rect2(sx - 8, roof_y + 6, sw + 16, 24), Color("17131c"))
		draw_rect(Rect2(sx - 8, roof_y + 6, sw + 16, 2), OutpostArt.STEEL_LIGHT)
		draw_string(f, Vector2(sx, roof_y + 24), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("ffb347"))
		# foundation and a hazard kick band
		draw_rect(Rect2(0, floor_y - 12, w, 12), Color("2a2533"))
		OutpostArt._hazard(self, Rect2(0, floor_y - 12, w, 4), 4.0)
		# door: dark opening, steel frame, lamp above
		var dh := floor_y - door_y
		draw_rect(Rect2(door_x, door_y, 32, dh), Color("120f16"))
		draw_rect(Rect2(door_x + 2, door_y, 28, dh), Color("201a14"))
		for i in 6:
			draw_rect(Rect2(door_x + 2, door_y + dh - 6 - i * 3, 28, 3), Color(0.9, 0.55, 0.25, 0.05 * (6 - i)))
		draw_rect(Rect2(door_x - 6, door_y - 6, 6, dh + 6), OutpostArt.STEEL)
		draw_rect(Rect2(door_x - 6, door_y - 8, 44, 8), OutpostArt.STEEL_LIGHT)
		draw_rect(Rect2(door_x + 32, door_y - 6, 6, dh + 6), OutpostArt.STEEL)
		OutpostArt._hazard(self, Rect2(door_x - 6, door_y - 16, 44, 6), 4.0)
		draw_rect(Rect2(door_x + 8, door_y - 24, 16, 6), Color("3b3342"))
		draw_rect(Rect2(door_x + 10, door_y - 21, 12, 3), OutpostArt.LAMP)


## Darkness drawn around the building while you are inside it, so the outside
## world, the sky and the lift stay out of sight until you step through the door.
class Shade extends Node2D:
	var rect := Rect2(0, 96, 832, 224)    # the building: everything outside it is hidden
	var color := Color("0a0810")

	func _draw() -> void:
		var big := 3000.0
		draw_rect(Rect2(-big, -big, big * 2.0, big + rect.position.y), color)
		draw_rect(Rect2(-big, rect.end.y, big * 2.0, big), color)
		draw_rect(Rect2(-big, rect.position.y, big, rect.size.y), color)
		draw_rect(Rect2(rect.end.x, rect.position.y, big, rect.size.y), color)
		# the roof edge, lit a little, so the top of the screen reads as a roof
		draw_rect(Rect2(rect.position.x, rect.position.y - 2, rect.size.x, 2), Color("2a2533"))
