## ============================================================================
##  TUTORIAL - the short walkthrough on the very first game.
## ============================================================================
## The first game is played on a prepared board (LevelGenerator.tutorial_start):
## the hatch above the pump hides an empty slot and the hatch next to it hides
## the straight pipe that slot needs; above them, under hatches, wait an
## accumulator and a brass one-way pipe (every game has those) and a slow
## (narrow) pipe. So every instruction here is true:
##
##   1. open the hatch above the pump     (it's empty)
##   2. open the hatch next to it         (a straight pipe)
##   3. pick the pipe up
##   4. put it in the slot above the pump (now the water has a way up)
##   5. how the water flows               (OK)
##   6. open a hatch: the accumulator     (open it, then OK)
##   7. open a hatch: the static pipe     (open it, then OK)
##   8. open a hatch: a slow pipe         (open it, then OK)
##   9. hold the speed gauge to speed up  (hold it, or OK)
##  10. Freeze and Reveal                 (LET'S GO)
##
## Steps 1-4 follow the board itself, so they stay right whatever the player
## taps in between (a wrong pipe picked up is put back first). A coach panel at
## the top of the board says what to do; everything else is dimmed (a
## spotlight on the target) and a pulsing frame and a bouncing arrow point at
## it. The pump's countdown waits while it runs. Once finished it never shows
## again (SaveData flag "tutorial_done").
class_name Tutorial
extends Control

enum Step { FIRST_PIPE, FLOW, ACCUM, ONEWAY, SLOW, SPEED, POWERS }

const HAZARD := Color("ffc928")
const SHADE := Color(0.0, 0.01, 0.02, 0.66)   ## The dimmed background around the spotlight.
const TEXT_SIZE := 42     ## The coach panel's text (big enough to read on a phone at arm's length).
const TEXT_GOOD := 32     ## Big enough: take the first spot where the text is at least this.
const TEXT_MIN := 16      ## ...shrunk only as far as needed to stay clear of the target.
const WIDE_SPOT := 0.9    ## A spot narrower than this share of the full width is a last resort...
const MIN_LINE_CHARS := 16.0  ## ...and then only with lines this long (not a word per line).
const SLOT := LevelGenerator.TUTORIAL_SLOT
const PIPE := LevelGenerator.TUTORIAL_PIPE

var game  ## The Game node (main.gd).
var active := false
var step := Step.FIRST_PIPE
var sub := ""                    ## Within FIRST_PIPE: "open", "next", "pick", "putback", "drop".

var _panel: PanelContainer
var _text: Label
var _ok: Button
var _held_for := 0.0
var _t := 0.0
var _target := Rect2()
var _vb: VBoxContainer
var _sb: StyleBoxFlat
var _size_key: Array = []
var _spot := Rect2()            ## Where the panel goes (see _place_panel).


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_panel = PanelContainer.new()
	_sb = game.ui._box(Color(0.09, 0.12, 0.15, 0.96), HAZARD, 18, 3, 8)
	_sb.set_content_margin_all(14)
	_panel.add_theme_stylebox_override("panel", _sb)
	add_child(_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_panel.add_child(vb)
	_vb = vb
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.add_theme_font_size_override("font_size", 21)
	_text.add_theme_color_override("font_color", Color.WHITE)
	_text.add_theme_constant_override("outline_size", 4)
	vb.add_child(_text)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 12)
	vb.add_child(hb)
	_ok = game.ui._button("OK", func(): _next(), 110)
	_ok.custom_minimum_size = Vector2(110, 44)
	_ok.add_theme_font_size_override("font_size", 20)
	hb.add_child(_ok)


func start() -> void:
	active = true
	visible = true
	_go(Step.FIRST_PIPE)


## Leave without marking it done (e.g. back to the menu mid-way).
func stop() -> void:
	active = false
	visible = false


## Done: never show it again.
func finish() -> void:
	active = false
	visible = false
	game.tutorial_pending = false
	SaveData.save_flag("tutorial_done")


