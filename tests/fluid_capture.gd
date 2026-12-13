extends Node2D
## Fixed camera, real fluid solvers and game renderer. Run at --fixed-fps 30
## with -- scene=shelf|forge|dry low=0|1 frames=120 [out=/tmp/existing_dir].
## Capture and timing runs are separate. Both hash every simulation tick.

const SEED := 299084
var g := TerrainGrid.new(32, 18)
var water: WaterSim
var lava: LavaSim
var steam: SteamField
var scene := "shelf"
var output := ""
var frames := 120
var tick := 0
var frame := 0
var digest := HashingContext.new()
var elapsed: Array[int] = []
var draws: Array[int] = []
var last := 0
var initial := 0
var peak := 0
var falls := 0
var falls_up := 0
var farthest := 0
var heated := 0


func _ready() -> void:
	Game._fade_layer.hide()  # Standalone scene bypasses Game.goto().
	var args := {}
	for a in OS.get_cmdline_user_args():
		var p := a.split("=", true, 1)
		if p.size() == 2:
			args[p[0]] = p[1]
	scene = args.get("scene", "shelf")
	frames = int(args.get("frames", 120))
	output = args.get("out", "")
	Settings.values.low_effects = bool(int(args.get("low", 0)))
	Settings.values.camera_zoom = 1.4
	seed(SEED)
	digest.start(HashingContext.HASH_SHA256)
	g.stratum.fill(Balance.Z_FIRST if scene == "forge" else Balance.Z_DUST)
	g.flags.fill(Cell.F_DUG)
	for y in g.h:
		for x in g.w:
			if x <= 1 or x >= 30 or y < 2 or y >= 16:
				g.put(x, y, Cell.HARD)
	if scene == "shelf":
		for x in range(8, 30):
			g.put(x, 9, Cell.SOFT)
			g.put(x, 10, Cell.HARD)
			if x != 8:
				g.set_water(x, 8, 64)
			if x > 18:
				g.set_water(x, 7, 50)
		# A half-full pile supports water, just like the shelf in Dustworks.
		for x in range(12, 17):
			g.set_water(x, 8, 0)
			g.set_sand(x, 8, 16 - absi(x - 14) * 3)
			g.set_water(x, 7, 40)
		for x in range(9, 12):
			g.set_water(x, 7, 30)
		for x in range(17, 19):
			g.set_water(x, 7, 48)
		for y in range(5, 9):
			g.put(8, y, Cell.HARD)
		for x in range(2, 13):
			g.set_water(x, 15, 40)
		for x in range(13, 30):
			g.put(x, 15, Cell.SOFT)
	elif scene == "forge":
		for x in range(2, 14):
			for y in range(6, 12):
				g.put(x, y, Cell.HARD)
			for y in range(3, 6):
				g.set_lava(x, y, 64)
		for y in range(3, 6):
			g.put(14, y, Cell.HARD)
		for x in range(12, 20):
			g.put(x, 11, Cell.HARD)
		for x in range(2, 30):
			g.set_lava(x, 15, 64)
			g.set_lava(x, 14, 42)
	var camera := Camera2D.new()
	camera.position = Vector2(g.w, g.h) * 8
	camera.zoom = Vector2.ONE * 1.4
	add_child(camera)
	var glow := Node2D.new()
	add_child(glow)
	var terrain := TerrainView.new()
	add_child(terrain)
	terrain.setup(g, glow)
	water = WaterSim.new(g)
	water.pour_rng = RandomNumberGenerator.new()
	water.pour_rng.seed = SEED
	var w := WaterRenderer.new()
	add_child(w)
	w.setup(g, water, self)
	steam = SteamField.new(g)
	lava = LavaSim.new(g, water, steam)
	var l := LavaRenderer.new()
	add_child(l)
	l.setup(g, lava, steam, glow)
	initial = water.total() + lava.total()
	RenderingServer.frame_post_draw.connect(_capture)


func _physics_process(dt: float) -> void:
	tick += 1
	if tick == 13:
		if scene == "shelf":
			g.set_mat(8, 8, Cell.AIR)
			g.set_mat(8, 7, Cell.AIR)
			water.wake_all()
		elif scene == "forge":
			g.set_mat(14, 5, Cell.AIR)
			g.set_mat(14, 4, Cell.AIR)
			lava.wake_all()
	lava.update(dt)
	water.update(dt)
	peak = maxi(peak, water.drop_count())
	for i in water.drop_count():
		if water.drop_pos[i].y > 11 * 16.0:
			falls += 1
			if water.drop_vel[i].y < 0:
				falls_up += 1
	if scene == "forge":
		for y in range(6, 11):
			if g.get_lava(14, y) > 0:
				farthest = maxi(farthest, y)
				heated += 1
	digest.update(var_to_bytes([g.water, g.lava, g.sand, g.mat, water.drop_pos, water.drop_vel,
		water.drop_vol, water.drop_src, water.motion.cells, water.lost, lava.rock_formed]))


func _capture() -> void:
	var now := Time.get_ticks_usec()
	if frame >= 10:
		elapsed.append(now - last)
		draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	last = now
	if not output.is_empty():
		var image := get_viewport().get_texture().get_image()
		if image.save_png(output.path_join("%04d.png" % frame)) != OK:
			get_tree().quit(1)
			return
	frame += 1
	if frame != frames:
		return
	RenderingServer.frame_post_draw.disconnect(_capture)
	set_physics_process(false)
	var final := water.total() + lava.total()
	var success := initial == final and falls_up == 0 and elapsed.size() > 0
	if frames >= 120:
		success = success and (scene != "shelf" or falls > 0) and (scene != "forge" or farthest == 10)
	print("FLUID ", JSON.stringify({"scene": scene, "low": Settings.low_effects(), "seed": SEED,
		"frames": frames, "ticks": tick, "initial": initial, "final": final, "peak": peak,
		"falls": falls, "up": falls_up, "reach": farthest, "hot": heated,
		"state": digest.finish().hex_encode(), "ok": success, "us": elapsed, "draws": draws}))
	get_tree().quit(0 if success else 1)
