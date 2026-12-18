extends Node
## Performance recorder (Settings > Record performance). While a mine is
## running it samples every frame and keeps a compact log: one row per
## interval, plus every slow frame with what was going on. It only watches;
## it never changes how the game plays. When the run ends the report is kept
## in memory (COPY PERFORMANCE REPORT puts it on the clipboard, SAVE REPORT
## AS FILE opens the system's save dialog) and written to a text file, so it
## can be sent from any phone and compared.

signal exported(ok: bool, where: String)

const MAX_EVENTS := 300

const INTERVAL := 2.0            # seconds per row
const MAX_ROWS := 600            # ~20 minutes; after that rows are merged in pairs
const SPIKE_MS := 34.0           # a frame slower than this (under 30 fps) is logged
const MAX_SPIKES := 120

var last_load: Dictionary = {}
var active := false
var mine: Node
var last_report := ""            # the newest finished report
var last_path := ""              # where it was saved
var seconds := 0.0
var frames := 0
var rows: Array = []             # [t, zone, fps, avg_ms, worst_ms, phys_ms, water_ms, sand_ms, lava_ms, drops, wcells, sand, enemies, rocks, draws,
                                 #  scripts_ms, draw_ms, gpu_ms, redraws, lights_lit, lights, particles, glows, low_effects]
var spikes: Array = []           # [t, ms, zone, drops, sand, enemies, rocks, scripts_ms, phys_ms, draw_ms, gpu_ms, redraws]
var frame_ms: PackedFloat32Array = PackedFloat32Array()
var _last_us := 0
var _ticks := 0
var _peak_bytes := 0
var _acc := 0.0
var _n := 0
var _worst := 0.0
var _phys := 0.0
var _sys := {"water": 0.0, "sand": 0.0, "lava": 0.0, "stress": 0.0, "collision": 0.0}     # usec in this interval
var _sys_n := 0
var _sys_total := {"water": 0.0, "sand": 0.0, "lava": 0.0, "stress": 0.0, "collision": 0.0}
var _sys_worst := {"water": 0.0, "sand": 0.0, "lava": 0.0, "stress": 0.0, "collision": 0.0}
var _row_span := INTERVAL
var _start := {}
# Frame breakdown (ms summed over the row): main-thread scripts and nodes,
# render submission on the CPU, and GPU time where the driver reports it.
var _proc := 0.0
var _rcpu := 0.0
var _rgpu := 0.0
var _redraws_row := 0
var _redraws_last := 0
var _tot := {"proc": 0.0, "phys": 0.0, "rcpu": 0.0, "rgpu": 0.0}
var _tot_n := 0
var _lights: Array = []        # every Light2D added while recording
var _particles: Array = []     # every CPU/GPU particle emitter
var _measuring := false
var _bn := 0                   # frames in this row's breakdown sums
var events: Array = []          # [t, text]: blasts, zone changes, hazards (to line up with slow frames)
var _ticks_frame := 0           # physics ticks seen at the last frame
var _steps_max := 0             # most physics ticks run in one frame this row (catch-up)
var _steps_total_max := 0
var _export_text := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -1000000
	Settings.changed.connect(_on_settings)


## Turning the setting on in the middle of a dive starts recording at once;
## turning it off finishes the report so it can still be copied.
func _on_settings() -> void:
	if wanted() and not active:
		var m: Node = Game.current
		if is_instance_valid(m) and m.get("view") != null and m.get("grid") != null and m.is_inside_tree():
			begin(m)
	elif not wanted() and active:
		finish()


func wanted() -> bool:
	return bool(Settings.get_value("perf_record"))


