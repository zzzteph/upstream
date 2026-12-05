## Art export (run by tools/art_export/make_art_kit.sh): renders every graphic
## the game draws - it has no image files, it's all drawing code - to its own
## transparent PNG, for redrawing by hand.
##
## Part 1 paints the board's pieces directly (the same calls that fill the
## tile atlas, SpriteAtlas.paint_cell, for each of the five zones), plus the
## pump, the gauge faces, the solver's hand and the effect sprites, each on a
## transparent canvas of its own.
## Part 2 runs the real game in a 1080 x 1920 window and photographs one piece
## of the UI at a time (everything else hidden): the nameplate, buttons,
## panels, labels. It also saves full screenshots of each screen for context.
##
## Output (ART_OUT): <group>/<name>.png, premultiplied alpha, cropped to what's
## drawn; make_art_kit.sh turns that into straight alpha and adds the sheets.
## manifest.tsv lists file, what it is and how big it is in the game.
## Run with --rendering-driver opengl3 under xvfb (needs real drawing).
extends SceneTree

const P := preload("res://scripts/pieces.gd")
const TILE := 512                 ## Board pieces are exported at this size.
const PIECES := ["straight_horizontal", "straight_vertical", "corner_down_right", "corner_down_left",
		"corner_up_right", "corner_up_left", "cross"]
const DIRS := ["top", "right", "bottom", "left"]
const UI := 2.25                  ## Pixels per design unit on a 1080 x 1920 phone (a 480-unit-wide view).
const STEEL := Color("2a3640")
const STEEL_DARK := Color("161e24")
const STEEL_EDGE := Color("5a6b75")
const WATER := Color("3ab4ff")
const HAZARD := Color("ffc928")


class Drawer:
	extends Node2D
	var fn: Callable

	func _draw() -> void:
		if fn.is_valid():
			fn.call(self)


var out := ""
var vp: SubViewport
var drawer: Drawer
var manifest: Array = []
var game


func _initialize() -> void:
	out = OS.get_environment("ART_OUT")
	DirAccess.make_dir_recursive_absolute(out)
	root.transparent_bg = true
	vp = SubViewport.new()
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	drawer = Drawer.new()
	vp.add_child(drawer)
	_run.call_deferred()


func _note(path: String, what: String, game_size: String) -> void:
	manifest.append("%s\t%s\t%s" % [path, what, game_size])


func _save(img: Image, path: String) -> void:
	var full := out + "/" + path
	DirAccess.make_dir_recursive_absolute(full.get_base_dir())
	img.save_png(full)


## Draws fn(canvas) on a transparent size x size canvas and saves it.
func shot(path: String, size: Vector2i, fn: Callable, what: String, game_size: String, crop := false) -> void:
	vp.size = size
	drawer.fn = fn
	drawer.queue_redraw()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if crop:
		img = _trim(img)
	_save(img, path)
	_note(path, what, game_size)


func _trim(img: Image, pad := 6) -> Image:
	var used := img.get_used_rect()
	if used.size.x <= 0:
		return img
	used = used.grow(pad).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	return img.get_region(used)


func _run() -> void:
	await _board()
	await _sprites()
	await _frames_and_icons()
	await _live()
	var f := FileAccess.open(out + "/manifest.tsv", FileAccess.WRITE)
	f.store_string("file\twhat it is\tsize in the game\n" + "\n".join(manifest) + "\n")
	f.close()
	print("ART EXPORT DONE: %d files" % manifest.size())
	quit()


# --- Part 1: the board, painted directly -------------------------------------

