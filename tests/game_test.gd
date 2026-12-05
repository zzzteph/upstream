## Integration test: drives the real main scene through input events.
## Run from the project folder (fixed fps makes it deterministic and fast):
##   godot --headless --fixed-fps 60 --script res://tests/game_test.gd
extends SceneTree

const P := preload("res://scripts/pieces.gd")

var game
var failures := 0
var checks := 0
var proc_times: Array = []


func _initialize() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	_run.call_deferred()


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		push_error("FAIL: " + msg)
		print("FAIL: ", msg)


## A run where the water fills a straight pipe above the pump and then
## leaks into a rock; returns once it's over (game over or the offer).
func leak_at_rock() -> void:
	game.start_run()
	await frames(1)
	var t1: Tile = game.grid.get_tile(3, 1)
	t1.hidden = false
	t1.kind = Tile.EMPTY
	t1.clear_pipe()
	t1.set_item(P.V)
	var t2: Tile = game.grid.get_tile(3, 2)
	t2.hidden = false
	t2.clear_pipe()
	t2.kind = Tile.ROCK
	t2.piece = -1
	game.grid.touch(1)
	game.grid.touch(2)
	game._start_flow()
	game.activate_fast_forward()
	var g := 0
	while game.state != game.State.GAMEOVER and g < 60 * 20:
		await frames(1)
		g += 1


## A run with a straight pipe up column 3 from the pump to as high as the
## board goes (up to row 16) and a rock above it; returns the top pipe's row
## once the water has leaked (the offer is up).
func leak_high() -> int:
	game.start_run()
	await frames(1)
	var n := mini(16, game.grid.top_row - 1)
	for r in range(1, n + 1):
		var t: Tile = game.grid.get_tile(3, r)
		t.hidden = false
		t.kind = Tile.EMPTY
		t.clear_pipe()
		t.set_item(P.V)
		game.grid.touch(r)
	var rock: Tile = game.grid.get_tile(3, n + 1)
	rock.hidden = false
	rock.clear_pipe()
	rock.kind = Tile.ROCK
	rock.piece = -1
	game.grid.touch(n + 1)
	game._start_flow()
	game.activate_fast_forward()
	var g := 0
	while game.state != game.State.GAMEOVER and g < 60 * 60:
		await frames(1)
		g += 1
	return n


func frames(n: int) -> void:
	for i in n:
		await process_frame
		proc_times.append(Performance.get_monitor(Performance.TIME_PROCESS))


