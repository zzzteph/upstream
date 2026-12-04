## ============================================================================
##  UI - HUD, buttons, banners and the title / pause / game-over screens.
## ============================================================================
class_name GameUI
extends CanvasLayer


## Fill a polygon with smooth edges (a plain polygon has hard, stair-step
## edges; a thin anti-aliased outline in the same colour softens them).
static func smooth_poly(ci: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	ci.draw_colored_polygon(pts, col)
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, col, 1.2, true)


## The gauge with a face (the speed gauge in the panel, and Valvy on the
## menu): a dark ring, a pale dial with ticks and a red zone, a face, and a red
## needle at `value` (0..1 round the dial). mood: "normal" (eyes and a smile),
## "happy" (^ ^ and a grin) or "frozen" (icy dial, a wobbly mouth).
static func draw_dial(ci: CanvasItem, c: Vector2, r: float, value: float, mood := "normal") -> void:
	const INK := Color("141c21")
	ci.draw_circle(c, r * 1.07, Color(0, 0, 0, 0.3), true, -1.0, true)  # An even shadow all round: it stays a circle.
	ci.draw_circle(c, r, INK, true, -1.0, true)
	ci.draw_circle(c, r * 0.86, Color("cfeeff") if mood == "frozen" else Color("dfe6e8"), true, -1.0, true)
	var a0 := PI * 0.75
	var a1 := PI * 2.25
	ci.draw_arc(c, r * 0.64, lerpf(a0, a1, 0.78), a1, 24, Color("e0402a"), maxf(2.0, r * 0.1), true)
	for i in 11:
		var a := lerpf(a0, a1, i / 10.0)
		var tin := 0.6 if i % 5 == 0 else 0.68
		ci.draw_line(c + Vector2.from_angle(a) * r * tin, c + Vector2.from_angle(a) * r * 0.78, INK,
				maxf(1.0, r * (0.06 if i % 5 == 0 else 0.035)), true)
	# The face.
	var ey := c.y - r * 0.2
	var ex := r * 0.27
	var w := maxf(1.5, r * 0.07)
	match mood:
		"happy":
			for sx in [-1.0, 1.0]:
				var e := Vector2(c.x + sx * ex, ey)
				ci.draw_polyline(PackedVector2Array([e + Vector2(-r * 0.1, r * 0.05), e + Vector2(0, -r * 0.06), e + Vector2(r * 0.1, r * 0.05)]), INK, w, true)
				ci.draw_circle(Vector2(c.x + sx * r * 0.46, c.y + r * 0.1), r * 0.09, Color(0.88, 0.25, 0.16, 0.35), true, -1.0, true)
			ci.draw_arc(Vector2(c.x, c.y + r * 0.2), r * 0.2, 0.1 * PI, 0.9 * PI, 16, INK, w, true)
		"frozen":
			for sx in [-1.0, 1.0]:
				ci.draw_circle(Vector2(c.x + sx * ex, ey), r * 0.06, INK, true, -1.0, true)
			var m := PackedVector2Array()
			for k in 7:
				m.append(Vector2(c.x - r * 0.18 + k * r * 0.06, c.y + r * 0.32 + (r * 0.03 if k % 2 == 0 else -r * 0.03)))
			ci.draw_polyline(m, INK, w * 0.8, true)
		_:
			for sx in [-1.0, 1.0]:
				var e := Vector2(c.x + sx * ex, ey)
				var eye := PackedVector2Array()
				for k in 16:
					var a := k * TAU / 16.0
					eye.append(e + Vector2(cos(a) * r * 0.0825, sin(a) * r * 0.11))
				GameUI.smooth_poly(ci, eye, INK)
				ci.draw_circle(e + Vector2(-r * 0.03, -r * 0.04), r * 0.035, Color.WHITE, true, -1.0, true)
			ci.draw_arc(Vector2(c.x, c.y + r * 0.16), r * 0.16, 0.2 * PI, 0.8 * PI, 12, INK, w, true)
	# The needle.
	var na := lerpf(a0, a1, clampf(value, 0.0, 1.0))
	ci.draw_line(c, c + Vector2.from_angle(na) * r * 0.66, Color("c0201a"), maxf(2.0, r * 0.075), true)
	ci.draw_circle(c, r * 0.1, INK, true, -1.0, true)
	ci.draw_circle(c - Vector2(r, r) * 0.025, r * 0.04, Color("4a5a66"), true, -1.0, true)


