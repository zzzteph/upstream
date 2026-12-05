## ============================================================================
##  TITLE BACKDROP - the main screen's own background.
## ============================================================================
## A pump-station wall (steel plates, seams, rivets, a hazard strip on the
## floor) and closed pipe loops round the UPSTREAM nameplate: Valvy, the
## gauge on it, is the pump. The loops are one circuit: the water leaves the
## plate through the top of the first loop (the one over the gauge), winds
## round the screen and comes back into the plate from below, then goes out
## through the next loop, and so on, one loop at a time. Valvy's needle
## (fill_level) climbs slowly with it and reaches the top just as the water
## gets back from the last loop. Then it waits, drains and starts again. The menu
## tells us where the plate, the gauge and the buttons are (`layout_source`);
## the loops are rebuilt when they move. The wall, the pipes and the floor
## never move, so they are drawn once per layout into a SubViewport, copied
## into a plain texture (a render target also keeps a depth buffer: twice the
## memory) and freed while the menu is away: the screen then costs a single
## draw call for them instead of about 800. Only the water is redrawn each
## frame.
class_name TitleBackdrop
extends Control


class DrawLayer:
	extends Control
	var draw_cb: Callable

	func _draw() -> void:
		draw_cb.call(self)


const FLOW_SPEED := 4.0        ## Cells per second the water moves (in the longest loop).
const PAUSE_CELLS := 6.0       ## Pause once it's back before the loops drain and refill.
const EDGE := 16.0             ## The outermost columns' centres, in from the screen's sides.

## Returns {"plate": Rect2, "gauge": Vector2, "avoid": Array of Rect2,
## "cover": Array of Rect2}, in global coordinates: the nameplate the pipes
## come out of and go back into, Valvy's centre, what they must keep clear of
## (text) and what they may pass straight behind (solid buttons).
var layout_source: Callable

var time := 0.0
var _cell := 64.0
var _paths: Array = []         ## Each path: Array of {c: Vector2i, en: int, ex: int}, in the order the water goes round.
var _starts: Array = []        ## Cells of the circuit before each loop (the water reaches loop k after _starts[k] cells).
var _total := 0.0              ## Cells in the whole circuit.
var _goo: DrawLayer
var _floor: DrawLayer          ## The floor strip again (from the baked texture), over the water that runs into it.
var _bake: SubViewport         ## Draws the wall, pipes and floor, once per layout (then freed).
var _tex: Texture2D            ## What it drew (null while the menu is hidden).
var _bake_scale := 1.0         ## Its pixels per local unit (the screen's, so it stays sharp).
var _bake_id := 0
var _layout_key: Array = []
var _plate := Rect2()          ## Local coordinates.
var _gauge := Vector2.ZERO     ## Local coordinates.
var _avoid: Array = []         ## Local Rect2s.
var _cover: Array = []         ## Local Rect2s.
var _foot := INF               ## Local y the loops stay above (the menu's footer: version, language).
var _straight := {}            ## Cells beside text or the plate, or behind a button: 1 = a loop may pass up/down, 2 = across, 0 = not at all.
var _beside := {}              ## Cells beside the plate (the same, before the stems are found).
var _x0 := 0.0                 ## Offsets that centre the pipe grid.
var _y0 := 0.0
var _cols := 4
var _rows := 4
var _glow: GradientTexture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	_glow = GradientTexture2D.new()
	_glow.gradient = g
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	_glow.width = 128
	_glow.height = 128
	_goo = _make_layer(self, _draw_goo)
	_floor = _make_layer(self, _draw_floor_top)  # The runs that reach the floor go into it.


func _make_layer(parent: Node, cb: Callable) -> DrawLayer:
	var l := DrawLayer.new()
	l.draw_cb = cb
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	if parent is Control:
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
	return l


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		if _tex != null:  # Give the texture back while a run is on.
			_free_bake()
			_tex = null
		return
	time += dt
	var key := _read_layout()
	var px := _px_scale()
	key.append(px)
	if key != _layout_key:
		_layout_key = key
		_build_paths()
		_rebake(px)
	elif _tex == null:
		_rebake(px)
	# Only the water moves.
	_goo.queue_redraw()


