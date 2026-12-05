## Performance benchmark (run by tools/perf/bench.sh): plays the real game
## through every phase and times every action, and reports what each costs.
##
## Per phase (menu, countdown, play, hold, freeze, pause, spill, game over...):
##  - CPU: the engine's process time per frame (average, 95th percentile,
##    worst) and our own breakdown (main.gd's ?prof marks: game logic, each
##    drawing layer, the panel);
##  - drawing: draw calls, primitives and canvas items per frame, and (with a
##    renderer) the time to render the screen and the board's viewport;
##  - frames: the frame-rate cap in force, whether the board re-renders, and
##    how many frames get drawn at all (the game only draws a frame when
##    something on screen changed: a still screen costs next to nothing);
##  - memory at the end: engine heap, objects, nodes, resources, orphans,
##    texture / buffer / video memory, and the process's resident memory.
## Per action (open a hatch, pick up / drop a pipe, Reveal, Freeze, pause,
## start a run, a fresh solver plan, a new row, the layout, a language
## switch...): its own time, and the worst frame right after it (deferred
## redraws).
## Then it plays several runs back to back and compares memory and object
## counts at the menu after each: anything that keeps growing is a leak.
##
## BENCH_OUT: where to write the results as JSON. BENCH_LONG: seconds of the
## long run (default 120).
extends SceneTree

var game
var out := {"phases": [], "actions": {}, "runs": [], "long": []}
var _samples := []          ## This phase's per-frame samples.
var _t_frame := 0
var _measure := false
var _last_plan_key = null


func _initialize() -> void:
	_run()


# --- sampling -----------------------------------------------------------------------

func _mem() -> Dictionary:
	var rss := 0
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)  # (Linux only.)
	while f != null and not f.eof_reached():
		var line := f.get_line()
		if line.begins_with("VmRSS:"):
			rss = int(line.split(":")[1].strip_edges().split(" ")[0]) * 1024
	return {
		"static_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"texture_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		"buffer_mb": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
		"video_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"rss_mb": rss / 1048576.0,
	}


## One frame: the monitors describe the frame that just finished. Frames run
## back to back (no frame cap here), so the time between two is what the
## frame cost: without a renderer, its CPU time.
func _sample() -> void:
	var s := {
		"calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"prims": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"items": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"setup": RenderingServer.get_frame_setup_time_cpu(),
		"rcpu": RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()),
		"rgpu": RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()),
		"bcpu": 0.0, "bgpu": 0.0,
		"cap": game.frame_cap() if game != null else 0,
		"board": 0,
		"plan": 0,
	}
	if game != null and game.world_vp != null:
		var rid: RID = game.world_vp.get_viewport_rid()
		s["bcpu"] = RenderingServer.viewport_get_measured_render_time_cpu(rid)
		s["bgpu"] = RenderingServer.viewport_get_measured_render_time_gpu(rid)
		s["board"] = 1 if game.world_vp.render_target_update_mode != SubViewport.UPDATE_DISABLED else 0
	if game != null and game.ai != null and game.ai.enabled:
		var key = game.ai._plan_key
		s["plan"] = 1 if key != _last_plan_key else 0
		_last_plan_key = key
	var now := Time.get_ticks_usec()
	s["proc"] = (now - _t_frame) / 1000.0
	_t_frame = now
	_samples.append(s)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		if _measure:
			_sample()
		if game != null:
			game._slow_for = 0.0   # (Software rendering is slow: don't let quality step down.)
			game._prof_timer = -1e12  # (We read the ?prof marks ourselves.)