## Start recording a mine. Does nothing unless the setting is on.
func begin(m: Node) -> void:
	if active:
		finish()
	if not wanted():
		return
	mine = m
	active = true
	seconds = 0.0
	frames = 0
	_ticks = 0
	_last_us = 0
	_peak_bytes = OS.get_static_memory_usage()
	rows.clear()
	spikes.clear()
	events.clear()
	_ticks_frame = 0
	_steps_max = 0
	_steps_total_max = 0
	frame_ms = PackedFloat32Array()
	_acc = 0.0
	_n = 0
	_worst = 0.0
	_phys = 0.0
	_sys_n = 0
	_row_span = INTERVAL
	_proc = 0.0
	_rcpu = 0.0
	_rgpu = 0.0
	_bn = 0
	_redraws_row = 0
	_redraws_last = int(m.view.redraw_count)
	for k in _tot:
		_tot[k] = 0.0
	_tot_n = 0
	_lights.clear()
	_particles.clear()
	for n in m.find_children("*", "Light2D", true, false):
		_lights.append(n)
	for n in m.find_children("*", "CPUParticles2D", true, false) + m.find_children("*", "GPUParticles2D", true, false):
		_particles.append(n)
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_measuring = true
	_hook_frames(true)
	for k in _sys:
		_sys[k] = 0.0
		_sys_total[k] = 0.0
		_sys_worst[k] = 0.0
	_start = {
		"bytes": _peak_bytes,
		"rebuilds": m.view.collision_rebuilds,
		"redraws": m.view.redraw_count,
		"time": Time.get_datetime_string_from_system(),
		"seed": int(Game.run.get("seed", 0)),
		"stage": String(Game.run.get("stage", "mine")),
		"mission": String(Game.run.get("mission", "")),
		"modifiers": ", ".join(PackedStringArray(Game.run.get("modifiers", []))),
		"contract": String(Game.run.get("contract", {}).get("name", "")),
	}


## Frame timing. Order within a frame: physics steps (physics_frame fires
## before each), process_frame, every node's _process (Perf runs first, the
## end marker last), deferred calls and canvas _draw, render and buffer swap,
## frame_post_draw. Draw time therefore includes waiting for vsync.
var _phys_start := 0
var _s_start := 0
var _s_end := 0
var _r_end := 0
var _f_phys := 0.0
var _f_scripts := 0.0
var _f_draw := 0.0
var _end_marker: Node


class EndMarker extends Node:
	var perf: Node

	func _process(_d: float) -> void:
		perf.set("_s_end", Time.get_ticks_usec())


func _hook_frames(on: bool) -> void:
	var tree := get_tree()
	if on:
		if not tree.physics_frame.is_connected(_on_physics_frame):
			tree.physics_frame.connect(_on_physics_frame)
			tree.process_frame.connect(_on_frame_start)
			RenderingServer.frame_post_draw.connect(_on_post_draw)
		if _end_marker == null:
			_end_marker = EndMarker.new()
			_end_marker.perf = self
			_end_marker.process_priority = 1000000
			_end_marker.process_mode = Node.PROCESS_MODE_ALWAYS
			add_child(_end_marker)
		_phys_start = 0
		_s_start = 0
		_s_end = 0
		_r_end = 0
	elif tree.physics_frame.is_connected(_on_physics_frame):
		tree.physics_frame.disconnect(_on_physics_frame)
		tree.process_frame.disconnect(_on_frame_start)
		RenderingServer.frame_post_draw.disconnect(_on_post_draw)


func _on_physics_frame() -> void:
	if _phys_start == 0:
		_phys_start = Time.get_ticks_usec()


func _on_frame_start() -> void:
	var now := Time.get_ticks_usec()
	_f_phys = (now - _phys_start) / 1000.0 if _phys_start > 0 else 0.0
	if _s_start > 0 and _s_end >= _s_start and _r_end >= _s_end:
		_f_scripts = (_s_end - _s_start) / 1000.0
		_f_draw = (_r_end - _s_end) / 1000.0
	else:
		_f_scripts = 0.0
		_f_draw = 0.0
	_s_start = now
	_phys_start = 0


func _on_post_draw() -> void:
	_r_end = Time.get_ticks_usec()


func _on_node_added(n: Node) -> void:
	if n is Light2D:
		_lights.append(n)
	elif n is CPUParticles2D or n is GPUParticles2D:
		_particles.append(n)