## Screen pixels per local unit, in steps so small wobbles don't rebake.
func _px_scale() -> float:
	if not is_inside_tree():
		return 1.0
	var xf := get_viewport().get_final_transform() * get_global_transform_with_canvas()
	return clampf(snappedf(xf.get_scale().x, 0.05), 0.25, 4.0)


## Draws the wall, the pipes and the floor into the texture, once.
func _rebake(px: float) -> void:
	if _bake == null:
		_bake = SubViewport.new()
		_bake.disable_3d = true
		_bake.transparent_bg = false
		_bake.gui_disable_input = true
		_bake.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_bake)
		_make_layer(_bake, _draw_wall)
		_make_layer(_bake, _draw_pipes)
		_make_layer(_bake, _draw_floor)
	_bake_scale = minf(px, 4096.0 / maxf(1.0, maxf(size.x, size.y)))
	_bake.size = Vector2i(maxi(1, ceili(size.x * _bake_scale)), maxi(1, ceili(size.y * _bake_scale)))
	_bake.canvas_transform = Transform2D(0.0, Vector2(_bake_scale, _bake_scale), 0.0, Vector2.ZERO)
	for l in _bake.get_children():
		(l as Control).size = size
		(l as CanvasItem).queue_redraw()
	_bake.render_target_update_mode = SubViewport.UPDATE_ONCE
	_tex = _bake.get_texture()  # (Shown as is until the copy is ready.)
	_bake_id += 1
	_keep_bake(_bake_id)
	queue_redraw()
	_floor.queue_redraw()


## Once the SubViewport has drawn, keeps a copy of its pixels and frees it.
func _keep_bake(id: int) -> void:
	await RenderingServer.frame_post_draw
	if id != _bake_id or _bake == null or not is_inside_tree():
		return
	var img := _bake.get_texture().get_image()
	if img == null or img.is_empty():
		return  # (No renderer: keep showing the SubViewport.)
	_tex = ImageTexture.create_from_image(img)
	_free_bake()
	queue_redraw()
	_floor.queue_redraw()


func _free_bake() -> void:
	if _bake != null:
		_bake.queue_free()
		_bake = null


## Where the nameplate and the menu's buttons are now (local coordinates).
func _read_layout() -> Array:
	_plate = Rect2()
	_gauge = Vector2.ZERO
	_avoid = []
	_cover = []
	_foot = INF
	if layout_source.is_valid():
		var inv := get_global_transform().affine_inverse()
		var lay: Dictionary = layout_source.call()
		var pr: Rect2 = lay.get("plate", Rect2())
		if pr.has_area():
			_plate = (inv * pr).abs()
		if lay.has("gauge"):
			_gauge = inv * (lay["gauge"] as Vector2)
		for r in lay.get("avoid", []):
			if (r as Rect2).has_area():
				_avoid.append((inv * (r as Rect2)).abs())
		for r in lay.get("cover", []):
			if (r as Rect2).has_area():
				_cover.append((inv * (r as Rect2)).abs())
		_foot = (inv * Vector2(0.0, float(lay.get("foot", INF)))).y if lay.has("foot") else INF
	var key: Array = [size, _plate.position.round(), _plate.size.round(), _gauge.round(), roundf(minf(_foot, 1e6))]
	for r in _avoid + _cover:
		key.append((r as Rect2).position.round())
		key.append((r as Rect2).size.round())
	return key


## A step on the grid (rows count down the screen).
func _step(d: int) -> Vector2i:
	var v: Vector2i = Pieces.DIR_VEC[d]
	return Vector2i(v.x, -v.y)