## A HUD button in the same chunky style as the menu buttons: a rounded face
## on a darker base that it sinks onto when pressed. Freeze (ice blue, a
## snowflake) and Reveal (gold, an eye) show their icon in a round porthole
## like the speed gauge's dial, and the charges left in a badge, no name.
## While a freeze runs, ice fills
## the Freeze button and drains away as the seconds run out (with the seconds
## left on it), so you can see when the water starts again. Pause shows two
## bars (and PAUSE when there's room).
class HudButton:
	extends Button
	const COLORS := {
		"freeze": [Color("123247"), Color("8fe8ff")],
		"reveal": [Color("3a2b0b"), Color("ffc928")],
		"pause": [Color("2a3640"), Color("3ab4ff")],
	}
	const ICE := Color(0.56, 0.91, 1.0)
	var kind := ""
	var count := 0
	var progress := 0.0     ## Freeze: share of the freeze still to run (0 = not frozen).
	var seconds := 0.0      ## Freeze: seconds left.
	var _sb := StyleBoxFlat.new()

	func _draw() -> void:
		var bg: Color = COLORS[kind][0]
		var trim: Color = COLORS[kind][1]
		var dm := get_draw_mode()
		var down := dm == DRAW_PRESSED or dm == DRAW_HOVER_PRESSED
		if dm == DRAW_HOVER:
			bg = bg.lightened(0.12)
			trim = trim.lightened(0.2)
		elif down:
			bg = bg.darkened(0.25)
		var base := clampf(size.y * 0.08, 3.0, 6.0)
		var sink := base * 0.7 if down else 0.0
		var rad := int(clampf(minf(size.x, size.y) * 0.22, 8.0, 18.0))
		_sb.anti_aliasing = true
		_sb.draw_center = true
		_sb.set_corner_radius_all(rad)
		_sb.set_border_width_all(0)
		_sb.bg_color = trim.darkened(0.62)
		draw_style_box(_sb, Rect2(0, base, size.x, size.y - base))
		var face := Rect2(0, sink, size.x, size.y - base)
		_sb.bg_color = bg
		_sb.border_color = trim
		_sb.set_border_width_all(3)
		draw_style_box(_sb, face)
		var inner := face.grow(-3.0)
		_sb.set_border_width_all(0)
		if progress > 0.0:
			# Frozen: the ice drains towards the left as the freeze runs out.
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
			_sb.set_corner_radius_all(maxi(2, rad - 3))
			_sb.bg_color = PipeArt.fade(ICE, 0.5 + 0.15 * pulse)
			draw_style_box(_sb, Rect2(inner.position, Vector2(maxf(4.0, inner.size.x * progress), inner.size.y)))
			_sb.bg_color = Color(1, 1, 1, 0.18)
			draw_style_box(_sb, Rect2(inner.position, Vector2(maxf(4.0, inner.size.x * progress), inner.size.y * 0.4)))
		# A soft sheen on the top half.
		_sb.set_corner_radius_all(maxi(2, rad - 3))
		_sb.bg_color = Color(1, 1, 1, 0.05)
		draw_style_box(_sb, Rect2(inner.position, Vector2(inner.size.x, inner.size.y * 0.45)))
		var f := PipeArt.font()
		var c := face.get_center()
		if kind == "pause":
			var h := clampf(face.size.y * 0.44, 12.0, 22.0)
			var bw := h * 0.32
			var gap := h * 0.32
			var fs := int(clampf(face.size.y * 0.42, 13.0, 20.0))
			var show_text := face.size.x >= 110.0
			var tw := f.get_string_size("PAUSE", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if show_text else 0.0
			var x := c.x - (bw * 2.0 + gap + (10.0 + tw if show_text else 0.0)) * 0.5
			_sb.set_corner_radius_all(maxi(1, int(bw * 0.45)))
			_sb.bg_color = Color.WHITE
			for k in 2:
				draw_style_box(_sb, Rect2(x + k * (bw + gap), c.y - h * 0.5, bw, h))
			if show_text:
				_text(f, Vector2(x + bw * 2.0 + gap + 10.0, c.y + fs * 0.36), "PAUSE", fs, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, tw + 4.0)
			return
		# The icon in a round porthole like the speed gauge's dial (a snowflake
		# for Freeze, an eye for Reveal), and the charges left - or the
		# seconds left while a freeze runs - in a badge in the corner.
		var dial := inner.grow(-5.0)
		var dc := dial.get_center()
		var r := minf(dial.size.x, dial.size.y) * 0.46
		var ink := Color("141c21")
		draw_circle(dc, r * 1.07, Color(0, 0, 0, 0.3), true, -1.0, true)
		draw_circle(dc, r, ink, true, -1.0, true)
		if kind == "freeze":
			draw_circle(dc, r * 0.86, Color("d6f4ff"), true, -1.0, true)
			draw_freeze_icon(self, dc, r * 0.66)
		else:
			draw_circle(dc, r * 0.86, Color("fff3d2"), true, -1.0, true)
			draw_reveal_icon(self, dc, r * 0.66)
		var value := "x%d" % count
		if progress > 0.0:
			value = "%.1fs" % seconds
		var bfs := int(clampf(minf(face.size.y * 0.2, face.size.x * 0.17), 13.0, 22.0))
		var tw := f.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, bfs).x
		var bsz := Vector2(tw + bfs * 0.9, bfs * 1.35)
		# In the top-right corner, off the porthole as far as the button allows.
		var br := Rect2(Vector2(face.end.x - bsz.x - 5.0, face.position.y + 5.0), bsz)
		_sb.set_corner_radius_all(int(bsz.y * 0.5))
		_sb.bg_color = ink
		_sb.border_color = trim
		_sb.set_border_width_all(2)
		draw_style_box(_sb, br)
		_sb.set_border_width_all(0)
		_text(f, Vector2(br.position.x, br.get_center().y + bfs * 0.36), value, bfs, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, br.size.x)

	## Flow-freeze: a six-armed snowflake (smooth edges).
	static func draw_freeze_icon(ci: CanvasItem, c: Vector2, r: float) -> void:
		for layer in 2:
			var o := c + (Vector2(r * 0.04, r * 0.06) if layer == 0 else Vector2.ZERO)
			var col := Color(0.05, 0.2, 0.32, 0.35) if layer == 0 else Color("1f86c9")
			var w := maxf(2.0, r * 0.13)
			for k in 6:
				var d := Vector2.from_angle(k * PI / 3.0 - PI / 2.0)
				var pp := Vector2(-d.y, d.x)
				ci.draw_line(o, o + d * r * 0.86, col, w, true)
				for spec in [[0.4, 0.28], [0.64, 0.2]]:
					var m: Vector2 = o + d * r * spec[0]
					var L: float = r * spec[1]
					ci.draw_line(m, m + (d + pp).normalized() * L, col, w * 0.85, true)
					ci.draw_line(m, m + (d - pp).normalized() * L, col, w * 0.85, true)
				ci.draw_circle(o + d * r * 0.88, w * 0.62, col, true, -1.0, true)
			ci.draw_circle(o, r * 0.17, col, true, -1.0, true)
		ci.draw_circle(c, r * 0.07, Color("d6f4ff"), true, -1.0, true)

	## Reveal: an open eye with a few rays above it (smooth edges).
	static func draw_reveal_icon(ci: CanvasItem, c: Vector2, r: float) -> void:
		var ink := Color("141c21")
		var ec := c + Vector2(0, r * 0.16)
		var ew := r * 0.92
		var eh := r * 0.52
		var pts := PackedVector2Array()
		for i in 25:
			var t := i / 24.0
			pts.append(ec + Vector2(lerpf(-ew, ew, t), -eh * sin(t * PI)))
		for i in range(1, 24):
			var t := 1.0 - i / 24.0
			pts.append(ec + Vector2(lerpf(-ew, ew, t), eh * sin(t * PI)))
		GameUI.smooth_poly(ci, pts, Color.WHITE)
		ci.draw_circle(ec, eh * 0.84, Color("155e96"), true, -1.0, true)
		ci.draw_circle(ec, eh * 0.68, Color("3ab4ff"), true, -1.0, true)
		ci.draw_circle(ec, eh * 0.36, ink, true, -1.0, true)
		ci.draw_circle(ec + Vector2(-eh * 0.28, -eh * 0.28), eh * 0.15, Color.WHITE, true, -1.0, true)
		var closed := pts.duplicate()
		closed.append(pts[0])
		ci.draw_polyline(closed, ink, maxf(2.0, r * 0.1), true)
		for a in [-0.65, 0.0, 0.65]:
			var d := Vector2.from_angle(-PI / 2.0 + a)
			ci.draw_line(ec + d * r * 0.72, ec + d * r * 0.98, Color("c98a1a"), maxf(2.0, r * 0.11), true)

	func _text(f: Font, pos: Vector2, s: String, fs: int, col: Color, align: int, w: float) -> void:
		draw_string_outline(f, pos, s, align, w, fs, maxi(2, fs / 6), Color(0, 0, 0, 0.8))
		draw_string(f, pos, s, align, w, fs, col)


