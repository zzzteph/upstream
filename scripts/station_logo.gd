## ============================================================================
##  STATION LOGO - the "UPSTREAM" nameplate on the main menu.
## ============================================================================
## A riveted steel plate like the ones bolted to pump-station machinery: a
## pressure gauge with a face (Valvy, the mascot: GameUI.draw_dial, the same
## as the speed gauge in the game), the name in stencil letters (the bridges
## cut across them), and a hazard-striped strip along the bottom. No subtitle.
## The menu sets the needle (`level`, how full the menu's pipes are) and the
## face (`mood`); Mascot handles taps on it. Valvy is the pump: the menu's
## pipes (TitleBackdrop) run out from under the plate.
class_name StationLogo
extends Control

const NAME := "UPSTREAM"
const BASE_FONT := 104
const STEEL := Color("2a3640")
const STEEL_LIGHT := Color("4a5a66")
const STEEL_DARK := Color("11181d")
const LETTER := Color("e2eef4")
const WATER := Color("3ab4ff")
const HAZARD := Color("ffc928")
const GAUGE_R := 64.0     ## The mascot gauge's radius (design size): nearly the plate's height.
const GAUGE_X := 26.0     ## Its left edge (the bezel), from the plate's left edge.
const BEZEL := 7.0        ## The bolted steel rim around it.

var scale_k := 1.0
var level := 0.66         ## The needle, 0..1 round the dial.
var mood := "normal"      ## The face: "normal" or "happy".
var _sb := StyleBoxFlat.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sb.anti_aliasing = PipeArt.aa
	_update_size()


## Move the needle / change the face (redraws only on a change).
func set_gauge(v: float, m: String) -> void:
	if absf(v - level) > 0.002 or m != mood:
		level = v
		mood = m
		queue_redraw()


## Fit the plate into `width` x `height` pixels (never larger than its design size).
func fit_width(width: float, height := INF) -> void:
	var full := _plate_size(1.0) + Vector2(12.0, 10.0)
	var k := minf(1.0, minf(width / full.x, height / full.y))
	k = maxf(0.4, k)
	if not is_equal_approx(k, scale_k):
		scale_k = k
		_update_size()


func _font_size(k: float) -> int:
	return int(BASE_FONT * k)


func _plate_size(k: float) -> Vector2:
	var f := PipeArt.font()
	var text := f.get_string_size(NAME, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size(k))
	var gauge := (GAUGE_R + BEZEL) * 2.0 * k
	return Vector2(GAUGE_X * k + gauge + 24.0 * k + text.x + 44.0 * k, text.y * 0.9 + 44.0 * k + 18.0 * k)


func _update_size() -> void:
	var p := _plate_size(scale_k)
	custom_minimum_size = Vector2(p.x + 12.0, p.y + 10.0 * scale_k)
	update_minimum_size()


## The plate itself, in local coordinates (the control is a little bigger,
## for the drop shadow). The menu's pipes come out from under it.
func plate_rect() -> Rect2:
	return Rect2(Vector2((size.x - _plate_size(scale_k).x) * 0.5, 0), _plate_size(scale_k))