func _in_grid(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < _cols and c.y < _rows


func _cell_rect(c: Vector2i) -> Rect2:
	return Rect2(_x0 + c.x * _cell, _y0 + c.y * _cell, _cell, _cell)


## The grid for a screen `sz`: [cell size, left offset], so that a column
## runs down each side EDGE px in from it (on a phone, the way past the
## nameplate).
static func grid_for(sz: Vector2) -> Vector2:
	var want := clampf(minf(sz.x, sz.y) * 0.1, 40.0, 92.0)
	var n := maxi(3, roundi((sz.x - 2.0 * EDGE) / want))
	var cell := (sz.x - 2.0 * EDGE) / n
	return Vector2(cell, EDGE - cell * 0.5)


## How far in from each side the menu keeps the nameplate, so a pipe fits
## past it.
static func side_gap(sz: Vector2) -> float:
	return EDGE + grid_for(sz).x * 0.3 + 8.0


## The pipe loops. Each leaves the nameplate through its top edge (the first
## right above Valvy's gauge), winds round its side of the screen - up to the
## top, down the side, along the bottom - and comes back into the plate from
## below (the first right under the gauge). Where there's room, a smaller
## loop runs inside each big one, like contour lines. They keep clear of the
## text and of each other and may pass straight behind NEW GAME. Seeded, so
## the same screen always gets the same pipes.
func _build_paths() -> void:
	_paths.clear()
	var g := grid_for(size)
	_cell = g.x
	_x0 = g.y
	_cols = roundi((size.x - 2.0 * EDGE) / _cell) + 1
	_rows = maxi(4, int(ceil(size.y / _cell)))
	_y0 = (size.y - _rows * _cell) * 0.5
	var plate := _plate
	if not plate.has_area():
		plate = Rect2(size * 0.5 - Vector2(_cell * 2.0, _cell * 0.7), Vector2(_cell * 4.0, _cell * 1.4))
	var gauge := _gauge if _gauge != Vector2.ZERO else Vector2(plate.position.x + plate.size.y * 0.5, plate.get_center().y)
	_build_loops(plate, gauge, false)
	if _paths.size() < 2:
		# A cramped screen: let them tuck behind NEW GAME any way they like.
		var strict := _paths.duplicate()
		_build_loops(plate, gauge, true)
		if _paths.size() < strict.size():
			_paths = strict
	# The order the water goes round them: first the loop over the gauge,
	# then across the plate, one after another.
	_paths.sort_custom(func(a: Array, b: Array) -> bool:
		return absf(_cell_center(a[0]["c"]).x - gauge.x) < absf(_cell_center(b[0]["c"]).x - gauge.x))
	_starts = []
	_total = 0.0
	for path in _paths:
		_starts.append(_total)
		_total += float((path as Array).size())


func _build_loops(plate: Rect2, gauge: Vector2, relaxed: bool) -> void:
	_paths.clear()
	# Cells the loops can't use: under the plate, or too near text or the
	# edge of a button. Beside text a loop may pass straight by, and behind a
	# button straight through (_straight: 1 = up/down, 2 = across).
	var taken := {}
	var inside := {}
	_straight = {}
	_beside = {}
	var body := _cell * 0.3  # Half a pipe's width, flanges and all.
	for r in _rows:
		for c in _cols:
			var cell := Vector2i(c, r)
			var full := _cell_rect(cell)
			var cr := full.grow(-_cell * 0.12)
			var ctr := full.get_center()
			if plate.has_point(ctr):
				inside[cell] = true
			var vbar := Rect2(ctr.x - body, full.position.y, body * 2.0, _cell)
			var hbar := Rect2(full.position.x, ctr.y - body, _cell, body * 2.0)
			if ctr.y > _pipe_floor() - _cell * 0.1 or ctr.y < 0.0:
				taken[cell] = true
			var pg := plate.grow(4.0)
			if cr.intersects(pg):
				# Beside the plate a loop may pass straight by; under its edge
				# only a stem in or out (see below).
				var pm := 3
				if vbar.intersects(pg):
					pm &= ~1
				if hbar.intersects(pg):
					pm &= ~2
				if pm == 0:
					taken[cell] = true
				else:
					_beside[cell] = pm
			var m := 3
			var near := false
			for a in _avoid:
				var ar := (a as Rect2).grow(6.0)
				if cr.intersects(ar):
					near = true
					if vbar.intersects(ar):
						m &= ~1
					if hbar.intersects(ar):
						m &= ~2
			for bt in _cover:
				var br: Rect2 = bt
				if relaxed or not cr.intersects(br.grow(6.0)):
					continue
				near = true
				var bm := 0
				if (ctr.x - body >= br.position.x + 4.0 and ctr.x + body <= br.end.x - 4.0) or not vbar.intersects(br.grow(4.0)):
					bm |= 1
				if (ctr.y - body >= br.position.y + 4.0 and ctr.y + body <= br.end.y - 4.0) or not hbar.intersects(br.grow(4.0)):
					bm |= 2
				m &= bm
			if near:
				_straight[cell] = m
				if m == 0:
					taken[cell] = true
	# Ways in and out of the plate (the stems may pass under its edge; the
	# loops only straight by it).: a cell under its top (bottom) edge, the
	# next one straddling the edge (straight up or down) and the one beyond.
	var tops: Array = []
	var bottoms: Array = []
	for cell in inside:
		var ctr := _cell_rect(cell).get_center()
		if absf(ctr.x - plate.get_center().x) > plate.size.x * 0.5 - _cell * 0.35 - 10.0:
			continue  # Away from the plate's rounded corners.
		for d in [Pieces.N, Pieces.S]:
			var n: Vector2i = cell + _step(d)
			var n2: Vector2i = n + _step(d)
			if inside.has(n) or not _in_grid(n2) or taken.has(n2) or not _crosses(n, d) or not _crosses(n2, d):
				continue
			(tops if d == Pieces.N else bottoms).append({"c": cell, "n": n, "n2": n2})
	for cell in _beside:
		_straight[cell] = _straight.get(cell, 3) & _beside[cell]
		if _straight[cell] == 0:
			taken[cell] = true
	var cx := plate.get_center().x
	var top_y := _y0 + _cell * (0.5 if _y0 > -_cell * 0.2 else 1.5)
	var bot_y := _pipe_floor() - _cell * 0.7
	var used := {}
	for s: int in [-1, 1]:
		# The innermost loop starts right above the gauge (its mirror image on
		# the right); a second, bigger one round it where there's room.
		var px := gauge.x if s < 0 else plate.end.x - (gauge.x - plate.position.x)
		var room := plate.position.x if s < 0 else size.x - plate.end.x
		var m := 2 if room > _cell * 4.0 and plate.position.y - top_y > _cell * 4.0 and bot_y - plate.end.y > _cell * 4.0 else 1
		for j in m:
			var outer := j == m - 1
			var t := float(j + 1) / m
			var lx := lerpf(px, cx + s * _cell * 0.6, float(j) / m)
			var x_out := lerpf(plate.position.x - _cell * 1.2 if s < 0 else plate.end.x + _cell * 1.2, _cell_center(Vector2i(0 if s < 0 else _cols - 1, 0)).x, t)
			var y_top := lerpf(plate.position.y - _cell * 1.5, top_y, t)
			var y_bot := lerpf(plate.end.y + _cell * 1.5, bot_y, t)
			var top: Dictionary = _nearest_port(tops, lx, s, cx, used, taken)
			var bot: Dictionary = _nearest_port(bottoms, lx, s, cx, used, taken)
			if top.is_empty() or bot.is_empty():
				continue
			var tx := _cell_rect(top["n2"]).get_center().x
			var bx := _cell_rect(bot["n2"]).get_center().x
			var wps: Array = []
			if outer:
				# Round the middle too: in towards the centre, up, out to the
				# side, down it, back in along the bottom and up to the plate.
				var xm := cx + s * _cell * 0.6
				var ym_top := lerpf(plate.position.y, y_top, 0.5)
				var ym_bot := lerpf(plate.end.y, y_bot, 0.5)
				wps = [Vector2(tx, ym_top), Vector2(xm, ym_top), Vector2(xm, y_top), Vector2(x_out, y_top),
						Vector2(x_out, y_bot), Vector2(xm, y_bot), Vector2(xm, ym_bot), Vector2(bx, ym_bot)]
			else:
				wps = [Vector2(tx, y_top), Vector2(x_out, y_top), Vector2(x_out, y_bot), Vector2(bx, y_bot)]
			var walk: Array = []
			for attempt in 4:
				var rng := RandomNumberGenerator.new()
				rng.seed = 7 + attempt * 101 + j * 13 + (s + 1) * 1000
				walk = _walk_loop(top["n2"], bot["n2"], wps, taken, rng)
				if not walk.is_empty():
					break
				if attempt == 1:
					wps = [Vector2(tx, y_top), Vector2(x_out, y_top), Vector2(x_out, y_bot), Vector2(bx, y_bot)]
			if walk.is_empty():
				continue
			var path: Array = [{"c": top["c"], "en": Pieces.S, "ex": Pieces.N}, {"c": top["n"], "en": Pieces.S, "ex": Pieces.N}]
			path.append_array(walk)
			path.append({"c": bot["n"], "en": Pieces.S, "ex": Pieces.N})
			path.append({"c": bot["c"], "en": Pieces.S, "ex": Pieces.N})
			used[top["c"]] = true
			used[bot["c"]] = true
			for p in path:
				taken[p["c"]] = true
			_paths.append(path)


## The free way in or out of the plate on side `s` nearest to x.
func _nearest_port(ports: Array, x: float, s: int, cx: float, used: Dictionary, taken: Dictionary) -> Dictionary:
	var best := {}
	var best_d := INF
	for pt in ports:
		var ctr := _cell_rect(pt["c"]).get_center()
		if (ctr.x - cx) * s < -_cell * 0.5 or used.has(pt["c"]) or taken.has(pt["n2"]):
			continue
		var d := absf(ctr.x - x)
		if d < best_d:
			best_d = d
			best = pt
	return best


## A run may go through `cell` heading `d` (always, unless it's beside text
## or behind a button and that's not the way it may pass).
func _crosses(cell: Vector2i, d: int) -> bool:
	if not _straight.has(cell):
		return true
	return (_straight[cell] & (1 if d == Pieces.N or d == Pieces.S else 2)) != 0


## A loop from `start` (just out of the plate's top, entered from below) to
## `goal` (just under the plate's bottom, left going up into it), by way of
## the waypoints: mostly straight, turning now and then, never through a
## taken cell (nor round a corner beside text or behind a button). Backs up
## out of dead ends. [] if there's no way.
func _walk_loop(start: Vector2i, goal: Vector2i, wps: Array, taken: Dictionary, rng: RandomNumberGenerator) -> Array:
	var targets: Array = []
	for w in wps:
		targets.append(_snap(w, taken))
	targets.append(_cell_rect(goal).get_center())
	var seen := {start: true}
	var wp0 := _advance(start, 0, targets)
	var stack: Array = [{"c": start, "en": Pieces.S, "run": 1, "wp": wp0,
			"opts": _loop_options(start, Pieces.S, 1, wp0, targets, goal, taken, seen, rng)}]
	var budget := 5000
	while not stack.is_empty() and budget > 0:
		budget -= 1
		var top: Dictionary = stack.back()
		var opts: Array = top["opts"]
		if opts.is_empty():
			seen.erase(top["c"])
			stack.pop_back()
			continue
		var d: int = opts.pop_front()
		var n: Vector2i = top["c"] + _step(d)
		top["ex"] = d
		if n == goal:
			var path: Array = []
			for f in stack:
				path.append({"c": f["c"], "en": f["en"], "ex": f["ex"]})
			path.append({"c": goal, "en": Pieces.opposite(d), "ex": Pieces.N})
			return path
		var run: int = top["run"] + 1 if d == Pieces.opposite(top["en"]) else 0
		var wp := _advance(n, top["wp"], targets)
		seen[n] = true
		stack.append({"c": n, "en": Pieces.opposite(d), "run": run, "wp": wp,
				"opts": _loop_options(n, Pieces.opposite(d), run, wp, targets, goal, taken, seen, rng)})
	return []


## The nearest free cell's centre to `p`.
func _snap(p: Vector2, taken: Dictionary) -> Vector2:
	var best := p
	var best_d := INF
	for r in _rows:
		for c in _cols:
			var cell := Vector2i(c, r)
			if taken.has(cell):
				continue
			var ctr := _cell_rect(cell).get_center()
			var d := ctr.distance_squared_to(p)
			if d < best_d:
				best_d = d
				best = ctr
	return best


## Past every waypoint `cell` is close to.
func _advance(cell: Vector2i, wp: int, targets: Array) -> int:
	var ctr := _cell_rect(cell).get_center()
	while wp < targets.size() - 1 and ctr.distance_to(targets[wp]) < _cell * 1.2:
		wp += 1
	return wp


## Where a loop in `cell` (entered from `entry`) can go next, best first:
## towards the next waypoint, rather straight on, with a little chance. The
## goal only once every waypoint is behind it, and only from below or the
## side (it leaves going up).
func _loop_options(cell: Vector2i, entry: int, run: int, wp: int, targets: Array, goal: Vector2i,
		taken: Dictionary, seen: Dictionary, rng: RandomNumberGenerator) -> Array:
	var here := _cell_rect(cell).get_center()
	var to: Vector2 = (targets[wp] - here).normalized()
	var last := wp == targets.size() - 1
	var scored: Array = []
	for d in 4:
		if d == entry:
			continue
		var n: Vector2i = cell + _step(d)
		var straight := d == Pieces.opposite(entry)
		if not _in_grid(n) or (_straight.has(cell) and not straight) or not _crosses(n, d):
			continue
		if n == goal:
			if last and d != Pieces.S and (not _straight.has(n) or d == Pieces.N):
				scored.append([100.0, d])
			continue
		if taken.has(n) or seen.has(n):
			continue
		var sc := Vector2(_step(d)).dot(to) * 1.2 + rng.randf() * 0.9
		if straight:
			sc += 0.45 if run < 4 else 0.1
		elif run < 1:
			sc -= 0.6  # No zig-zags.
		scored.append([sc, d])
	scored.sort_custom(func(x, y): return x[0] > y[0])
	var out: Array = []
	for e in scored:
		out.append(e[1])
	return out


## The top of the hazard strip along the floor.
func floor_y() -> float:
	return size.y - maxf(14.0, _cell * 0.3)


## How low the loops may go: above the floor and the menu's footer row.
func _pipe_floor() -> float:
	return minf(floor_y(), _foot - _cell * 0.2)


## Seconds the water takes to get round (every loop at once: the longest at
## FLOW_SPEED, within 8 to 20 s, so the needle climbs slowly), and the pause
## once it's back, while it drains.
func _fill_time() -> float:
	return clampf(maxf(1.0, _total) / FLOW_SPEED, 8.0, 30.0)


func _pause_time() -> float:
	return PAUSE_CELLS / FLOW_SPEED


## Where the cycle is: [how far round the whole circuit the water is (0..1),
## how much of it is left as it drains (1..0)].
func _cycle() -> Vector2:
	var tf := _fill_time()
	var tp := _pause_time()
	var tc := fposmod(time, tf + tp)
	if tc < tf:
		return Vector2(tc / tf, 1.0)
	return Vector2(1.0, 1.0 - (tc - tf) / tp)


## For the gauge on the nameplate: 0..1 as the water goes round the loops,
## at the top the moment it's back from the last one, easing down as they drain.
func fill_level() -> float:
	var cy := _cycle()
	return cy.x * smoothstep(0.0, 1.0, cy.y)


## How many cells of loop `k` the water has filled (it fills the loops one
## after another).
func filled_cells(k: int) -> float:
	if k >= _starts.size():
		return 0.0
	return clampf(_cycle().x * _total - float(_starts[k]), 0.0, float((_paths[k] as Array).size()))


func _cell_center(cell: Vector2i) -> Vector2:
	return Vector2(_x0 + (cell.x + 0.5) * _cell, _y0 + (cell.y + 0.5) * _cell)


func _draw() -> void:
	if _tex != null:
		draw_texture_rect(_tex, Rect2(Vector2.ZERO, size), false)


## Pump-station wall: dark steel plates with seams and rivets.
func _draw_wall(ci: CanvasItem) -> void:
	var sz: Vector2 = (ci as Control).size
	var top := Color("1f2c35")
	var bottom := Color("0a1015")
	ci.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(sz.x, 0), sz, Vector2(0, sz.y)]),
			PackedColorArray([top, top, bottom, bottom]))
	var pw := maxf(160.0, _cell * 3.0)
	var ph := maxf(120.0, _cell * 2.2)
	var seam := Color(0, 0, 0, 0.35)
	var lit := Color(1, 1, 1, 0.05)
	var x := fposmod(sz.x * 0.5, pw) - pw
	while x < sz.x:
		ci.draw_rect(Rect2(x, 0, 2, sz.y), seam)
		ci.draw_rect(Rect2(x + 2, 0, 1, sz.y), lit)
		x += pw
	var y := ph * 0.5
	while y < sz.y:
		ci.draw_rect(Rect2(0, y, sz.x, 2), seam)
		ci.draw_rect(Rect2(0, y + 2, sz.x, 1), lit)
		var rx := fposmod(sz.x * 0.5, pw) - pw
		while rx < sz.x + pw:
			for d in [-10.0, 10.0]:
				ci.draw_circle(Vector2(rx + d + 2.0, y + d * 0.0 + 9.0), 2.5, Color(0, 0, 0, 0.45), true, -1.0, true)
				ci.draw_circle(Vector2(rx + d + 1.5, y + 8.5), 1.2, Color(1, 1, 1, 0.12), true, -1.0, true)
			rx += pw
		y += ph
	# Cold blue light behind the nameplate.
	var c := Vector2(sz.x * 0.5, sz.y * 0.36)
	var gr := minf(sz.x, sz.y) * 0.6
	ci.draw_texture_rect(_glow, Rect2(c - Vector2(gr, gr), Vector2(gr, gr) * 2.0), false, Color(0.23, 0.7, 1.0, 0.13))