func _stop_measuring() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	_hook_frames(false)
	if _measuring:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), false)
		_measuring = false


## [lights lit in view, lights alive, particle emitters emitting in view,
## glow sprites in view]. Run once per row, not per frame.
func _effects() -> Array:
	var vp := get_viewport()
	var view := Rect2(vp.get_canvas_transform().affine_inverse() * Vector2.ZERO,
			vp.get_visible_rect().size / vp.get_canvas_transform().get_scale()).grow(96.0)
	var lit := 0
	var alive: Array = []
	for l in _lights:
		if is_instance_valid(l):
			alive.append(l)
			var light := l as Light2D
			if light.enabled and light.is_visible_in_tree() and view.has_point(light.global_position):
				lit += 1
	_lights = alive
	var emitting := 0
	var parts: Array = []
	for e in _particles:
		if is_instance_valid(e):
			parts.append(e)
			var n2 := e as Node2D
			if bool(e.get("emitting")) and n2.is_visible_in_tree() and view.has_point(n2.global_position):
				emitting += 1
	_particles = parts
	var glows := 0
	var gr = mine.get("glow_root")
	if gr is Node2D:
		for c in (gr as Node2D).get_children():
			if c is Node2D and not c is TerrainView.GlowChunk and (c as Node2D).visible and view.has_point((c as Node2D).global_position):
				glows += 1
	return [lit, _lights.size(), emitting, glows]


## From Game.goto through Mine._ready, including outgoing fade, teardown
## and handoff. The player is live at this point; fade-in is cosmetic.
func record_load(generation: int, construction: int, playable: int, loading_frames: int) -> void:
	last_load = {"generation_us": generation, "construction_us": construction,
			"playable_us": playable, "loading_frames": loading_frames}
	if active:
		_start["load"] = last_load


## Time one system's update (Mine calls this around water, sand and lava).
func add_time(system: String, usec: int) -> void:
	if not active:
		return
	_sys[system] = float(_sys[system]) + usec
	_sys_total[system] = float(_sys_total[system]) + usec
	_sys_worst[system] = maxf(float(_sys_worst[system]), float(usec))


func physics_tick() -> void:
	if active:
		_sys_n += 1
		_ticks += 1


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_RESUMED:
		_last_us = 0


func _process(_delta: float) -> void:
	if not active:
		return
	if get_tree().paused or not is_instance_valid(mine):
		_last_us = 0
		return
	# Engine delta can be clamped during a stall. Measure actual intervals
	# between callbacks, excluding the first frame and gaps over a pause.
	var now := Time.get_ticks_usec()
	var prior := _last_us
	_last_us = now
	if prior == 0:
		return
	var delta := (now - prior) / 1000000.0
	var ms := delta * 1000.0
	var steps := _ticks - _ticks_frame
	_ticks_frame = _ticks
	_steps_max = maxi(_steps_max, steps)
	_steps_total_max = maxi(_steps_total_max, steps)
	seconds += delta
	frames += 1
	_acc += delta
	_n += 1
	_worst = maxf(_worst, ms)
	# This interval is the last frame's scripts and draw plus this frame's
	# physics, timed by _on_frame_start (Engine monitors only refresh once a
	# second, too slowly for single frames).
	var ph := _f_phys
	var pr := _f_scripts
	var rc := _f_draw
	var rg := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	if frames > 30:
		_phys += ph
		_proc += pr
		_rcpu += rc
		_rgpu += rg
		_bn += 1
		_tot.phys += ph
		_tot.proc += pr
		_tot.rcpu += rc
		_tot.rgpu += rg
		_tot_n += 1
	var rd := int(mine.view.redraw_count) if is_instance_valid(mine.view) else _redraws_last
	var frame_redraws := rd - _redraws_last
	_redraws_last = rd
	_redraws_row += frame_redraws
	if frame_ms.size() < 200000:
		frame_ms.append(ms)
	if ms >= SPIKE_MS and frames > 30 and spikes.size() < MAX_SPIKES:
		var c := _counts()
		spikes.append([seconds, ms, _zone(), c[0], c[2], c[3], c[4], pr, ph, rc, rg, frame_redraws])
	if _acc >= _row_span:
		_flush_row()


