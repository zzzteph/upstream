## ============================================================================
##  PUMP BOT - Valvy, the mascot, working a hand pump on the menu.
## ============================================================================
## Valvy (a porthole face, a valve-wheel hat, a water window in its belly)
## stands on the floor beside the menu's left pipe and works a hand pump
## mounted on it: each push of the handle sends a surge of water up that pipe
## (TitleBackdrop.pumped_time drives both). It is also the button for a game
## the solver plays: tap Valvy and it plays. A speech bubble says so now and
## then.
##
## Everything is drawn in a 300 x 210 design space (floor at y = FLOOR, the
## pump on the pipe at x = PIPE_X) and scaled to fit the screen.
class_name PumpBot
extends Control

signal pressed

const OUT := Color("141c21")
const MET := Color("8fa3ab")
const MET_D := Color("5d7079")
const LIGHT := Color("dce8ec")
const WATER := Color("3ab4ff")
const GLASS := Color("0a2436")
const RED := Color("e0402a")

const DW := 300.0
const DH := 210.0
const FLOOR := 204.0
const PIPE_X := 40.0
const BUBBLE_EVERY := 9.0   ## Seconds between speech bubbles...
const BUBBLE_FOR := 4.5     ## ...and how long each stays.

var backdrop                 ## TitleBackdrop: the shared pump clock and where the pipe is.
var avoid: Array = []         ## Menu controls to stay clear of (it shrinks on cramped screens).
var bubble_text := "WATCH ME PLAY!"
var _hover := false
var _down := false
var _t := 0.0
var _k := 1.0                ## Design units -> pixels.
var _place_key: Array = []
var _sb := StyleBoxFlat.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func(): _hover = true)
	mouse_exited.connect(func():
		_hover = false
		_down = false)
	_sb.anti_aliasing = true


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_down = true
			accept_event()
		elif _down:
			_down = false
			accept_event()
			pressed.emit()


## Only Valvy and the pump take taps, not the empty corners of the box.
func _has_point(p: Vector2) -> bool:
	return Rect2(14, 30, 256, FLOOR - 26).has_point(p / _k)


## What it covers on screen (Valvy and the pump, not the speech bubble).
func drawn_rect() -> Rect2:
	return Rect2(global_position + Vector2(14, 30) * _k, Vector2(256, FLOOR - 26) * _k)


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	_t += dt
	if backdrop != null:
		var a: Vector2 = backdrop.pump_anchor()
		var key := [a, backdrop.cell_size(), get_viewport_rect().size]
		for c in avoid:
			key.append((c as Control).get_global_rect() if (c as Control).is_visible_in_tree() else Rect2())
		if key != _place_key:
			_place_key = key
			_place(a, backdrop.cell_size())
	queue_redraw()


## Stand on the floor with the pump on the pipe at `anchor` (x: the pipe's
## centre, y: the floor).
func _place(anchor: Vector2, cell: float) -> void:
	var vs := get_viewport_rect().size
	var h := clampf(cell * 3.4, 150.0, minf(250.0, vs.y * 0.28))
	# Stay below any menu button it would otherwise stand in front of.
	for c in avoid:
		var cr: Rect2 = (c as Control).get_global_rect()
		if not (c as Control).is_visible_in_tree() or cr.size.x <= 0.0:
			continue
		var x0 := anchor.x - PIPE_X * h / DH
		if x0 + 270.0 * h / DH > cr.position.x and x0 < cr.end.x and cr.end.y < anchor.y:
			h = minf(h, (anchor.y - cr.end.y - 6.0) / (FLOOR - 30.0) * DH)
	h = maxf(h, 60.0)
	_k = h / DH
	size = Vector2(DW, DH) * _k
	position = Vector2(anchor.x - PIPE_X * _k, anchor.y - FLOOR * _k)


## The handle: 0 = up, 1 = pushed down. Pushed down quickly, let up slowly,
## in step with the surges in the pipe.
func push() -> float:
	var f: float = backdrop.pump_phase() if backdrop != null else fposmod(_t, 1.0)
	if f < 0.45:
		return smoothstep(0.0, 1.0, f / 0.45)
	return 1.0 - smoothstep(0.0, 1.0, (f - 0.45) / 0.55)


