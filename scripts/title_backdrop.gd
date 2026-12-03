## ============================================================================
##  TITLE BACKDROP - the main screen's own background.
## ============================================================================
## A pump-station wall (steel plates, seams, rivets, a hazard strip on the
## floor) and pipe runs that come out from under the UPSTREAM nameplate -
## Valvy, the gauge on it, is the pump - and wind across the whole screen to
## its edges, round the menu's buttons and text. Water pumps out through all
## of them together on a loop: it reaches the end of every run at the same
## moment, waits, drains and starts again. fill_level() tells Valvy's needle
## how far it has got. The menu tells us where the plate and its buttons are
## (`layout_source`); the runs are rebuilt when they move, drawn once, and
## only the water is redrawn each frame.
class_name TitleBackdrop
extends Control


class DrawLayer:
	extends Control
	var draw_cb: Callable

	func _draw() -> void:
		draw_cb.call(self)


const FLOW_SPEED := 4.0        ## Cells per second the water moves (in the longest run).
const PAUSE_CELLS := 6.0       ## Pause at the ends before the runs drain and refill.
const MIN_RUN := 4             ## Shorter runs are dropped (they'd be stubs).

## Returns {"plate": Rect2, "avoid": Array of Rect2, "cover": Array of Rect2},
## in global coordinates: the nameplate the pipes come out of, what they must
## keep clear of (text) and what they may pass straight behind (solid buttons).
var layout_source: Callable

var time := 0.0
var _cell := 64.0
var _paths: Array = []         ## Each path: Array of {c: Vector2i, en: int, ex: int}
var _pipes: DrawLayer
var _goo: DrawLayer
var _floor: DrawLayer
var _layout_key: Array = []
var _plate := Rect2()          ## Local coordinates.
var _avoid: Array = []         ## Local Rect2s.
var _cover: Array = []         ## Local Rect2s.
var _straight := {}            ## Cells beside text or behind a button: 1 = a run may pass up/down, 2 = across, 0 = not at all.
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
	_pipes = _make_layer(_draw_pipes)
	_goo = _make_layer(_draw_goo)
	_floor = _make_layer(_draw_floor)  # The runs that reach the floor go into it.


func _make_layer(cb: Callable) -> DrawLayer:
	var l := DrawLayer.new()
	l.draw_cb = cb
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(l)
	return l


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	time += dt
	var key := _read_layout()
	if key != _layout_key:
		_layout_key = key
		_build_paths()
		queue_redraw()
		_pipes.queue_redraw()
		_floor.queue_redraw()
	_goo.queue_redraw()
	queue_redraw()


## Where the nameplate and the menu's buttons are now (local coordinates).
func _read_layout() -> Array:
	_plate = Rect2()
	_avoid = []
	_cover = []
	if layout_source.is_valid():
		var inv := get_global_transform().affine_inverse()
		var lay: Dictionary = layout_source.call()
		var pr: Rect2 = lay.get("plate", Rect2())
		if pr.has_area():
			_plate = (inv * pr).abs()
		for r in lay.get("avoid", []):
			if (r as Rect2).has_area():
				_avoid.append((inv * (r as Rect2)).abs())
		for r in lay.get("cover", []):
			if (r as Rect2).has_area():
				_cover.append((inv * (r as Rect2)).abs())
	var key: Array = [size, _plate.position.round(), _plate.size.round()]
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