## The speed gauge, where the pipe in hand used to show: a pressure gauge
## with a face. The needle shows how fast the water runs (1x near the start of
## the dial, x64 - the top speed with the hold maxed - at the end of the red
## zone). Press and hold it to speed the water up. The face grins while you
## hold and turns icy blue while the flow is frozen.
class SpeedGauge:
	extends Control
	const INK := Color("141c21")
	var game
	var _shown := 0.0
	var _key: Array = []
	var _sb := StyleBoxFlat.new()

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			game.on_gauge(true)
			accept_event()

	func _process(dt: float) -> void:
		if not is_visible_in_tree():
			return
		_shown = lerpf(_shown, game.gauge_value(), 1.0 - exp(-dt * 8.0))
		var key := [snappedf(_shown, 0.004), game.speed_held(), game.freeze_timer > 0.0, size]
		if key != _key:
			_key = key
			queue_redraw()

	func _draw() -> void:
		var held: bool = game.speed_held()
		var frozen: bool = game.freeze_timer > 0.0
		# The same button as Freeze and Reveal (HudButton), in orange.
		var bg := Color("3a1d10")
		var trim := Color("ff8a4a")
		if held:
			bg = bg.darkened(0.25)
		var base := clampf(size.y * 0.08, 3.0, 6.0)
		var sink := base * 0.7 if held else 0.0
		var rad := int(clampf(minf(size.x, size.y) * 0.22, 8.0, 18.0))
		_sb.anti_aliasing = true
		_sb.draw_center = true
		_sb.set_corner_radius_all(rad)
		_sb.set_border_width_all(0)
		_sb.bg_color = trim.darkened(0.62)
		draw_style_box(_sb, Rect2(0, base, size.x, size.y - base))
		var face := Rect2(0, sink, size.x, size.y - base)
		_sb.bg_color = bg
		_sb.border_color = trim
		_sb.set_border_width_all(3)
		draw_style_box(_sb, face)
		var inner := face.grow(-3.0)
		_sb.set_border_width_all(0)
		_sb.set_corner_radius_all(maxi(2, rad - 3))
		_sb.bg_color = Color(1, 1, 1, 0.05)
		draw_style_box(_sb, Rect2(inner.position, Vector2(inner.size.x, inner.size.y * 0.45)))
		# Just the dial, as big as the button allows (no name: it's obvious).
		var dial := inner.grow(-5.0)
		var c := dial.get_center()
		var r := minf(dial.size.x, dial.size.y) * 0.46
		GameUI.draw_dial(self, c, r, _shown, "happy" if held else ("frozen" if frozen else "normal"))


## A game counter for HEIGHT or SCORE: a rounded steel plate with a coloured
## trim and an icon, and the number in a dark recessed display window. The
## caption and number are Labels placed on top (see _place_stats).
class StatPlate:
	extends Control
	var trim := Color.WHITE
	var icon := "up"            ## "up" (height) or "star" (score).
	var window := Rect2()       ## The number's display window, in local coordinates.
	var icon_at := Vector2.ZERO
	var icon_r := 7.0
	var bare := false           ## Just the icon: no plate, no window (the big score).

	func _draw() -> void:
		if bare:
			_draw_icon()
			return
		var r := Rect2(Vector2.ZERO, size)
		var sb := StyleBoxFlat.new()
		sb.anti_aliasing = true
		sb.bg_color = Color("2a3640")
		sb.border_color = trim.darkened(0.15)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(int(minf(14.0, size.y * 0.3)))
		sb.shadow_color = Color(0, 0, 0, 0.45)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(0, 3)
		draw_style_box(sb, r)
		draw_line(Vector2(12, 3.5), Vector2(size.x - 12, 3.5), Color(1, 1, 1, 0.14), 2.0)
		# The recessed window: dark, with a shadow along its top edge.
		var w := StyleBoxFlat.new()
		w.anti_aliasing = true
		w.bg_color = Color("0a1015")
		w.border_color = Color(0, 0, 0, 0.7)
		w.border_width_top = 3
		w.set_corner_radius_all(int(minf(9.0, window.size.y * 0.3)))
		draw_style_box(w, window)
		draw_line(Vector2(window.position.x + 8, window.end.y - 1.5), Vector2(window.end.x - 8, window.end.y - 1.5), PipeArt.fade(trim, 0.35), 2.0)
		_draw_icon()

	func _draw_icon() -> void:
		var c := icon_at
		var k := icon_r
		if icon == "up":
			GameUI.smooth_poly(self, PackedVector2Array([c + Vector2(0, -k), c + Vector2(k, k * 0.2), c + Vector2(k * 0.35, k * 0.2),
					c + Vector2(k * 0.35, k), c + Vector2(-k * 0.35, k), c + Vector2(-k * 0.35, k * 0.2), c + Vector2(-k, k * 0.2)]), trim)
		else:
			var pts := PackedVector2Array()
			for i in 10:
				pts.append(c + Vector2.from_angle(-PI / 2.0 + i * PI / 5.0) * (k if i % 2 == 0 else k * 0.45))
			GameUI.smooth_poly(self, pts, trim)


