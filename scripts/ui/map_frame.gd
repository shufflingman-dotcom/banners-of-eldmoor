class_name MapFrame
extends Control
## Ollie's parchment-and-brass frame round the map (assets/ui/map/frame.png, made by
## tools/art/build_world_art.py from art_src/ui/map_frame). It sits over the map and under the
## HUD, lets every touch through, and keeps its corners unstretched: only the straight edges
## stretch, so it fits any screen shape. Drawn as eight separate strips, never as one nine-patch:
## a nine-patch with no centre still runs over every pixel of the screen, which costs real
## frame time on a phone.

const TEX := "res://assets/ui/map/frame.png"
## Corner ornaments in the texture (px); the rest of each edge stretches.
const CORNER := 80
## Transparent rim round the painted frame in the texture (px), pushed off screen.
const RIM := 10.0

var _tex: Texture2D
var left_inset := 0.0  # where the map starts (the sidebar covers the left edge)


static func available() -> bool:
	return ResourceLoader.exists(TEX)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tex = load(TEX)
	resized.connect(queue_redraw)
	get_viewport().size_changed.connect(queue_redraw)


func set_left_inset(x: float) -> void:
	if not is_equal_approx(x, left_inset):
		left_inset = x
		queue_redraw()


## Frame scale: a slimmer band on small (phone) screens so the map keeps its room.
func _scale() -> float:
	return 0.8 if get_viewport_rect().size.y < 560.0 else 1.15


func _draw() -> void:
	if _tex == null:
		return
	# The map runs under the phone's safe-area margins too, so frame the whole screen
	# (from the sidebar's edge), not just this control.
	var inv := get_global_transform().affine_inverse()
	var vp := get_viewport_rect()
	var tl: Vector2 = inv * vp.position
	var br: Vector2 = inv * vp.end
	tl.x = maxf(tl.x, left_inset)
	var k := _scale()
	draw_set_transform(tl, 0.0, Vector2(k, k))
	var area := (br - tl) / k + Vector2(RIM, RIM) * 2.0
	var o := Vector2(-RIM, -RIM)
	var ts := _tex.get_size()
	var c := float(CORNER)
	# Source and target columns / rows: corner, stretched edge, corner.
	var sx := [0.0, c, ts.x - c, ts.x]
	var sy := [0.0, c, ts.y - c, ts.y]
	var dx := [o.x, o.x + c, o.x + area.x - c, o.x + area.x]
	var dy := [o.y, o.y + c, o.y + area.y - c, o.y + area.y]
	for j in 3:
		for i in 3:
			if i == 1 and j == 1:
				continue  # the open middle: nothing drawn there at all
			var src := Rect2(sx[i], sy[j], sx[i + 1] - sx[i], sy[j + 1] - sy[j])
			var dst := Rect2(dx[i], dy[j], dx[i + 1] - dx[i], dy[j + 1] - dy[j])
			draw_texture_rect_region(_tex, dst, src)