func _next() -> void:
	match step:
		Step.FLOW:
			_go(Step.ACCUM)
		Step.ACCUM:
			_go(Step.ONEWAY)
		Step.ONEWAY:
			_go(Step.SLOW)
		Step.SLOW:
			_go(Step.SPEED)
		Step.SPEED:
			_go(Step.POWERS)
		Step.POWERS:
			finish()
			game.ui.show_toast("GOOD LUCK!", HAZARD)


func _go(s: int) -> void:
	# Skip a fixed-pipe step if this board has no such pipe (it always has).
	if s == Step.ACCUM and game.gen.first_accum.x < 0:
		s = Step.ONEWAY
	if s == Step.ONEWAY and game.gen.first_oneway.x < 0:
		s = Step.SLOW
	if s == Step.SLOW and _slow_cell().x < 0:
		s = Step.SPEED
	step = s
	_held_for = 0.0
	# Doing-steps have no button; the hatch steps show theirs once it's open.
	_ok.visible = not s in [Step.FIRST_PIPE, Step.ACCUM, Step.ONEWAY, Step.SLOW]
	_ok.text = "LET'S GO" if s == Step.POWERS else "OK"


## The slot above the pump takes the water straight up?
func _slot_done() -> bool:
	var t: Tile = game.grid.get_tile(SLOT.x, SLOT.y)
	return t != null and not t.hidden and t.piece >= 0 and Pieces.exit_dir(t.piece, Pieces.S) == Pieces.N


func _fits_up(item: int) -> bool:
	var p := Pieces.item_piece(item)
	return p == Pieces.V or p == Pieces.CROSS


## Work out where the player is in steps 1-4 from the board itself, and what
## to point at.
func _first_pipe() -> void:
	var slot: Tile = game.grid.get_tile(SLOT.x, SLOT.y)
	var cell := Vector2i(-1, -1)
	var txt := ""
	if slot == null:
		return
	if slot.hidden:
		sub = "open"
		cell = SLOT
		txt = _by_device("The water will come up out of the pump. Tap the steel hatch just above it.",
				"The water will come up out of the pump. Click the steel hatch just above it.")
	elif game.held_piece >= 0 and not _fits_up(game.held_piece):
		sub = "putback"
		cell = game.held_from
		txt = _by_device("That pipe won't take the water up. Tap it again to put it back.",
				"That pipe won't take the water up. Click it again to put it back.")
	elif game.held_piece >= 0:
		sub = "drop"
		cell = SLOT
		txt = _by_device("Now tap the spot above the pump to put the pipe there.",
				"Now click the spot above the pump to put the pipe there.")
	else:
		var pipe := _nearest(func(t: Tile): return t.is_loose() and _fits_up(t.get_item()) and t != slot)
		if pipe.x >= 0:
			sub = "pick"
			cell = pipe
			txt = _by_device("A straight pipe: just what that spot needs. Tap it to pick it up.",
					"A straight pipe: just what that spot needs. Click it to pick it up.")
		else:
			sub = "next"
			var nxt: Tile = game.grid.get_tile(PIPE.x, PIPE.y)
			cell = PIPE if nxt != null and nxt.hidden else _nearest(func(t: Tile): return t.hidden)
			txt = tr("It's empty, and the water needs a pipe there. Open the hatch next to it.")
	_set_text(txt)
	_target = game.renderer.tile_rect(cell.x, cell.y) if cell.x >= 0 else Rect2()


## The sentence for this player's device, in the game's language: a finger
## taps on a phone, the mouse clicks on a computer. (Whole sentences, not a
## word slotted in, so every language can say it its own way.)
func _by_device(touch: String, mouse: String) -> String:
	return tr(touch if game.touch_ui() else mouse)


## A step about one tile: while its hatch is closed, ask to open it (no OK
## button); once it's open, explain what's there (OK to go on).
func _explain(cell: Vector2i, open_txt: String, about: String) -> void:
	var t: Tile = game.grid.get_tile(cell.x, cell.y)
	var closed := t != null and t.hidden
	_set_text(open_txt if closed else about)
	if _ok.visible == closed:
		_ok.visible = not closed
	_target = game.renderer.tile_rect(cell.x, cell.y)