func _board() -> void:
	# The five zones' colours, for the palette sheet.
	var pals := []
	for z in Zones.count():
		var th := Zones.theme(z)
		var cols := {}
		for k in th:
			if th[k] is Color:
				cols[k] = "#" + (th[k] as Color).to_html(false)
		pals.append({"zone": z + 1, "name": th["name"], "background_decoration": th["deco"], "colors": cols})
	var pf := FileAccess.open(out + "/palettes.json", FileAccess.WRITE)
	pf.store_string(JSON.stringify(pals, "  "))
	pf.close()
	var tsize := "one board tile: about 100-140 px on a phone (7 tiles across)"
	for z in Zones.count():
		var pal := Zones.theme(z)
		var dir := "board/zone%d_%s/" % [z + 1, String(pal["name"]).to_lower()]
		var cells := [
			[SpriteAtlas.BASE_A, "tile_floor_a", "floor tile, open cell (checkerboard A)"],
			[SpriteAtlas.BASE_B, "tile_floor_b", "floor tile, open cell (checkerboard B)"],
			[SpriteAtlas.LOCKED, "tile_hatch_closed", "closed steel hatch (tap to open)"],
			[SpriteAtlas.WALL, "wall_strip", "side wall strip (left edge of a tile)"],
		]
		for p in P.COUNT:
			cells.append([SpriteAtlas.EMPTY + p, "pipe_%s" % PIECES[p], "pipe, dry"])
		for p in 6:
			cells.append([SpriteAtlas.FULL + p, "pipe_%s_water" % PIECES[p], "pipe full of water"])
		cells.append([SpriteAtlas.CROSS_H, "pipe_cross_water_horizontal", "cross, water across"])
		cells.append([SpriteAtlas.CROSS_V, "pipe_cross_water_vertical", "cross, water up/down"])
		cells.append([SpriteAtlas.CROSS_HV, "pipe_cross_water_both", "cross, water both ways"])
		for p in 6:
			for k in 2:
				var entry: int = P.OPENINGS[p][k]
				cells.append([SpriteAtlas.ONEWAY + p * 2 + k, "oneway_%s_in_from_%s" % [PIECES[p], DIRS[entry]],
						"one-way (brass) pipe: water only enters from the %s, chevrons point the way; x5 points" % DIRS[entry]])
			cells.append([SpriteAtlas.ONEWAY_FULL + p, "oneway_%s_water" % PIECES[p], "one-way pipe, full"])
		for p in 6:
			cells.append([SpriteAtlas.NARROW + p, "narrow_%s" % PIECES[p], "narrow pipe (slows the water), dry"])
			cells.append([SpriteAtlas.NARROW_FULL + p, "narrow_%s_water" % PIECES[p], "narrow pipe, full"])
		cells.append([SpriteAtlas.RES, "accumulator_vertical", "accumulator tank (holds the water back a while), dry"])
		cells.append([SpriteAtlas.RES + 1, "accumulator_horizontal", "accumulator tank, dry"])
		cells.append([SpriteAtlas.RES_FULL, "accumulator_vertical_water", "accumulator tank, full"])
		cells.append([SpriteAtlas.RES_FULL + 1, "accumulator_horizontal_water", "accumulator tank, full"])
		for k in SpriteAtlas.ROCK_VARIANTS:
			cells.append([SpriteAtlas.ROCK + k, "rock_%d" % (k + 1), "rock (blocks a cell), variant %d of 8" % (k + 1)])
		for e in cells:
			var i: int = e[0]
			await shot(dir + e[1] + ".png", Vector2i(TILE, TILE),
					func(ci): SpriteAtlas.paint_cell(ci, i, Rect2(0, 0, TILE, TILE), pal), e[2], tsize)
		# The pump at the bottom: its pressure dial fills during the countdown.
		for st in [["pump_idle", 0.0, false], ["pump_pressure_half", 0.5, false], ["pump_running", 1.0, true]]:
			var t := Tile.new()
			t.piece = P.V
			if st[2]:
				t.fill_entry[0] = P.S
				t.fill[0] = 1.0
				t.fill_color[0] = pal["goo"]
			var frac: float = st[1]
			await shot(dir + st[0] + ".png", Vector2i(TILE, TILE),
					func(ci): PipeArt.draw_source(ci, Vector2(TILE, TILE) * 0.5, TILE, t, pal, pal["goo"], 0.0, frac),
					"the pump (water source), bottom of the board; the dial fills during the countdown", tsize)


# --- Part 1b: sprites that aren't tiles --------------------------------------

