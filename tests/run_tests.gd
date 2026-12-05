## Headless logic tests. Run from the project folder:
##   godot --headless --script res://tests/run_tests.gd
extends SceneTree

var failures := 0
var checks := 0
const P := preload("res://scripts/pieces.gd")


func _initialize() -> void:
	test_scripts_compile()
	test_exit_table()
	test_path_geometry()
	test_flow_every_piece_every_entry()
	test_cross_both_ways()
	test_block_reasons()
	test_reservoir_is_slow()
	test_narrow_is_slow()
	test_generator_solvable()
	test_unlock_generator_solvable()
	test_memory_discard()
	test_languages()
	test_font()
	test_title_pipes()
	print("\n%d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		push_error("FAIL: " + msg)
		print("FAIL: ", msg)


# --- helpers -------------------------------------------------------------------

func empty_grid(rows: int) -> Grid:
	var g := Grid.new()
	for r in rows:
		var row := []
		for c in Tuning.COLS:
			row.append(Tile.new())
		g.add_row(r, row)
	return g


func put(g: Grid, c: int, r: int, piece: int) -> Tile:
	var t := g.get_tile(c, r)
	t.piece = piece
	return t


func run_until_block(g: Grid, f: Flow, max_steps := 400) -> Array:
	var all := []
	for i in max_steps:
		var ev := f.advance(g, 0.37, Color.GREEN)
		all.append_array(ev)
		if not f.active:
			break
	return all


func events_of(evs: Array, type: String) -> Array:
	return evs.filter(func(e): return e["type"] == type)


# --- tests ---------------------------------------------------------------------

## Every game script parses (one that doesn't breaks the whole game, even
## when no test here uses it).
func test_scripts_compile() -> void:
	var bad: Array = []
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd"):
			var sc := load("res://scripts/" + f) as GDScript
			if sc == null or not sc.can_instantiate():
				bad.append(f)
	check(bad.is_empty(), "every script in scripts/ parses (broken: %s)" % [bad])


func test_exit_table() -> void:
	var expected := {
		P.H: {P.E: P.W, P.W: P.E, P.N: -1, P.S: -1},
		P.V: {P.N: P.S, P.S: P.N, P.E: -1, P.W: -1},
		P.SE: {P.S: P.E, P.E: P.S, P.N: -1, P.W: -1},
		P.SW: {P.S: P.W, P.W: P.S, P.N: -1, P.E: -1},
		P.NE: {P.N: P.E, P.E: P.N, P.S: -1, P.W: -1},
		P.NW: {P.N: P.W, P.W: P.N, P.S: -1, P.E: -1},
		P.CROSS: {P.N: P.S, P.S: P.N, P.E: P.W, P.W: P.E},
	}
	for piece in expected:
		for entry in expected[piece]:
			var got := P.exit_dir(piece, entry)
			check(got == expected[piece][entry], "exit_dir(%s, %d) = %d, want %d" % [P.NAMES[piece], entry, got, expected[piece][entry]])
	check(P.channel_for(P.CROSS, P.N) == 1 and P.channel_for(P.CROSS, P.S) == 1, "cross vertical channel")
	check(P.channel_for(P.CROSS, P.E) == 0 and P.channel_for(P.CROSS, P.W) == 0, "cross horizontal channel")
	for a in 4:
		for b in 4:
			if a != b:
				var p := P.piece_for(a, b)
				check(P.has_opening(p, a) and P.has_opening(p, b), "piece_for(%d,%d)" % [a, b])


func test_path_geometry() -> void:
	for piece in P.COUNT:
		for entry in 4:
			var ex := P.exit_dir(piece, entry)
			if ex < 0:
				continue
			var p0 := P.path_point(entry, ex, 0.0)
			var p1 := P.path_point(entry, ex, 1.0)
			check(p0.distance_to(P.SIDE_MID[entry]) < 1e-4, "%s from %d starts at entry side" % [P.NAMES[piece], entry])
			check(p1.distance_to(P.SIDE_MID[ex]) < 1e-4, "%s from %d ends at exit side" % [P.NAMES[piece], entry])
			var prev := p0
			var prev_dist := p0.distance_to(P.SIDE_MID[ex])
			var ok := true
			for i in range(1, 41):
				var q := P.path_point(entry, ex, i / 40.0)
				if absf(q.x) > 0.5001 or absf(q.y) > 0.5001:
					ok = false
				if q.distance_to(prev) > 0.05:
					ok = false
				var dist := q.distance_to(P.SIDE_MID[ex])
				if dist > prev_dist + 1e-4:
					ok = false
				prev = q
				prev_dist = dist
			check(ok, "%s from %d: path stays inside, is continuous and heads to the exit" % [P.NAMES[piece], entry])
			if ex != P.opposite(entry):
				var corner: Vector2 = P.SIDE_MID[entry] + P.SIDE_MID[ex]
				var mid := P.path_point(entry, ex, 0.5)
				check(absf(mid.distance_to(corner) - 0.5) < 1e-4, "%s from %d follows the curve" % [P.NAMES[piece], entry])


## Every piece, entered from every valid side, must hand the goo to the right neighbour.
func test_flow_every_piece_every_entry() -> void:
	for piece in P.COUNT:
		for entry in 4:
			var ex := P.exit_dir(piece, entry)
			if ex < 0:
				continue
			var g := empty_grid(6)
			var tc := 3
			var tr := 2
			put(g, tc, tr, piece)
			# Feeder on the entry side, flowing toward the test tile.
			var fv: Vector2i = P.DIR_VEC[entry]
			var feeder := put(g, tc + fv.x, tr + fv.y, P.CROSS)
			# Receiver on the exit side.
			var xv: Vector2i = P.DIR_VEC[ex]
			put(g, tc + xv.x, tr + xv.y, P.CROSS)
			var f := Flow.new()
			check(f.begin(g, tc + fv.x, tr + fv.y, entry, Color.GREEN), "feeder begins")
			var evs := []
			for i in 40:
				evs.append_array(f.advance(g, 0.25, Color.GREEN))
				if events_of(evs, "enter").size() >= 2 or not f.active:
					break
			var enters := events_of(evs, "enter")
			var name := "%s entered from %d" % [P.NAMES[piece], entry]
			check(enters.size() >= 2, name + ": goo passes through")
			if enters.size() >= 2:
				check(enters[0]["col"] == tc and enters[0]["row"] == tr and enters[0]["entry"] == entry, name + ": enters test tile")
				check(enters[1]["col"] == tc + xv.x and enters[1]["row"] == tr + xv.y, name + ": leaves to the exit neighbour")
				check(enters[1]["entry"] == P.opposite(ex), name + ": arrives through the facing side")
				var t := g.get_tile(tc, tr)
				var ch := P.channel_for(piece, entry)
				check(t.fill[ch] == 1.0 and t.fill_entry[ch] == entry, name + ": tile is full")
			check(feeder.has_goo(), name + ": feeder has goo")


## A loop that runs through a cross vertically, then horizontally.
func test_cross_both_ways() -> void:
	var g := empty_grid(7)
	var src := g.get_tile(3, 0)
	src.kind = Tile.SOURCE
	src.piece = P.V
	put(g, 3, 1, P.V)
	var cross := put(g, 3, 2, P.CROSS)
	put(g, 3, 3, P.SE)   # enter S -> exit E
	put(g, 4, 3, P.SW)   # enter W -> exit S
	put(g, 4, 2, P.NW)   # enter N -> exit W
	put(g, 2, 2, P.NE)   # enter E -> exit N
	put(g, 2, 3, P.V)
	var f := Flow.new()
	check(f.begin(g, 3, 0, P.S, Color.GREEN), "source begins")
	var evs := run_until_block(g, f)
	var enters := events_of(evs, "enter")
	var visits := []
	for e in enters:
		visits.append(Vector2i(e["col"], e["row"]))
	var want := [Vector2i(3, 1), Vector2i(3, 2), Vector2i(3, 3), Vector2i(4, 3), Vector2i(4, 2), Vector2i(3, 2), Vector2i(2, 2), Vector2i(2, 3)]
	check(visits == want, "loop order %s" % [visits])
	check(cross.fill[0] == 1.0 and cross.fill[1] == 1.0, "cross filled both ways")
	check(cross.fill_entry[1] == P.S and cross.fill_entry[0] == P.E, "cross entries recorded")
	var blocked := events_of(evs, "blocked")
	check(blocked.size() == 1 and blocked[0]["reason"] == "empty", "loop ends at the empty tile above")
	check(f.segments == 9, "9 segments filled (got %d)" % f.segments)

	# A third pass through the same cross is clogged.
	var g2 := empty_grid(5)
	var c2 := put(g2, 3, 2, P.CROSS)
	c2.fill_entry = [P.E, P.S]
	c2.fill = [1.0, 1.0]
	put(g2, 3, 1, P.V)
	var f2 := Flow.new()
	f2.begin(g2, 3, 1, P.S, Color.GREEN)
	var b2 := events_of(run_until_block(g2, f2), "blocked")
	check(b2.size() == 1 and b2[0]["reason"] == "clogged", "full cross is clogged")


func expect_block(g: Grid, c: int, r: int, entry: int, reason: String, label: String) -> void:
	var f := Flow.new()
	check(f.begin(g, c, r, entry, Color.GREEN), label + ": begins")
	var b := events_of(run_until_block(g, f), "blocked")
	check(b.size() == 1 and b[0]["reason"] == reason, "%s: blocked by %s (got %s)" % [label, reason, b])


func test_block_reasons() -> void:
	var g := empty_grid(5)
	put(g, 0, 2, P.H)
	expect_block(g, 0, 2, P.E, "wall", "left wall")
	g = empty_grid(5)
	put(g, 6, 2, P.H)
	expect_block(g, 6, 2, P.W, "wall", "right wall")
	g = empty_grid(5)
	put(g, 3, 1, P.V)
	g.get_tile(3, 2).kind = Tile.ROCK
	expect_block(g, 3, 1, P.S, "rock", "rock")
	g = empty_grid(5)
	put(g, 3, 1, P.V)
	expect_block(g, 3, 1, P.S, "empty", "empty tile")
	g = empty_grid(5)
	put(g, 3, 1, P.V)
	put(g, 3, 2, P.H)
	expect_block(g, 3, 1, P.S, "leak", "open pipe end")
	g = empty_grid(5)
	put(g, 3, 1, P.V)
	var ow := put(g, 3, 2, P.V)
	ow.fixed = true
	ow.special = Tile.SP_ONEWAY
	ow.oneway_entry = P.N
	expect_block(g, 3, 1, P.S, "oneway", "one-way against the arrow")
	ow.oneway_entry = P.S
	expect_block(g, 3, 1, P.S, "empty", "one-way with the arrow passes")
	g = empty_grid(5)
	put(g, 3, 1, P.V)
	var cl := put(g, 3, 2, P.V)
	cl.fill_entry[0] = P.N
	expect_block(g, 3, 1, P.S, "clogged", "already filled pipe")
	g = empty_grid(5)
	g.discard_below(2)
	put(g, 3, 2, P.V)
	expect_block(g, 3, 2, P.N, "wall", "bedrock floor")


func test_reservoir_is_slow() -> void:
	var g := empty_grid(5)
	var t := put(g, 3, 2, P.V)
	t.special = Tile.SP_RESERVOIR
	var f := Flow.new()
	f.begin(g, 3, 2, P.S, Color.GREEN)
	f.advance(g, 1.0, Color.GREEN)
	check(absf(f.progress - 1.0 / Tuning.RESERVOIR_FILL_FACTOR) < 1e-4, "reservoir fills %sx slower" % Tuning.RESERVOIR_FILL_FACTOR)


func test_narrow_is_slow() -> void:
	var g := empty_grid(5)
	var t := put(g, 3, 2, P.NE)
	t.narrow = true
	var f := Flow.new()
	f.begin(g, 3, 2, P.N, Color.GREEN)
	f.advance(g, 1.0, Color.GREEN)
	check(absf(f.progress - 1.0 / Tuning.NARROW_FILL_FACTOR) < 1e-4, "narrow pipe fills %sx slower" % Tuning.NARROW_FILL_FACTOR)
	check(P.item_piece(P.item(P.SE, true)) == P.SE and P.item_narrow(P.item(P.SE, true)), "items keep piece and narrow flag")
	check(not P.item_narrow(P.item(P.CROSS, true)), "crosses are never narrow")
	check(P.icon_index(P.item(P.NW, true)) == 7 + P.NW and P.icon_index(P.H) == P.H, "icon index for narrow pieces")
	var u := Tile.new()
	u.set_item(P.item(P.H, true))
	check(u.piece == P.H and u.narrow and u.get_item() == P.item(P.H, true), "tile round-trips an item")


func test_generator_solvable() -> void:
	var rows := 420
	var seeds := 250
	var bad_spine := 0
	var bad_rows := 0
	var bad_bfs := 0
	var bad_run := 0
	var seen_oneway := 0
	var seen_res := 0
	var no_pickups := true
	for s in seeds:
		var g := Grid.new()
		var gen := LevelGenerator.new()
		gen.reset(1000 + s * 7919)
		gen.generate_until(g, rows)
		# Spine continuity and compatibility.
		var prev_exit := Tuning.SOURCE_COL
		for r in range(1, rows + 1):
			var sp: Vector2i = gen.spine[r]
			if sp.x != prev_exit:
				bad_spine += 1
			prev_exit = sp.y
			var need: Dictionary = gen.spine_needs[r]
			for c in need:
				var t := g.get_tile(c, r)
				var ok := t.is_free()
				if (t.fixed or t.special == Tile.SP_RESERVOIR) and t.kind == Tile.EMPTY:
					ok = t.piece == P.piece_for(need[c][0], need[c][1])
					if t.special == Tile.SP_ONEWAY:
						ok = ok and t.oneway_entry == need[c][0]
				if not ok:
					bad_spine += 1
			var open := 0
			for c in Tuning.COLS:
				var t := g.get_tile(c, r)
				if t.kind != Tile.ROCK:
					open += 1
				if t.special == Tile.SP_ONEWAY:
					seen_oneway += 1
				if t.special == Tile.SP_RESERVOIR:
					seen_res += 1
				no_pickups = no_pickups and not "powerup" in t
			if open < Tuning.COLS - Tuning.MAX_ROCKS_PER_ROW:
				bad_rows += 1
		if not bfs_reaches_top(g, rows):
			bad_bfs += 1
		# Lay the needed pieces along the spine and let the goo run the whole way.
		for r in range(1, rows + 1):
			var need: Dictionary = gen.spine_needs[r]
			for c in need:
				var t := g.get_tile(c, r)
				if t.is_free():
					t.piece = P.piece_for(need[c][0], need[c][1])
		var f := Flow.new()
		f.begin(g, Tuning.SOURCE_COL, 0, P.S, Color.GREEN)
		var top := 0
		for i in 20000:
			var ev := f.advance(g, 0.9, Color.GREEN)
			top = maxi(top, f.row)
			if not f.active:
				break
		if top < rows:
			bad_run += 1
	check(bad_spine == 0, "spine is continuous and always passable (%d bad cells)" % bad_spine)
	check(bad_rows == 0, "no row is sealed by rocks (%d bad rows)" % bad_rows)
	check(bad_bfs == 0, "BFS finds a way to the top on every seed (%d failed)" % bad_bfs)
	check(bad_run == 0, "goo laid along the spine reaches row %d on every seed (%d failed)" % [rows, bad_run])
	check(seen_oneway > 0 and seen_res > 0, "all obstacle kinds appear")
	check(no_pickups, "no bonus pickups on the board (tiles have no power-up field)")
	print("generator: %d seeds x %d rows, one-way %d, reservoirs %d" % [seeds, rows, seen_oneway, seen_res])


## Can goo get from the source to `top_row` if the player fills free tiles freely?
func bfs_reaches_top(g: Grid, top_row: int) -> bool:
	var start := Vector3i(Tuning.SOURCE_COL, 1, P.S)
	var seen := {start: true}
	var q := [start]
	while not q.is_empty():
		var s: Vector3i = q.pop_front()
		if s.y >= top_row:
			return true
		var t := g.get_tile(s.x, s.y)
		if t == null or t.kind != Tile.EMPTY:
			continue
		var exits := []
		if t.piece < 0:
			for d in 4:
				if d != s.z:
					exits.append(d)
		else:
			if Flow.check_enter(t, s.z) != "":
				continue
			exits.append(P.exit_dir(t.piece, s.z))
		for d in exits:
			var v: Vector2i = P.DIR_VEC[d]
			var ns := Vector3i(s.x + v.x, s.y + v.y, P.opposite(d))
			if not seen.has(ns):
				seen[ns] = true
				q.append(ns)
	return false


## Unlock mode: every row hides the pipes its guaranteed path needs, so unlocking
## a row and swapping pipes inside it always lets the goo through.
func test_unlock_generator_solvable() -> void:
	var rows := 300
	var seeds := 120
	var bad_hidden := 0
	var bad_stock := 0
	var bad_run := 0
	var narrows := 0
	for s in seeds:
		var g := Grid.new()
		var gen := LevelGenerator.new()
		gen.reset(500 + s * 104729)
		gen.unlock_mode = true
		gen.generate_until(g, rows)
		for r in range(1, rows + 1):
			var stock := {}
			for c in Tuning.COLS:
				var t := g.get_tile(c, r)
				# (The first screen's accumulator and one-way pipe are face-up.)
				if not t.hidden:
					bad_hidden += 1
				if t.narrow:
					narrows += 1
				if t.kind == Tile.EMPTY and not t.fixed and t.piece >= 0:
					stock[t.piece] = int(stock.get(t.piece, 0)) + 1
			var need: Dictionary = gen.spine_needs[r]
			for c in need:
				if g.get_tile(c, r).fixed:
					continue
				var p := P.piece_for(need[c][0], need[c][1])
				stock[p] = int(stock.get(p, 0)) - 1
			for p in stock:
				if stock[p] < 0:
					bad_stock += 1
		# Solve like a player: unlock each row, swap the needed pipes onto the path.
		for r in range(1, rows + 1):
			for c in Tuning.COLS:
				g.get_tile(c, r).hidden = false
			var need: Dictionary = gen.spine_needs[r]
			for c in need:
				var t := g.get_tile(c, r)
				var want := P.piece_for(need[c][0], need[c][1])
				if t.fixed or t.piece == want:
					continue
				for c2 in Tuning.COLS:
					var o := g.get_tile(c2, r)
					if c2 == c or not o.is_loose() or o.piece != want:
						continue
					if need.has(c2) and P.piece_for(need[c2][0], need[c2][1]) == want:
						continue
					var moved := t.get_item()
					t.set_item(o.get_item())
					o.set_item(moved)
					break
		var f := Flow.new()
		f.begin(g, Tuning.SOURCE_COL, 0, P.S, Color.GREEN)
		var top := 0
		for i in 20000:
			f.advance(g, 0.9, Color.GREEN)
			top = maxi(top, f.row)
			if not f.active:
				break
		if top < rows:
			bad_run += 1
	check(bad_hidden == 0, "unlock mode: every tile above the pump starts locked (%d not)" % bad_hidden)
	# Every run's first screen has an accumulator going straight up the path,
	# and a one-way pipe on the path matching it, both under hatches.
	var bad_first := 0
	for s2 in 50:
		var g2 := Grid.new()
		var gen2 := LevelGenerator.new()
		gen2.reset(77 + s2 * 7919)
		gen2.unlock_mode = true
		gen2.generate_until(g2, 8)
		var acc := g2.get_tile(gen2.first_accum.x, gen2.first_accum.y)
		var ow := g2.get_tile(gen2.first_oneway.x, gen2.first_oneway.y)
		var need_ow: Array = gen2.spine_needs[LevelGenerator.FIRST_ONEWAY_ROW].get(gen2.first_oneway.x, [])
		if acc == null or acc.special != Tile.SP_RESERVOIR or not acc.hidden or acc.piece != P.V \
				or not gen2.spine_needs[LevelGenerator.FIRST_ACCUM_ROW].has(gen2.first_accum.x):
			bad_first += 1
		elif ow == null or ow.special != Tile.SP_ONEWAY or not ow.hidden or need_ow.is_empty() or ow.oneway_entry != need_ow[0] \
				or P.exit_dir(ow.piece, ow.oneway_entry) != need_ow[1]:
			bad_first += 1
	check(bad_first == 0, "the first screen always has an accumulator and a one-way pipe on the way up, under hatches (%d boards without)" % bad_first)
	check(bad_stock == 0, "unlock mode: each row hides the pipes its path needs (%d short)" % bad_stock)
	check(not "alarm" in Tile.new(), "unlock mode: no alarm traps under the hatches")
	check(bad_run == 0, "unlock mode: swapping within each row gets the goo to row %d on every seed (%d failed)" % [rows, bad_run])
	check(narrows > 0, "unlock mode: narrow pipes turn up (%d)" % narrows)
	var g2 := empty_grid(4)
	put(g2, 3, 1, P.V)
	g2.get_tile(3, 2).hidden = true
	expect_block(g2, 3, 1, P.S, "locked", "locked tile")


func test_memory_discard() -> void:
	var g := Grid.new()
	var gen := LevelGenerator.new()
	gen.reset(42)
	var peak := 0
	for h in range(0, 2000, 3):
		gen.generate_until(g, h + 30)
		var floor_r := maxi(0, h - Tuning.KEEP_ROWS_BELOW)
		g.discard_below(floor_r)
		gen.forget_below(floor_r)
		peak = maxi(peak, g.row_count())
	check(peak <= Tuning.KEEP_ROWS_BELOW + 40, "rows in memory stay bounded (peak %d)" % peak)
	check(gen.spine.size() <= Tuning.KEEP_ROWS_BELOW + 40, "spine memory bounded")
	check(g.get_tile(3, 10) == null, "discarded rows read as bedrock")


## The language tables: every language has every message, each translation
## keeps the message's placeholders (in order), and every piece of text the
## code shows is in the tables.
func test_languages() -> void:
	var msgs: Array = Lang.messages()
	var bad_keys := []
	var bad_fmt := []
	var ph := RegEx.create_from_string("%(%|[-+0-9.]*[dsf])")
	for e in Lang.LANGS:
		var code: String = e[0]
		if code == "en":
			continue
		if not Lang.STRINGS.has(code):
			bad_keys.append(code + ": missing")
			continue
		var table: Dictionary = Lang.STRINGS[code]
		for k in msgs:
			if not table.has(k):
				bad_keys.append("%s: %s" % [code, k])
		for k in table:
			if not msgs.has(k):
				bad_keys.append("%s: extra %s" % [code, k])
				continue
			var want := []
			for m in ph.search_all(k):
				want.append(m.get_string(1))
			var got := []
			for m in ph.search_all(table[k]):
				got.append(m.get_string(1))
			if want != got:
				bad_fmt.append("%s: %s" % [code, k])
	check(Lang.LANGS.size() >= 10 and bad_keys.is_empty(), "every language has every message (%s)" % [bad_keys.slice(0, 5)])
	check(bad_fmt.is_empty(), "translations keep each message's placeholders, in order (%s)" % [bad_fmt.slice(0, 5)])
	# Text in the code: tr("..."), translate("..."), labels, buttons.
	var lit := RegEx.create_from_string("\\b(?:tr|translate|_label|_slabel|_button|_by_device)\\(\"((?:[^\"\\\\]|\\\\.)*)\"(?:,\\s*\"((?:[^\"\\\\]|\\\\.)*)\")?")
	var missing := []
	var seen := 0
	for fname in DirAccess.get_files_at("res://scripts"):
		if not fname.ends_with(".gd") or fname == "lang.gd":
			continue
		var src := FileAccess.get_file_as_string("res://scripts/" + fname)
		for m in lit.search_all(src):
			for gi in [1, 2]:
				var t := m.get_string(gi).replace("\\n", "\n").replace("\\\"", "\"")
				if t == "" or not RegEx.create_from_string("[A-Za-z]{2}").search(t):
					continue
				seen += 1
				if not msgs.has(t):
					missing.append("%s: %s" % [fname, t])
	check(seen > 30 and missing.is_empty(), "every text the code shows has translations (%d found; missing %s)" % [seen, missing.slice(0, 5)])
	Lang.setup()
	Lang.set_language("ru")
	check(TranslationServer.translate("NEW GAME") == "НОВАЯ ИГРА" and TranslationServer.translate("LEAK DETECTED") == "УТЕЧКА!", "switching to Russian translates the game")
	Lang.set_language("de")
	check(TranslationServer.translate("HEIGHT: %d") % 25 == "HÖHE: 25", "formatted messages translate too")
	Lang.set_language("ja")
	check(Lang.current == "en" and TranslationServer.translate("NEW GAME") == "NEW GAME", "a language the game doesn't have falls back to English")
	Lang.set_language("en")
	check(TranslationServer.translate("NEW GAME") == "NEW GAME" and Lang.name_of("uk") == "Українська", "English is the source text")


## The font draws from distance fields made at import time: every character
## of every language's text must be among them (tools/fonts/preload_chars.py),
## or the game would make one while it runs - a hitch on a phone.
func test_font() -> void:
	var f := ResourceLoader.load(PipeArt.FONT_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as FontFile
	check(f != null and f.multichannel_signed_distance_field, "the font is a distance-field font")
	if f == null:
		return
	var sz := Vector2i(f.msdf_size, 0)
	var made := {}
	for g in f.get_glyph_list(0, sz):
		made[g] = true
	var texts: Array = Lang.messages()
	for code in Lang.STRINGS:
		texts.append_array((Lang.STRINGS[code] as Dictionary).values())
	for e in Lang.LANGS:
		texts.append(e[1])
	texts.append("0123456789 x%:.!?-+")
	var missing := {}
	for t in texts:
		for ch in str(t):
			var u := ch.unicode_at(0)
			if u < 32:
				continue
			var gi := f.get_glyph_index(f.msdf_size, u, 0)
			if gi == 0 or not made.has(gi):
				missing[ch] = true
	check(made.size() > 150 and missing.is_empty(), "every character of the game's text is pre-made in the font (%d glyphs; missing %s)" % [made.size(), missing.keys()])


## The menu's pipes, on a few screen shapes: closed loops that leave the
## nameplate through its top (the first right above Valvy) and come back into
## it from below, joined up all the way, on the screen, clear of the text and
## of each other (straight on behind NEW GAME), and between them round the
## screen - above and below the nameplate on a tall phone too.
func test_title_pipes() -> void:
	for sz in [Vector2(390, 844), Vector2(412, 915), Vector2(360, 780), Vector2(430, 932), Vector2(360, 640),
			Vector2(800, 1280), Vector2(1280, 720), Vector2(1920, 1080)]:
		var bd := TitleBackdrop.new()
		root.add_child(bd)
		bd.size = sz
		var gap := TitleBackdrop.side_gap(sz)
		var pw := minf(sz.x - 2.0 * gap, 780.0)
		var plate := Rect2(sz.x * 0.5 - pw * 0.5, sz.y * 0.42, pw, pw * 0.22)
		var gauge := Vector2(plate.position.x + pw * 0.13, plate.get_center().y)
		var best := Rect2(sz.x * 0.5 - 60.0, plate.position.y - 90.0, 120.0, 64.0)
		var ngw := minf(300.0, sz.x - 2.0 * gap)
		var ng := Rect2(sz.x * 0.5 - ngw * 0.5, plate.end.y + 26.0, ngw, 74.0)
		var lang := Rect2(sz.x - 140.0, sz.y - 70.0, 126.0, 44.0)
		var ver := Rect2(14.0, sz.y - 50.0, 50.0, 20.0)
		bd.layout_source = func() -> Dictionary:
			return {"plate": plate, "gauge": gauge, "avoid": [best, lang, ver], "cover": [ng]}
		bd._layout_key = bd._read_layout()
		bd._build_paths()
		var screen := Rect2(Vector2.ZERO, sz)
		var seen := {}
		var ok_ends := true
		var ok_chain := true
		var ok_clear := true
		var ok_behind := true
		var ok_once := true
		var ok_on := true
		var top := false
		var bottom := false
		var lefts := false
		var rights := false
		var near_gauge := INF
		for path in bd._paths:
			var cells: Array = path
			var first: Vector2 = bd._cell_center(cells[0]["c"])
			var last: Vector2 = bd._cell_center(cells.back()["c"])
			ok_ends = ok_ends and plate.has_point(first) and plate.has_point(last) and cells[0]["ex"] == Pieces.N and cells.back()["en"] == Pieces.S
			near_gauge = minf(near_gauge, absf(first.x - gauge.x))
			for i in cells.size():
				var c: Dictionary = cells[i]
				var cell: Vector2i = c["c"]
				if i + 1 < cells.size():
					var nx: Dictionary = cells[i + 1]
					ok_chain = ok_chain and nx["c"] == cell + bd._step(c["ex"]) and nx["en"] == Pieces.opposite(c["ex"])
				if i < 2 or i >= cells.size() - 2:
					continue  # (The stems in and out of the plate.)
				ok_once = ok_once and not seen.has(cell)
				seen[cell] = true
				var ctr := bd._cell_center(cell)
				ok_on = ok_on and screen.has_point(ctr) and ctr.y < bd.floor_y()
				var cr := Rect2(ctr - Vector2.ONE * bd._cell * 0.38, Vector2.ONE * bd._cell * 0.76)
				for r in [best, lang, ver, plate]:
					ok_clear = ok_clear and not cr.intersects(r)
				if cr.intersects(ng):
					ok_behind = ok_behind and c["ex"] == Pieces.opposite(c["en"])
				top = top or ctr.y < sz.y * 0.25
				bottom = bottom or ctr.y > sz.y * 0.75
				lefts = lefts or ctr.x < sz.x * 0.2
				rights = rights or ctr.x > sz.x * 0.8
		var tag := "%dx%d" % [int(sz.x), int(sz.y)]
		check(bd._paths.size() >= 2, "menu pipes %s: %d loops" % [tag, bd._paths.size()])
		check(ok_ends and ok_chain, "menu pipes %s: each leaves the nameplate upwards and comes back into it from below, joined up" % tag)
		check(near_gauge < bd._cell, "menu pipes %s: one leaves right above Valvy" % tag)
		check(ok_on and ok_clear and ok_once, "menu pipes %s: on the screen, clear of the text and of each other" % tag)
		check(ok_behind, "menu pipes %s: straight on behind NEW GAME" % tag)
		check(top and bottom and lefts and rights, "menu pipes %s: round the screen (top, bottom, left, right: %s)" % [tag, [top, bottom, lefts, rights]])
		bd.free()