## The pipe runs. Each starts under the nameplate and leaves it through one
## of its edges, then winds out to a point on the screen's edge - the targets
## are spread round the whole edge, so between them the runs cover the
## screen - keeping clear of the buttons and of each other. Seeded, so the
## same screen always gets the same pipes.
func _build_paths() -> void:
	_paths.clear()
	_cell = clampf(minf(size.x, size.y) * 0.1, 40.0, 92.0)
	_cols = maxi(4, int(ceil(size.x / _cell)))
	_rows = maxi(4, int(ceil(size.y / _cell)))
	_x0 = (size.x - _cols * _cell) * 0.5
	_y0 = (size.y - _rows * _cell) * 0.5
	var plate := _plate
	if not plate.has_area():
		plate = Rect2(size * 0.5 - Vector2(_cell, _cell) * 0.6, Vector2(_cell, _cell) * 1.2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# Cells the runs can't use: under the plate, or too near text or the
	# edge of a button. Beside text a run may pass straight by, and behind a
	# button straight through (_straight: 1 = up/down, 2 = across).
	var taken := {}
	var inside := {}
	_straight = {}
	var body := _cell * 0.3  # Half a pipe's width, flanges and all.
	for r in _rows:
		for c in _cols:
			var cell := Vector2i(c, r)
			var full := _cell_rect(cell)
			var cr := full.grow(-_cell * 0.12)
			var ctr := full.get_center()
			if plate.has_point(ctr):
				inside[cell] = true
			if cr.intersects(plate.grow(4.0)):
				taken[cell] = true  # (Still noted below: a stem out of the plate may pass here.)
			var vbar := Rect2(ctr.x - body, full.position.y, body * 2.0, _cell)
			var hbar := Rect2(full.position.x, ctr.y - body, _cell, body * 2.0)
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
				if not cr.intersects(br.grow(6.0)):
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
	# Ways out of the plate: a cell under its edge, the next one (straddling
	# the edge, so it runs straight out) and the first free one beyond.
	var ports: Array = []
	for cell in inside:
		var ctr := _cell_rect(cell).get_center()
		for d in 4:
			var n: Vector2i = cell + _step(d)
			var n2: Vector2i = n + _step(d)
			if inside.has(n) or not _in_grid(n) or not _in_grid(n2) or taken.has(n2):
				continue
			if not _crosses(n, d) or not _crosses(n2, d):
				continue
			# Away from the plate's rounded corners.
			var along := absf(ctr.x - plate.get_center().x) if d == Pieces.N or d == Pieces.S else absf(ctr.y - plate.get_center().y)
			var half := plate.size.x * 0.5 if d == Pieces.N or d == Pieces.S else plate.size.y * 0.5
			if along > half - _cell * 0.35 - 10.0:
				continue
			ports.append({"c": cell, "d": d, "n": n, "n2": n2})
	if ports.is_empty():
		return
	# Targets spread evenly round the screen's edge.
	var free := _rows * _cols - taken.size()
	var count := clampi(roundi(free / 16.0), 4, 12)
	var perim := 2.0 * (size.x + size.y)
	var off := rng.randf() * perim / count
	var used := {}
	for i in count:
		var target := _edge_point(fposmod(off + perim * i / count, perim))
		# The ways out of the plate that head that way best (the next one if
		# a run can't get out from there).
		var order: Array = []
		for k in ports.size():
			var pt: Dictionary = ports[k]
			if used.has(pt["c"]) or taken.has(pt["n2"]):
				continue
			var from := _cell_rect(pt["n2"]).get_center()
			var dirv := Vector2(_step(pt["d"]))
			order.append([dirv.dot((target - from).normalized()) - from.distance_to(target) / maxf(1.0, size.length()) * 0.8, k])
		order.sort_custom(func(x, y): return x[0] > y[0])
		for e in order.slice(0, 4):
			var port: Dictionary = ports[e[1]]
			var d: int = port["d"]
			var walk := _walk(port["n2"], Pieces.opposite(d), target, taken, rng)
			if walk.size() < MIN_RUN:
				continue
			var path: Array = [{"c": port["c"], "en": Pieces.opposite(d), "ex": d}, {"c": port["n"], "en": Pieces.opposite(d), "ex": d}]
			path.append_array(walk)
			used[port["c"]] = true
			for p in path:
				taken[p["c"]] = true
			_paths.append(path)
			break


## A run may go through `cell` heading `d` (always, unless it's beside text
## or behind a button and that's not the way it may pass).
func _crosses(cell: Vector2i, d: int) -> bool:
	if not _straight.has(cell):
		return true
	return (_straight[cell] & (1 if d == Pieces.N or d == Pieces.S else 2)) != 0


## The point `t` pixels round the screen's edge (clockwise from top left).
func _edge_point(t: float) -> Vector2:
	if t < size.x:
		return Vector2(t, 0)
	t -= size.x
	if t < size.y:
		return Vector2(size.x, t)
	t -= size.y
	if t < size.x:
		return Vector2(size.x - t, size.y)
	return Vector2(0, size.y - (t - size.x))


## A run from `start` (entered from side `entry`) to the screen's edge,
## heading for `target`: mostly straight, turning now and then, never
## through a taken cell (nor round a corner beside text or behind a
## button). Backs up out of dead ends. The last cell is just
## off the screen so the pipe runs off its edge. [] if there's no way.
func _walk(start: Vector2i, entry: int, target: Vector2, taken: Dictionary, rng: RandomNumberGenerator) -> Array:
	var path: Array = []
	var seen := {start: true}
	var stack: Array = [{"c": start, "en": entry, "opts": _options(start, entry, target, taken, seen, 3, 0, rng)}]
	var budget := 900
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
		if not _in_grid(n):
			# Off the edge: done.
			for f in stack:
				path.append({"c": f["c"], "en": f["en"], "ex": f["ex"]})
			path.append({"c": n, "en": Pieces.opposite(d), "ex": d})
			return path
		var straight_run: int = top.get("run", 0) + 1 if d == Pieces.opposite(top["en"]) else 0
		seen[n] = true
		stack.append({"c": n, "en": Pieces.opposite(d), "run": straight_run,
				"opts": _options(n, Pieces.opposite(d), target, taken, seen, straight_run, stack.size(), rng)})
	return []


## Where a run in `cell` (entered from `entry`) can go next, best first:
## towards its target, rather straight on, with a little chance.
func _options(cell: Vector2i, entry: int, target: Vector2, taken: Dictionary, seen: Dictionary, run: int, depth: int, rng: RandomNumberGenerator) -> Array:
	var here := _cell_rect(cell).get_center()
	var to := (target - here).normalized()
	var scored: Array = []
	for d in 4:
		if d == entry:
			continue
		var n: Vector2i = cell + _step(d)
		if _in_grid(n) and (taken.has(n) or seen.has(n)):
			continue
		var straight := d == Pieces.opposite(entry)
		# Beside text or behind a button a run goes straight on, the way it may.
		if (_straight.has(cell) and not straight) or (_in_grid(n) and not _crosses(n, d)):
			continue
		var s := Vector2(_step(d)).dot(to) * 1.2 + rng.randf() * 0.9
		if straight:
			s += 0.45 if run < 4 else 0.1
		elif run < 1:
			s -= 0.6  # No zig-zags.
		if not _in_grid(n) and here.distance_to(target) > _cell * 3.0 and depth < 8:
			s -= 1.5  # Don't leave the screen far from the target (until it's a long run).
		scored.append([s, d])
	scored.sort_custom(func(x, y): return x[0] > y[0])
	var out: Array = []
	for e in scored:
		out.append(e[1])
	return out


## The top of the hazard strip along the floor.
func floor_y() -> float:
	return size.y - maxf(14.0, _cell * 0.3)


## Seconds the water takes to climb to the top (both runs arrive together),
## and the pause up there while it drains.
func _fill_time() -> float:
	var n := 1.0
	for path in _paths:
		n = maxf(n, float((path as Array).size()))
	return n / FLOW_SPEED


func _pause_time() -> float:
	return PAUSE_CELLS / FLOW_SPEED


## Where the loop is: [how far up both runs the water is (0..1), how much of
## it is left as it drains (1..0)].
func _cycle() -> Vector2:
	var tf := _fill_time()
	var tp := _pause_time()
	var tc := fposmod(time, tf + tp)
	if tc < tf:
		return Vector2(tc / tf, 1.0)
	return Vector2(1.0, 1.0 - (tc - tf) / tp)


## For the gauge on the nameplate: 0..1 as the water climbs both pipes, at the
## top the moment it reaches the top of both, easing back down as they drain.
func fill_level() -> float:
	var cy := _cycle()
	return cy.x * smoothstep(0.0, 1.0, cy.y)


## How many cells of run `k` the water has filled.
func filled_cells(k: int) -> float:
	return _cycle().x * float((_paths[k] as Array).size())


func _cell_center(cell: Vector2i) -> Vector2:
	return Vector2(_x0 + (cell.x + 0.5) * _cell, _y0 + (cell.y + 0.5) * _cell)


func _draw() -> void:
	# Pump-station wall: dark steel plates with seams and rivets.
	var top := Color("1f2c35")
	var bottom := Color("0a1015")
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
			PackedColorArray([top, top, bottom, bottom]))
	var pw := maxf(160.0, _cell * 3.0)
	var ph := maxf(120.0, _cell * 2.2)
	var seam := Color(0, 0, 0, 0.35)
	var lit := Color(1, 1, 1, 0.05)
	var x := fposmod(size.x * 0.5, pw) - pw
	while x < size.x:
		draw_rect(Rect2(x, 0, 2, size.y), seam)
		draw_rect(Rect2(x + 2, 0, 1, size.y), lit)
		x += pw
	var y := ph * 0.5
	while y < size.y:
		draw_rect(Rect2(0, y, size.x, 2), seam)
		draw_rect(Rect2(0, y + 2, size.x, 1), lit)
		var rx := fposmod(size.x * 0.5, pw) - pw
		while rx < size.x + pw:
			for d in [-10.0, 10.0]:
				draw_circle(Vector2(rx + d + 2.0, y + d * 0.0 + 9.0), 2.5, Color(0, 0, 0, 0.45), true, -1.0, true)
				draw_circle(Vector2(rx + d + 1.5, y + 8.5), 1.2, Color(1, 1, 1, 0.12), true, -1.0, true)
			rx += pw
		y += ph
	# Cold blue light behind the nameplate.
	var c := Vector2(size.x * 0.5, size.y * 0.36)
	var gr := minf(size.x, size.y) * 0.6
	draw_texture_rect(_glow, Rect2(c - Vector2(gr, gr), Vector2(gr, gr) * 2.0), false, Color(0.23, 0.7, 1.0, 0.13))