func _sprites() -> void:
	# The gauge with a face: the speed button in the bottom bar, and Valvy on the nameplate.
	for mood in ["normal", "happy", "frozen"]:
		for v in [["low", 0.1], ["high", 0.85]]:
			var val: float = v[1]
			await shot("characters/valvy_gauge_%s_needle_%s.png" % [mood, v[0]], Vector2i(480, 480),
					func(ci): GameUI.draw_dial(ci, Vector2(240, 240), 200.0, val, mood),
					"Valvy, the gauge with a face (%s); the red needle shows the speed" % mood,
					"about 90 px across in the bottom bar, 130 px on the menu nameplate")
	# The solver's mechanical hand (Valvy playing), at 4x.
	var Pointer = load("res://scripts/ai_player.gd").PointerView
	for st in [["hand", 0.0, 10.0], ["hand_pressing", 1.0, 0.15]]:
		var pv: Control = Pointer.new()
		pv.ai = {"enabled": true, "pointer_visible": true, "pointer": Vector2(70, 40), "press": st[1],
				"ripple_age": st[2], "game": {"T": 44.0}}
		pv.size = Vector2(240, 240)
		vp.size = Vector2i(960, 960)
		drawer.fn = Callable()
		vp.add_child(pv)
		pv.scale = Vector2(4, 4)  # Drawn at 4x, so it stays sharp.
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		pv.queue_free()
		img = _trim(img, 24)
		_save(img, "characters/%s.png" % st[0])
		_note("characters/%s.png" % st[0], "the solver's mechanical hand (when Valvy plays); pressing: pushed in, with the tap ring",
				"about 60 x 80 px (exported 4x)")
	# The white effect sprites (tinted by code).
	var atlas := SpriteAtlas.new()
	root.add_child(atlas)
	await process_frame
	for e in [["disk", atlas.disk, "round dot: bubbles, drops, particles"], ["glow", atlas.soft, "soft glow"],
			["ring", atlas.ring, "ring: tap ripples"], ["gear", atlas.gear, "gear (Factory zone background)"],
			["snowflake", atlas.flake, "snowflake (Flow-freeze frost)"]]:
		var img: Image = (e[1] as Texture2D).get_image()
		img.resize(img.get_width() * 4, img.get_height() * 4, Image.INTERPOLATE_LANCZOS)
		_save(img, "effects/%s.png" % e[0])
		_note("effects/%s.png" % e[0], e[2] + "; white, tinted and scaled by the game", "small, many sizes (exported 4x)")
	atlas.queue_free()


# --- Part 1c: empty frames and icons (no text: the game is in 9 languages) ---

