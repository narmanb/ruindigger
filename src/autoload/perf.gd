extends Node
## Performance recorder (Settings > Record performance). While a mine is
## running it samples every frame and keeps a compact log: one row per
## interval, plus every slow frame with what was going on. It only watches;
## it never changes how the game plays. When the run ends the report is kept
## in memory (COPY PERFORMANCE REPORT puts it on the clipboard) and written
## to a text file, so it can be sent from any phone and compared.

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
var rows: Array = []             # [t, zone, fps, avg_ms, worst_ms, phys_ms, water_ms, sand_ms, lava_ms, drops, wcells, sand, enemies, rocks, draws]
var spikes: Array = []           # [t, ms, zone, drops, sand, enemies, rocks]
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


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	frame_ms = PackedFloat32Array()
	_acc = 0.0
	_n = 0
	_worst = 0.0
	_phys = 0.0
	_sys_n = 0
	_row_span = INTERVAL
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
	}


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
	seconds += delta
	frames += 1
	_acc += delta
	_n += 1
	_worst = maxf(_worst, ms)
	_phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	if frame_ms.size() < 200000:
		frame_ms.append(ms)
	if ms >= SPIKE_MS and frames > 30 and spikes.size() < MAX_SPIKES:
		var c := _counts()
		spikes.append([seconds, ms, _zone(), c[0], c[2], c[3], c[4]])
	if _acc >= _row_span:
		_flush_row()


func _zone() -> String:
	var z: int = int(mine.get("presented_zone")) if mine.get("presented_zone") != null else 0
	return String(Balance.STRATUM_NAMES[clampi(z, 0, Balance.STRATUM_NAMES.size() - 1)]).substr(0, 4)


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
	var pn := maxi(1, _sys_n)
	rows.append([
		seconds, _zone(), float(n) / maxf(0.001, _acc), _acc * 1000.0 / n, _worst, _phys / n,
		float(_sys["water"]) / pn / 1000.0, float(_sys["sand"]) / pn / 1000.0, float(_sys["lava"]) / pn / 1000.0,
		c[0], c[1], c[2], c[3], c[4], int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
	])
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
		for k in [2, 3, 5, 6, 7, 8]:
			m[k] = (float(a[k]) + float(b[k])) * 0.5
		m[4] = maxf(float(a[4]), float(b[4]))
		for k in [9, 10, 11, 12, 13, 14]:
			m[k] = maxi(int(a[k]), int(b[k]))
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
	lines.append("memory: %.0f MB static   objects %d   nodes %d" % [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	lines.append("")
	lines.append("SLOW FRAMES (over %.0f ms): %d%s" % [SPIKE_MS, spikes.size(), " (list full)" if spikes.size() >= MAX_SPIKES else ""])
	lines.append("t_s,ms,zone,droplets,sand_moving,enemies,falling_rock")
	for s: Array in spikes:
		lines.append("%.1f,%.0f,%s,%d,%d,%d,%d" % [s[0], s[1], s[2], s[3], s[4], s[5], s[6]])
	lines.append("")
	lines.append("TIMELINE (one row per %.0f s)" % _row_span)
	lines.append("t_s,zone,fps,frame_ms,worst_ms,physics_ms,water_ms,sand_ms,lava_ms,droplets,water_cells,sand_moving,enemies,falling_rock,draw_calls")
	for r: Array in rows:
		lines.append("%.0f,%s,%.0f,%.1f,%.0f,%.1f,%.2f,%.2f,%.2f,%d,%d,%d,%d,%d,%d" % [r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10], r[11], r[12], r[13], r[14]])
	lines.append("END OF REPORT")
	return "\n".join(lines)


## Save under user://perf, and also in the app's own Documents folder on
## the device's shared storage where the platform gives us one.
func _save(text: String) -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")
	var name := "perf_%s_%s.txt" % [str(ProjectSettings.get_setting("application/config/version")), stamp]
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


## Put the newest report on the clipboard. Returns false if there is none.
func copy_report() -> bool:
	var text := build_report() if active and frames >= 60 else last_report
	if text == "":
		return false
	DisplayServer.clipboard_set(text)
	return true


func has_report() -> bool:
	return last_report != "" or (active and frames >= 60)