## "▶▶ FAST x4.4  x2.2 POINTS" at the top of the board while the water is sped
## up, with a bar along the bottom that fills as the hold ramps up to its max.
class SpeedBadge:
	extends Control
	var game

	static func mult(m: float) -> String:
		return "%d" % roundi(m) if absf(m - roundf(m)) < 0.05 else "%.1f" % m

	func _texts() -> Array:
		return [tr("FAST x%s") % mult(game.hold_speed_mult()), tr("x%s POINTS") % mult(game.hold_score_mult())]

	## The width that fits the text at height h.
	func width_for(h: float) -> float:
		var f := PipeArt.font()
		var fs := int(h * 0.46)
		var t := _texts()
		return h * 0.45 + h * 0.42 * 2.3 + f.get_string_size(t[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 12.0 \
				+ f.get_string_size(t[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + h * 0.5

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var gold := Color("ffc928")
		var ramp: float = game.hold_ramp()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.07, 0.09, 0.85)
		sb.border_color = gold.lerp(Color.WHITE, 0.5 * ramp)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(int(size.y * 0.5))
		sb.anti_aliasing = true
		draw_style_box(sb, r)
		var h := size.y * 0.42
		var x := size.y * 0.45
		for i in 2:
			var ox := x + i * h * 0.75
			GameUI.smooth_poly(self, PackedVector2Array([Vector2(ox, size.y * 0.5 - h * 0.5), Vector2(ox + h * 0.7, size.y * 0.5),
					Vector2(ox, size.y * 0.5 + h * 0.5)]), gold)
		var f := PipeArt.font()
		var fs := int(size.y * 0.46)
		var tx := x + h * 2.3
		var t := _texts()
		draw_string(f, Vector2(tx, size.y * 0.5 + fs * 0.36), t[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		var tw := f.get_string_size(t[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(tx + tw + 12.0, size.y * 0.5 + fs * 0.36), t[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, gold)
		# The ramp: fills up over the tubes you keep holding through.
		var track := Rect2(size.y * 0.5, size.y - 6.0, size.x - size.y, 2.5)
		draw_rect(track, Color(1, 1, 1, 0.12))
		if ramp > 0.0:
			draw_rect(Rect2(track.position, Vector2(track.size.x * ramp, track.size.y)), gold.lerp(Color.WHITE, 0.4 * ramp))


var game  ## The Game node (main.gd).
var root: Control
var hud: Control
var stat_values := {}     ## "HEIGHT" / "SCORE" -> value Label.
var stat_captions := {}   ## "HEIGHT" / "SCORE" -> caption Label.
var stat_plates := {}     ## "HEIGHT" / "SCORE" -> StatPlate behind them.
var _stats_key: Array = []
var _shown_score := -1
var _score_box := Rect2()       ## Where the score digits go (see _place_stats).
var _last_safe := Vector4.ZERO
var _score_big := false         ## The score has a big area to itself: large and centred.
var btn_freeze: HudButton
var btn_reveal: HudButton
var btn_pause: HudButton
var speed_badge: SpeedBadge
var speed_gauge: SpeedGauge     ## Press and hold to speed up; its needle shows the speed.
var banner: Label
var toast: Label
var title_screen: Control
var new_game_button: Button
var mascot: Mascot            ## Valvy, the gauge on the nameplate: tap it for a game the solver plays.
var lang_button: LangButton    ## On the menu: the language (opens lang_screen).
var version_label: Label       ## On the menu, bottom left: the game's version (tools/version.sh).
var lang_screen: Control       ## The list of languages.
var _lang_grid: GridContainer
var best_label: Label         ## The best score on the menu, above the nameplate.
var _title_box: VBoxContainer
var _best_caption: Label
var logo: StationLogo
var pause_screen: Control
var over_screen: Control
var _panels: Array = []          ## The pause, leak and second-chance panels: one size for all.
var _panel_buttons: Array = []   ## [Button, tier] in those panels.
var _stat_lines: Array = []      ## The game-over numbers (height, best, actions per second).
var _offer_note: Label
var offer_screen: Control     ## Second chance (rewarded ad): WATCH AD / NO THANKS, with a countdown bar.
var privacy_link: Button      ## Small, at the foot of the menu: only where there are ads (Google Play needs it in the app).
const PRIVACY_URL := "https://thenakedcat.games/games/upstream/policy.html"
var offer_watch: Button
var offer_track: ColorRect
var offer_fill: ColorRect
var over_score: Label
var over_height: Label
var over_best: Label
var over_speed: Label        ## Actions per second (average taps that did something).
var over_new: Label
var _last_view := Vector2.ZERO
var _last_portrait := false
var _banner_tween: Tween
var _toast_tween: Tween
var _ff_lit := false
var _scaled := []          ## [Label, base font size, base outline] scaled to the screen width.
var _flash: ColorRect
var _badge_key := ""
var _flash_tween: Tween


func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	add_child(root)
	_build_hud()
	_build_center_labels()
	_build_title()
	_build_pause()
	_build_over()
	_build_offer()
	_build_languages()
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 0, 0, 0)
	_flash.visible = false  # A full-screen layer: only drawn while it flashes.
	root.add_child(_flash)


# --- theme ------------------------------------------------------------------------------

const STEEL := Color("2a3640")
const STEEL_DARK := Color("161e24")
const STEEL_EDGE := Color("5a6b75")
const WATER := Color("3ab4ff")
const HAZARD := Color("ffc928")
const LEAK := Color("ff6a3a")


## A steel plate with a rivet in each corner.
## The language button on the menu: a globe and the current language's own
## name ("Deutsch"); it opens the language list.
class LangButton:
	extends Button
	var _sb := StyleBoxFlat.new()

	func label() -> String:
		return Lang.name_of(Lang.current)

	func fit() -> void:
		var h := 40.0
		var fs := int(h * 0.42)
		var tw := PipeArt.font().get_string_size(label(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		custom_minimum_size = Vector2(h * 0.55 + h * 0.26 + 10.0 + tw + 16.0, h)
		size = custom_minimum_size
		queue_redraw()

	func _draw() -> void:
		var dm := get_draw_mode()
		var hover := dm == DRAW_HOVER or dm == DRAW_HOVER_PRESSED or dm == DRAW_PRESSED
		_sb.anti_aliasing = true
		_sb.bg_color = Color(0.09, 0.13, 0.17, 0.92) if hover else Color(0.05, 0.07, 0.09, 0.85)
		_sb.border_color = Color("3ab4ff") if hover else Color(0.23, 0.7, 1.0, 0.6)
		_sb.set_border_width_all(2)
		_sb.set_corner_radius_all(int(size.y * 0.5))
		draw_style_box(_sb, Rect2(Vector2.ZERO, size))
		# A globe: the outline, the equator, two latitudes and a meridian.
		var c := Vector2(size.y * 0.55, size.y * 0.5)
		var gr := size.y * 0.26
		var col := Color("8fd8ff")
		draw_arc(c, gr, 0.0, TAU, 32, col, 2.0, true)
		for k in [-0.5, 0.0, 0.5]:
			var hw := gr * sqrt(1.0 - k * k)
			draw_line(c + Vector2(-hw, k * gr), c + Vector2(hw, k * gr), col, 1.5, true)
		var mer := PackedVector2Array()
		for i in 33:
			var a := i * TAU / 32.0
			mer.append(c + Vector2(cos(a) * gr * 0.45, sin(a) * gr))
		draw_polyline(mer, col, 1.5, true)
		var f := PipeArt.font()
		var fs := int(size.y * 0.42)
		var x := c.x + gr + 10.0
		draw_string(f, Vector2(x, size.y * 0.5 + fs * 0.36), label(), HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 8.0, fs, Color.WHITE)


class RivetPanel:
	extends PanelContainer

	func _draw() -> void:
		for c in [Vector2(16, 16), Vector2(size.x - 16, 16), Vector2(16, size.y - 16), size - Vector2(16, 16)]:
			draw_circle(c, 4.5, Color("11181d"), true, -1.0, true)
			draw_circle(c - Vector2(1, 1), 2.5, Color("8fa3ab"), true, -1.0, true)


func _box(bg: Color, border: Color, radius := 14, bw := 3, shadow := 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = shadow
	sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.anti_aliasing = true
	return sb


## A chunky game button: rounded, standing on a solid darker base that it
## sinks onto when pressed.
func _btn_box(bg: Color, trim: Color, pressed := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = trim
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(18)
	sb.anti_aliasing = true
	sb.shadow_color = trim.darkened(0.6)
	sb.shadow_size = 1
	sb.shadow_offset = Vector2(0, 2 if pressed else 6)
	if pressed:
		sb.expand_margin_top = -4.0
		sb.expand_margin_bottom = 4.0
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 12 if pressed else 8
	sb.content_margin_bottom = 4 if pressed else 8
	return sb


## Normal / hover / pressed game-button styles on `b`.
func _style_button(b: Button, bg: Color, trim: Color) -> void:
	b.add_theme_stylebox_override("normal", _btn_box(bg, trim))
	b.add_theme_stylebox_override("hover", _btn_box(bg.lightened(0.12), trim.lightened(0.3)))
	b.add_theme_stylebox_override("pressed", _btn_box(bg.darkened(0.25), trim, true))
	b.add_theme_stylebox_override("hover_pressed", _btn_box(bg.darkened(0.25), trim, true))


func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font = PipeArt.font()
	th.default_font_size = 22
	th.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.9))
	th.set_constant("outline_size", "Label", 8)
	th.set_color("font_color", "Label", Color.WHITE)
	# Pump-station look: steel plates with water-blue trim.
	th.set_stylebox("normal", "Button", _btn_box(STEEL, WATER))
	th.set_stylebox("hover", "Button", _btn_box(STEEL.lightened(0.1), WATER.lightened(0.35)))
	th.set_stylebox("pressed", "Button", _btn_box(STEEL_DARK, WATER, true))
	th.set_stylebox("hover_pressed", "Button", _btn_box(STEEL_DARK, WATER, true))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_stylebox("disabled", "Button", _btn_box(Color("333333"), Color("555555")))
	th.set_color("font_color", "Button", Color.WHITE)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_pressed_color", "Button", WATER.lightened(0.5))
	th.set_color("font_outline_color", "Button", Color(0, 0, 0, 0.8))
	th.set_constant("outline_size", "Button", 6)
	th.set_font_size("font_size", "Button", 26)
	var plate := _box(Color(STEEL.r, STEEL.g, STEEL.b, 0.97), STEEL_EDGE, 18, 4, 12)
	plate.content_margin_left = 26
	plate.content_margin_right = 26
	plate.content_margin_top = 20
	plate.content_margin_bottom = 20
	th.set_stylebox("panel", "PanelContainer", plate)
	var bar := _box(Color(0.07, 0.09, 0.11, 0.95), HAZARD, 0, 0, 8)
	bar.border_width_bottom = 3
	th.set_stylebox("panel", "Panel", bar)
	return th


func _label(text: String, size: int, col := Color.WHITE, outline := 8) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("outline_size", outline)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## A label whose font size follows the screen width (big screens keep `size`).
func _slabel(text: String, size: int, col := Color.WHITE, outline := 8) -> Label:
	var l := _label(text, size, col, outline)
	_scaled.append([l, size, outline])
	return l


func _button(text: String, cb: Callable, min_w := 260) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(min_w, 60)
	b.pressed.connect(func():
		game.sfx.play("click")
		cb.call())
	return b


func _hud_button(kind: String, cb: Callable) -> HudButton:
	var b := HudButton.new()
	b.kind = kind
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(24, 24)  # The layout sizes it.
	b.pressed.connect(cb)
	return b


func _overlay() -> Control:
	var o := Control.new()
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.04, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	o.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	o.add_child(cc)
	o.visible = false
	root.add_child(o)
	return o


func _center_of(o: Control) -> CenterContainer:
	return o.get_child(1) as CenterContainer


# --- HUD ----------------------------------------------------------------------------------

func _build_hud() -> void:
	# The score lives in the side panel (or the bottom bar in portrait);
	# refresh() places it inside game.stats_rect.
	hud = Control.new()
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(hud)
	for key in ["SCORE"]:
		var trim: Color = WATER if key == "HEIGHT" else HAZARD
		var plate := StatPlate.new()
		plate.trim = trim
		plate.icon = "up" if key == "HEIGHT" else "star"
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.add_child(plate)
		var cap := _label(key, 14, trim.lightened(0.2), 3)
		var val := _label("0", 30, Color("d6f3ff") if key == "HEIGHT" else Color("fff1c4"), 6)
		hud.add_child(cap)
		hud.add_child(val)
		stat_captions[key] = cap
		stat_values[key] = val
		stat_plates[key] = plate
	# Powers: one of each to start, a Freeze every 25 rows, a Reveal every 50 points.
	btn_freeze = _hud_button("freeze", func(): game.use_freeze())
	btn_reveal = _hud_button("reveal", func(): game.use_reveal())
	btn_pause = _hud_button("pause", func(): game.toggle_pause())
	for b in [btn_freeze, btn_reveal, btn_pause]:
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		b.visible = false
		root.add_child(b)
	speed_gauge = SpeedGauge.new()
	speed_gauge.game = game
	speed_gauge.visible = false
	root.add_child(speed_gauge)
	speed_badge = SpeedBadge.new()
	speed_badge.game = game
	speed_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_badge.visible = false
	root.add_child(speed_badge)


func _build_center_labels() -> void:
	banner = _slabel("", 54, Color("ffd23a"), 16)
	banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	banner.modulate.a = 0.0
	root.add_child(banner)
	toast = _slabel("", 26, Color.WHITE, 8)
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.modulate.a = 0.0
	root.add_child(toast)


func _build_title() -> void:
	title_screen = _overlay()
	# The main screen gets its own background instead of the dimmed board.
	var dim := title_screen.get_child(0)
	title_screen.remove_child(dim)
	dim.queue_free()
	var backdrop := TitleBackdrop.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_screen.add_child(backdrop)
	title_screen.move_child(backdrop, 0)
	# A simple menu: the best score, the name, and NEW GAME.
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 28)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_of(title_screen).add_child(vb)
	_title_box = vb
	var best_box := VBoxContainer.new()
	best_box.add_theme_constant_override("separation", -4)
	best_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	best_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(best_box)
	_best_caption = _label("BEST SCORE", 15, Color("ffc928"), 4)
	best_box.add_child(_best_caption)
	best_label = _label("0", 34, Color.WHITE, 6)
	best_box.add_child(best_label)
	logo = StationLogo.new()
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(logo)
	new_game_button = _button("NEW GAME", func(): game.start_run(), 300)
	new_game_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_style_button(new_game_button, STEEL, HAZARD)
	vb.add_child(new_game_button)
	# The privacy policy link sits beside the version, at the foot (see
	# _place_lang_button).
	privacy_link = _button("Privacy policy", func(): OS.shell_open(PRIVACY_URL), 0)
	privacy_link.flat = true
	privacy_link.add_theme_font_size_override("font_size", 14)
	privacy_link.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	privacy_link.add_theme_constant_override("outline_size", 0)
	privacy_link.custom_minimum_size = Vector2(0, 28)
	privacy_link.visible = false
	title_screen.add_child(privacy_link)
	# Valvy, the gauge on the nameplate: tap it and it plays a game.
	mascot = Mascot.new()
	mascot.logo = logo
	mascot.backdrop = backdrop
	mascot.pressed.connect(func(): game.start_run(true))
	title_screen.add_child(mascot)
	# The pipes loop out of the nameplate and back into it, may pass behind
	# NEW GAME and keep clear of the text.
	backdrop.layout_source = func() -> Dictionary:
		var pr := logo.plate_rect()
		var avoid: Array = [best_box.get_global_rect()]
		# The footer (version, privacy link, language) is a row the loops stay
		# above; the language button may sit at the top instead.
		var foot := version_label.get_global_rect().position.y
		var footer: Array = [lang_button, privacy_link] if privacy_link.visible else [lang_button]
		for f: Control in footer:
			var fr := f.get_global_rect()
			if fr.position.y > game.view_size.y * 0.6:
				foot = minf(foot, fr.position.y)
			else:
				avoid.append(fr)
		return {"plate": Rect2(logo.get_global_rect().position + pr.position, pr.size), "avoid": avoid, "foot": foot,
				"gauge": logo.get_global_rect().position + logo.gauge_center(), "cover": [new_game_button.get_global_rect()]}
	# The language, at the foot of the menu (bottom right).
	lang_button = LangButton.new()
	lang_button.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		lang_button.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	lang_button.pressed.connect(func():
		game.sfx.play("click")
		show_languages())
	title_screen.add_child(lang_button)
	lang_button.fit()
	# The version, small, at the foot of the menu (bottom left).
	version_label = _label(version_text(), 14, Color(1, 1, 1, 0.45), 3)
	version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	version_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	title_screen.add_child(version_label)


func _build_pause() -> void:
	pause_screen = _overlay()
	var vb := _panel_screen(pause_screen, "PAUSED", WATER.lightened(0.3))
	vb.add_child(_gap(10))
	vb.add_child(_panel_button("RESUME", func(): game.toggle_pause(), 0))
	vb.add_child(_panel_button("RESTART", func(): game.play_again(), 1))
	vb.add_child(_panel_button("MAIN MENU", func(): game.go_to_title(), 2))


func _build_over() -> void:
	over_screen = _overlay()
	var vb := _panel_screen(over_screen, "LEAK DETECTED", LEAK)
	over_score = _slabel("", 80, Color.WHITE, 14)
	vb.add_child(over_score)
	# The numbers, all written alike ("NAME: number", one size), each in its
	# own colour: height water-blue, best gold, actions per second green.
	for col in [WATER.lightened(0.3), Color("ffd23a"), Color("9dff8a")]:
		var l := _slabel("", 36, col, 7)
		_stat_lines.append(l)
		vb.add_child(l)
	over_height = _stat_lines[0]
	over_best = _stat_lines[1]
	over_speed = _stat_lines[2]
	over_new = _slabel("NEW BEST!", 36, Color("ffd23a"), 10)
	vb.add_child(over_new)
	vb.add_child(_gap(10))
	vb.add_child(_panel_button("PLAY AGAIN", func(): game.play_again(), 0))
	vb.add_child(_panel_button("MAIN MENU", func(): game.go_to_title(), 2))


## An overlay's steel panel (the pause, leak and second-chance panels are all
## one size): the title at the top, then the box for the rest.
func _panel_screen(o: Control, title: String, col: Color) -> VBoxContainer:
	var panel := RivetPanel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_center_of(o).add_child(panel)
	_panels.append(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(vb)
	var t := _slabel(title, 60, col, 14)
	t.name = "Title"
	vb.add_child(t)
	return vb


## The pause, leak and second-chance panels: one size for all, as wide as
## the screen allows (up to 560) and as tall as the tallest needs; big,
## well-spaced buttons.
func _fit_panels() -> void:
	var vs: Vector2 = game.view_size
	var short := vs.y < 640.0
	var w := clampf(vs.x - 32.0 - game.safe_left - game.safe_right, 280.0, 560.0)
	for e in _panel_buttons:
		var b: Button = e[0]
		var tier: int = e[1]
		var h: float = [84.0, 74.0, 64.0][tier] * (0.78 if short else 1.0)
		b.custom_minimum_size = Vector2(0, h)
		b.add_theme_font_size_override("font_size", int([36, 30, 26][tier] * (0.82 if short else 1.0)))
	for p in _panels:
		(p.get_child(0) as VBoxContainer).add_theme_constant_override("separation", 10 if short else 16)
	# The note is broken into lines here, at the panel's width (an autowrapped
	# label can measure as one letter per line before it's laid out).
	var note := tr("Watch an ad: the water goes back to the start of the screen and freezes for %d seconds.") % int(Tuning.SECOND_CHANCE_FREEZE)
	_offer_note.text = wrap_text(note, _offer_note.get_theme_font("font"), _offer_note.get_theme_font_size("font_size"), w - 60.0)
	# The game-over lines share one size: the largest at which the longest
	# fits the panel (some languages' "actions per second" run long).
	var fs := maxi(12, int(36 * clampf(minf(vs.x / 680.0, vs.y / 760.0), 0.6, 1.0)))
	var font: Font = _stat_lines[0].get_theme_font("font")
	var widest := 0.0
	for l in _stat_lines:
		widest = maxf(widest, font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	if widest > w - 60.0:
		fs = maxi(12, int(fs * (w - 60.0) / widest))
	for l in _stat_lines:
		l.add_theme_font_size_override("font_size", fs)
	var was := over_new.visible
	over_new.visible = true  # (Room for NEW BEST! whether or not it shows.)
	var tall := 0.0
	for p in _panels:
		p.custom_minimum_size = Vector2(w, 0)
		tall = maxf(tall, p.get_combined_minimum_size().y)
	over_new.visible = was
	for p in _panels:
		p.custom_minimum_size = Vector2(w, minf(tall, vs.y - 24.0))


## `text` with line breaks so no line is wider than `width` in `font` at `fs`.
static func wrap_text(text: String, font: Font, fs: int, width: float) -> String:
	var lines: Array = []
	var line := ""
	for word in text.split(" ", false):
		var tryl := word if line == "" else line + " " + word
		if line != "" and font.get_string_size(tryl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			lines.append(line)
			line = word
		else:
			line = tryl
	if line != "":
		lines.append(line)
	return "\n".join(lines)


## A spacer (it must not swallow taps).
func _gap(h: float) -> Control:
	var sp := Control.new()
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp.custom_minimum_size = Vector2(0, h)
	return sp


## A panel button, the full width of the panel. Tier 0: the main one (big,
## hazard trim, like NEW GAME); 1: water-blue; 2: a quieter, smaller one.
func _panel_button(text: String, cb: Callable, tier: int) -> Button:
	var b := _button(text, cb, 0)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if tier == 0:
		_style_button(b, STEEL, HAZARD)
	elif tier == 2:
		_style_button(b, STEEL_DARK, Color("6b7d89"))
		b.add_theme_color_override("font_color", Color("c9d6dd"))
	_panel_buttons.append([b, tier])
	return b


## Pops an overlay's panel in: a quick swell from small with a wobble (and,
## for a leak, a red flash on the title and the score counting up).
func _pop_in(o: Control, leak := false) -> void:
	o.visible = true
	o.modulate.a = 0.0
	var panel: Control = _center_of(o).get_child(0)
	panel.pivot_offset = panel.get_combined_minimum_size() * 0.5
	panel.scale = Vector2(0.55, 0.55) if leak else Vector2(0.85, 0.85)
	panel.rotation = -0.08 if leak else 0.0
	var tw := create_tween().set_parallel()
	tw.tween_property(o, "modulate:a", 1.0, 0.18)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.5 if leak else 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if leak:
		tw.tween_property(panel, "rotation", 0.0, 0.7).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		var title: Label = panel.find_child("Title", true, false)
		if title != null:
			title.pivot_offset = title.size * 0.5
			var fl := create_tween()
			for i in 3:
				fl.tween_property(title, "modulate", Color(2.2, 2.2, 2.2), 0.08)
				fl.tween_property(title, "modulate", Color.WHITE, 0.14)
			var sh := create_tween()
			for i in 6:
				sh.tween_property(title, "rotation", 0.05 * (1.0 if i % 2 == 0 else -1.0) * (1.0 - i / 6.0), 0.05)
			sh.tween_property(title, "rotation", 0.0, 0.05)


## The language list: every language by its own name; the current one
## stands out. Tap one to switch (and keep it), or tap outside to close.
func _build_languages() -> void:
	lang_screen = _overlay()
	lang_screen.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			lang_screen.visible = false)
	var panel := RivetPanel.new()
	_center_of(lang_screen).add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)
	vb.add_child(_slabel("LANGUAGE", 40, WATER.lightened(0.3), 10))
	_lang_grid = GridContainer.new()
	_lang_grid.columns = 2
	_lang_grid.add_theme_constant_override("h_separation", 10)
	_lang_grid.add_theme_constant_override("v_separation", 10)
	vb.add_child(_lang_grid)


func show_languages() -> void:
	for ch in _lang_grid.get_children():
		ch.queue_free()
	var narrow: bool = game.view_size.x < 420.0
	for e in Lang.LANGS:
		var code: String = e[0]
		var b := _button(e[1], func():
			Lang.set_language(code, true)
			lang_button.fit()
			_last_view = Vector2.ZERO  # Re-fit the panels to the new words.
			lang_screen.visible = false, 150 if narrow else 190)
		b.custom_minimum_size.y = 48 if narrow else 54
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # Each in its own language.
		if code == Lang.current:
			_style_button(b, STEEL, HAZARD)
		_lang_grid.add_child(b)
	lang_screen.visible = true


## The game's version as the menu shows it ("v0.3.7"; "dev" when built locally).
static func version_text() -> String:
	var v := str(ProjectSettings.get_setting("application/config/version", "dev"))
	return "dev" if v == "" or v == "dev" else "v" + v


## The language button sits in the menu's bottom right corner (top right if
## NEW GAME is in the way on a cramped screen); the version bottom left.
func _place_lang_button() -> void:
	var bd = title_screen.get_child(0)
	if not (bd is TitleBackdrop) or lang_button.size.x <= 0.0:
		return
	var sz := lang_button.size
	var foot: float = bd.floor_y() - 12.0 - game.safe_bottom
	var r := Rect2(Vector2(game.view_size.x - 14.0 - game.safe_right - sz.x, foot - sz.y), sz)
	if r.intersects(mascot.drawn_rect().grow(6.0)) or r.intersects(new_game_button.get_global_rect().grow(6.0)):
		r.position = Vector2(game.view_size.x - 12.0 - game.safe_right - sz.x, 12.0 + game.safe_top)
	if lang_button.position != r.position:
		lang_button.position = r.position
	var vs: Vector2 = version_label.get_combined_minimum_size()
	var vp := Vector2(14.0 + game.safe_left, foot + 2.0 - vs.y)
	if version_label.position != vp:
		version_label.position = vp
		version_label.size = vs
	if privacy_link.visible:
		var ps := privacy_link.get_combined_minimum_size()
		var pp := Vector2(vp.x + vs.x + 10.0, vp.y + (vs.y - ps.y) * 0.5)
		if privacy_link.position != pp or privacy_link.size != ps:
			privacy_link.position = pp
			privacy_link.size = ps


func _build_offer() -> void:
	offer_screen = _overlay()
	var vb := _panel_screen(offer_screen, "LEAK DETECTED", LEAK)
	vb.add_child(_slabel("SECOND CHANCE?", 36, WATER.lightened(0.3), 8))
	_offer_note = _slabel("", 24, Color(1, 1, 1, 0.85), 5)
	_offer_note.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # (Set, translated, in _fit_panels.)
	vb.add_child(_offer_note)
	# How long the offer lasts: a bar that drains.
	offer_track = ColorRect.new()
	offer_track.color = Color(1, 1, 1, 0.12)
	offer_track.custom_minimum_size = Vector2(0, 8)
	offer_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(offer_track)
	offer_fill = ColorRect.new()
	offer_fill.color = Color("9dff8a")
	offer_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	offer_track.add_child(offer_fill)
	vb.add_child(_gap(6))
	offer_watch = _panel_button("WATCH AD", func(): game.accept_second_chance(), 0)
	_style_button(offer_watch, Color("1d3a1f"), Color("5fbf55"))
	vb.add_child(offer_watch)
	vb.add_child(_panel_button("NO THANKS", func(): game.decline_second_chance(), 2))


# --- screens --------------------------------------------------------------------------------

func show_title(_best: int = 0) -> void:
	_set_text(best_label, "%d" % SaveData.load_best())
	var ads_here: bool = game.ads != null and game.ads.available()
	if privacy_link.visible != ads_here:
		privacy_link.visible = ads_here
		_last_view = Vector2.ZERO  # Re-fit the menu.
	title_screen.visible = true
	pause_screen.visible = false
	over_screen.visible = false
	offer_screen.visible = false
	hud.visible = false


func show_play() -> void:
	title_screen.visible = false
	pause_screen.visible = false
	over_screen.visible = false
	offer_screen.visible = false
	hud.visible = true


## After a leak, when a rewarded ad is ready: the second-chance offer.
func show_second_chance() -> void:
	over_screen.visible = false
	_pop_in(offer_screen, true)
	game.sfx.play("click")


func show_pause(p: bool) -> void:
	if p and not pause_screen.visible:
		_pop_in(pause_screen)
	pause_screen.visible = p


## Game over: just LEAK DETECTED and the numbers (no "why" sentence).
func show_game_over(score: int, height: int, best: int, is_new: bool, aps := 0.0) -> void:
	offer_screen.visible = false
	over_score.text = "%d" % score
	over_height.text = tr("HEIGHT: %d") % height
	over_best.text = tr("BEST: %d") % best
	over_speed.text = tr("ACTIONS PER SECOND: %.1f") % aps
	over_new.visible = is_new
	_fit_panels()
	_pop_in(over_screen, not offer_screen.visible)
	# The score counts up; the lines below come in one by one.
	if score > 0:
		create_tween().tween_method(func(v: float): over_score.text = "%d" % roundi(v), 0.0, float(score), 0.8) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(0.15)
	for i in _stat_lines.size() + 1:
		var l: Label = over_new if i == _stat_lines.size() else _stat_lines[i]
		l.modulate.a = 0.0
		create_tween().tween_property(l, "modulate:a", 1.0, 0.25).set_delay(0.35 + 0.15 * i)


func show_banner(text: String) -> void:
	banner.text = text
	if _banner_tween:
		_banner_tween.kill()
	banner.modulate.a = 0.0
	banner.scale = Vector2.ONE
	_banner_tween = create_tween()
	_banner_tween.tween_property(banner, "modulate:a", 1.0, 0.25)
	_banner_tween.tween_interval(1.8)
	_banner_tween.tween_property(banner, "modulate:a", 0.0, 0.5)


func flash(col: Color) -> void:
	if _flash_tween:
		_flash_tween.kill()
	_flash.color = col
	_flash.visible = true
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash, "color:a", 0.0, 0.5)
	_flash_tween.tween_callback(func(): _flash.visible = false)


func show_toast(text: String, col := Color.WHITE) -> void:
	toast.text = text
	toast.add_theme_color_override("font_color", col)
	if _toast_tween:
		_toast_tween.kill()
	toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.2)
	_toast_tween.tween_property(toast, "modulate:a", 0.0, 0.4)


# --- per-frame refresh ------------------------------------------------------------------------

func _set_text(l: Label, s: String) -> void:
	if l.text != s:
		l.text = s


func refresh() -> void:
	var vs: Vector2 = game.view_size
	var safe := Vector4(game.safe_top, game.safe_right, game.safe_bottom, game.safe_left)
	if vs != _last_view or game.portrait != _last_portrait or safe != _last_safe:
		_last_view = vs
		_last_portrait = game.portrait
		_last_safe = safe
		_apply_layout()

	_place_stats()
	if game.score != _shown_score:
		var digits := str(_shown_score).length()
		_shown_score = game.score
		_set_text(stat_values["SCORE"], "%d" % game.score)
		if str(game.score).length() != digits:
			_fit_score()

	_refresh_powers()
	if title_screen.visible:
		_place_lang_button()

	if offer_screen.visible:
		var k: float = clampf(game.offer_time / Tuning.SECOND_CHANCE_OFFER, 0.0, 1.0)
		offer_fill.size = Vector2(offer_track.size.x * k, offer_track.size.y)

	if over_new.visible:
		over_new.modulate = Color.from_hsv(0.13, 0.6 + 0.4 * sin(game.time * 6.0), 1.0)


## The score inside game.stats_rect: big digits beside a star, no box around
## them, as large as the strip allows.
func _place_stats() -> void:
	var r: Rect2 = game.stats_rect
	var key := [r, game.portrait]
	if key == _stats_key:
		return
	_stats_key = key
	var cap: Label = stat_captions["SCORE"]
	var plate: StatPlate = stat_plates["SCORE"]
	cap.visible = false
	plate.bare = true
	_score_big = r.size.y >= 56.0
	var h := minf(r.size.y, 110.0 if _score_big else 64.0)
	var cell := Rect2(r.position.x, r.get_center().y - h * 0.5, r.size.x, h)
	plate.position = cell.position
	plate.size = cell.size
	plate.icon_r = clampf(h * (0.22 if _score_big else 0.3), 8.0, 20.0)
	plate.icon_at = Vector2(plate.icon_r + 2.0, h * 0.5)
	plate.queue_redraw()
	var gap := plate.icon_r * 2.0 + 10.0
	_score_box = Rect2(cell.position + Vector2(gap, 0.0), Vector2(maxf(10.0, cell.size.x - gap), h))
	_fit_score()


## Size the score to fill its strip (smaller only when the number gets long).
func _fit_score() -> void:
	var val: Label = stat_values["SCORE"]
	var box := _score_box
	if box.size.x <= 0.0:
		return
	var per_px := PipeArt.font().get_string_size(val.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x / 100.0
	var fs := int(clampf(minf(box.size.y * 0.82, (box.size.x - 4.0) / maxf(per_px, 0.01)), 12.0, 72.0 if _score_big else 44.0))
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	# The font size first: a Label never shrinks below its text's height.
	val.add_theme_font_size_override("font_size", fs)
	val.add_theme_constant_override("outline_size", maxi(4, fs / 5))
	val.position = box.position
	val.size = box.size
	val.position.y = box.get_center().y - val.size.y * 0.5
	if _score_big:
		# The star and the number together, centred.
		var plate: StatPlate = stat_plates["SCORE"]
		var tw := per_px * fs
		var gap := plate.icon_r * 2.0 + 10.0
		var x0 := maxf(0.0, (plate.size.x - gap - tw) * 0.5)
		plate.icon_at = Vector2(x0 + plate.icon_r, plate.size.y * 0.5)
		plate.queue_redraw()
		val.position.x = plate.position.x + x0 + gap
		val.size.x = tw + 8.0


func _refresh_powers() -> void:
	var shown: bool = game.powers_shown()
	for e in [[btn_freeze, game.freeze_rect, game.freezes], [btn_reveal, game.reveal_rect, game.reveals], [btn_pause, game.pause_rect, 1]]:
		var b: HudButton = e[0]
		if b.visible != shown:
			b.visible = shown
		if not shown:
			continue
		var r: Rect2 = e[1]
		if b.position != r.position or b.size != r.size:
			b.position = r.position
			b.size = r.size
		if b.count != e[2]:
			b.count = e[2]
			b.queue_redraw()
		var dim := 1.0 if e[2] > 0 or (b == btn_freeze and game.freeze_timer > 0.0) else 0.4
		if b.modulate.a != dim:
			b.modulate.a = dim
	# A running freeze: ice on the Freeze button, draining as it runs out.
	var left: float = game.freeze_timer
	var prog := clampf(left / maxf(0.1, game.freeze_total), 0.0, 1.0) if left > 0.0 else 0.0
	if btn_freeze.progress != prog:
		btn_freeze.progress = prog
		btn_freeze.seconds = left
		btn_freeze.queue_redraw()
	# The speed gauge stands in the hand slot (unlock mode).
	var gshow: bool = shown and game.mode == "unlock" and not game.queue_slot_rects().is_empty()
	if speed_gauge.visible != gshow:
		speed_gauge.visible = gshow
	if gshow:
		var gr: Rect2 = game.queue_slot_rects()[0]
		if speed_gauge.position != gr.position or speed_gauge.size != gr.size:
			speed_gauge.position = gr.position
			speed_gauge.size = gr.size
	# FAST badge while the water is sped up.
	var fast: bool = game.speed_held()
	if speed_badge.visible != fast:
		speed_badge.visible = fast
	if fast:
		var b: Rect2 = game.board_rect
		var sz := Vector2(minf(b.size.x - 16.0, roundf(speed_badge.width_for(34.0))), 34)
		var bk := "%s|%.2f" % [speed_badge._texts(), game.hold_ramp()]
		if bk != _badge_key:
			_badge_key = bk
			speed_badge.queue_redraw()
		var y: float = maxf(b.position.y, game.safe_top) + 10.0
		if game.tutorial.active and game.tutorial.visible:
			y = game.tutorial._panel.get_global_rect().end.y + 8.0
		speed_badge.position = Vector2(roundf(b.get_center().x - sz.x * 0.5), y)
		speed_badge.size = sz


func _apply_layout() -> void:
	var vs: Vector2 = game.view_size
	# Text scales down on narrow screens so headings never run off the edge.
	var k := clampf(minf(vs.x / 680.0, vs.y / 760.0), 0.6, 1.0)
	for e in _scaled:
		var l: Label = e[0]
		l.add_theme_font_size_override("font_size", maxi(12, int(e[1] * k)))
		l.add_theme_constant_override("outline_size", maxi(2, int(e[2] * k)))
	# Menu: best score, nameplate (with Valvy on it) and NEW GAME must fit.
	var short := vs.y < 600.0
	var bh := 56.0 if short else 74.0
	var bw := minf(320.0, vs.x - 2.0 * TitleBackdrop.side_gap(vs))  # (Room for the pipes beside it.)
	var sep := 16.0 if short else 26.0
	_title_box.add_theme_constant_override("separation", int(sep))
	_best_caption.add_theme_font_size_override("font_size", 18 if short else 26)
	best_label.add_theme_font_size_override("font_size", 34 if short else 64)
	best_label.add_theme_constant_override("outline_size", 7 if short else 12)
	var best_h := 58.0 if short else 104.0
	var used := bh + 2.0 * sep + best_h + 60.0
	# (Leaving room at the sides for the menu's pipes to loop past it.)
	logo.fit_width(vs.x - 2.0 * TitleBackdrop.side_gap(vs), maxf(60.0, minf(vs.y * (0.3 if short else 0.36), vs.y - used)))
	_stats_key = []
	new_game_button.custom_minimum_size = Vector2(bw, bh)
	new_game_button.add_theme_font_size_override("font_size", 28 if short else 34)
	_fit_panels()
	banner.position = Vector2(0, -vs.y * 0.22)
	banner.size = vs
	# Well below any camera cutout (and the portrait top bar), over the top
	# part of the board.
	var toast_y: float = game.hud_h + 30.0 if game.hud_h > 0.0 else maxf(vs.y * 0.12, game.safe_top + 70.0)
	toast.position = Vector2(20, -vs.y * 0.5 + toast_y)
	toast.size = Vector2(vs.x - 40, vs.y)