func _draw() -> void:
	var p := push()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(_k, _k))
	_draw_pump(p)
	_draw_bot(p)
	draw_set_transform(Vector2.ZERO)
	_draw_bubble()


# --- the pump -------------------------------------------------------------------------------

func _draw_pump(p: float) -> void:
	var pivot := Vector2(62, 112)
	var a := lerpf(-0.42, 0.30, p)
	var dir := Vector2.from_angle(a)
	var hand := pivot + dir * 78.0
	var rod_top := pivot - dir * 22.0
	# The plunger rod, going into the housing.
	_line(rod_top, Vector2(rod_top.x, 146), 7.0, OUT)
	_line(rod_top, Vector2(rod_top.x, 146), 4.0, LIGHT)
	# The housing, clamped on the pipe, with a window: the water inside rises
	# as the handle goes down.
	_rrect(Rect2(20, 140, 40, 60), 8, MET, OUT, 3)
	draw_rect(Rect2(24, 143, 32, 6), PipeArt.fade(LIGHT, 0.35))
	_rrect(Rect2(29, 152, 22, 38), 6, GLASS, OUT, 2)
	var lvl := 186.0 - (6.0 + 22.0 * p)
	_rrect(Rect2(31, lvl, 18, 188.0 - lvl), 4, WATER, Color(0, 0, 0, 0), 0)
	_flange(Vector2(40, 140), 48, 9)
	_flange(Vector2(40, 199), 48, 9)
	# The post and the lever.
	_pipe(PackedVector2Array([Vector2(56, 140), pivot]), 6.0)
	_pipe(PackedVector2Array([rod_top, hand]), 7.0)
	draw_circle(pivot, 5.0, OUT, true, -1.0, true)
	draw_circle(pivot, 3.0, MET_D, true, -1.0, true)
	# A rubber grip on the end of the handle.
	_line(hand - dir * 14.0, hand + dir * 2.0, 13.0, OUT)
	_line(hand - dir * 14.0, hand + dir * 2.0, 8.0, RED)


# --- Valvy ----------------------------------------------------------------------------------

## Valvy's own drawing (SVG coordinates, 200 x 200, feet at y 185) -> design space.
const BX := 200.0
const BK := 0.95


func _b(x: float, y: float, bob := 0.0) -> Vector2:
	return Vector2(BX + (x - 100.0) * BK, FLOOR - (185.0 - y) * BK + bob)