## The slow pipe to show: the one the board hid beside the accumulator, or,
## if the player has moved it, the nearest slow pipe on screen.
func _slow_cell() -> Vector2i:
	var sc: Vector2i = game.gen.first_slow
	if sc.x < 0:
		return sc
	var t: Tile = game.grid.get_tile(sc.x, sc.y)
	if t != null and (t.hidden or (t.piece >= 0 and t.narrow)):
		return sc
	return _nearest(func(x: Tile): return x.piece >= 0 and x.narrow and not x.hidden)


static func _num(v: float) -> String:
	return "%d" % int(v) if is_equal_approx(v, roundf(v)) else "%.1f" % v


func _set_text(txt: String) -> void:
	if _text.text != txt:
		_text.text = txt


func _process(dt: float) -> void:
	if not active:
		return
	if game.state != game.State.COUNTDOWN and game.state != game.State.RUNNING:
		stop()
		return
	_t += dt
	visible = not game.paused
	var b: Rect2 = game.board_rect
	match step:
		Step.FIRST_PIPE:
			if _slot_done():
				_go(Step.FLOW)
			else:
				_first_pipe()
		Step.FLOW:
			_set_text(tr("That's it! The water flows up through connected pipes. Keep building a way up: if the water reaches a closed hatch, a rock or an open pipe end, the run is over."))
			_target = game.renderer.tile_rect(SLOT.x, SLOT.y).merge(game.renderer.tile_rect(SLOT.x, 0))
		Step.ACCUM:
			# Open its hatch first, then what it is.
			_explain(game.gen.first_accum, _by_device("Every hatch hides something. Tap this one to see what's under it.",
					"Every hatch hides something. Click this one to see what's under it."),
					tr("This big tank is an ACCUMULATOR. You can move it like any pipe, and the water takes %d times longer to fill it, so it buys you time.") % int(Tuning.RESERVOIR_FILL_FACTOR))
		Step.ONEWAY:
			_explain(game.gen.first_oneway, _by_device("Tap this hatch too.", "Click this hatch too."),
					tr("This brass pipe is STATIC: you can't move it, and the water only goes through it the way its arrows point. Build your way to it.")
					+ " " + tr("It scores %dx points.") % Tuning.SCORE_ONEWAY_MULT)
		Step.SLOW:
			var sc := _slow_cell()
			if sc.x < 0:
				_go(Step.SPEED)
			else:
				_explain(sc, tr("And this one."),
						tr("A thin pipe is a SLOW pipe: the water takes %s times longer to get through it. Swap one onto the water's path when you need time.") % _num(Tuning.NARROW_FILL_FACTOR))
		Step.SPEED:
			var txt := tr("Press and hold the speed gauge to speed the water up x%d and score %dx per tube. Keep holding: every tube adds 10%% more, up to x%d speed and %dx points. Let go to slow it down again.") % [
					int(Tuning.HOLD_SPEED_MULT), int(Tuning.HOLD_SCORE_MULT), int(Tuning.HOLD_SPEED_MAX), int(Tuning.HOLD_SCORE_MAX)]
			# The F key is mentioned only once this player has used the keyboard.
			if not game.touch_ui() and game.used_keys:
				txt += " " + tr("You can also hold the F key.")
			_set_text(txt)
			_target = game.ui.speed_gauge.get_global_rect() if game.ui.speed_gauge.visible else Rect2()
			if game.speed_held():
				_held_for += dt
				if _held_for > 0.6:
					_go(Step.POWERS)
		Step.POWERS:
			_set_text(tr("The snowflake FREEZES the water for %d seconds; you get another every %d rows. The eye REVEALS every hatch on screen; you get another every %d points. You start with one of each.") % [
					int(Tuning.FREEZE_TIME), Tuning.FREEZE_AWARD_ROWS, Tuning.REVEAL_AWARD_POINTS])
			_target = game.freeze_rect.merge(game.reveal_rect)
	_place_panel()
	queue_redraw()


