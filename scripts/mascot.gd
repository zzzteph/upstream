## ============================================================================
##  MASCOT - Valvy: the gauge with a face on the UPSTREAM nameplate.
## ============================================================================
## The nameplate's gauge is the mascot: StationLogo draws it with
## GameUI.draw_dial, the same face as the speed gauge in the game. This
## (invisible) button sits over it and drives it: the needle follows the water
## going round the menu's pipe loops, one after another
## (TitleBackdrop.fill_level), so it reaches the red just as the water gets
## back from the last one, and eases back while they drain. It smiles wider then, and while the mouse is over it. Tap it for a
## game the solver plays; a speech bubble says so now and then.
class_name Mascot
extends Control

signal pressed

const OUT := Color("141c21")
const BUBBLE_EVERY := 30.0  ## Seconds between speech bubbles (not too often)...
const BUBBLE_FOR := 4.5     ## ...and how long each stays.

var logo: StationLogo
var backdrop                 ## TitleBackdrop: how full the menu's pipes are.
var bubble_text := "WATCH ME PLAY!"
var _drawn: Array = []
var _hover := false
var _down := false
var _t := 0.0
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


## The tap target on screen (the gauge, with a little room around it).
func drawn_rect() -> Rect2:
	return get_global_rect()


func _process(dt: float) -> void:
	if not is_visible_in_tree() or logo == null:
		return
	_t += dt
	# Sit over the gauge: a finger-sized target even when the plate is small.
	var gr := logo.gauge_radius()
	var r := maxf(gr * 1.2, 26.0)
	var want := Rect2(logo.get_global_rect().position + logo.gauge_center() - Vector2(r, r), Vector2(r, r) * 2.0)
	if global_position != want.position or size != want.size:
		global_position = want.position
		size = want.size
	var lv: float = backdrop.fill_level() if backdrop != null else 0.66
	logo.set_gauge(lv, "happy" if _hover or lv > 0.97 else "normal")
	# Redraw only while the speech bubble fades in or out, or moves.
	var key := [_bubble_alpha(), size, global_position, TranslationServer.get_locale()]
	if key != _drawn:
		_drawn = key
		queue_redraw()


func _bubble_alpha() -> float:
	var cyc := fposmod(_t, BUBBLE_EVERY)
	return 1.0 if _hover else clampf(minf((cyc - 1.0) * 4.0, (1.0 + BUBBLE_FOR - cyc) * 4.0), 0.0, 1.0)


## The speech bubble, above the gauge.
func _draw() -> void:
	var a := _bubble_alpha()
	if a <= 0.0 or bubble_text == "" or logo == null:
		return
	var said := tr(bubble_text)
	var f := PipeArt.font()
	var fs := int(clampf(logo.gauge_radius() * 0.45, 12.0, 17.0))
	var tw := f.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var c := size * 0.5
	var gr := logo.gauge_radius()
	var tip := c + Vector2(gr * 0.45, -gr * 0.95)
	var r := Rect2(Vector2(tip.x - 14.0, tip.y - fs * 2.5), Vector2(tw + fs * 1.2, fs * 1.8))
	# Keep it on screen.
	var vs := get_viewport_rect().size
	var gx := global_position.x
	if gx + r.end.x > vs.x - 6.0:
		r.position.x -= gx + r.end.x - (vs.x - 6.0)
	if gx + r.position.x < 6.0:
		r.position.x += 6.0 - (gx + r.position.x)
	_sb.bg_color = Color(0.96, 0.98, 1.0, 0.96 * a)
	_sb.border_color = Color(OUT, a)
	_sb.set_border_width_all(2)
	_sb.set_corner_radius_all(int(r.size.y * 0.5))
	var bx := clampf(tip.x, r.position.x + 12.0, r.end.x - 26.0)
	var tail := PackedVector2Array([Vector2(bx, r.end.y - 2.0), Vector2(bx + 14.0, r.end.y - 2.0), tip])
	draw_colored_polygon(tail, Color(OUT, a))
	draw_style_box(_sb, r)
	draw_colored_polygon(PackedVector2Array([tail[0] + Vector2(2, -1), tail[1] + Vector2(-2, -1), tail[2] + Vector2(1, -4)]), _sb.bg_color)
	draw_string(f, Vector2(r.position.x, r.get_center().y + fs * 0.36), said, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Color(OUT, a))
