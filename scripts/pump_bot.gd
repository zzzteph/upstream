## ============================================================================
##  PUMP BOT - Valvy, the mascot: the pump on the menu's left pipe, with a face.
## ============================================================================
## A chunky steel pump sits on the bottom of the menu's left pipe. It has a
## face, and it pumps: on every stroke it squashes down (eyes squeezed,
## cheeks puffed), a puff of droplets jumps out of its top and the water in
## the pipe above surges up (TitleBackdrop.pumped_time drives both), then it
## springs back with a smile. It is also the button for a game the solver
## plays: tap it and it plays. A speech bubble says so now and then, and it
## looks happy while the mouse is over it.
##
## Drawn in a 140 x 170 design space (floor at y = FLOOR, the pipe's centre
## at x = PIPE_X), scaled to fit the screen.
class_name PumpBot
extends Control

signal pressed

const OUT := Color("141c21")
const MET := Color("8fa3ab")
const MET_D := Color("5d7079")
const LIGHT := Color("dce8ec")
const WATER := Color("3ab4ff")
const CHEEK := Color(0.88, 0.25, 0.16, 0.35)

const DW := 140.0
const DH := 170.0
const FLOOR := 166.0
const PIPE_X := 70.0
const TOP := 40.0           ## The top of what it draws (droplets aside).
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


## Only the pump takes taps, not the empty corners of the box.
func _has_point(p: Vector2) -> bool:
	return Rect2(24, TOP, 92, FLOOR - TOP).has_point(p / _k)


## What it covers on screen (the pump, not the speech bubble).
func drawn_rect() -> Rect2:
	return Rect2(global_position + Vector2(24, TOP) * _k, Vector2(92, FLOOR - TOP) * _k)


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


## Stand on the floor on the pipe at `anchor` (x: the pipe's centre, y: the floor).
func _place(anchor: Vector2, cell: float) -> void:
	var vs := get_viewport_rect().size
	var h := clampf(cell * 2.6, 120.0, minf(210.0, vs.y * 0.26))
	# Stay below any menu button it would otherwise stand in front of.
	for c in avoid:
		var cr: Rect2 = (c as Control).get_global_rect()
		if not (c as Control).is_visible_in_tree() or cr.size.x <= 0.0:
			continue
		var x0 := anchor.x - (PIPE_X - 24.0) * h / DH
		if x0 + 92.0 * h / DH > cr.position.x and x0 < cr.end.x and cr.end.y < anchor.y:
			h = minf(h, (anchor.y - cr.end.y - 6.0) / (FLOOR - TOP) * DH)
	h = maxf(h, 60.0)
	_k = h / DH
	size = Vector2(DW, DH) * _k
	position = Vector2(anchor.x - PIPE_X * _k, anchor.y - FLOOR * _k)


## How far into a stroke it is: 0 = relaxed, 1 = squashed right down.
## Pushed down quickly, let up slowly, in step with the surges in the pipe.
func push() -> float:
	var f: float = backdrop.pump_phase() if backdrop != null else fposmod(_t, 1.0)
	if f < 0.45:
		return smoothstep(0.0, 1.0, f / 0.45)
	return 1.0 - smoothstep(0.0, 1.0, (f - 0.45) / 0.55)


func _draw() -> void:
	var q := push()
	if _down:
		q = maxf(q, 0.6)
	# Shadow and the floor flange it stands on.
	draw_set_transform(Vector2(PIPE_X, FLOOR - 1.0) * _k, 0.0, Vector2(_k, _k * 0.22))
	draw_circle(Vector2.ZERO, 50.0, Color(0, 0, 0, 0.35), true, -1.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(_k, _k))
	_rrect(Rect2(26, FLOOR - 12, 88, 12), 4, MET_D, OUT, 2)
	# The droplets it puffs out of its top on each push.
	var f: float = backdrop.pump_phase() if backdrop != null else fposmod(_t, 1.0)
	if f < 0.5:
		var k := f / 0.5
		for i in 3:
			var p := Vector2(PIPE_X + (i - 1) * 12.0 * k, 44.0 - 26.0 * k - (6.0 if i == 1 else 0.0) * k)
			draw_circle(p, 3.2 * (1.0 - k * 0.5), PipeArt.fade(WATER, 1.0 - k), true, -1.0, true)
	# The body squashes from the floor up: wider and shorter at the push.
	var sx := 1.0 + 0.10 * q
	var sy := 1.0 - 0.12 * q
	var pivot := Vector2(PIPE_X, FLOOR - 12.0)
	draw_set_transform((pivot - pivot * Vector2(sx, sy)) * _k, 0.0, Vector2(sx, sy) * _k)
	_draw_body(q)
	draw_set_transform(Vector2.ZERO)
	_draw_bubble(sy)