func _zone() -> String:
	var z: int = int(mine.get("presented_zone")) if mine.get("presented_zone") != null else 0
	return String(Balance.STRATUM_NAMES[clampi(z, 0, Balance.STRATUM_NAMES.size() - 1)]).substr(0, 4)


## The digger's cell, so a slow stretch can be found on the map.
func _where() -> Array:
	var pl = mine.get("player")
	if pl == null or not is_instance_valid(pl):
		return [-1, -1]
	var c: Vector2i = mine.grid.world_to_cell(pl.global_position)
	return [c.x, c.y]


## Something worth lining up with slow frames (a blast, a zone change, a
## hazard starting). Cheap and bounded; ignored when not recording.
func note(text: String) -> void:
	if active and events.size() < MAX_EVENTS:
		events.append([seconds, text])


## [droplets, active water cells, moving sand cells, enemies, falling rocks]
func _counts() -> Array:
	var w = mine.get("water")
	var s = mine.get("sand")
	var col = mine.get("collapse")
	var en: Array = mine.get("enemies") if mine.get("enemies") != null else []
	return [
		w.drop_count() if w else 0,
		w.active.size() if w else 0,
		s.active.size() if s else 0,
		en.size(),
		(col.falling.size() + col.boulders.size()) if col else 0,
	]


func _flush_row() -> void:
	_peak_bytes = maxi(_peak_bytes, OS.get_static_memory_usage())
	var c := _counts()
	var n := maxi(1, _n)
	var bn := maxi(1, _bn)
	var pn := maxi(1, _sys_n)
	rows.append([
		seconds, _zone(), float(n) / maxf(0.001, _acc), _acc * 1000.0 / n, _worst, _phys / bn,
		float(_sys["water"]) / pn / 1000.0, float(_sys["sand"]) / pn / 1000.0, float(_sys["lava"]) / pn / 1000.0,
		c[0], c[1], c[2], c[3], c[4], int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		_proc / bn, _rcpu / bn, _rgpu / bn, _redraws_row,
	] + _effects() + [1 if Settings.low_effects() else 0] + _where() + [
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), OS.get_static_memory_usage() / 1048576.0, _steps_max,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
	])
	_steps_max = 0
	_bn = 0
	_proc = 0.0
	_rcpu = 0.0
	_rgpu = 0.0
	_redraws_row = 0
	_acc = 0.0
	_n = 0
	_worst = 0.0
	_phys = 0.0
	_sys_n = 0
	for k in _sys:
		_sys[k] = 0.0
	if rows.size() > MAX_ROWS:
		_merge_rows()


## Keep long sessions bounded: fold neighbouring rows together and double the
## interval from here on.
func _merge_rows() -> void:
	var out: Array = []
	for i in range(0, rows.size() - 1, 2):
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		var m: Array = b.duplicate()
		for k in [2, 3, 5, 6, 7, 8, 15, 16, 17]:
			m[k] = (float(a[k]) + float(b[k])) * 0.5
		m[4] = maxf(float(a[4]), float(b[4]))
		for k in [27, 29]:
			if k < m.size():
				m[k] = maxf(float(a[k]), float(b[k]))
		for k in [9, 10, 11, 12, 13, 14, 19, 20, 21, 22, 23, 26, 28]:
			m[k] = maxi(int(a[k]), int(b[k]))
		m[18] = int(a[18]) + int(b[18])
		out.append(m)
	rows = out
	_row_span *= 2.0


## Stop recording, build the report and save it. Returns the report text.
func finish() -> String:
	if not active:
		return last_report
	if _n > 0 and is_instance_valid(mine):
		_flush_row()
	active = false
	_stop_measuring()
	if frames < 60:
		mine = null
		return last_report       # too short to mean anything
	last_report = build_report()
	last_path = _save(last_report)
	mine = null
	return last_report


