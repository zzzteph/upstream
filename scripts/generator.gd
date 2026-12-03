## ============================================================================
##  GENERATOR - procedural rows with a guaranteed path upward.
## ============================================================================
## Every row carries a "spine": the goo enters it from below at column a,
## travels sideways to column b and leaves upward. Spine cells are always either
## free (the player can lay the needed piece) or a fixed pipe whose openings and
## direction match the spine exactly. Obstacles only go on the other cells, and
## at most MAX_ROCKS_PER_ROW rocks per row, so no row is ever sealed and there
## is always a way up.
class_name LevelGenerator
extends RefCounted

const P := preload("res://scripts/pieces.gd")

var rng := RandomNumberGenerator.new()
var next_entry_col := Tuning.SOURCE_COL
var spine := {}            ## row -> Vector2i(entry_col, exit_col)
var spine_needs := {}      ## row -> {col: [entry_side, exit_side]}
var next_row := 0
var unlock_mode := false   ## Fill rows with face-down tiles hiding loose pipes.
## The walkthrough's board (very first game): row 1 goes straight up from the
## pump, the hatch above the pump hides an empty slot and the hatch to its
## left hides the straight pipe it needs. See TUTORIAL_SLOT / TUTORIAL_PIPE.
var tutorial_start := false
const TUTORIAL_SLOT := Vector2i(Tuning.SOURCE_COL, 1)
const TUTORIAL_PIPE := Vector2i(Tuning.SOURCE_COL - 1, 1)
## Every run's first screen has the two fixed pipes the walkthrough explains,
## under hatches on the guaranteed path: an accumulator (reservoir) going
## straight up in row FIRST_ACCUM_ROW, and a brass one-way pipe in row
## FIRST_ONEWAY_ROW. The walkthrough's board also hides a slow (narrow) pipe
## beside the accumulator (first_slow).
const FIRST_ACCUM_ROW := 2
const FIRST_ONEWAY_ROW := 3
var first_accum := Vector2i(-1, -1)
var first_oneway := Vector2i(-1, -1)
var first_slow := Vector2i(-1, -1)


func reset(seed_value: int) -> void:
	rng.seed = seed_value
	next_entry_col = Tuning.SOURCE_COL
	spine.clear()
	spine_needs.clear()
	next_row = 0
	first_accum = Vector2i(-1, -1)
	first_oneway = Vector2i(-1, -1)
	first_slow = Vector2i(-1, -1)


func generate_until(grid: Grid, target_row: int) -> void:
	while next_row <= target_row:
		grid.add_row(next_row, _make_row(next_row))
		next_row += 1


func forget_below(r: int) -> void:
	for k in spine.keys():
		if k < r:
			spine.erase(k)
			spine_needs.erase(k)


# --- helpers -----------------------------------------------------------------

func _weighted(weights: Array) -> int:
	var total := 0.0
	for w in weights:
		total += float(w)
	var x := rng.randf() * total
	for i in weights.size():
		x -= float(weights[i])
		if x < 0.0:
			return i
	return weights.size() - 1


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _choose_exit_col(a: int, r: int) -> int:
	var shift := _weighted(Tuning.SPINE_SHIFT_WEIGHTS)
	if r < Tuning.SAFE_ROWS:
		shift = mini(shift, 1)
	var sgn := 1 if rng.randf() < 0.5 else -1
	if a <= 1:
		sgn = 1 if rng.randf() < 0.8 else -1
	elif a >= Tuning.COLS - 2:
		sgn = -1 if rng.randf() < 0.8 else 1
	var b := a + sgn * shift
	if b < 0 or b >= Tuning.COLS:
		b = a - sgn * shift
	return clampi(b, 0, Tuning.COLS - 1)


func _rock_shape() -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := rng.randi_range(7, 9)
	var off := rng.randf() * TAU
	var cx := rng.randf_range(-0.03, 0.03)
	var cy := rng.randf_range(-0.02, 0.04)
	for i in n:
		var ang := off + TAU * float(i) / n + rng.randf_range(-0.2, 0.2)
		var rad := rng.randf_range(0.34, 0.44)
		pts.append(Vector2(cx + cos(ang) * rad, cy + sin(ang) * rad * 0.92))
	return pts