## A chunky game button with no label: a rounded face standing on a darker
## base, which it sinks onto when pressed (as GameUI.HudButton and SpeedGauge).
static func chunky(ci: CanvasItem, w: float, h: float, bg: Color, trim: Color, down: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.anti_aliasing = true
	if down:
		bg = bg.darkened(0.25)
	var base := clampf(h * 0.08, 3.0, 6.0)
	var sink := base * 0.7 if down else 0.0
	sb.set_corner_radius_all(int(clampf(minf(w, h) * 0.22, 8.0, 18.0)))
	sb.bg_color = trim.darkened(0.62)
	ci.draw_style_box(sb, Rect2(0, base, w, h - base))
	var face := Rect2(0, sink, w, h - base)
	sb.bg_color = bg
	sb.border_color = trim
	sb.set_border_width_all(3)
	ci.draw_style_box(sb, face)
	sb.set_border_width_all(0)
	sb.bg_color = Color(1, 1, 1, 0.05)
	var inner := face.grow(-3.0)
	ci.draw_style_box(sb, Rect2(inner.position, Vector2(inner.size.x, inner.size.y * 0.45)))


func _frames_and_icons() -> void:
	var ui_size := "on a 1080 x 1920 phone, as exported"
	var gui := GameUI.new()
	var pad := Vector2(24, 24)
	var at := func(ci: CanvasItem) -> void: ci.draw_set_transform(pad, 0.0, Vector2(UI, UI))
	var px := func(w: float, h: float) -> Vector2i: return Vector2i(int(w * UI + pad.x * 2), int(h * UI + pad.y * 2))
	# Menu and panel buttons: the four kinds, normal and pressed, without text.
	for b in [["yellow", STEEL, HAZARD, 320.0, 84.0, "main action: NEW GAME, RESUME, PLAY AGAIN"],
			["blue", STEEL, WATER, 320.0, 74.0, "second action: RESTART, OK, language entries"],
			["grey", STEEL_DARK, Color("6b7d89"), 320.0, 64.0, "minor action: MAIN MENU, NO THANKS"],
			["green", Color("1d3a1f"), Color("5fbf55"), 320.0, 74.0, "WATCH AD (second chance)"]]:
		for down in [false, true]:
			var w: float = b[3]
			var h: float = b[4]
			var sb: StyleBoxFlat = gui._btn_box(b[1].darkened(0.25) if down else b[1], b[2], down)
			await shot("frames/button_%s%s.png" % [b[0], "_pressed" if down else ""], px.call(w, h + 8),
					func(ci): at.call(ci); ci.draw_style_box(sb, Rect2(0, 0, w, h)),
					"button frame, %s (%s): %s; text goes on top" % [b[0], "pressed" if down else "normal", b[5]], ui_size, true)
	# The bottom bar's square buttons: freeze, reveal, speed (and pause), no icon.
	for b in [["freeze", Color("123247"), Color("8fe8ff"), 139.0, 96.0], ["reveal", Color("3a2b0b"), HAZARD, 139.0, 96.0],
			["speed", Color("3a1d10"), Color("ff8a4a"), 139.0, 96.0], ["pause", STEEL, WATER, 56.0, 56.0]]:
		for down in [false, true]:
			var w: float = b[3]
			var h: float = b[4]
			await shot("frames/hud_button_%s%s.png" % [b[0], "_pressed" if down else ""], px.call(w, h),
					func(ci): at.call(ci); chunky(ci, w, h, b[1], b[2], down),
					"bottom-bar button frame (%s), %s; the icon sits in the middle" % [b[0], "pressed" if down else "normal"], ui_size, true)
	# Dialog panels: pause / leak / second chance / languages, and the walkthrough's coach box.
	var panel: StyleBoxFlat = gui._box(Color(STEEL, 0.97), STEEL_EDGE, 18, 4, 12)
	await shot("frames/panel.png", px.call(448, 560), func(ci):
		at.call(ci)
		ci.draw_style_box(panel, Rect2(0, 0, 448, 560))
		for c in [Vector2(16, 16), Vector2(432, 16), Vector2(16, 544), Vector2(432, 544)]:
			ci.draw_circle(c, 4.5, Color("11181d"), true, -1.0, true)
			ci.draw_circle(c - Vector2(1, 1), 2.5, Color("8fa3ab"), true, -1.0, true),
			"dialog panel (pause, LEAK DETECTED, second chance, languages): stretches to fit, rivets in the corners", ui_size, true)
	var coach: StyleBoxFlat = gui._box(Color(0.09, 0.12, 0.15, 0.96), HAZARD, 18, 3, 8)
	await shot("frames/walkthrough_box.png", px.call(448, 180), func(ci): at.call(ci); ci.draw_style_box(coach, Rect2(0, 0, 448, 180)),
			"the walkthrough's message box (stretches to fit the text)", ui_size, true)
	# The bars: the top bar under the camera, and the bottom bar behind the buttons.
	await shot("frames/top_bar.png", px.call(480, 72), func(ci):
		at.call(ci)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.035, 0.045, 0.06)
		sb.border_width_bottom = 3
		sb.border_color = Color(0.16, 0.5, 0.75)
		ci.draw_style_box(sb, Rect2(0, 0, 480, 64))
		for k in 4:
			ci.draw_rect(Rect2(0, 64 + k * 2, 480, 2), Color(0, 0, 0, 0.28 - k * 0.07)),
			"top bar (score on the left, pause on the right; the camera cutout is above the score)", ui_size)
	await shot("frames/bottom_bar.png", px.call(464, 132), func(ci):
		at.call(ci)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.06, 0.08, 0.88)
		sb.set_corner_radius_all(18)
		sb.set_border_width_all(3)
		sb.border_color = Color(0.23, 0.7, 1.0, 0.55)
		sb.anti_aliasing = true
		ci.draw_style_box(sb, Rect2(0, 0, 464, 132)),
			"bottom bar behind the three buttons", ui_size, true)
	gui.free()
	# Icons.
	await shot("icons/freeze_snowflake.png", Vector2i(400, 400), func(ci):
		ci.draw_circle(Vector2(200, 200), 180, Color("141c21"), true, -1.0, true)
		ci.draw_circle(Vector2(200, 200), 155, Color("d6f4ff"), true, -1.0, true)
		GameUI.HudButton.draw_freeze_icon(ci, Vector2(200, 200), 118.0),
			"Flow-freeze icon in its porthole (the freeze button)", "about 70 px across")
	await shot("icons/reveal_eye.png", Vector2i(400, 400), func(ci):
		ci.draw_circle(Vector2(200, 200), 180, Color("141c21"), true, -1.0, true)
		ci.draw_circle(Vector2(200, 200), 155, Color("fff3d2"), true, -1.0, true)
		GameUI.HudButton.draw_reveal_icon(ci, Vector2(200, 200), 118.0),
			"Reveal icon in its porthole (the reveal button)", "about 70 px across")
	await shot("icons/score_star.png", Vector2i(240, 240), func(ci):
		var pts := PackedVector2Array()
		for i in 10:
			pts.append(Vector2(120, 124) + Vector2.from_angle(-PI / 2.0 + i * PI / 5.0) * (100.0 if i % 2 == 0 else 45.0))
		GameUI.smooth_poly(ci, pts, HAZARD),
			"the star beside the score (top left)", "about 30 px across")
	await shot("icons/walkthrough_arrow.png", Vector2i(200, 220), func(ci):
		var s := 72.0
		var tip := Vector2(100, 190)
		var pts := PackedVector2Array([tip, tip + Vector2(-s, -s), tip + Vector2(-0.4 * s, -s), tip + Vector2(-0.4 * s, -2.2 * s),
				tip + Vector2(0.4 * s, -2.2 * s), tip + Vector2(0.4 * s, -s), tip + Vector2(s, -s)])
		var sh := PackedVector2Array()
		for q in pts:
			sh.append(q + Vector2(8, 12))
		ci.draw_colored_polygon(sh, Color(0, 0, 0, 0.5))
		ci.draw_colored_polygon(pts, HAZARD)
		var closed := pts.duplicate()
		closed.append(pts[0])
		ci.draw_polyline(closed, Color("1a1a1a"), 8.0, true),
			"the walkthrough's arrow (points at what to tap; it bobs up and down)", "about 80 x 90 px")