func click(pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	ev.global_position = pos
	root.push_input(ev, true)
	var up := ev.duplicate()
	up.pressed = false
	root.push_input(up, true)


func press_at(pos: Vector2, down := true) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = pos
	ev.global_position = pos
	root.push_input(ev, true)


func key_state(k: int, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.pressed = down
	root.push_input(ev, true)


func key(k: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.pressed = true
	root.push_input(ev, true)
	var up := ev.duplicate()
	up.pressed = false
	root.push_input(up, true)


func tile_center(c: int, r: int) -> Vector2:
	return game.renderer.tile_rect(c, r).get_center() - game.cam.offset


## Keep the spine laid just ahead of the goo (the "perfect player").
func lay_spine_ahead(rows_ahead := 6) -> void:
	var r0: int = game.flow.row
	for r in range(maxi(1, r0 - 1), r0 + rows_ahead):
		if not game.gen.spine_needs.has(r):
			continue
		var need: Dictionary = game.gen.spine_needs[r]
		for c in need:
			var t: Tile = game.grid.get_tile(c, r)
			if t != null and t.is_free():
				game.debug_set_piece(c, r, P.piece_for(need[c][0], need[c][1]))


func _run() -> void:
	await frames(3)
	game.tutorial_pending = false  # The walkthrough has its own test below.
	var S = game.State
	# The classic (piece queue) mode is tested first; unlock mode further down.
	game.mode = "classic"
	game.go_to_title()
	await frames(1)
	check(game.state == S.TITLE, "starts on the title screen")
	check(game.ui.title_screen.visible, "title overlay visible")

	# --- the menu: best score, NEW GAME and Valvy pumping water; clicking elsewhere does nothing ---
	var screen := Rect2(Vector2.ZERO, game.view_size)
	var ng: Button = game.ui.new_game_button
	var bot: Mascot = game.ui.mascot
	await frames(2)
	check(ng.is_visible_in_tree() and screen.encloses(ng.get_global_rect()) and ng.text == "NEW GAME", "the menu shows NEW GAME on screen")
	var logo: StationLogo = game.ui.logo
	var gauge_at: Vector2 = logo.get_global_rect().position + logo.gauge_center()
	check(bot.is_visible_in_tree() and bot.drawn_rect().has_point(gauge_at) and not bot.drawn_rect().intersects(ng.get_global_rect()),
			"Valvy, the mascot, is the gauge on the UPSTREAM nameplate (and its tap target sits on it)")
	check(not "solver_button" in game.ui, "no SOLVER button: Valvy is the way in")
	var ver: Label = game.ui.version_label
	var want_ver := str(ProjectSettings.get_setting("application/config/version", "dev"))
	check(ver.is_visible_in_tree() and ver.text == ("dev" if want_ver == "dev" else "v" + want_ver) and screen.encloses(ver.get_global_rect())
			and not ver.get_global_rect().intersects(ng.get_global_rect()), "the menu shows the version (%s)" % ver.text)
	var bd = game.ui.title_screen.get_child(0)
	var lv0: float = bd.fill_level()
	check(is_equal_approx(logo.level, lv0) or absf(logo.level - lv0) < 0.02, "its needle shows how full the menu's pipes are")
	var one_at_a_time := true
	var rising := 0
	var last := lv0
	for i in 40:
		await frames(1)
		# Loops before the one filling are full, the ones after it dry.
		var partial := 0
		var dry_seen := false
		for k in bd._paths.size():
			var f: float = bd.filled_cells(k) / float((bd._paths[k] as Array).size())
			if f > 0.0 and f < 1.0:
				partial += 1
			one_at_a_time = one_at_a_time and not (dry_seen and f > 0.0)
			dry_seen = dry_seen or f <= 0.0
		one_at_a_time = one_at_a_time and partial <= 1
		if bd.fill_level() > last + 0.0001:
			rising += 1
		last = bd.fill_level()
	var t_saved: float = bd.time
	bd.time = bd._fill_time() * 0.5 * float((bd._paths[0] as Array).size()) / bd._total
	var first_only: bool = bd.filled_cells(0) > 0.0 and bd.filled_cells(1) == 0.0
	var gx: float = bd._gauge.x
	var nearest := true
	for k in range(1, bd._paths.size()):
		nearest = nearest and absf(bd._cell_center(bd._paths[0][0]["c"]).x - gx) <= absf(bd._cell_center(bd._paths[k][0]["c"]).x - gx)
	bd.time = t_saved
	check(one_at_a_time and first_only and nearest,
			"the water goes round the loops one after another, starting with the one over the gauge (not all at once)")
	check(rising >= 20 or bd._cycle().y < 1.0, "the needle rises steadily with the water, no twitching (%d of 40 frames up)" % rising)
	bd.time = bd._fill_time() - 0.001
	check(bd.fill_level() > 0.99, "it reaches the top of the dial as the water gets back into the plate")
	bd.time = bd._fill_time() + bd._pause_time() * 0.99
	check(bd.fill_level() < 0.05, "and eases back down as they drain")
	# Valvy is the pump: closed loops out of the nameplate's top, round the
	# menu's text and back into it from below.
	var pr: Rect2 = logo.plate_rect()
	var plate_g := Rect2(logo.get_global_rect().position + pr.position, pr.size)
	var texts: Array = [game.ui.best_label.get_parent().get_global_rect(), game.ui.lang_button.get_global_rect(), ver.get_global_rect()]
	var loops_ok := true
	var pipes_clear := true
	var pipes_up := false
	var pipes_down := false
	for path in bd._paths:
		loops_ok = loops_ok and plate_g.has_point(bd._cell_center(path[0]["c"])) and plate_g.has_point(bd._cell_center(path.back()["c"]))
		for i in range(2, path.size() - 2):
			var ctr: Vector2 = bd._cell_center(path[i]["c"])
			pipes_up = pipes_up or ctr.y < plate_g.position.y - bd._cell
			pipes_down = pipes_down or ctr.y > plate_g.end.y + bd._cell
			var cr := Rect2(ctr - Vector2.ONE * bd._cell * 0.25, Vector2.ONE * bd._cell * 0.5)
			for t in texts:
				pipes_clear = pipes_clear and not cr.intersects(t)
	check(bd._paths.size() >= 2 and loops_ok and pipes_up and pipes_down and pipes_clear,
			"the menu's %d pipe loops leave the nameplate and come back into it, above and below it, clear of the text" % bd._paths.size())

	# --- a camera cutout / rounded corners: the safe area keeps the UI clear of them ---
	game._safe_override = [44.0, 0.0, 30.0, 0.0]
	game._layout_dirty = true
	await frames(3)
	check(is_equal_approx(game.safe_top, 44.0) and is_equal_approx(game.safe_bottom, 30.0), "a safe area (here forced) is read")
	check(game.queue_rect.end.y <= game.view_size.y - 30.0 and game.queue_rect.position.y >= 0.0 and game.board_rect.end.y <= game.view_size.y - 30.0 + 0.5,
			"the board and the panel stay above the bottom inset")
	check(game.ui.lang_button.get_global_rect().end.y <= game.view_size.y - 30.0 and ver.get_global_rect().end.y <= game.view_size.y - 30.0,
			"the language button and the version stay above it too")
	game._safe_override = []
	game._layout_dirty = true
	await frames(3)

	# --- languages: the system's to start; a globe button on the menu lists them all ---
	check(Lang.current == Lang.system_language() and Lang.current == "en", "the game starts in the system's language (here English)")
	var lb: Control = game.ui.lang_button
	await frames(1)
	check(lb.is_visible_in_tree() and screen.encloses(lb.get_global_rect()) and not lb.get_global_rect().intersects(bot.drawn_rect())
			and not lb.get_global_rect().intersects(ng.get_global_rect()), "a language button sits on the menu, clear of Valvy and NEW GAME")
	click(lb.get_global_rect().get_center())
	await frames(1)
	var grid: GridContainer = game.ui._lang_grid
	check(game.ui.lang_screen.visible and grid.get_child_count() == Lang.LANGS.size(), "it opens the list of %d languages" % Lang.LANGS.size())
	var ru_btn: Button = null
	for b in grid.get_children():
		if (b as Button).text == "Русский":
			ru_btn = b
	click(ru_btn.get_global_rect().get_center())
	await frames(1)
	check(Lang.current == "ru" and not game.ui.lang_screen.visible and SaveData.load_text("language") == "ru", "picking Русский switches the game to Russian and keeps the choice")
	check(ng.atr(ng.text) == "НОВАЯ ИГРА" and game.ui._best_caption.atr(game.ui._best_caption.text) == "ЛУЧШИЙ СЧЁТ" and lb.label() == "Русский",
			"the menu speaks Russian (%s)" % ng.atr(ng.text))
	Lang.setup()
	check(Lang.current == "ru", "the saved choice wins over the system's language next time")
	click(lb.get_global_rect().get_center())
	await frames(1)
	click(Vector2(4, 4))
	await frames(1)
	check(not game.ui.lang_screen.visible and Lang.current == "ru", "tapping outside the list closes it")
	Lang.set_language("en")
	SaveData.save_text("language", "")
	game.ui.lang_button.fit()
	check(not "difficulty_buttons" in game.ui and not "difficulty" in game, "no difficulty levels")
	check(not (load("res://scripts/station_logo.gd") as Script).get_script_constant_map().has("SUBTITLE"), "the nameplate has no subtitle")
	var logo_top: float = game.ui.logo.get_global_rect().position.y
	check(game.ui.best_label.is_visible_in_tree() and game.ui.best_label.get_global_rect().end.y <= logo_top
			and game.ui.best_label.text == "%d" % SaveData.load_best(), "the best score is shown above UPSTREAM")
	var empty_spot := Vector2(game.view_size.x * 0.06, game.view_size.y * 0.88)
	check(not game.ui.mascot.drawn_rect().has_point(empty_spot) and not game.ui.lang_button.get_global_rect().has_point(empty_spot), "(an empty spot on the menu)")
	click(empty_spot)
	await frames(1)
	check(game.state == S.TITLE, "clicking beside the buttons does not start a game")
	click(game.ui.new_game_button.get_global_rect().get_center())
	await frames(2)
	check(game.state == S.COUNTDOWN and not game.ai.enabled, "NEW GAME starts the countdown, with you playing")
	check(not game.ui.title_screen.visible, "title hidden")
	check(game.countdown > 9.0, "10 second countdown")

	# --- place a piece by clicking a tile ---
	var next: int = game.queue[0]
	var second: int = game.queue[1]
	click(tile_center(3, 1))
	await frames(1)
	var t31: Tile = game.grid.get_tile(3, 1)
	check(t31.get_item() == next, "click places the next queued piece")
	check(game.queue[0] == second and game.queue.size() == Tuning.QUEUE_SIZE, "queue advances and refills")

	# --- replacing costs a short lock (and no points) ---
	game.score = 500
	click(tile_center(3, 1))
	await frames(1)
	check(game.score == 500, "replacing costs no points")
	check(game.lock_timer > 0.9, "replace locks the queue")
	var before: int = game.grid.get_tile(4, 1).piece
	click(tile_center(4, 1))
	await frames(1)
	check(game.grid.get_tile(4, 1).piece == before, "placing is blocked while locked")
	await frames(65)
	check(game.lock_timer == 0.0, "lock wears off after 1s")
	click(tile_center(4, 1))
	await frames(1)
	check(game.grid.get_tile(4, 1).piece >= 0, "placing works again after the lock")

	# --- off-screen tiles can't be used ---
	var top_row := int(game.cam.y + game.cam.visible_rows) + 2
	check(game.try_place(2, top_row) == "no", "tiles above the screen are not placeable")

	# --- pause, mute ---
	key(KEY_P)
	await frames(1)
	check(game.paused and game.ui.pause_screen.visible, "P pauses")
	var cd: float = game.countdown
	await frames(30)
	check(game.countdown == cd, "countdown frozen while paused")
	key(KEY_ESCAPE)
	await frames(1)
	check(not game.paused, "Esc resumes")
	var pb: Button = game.ui.btn_pause
	check(pb.is_visible_in_tree() and Rect2(Vector2.ZERO, game.view_size).encloses(pb.get_global_rect())
			and not pb.get_global_rect().intersects(game.board_rect) and pb.get_global_rect().end.y <= (game.queue_slot_rects()[0] as Rect2).position.y + 0.5,
			"a pause button sits in the panel, above the hand")
	click(pb.get_global_rect().get_center())
	await frames(1)
	check(game.paused and game.ui.pause_screen.visible, "the pause button pauses the game")
	var labels := []
	for b in game.ui.pause_screen.find_children("*", "Button", true, false):
		labels.append((b as Button).text)
	check(labels == ["RESUME", "RESTART", "MAIN MENU"], "the pause menu is just RESUME, RESTART, MAIN MENU (got %s)" % [labels])
	var cd_p: float = game.countdown
	await frames(30)
	check(game.countdown == cd_p, "nothing moves while paused")
	game.toggle_pause()
	await frames(1)
	check(not game.paused, "RESUME carries on")
	key(KEY_M)
	await frames(1)
	check(game.sfx.muted, "M mutes")
	key(KEY_M)
	await frames(1)
	check(not game.sfx.muted, "M unmutes")

	# --- keyboard placement ---
	key(KEY_LEFT)
	key(KEY_SPACE)
	await frames(1)
	check(game.kb_active, "arrow keys show the keyboard cursor")

	# --- countdown runs out, goo starts ---
	game.go_to_title()
	await frames(1)
	key(KEY_ENTER)
	await frames(1)
	check(game.state == S.COUNTDOWN, "Enter starts from the title")
	await frames(int(Tuning.COUNTDOWN_TIME * 60) + 5)
	check(game.state == S.RUNNING and game.flow.active, "goo starts after the countdown")

	# --- the cross loop in the safe rows: +1 per tube (both cross passes), nothing per row ---
	game.start_run()
	await frames(1)
	for spec in [[3, 1, P.V], [3, 2, P.CROSS], [3, 3, P.SE], [4, 3, P.SW], [4, 2, P.NW], [2, 2, P.NE], [2, 3, P.V], [2, 4, P.V]]:
		game.debug_set_piece(spec[0], spec[1], spec[2])
	var above: Tile = game.grid.get_tile(2, 5)  # Make sure the loop ends on an empty tile.
	above.kind = Tile.EMPTY
	above.clear_pipe()
	game.activate_fast_forward()
	await frames(1)
	check(game.state == S.RUNNING and game.fast_forward, "fast-forward (debug) during countdown starts the flow")
	var waited := 0
	while game.state == S.RUNNING and waited < 2000:
		await frames(1)
		waited += 1
	var cross: Tile = game.grid.get_tile(3, 2)
	check(cross.fill[0] == 1.0 and cross.fill[1] == 1.0, "cross filled both ways in game")
	check(game.height == 4, "the loop climbs to row 4 (got %d)" % game.height)
	var want: int = 9 * Tuning.SCORE_TUBE
	check(Tuning.SCORE_TUBE == 1 and not (load("res://scripts/tuning.gd") as Script).get_script_constant_map().has("SCORE_ROW"), "scoring is +1 per tube, nothing per row")
	check(game.score == want, "loop score: 9 tubes x1 = %d; rows and fast-forward add nothing (got %d)" % [want, game.score])
	check(game.last_reason == "empty", "spills on the empty tile (got %s)" % game.last_reason)
	await frames(100)
	check(game.state == S.GAMEOVER and game.ui.over_screen.visible, "game over screen shows")
	var again_ok := false
	for b in game.ui.over_screen.find_children("*", "Button", true, false):
		again_ok = again_ok or (b as Button).text == "PLAY AGAIN"
	check(again_ok, "the game-over button reads PLAY AGAIN (no key hint)")
	check(not game.fast_forward, "fast-forward ends at game over")
	key(KEY_R)
	await frames(1)
	check(game.state == S.COUNTDOWN, "R plays again")

	# --- a long perfect run: zones, speed-up, memory ---
	game.start_run()
	await frames(1)
	game.activate_fast_forward()
	var peak_rows := 0
	var zones_seen := {}
	var guard := 0
	var target := 165
	while game.state == S.RUNNING and game.height < target and guard < 60000:
		lay_spine_ahead()
		await frames(1)
		guard += 1
		peak_rows = maxi(peak_rows, game.grid.row_count())
		zones_seen[game.zone_index] = true
	check(game.height >= target, "perfect play climbs to row %d (reached %d, %s)" % [target, game.height, game.last_reason])
	check(zones_seen.size() >= 7, "passed through 7 zones, one every 25 rows (%d)" % zones_seen.size())
	var top_z := -100000
	for v in game.renderer.row_views.values():
		top_z = maxi(top_z, v.z_index)
	check(top_z > 0 and top_z < game.renderer.live_base.z_index,
			"high up, the board rows still draw under the water's tile and the effects (row z %d < %d)" % [top_z, game.renderer.live_base.z_index])
	# flow.segments also counts the pump itself, which scores nothing; brass
	# (one-way) pipes count five times.
	var tubes: int = game.flow.segments - 1 + game.brass_tubes * (Tuning.SCORE_ONEWAY_MULT - 1)
	check(game.brass_tubes > 0 and game.score == tubes * Tuning.SCORE_TUBE, "score is exactly the tubes filled, brass ones x5, nothing per row (height %d, score %d, tubes %d, brass %d)" % [game.height, game.score, game.flow.segments - 1, game.brass_tubes])
	check(game.height_speed() > 2.0, "flow speeds up with height (%.2fx)" % game.height_speed())
	var h_was: int = game.height
	for spec in [[0, 1.0], [400, 4.5], [800, 8.0], [1200, 8.0]]:
		game.height = spec[0]
		check(is_equal_approx(game.height_speed(), spec[1]), "speed rises evenly to 8x at row 800: row %d -> %.2fx (got %.2fx)" % [spec[0], spec[1], game.height_speed()])
	game.height = h_was
	check(peak_rows <= Tuning.KEEP_ROWS_BELOW + 40, "rows in memory stay bounded (peak %d)" % peak_rows)
	check(game.grid.floor_row > 100, "old rows discarded (floor at %d)" % game.grid.floor_row)
	print("long run: height %d, score %d" % [game.height, game.score])

	# Stop laying pipe: the run must end on its own.
	guard = 0
	while game.state == S.RUNNING and guard < 3000:
		await frames(1)
		guard += 1
	check(game.state == S.SPILL or game.state == S.GAMEOVER, "run ends once pipes run out")
	await frames(120)
	check(game.state == S.GAMEOVER, "game over after the spill")
	check(game.best >= game.score, "best score kept")
	check(SaveData.load_best() == game.best, "best score saved")

	# --- unlock mode (BioShock-style) ---
	game.mode = "unlock"
	game.rng.seed = 2024  # A fixed board, so rows 1-3 surely hold both pipes and empty slots.
	game.start_run()
	await frames(1)
	check(game.state == S.COUNTDOWN, "unlock mode starts")
	var hidden_ok := true
	for r in range(1, 5):
		for c in Tuning.COLS:
			if not game.grid.get_tile(c, r).hidden:
				hidden_ok = false
	check(hidden_ok, "unlock mode: tiles start locked (the first screen's accumulator and static pipe too)")
	click(tile_center(3, 1))
	await frames(1)
	check(not game.grid.get_tile(3, 1).hidden and game.flips == 1, "clicking a locked tile unlocks it")
	for r in range(1, 4):
		for c in Tuning.COLS:
			if game.grid.get_tile(c, r).hidden:
				click(tile_center(c, r))
	await frames(1)
	var src := Vector2i(-1, -1)
	var dst := Vector2i(-1, -1)
	for r in range(1, 4):
		for c in Tuning.COLS:
			var t: Tile = game.grid.get_tile(c, r)
			if src.x < 0 and t.is_loose():
				src = Vector2i(c, r)
			elif dst.x < 0 and t.is_slot():
				dst = Vector2i(c, r)
	check(src.x >= 0 and dst.x >= 0, "unlocked rows hold pipes and open spots")
	if src.x >= 0 and dst.x >= 0:
		var piece: int = game.grid.get_tile(src.x, src.y).get_item()
		click(tile_center(src.x, src.y))
		await frames(1)
		check(game.held_piece == piece and game.held_from == src, "clicking a pipe picks it up")
		click(tile_center(src.x, src.y))
		await frames(1)
		check(game.held_piece == -1, "clicking it again puts it back")
		click(tile_center(src.x, src.y))
		click(tile_center(dst.x, dst.y))
		await frames(1)
		check(game.grid.get_tile(dst.x, dst.y).get_item() == piece and game.grid.get_tile(src.x, src.y).piece == -1 and game.held_piece == -1,
				"clicking an open spot moves the pipe there")
	# A narrow pipe stays narrow when it is moved.
	var nsrc: Tile = game.grid.get_tile(1, 1)
	var ndst: Tile = game.grid.get_tile(5, 1)
	for t in [nsrc, ndst]:
		t.hidden = false
		t.kind = Tile.EMPTY
		t.fixed = false
		t.special = Tile.SP_NONE
	nsrc.set_item(P.item(P.V, true))
	ndst.set_item(-1)
	game.grid.touch(1)
	click(tile_center(1, 1))
	click(tile_center(5, 1))
	await frames(1)
	check(ndst.piece == P.V and ndst.narrow and not nsrc.narrow and nsrc.piece == -1, "a narrow pipe stays narrow when moved")
	check(not "alarm" in Tile.new() and not "surge_timer" in game, "no alarm traps (and no surges)")
	# Goo meets a locked tile.
	game.start_run()
	await frames(1)
	game.grid.get_tile(3, 1).hidden = true
	game.activate_fast_forward()
	guard = 0
	while game.state == S.RUNNING and guard < 2000:
		await frames(1)
		guard += 1
	check(game.last_reason == "locked", "goo reaching a locked tile spills (got %s)" % game.last_reason)
	await frames(120)
	check(game.state == S.GAMEOVER and not "over_reason" in game.ui, "the game-over screen just says LEAK DETECTED (no reason sentence)")
	# A long unlock-mode run, played by the autoplay bot through the same clicks.
	game.start_run()
	game.debug_autoplay = true
	guard = 0
	while game.height < 120 and guard < 40000:
		await frames(1)
		guard += 1
		if game.state == S.GAMEOVER:
			break
	game.debug_autoplay = false
	check(game.height >= 120, "unlock mode: autoplay climbs to row 120 (reached %d, %s)" % [game.height, game.last_reason])
	print("unlock run: height %d, score %d, flips %d" % [game.height, game.score, game.flips])

	# --- one speed for everyone; one best score ---
	game.start_run()
	await frames(1)
	game._start_flow()
	check(is_equal_approx(game.effective_speed(), game.height_speed()), "the water runs at the base speed (no difficulty multiplier)")
	check(game.freezes == Tuning.START_POWERS and game.reveals == Tuning.START_POWERS, "the run starts with one Flow-freeze and one Reveal")
	check(game.ui.btn_freeze.visible and game.ui.btn_reveal.visible, "power buttons are there from the start")
	check(SaveData.KEY == "upstream_score_medium", "the best score keeps the old Medium record")
	game.ui.show_game_over(10, 1, 20, false)
	check(game.ui.over_best.text == "BEST: 20", "game over shows the best score")
	var lines: Array = game.ui._stat_lines
	var cols := {}
	var alike := true
	for l in lines:
		cols[(l as Label).get_theme_color("font_color")] = true
		alike = alike and (l as Label).text.contains(": ") and (l as Label).get_theme_font_size("font_size") == (lines[0] as Label).get_theme_font_size("font_size")
	check(alike and cols.size() == 3, "the game-over lines are all \"NAME: number\", one size, each its own colour")
	var was_lang: String = Lang.current
	Lang.set_language("de")
	game.ui.show_game_over(10, 1, 20, false, 12.5)
	await frames(2)
	var fits := true
	var prect: Rect2 = game.ui._panels[1].get_global_rect()
	for l in lines:
		fits = fits and prect.encloses((l as Label).get_global_rect()) and (l as Label).get_global_rect().size.x <= game.view_size.x
	check(fits and (lines[2] as Label).text == "AKTIONEN PRO SEKUNDE: 12.5", "a long language's lines fit the panel (%s)" % (lines[2] as Label).text)
	Lang.set_language(was_lang)
	game.ui.over_screen.visible = false

	# --- the score sits in the side panel (no height counter); no top bar ---
	await frames(2)
	check(game.board_rect.position.y == 0.0, "no top bar: the board starts at the top of the screen")
	check(game.queue_rect.encloses(game.stats_rect), "the stats area is inside the panel")
	check(game.ui.stat_values.keys() == ["SCORE"], "the panel shows only the score, no height (%s)" % [game.ui.stat_values.keys()])
	var slr: Rect2 = (game.ui.stat_values["SCORE"] as Label).get_global_rect()
	check(game.queue_rect.encloses(slr) and not slr.intersects(game.board_rect), "the score sits in the panel")
	game.score = 4321
	await frames(1)
	check((game.ui.stat_values["SCORE"] as Label).text == "4321", "the panel shows the score")

	# --- milestone powers: one of each to start, a Freeze every 25 rows, a Reveal every 50 points ---
	game.mode = "unlock"
	game.start_run()
	await frames(2)

	# --- portrait (a phone with a camera cutout): a top bar over the cutout
	# holds the score and pause; nothing to tap sits in the cutout or on the board ---
	root.size = Vector2i(480, 1000)
	game._safe_override = [40.0, 0.0, 24.0, 0.0]
	game._layout_dirty = true
	await frames(4)
	var pzr: Rect2 = game.pause_rect
	var pzb: Rect2 = game.board_rect
	check(game.portrait and game.hud_h >= game.safe_top + pzr.size.y, "portrait: a top bar taller than the cutout plus the pause button (%s)" % game.hud_h)
	check(pzr.position.y >= game.safe_top and pzr.end.y <= game.hud_h and pzr.size.x >= 48.0, "pause sits in the bar, below the cutout, thumb-sized (%s)" % [pzr])
	check(not pzr.intersects(pzb) and pzb.position.y >= game.hud_h, "pause does not overlap the board, which starts below the bar")
	check(game.stats_rect.position.y >= game.safe_top and game.stats_rect.end.y <= game.hud_h and not game.stats_rect.intersects(pzr), "the score is in the bar beside pause")
	var in_bar := true
	for r in [game.freeze_rect, game.reveal_rect] + game.queue_slot_rects():
		in_bar = in_bar and game.queue_rect.encloses(r) and r.end.y <= game.view_size.y - game.safe_bottom
	check(in_bar and game.queue_rect.position.y >= pzb.end.y, "the gauge, Freeze and Reveal fill the bottom bar, above the home indicator")
	check(game.ui.btn_pause.visible and game.ui.btn_pause.get_global_rect().is_equal_approx(pzr), "the pause button is drawn where it is tapped")
	# The walkthrough's coach panel on a phone: always nearly the full width
	# (never a tall column of one or two words beside the target), and never
	# over the target, for every long text in a few languages.
	var coach = game.tutorial
	var tut_was_ok: bool = coach._ok.visible
	var lang_was: String = Lang.current
	var full_w: float = minf(minf(760.0, maxf(game.board_rect.size.x - 12.0, 560.0)), game.view_size.x - 24.0 - game.safe_left - game.safe_right)
	var shape_ok := true
	var shape_bad := ""
	for lang in ["en", "ru", "de"]:
		Lang.set_language(lang)
		for m in Lang.messages():
			if (m as String).length() < 60:
				continue
			for t in [game.renderer.tile_rect(0, 3), game.renderer.tile_rect(3, 5), game.renderer.tile_rect(6, 8), game.ui.speed_gauge.get_global_rect()]:
				coach._text.text = tr(m)
				coach._target = t
				coach._ok.visible = true
				coach._size_key = []
				coach._place_panel()
				var pr2: Rect2 = Rect2(coach._panel.position, coach._panel.size)
				if pr2.size.x < full_w * 0.9 - 1.0 or pr2.intersects(t):
					shape_ok = false
					shape_bad = "%s %s %s" % [lang, pr2, (m as String).substr(0, 30)]
	Lang.set_language(lang_was)
	coach._ok.visible = tut_was_ok
	coach._size_key = []
	check(shape_ok, "the coach panel is full width on a phone and clear of its target %s" % shape_bad)
	root.size = Vector2i(480, 480)
	game._safe_override = []
	game._layout_dirty = true
	await frames(4)
	check(not game.portrait and game.hud_h == 0.0 and game.board_rect.position.y == 0.0, "back to landscape: no top bar")
	check(Tuning.ZONE_ROWS == 25 and Zones.index_for_row(24) == 0 and Zones.index_for_row(25) == 1, "a new stage every 25 rows")
	game._set_height(24)
	check(game.freezes == 1 and game.reveals == 1, "nothing extra before row 25")
	game._set_height(25)
	check(game.freezes == 2 and game.reveals == 1, "row 25 gives one more Flow-freeze (and no Reveal)")
	game._set_height(60)
	check(game.freezes == 3 and game.reveals == 1, "row 50 gives another Freeze")
	game.add_points(49)
	check(game.reveals == 1, "49 points: no Reveal yet")
	game.add_points(1)
	check(game.reveals == 2 and game.freezes == 3, "50 points give one more Reveal (and no Freeze)")
	game.add_points(120)
	check(game.reveals == 4, "and another every 50 points (170 points: %d Reveals)" % game.reveals)
	# Use them on a fresh board (jumping the height to 250 above dropped the pump's rows).
	game.start_run()
	game.freezes = 2
	game.reveals = 2
	await frames(2)
	check(game.ui.btn_freeze.visible and game.ui.btn_reveal.visible, "power buttons are shown while you have charges")
	check(screen.encloses(game.ui.btn_freeze.get_global_rect()) and screen.encloses(game.ui.btn_reveal.get_global_rect()), "power buttons are fully on screen")
	check(game.freeze_rect.size.y >= 56.0 and game.freeze_rect.size.x >= 120.0 and not game.freeze_rect.intersects(game.reveal_rect),
			"power buttons are big (%s) and don't overlap" % game.freeze_rect.size)
	click(game.ui.btn_reveal.get_global_rect().get_center())
	await frames(1)
	var lo_r: int = maxi(game.grid.floor_row, floori(game.cam.y))
	var hi_r: int = floori(game.cam.y + game.cam.visible_rows)
	var still_hidden := 0
	for r in range(lo_r, hi_r + 1):
		for c in Tuning.COLS:
			if game.grid.get_tile(c, r).hidden:
				still_hidden += 1
	var above_hidden := 0
	for r in range(hi_r + 1, game.grid.top_row + 1):
		for c in Tuning.COLS:
			if game.grid.get_tile(c, r).hidden:
				above_hidden += 1
	check(still_hidden == 0 and game.reveals == 1, "Reveal opens every block on screen (%d still closed)" % still_hidden)
	check(game.grid.top_row > hi_r and above_hidden == (game.grid.top_row - hi_r) * Tuning.COLS,
			"Reveal leaves the rows above the screen closed (%d of %d)" % [above_hidden, (game.grid.top_row - hi_r) * Tuning.COLS])
	game._start_flow()
	await frames(20)
	click(game.ui.btn_freeze.get_global_rect().get_center())
	await frames(1)
	check(game.freeze_timer > 0.0 and game.freezes == 1, "the freeze button starts a Flow-freeze")
	await frames(30)
	check(game.ui.btn_freeze.progress > 0.8 and game.ui.btn_freeze.progress < 1.0 and is_equal_approx(game.ui.btn_freeze.progress, game.freeze_timer / Tuning.FREEZE_TIME),
			"the Freeze button fills with ice that drains as the freeze runs out (%.2f)" % game.ui.btn_freeze.progress)
	check(game.ui.btn_freeze.text == "" and game.ui.btn_reveal.text == "" and "draw_freeze_icon" in game.ui.btn_freeze
			and "draw_reveal_icon" in game.ui.btn_reveal and not "label" in game.ui.btn_freeze,
			"Freeze and Reveal show their icons (a snowflake, an eye), no names")
	var frozen_at := [game.flow.row, game.flow.col, game.flow.progress]
	await frames(60)
	check([game.flow.row, game.flow.col, game.flow.progress] == frozen_at and game.effective_speed() == 0.0, "the water stands still while frozen")
	key(KEY_Q)
	await frames(1)
	check(game.freezes == 1, "a second freeze can't stack on a running one")
	game.freeze_timer = 0.05
	await frames(10)
	check(game.freeze_timer == 0.0 and [game.flow.row, game.flow.col, game.flow.progress] != frozen_at,
			"the water flows again after the freeze (timer %.2f, flow %s -> %s, state %s, paused %s)" % [game.freeze_timer, frozen_at, [game.flow.row, game.flow.col, game.flow.progress], game.state, game.paused])
	key(KEY_Q)
	await frames(1)
	check(game.freezes == 0 and game.freeze_timer > 0.0, "Q uses the next freeze charge")

	# --- smooth on any phone: quality steps down when frames are slow ---
	game.start_run()
	await frames(1)
	game._start_flow()
	game.set_quality(0)
	for i in 60:
		game._govern(1.0 / 60.0)
	check(game.quality == 0, "60 frames a second keeps full quality")
	for i in 100:
		game._govern(1.0 / 30.0)
	check(game.quality == 1, "3 s of slow frames (30 a second) drop the decorations (quality %d)" % game.quality)
	for i in 100:
		game._govern(1.0 / 30.0)
	check(game.quality == 2, "still slow: the board renders at a lower resolution too (quality %d)" % game.quality)
	game.set_quality(0)
	game.toggle_pause()
	for i in 200:
		game._govern(1.0 / 20.0)
	game.toggle_pause()
	for i in 20:
		game._govern(0.5)
	check(game.quality == 0, "pauses and one-off hitches (switching tabs) don't count")
	var lt := Tile.new()
	for pc in P.COUNT:
		lt.piece = pc
		check(SpriteAtlas.dry_sprite_for(lt) >= 0, "the live tile stamps the dry pipe from the atlas (piece %d)" % pc)
	game.set_quality(0)

	# --- the walkthrough talks the way you play ---
	game.pointer_kind = "touch"
	game.used_keys = false
	check(game.touch_ui(), "after a tap it talks about fingers")
	game.pointer_kind = "mouse"
	check(not game.touch_ui(), "after a click it talks about the mouse")
	game.note_input("touch")
	check(game.touch_ui(), "a tap switches it back")
	game.pointer_kind = ""
	game.used_keys = false

	# --- hold the speed gauge to speed up ---
	game.mode = "unlock"
	game.start_run()
	await frames(2)
	game._start_flow()
	var gauge = game.ui.speed_gauge
	var g_rect: Rect2 = gauge.get_global_rect()
	var spot := g_rect.get_center()
	var on_board := Vector2(game.board_rect.position.x + 10.0, game.board_rect.end.y - 10.0)
	check(gauge.visible and g_rect == game.queue_slot_rects()[0] and game.queue_rect.encloses(g_rect) and not g_rect.intersects(game.board_rect),
			"the speed gauge stands in the panel where the hand slot was")
	await frames(30)
	var needle0: float = gauge._shown
	check(needle0 > 0.0 and is_equal_approx(game.gauge_value(), 0.04), "its needle shows the water's speed (x1 near the start: %.2f)" % needle0)
	press_at(on_board)
	await frames(60)
	check(not game.speed_held(), "holding the board no longer speeds anything up")
	press_at(on_board, false)
	await frames(1)
	press_at(spot)
	await frames(1)
	check(game.speed_held() and is_equal_approx(game.effective_speed(), game.height_speed() * Tuning.HOLD_SPEED_MULT),
			"pressing the gauge speeds the water up x%d straight away" % int(Tuning.HOLD_SPEED_MULT))
	check(game.ui.speed_badge.visible, "a FAST badge shows while holding")
	var needle_top := 0.0
	for i in 30:  # (The water may leak meanwhile; then the needle drops back.)
		await frames(1)
		needle_top = maxf(needle_top, gauge._shown)
	check(needle_top > needle0 + 0.2, "the needle swings up while you hold (%.2f -> %.2f)" % [needle0, needle_top])
	press_at(spot, false)
	await frames(1)
	check(not game.speed_held() and is_equal_approx(game.effective_speed(), game.height_speed()), "letting go slows it back down")
	press_at(spot)
	await frames(2)
	press_at(on_board, false)
	await frames(1)
	check(not game.speed_held(), "sliding off the gauge and letting go also slows it down")
	var tube := Tile.new()
	tube.piece = P.V
	var sc0: int = game.score
	game._handle_event({"type": "filled", "tile": tube, "col": 0, "row": 1, "channel": 0})
	check(game.score - sc0 == Tuning.SCORE_TUBE, "a tube scores +1 normally")
	var brass := Tile.new()
	brass.piece = P.V
	brass.fixed = true
	brass.special = Tile.SP_ONEWAY
	brass.oneway_entry = P.S
	sc0 = game.score
	game._handle_event({"type": "filled", "tile": brass, "col": 0, "row": 1, "channel": 0})
	check(Tuning.SCORE_ONEWAY_MULT == 5 and game.score - sc0 == Tuning.SCORE_TUBE * 5, "a brass (one-way) pipe scores x5")
	# A fresh run: holding at x4 above has nearly brought the water to a hatch.
	game.start_run()
	await frames(1)
	game._start_flow()
	press_at(spot)
	await frames(2)
	sc0 = game.score
	game._handle_event({"type": "filled", "tile": tube, "col": 0, "row": 1, "channel": 0})
	check(game.score - sc0 == Tuning.SCORE_TUBE * 2, "the first tube scores 2x while you hold to speed up")
	check(is_equal_approx(game.effective_speed(), game.height_speed() * 4.4) and is_equal_approx(game.hold_score_mult(), 2.2),
			"every tube you hold through adds 10%%: x4.4 speed, 2.2x points (got x%.2f, %.2fx)" % [game.effective_speed() / game.height_speed(), game.hold_score_mult()])
	sc0 = game.score
	for i in 30:
		game._handle_event({"type": "filled", "tile": tube, "col": 0, "row": 1, "channel": 0})
	await frames(1)
	check(is_equal_approx(game.effective_speed(), game.height_speed() * 8.0) and is_equal_approx(game.hold_score_mult(), 4.0),
			"it tops out at x8 speed and 4x points (x%.2f, %.2fx)" % [game.effective_speed() / game.height_speed(), game.hold_score_mult()])
	# Tubes 2-10 pay 2.2 ... 3.8 (27 in all, plus 0.0 carried), then 21 more at 4.
	check(game.score - sc0 == 27 + 21 * 4, "points per tube rise 2.2, 2.4 ... up to 4 (got %d)" % (game.score - sc0))
	check(game.ui.speed_badge.visible and game.ui.speed_badge._texts() == ["FAST x8", "x4 POINTS"], "the FAST badge shows the current multipliers")
	press_at(spot, false)
	await frames(1)
	check(game.hold_tubes == 0 and is_equal_approx(game.hold_speed_mult(), Tuning.HOLD_SPEED_MULT), "letting go resets the ramp: the next hold starts at x4 again")
	key_state(KEY_F, true)
	await frames(2)
	check(game.speed_held(), "holding F does the same on a keyboard")
	key_state(KEY_F, false)
	await frames(1)
	check(not game.speed_held(), "releasing F slows it back down")
	game.start_run()
	await frames(1)
	var cd0: float = game.countdown
	press_at(spot)
	await frames(60)
	press_at(spot, false)
	check(cd0 - game.countdown > 2.0, "holding during the countdown runs it faster (%.1fs in 1s)" % (cd0 - game.countdown))

	# --- first-run walkthrough, on a prepared board ---
	var tut = game.tutorial
	game.tutorial_pending = true
	game.start_run()
	await frames(2)
	check(tut.active and tut.visible, "the walkthrough starts on the first game")
	check(not tut._ok.visible, "no buttons on the doing-steps: you do the thing")
	var slot_t: Tile = game.grid.get_tile(3, 1)
	var pipe_t: Tile = game.grid.get_tile(2, 1)
	check(slot_t.hidden and slot_t.piece < 0 and pipe_t.hidden and pipe_t.piece == P.V and not pipe_t.narrow
			and game.gen.spine_needs[1].has(3) and game.gen.spine_needs[1][3] == [P.S, P.N],
			"the first board is prepared: an empty slot above the pump, a straight pipe next to it, the way up goes straight")
	var cd1: float = game.countdown
	await frames(60)
	check(game.countdown == cd1, "the pump waits while the walkthrough is on")
	check(tut.sub == "open" and tut.target_rect() == game.renderer.tile_rect(3, 1), "walkthrough 1: it points at the hatch above the pump")
	click(tut.target_rect().get_center())
	await frames(1)
	check(not slot_t.hidden and tut.sub == "next" and tut.target_rect() == game.renderer.tile_rect(2, 1), "walkthrough 2: that hatch was empty, and it points at the one next to it")
	click(tut.target_rect().get_center())
	await frames(1)
	check(not pipe_t.hidden and tut.sub == "pick" and tut.target_rect() == game.renderer.tile_rect(2, 1), "walkthrough 3: it was a straight pipe, and it says to pick it up")
	# Picking up a pipe that won't fit: it says to put it back first.
	var wrong: Tile = game.grid.get_tile(4, 1)
	wrong.hidden = false
	wrong.kind = Tile.EMPTY
	wrong.set_item(P.H)
	game.grid.touch(1)
	click(tile_center(4, 1))
	await frames(1)
	check(tut.sub == "putback" and tut.target_rect() == game.renderer.tile_rect(4, 1), "holding a pipe that won't fit: it says to put it back")
	click(tut.target_rect().get_center())
	await frames(1)
	check(game.held_piece < 0 and tut.sub == "pick", "after putting it back it points at the straight pipe again")
	click(tut.target_rect().get_center())
	await frames(1)
	check(game.held_piece >= 0 and tut.sub == "drop" and tut.target_rect() == game.renderer.tile_rect(3, 1), "walkthrough 4: holding it, it points at the spot above the pump")
	click(tut.target_rect().get_center())
	await frames(1)
	check(slot_t.piece == P.V and tut.step == tut.Step.FLOW, "walkthrough 5: the pipe is above the pump")
	click(tut._ok.get_global_rect().get_center())
	await frames(1)
	# Steps 6-8: open a hatch, then what's under it (the accumulator, the
	# static pipe, a slow pipe).
	var specs := [[tut.Step.ACCUM, game.gen.first_accum, "ACCUMULATOR", "the accumulator"],
			[tut.Step.ONEWAY, game.gen.first_oneway, "STATIC", "the static (one-way) pipe"],
			[tut.Step.SLOW, game.gen.first_slow, "SLOW", "a slow (narrow) pipe"]]
	for k in specs.size():
		var spec: Array = specs[k]
		var cell: Vector2i = spec[1]
		var ct: Tile = game.grid.get_tile(cell.x, cell.y)
		check(tut.step == spec[0] and ct.hidden and not tut._ok.visible and tut.target_rect() == game.renderer.tile_rect(cell.x, cell.y),
				"walkthrough %d: it points at a closed hatch on the first screen, no OK yet" % (6 + k))
		click(tut.target_rect().get_center())
		await frames(1)
		check(not ct.hidden and tut._ok.visible and tut._text.text.contains(spec[2]), "opened, it explains %s" % spec[3])
		var pnl: Rect2 = tut._panel.get_global_rect()
		check(Rect2(Vector2.ZERO, game.view_size).encloses(pnl) and not pnl.intersects(tut.target_rect())
				and tut._text.get_theme_font_size("font_size") >= tut.TEXT_MIN, "the coach panel (text %d) is on screen and clear of what it points at" % tut._text.get_theme_font_size("font_size"))
		click(tut._ok.get_global_rect().get_center())
		await frames(1)
	var acc_t: Tile = game.grid.get_tile(game.gen.first_accum.x, game.gen.first_accum.y)
	var ow_t: Tile = game.grid.get_tile(game.gen.first_oneway.x, game.gen.first_oneway.y)
	var slow_t: Tile = game.grid.get_tile(game.gen.first_slow.x, game.gen.first_slow.y)
	check(acc_t.special == Tile.SP_RESERVOIR and ow_t.special == Tile.SP_ONEWAY and ow_t.fixed and slow_t.narrow and slow_t.piece >= 0,
			"under them: an accumulator, a static one-way pipe and a slow pipe")
	check(tut.step == tut.Step.SPEED and tut.target_rect() == game.ui.speed_gauge.get_global_rect(), "walkthrough 9: how to speed up, pointing at the gauge")
	var keys_were: bool = game.used_keys
	game.pointer_kind = "mouse"
	game.used_keys = false
	await frames(1)
	check(tut._text.text.begins_with("Press and hold the speed gauge to") and not tut._text.text.contains("F key"),
			"it says to hold the gauge, and no key you haven't used (%s)" % tut._text.text.substr(0, 40))
	game.used_keys = true
	await frames(1)
	check(tut._text.text.contains("F key"), "once you've used the keyboard it mentions F")
	game.pointer_kind = "touch"
	await frames(1)
	check(tut._text.text.begins_with("Press and hold the speed gauge to") and not tut._text.text.contains("F key"), "on a phone: never a key")
	game.pointer_kind = ""
	game.used_keys = keys_were
	press_at(on_board)
	await frames(60)
	press_at(on_board, false)
	await frames(1)
	check(tut.step == tut.Step.SPEED, "holding the board doesn't count")
	press_at(tut.target_rect().get_center())
	await frames(60)
	press_at(tut.target_rect().get_center(), false)
	await frames(1)
	check(tut.step == tut.Step.POWERS, "walkthrough 10: holding the gauge moves on")
	check(tut._text.text.contains("%d seconds" % int(Tuning.FREEZE_TIME)) and tut._text.text.contains("every %d rows" % Tuning.FREEZE_AWARD_ROWS)
			and tut._text.text.contains("every %d points" % Tuning.REVEAL_AWARD_POINTS), "the powers text gives the real numbers")
	check(tut._ok.text == "LET'S GO", "the powers are the last step")
	click(tut._ok.get_global_rect().get_center())
	await frames(1)
	check(not tut.active and not game.tutorial_pending and SaveData.load_flag("tutorial_done"), "walkthrough done, and saved so it won't show again")
	var cd2: float = game.countdown
	await frames(30)
	check(game.countdown < cd2, "the countdown runs again after the walkthrough")
	game._start_flow()
	guard = 0
	while game.state == S.RUNNING and game.flow.row < 2 and guard < 600:
		await frames(1)
		guard += 1
	check(slot_t.fill[0] >= 1.0, "the water really flows up through the pipe placed in the walkthrough")
	game.start_run()
	await frames(1)
	check(not tut.active and not game.gen.tutorial_start, "the next game is a normal, unprepared one")
	check(not "_skip" in tut, "the walkthrough has no SKIP button")

	# --- second chance and ads (pretend ads; the real ones only exist on Android) ---
	game.ads.setup(true)
	game.ads.fake_seconds = 0.1
	game.tutorial_pending = false
	await leak_at_rock()
	check(game.state == S.GAMEOVER and game.offer_time > 0.0 and game.ui.offer_screen.visible and not game.ui.over_screen.visible,
			"after a leak, a second chance is offered (a rewarded ad is ready)")
	check(game.ui.speed_gauge.visible and game.ui.btn_freeze.visible and game.ui.btn_reveal.visible and game.ui.btn_pause.visible,
			"the panel's buttons stay on screen after a leak")
	var sc_leak: int = game.score
	click(game.ui.offer_watch.get_global_rect().get_center())
	await frames(20)
	check(game.ads.shown_rewarded == 1 and game.state == S.RUNNING and game.flow.active and game.second_chance_used
			and game.freeze_timer > Tuning.FREEZE_TIME and game.freeze_timer <= Tuning.SECOND_CHANCE_FREEZE,
			"watching the ad brings the water back, frozen for %d seconds so you can fix the leak" % int(Tuning.SECOND_CHANCE_FREEZE))
	check(game.flow.row == 0 and not game.grid.get_tile(3, 1).has_goo() and game.score == sc_leak - Tuning.SCORE_TUBE,
			"with a rock ahead, the water drains back a tile so that pipe can be turned another way")
	guard = 0
	while game.state != S.GAMEOVER and guard < 60 * 30:
		await frames(1)
		guard += 1
	check(game.state == S.GAMEOVER and game.offer_time == 0.0 and game.ui.over_screen.visible, "only one second chance per run")
	await leak_at_rock()
	await frames(int(Tuning.SECOND_CHANCE_OFFER * 60.0) + 5)
	check(game.offer_time == 0.0 and game.ui.over_screen.visible and not game.ui.offer_screen.visible, "the offer runs out by itself")
	# A leak high up: the ad sends the water back down to the start of the screen.
	var top_n := await leak_high()
	var cam_at_leak: float = game.cam.y
	var screen_start := maxi(game.grid.floor_row + 1, ceili(cam_at_leak))
	var row_at_leak: int = game.flow.row
	click(game.ui.offer_watch.get_global_rect().get_center())
	await frames(20)
	check(game.state == S.RUNNING and row_at_leak >= top_n - 1 and game.flow.row <= maxi(screen_start, 1) and game.flow.row < row_at_leak - 1
			and game.freeze_timer > Tuning.FREEZE_TIME,
			"after the ad, a leak at row %d drains back to the start of the screen (row %d, screen from %d), frozen" % [row_at_leak, game.flow.row, screen_start])
	guard = 0
	while game.state != S.GAMEOVER and guard < 60 * 60:
		await frames(1)
		guard += 1
	# A full-screen ad between runs: every few game overs, never on top of a run.
	game.ads._runs_since = Ads.INTERSTITIAL_EVERY
	game.ads._last_ad = -1.0e9
	var ads_before: int = game.ads.shown_interstitial
	game.play_again()
	await frames(1)
	check(game.ads.shown_interstitial == ads_before + 1 and game.state == S.GAMEOVER, "now and then a full-screen ad shows before the next run")
	await frames(20)
	check(game.state == S.COUNTDOWN, "and the next run starts when it closes")
	await leak_at_rock()
	game.decline_second_chance()
	game.play_again()
	await frames(1)
	check(game.ads.shown_interstitial == ads_before + 1 and game.state == S.COUNTDOWN, "but not after every game over")
	# No ads (the web): no offer, straight to game over.
	game.ads.fake = false
	game.ads._rewarded_ready = false
	game.ads._interstitial_ready = false
	await leak_at_rock()
	check(game.offer_time == 0.0 and game.ui.over_screen.visible, "without ads there's no second chance (web)")

	# --- SOLVER: a bot that plans routes and plays through taps, at a human pace ---
	seed(4242)
	game.rng.seed = 4242
	game.tutorial_pending = true  # A SOLVER game never shows the walkthrough.
	game.go_to_title()
	await frames(1)
	var best_before := SaveData.load_best()
	click(game.ui.mascot.get_global_rect().get_center())
	await frames(2)
	check(game.state == S.COUNTDOWN and game.ai.enabled and not game.tutorial.active and not game.gen.tutorial_start,
			"tapping Valvy starts a game the solver plays (no walkthrough, normal board)")
	game.tutorial_pending = false
	var hc := 0 if game.gen.first_accum.x != 0 else 1
	click(tile_center(hc, 2))
	await frames(1)
	check(game.grid.get_tile(hc, 2).hidden, "your taps on the board are ignored while the AI plays")
	guard = 0
	var idle := 0
	var longest_idle := 0
	var last_taps := 0
	var tap_frames: Array[int] = []  # Frames of the taps in the last second.
	var busiest := 0
	var closest := 1.0e9
	var last_tap_frame := -100000
	while game.state != S.GAMEOVER and game.height < 25 and guard < 60 * 200:
		await frames(1)
		guard += 1
		for k in game.ai.actions - last_taps:
			closest = minf(closest, (guard - last_tap_frame) / 60.0)
			last_tap_frame = guard
			tap_frames.append(guard)
		while not tap_frames.is_empty() and tap_frames[0] <= guard - 60:
			tap_frames.pop_front()
		busiest = maxi(busiest, tap_frames.size())
		if game.ai.actions == last_taps and not game.ai_hold:
			idle += 1
			longest_idle = maxi(longest_idle, idle)
		else:
			idle = 0
		last_taps = game.ai.actions
	var secs := guard / 60.0
	check(game.height >= 25, "the AI climbs on its own (row %d after %.0fs, %s)" % [game.height, secs, game.last_reason])
	check(longest_idle < 60 * 3, "it never stalls (longest pause %.1fs)" % (longest_idle / 60.0))
	check(game.ai.actions >= 10 and game.flips > 0 and game.drops > 0, "it plays by tapping: %d taps, %d hatches opened, %d pipes moved" % [game.ai.actions, game.flips, game.drops])
	check(game.ai.actions / maxf(1.0, secs) < Tuning.AI_MAX_TAPS, "at a human pace (%.1f taps a second)" % (game.ai.actions / maxf(1.0, secs)))
	check(busiest <= int(Tuning.AI_MAX_TAPS) and closest >= 1.0 / Tuning.AI_MAX_TAPS - 0.02,
			"never more than %d taps in a second (at most %d, %.2fs apart at the closest)" % [int(Tuning.AI_MAX_TAPS), busiest, closest])
	check(int(game.ai.tally.get("hold", 0)) > 0, "it holds the screen to speed up when its route is ready")
	# No peeking: a pipe under a hatch that is still turning over isn't read
	# until its face shows, halfway through the flip.
	var peek := Vector2i(-1, -1)
	var vis_rows: Vector2i = game.ai._rows_now()
	for r in range(vis_rows.x, vis_rows.y + 1):
		for c in Tuning.COLS:
			var pt: Tile = game.grid.get_tile(c, r)
			if peek.x < 0 and pt != null and pt.hidden and pt.kind == Tile.EMPTY and pt.piece >= 0 and not pt.fixed:
				peek = Vector2i(c, r)
	if peek.x >= 0 and game.state == S.RUNNING:
		game.try_place(peek.x, peek.y)
		var pt: Tile = game.grid.get_tile(peek.x, peek.y)
		var pool_now: Dictionary = game.ai._pool_now()
		var listed := false
		for k in pool_now:
			listed = listed or (pool_now[k] as Array).has(peek)
		check(not pt.hidden and game.ai._unseen(pt) and not listed, "a pipe still flipping face-up is unknown to the solver")
		await frames(int(Tuning.FLIP_TIME * 60.0 * 0.5) + 2)
		check(not game.ai._unseen(pt), "...and seen once its face shows")
	# Rebuild: break a pipe on its route ahead of the water and watch it repair it.
	var broken := Vector2i(-1, -1)
	for tries in 600:
		var lp: Dictionary = game.ai.last_plan
		for cell in lp.get("cells", []):
			var bt: Tile = game.grid.get_tile(cell["v"].x, cell["v"].y)
			if cell["need"] < 0 and cell["arrive"] > 5.0 and cell["arrive"] < 9.0 and bt.is_loose() and game.held_piece < 0:
				broken = cell["v"]
				break
		if broken.x >= 0 or game.state == S.GAMEOVER:
			break
		await frames(1)
	if broken.x >= 0:
		var bt: Tile = game.grid.get_tile(broken.x, broken.y)
		var was: int = bt.piece
		bt.set_item(P.NE if was != P.NE else P.SW)  # A pipe that doesn't fit there.
		game.grid.touch(broken.y)
		var row_then: int = game.height
		guard = 0
		while game.state != S.GAMEOVER and game.height < maxi(row_then, broken.y) + 3 and guard < 60 * 60:
			await frames(1)
			guard += 1
		check(game.state != S.GAMEOVER or game.flow.row > broken.y, "after its route is broken at %s it rebuilds and the water gets past (%s)" % [broken, game.last_reason])
	else:
		check(false, "found a pipe on the AI's route to break")
	if game.state != S.GAMEOVER:
		game.score = best_before + 1000
		game._game_over({"reason": "rock", "col": 3, "row": game.flow.row, "exit": Pieces.N})
		await frames(120)
	check(SaveData.load_best() == best_before, "a run the AI played doesn't set a best score")
	check(game.ui.over_screen.visible and game.actions > 0 and game.ui.over_speed.text == "ACTIONS PER SECOND: %.1f" % game.actions_per_second()
			and game.actions_per_second() > 0.5 and game.actions_per_second() < 4.0,
			"the game-over screen shows the average actions per second (%s)" % game.ui.over_speed.text)
	game.play_again()
	await frames(1)
	check(game.ai.enabled, "PLAY AGAIN after a SOLVER game watches again")
	game.go_to_title()
	await frames(1)
	check(not game.ai.enabled, "back on the menu the AI stops")
	game.start_run()
	await frames(1)
	check(not game.ai.enabled, "NEW GAME is yours to play")

	# --- frame cost ---
	var total := 0.0
	var worst := 0.0
	for t in proc_times:
		total += t
		worst = maxf(worst, t)
	print("process time per frame: avg %.2f ms, worst %.2f ms over %d frames" % [total / proc_times.size() * 1000.0, worst * 1000.0, proc_times.size()])
	print("\n%d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