func _draw_bot(p: float) -> void:
	var bob := 3.0 * p + (2.0 if _down else 0.0)  # Leans into each push.
	# Shadow.
	draw_set_transform(Vector2(BX, FLOOR - 1.0) * _k, 0.0, Vector2(_k * 1.0, _k * 0.22))
	draw_circle(Vector2.ZERO, 58.0, Color(0, 0, 0, 0.35), true, -1.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(_k, _k))
	# Legs and feet.
	for x in [82.0, 118.0]:
		_pipe(PackedVector2Array([_b(x, 150, bob), _b(x, 176)]), 13.0 * BK)
		_flange(_b(x - 2.0 if x < 100.0 else x + 2.0, 180), 30.0 * BK, 10.0 * BK)
	# The left arm, on the pump handle.
	var pivot := Vector2(62, 112)
	var hand := pivot + Vector2.from_angle(lerpf(-0.42, 0.30, p)) * 70.0
	var sh := _b(60, 124, bob)
	var elbow := (sh + hand) * 0.5 + Vector2(4, 16)
	_pipe(PackedVector2Array([sh, elbow, hand]), 12.0 * BK)
	draw_circle(hand, 7.0, OUT, true, -1.0, true)
	draw_circle(hand, 5.0, MET_D, true, -1.0, true)
	# The right arm: down by its side, or waving while you point at it.
	var rs := _b(140, 124, bob)
	if _hover:
		var w := sin(_t * 9.0) * 0.35
		var e := rs + Vector2(14, -2)
		var tip := e + Vector2.from_angle(-PI * 0.5 + w) * 26.0
		_pipe(PackedVector2Array([rs, e, tip]), 12.0 * BK)
		_flange(tip + Vector2(0, -3), 19.0 * BK, 10.0 * BK)
	else:
		_pipe(PackedVector2Array([rs, _b(154, 124, bob), _b(162, 132, bob), _b(162, 148, bob)]), 12.0 * BK)
		_flange(_b(162, 152, bob), 20.0 * BK, 10.0 * BK)
	# The body, with a window of sloshing water.
	var body := Rect2(_b(58, 106, bob), Vector2(84, 50) * BK)
	_rrect(body, 13, MET, OUT, 3)
	draw_rect(Rect2(body.position + Vector2(4, 3), Vector2(body.size.x - 8, 8)), PipeArt.fade(LIGHT, 0.35))
	var win := Rect2(_b(76, 119, bob), Vector2(48, 25) * BK)
	_rrect(win, 7, GLASS, OUT, 2)
	var slosh := sin(_t * 3.0) * 1.5 - p * 3.0
	_rrect(Rect2(win.position.x + 2, win.position.y + 10 + slosh, win.size.x - 4, win.size.y - 12 - slosh), 5, WATER, Color(0, 0, 0, 0), 0)
	draw_circle(win.position + Vector2(13, 8 + slosh * 0.5), 2.0, PipeArt.fade(WATER, 0.8), true, -1.0, true)
	for rv in [Vector2(65, 113), Vector2(135, 113), Vector2(65, 149), Vector2(135, 149)]:
		draw_circle(_b(rv.x, rv.y, bob), 2.0, OUT, true, -1.0, true)
	# Neck and head: a porthole with a face.
	_pipe(PackedVector2Array([_b(100, 106, bob), _b(100, 96, bob)]), 12.0 * BK)
	var hc := _b(100, 68, bob)
	draw_circle(hc, 31.0 * BK + 1.5, OUT, true, -1.0, true)
	draw_circle(hc, 31.0 * BK - 1.5, MET, true, -1.0, true)
	for k in 8:
		draw_circle(hc + Vector2.from_angle(k * PI / 4.0 + PI / 8.0) * 26.5 * BK, 2.0, OUT, true, -1.0, true)
	draw_circle(hc, 22.0 * BK + 1.0, OUT, true, -1.0, true)
	draw_circle(hc, 22.0 * BK - 1.0, GLASS, true, -1.0, true)
	var blink := fposmod(_t, 3.4) < 0.12
	var glow := PipeArt.fade(WATER, 0.35)
	for sx in [-1.0, 1.0]:
		var e := hc + Vector2(sx * 9.0 * BK, -4.0)
		if _hover:
			# Happy eyes.
			draw_polyline(PackedVector2Array([e + Vector2(-5, 2), e + Vector2(0, -3), e + Vector2(5, 2)]), WATER, 3.0, true)
		elif blink:
			draw_line(e + Vector2(-4, 1), e + Vector2(4, 1), WATER, 3.0, true)
		else:
			_rrect(Rect2(e - Vector2(5, 7), Vector2(10, 14)), 5, glow, Color(0, 0, 0, 0), 0)
			_rrect(Rect2(e - Vector2(3.5, 6), Vector2(7, 12)), 4, WATER, Color(0, 0, 0, 0), 0)
	# A smile, wider while it's pushing.
	var smile := 7.0 + 2.0 * p + (2.0 if _hover else 0.0)
	draw_arc(hc + Vector2(0, 4), smile, 0.2 * PI, 0.8 * PI, 14, WATER, 2.5, true)
	# The valve-wheel hat, turning a little with every push.
	_pipe(PackedVector2Array([_b(100, 37, bob), _b(100, 30, bob)]), 6.0 * BK)
	var vc := _b(100, 22, bob)
	var spin: float = (backdrop.pumped_time() if backdrop != null else _t) * 1.4
	draw_arc(vc, 11.0 * BK, 0.0, TAU, 28, OUT, 6.5, true)
	draw_arc(vc, 11.0 * BK, 0.0, TAU, 28, RED, 4.0, true)
	for k in 3:
		var d := Vector2.from_angle(spin + k * TAU / 3.0 - PI / 2.0)
		draw_line(vc, vc + d * 10.0 * BK, RED, 3.0, true)
	draw_circle(vc, 3.2, OUT, true, -1.0, true)


