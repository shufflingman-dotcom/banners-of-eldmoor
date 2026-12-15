class_name HomeMarker
extends Control
## Makes your own castle easy to find on the map.
##  * Over your capital: a bobbing gold arrow and a "♛ Your castle" tag. During the
##    start-of-game reveal (IntroReveal) they are big and a ring pulses round it.
##  * When your capital is off the screen: a "♛ Home" button at the edge of the map,
##    with an arrow pointing the way. Tap it to fly back.
## Your lands themselves get their gold edge in the map shader (marks alpha, see MapView).

var gs  # GameScreen
## 0 = the everyday marker, 1 = the big one of the start-of-game reveal.
var big := 0.0
var home_btn: Button
var _t := 0.0
var _dir := Vector2.ZERO  # screen direction from the button towards the capital

const GOLD := Color(1.0, 0.84, 0.32)
const DARK := Color(0.16, 0.10, 0.05, 0.92)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	home_btn = UIKit.button("♛ Home", func(): gs._go_capital(false), 110, 52)
	home_btn.name = "HomeButton"
	home_btn.tooltip_text = "Fly back to your castle"
	home_btn.visible = false
	add_child(home_btn)


## The capital of the human lord watching the map, or -1.
func _capital() -> int:
	var me := Game.viewer()
	if me < 0 or not Game.in_game:
		return -1
	var cap: int = Game.lords[me]["capital"]
	if cap < 0 or Game.provinces[cap]["owner"] != me:
		return -1
	return cap


func _process(delta: float) -> void:
	_t += delta
	var cap := _capital()
	var show_btn := false
	if cap >= 0 and gs and gs.map_view:
		var at := _cap_screen(cap)
		var inside := Rect2(Vector2.ZERO, size).grow(-24).has_point(at) and not _covered(at)
		show_btn = not inside and big < 0.05 and not gs.move_mode
		if show_btn:
			_place_button(at)
	if home_btn.visible != show_btn:
		home_btn.visible = show_btn
	queue_redraw()


func _cap_screen(cap: int) -> Vector2:
	return gs.map_view.world_to_screen(Game.provinces[cap]["center"]) - get_global_rect().position


## True when the capital sits under the sidebar (so it can't be seen).
func _covered(at: Vector2) -> bool:
	var sb: Control = gs.sidebar
	return sb and sb.visible and sb.modulate.a > 0.5 and sb.get_global_rect().has_point(at + get_global_rect().position)


## Puts the Home button on the edge of the open map, on the line towards the capital.
func _place_button(at: Vector2) -> void:
	var bs := home_btn.get_combined_minimum_size()
	home_btn.size = bs
	var left := 8.0
	var sb: Control = gs.sidebar
	if sb and sb.visible and sb.modulate.a > 0.5:
		left = sb.get_global_rect().end.x - get_global_rect().position.x + 8.0
	var top := 8.0
	if gs.guide_btn and gs.guide_btn.visible:
		top = gs.guide_btn.get_global_rect().end.y - get_global_rect().position.y + 8.0
	var area := Rect2(left, top, size.x - left - 8.0, size.y - top - 8.0)
	if area.size.x < bs.x or area.size.y < bs.y:
		home_btn.position = Vector2(left, top)
		return
	var c := area.get_center()
	var d := at - c
	_dir = d.normalized() if d.length() > 1.0 else Vector2.RIGHT
	# Walk from the middle towards the capital until the button would leave the area.
	var half := (area.size - bs) * 0.5
	var k := INF
	if absf(d.x) > 0.001:
		k = minf(k, half.x / absf(d.x))
	if absf(d.y) > 0.001:
		k = minf(k, half.y / absf(d.y))
	var p := c + d * minf(k, 1.0) - bs * 0.5
	# Stay clear of the other buttons in the corners (zoom buttons, the province card).
	for r in _avoid():
		var me := Rect2(p, bs)
		if me.intersects(r.grow(6)):
			if r.position.y - bs.y - 6 >= area.position.y:
				p.y = r.position.y - bs.y - 6
			else:
				p.x = maxf(p.x, r.end.x + 6)
	home_btn.position = p.clamp(area.position, area.end - bs).round()


func _avoid() -> Array:
	var out := []
	var off := get_global_rect().position
	for c in [gs.card, gs.zoom_box, gs.tutorial]:
		if c is Control and is_instance_valid(c) and c.is_visible_in_tree():
			var r: Rect2 = c.get_global_rect()
			out.append(Rect2(r.position - off, r.size))
	return out


func _draw() -> void:
	var cap := _capital()
	if cap < 0 or gs == null or gs.map_view == null:
		return
	var at := _cap_screen(cap)
	var font := get_theme_default_font()
	if home_btn.visible:
		# A gold arrow beside the Home button, pointing at the capital.
		var r := Rect2(home_btn.position, home_btn.size)
		var c := r.get_center()
		var edge := c + _dir * (r.size.length() * 0.5 + 4.0)
		var tip := edge + _dir * 18.0
		var side := Vector2(-_dir.y, _dir.x) * 10.0
		draw_colored_polygon(PackedVector2Array([tip + _dir * 2.0, edge + side * 1.25, edge - side * 1.25]), DARK)
		draw_colored_polygon(PackedVector2Array([tip, edge + side, edge - side]), GOLD)
		return
	if not Rect2(Vector2.ZERO, size).grow(60).has_point(at):
		return
	var z: float = gs.map_view.camera.zoom.x
	var k := 1.0 + big * 0.55
	# Arrow tip just above the castle and its name tab (same sums as MapOverlay._place_labels).
	var s := clampf(1.0 / z, 0.32, 2.2)
	var lift := 26.0 * k
	if z > MapOverlay.NAME_ZOOM:
		lift = maxf(62.0 * s, 34.0) * z + minf(14.0 * s * z, 22.0) * 0.9 + 4.0
	var bob := sin(_t * 3.2) * (4.0 + 5.0 * big)
	var tip := at + Vector2(0, -lift + bob)
	if big > 0.01:
		# Rings spreading out from the castle, like a beacon.
		for i in 2:
			var ph := fmod(_t * 0.7 + i * 0.5, 1.0)
			var rad := (18.0 + 70.0 * ph) * k
			draw_arc(at, rad, 0, TAU, 48, Color(GOLD, (1.0 - ph) * 0.85 * big), 3.0 * k, true)
	var w := 13.0 * k
	var h := 18.0 * k
	var stem := 12.0 * k
	var arrow := PackedVector2Array([tip, tip + Vector2(-w, -h), tip + Vector2(-w * 0.4, -h), tip + Vector2(-w * 0.4, -h - stem),
		tip + Vector2(w * 0.4, -h - stem), tip + Vector2(w * 0.4, -h), tip + Vector2(w, -h)])
	var shadow := PackedVector2Array()
	for p in arrow:
		shadow.append(p + Vector2(0, 2) + (p - tip).normalized() * 2.0)
	draw_colored_polygon(shadow, DARK)
	draw_colored_polygon(arrow, GOLD)
	# The tag: "♛ Your castle" on dark wood with a gold rim.
	var fs := int(round(15.0 * k + 3.0 * big))
	var text := "♛ Your castle"
	var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var pad := Vector2(9, 4) * k
	var box := Rect2(tip + Vector2(-ts.x * 0.5 - pad.x, -h - stem - 6.0 - ts.y - pad.y * 2.0), ts + pad * 2.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = DARK
	sb.border_color = GOLD
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(6 * k))
	draw_style_box(sb, box)
	draw_string(font, box.position + Vector2(pad.x, pad.y + font.get_ascent(fs)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.93, 0.72))