static func _avg(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var t := 0.0
	for v in a:
		t += v
	return t / a.size()


static func _pct(a: Array, p: float) -> float:
	if a.is_empty():
		return 0.0
	var b := a.duplicate()
	b.sort()
	return b[mini(b.size() - 1, int(b.size() * p))]


## Runs `frames` frames of a phase and records it.
func phase(name: String, frames: int) -> void:
	BoardRenderer.prof = {"_": 0}
	_samples = []
	_measure = true
	_t_frame = Time.get_ticks_usec()
	await _frames(frames)
	_measure = false
	var ss := _samples.slice(2)  # (The first frames still carry the switch.)
	var col := func(k: String) -> Array: return ss.map(func(s): return float(s[k]))
	var prof := {}
	var n := maxi(1, _samples.size())
	for k in BoardRenderer.prof:
		if k != "_" and k != "init":
			prof[k] = int(BoardRenderer.prof[k]) / n
	var proc: Array = col.call("proc")
	var r := {
		"name": name, "frames": ss.size(),
		"proc_avg": _avg(proc), "proc_p95": _pct(proc, 0.95), "proc_max": _pct(proc, 1.0),
		"calls_avg": _avg(col.call("calls")), "calls_max": _pct(col.call("calls"), 1.0),
		"prims_avg": _avg(col.call("prims")), "items_avg": _avg(col.call("items")),
		"render_cpu": _avg(col.call("rcpu")), "render_gpu": _avg(col.call("rgpu")),
		"board_cpu": _avg(col.call("bcpu")), "board_gpu": _avg(col.call("bgpu")),
		"setup": _avg(col.call("setup")),
		"cap": int(_pct(col.call("cap"), 0.5)), "board_renders": _avg(col.call("board")),
		"plans_per_s": _avg(col.call("plan")) * 60.0,
		"drawn_pct": await _drawn_pct(),
		"ours": prof, "mem": _mem(),
		"state": game.State.keys()[game.state] if game != null else "",
		"rows": game.grid.row_count() if game != null else 0,
	}
	out.phases.append(r)
	var parts := []
	var keys := prof.keys()
	keys.sort_custom(func(a, b): return prof[a] > prof[b])
	for k in keys.slice(0, 6):
		parts.append("%s %d" % [k, prof[k]])
	var ours := 0
	for k in prof:
		ours += prof[k]
	r["ours_total"] = ours
	print("BENCH %-16s frame %5.2f ms (p95 %5.2f, max %6.2f) | ours %4d us | calls %4.0f | render %5.2f+%5.2f ms | cap %d | drawn %s | board %s%s | %s" % [
			name, r.proc_avg, r.proc_p95, r.proc_max, ours, r.calls_avg, r.render_cpu + r.board_cpu, r.render_gpu + r.board_gpu, r.cap,
			("%3.0f%%" % r.drawn_pct) if r.drawn_pct >= 0.0 else " n/a",
			"on" if r.board_renders > 0.5 else "off", (" | plans %.1f/s" % r.plans_per_s) if r.plans_per_s > 0.0 else "", ", ".join(parts)])


## How many frames get drawn: the game runs in low-processor mode, which
## skips drawing a frame when nothing on screen changed (the timed frames
## above are all drawn, so they compare). Run after the timed frames.
func _drawn_pct() -> float:
	if DisplayServer.get_name() == "headless":
		return -1.0  # (Nothing is drawn without a renderer.)
	OS.low_processor_usage_mode = true
	var d0 := Engine.get_frames_drawn()
	await _frames(30)
	OS.low_processor_usage_mode = false
	return (Engine.get_frames_drawn() - d0) / 30.0 * 100.0


## Times one action, then the worst of the next 3 frames (redraws it queued).
func act(name: String, fn: Callable) -> Variant:
	await _frames(2)
	var t0 := Time.get_ticks_usec()
	var res = fn.call()
	var dt := (Time.get_ticks_usec() - t0) / 1000.0
	var worst := 0.0
	var t := Time.get_ticks_usec()
	for i in 3:
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - t) / 1000.0)
		t = now
	if not out.actions.has(name):
		out.actions[name] = {"call": [], "next_frame": []}
	out.actions[name].call.append(dt)
	out.actions[name].next_frame.append(worst)
	return res


# --- finding things to tap ----------------------------------------------------------

func _find(pred: Callable) -> Vector2i:
	var g = game
	for r in range(g.grid.floor_row, g.grid.top_row + 1):
		for c in Tuning.COLS:
			if g.is_tile_visible(c, r) and pred.call(g.grid.get_tile(c, r), c, r):
				return Vector2i(c, r)
	return Vector2i(-1, -1)


# --- the run ------------------------------------------------------------------------