# --- the speech bubble ----------------------------------------------------------------------

func _draw_bubble() -> void:
	var cyc := fposmod(_t, BUBBLE_EVERY)
	var a := 1.0 if _hover else clampf(minf((cyc - 1.0) * 4.0, (1.0 + BUBBLE_FOR - cyc) * 4.0), 0.0, 1.0)
	if a <= 0.0 or bubble_text == "":
		return
	var f := PipeArt.font()
	var fs := int(clampf(15.0 * _k * 1.6, 12.0, 18.0))
	var tw := f.get_string_size(bubble_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var head := _b(100, 30) * _k
	var r := Rect2(Vector2(head.x + 14.0, head.y - fs * 2.4), Vector2(tw + fs * 1.2, fs * 1.8))
	# Keep it on screen.
	var vs := get_viewport_rect().size
	var over := (global_position.x + r.end.x) - (vs.x - 6.0)
	if over > 0.0:
		r.position.x -= over
	_sb.bg_color = Color(0.96, 0.98, 1.0, 0.96 * a)
	_sb.border_color = Color(OUT, a)
	_sb.set_border_width_all(2)
	_sb.set_corner_radius_all(int(r.size.y * 0.5))
	var tail := PackedVector2Array([Vector2(r.position.x + 10.0, r.end.y - 2.0), Vector2(r.position.x + 24.0, r.end.y - 2.0), head + Vector2(4, -4)])
	draw_colored_polygon(tail, Color(OUT, a))
	draw_style_box(_sb, r)
	draw_colored_polygon(PackedVector2Array([tail[0] + Vector2(2, -1), tail[1] + Vector2(-2, -1), tail[2] + Vector2(2, -4)]), _sb.bg_color)
	draw_string(f, Vector2(r.position.x, r.get_center().y + fs * 0.36), bubble_text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Color(OUT, a))


# --- drawing helpers (design units) ---------------------------------------------------------

func _line(a: Vector2, b: Vector2, w: float, col: Color) -> void:
	draw_line(a, b, col, w, true)
	draw_circle(a, w * 0.5, col, true, -1.0, true)
	draw_circle(b, w * 0.5, col, true, -1.0, true)


## A steel pipe along `pts`: an outline, the body, a shade and a highlight.
func _pipe(pts: PackedVector2Array, w: float) -> void:
	for layer in [[w + 6.0, OUT, Vector2.ZERO], [w, MET, Vector2.ZERO], [w * 0.28, MET_D, Vector2(w * 0.22, w * 0.22)], [w * 0.22, LIGHT, Vector2(-w * 0.2, -w * 0.2)]]:
		var lw: float = layer[0]
		var col: Color = layer[1]
		var off: Vector2 = layer[2]
		for i in pts.size() - 1:
			_line(pts[i] + off, pts[i + 1] + off, lw, col)


func _flange(c: Vector2, w: float, h: float) -> void:
	var r := Rect2(c - Vector2(w, h) * 0.5, Vector2(w, h))
	_rrect(r, minf(w, h) * 0.3, MET_D, OUT, 2)
	draw_rect(Rect2(r.position + Vector2(2, 1.5), Vector2(w - 4, h * 0.3)), PipeArt.fade(LIGHT, 0.35))
	if w >= h:
		for dx in [-w * 0.3, w * 0.3]:
			draw_circle(c + Vector2(dx, h * 0.1), 1.6, OUT, true, -1.0, true)


func _rrect(r: Rect2, rad: float, fill: Color, border: Color, bw: int) -> void:
	_sb.bg_color = fill
	_sb.border_color = border
	_sb.set_border_width_all(bw)
	_sb.set_corner_radius_all(int(rad))
	draw_style_box(_sb, r)