func _draw_pipes(ci: CanvasItem) -> void:
	var pal := Zones.theme(0)
	for path in _paths:
		for p in path:
			PipeArt.draw_pipe(ci, _cell_center(p["c"]), _cell, Pieces.piece_for(p["en"], p["ex"]), pal, null, 0.6)


func _draw_goo(ci: CanvasItem) -> void:
	var pal := Zones.theme(0)
	var goo: Color = pal["goo"]
	for k in _paths.size():
		var path: Array = _paths[k]
		var cy := _cycle()
		var p := cy.x * float(path.size())
		var alpha := clampf(cy.y, 0.0, 1.0)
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
	var band := Rect2(0, ci.size.y - maxf(14.0, _cell * 0.3), ci.size.x, maxf(14.0, _cell * 0.3))
	ci.draw_rect(band, Color("ffc928"))
	var w := band.size.y * 1.6
	var sx := -band.size.y
	while sx < ci.size.x:
		GameUI.smooth_poly(ci, PackedVector2Array([Vector2(sx, band.end.y), Vector2(sx + w * 0.5, band.end.y),
				Vector2(sx + w * 0.5 + band.size.y, band.position.y), Vector2(sx + band.size.y, band.position.y)]), Color("1a1a1a"))
		sx += w
	ci.draw_rect(Rect2(0, band.position.y - 3, ci.size.x, 3), Color("11181d"))
