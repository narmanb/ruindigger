class_name WorksRig
extends Node2D
## One pour per attempt. The west lift stays online even after a bad pour.
## Only confirmed impacts in the separate pressure lock can earn its bonus.
enum {READY, FLOW, WON, FAILED}
enum {IDLE, FALLING, PAID, MISSED}
const C := Balance.CELL
var mine: Node
var plan: Dictionary
var state := READY
var mask := 0
var ticks := 0
var stable := 0
var held: Array[int] = []
var lock := IDLE
var plated := 0
var drop_ticks := 0


func _ready() -> void:
	plan = mine.data.works
	mask = plan.initial
	held = WorksPlan.measure(mine.grid, plan)
	mine.collapse.rubble_landed.connect(_on_landed)
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = mat


func nearby(pc: Vector2) -> Dictionary:
	if absf(pc.y - (WorksPlan.WALK + 0.5) * C) > 24.0:
		return {}
	var x := floori(pc.x / C)
	var label := ""
	for at in range(x - 1, x + 2):
		if absf((at + 0.5) * C - pc.x) > 21.0:
			continue
		if at in plan.switches or at in WorksPlan.LAUNCH:
			if state == READY:
				label = "RUN" if at in WorksPlan.LAUNCH else "TURN"
			elif state == FAILED:
				label = "RETRY"
		elif at in WorksPlan.PLATES and state == WON and lock == IDLE:
			label = "DROP"
		if label != "":
			return {"kind": "works", "label": label, "x": at}
	return {}


func use(x: int) -> void:
	if mine.ending:
		return
	if state == WON and lock == IDLE and x in WorksPlan.PLATES:
		lock = FALLING
		var cable: int = plan.cables[WorksPlan.PLATES.find(x)]
		for i in 3:
			if cable & (1 << i):
				var c: Vector2i = plan.drops[i] + Vector2i.DOWN
				mine.grid.set_mat(c.x, c.y, Cell.AIR)
	elif state == FAILED:
		Game.retry_works()
		return
	elif state == READY and x in WorksPlan.LAUNCH:
		state = FLOW
		WorksPlan.release(mine.grid, plan, mask, mine.sand)
		Audio.play("lift_ding")
	elif state == READY and x in plan.switches:
		mask = WorksPlan.toggle(plan, mask, plan.switches.find(x))
		Audio.play("ui_click")
	queue_redraw()


func after_step() -> void:
	if mine.ending:
		return
	if lock == FALLING:
		drop_ticks += 1
		if drop_ticks >= Balance.WORKS_DROP_TICKS:
			lock = MISSED
			queue_redraw()
	if state != FLOW:
		return
	ticks += 1
	var result := WorksPlan.measure(mine.grid, plan)
	if result != held:
		held = result
		queue_redraw()
	stable = stable + 1 if WorksPlan.satisfied(plan, mask, held) else 0
	if stable >= Balance.WORKS_HOLD:
		state = WON
		mine.refresh_orders()
	elif ticks >= Balance.WORKS_TICKS:
		state = FAILED
		Audio.play("ui_deny")
	else:
		return
	queue_redraw()


func _on_landed(cell: Vector2i) -> void:
	var index := WorksPlan.PLATES.find(cell.x)
	if lock != FALLING or index < 0 or cell.y != WorksPlan.BASE or mine.ending:
		return
	plated |= 1 << index
	if plated in WorksPlan.PAIRS:
		if plated == plan.pair:
			lock = PAID
			var order: Dictionary = Game.run.orders[0]
			order.reward += Balance.WORKS_BONUS
			order.text += " + pressure lock"
			Audio.play("relic")
		else:
			lock = MISSED
			Audio.play("ui_deny")
	queue_redraw()


func _channels(bits: int) -> String:
	var ids := PackedStringArray()
	for i in 3:
		if bits & (1 << i):
			ids.append(str(i + 1))
	return "+".join(ids)