func _draw() -> void:
	var k := scale_k
	var plate := plate_rect()
	var f := PipeArt.font()
	var fs := _font_size(k)
	# Hard drop shadow, then the plate.
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = Color(0, 0, 0, 0.6)
	shadow.set_corner_radius_all(int(16.0 * k))
	shadow.anti_aliasing = true
	draw_style_box(shadow, Rect2(plate.position + Vector2(7, 7) * k, plate.size))
	_sb.bg_color = STEEL
	_sb.border_color = STEEL_DARK
	_sb.set_border_width_all(int(maxf(2.0, 4.0 * k)))
	_sb.set_corner_radius_all(int(16.0 * k))
	draw_style_box(_sb, plate)
	draw_line(plate.position + Vector2(6, 6) * k, Vector2(plate.end.x - 6.0 * k, plate.position.y + 6.0 * k), STEEL_LIGHT, maxf(2.0, 3.0 * k), true)
	# Hazard strip along the bottom.
	var band := Rect2(plate.position.x + 5.0 * k, plate.end.y - 22.0 * k, plate.size.x - 10.0 * k, 16.0 * k)
	_hazard(band, k)
	# Rivets.
	for c in [Vector2(14, 16), Vector2(plate.size.x / k - 14, 16), Vector2(14, plate.size.y / k - 34), Vector2(plate.size.x / k - 14, plate.size.y / k - 34)]:
		var p: Vector2 = plate.position + c * k
		draw_circle(p, 5.0 * k, STEEL_DARK, true, -1.0, true)
		draw_circle(p - Vector2(1, 1) * k, 3.0 * k, STEEL_LIGHT.lightened(0.3), true, -1.0, true)
	# The gauge with a face.
	var top := plate.position.y + 12.0 * k
	var inner_h := band.position.y - top
	var gc := gauge_center()
	var gr := gauge_radius()
	# A bolted steel rim, then the dial with its face.
	draw_circle(gc + Vector2(3, 4) * k, gr + BEZEL * k, Color(0, 0, 0, 0.45), true, -1.0, true)
	draw_circle(gc, gr + BEZEL * k, STEEL_DARK, true, -1.0, true)
	draw_circle(gc, gr + (BEZEL - 2.0) * k, STEEL_LIGHT, true, -1.0, true)
	draw_arc(gc, gr + (BEZEL - 4.5) * k, PI * 1.05, PI * 1.7, 24, Color(1, 1, 1, 0.25), maxf(1.5, 2.0 * k), true)
	for i in 8:
		var bp := gc + Vector2.from_angle(i * TAU / 8.0 + PI / 8.0) * (gr + (BEZEL - 3.5) * k)
		draw_circle(bp, maxf(1.2, 1.8 * k), STEEL_DARK, true, -1.0, true)
	GameUI.draw_dial(self, gc, gr, level, mood)
	# Name in stencil letters.
	var tx := gc.x + (GAUGE_R + BEZEL) * k + 24.0 * k
	var baseline := top + inner_h * 0.5 + fs * 0.36
	draw_string_outline(f, Vector2(tx, baseline), NAME, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(maxf(4.0, 10.0 * k)), STEEL_DARK)
	draw_string(f, Vector2(tx, baseline), NAME, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, LETTER)
	var tw := f.get_string_size(NAME, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	# Stencil bridges: a cut through every letter, in the plate colour.
	draw_rect(Rect2(tx - 4.0 * k, baseline - fs * 0.40, tw + 8.0 * k, maxf(3.0, fs * 0.065)), STEEL)
	# A water-blue rule under the name.
	draw_rect(Rect2(tx, baseline + fs * 0.1, tw, maxf(2.0, 4.0 * k)), WATER)


func _hazard(band: Rect2, k: float) -> void:
	draw_rect(band, HAZARD)
	var w := 14.0 * k
	var x := band.position.x - band.size.y
	while x < band.end.x:
		var pts := PackedVector2Array()
		for v in [Vector2(x, band.end.y), Vector2(x + w * 0.5, band.end.y), Vector2(x + w * 0.5 + band.size.y, band.position.y), Vector2(x + band.size.y, band.position.y)]:
			pts.append(Vector2(clampf(v.x, band.position.x, band.end.x), v.y))
		if pts[1].x - pts[0].x > 0.5 or pts[2].x - pts[3].x > 0.5:
			GameUI.smooth_poly(self, pts, Color("1a1a1a"))
		x += w
	draw_rect(band, STEEL_DARK, false, maxf(1.0, 2.0 * k))


## Where the gauge is, in local coordinates.
func gauge_center() -> Vector2:
	var k := scale_k
	var plate := plate_rect()
	var top := plate.position.y + 12.0 * k
	var band_y := plate.end.y - 22.0 * k
	return Vector2(plate.position.x + (GAUGE_X + GAUGE_R + BEZEL) * k, top + (band_y - top) * 0.5)


func gauge_radius() -> float:
	return GAUGE_R * scale_k