func _draw_body(q: float) -> void:
	# The neck where the pipe leaves its top.
	_rrect(Rect2(52, 42, 36, 14), 4, MET_D, OUT, 2)
	draw_rect(Rect2(55, 44, 30, 3), PipeArt.fade(LIGHT, 0.4))
	# The tank: steel, a highlight down the left, a shade down the right, two
	# riveted bands.
	_rrect(Rect2(28, 52, 84, 102), 26, MET, OUT, 3)
	_rrect(Rect2(36, 60, 10, 82), 5, PipeArt.fade(LIGHT, 0.45), Color(0, 0, 0, 0), 0)
	_rrect(Rect2(98, 64, 7, 76), 4, PipeArt.fade(MET_D, 0.6), Color(0, 0, 0, 0), 0)
	for y in [64.0, 142.0]:
		draw_rect(Rect2(30, y - 3, 80, 6), PipeArt.fade(MET_D, 0.7))
		for x in [38.0, 102.0]:
			draw_circle(Vector2(x, y), 2.2, OUT, true, -1.0, true)
	# The face: eyes (happy ^ ^ while you point at it, squeezed > < as it
	# pushes, blinking now and then), brows, puffed cheeks and a mouth.
	var ey := 94.0
	var blink := fposmod(_t, 3.6) < 0.12
	for side in [-1.0, 1.0]:
		var e := Vector2(PIPE_X + side * 16.0, ey)
		if _hover and q < 0.5:
			draw_polyline(PackedVector2Array([e + Vector2(-8, 3), e + Vector2(0, -5), e + Vector2(8, 3)]), OUT, 3.5, true)
		elif q > 0.55:
			var d: float = -side
			draw_polyline(PackedVector2Array([e + Vector2(-7 * d, -6), e + Vector2(5 * d, 0), e + Vector2(-7 * d, 6)]), OUT, 3.5, true)
		elif blink:
			draw_line(e + Vector2(-8, 1), e + Vector2(8, 1), OUT, 3.5, true)
		else:
			_eye(e)
		var lift := 17.0 if _hover else 14.0
		var tilt: float = side * 1.5 * (1.0 - q)
		draw_line(e + Vector2(-7, -lift + tilt), e + Vector2(7, -lift - tilt), OUT, 3.0, true)
	for side in [-1.0, 1.0]:
		draw_circle(Vector2(PIPE_X + side * 30.0, 112.0), 6.0 + 3.0 * q, CHEEK, true, -1.0, true)
	var mc := Vector2(PIPE_X, 118.0)
	if q > 0.55:
		_rrect(Rect2(mc - Vector2(6, 5 + 2 * q), Vector2(12, 10 + 4 * q)), 6, Color("5a1a14"), OUT, 2)
	else:
		draw_arc(mc + Vector2(0, -6), 11.0 if _hover else 9.0, 0.15 * PI, 0.85 * PI, 16, OUT, 3.5, true)


## A round eye: white, a dark pupil looking up the pipe, a glint.
func _eye(e: Vector2) -> void:
	draw_circle(e, 10.0, OUT, true, -1.0, true)
	draw_circle(e, 8.0, Color.WHITE, true, -1.0, true)
	var look := Vector2(sin(_t * 0.7) * 1.5, -2.0)
	draw_circle(e + look, 4.6, OUT, true, -1.0, true)
	draw_circle(e + look + Vector2(-1.6, -1.8), 1.5, Color.WHITE, true, -1.0, true)


# --- the speech bubble ----------------------------------------------------------------------

func _draw_bubble(sy: float) -> void:
	var cyc := fposmod(_t, BUBBLE_EVERY)
	var a := 1.0 if _hover else clampf(minf((cyc - 1.0) * 4.0, (1.0 + BUBBLE_FOR - cyc) * 4.0), 0.0, 1.0)
	if a <= 0.0 or bubble_text == "":
		return
	var said := tr(bubble_text)
	var f := PipeArt.font()
	var fs := int(clampf(17.0 * _k, 12.0, 18.0))
	var tw := f.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var tip := Vector2(PIPE_X + 32.0, FLOOR - 12.0 - (FLOOR - 12.0 - 64.0) * sy) * _k
	var r := Rect2(Vector2(tip.x + 10.0, tip.y - fs * 2.6), Vector2(tw + fs * 1.2, fs * 1.8))
	# Keep it on screen.
	var vs := get_viewport_rect().size
	var over := (global_position.x + r.end.x) - (vs.x - 6.0)
	if over > 0.0:
		r.position.x -= over
	_sb.bg_color = Color(0.96, 0.98, 1.0, 0.96 * a)
	_sb.border_color = Color(OUT, a)
	_sb.set_border_width_all(2)
	_sb.set_corner_radius_all(int(r.size.y * 0.5))
	var tail := PackedVector2Array([Vector2(r.position.x + 10.0, r.end.y - 2.0), Vector2(r.position.x + 24.0, r.end.y - 2.0), tip])
	draw_colored_polygon(tail, Color(OUT, a))
	draw_style_box(_sb, r)
	draw_colored_polygon(PackedVector2Array([tail[0] + Vector2(2, -1), tail[1] + Vector2(-2, -1), tail[2] + Vector2(2, -4)]), _sb.bg_color)
	draw_string(f, Vector2(r.position.x, r.get_center().y + fs * 0.36), said, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Color(OUT, a))


# --- drawing helpers (design units) ---------------------------------------------------------

func _rrect(r: Rect2, rad: float, fill: Color, border: Color, bw: int) -> void:
	_sb.bg_color = fill
	_sb.border_color = border
	_sb.set_border_width_all(bw)
	_sb.set_corner_radius_all(int(rad))
	draw_style_box(_sb, r)