func _tag(x: float, y: float, width: float, text: String, hue: Color, size := 10) -> void:
	HudSkin.frame(self, Rect2(x - width / 2, y - 10, width, 20), hue, false, 4)
	HudSkin.label(self, Vector2(x, y + 4), text, size, hue, true)


func _console(x: float, caption: String, color: Color, wheel := true) -> void:
	var base := Vector2(x, 284)
	draw_rect(Rect2(x - 5, 262, 10, 42), HudSkin.OUTLINE)
	draw_rect(Rect2(x - 3, 262, 6, 40), HudSkin.METAL)
	draw_rect(Rect2(x - 10, 300, 20, 4), HudSkin.METAL_LO)
	draw_circle(base, 12, HudSkin.OUTLINE)
	if wheel:
		draw_circle(base, 9, color, false, 3)
		for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(base, base + dir * 9, color, 2)
		draw_circle(base, 3, HudSkin.METAL_HI)
	else:
		draw_rect(Rect2(x - 7, 278, 14, 11), color.darkened(0.4))
		draw_rect(Rect2(x - 7, 278, 14, 7), color)
	_tag(x, 257, 54, caption, color)


## Mounted inside the HUD safe area, so neither status line gets cut off
## as the camera follows the player from the plant to the lock.
class Readout extends Control:
	var rig: WorksRig
	var last_key := []

	func _process(_delta: float) -> void:
		var key := [rig.state, rig.lock, rig.mine.player.position.x > 37 * C, rig.ticks / 60]
		if key != last_key:
			last_key = key
			queue_redraw()

	func _draw() -> void:
		var lock_side: bool = rig.mine.player.position.x > 37 * C
		var line := rig.message(lock_side)
		var col := HudSkin.GREEN if rig.state == WON else (HudSkin.RED if rig.state == FAILED else HudSkin.CYAN)
		var mid := size.x / 2
		var width := minf(512, size.x - 80)
		HudSkin.frame(self, Rect2(mid - width / 2, 5, width, 27), col, true)
		HudSkin.label(self, Vector2(mid, 22), line, 10 if width >= 490 else 9, col, true)


func message(lock_side: bool) -> String:
	if lock_side:
		var note := "Power the west machine first."
		if state == WON:
			note = "Drop one pair onto both OK pads."
			match lock:
				FALLING: note = "Releasing supports..."
				PAID: note = "Bonus ready. Extract to collect!"
				MISSED: note = "Missed. Main pay is safe. Exit west."
		return "PRESSURE LOCK   +%d CR    %s" % [Balance.WORKS_BONUS, note]
	var status := ""
	match plan.kind:
		"split": status = "Meet both marks. Avoid SPILL chutes."
		"weigh": status = "Open bins to match the exact load."
		"cast": status = "Flip linked gates. Open all three."
	match state:
		FLOW: status = "Checking the pour...  %d s" % ceili((Balance.WORKS_TICKS - ticks) * WorksPlan.DT)
		WON: status = "Power on! Extract or go east for bonus."
		FAILED: status = "Missed. Retry at a wheel or exit west."
	return "%s   #%d    %s" % [mine.mission_info().name, mine.seed_value, status]


func _rim(rect: Rect2) -> void:
	draw_rect(rect.grow(2), HudSkin.OUTLINE, false, 4)
	draw_rect(rect.grow(2), HudSkin.METAL, false, 2)
	for x in [rect.position.x - 2, rect.end.x + 2]:
		for y in [rect.position.y - 2, rect.end.y + 2]:
			draw_rect(Rect2(x - 3, y - 3, 6, 6), HudSkin.ORANGE_DK)
			draw_rect(Rect2(x - 1, y - 1, 2, 2), HudSkin.YELLOW)
	for h in range(8, int(rect.size.y), 8):
		draw_rect(Rect2(rect.position.x, rect.end.y - h, 4 if h % C == 0 else 2, 1), HudSkin.METAL_HI)