# --- Part 2: the real game, one piece at a time ------------------------------

## Shows only `node` (and what's inside it): hides every sibling along its
## path from the root and every other CanvasLayer (the solver's hand has its
## own), and fades out what its parents draw themselves (the steel panel
## behind a panel's button), not their children. The game is paused
## meanwhile, because it shows some things again every frame (the board
## view, the HUD buttons). Returns what to undo, for _unisolate.
func _isolate(node: Node) -> Dictionary:
	game.process_mode = Node.PROCESS_MODE_DISABLED
	var undo := {"hidden": [], "faded": []}
	var n := node
	while n != root and n != null:
		var parent: Node = n.get_parent()
		for c in parent.get_children():
			if c != n and c != vp and (c is CanvasItem or c is CanvasLayer) and c.visible:
				c.visible = false
				undo.hidden.append(c)
		if parent is CanvasItem:
			undo.faded.append([parent, parent.self_modulate])
			parent.self_modulate = Color(1, 1, 1, 0)
		n = parent
	for l in root.find_children("*", "CanvasLayer", true, false):
		if l.visible and not l.is_ancestor_of(node) and l != node:
			l.visible = false
			undo.hidden.append(l)
	return undo


func _unisolate(undo: Dictionary) -> void:
	for c in undo.hidden:
		c.visible = true
	for f in undo.faded:
		f[0].self_modulate = f[1]
	game.process_mode = Node.PROCESS_MODE_INHERIT


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Photographs `node` alone, cropped to what it draws.
func grab(node: Node, path: String, what: String, game_size: String) -> void:
	if node == null or not (node as CanvasItem).is_visible_in_tree():
		print("ART EXPORT: skipped ", path, " (not visible)")
		return
	var undo := _isolate(node)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := _trim(root.get_texture().get_image())
	_unisolate(undo)
	_save(img, path)
	_note(path, what, game_size)


## An overlay's steel panel (GameUI._overlay: a dimmed full screen, then a
## CenterContainer holding the panel).
func _panel_of(o: Control) -> Node:
	return o.get_child(1).get_child(0)


func screen(path: String, what: String) -> void:
	await RenderingServer.frame_post_draw
	_save(root.get_texture().get_image(), path)
	_note(path, what, "full screen, 1080 x 1920")