func _make_oneway(t: Tile, entry: int, exit: int) -> void:
	t.piece = P.piece_for(entry, exit)
	t.fixed = true
	t.special = Tile.SP_ONEWAY
	t.oneway_entry = entry


func _make_reservoir(t: Tile, piece: int) -> void:
	t.piece = piece
	t.special = Tile.SP_RESERVOIR  # Not fixed: the player can move it.


# --- row construction ----------------------------------------------------------

func _make_row(r: int) -> Array:
	var tiles := []
	for c in Tuning.COLS:
		var t := Tile.new()
		t.rnd = rng.randi()
		tiles.append(t)

	if r == 0:
		var s: Tile = tiles[Tuning.SOURCE_COL]
		s.kind = Tile.SOURCE
		s.piece = P.V
		s.fixed = true
		s.spine = true
		spine[0] = Vector2i(Tuning.SOURCE_COL, Tuning.SOURCE_COL)
		spine_needs[0] = {Tuning.SOURCE_COL: [P.S, P.N]}
		next_entry_col = Tuning.SOURCE_COL
		return tiles

	# 1) The guaranteed path through this row.
	var a := next_entry_col
	var b := _choose_exit_col(a, r)
	if (tutorial_start and r == 1) or r == FIRST_ACCUM_ROW:
		b = a  # Straight up (the accumulator row needs a straight pipe).
	spine[r] = Vector2i(a, b)
	next_entry_col = b
	var need := {}
	if a == b:
		need[a] = [P.S, P.N]
	else:
		var dir := P.E if b > a else P.W
		var step := 1 if b > a else -1
		need[a] = [P.S, dir]
		var c := a + step
		while c != b:
			need[c] = [P.opposite(dir), dir]
			c += step
		need[b] = [P.opposite(dir), P.N]
	spine_needs[r] = need
	for c in need:
		(tiles[c] as Tile).spine = true

	if r < Tuning.SAFE_ROWS:
		if r == FIRST_ACCUM_ROW:
			_make_reservoir(tiles[a], P.V)
			first_accum = Vector2i(a, r)
		elif r == FIRST_ONEWAY_ROW:
			var cols: Array = need.keys()
			var c: int = cols[rng.randi_range(0, cols.size() - 1)]
			_make_oneway(tiles[c], need[c][0], need[c][1])
			first_oneway = Vector2i(c, r)
		if unlock_mode:
			_fill_unlock(tiles, need, r)
			if tutorial_start and r == 1:
				# Prepared first steps: an empty slot above the pump, and the
				# straight pipe it needs under the hatch next to it.
				var slot: Tile = tiles[TUTORIAL_SLOT.x]
				slot.piece = -1
				slot.narrow = false
				var pipe: Tile = tiles[TUTORIAL_PIPE.x]
				pipe.piece = P.V
				pipe.narrow = false
			if tutorial_start and r == FIRST_ACCUM_ROW:
				# A slow (narrow) straight pipe beside the accumulator, for the
				# walkthrough to show. Row 2 needs no loose pipes (the
				# accumulator is its whole path), so this takes nothing away.
				var sc := a + 1 if a + 1 < Tuning.COLS else a - 1
				var slow: Tile = tiles[sc]
				slow.kind = Tile.EMPTY
				slow.clear_pipe()
				slow.piece = P.V
				slow.narrow = true
				first_slow = Vector2i(sc, r)
		return tiles

	var zone := Zones.theme_for_row(r)
	var depth := r - Tuning.SAFE_ROWS
	var off_path := []
	for c in Tuning.COLS:
		if not need.has(c):
			off_path.append(c)
	_shuffle(off_path)

	# 2) Rocks, only off the path and capped per row.
	var rock_p := minf(Tuning.ROCK_MAX, Tuning.ROCK_BASE + Tuning.ROCK_PER_ROW * depth) * float(zone["rock_mult"])
	var rocks := 0
	for c in off_path:
		if rocks < Tuning.MAX_ROCKS_PER_ROW and rng.randf() < rock_p:
			var t: Tile = tiles[c]
			t.kind = Tile.ROCK
			t.shape = _rock_shape()
			rocks += 1

	# 3) Fixed pipes on the path, matching it exactly.
	var path_cols := need.keys()
	if r >= Tuning.ONEWAY_START_ROW and rng.randf() < Tuning.ONEWAY_ON_PATH_CHANCE * float(zone["oneway_mult"]):
		var c: int = path_cols[rng.randi_range(0, path_cols.size() - 1)]
		_make_oneway(tiles[c], need[c][0], need[c][1])
	elif r >= Tuning.RESERVOIR_START_ROW and rng.randf() < Tuning.RESERVOIR_ON_PATH_CHANCE * float(zone["reservoir_mult"]):
		var straights := []
		for c in path_cols:
			if need[c][1] == P.opposite(need[c][0]):
				straights.append(c)
		if not straights.is_empty():
			var c: int = straights[rng.randi_range(0, straights.size() - 1)]
			_make_reservoir(tiles[c], P.piece_for(need[c][0], need[c][1]))

	# 4) Fixed pipes off the path (opportunities and traps).
	for c in off_path:
		var t: Tile = tiles[c]
		if t.kind != Tile.EMPTY:
			continue
		if r >= Tuning.ONEWAY_START_ROW and rng.randf() < Tuning.ONEWAY_CHANCE * float(zone["oneway_mult"]):
			var p := rng.randi_range(0, P.CROSS - 1)
			var o: Array = P.OPENINGS[p]
			var entry: int = o[rng.randi_range(0, 1)]
			_make_oneway(t, entry, P.exit_dir(p, entry))
		elif r >= Tuning.RESERVOIR_START_ROW and rng.randf() < Tuning.RESERVOIR_CHANCE * float(zone["reservoir_mult"]):
			_make_reservoir(t, P.V if rng.randf() < 0.6 else P.H)

	if unlock_mode:
		_fill_unlock(tiles, need, r)
	return tiles