func _pct(sorted: PackedFloat32Array, p: float) -> float:
	if sorted.is_empty():
		return 0.0
	return sorted[clampi(ceili(sorted.size() * p) - 1, 0, sorted.size() - 1)]


func build_report() -> String:
	var sorted := frame_ms.duplicate()
	sorted.sort()
	var total := 0.0
	var over_budget := 0
	var slow30 := 0
	var slow20 := 0
	for v in frame_ms:
		total += v
		if v > 1000.0 / 60.0:
			over_budget += 1
		if v > 33.4:
			slow30 += 1
		if v > 50.0:
			slow20 += 1
	var nf := maxi(1, frame_ms.size())
	var avg := total / nf
	var lines: Array = []
	lines.append("RUIN DIGGER PERFORMANCE REPORT")
	lines.append("version %s   recorded %s" % [str(ProjectSettings.get_setting("application/config/version")), _start.get("time", "")])
	lines.append("device: %s | %s %s | %s x%d | %s" % [OS.get_model_name(), OS.get_name(), OS.get_version(), OS.get_processor_name(), OS.get_processor_count(), RenderingServer.get_video_adapter_name()])
	var win := DisplayServer.window_get_size()
	lines.append("screen: %dx%d   refresh %.0f Hz   renderer %s" % [win.x, win.y, DisplayServer.screen_get_refresh_rate(), str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "?"))])
	lines.append("settings: sand_physics=%d low_effects=%s fps_30=%s camera_zoom=%.2f touch=%s" % [int(Settings.get_value("sand_physics")), str(Settings.get_value("low_effects")), str(Settings.get_value("fps_30")), float(Settings.get_value("camera_zoom")), InputSetup.last_device])
	lines.append("run: stage=%s%s seed=%d   length %.0f s   %d frames" % [_start.get("stage", ""), (" mission=" + String(_start["mission"])) if String(_start.get("mission", "")) != "" else "", int(_start.get("seed", 0)), seconds, frames])
	lines.append("contract: %s   modifiers: %s   generator V%d" % [_start.get("contract", ""), _start.get("modifiers", "") if String(_start.get("modifiers", "")) != "" else "none", int(Game.run.get("generation_version", 0))])
	var vp := get_viewport().get_visible_rect().size
	lines.append("engine: max_fps %d   vsync %d   physics %d Hz   viewport %dx%d   physics steps in one frame, most %d" % [
		Engine.max_fps, DisplayServer.window_get_vsync_mode(), Engine.physics_ticks_per_second, int(vp.x), int(vp.y), _steps_total_max])
	if _start.has("load"):
		var timings: Dictionary = _start.load
		lines.append("load (ms): generation %.1f | construction %.1f | time to playable %.1f | loading frames %d" % [
			timings.generation_us / 1000.0, timings.construction_us / 1000.0, timings.playable_us / 1000.0, timings.loading_frames])
	lines.append("")
	lines.append("SUMMARY")
	lines.append("fps: average %.1f | typical (median) %.1f | 1%% low %.1f | worst frame %.0f ms" % [1000.0 / maxf(0.01, avg), 1000.0 / maxf(0.01, _pct(sorted, 0.5)), 1000.0 / maxf(0.01, _pct(sorted, 0.99)), _pct(sorted, 1.0)])
	lines.append("frames under 30 fps: %.2f%% (%d)   under 20 fps: %.2f%% (%d)" % [100.0 * slow30 / nf, slow30, 100.0 * slow20 / nf, slow20])
	lines.append("wall intervals (ms), first %d samples: p50 %.2f | p95 %.2f | p99 %.2f | max %.2f | over 16.67 ms %.1f%%" % [
		frame_ms.size(), _pct(sorted, 0.5), _pct(sorted, 0.95), _pct(sorted, 0.99), _pct(sorted, 1.0), over_budget * 100.0 / nf])
	var tn := maxi(1, _tot_n)
	var gpu_avg: float = _tot.rgpu / tn
	lines.append("frame breakdown, average ms: physics %.2f | scripts %.2f | draw %.2f | gpu %s" % [
		_tot.phys / tn, _tot.proc / tn, _tot.rcpu / tn,
		("%.2f" % gpu_avg) if gpu_avg > 0.0 else "n/a (driver gives no gpu timing)"])
	lines.append("  (draw = canvas redraws, terrain chunk recording, rendering and the wait for vsync; at 60 Hz a frame that is mostly draw is GPU or fill bound)")
	var ticks := maxi(1, _ticks)
	var current := OS.get_static_memory_usage()
	lines.append("static memory (MiB) start %.2f | sampled peak %.2f | current %.2f" % [
		_start.bytes / 1048576.0, maxi(_peak_bytes, current) / 1048576.0, current / 1048576.0])
	if is_instance_valid(mine) and is_instance_valid(mine.view):
		lines.append("terrain: %d ticks | %d chunk redraws | %d collision rebuilds | collision total %.2f ms, worst batch %.2f ms" % [
			_ticks, mine.view.redraw_count - _start.redraws, mine.view.collision_rebuilds - _start.rebuilds,
			_sys_total.collision / 1000.0, _sys_worst.collision / 1000.0])
		var eco: Ecosystem = mine.ecosystem
		lines.append("enemy paths: searches %d | cache hits %d | deferred %d | peak searches per tick %d" % [
			eco.searches, eco.hits, eco.deferred, eco.peak])
	lines.append("per physics tick, average / worst (ms): water %.2f / %.1f | sand %.2f / %.1f | lava %.2f / %.1f" % [
		float(_sys_total["water"]) / ticks / 1000.0, float(_sys_worst["water"]) / 1000.0,
		float(_sys_total["sand"]) / ticks / 1000.0, float(_sys_worst["sand"]) / 1000.0,
		float(_sys_total["lava"]) / ticks / 1000.0, float(_sys_worst["lava"]) / 1000.0])
	if is_instance_valid(mine) and mine.get("collapse") and mine.collapse.stress:
		var stress: StructuralStress = mine.collapse.stress
		lines.append("rock stress mode %d   average / worst ms %.4f / %.3f   checks %d   peak queue %d   overflow %d   warned %d   fell %d" % [
			stress.level, _sys_total.stress / ticks / 1000.0, _sys_worst.stress / 1000.0, stress.checks,
			stress.peak_queue, stress.overflow, stress.warned, stress.dropped])
	lines.append("memory: %.0f MB static   video %.0f MB   textures %.0f MB   objects %d   nodes %d" % [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	lines.append("")
	lines.append("SLOW FRAMES (over %.0f ms): %d%s" % [SPIKE_MS, spikes.size(), " (list full)" if spikes.size() >= MAX_SPIKES else ""])
	lines.append("t_s,ms,zone,droplets,sand_moving,enemies,falling_rock,scripts_ms,physics_ms,draw_ms,gpu_ms,chunk_redraws")
	for s: Array in spikes:
		lines.append("%.1f,%.0f,%s,%d,%d,%d,%d,%.1f,%.1f,%.1f,%.1f,%d" % s)
	lines.append("")
	lines.append("EVENTS: %d%s" % [events.size(), " (list full)" if events.size() >= MAX_EVENTS else ""])
	lines.append("t_s,event")
	for e: Array in events:
		lines.append("%.1f,%s" % e)
	lines.append("")
	lines.append("TIMELINE (one row per %.0f s)" % _row_span)
	lines.append("t_s,zone,fps,frame_ms,worst_ms,physics_ms,water_ms,sand_ms,lava_ms,droplets,water_cells,sand_moving,enemies,falling_rock,draw_calls,scripts_ms,draw_ms,gpu_ms,chunk_redraws,lights_in_view,lights_total,particles_in_view,glows_in_view,low_effects,cell_x,cell_y,nodes,static_mb,most_physics_steps,video_mb")
	for r: Array in rows:
		lines.append("%.0f,%s,%.0f,%.1f,%.0f,%.1f,%.2f,%.2f,%.2f,%d,%d,%d,%d,%d,%d,%.2f,%.2f,%.2f,%d,%d,%d,%d,%d,%d,%d,%d,%d,%.0f,%d,%.0f" % r)
	lines.append("END OF REPORT")
	return "\n".join(lines)


## Save under user://perf, and also in the app's own Documents folder on
## the device's shared storage where the platform gives us one.
func _file_name() -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")
	return "ruindigger_perf_%s_%s.txt" % [str(ProjectSettings.get_setting("application/config/version")), stamp]


func _save(text: String) -> String:
	var name := _file_name()
	var saved := ""
	var dirs: Array = ["user://perf"]
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS, false)
	if docs != "":
		dirs.append(docs.path_join("RuinDigger"))
	for d: String in dirs:
		if DirAccess.make_dir_recursive_absolute(d) != OK and not DirAccess.dir_exists_absolute(d):
			continue
		var f := FileAccess.open(d.path_join(name), FileAccess.WRITE)
		if f:
			f.store_string(text)
			f.close()
			saved = ProjectSettings.globalize_path(d.path_join(name))
	return saved


func current_report() -> String:
	return build_report() if active and frames >= 60 else last_report


## Put the newest report on the clipboard. Returns false if there is none.
func copy_report() -> bool:
	var text := current_report()
	if text == "":
		return false
	DisplayServer.clipboard_set(text)
	return true


## Save the newest report as a .txt wherever the player picks: the system's
## own save dialog where there is one (Android: any folder, Drive, Downloads),
## otherwise Godot's file dialog under `host`. The result comes back through
## `exported`. Returns false if there is no report yet.
func export_report(host: Node) -> bool:
	_export_text = current_report()
	if _export_text == "":
		return false
	var name := _file_name()
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		var err := DisplayServer.file_dialog_show("Save performance report", OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS), name, false,
			DisplayServer.FILE_DIALOG_MODE_SAVE_FILE, PackedStringArray(["*.txt;Text file"]), _on_export_picked)
		if err == OK:
			return true
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	fd.current_file = name
	fd.filters = PackedStringArray(["*.txt;Text file"])
	fd.process_mode = Node.PROCESS_MODE_ALWAYS
	fd.file_selected.connect(func(p: String) -> void:
		_on_export_picked(true, PackedStringArray([p]), 0)
		fd.queue_free())
	fd.canceled.connect(func() -> void:
		_on_export_picked(false, PackedStringArray(), 0)
		fd.queue_free())
	host.add_child(fd)
	fd.popup_centered_ratio(0.85)
	return true