func _run() -> void:
	var m0 := _mem()
	var t0 := Time.get_ticks_usec()
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game._headless = true  # (No frame cap: frames run back to back, see _sample.)
	OS.low_processor_usage_mode = false
	Engine.max_fps = 0
	await process_frame
	var boot_ms := (Time.get_ticks_usec() - t0) / 1000.0
	await _frames(30)
	var m1 := _mem()
	out["boot"] = {"ms": boot_ms, "before": m0, "after": m1}
	print("BENCH boot: %.0f ms to the first frame; engine heap %.1f -> %.1f MB, objects %d -> %d, RSS %.0f -> %.0f MB" % [
			boot_ms, m0.static_mb, m1.static_mb, m0.objects, m1.objects, m0.rss_mb, m1.rss_mb])
	game.debug_prof = true
	if game.world_vp != null:
		RenderingServer.viewport_set_measure_render_time(game.world_vp.get_viewport_rid(), true)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var g = game
	var ui = g.ui

	# The menu.
	await phase("menu", 240)
	await act("layout (resize)", func():
		g._layout_dirty = true
		g._compute_layout())
	await act("language list open", func(): ui.show_languages())
	await phase("language list", 60)
	await act("language switch", func():
		Lang.set_language("ru")
		Lang.set_language("en"))
	ui.lang_screen.visible = false

	# A run of your own: the countdown, then taps.
	g.tutorial_pending = false
	await act("start run", func(): g.start_run(false))
	await phase("countdown", 90)
	for i in 4:
		var v := _find(func(t, c, r): return t.hidden)
		if v.x >= 0:
			await act("tap: open a hatch", func(): return g.try_place(v.x, v.y))
	for i in 3:
		var p := _find(func(t, c, r): return g.placement_mode(c, r) == "pick")
		if p.x < 0:
			break
		await act("tap: pick up a pipe", func(): return g.try_place(p.x, p.y))
		var d := _find(func(t, c, r): return g.placement_mode(c, r) == "drop" and Vector2i(c, r) != p)
		if d.x >= 0:
			await act("tap: drop the pipe", func(): return g.try_place(d.x, d.y))
	g.reveals = maxi(g.reveals, 3)
	await act("Reveal", func(): return g.use_reveal())
	await phase("after reveal", 60)
	g.go_to_title()
	await _frames(10)

	# Valvy plays: the solver, the water, the board scrolling.
	await act("start run (Valvy)", func(): g.start_run(true))
	while g.state != g.State.RUNNING:
		await _frames(1)
	await phase("play (Valvy)", 900)
	for i in 5:
		g.ai._plan_key = []
		await act("solver: fresh plan", func(): return g.ai._plan(g.ai._water()))
	await act("generate 40 rows", func(): g.gen.generate_until(g.grid, g.grid.top_row + 40))
	g.on_gauge(true)
	await phase("hold (fast)", 60)
	g.on_gauge(false)
	g.freezes = maxi(1, g.freezes)
	await act("Freeze", func(): return g.use_freeze())
	await phase("frozen", 180)
	await act("pause", func(): g.toggle_pause())
	await phase("paused", 120)
	await act("resume", func(): g.toggle_pause())
	await phase("play again", 120)

	# The leak: the spill, the game over panel, the second chance offer.
	g.ai.set_enabled(false)
	g.on_gauge(true)
	var k := 0
	while g.state != g.State.SPILL and g.state != g.State.GAMEOVER and k < 60 * 60:
		await _frames(1)
		k += 1
	g.on_gauge(false)
	if g.state == g.State.SPILL:
		await phase("spill (leak)", 60)
	while g.state != g.State.GAMEOVER and k < 60 * 90:
		await _frames(1)
		k += 1
	await phase("game over", 120)
	await act("second chance panel", func(): ui.show_second_chance())
	await phase("second chance", 60)
	await act("back to the menu", func(): g.go_to_title())
	await phase("menu again", 120)

	# Leaks: the same short run three times, memory at the menu after each.
	for run in 4:
		g.start_run(true)
		await _frames(60 * 6)
		g.ai.set_enabled(false)
		g.on_gauge(true)
		k = 0
		while g.state != g.State.GAMEOVER and k < 60 * 60:
			await _frames(1)
			k += 1
		g.on_gauge(false)
		g.go_to_title()
		await _frames(30)
		var mm := _mem()
		out.runs.append(mm)
		print("BENCH after run %d at the menu: heap %.2f MB, objects %d, nodes %d, resources %d, orphans %d, textures %.1f MB, RSS %.0f MB" % [
				run + 1, mm.static_mb, mm.objects, mm.nodes, mm.resources, mm.orphans, mm.texture_mb, mm.rss_mb])

	# A long climb: does memory stay flat as the rows go by?
	var long_s := float(OS.get_environment("BENCH_LONG")) if OS.get_environment("BENCH_LONG") != "" else 120.0
	g.start_run(true)
	for i in int(long_s / 10.0):
		await _frames(600)
		var mm := _mem()
		mm["height"] = g.height
		mm["rows"] = g.grid.row_count()
		mm["row_views"] = g.renderer.row_views.size()
		mm["state"] = g.State.keys()[g.state]
		out.long.append(mm)
		print("BENCH long %3d s: height %d, rows %d, row views %d, heap %.2f MB, objects %d, nodes %d, RSS %.0f MB (%s)" % [
				(i + 1) * 10, g.height, mm.rows, mm.row_views, mm.static_mb, mm.objects, mm.nodes, mm.rss_mb, mm.state])
		if g.state == g.State.GAMEOVER:
			g.start_run(true)

	print("")
	print("BENCH actions (ms: the call itself, avg / worst; then the worst frame right after):")
	for name in out.actions:
		var a: Dictionary = out.actions[name]
		print("BENCH   %-24s %7.2f / %7.2f  | next frame %6.2f" % [name, _avg(a.call), _pct(a.call, 1.0), _pct(a.next_frame, 1.0)])
	var path := OS.get_environment("BENCH_OUT")
	if path != "":
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify(out, "  "))
	print("BENCH DONE")
	quit()
