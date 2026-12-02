## ============================================================================
##  PUMP BOT - Valvy, the mascot: the gauge with a face, on the menu's pipe.
## ============================================================================
## The same round gauge with a face as the speed gauge in the game, in a
## steel bezel on a short branch off the bottom of the menu's left pipe, above
## the pump collar. It pumps: on every stroke its needle swings up and it bobs, and the
## water in the pipe above surges (TitleBackdrop.pumped_time drives both). It
## is also the button for a game the solver plays: tap it and it plays. A
## speech bubble says so now and then, and it smiles wider while the mouse is
## over it.
##
## Drawn in a 170 x 170 design space (floor at y = FLOOR, the pipe's centre
## at x = PIPE_X), scaled to fit the screen.
class_name PumpBot
extends Control

signal pressed

const OUT := Color("141c21")
const MET := Color("8fa3ab")
const MET_D := Color("5d7079")
const LIGHT := Color("dce8ec")

const DW := 170.0
const DH := 170.0
const FLOOR := 166.0
const PIPE_X := 40.0
const DIAL := Vector2(104, 84)  ## The gauge's centre...
const DIAL_R := 44.0        ## ...and its radius.
const LEFT := 18.0          ## The extent of what it draws.
const RIGHT := 158.0
const TOP := 30.0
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


## Only the gauge and its pump take taps, not the empty corners of the box.
func _has_point(p: Vector2) -> bool:
	return Rect2(LEFT, TOP, RIGHT - LEFT, FLOOR - TOP).has_point(p / _k)


## What it covers on screen (not the speech bubble).
func drawn_rect() -> Rect2:
	return Rect2(global_position + Vector2(LEFT, TOP) * _k, Vector2(RIGHT - LEFT, FLOOR - TOP) * _k)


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
	var h := clampf(cell * 2.9, 130.0, minf(210.0, vs.y * 0.26))
	# Stay below any menu button it would otherwise stand in front of.
	for c in avoid:
		var cr: Rect2 = (c as Control).get_global_rect()
		if not (c as Control).is_visible_in_tree() or cr.size.x <= 0.0:
			continue
		var x0 := anchor.x - (PIPE_X - LEFT) * h / DH
		if x0 + (RIGHT - LEFT) * h / DH > cr.position.x and x0 < cr.end.x and cr.end.y < anchor.y:
			h = minf(h, (anchor.y - cr.end.y - 6.0) / (FLOOR - TOP) * DH)
	h = maxf(h, 60.0)
	_k = h / DH
	size = Vector2(DW, DH) * _k
	position = Vector2(anchor.x - PIPE_X * _k, anchor.y - FLOOR * _k)


## How far into a stroke it is: 0 = resting, 1 = the top of the push.
## Pushed quickly, eased off slowly, in step with the surges in the pipe.
func push() -> float:
	var f: float = backdrop.pump_phase() if backdrop != null else fposmod(_t, 1.0)
	if f < 0.45:
		return smoothstep(0.0, 1.0, f / 0.45)
	return 1.0 - smoothstep(0.0, 1.0, (f - 0.45) / 0.55)


func _draw() -> void:
	var q := push()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(_k, _k))
	# The floor flange and the pump collar on the pipe.
	_rrect(Rect2(PIPE_X - 22, FLOOR - 12, 44, 12), 4, MET_D, OUT, 2)
	_rrect(Rect2(PIPE_X - 18, 124, 36, 32), 6, MET, OUT, 3)
	draw_rect(Rect2(PIPE_X - 15, 127, 30, 5), PipeArt.fade(LIGHT, 0.4))
	for y in [134.0, 148.0]:
		for x in [PIPE_X - 11.0, PIPE_X + 11.0]:
			draw_circle(Vector2(x, y), 2.0, OUT, true, -1.0, true)
	# A tee on the pipe and a short branch out to the gauge.
	var c := DIAL + Vector2(0, 3.0 * q + (2.0 if _down else 0.0))
	var by := DIAL.y + 10.0
	draw_line(Vector2(PIPE_X, by), Vector2(c.x - DIAL_R, by), OUT, 16.0, true)
	draw_line(Vector2(PIPE_X, by), Vector2(c.x - DIAL_R, by), MET, 11.0, true)
	draw_line(Vector2(PIPE_X, by - 3.0), Vector2(c.x - DIAL_R, by - 3.0), PipeArt.fade(LIGHT, 0.6), 2.5, true)
	_rrect(Rect2(PIPE_X - 15, by - 13, 30, 26), 6, MET_D, OUT, 2)
	draw_rect(Rect2(PIPE_X - 12, by - 11, 24, 4), PipeArt.fade(LIGHT, 0.35))
	# The gauge in its bolted steel bezel, bobbing with each push.
	draw_circle(c + Vector2(2, 4), DIAL_R + 8.0, Color(0, 0, 0, 0.35), true, -1.0, true)
	draw_circle(c, DIAL_R + 8.0, OUT, true, -1.0, true)
	draw_circle(c, DIAL_R + 6.0, MET, true, -1.0, true)
	draw_arc(c, DIAL_R + 3.5, PI * 1.05, PI * 1.7, 20, PipeArt.fade(LIGHT, 0.6), 2.0, true)
	for i in 8:
		draw_circle(c + Vector2.from_angle(i * TAU / 8.0 + PI / 8.0) * (DIAL_R + 3.0), 1.8, OUT, true, -1.0, true)
	# The needle swings up the dial as it pumps (further while you point at it).
	var value := 0.16 + 0.5 * q + (0.12 if _hover else 0.0)
	GameUI.draw_dial(self, c, DIAL_R, value, "happy" if _hover else "normal")
	draw_set_transform(Vector2.ZERO)
	_draw_bubble(c)


# --- the speech bubble ----------------------------------------------------------------------

func _draw_bubble(c: Vector2) -> void:
	var cyc := fposmod(_t, BUBBLE_EVERY)
	var a := 1.0 if _hover else clampf(minf((cyc - 1.0) * 4.0, (1.0 + BUBBLE_FOR - cyc) * 4.0), 0.0, 1.0)
	if a <= 0.0 or bubble_text == "":
		return
	var said := tr(bubble_text)
	var f := PipeArt.font()
	var fs := int(clampf(17.0 * _k, 12.0, 18.0))
	var tw := f.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var tip := (c + Vector2(DIAL_R * 0.75, -DIAL_R * 0.75)) * _k
	var r := Rect2(Vector2(tip.x + 10.0, tip.y - fs * 2.4), Vector2(tw + fs * 1.2, fs * 1.8))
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