func _on_export_picked(ok: bool, paths: PackedStringArray, _filter: int) -> void:
	if not ok or paths.is_empty():
		exported.emit(false, "")
		return
	var path := paths[0]
	if not path.begins_with("content://") and path.get_extension() == "":
		path += ".txt"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		exported.emit(false, path)
		return
	f.store_string(_export_text)
	f.close()
	exported.emit(true, path)


## A "SAVE REPORT AS FILE" button that reports how it went on itself.
func save_button(host: Node, min_w: float = 240.0) -> Button:
	var b := UIKit.button("SAVE REPORT AS FILE", func() -> void: pass, min_w)
	b.pressed.connect(func() -> void:
		if export_report(host):
			b.text = "CHOOSE WHERE TO SAVE..."
			Audio.play("ui_confirm")
		else:
			b.text = "NO REPORT YET - PLAY A LITTLE FIRST"
			Audio.play("ui_deny"))
	var shown := func(ok: bool, _where: String) -> void:
		if is_instance_valid(b):
			b.text = "SAVED" if ok else "NOT SAVED - TRY AGAIN"
	exported.connect(shown)
	b.tree_exited.connect(func() -> void:
		if exported.is_connected(shown):
			exported.disconnect(shown))
	return b


func has_report() -> bool:
	return last_report != "" or (active and frames >= 60)