## The coach panel: big text (TEXT_SIZE), at the top of the board below any
## camera cutout. If it can't be big enough (TEXT_GOOD) above what the arrow
## points at, it goes below it instead - wherever the text can be biggest -
## and shrinks only as far as it has to. Beside the target only in a spot
## nearly as wide as the screen (WIDE_SPOT), or as a last resort.
func _place_panel() -> void:
	var b: Rect2 = game.board_rect
	var vs: Vector2 = game.view_size
	var left: float = 12.0 + game.safe_left
	var right: float = vs.x - 12.0 - game.safe_right
	var top: float = maxf(b.position.y, game.safe_top) + 10.0  # (Portrait: the board starts below the top bar.)
	var bottom: float = vs.y - 10.0 - game.safe_bottom
	var wide := minf(760.0, maxf(b.size.x - 12.0, 560.0))
	# Where it may go, best first: above the target (clear of the arrow),
	# below it, left of it, right of it; anywhere when there's no target.
	var spots: Array = []
	var t := _target
	if t.size.x > 0.0:
		spots.append(Rect2(left, top, right - left, t.position.y - 64.0 - top))
		spots.append(Rect2(left, t.end.y + 18.0, right - left, bottom - t.end.y - 18.0))
		spots.append(Rect2(left, top, t.position.x - 24.0 - left, bottom - top))
		spots.append(Rect2(t.end.x + 24.0, top, right - t.end.x - 24.0, bottom - top))
	else:
		spots.append(Rect2(left, top, right - left, bottom - top))
	# Re-fit only when the spots change by more than a few pixels (the target
	# scrolls with the board every frame while the water runs).
	var qspots := spots.map(func(r: Rect2): return Rect2((r.position / 16.0).round(), (r.size / 16.0).round()))
	var key := [_text.text, qspots, wide, _ok.visible, _ok.text]
	if key != _size_key:
		_size_key = key
		var best_fs := 0
		var best: Rect2 = spots[0]
		# Only wide spots at first (nearly the full width): a column beside the
		# target makes a tall, narrow box with a word or two per line. Only if
		# no wide spot fits at all, a column - with readable lines.
		var full_w := minf(wide, right - left)
		for attempt in 2:
			for sp in spots:
				var w := minf(wide, (sp as Rect2).size.x)
				if w < 220.0 or (sp as Rect2).size.y < 80.0 or (attempt == 0 and w < full_w * WIDE_SPOT):
					continue
				var fs := TEXT_SIZE
				while fs > best_fs and fs >= TEXT_MIN:
					_size_panel(fs, w)
					if _panel.size.y <= (sp as Rect2).size.y and (attempt == 0 or _chars_per_line() >= MIN_LINE_CHARS):
						best_fs = fs
						best = Rect2((sp as Rect2).position, Vector2(w, (sp as Rect2).size.y))
						break
					fs -= 2
				if best_fs >= TEXT_GOOD:
					break
			if best_fs > 0:
				break
		if best_fs == 0:
			# Nowhere fits: the smallest text, at the top.
			best_fs = TEXT_MIN
			best = Rect2(left, top, minf(wide, right - left), bottom - top)
		_size_panel(best_fs, best.size.x)
		_spot = best
	# Centred on the board where the spot allows; on screen whatever happens.
	var px := clampf(b.get_center().x - _panel.size.x * 0.5, _spot.position.x, _spot.end.x - _panel.size.x)
	var py := minf(_spot.position.y, bottom - _panel.size.y)
	_panel.position = Vector2(roundf(px), roundf(maxf(py, 4.0)))


## Characters per line of the coach text as last sized (_size_panel).
func _chars_per_line() -> float:
	return float(_text.text.length()) / maxf(1.0, _text.get_line_count())