## Unlock mode: every tile is face-down. Each row hides at least the pipes its
## own guaranteed path needs, so the player can always build the path by
## unlocking that row and swapping pipes around. The rest is random pipes,
## empty slots.
func _fill_unlock(tiles: Array, need: Dictionary, r: int) -> void:
	var needed := []
	var spine_free := []
	var others := []
	for c in Tuning.COLS:
		var t: Tile = tiles[c]
		t.hidden = true
		if t.kind != Tile.EMPTY or t.fixed or t.special == Tile.SP_RESERVOIR:
			continue
		if need.has(c):
			needed.append(P.piece_for(need[c][0], need[c][1]))
			spine_free.append(c)
		else:
			others.append(c)
	# Some path tiles already hide the right pipe; the rest of the needed pipes
	# land somewhere else in the row.
	var leftover := []
	for i in spine_free.size():
		if rng.randf() < Tuning.UNLOCK_SPINE_PIECE_CHANCE:
			(tiles[spine_free[i]] as Tile).piece = needed[i]
		else:
			leftover.append(needed[i])
	var spots := []
	for c in spine_free + others:
		if (tiles[c] as Tile).piece < 0:
			spots.append(c)
	_shuffle(spots)
	for i in leftover.size():
		(tiles[spots[i]] as Tile).piece = leftover[i]
	for i in range(leftover.size(), spots.size()):
		var t: Tile = tiles[spots[i]]
		if rng.randf() < Tuning.UNLOCK_PIECE_FILL:
			t.piece = _weighted(Tuning.PIECE_WEIGHTS)
			# Some spare pipes are narrow: they work the same but the goo crawls.
			t.narrow = t.piece != P.CROSS and r >= Tuning.NARROW_START_ROW and rng.randf() < Tuning.NARROW_CHANCE