func _draw() -> void:
	var cyan := HudSkin.CYAN
	var amber := HudSkin.YELLOW
	var green := HudSkin.GREEN
	var tint := green if state == WON else (HudSkin.RED if state == FAILED else cyan)
	for i in plan.switches.size():
		var x: float = (plan.switches[i] + 0.5) * C
		var active: bool = (mask & (1 << i)) != 0
		var col := green if active else HudSkin.ORANGE
		var title := str(plan.loads[i])
		var mark := "OPEN" if active else "HOLD"
		var cap := mark
		match plan.kind:
			"split":
				mark = "RIGHT" if active else "LEFT"
				cap = mark
				col = cyan
			"cast":
				title = "TANK %d" % (i + 1)
				cap = _channels(plan.links[i])
			"weigh":
				title += " t"
		var gate: Array = plan.gates[i]
		var gx: float = (gate[0].x + gate[-1].x + 1) * C * 0.5
		var tank_width: int = 3 if plan.kind == "split" else gate.size()
		var depth: int = plan.loads[i] / tank_width
		_rim(Rect2(gate[0].x * C, (WorksPlan.SHUTTER - depth) * C, tank_width * C, depth * C))
		_tag(gx, 52, 56, title, amber)
		var span := Rect2(gate[0].x * C, 128, (gate[-1].x - gate[0].x + 1) * C, 16)
		if plan.kind == "split":
			span.position.x = gate[int(active)].x * C
			span.size.x = C
		draw_rect(span.grow(-1), col, false, 2)
		if state == READY and (active or plan.kind == "split"):
			var tip := span.get_center()
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-5, -3), tip + Vector2(5, -3), tip + Vector2(0, 4)]), col)
		if plan.kind == "cast":
			_tag(gx, 162, 54, mark, col)
		_console(x, "RETRY" if state == FAILED else cap, amber if plan.kind == "cast" else col)
	for i in plan.beds.size():
		var bed: Rect2i = plan.beds[i]
		_rim(Rect2(bed.position * C, bed.size * C))
		if plan.kind == "split":
			var y := bed.end.y * C - float(plan.targets[i] * C) / bed.size.x
			for x in [bed.position.x * C, bed.end.x * C - 9]:
				draw_rect(Rect2(x, y, 9, 2), amber)
		var amount: int = held[i] / WorksPlan.unit(plan.kind)
		var full: bool = amount >= plan.targets[i]
		var label := "%d/%d" % [amount, plan.targets[i]]
		if plan.kind == "weigh":
			label = "SCALE   " + label + " t"
			if amount > plan.targets[i]:
				label = "OVERLOAD  " + label
				full = false
		_tag(bed.get_center().x * C + (8 if bed.size.x % 2 else 0), 232,
			184 if plan.kind == "weigh" else 66, label, green if full else HudSkin.TEXT)
	if plan.kind == "split":
		for x in [13.5, 29.5]:
			_tag(x * C, 232, 54, "SPILL", HudSkin.MUTED, 9)
	for x in WorksPlan.LAUNCH:
		var action: String = ["RUN", "...", "DONE", "RETRY"][state]
		_console((x + 0.5) * C, action, green if state == READY else tint, false)
	_tag(5.5 * C, 232, 70, "EXIT", green)
	_tag(35.5 * C, 232, 70, "EXIT" if state == WON else "LOCKED", green if state == WON else HudSkin.MUTED)
	_draw_lock()


func _draw_lock() -> void:
	var col := HudSkin.CYAN if state == WON else HudSkin.MUTED
	for i in 3:
		var x: float = (WorksPlan.PLATES[i] + 0.5) * C
		var bit := 1 << i
		var target := (int(plan.pair) & bit) != 0
		var hue := HudSkin.GREEN if target else HudSkin.RED
		var top := float(plan.drops[i].y * C)
		for side in [-10, 10]:
			draw_line(Vector2(x + side, top), Vector2(x + side, 222), HudSkin.METAL, 2)
		draw_rect(Rect2(x - 10, 219, 20, 5), hue if plated & bit else hue.darkened(0.4))
		_tag(x, 232, 54, "%d %s" % [i + 1, "OK" if target else "X"], hue)
		_console(x, _channels(plan.cables[i]), col, false)