func _draw_pipes(ci: CanvasItem) -> void:
	var pal := Zones.theme(0)
	for path in _paths:
		for p in path:
			PipeArt.draw_pipe(ci, _cell_center(p["c"]), _cell, Pieces.piece_for(p["en"], p["ex"]), pal, null, 0.6)


func _draw_goo(ci: CanvasItem) -> void:
	var pal := Zones.theme(0)
	var goo: Color = pal["goo"]
	var alpha := clampf(_cycle().y, 0.0, 1.0)
	for k in _paths.size():
		var path: Array = _paths[k]
		var p := filled_cells(k)
		if p <= 0.0:
			break  # (The later loops are still dry.)
		for i in path.size():
			var f := clampf(p - i, 0.0, 1.0)
			if f <= 0.0:
				break
			var cell: Dictionary = path[i]
			var center := _cell_center(cell["c"])
			PipeArt.stroke(ci, center, _cell, cell["en"], cell["ex"], PipeArt.W_GOO * _cell * 2.4, PipeArt.fade(goo, 0.12 * alpha), 0.0, f)
			PipeArt.goo(ci, center, _cell, cell["en"], cell["ex"], f, goo, 0.85 * alpha, time, i * 13, false)


## Hazard strip along the floor (over the pipes that run into it).
func _draw_floor(ci: Control) -> void:
	var band := _floor_rect()
	band.position.y += 3.0
	band.size.y -= 3.0
	ci.draw_rect(band, Color("ffc928"))
	var w := band.size.y * 1.6
	var sx := -band.size.y
	while sx < ci.size.x:
		GameUI.smooth_poly(ci, PackedVector2Array([Vector2(sx, band.end.y), Vector2(sx + w * 0.5, band.end.y),
				Vector2(sx + w * 0.5 + band.size.y, band.position.y), Vector2(sx + band.size.y, band.position.y)]), Color("1a1a1a"))
		sx += w
	ci.draw_rect(Rect2(0, band.position.y - 3, ci.size.x, 3), Color("11181d"))


## The floor strip and the dark line over it.
func _floor_rect() -> Rect2:
	var h := maxf(14.0, _cell * 0.3)
	return Rect2(0, size.y - h - 3.0, size.x, h + 3.0)


## The floor strip, copied from the baked texture, over the water.
func _draw_floor_top(ci: CanvasItem) -> void:
	if _tex == null:
		return
	var r := _floor_rect()
	ci.draw_texture_rect_region(_tex, r, Rect2(r.position * _bake_scale, r.size * _bake_scale))