func _live() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await _frames(40)
	var ui = game.ui
	var px := "on a 1080 x 1920 phone, as exported (1 px = 1 px)"
	# The menu.
	ui.mascot._t = 2.0  # The speech bubble is showing.
	await _frames(3)
	await screen("screens/01_menu.png", "the menu")
	await grab(ui.logo, "menu/nameplate_logo.png", "the UPSTREAM nameplate with Valvy (the gauge) on it", px)
	await grab(ui.mascot, "menu/speech_bubble_watch_me_play.png", "Valvy's speech bubble (tap Valvy: the solver plays)", px)
	await grab(ui.new_game_button, "menu/button_new_game.png", "the NEW GAME button", px)
	await grab(ui.lang_button, "menu/button_language.png", "language button (opens the language list)", px)
	await grab(ui.best_label, "menu/best_score_number.png", "best score (text style)", px)
	if ui._best_caption != null:
		await grab(ui._best_caption, "menu/best_score_caption.png", "BEST SCORE caption (text style)", px)
	var backdrop = ui.title_screen.find_children("*", "TitleBackdrop", true, false)
	if not backdrop.is_empty():
		await grab(backdrop[0], "menu/background_pipes.png", "the menu's background: the wall and the pipe loops (water runs through them)", px)
	ui.show_languages()
	await _frames(5)
	await screen("screens/02_language_list.png", "the language list")
	await grab(_panel_of(ui.lang_screen), "menu/language_list.png", "the language list panel", px)
	ui.lang_screen.visible = false
	game.go_to_title()
	await _frames(5)
	# A game: the HUD and the board.
	game.tutorial_pending = false
	game.start_run(true)
	await _frames(60 * 12)
	await screen("screens/03_game.png", "a game (Valvy playing)")
	await grab(ui.btn_pause, "hud/button_pause.png", "pause button (top right)", px)
	await grab(ui.speed_gauge, "hud/button_speed_gauge.png", "speed button (hold: faster water), Valvy's face", px)
	await grab(ui.btn_freeze, "hud/button_freeze.png", "Flow-freeze button (stops the water a while), with its count", px)
	await grab(ui.btn_reveal, "hud/button_reveal.png", "Reveal button (opens hatches ahead), with its count", px)
	for k in ui.stat_plates:
		await grab(ui.stat_plates[k], "hud/score_star.png", "the star at the top left, before the score (the number is text)", px)
	# The board alone: background, tiles and water, no UI.
	await grab(game.world_view if game.world_view != null else game.renderer, "screens/04_board_only.png",
			"the board without the UI: background, floor, pipes, water", px)
	# Faster: the speed badge (briefly, before the water runs out of pipe).
	game.on_gauge(true)
	await _frames(40)
	await grab(ui.speed_badge, "hud/speed_badge.png", "speed badge (FAST xN, x points) while holding", px)
	await screen("screens/05_game_fast.png", "holding the speed button")
	game.on_gauge(false)
	# Flow-freeze.
	game.freezes = maxi(1, game.freezes)
	game.use_freeze()
	await _frames(40)
	await screen("screens/06_game_frozen.png", "Flow-freeze: frost over the board")
	await grab(ui.btn_freeze, "hud/button_freeze_running.png", "Flow-freeze button while the freeze runs (ice drains)", px)
	await grab(ui.speed_gauge, "hud/button_speed_gauge_frozen.png", "speed button while frozen (icy face)", px)
	# Pause.
	game.toggle_pause()
	await _frames(10)
	await screen("screens/07_pause.png", "paused")
	await grab(_panel_of(ui.pause_screen), "panels/pause_panel.png", "the pause panel", px)
	game.toggle_pause()
	await _frames(5)
	# A toast and a banner.
	ui.show_toast("VALVY IS PLAYING", Color("9dff8a"))
	await _frames(4)
	await grab(ui.toast, "hud/toast_text.png", "toast message (text style)", px)
	ui.show_banner(Zones.title(1))
	await _frames(20)
	await grab(ui.banner, "hud/banner_zone.png", "zone banner (text style)", px)
	# The leak and the game over panel.
	game.ai.set_enabled(false)
	game.on_gauge(true)
	var g := 0
	while game.state != game.State.GAMEOVER and g < 60 * 40:
		await process_frame
		g += 1
	game.on_gauge(false)
	await _frames(90)
	await screen("screens/08_game_over.png", "the game over panel (LEAK DETECTED)")
	await grab(_panel_of(ui.over_screen), "panels/game_over_panel.png", "the game over panel", px)
	for b in ui.over_screen.find_children("*", "Button", true, false):
		if (b as Button).is_visible_in_tree():
			await grab(b, "panels/button_%s.png" % (b as Button).text.to_lower().replace(" ", "_"), "panel button", px)
	# The second chance offer.
	ui.show_second_chance()
	await _frames(10)
	await screen("screens/09_second_chance.png", "the second chance offer (watch an ad)")
	await grab(_panel_of(ui.offer_screen), "panels/second_chance_panel.png", "the second chance panel", px)
	# The walkthrough's coach panel and arrow.
	game.go_to_title()
	await _frames(5)
	game.tutorial_pending = true
	game.start_run(false)
	await _frames(60 * 2)
	await screen("screens/10_walkthrough.png", "the first-run walkthrough")
	if game.tutorial != null:
		await grab(game.tutorial, "panels/walkthrough_coach.png", "the walkthrough's coach panel and arrow", px)