func _size_panel(fs: int, w: float) -> void:
	var m := roundf(fs * 0.5)
	_sb.set_content_margin_all(m)
	_vb.add_theme_constant_override("separation", int(fs * 0.4))
	_text.add_theme_font_size_override("font_size", fs)
	_text.add_theme_constant_override("outline_size", maxi(4, fs / 6))
	_ok.custom_minimum_size = Vector2(roundf(fs * 4.4), roundf(fs * 1.9))
	_ok.add_theme_font_size_override("font_size", int(fs * 0.95))
	_text.custom_minimum_size = Vector2(w - 2.0 * m, 0)
	# Wrap the text at the new width now (the container only lays it out at
	# the end of the frame) to know how tall the panel will be.
	_text.size = Vector2(w - 2.0 * m, 0)
	var h := 2.0 * m + _text.get_minimum_size().y
	if _ok.visible:
		h += int(fs * 0.4) + _ok.get_combined_minimum_size().y
	_panel.reset_size()
	_panel.size = Vector2(w, maxf(h, _panel.get_combined_minimum_size().y))


## The on-screen tile matching `pred` nearest to the pump.
func _nearest(pred: Callable) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	var lo: int = maxi(game.grid.floor_row, floori(game.cam.y))
	var hi: int = floori(game.cam.y + game.cam.visible_rows)
	for r in range(lo, hi + 1):
		for c in Tuning.COLS:
			var t: Tile = game.grid.get_tile(c, r)
			if t == null or not game.is_tile_visible(c, r) or not pred.call(t):
				continue
			var d := absf(c - Tuning.SOURCE_COL) + absf(r - 1) * 1.2
			if d < best_d:
				best_d = d
				best = Vector2i(c, r)
	return best


## What the arrow points at, as a screen rect (empty = nothing).
func target_rect() -> Rect2:
	return _target


func _draw() -> void:
	if not active:
		return
	var r := _target
	var vs: Vector2 = game.view_size
	if r.size.x <= 0.0:
		draw_rect(Rect2(Vector2.ZERO, vs), SHADE)
		return
	# Spotlight: dim everything but the target (the coach panel draws on top).
	var hole := r.grow(6.0).intersection(Rect2(Vector2.ZERO, vs))
	draw_rect(Rect2(0, 0, vs.x, hole.position.y), SHADE)
	draw_rect(Rect2(0, hole.end.y, vs.x, vs.y - hole.end.y), SHADE)
	draw_rect(Rect2(0, hole.position.y, hole.position.x, hole.size.y), SHADE)
	draw_rect(Rect2(hole.end.x, hole.position.y, vs.x - hole.end.x, hole.size.y), SHADE)
	var pulse := 0.5 + 0.5 * sin(_t * 6.0)
	var g := r.grow(4.0 + 4.0 * pulse)
	draw_rect(g, Color(0, 0, 0, 0.6), false, 7.0)
	draw_rect(g, PipeArt.fade(HAZARD, 0.65 + 0.35 * pulse), false, 4.0)
	if step == Step.SPEED:
		# "Press here": rings spreading out from the gauge.
		var c := r.get_center()
		var r0 := maxf(r.size.x, r.size.y) * 0.5
		for i in 2:
			var k := fposmod(_t * 0.9 + i * 0.5, 1.0)
			draw_arc(c, r0 + 6.0 + 34.0 * k, 0.0, TAU, 48, PipeArt.fade(Color.WHITE, 1.0 - k), 3.0, true)
	# A bouncing arrow above the target, pointing down at it.
	var tip := Vector2(r.get_center().x, g.position.y - 6.0 - 8.0 * pulse)
	var s := 18.0
	var arrow := PackedVector2Array([tip, tip + Vector2(-s, -s), tip + Vector2(-s * 0.4, -s), tip + Vector2(-s * 0.4, -s * 2.2),
			tip + Vector2(s * 0.4, -s * 2.2), tip + Vector2(s * 0.4, -s), tip + Vector2(s, -s)])
	var shadow := PackedVector2Array()
	for p in arrow:
		shadow.append(p + Vector2(2, 3))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.5))
	draw_colored_polygon(arrow, HAZARD)
	var outline := arrow.duplicate()
	outline.append(arrow[0])
	draw_polyline(outline, Color("1a1a1a"), 2.0, true)
