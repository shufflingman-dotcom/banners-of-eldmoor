class_name Banner
extends Control
## Procedural heraldic shield: lord colour plus a faction emblem.

var color := Color.RED:
	set(v):
		color = v
		queue_redraw()
var emblem := "cross":
	set(v):
		emblem = v
		queue_redraw()


func _init(c := Color.RED, e := "cross", sz := 64) -> void:
	color = c
	emblem = e
	custom_minimum_size = Vector2(sz, sz * 1.15)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


var animated := true
var _t := 0.0
var _phase := randf() * TAU


func _process(delta: float) -> void:
	if animated and is_visible_in_tree():
		_t += delta
		queue_redraw()


func _draw() -> void:
	var fid := RaceArt.fid_for_emblem(emblem)
	if fid != "" and (RaceArt.banner(fid) != null or not RaceArt.anim(fid).is_empty()):
		# Painted race banner, standing in the middle of the control.
		var h := size.y * 0.98
		var foot := Vector2(size.x * 0.5 - h * 0.8 * (0.62 - RaceArt.BANNER_FOOT.x), size.y * 0.99)
		Cloth.draw_painted_banner(self, fid, foot, h, _t, _phase, color, false)
	elif animated:
		# Leave a little room for the cloth to swing.
		var r := Rect2(Vector2(size.x * 0.06, size.y * 0.04), size * Vector2(0.88, 0.94))
		Cloth.draw_hanging_shield(self, r, color, emblem, _t, _phase)
	else:
		draw_shield(self, Rect2(Vector2.ZERO, size), color, emblem)


static func draw_shield(ci: CanvasItem, r: Rect2, c: Color, em: String) -> void:
	var w := r.size.x
	var h := r.size.y
	var o := r.position
	var pts := PackedVector2Array([
		o + Vector2(0, 0), o + Vector2(w, 0), o + Vector2(w, h * 0.55),
		o + Vector2(w * 0.5, h), o + Vector2(0, h * 0.55)])
	ci.draw_colored_polygon(pts, c)
	var outline := pts.duplicate()
	outline.append(pts[0])
	ci.draw_polyline(outline, Color(0.95, 0.85, 0.5), maxf(2.0, w * 0.06))
	var fg := Color(0.98, 0.95, 0.85) if c.get_luminance() < 0.6 else Color(0.15, 0.1, 0.08)
	var cx := o.x + w * 0.5
	var cy := o.y + h * 0.42
	var s := w * 0.28
	match em:
		"cross":
			ci.draw_rect(Rect2(cx - s * 0.18, cy - s, s * 0.36, s * 2), fg)
			ci.draw_rect(Rect2(cx - s * 0.8, cy - s * 0.35, s * 1.6, s * 0.36), fg)
		"leaf":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(cx, cy - s * 1.1), Vector2(cx + s * 0.6, cy), Vector2(cx, cy + s * 1.1), Vector2(cx - s * 0.6, cy)]), fg)
			ci.draw_line(Vector2(cx, cy - s), Vector2(cx, cy + s), c, maxf(1.0, w * 0.03))
		"crescent":
			ci.draw_circle(Vector2(cx, cy), s * 0.9, fg)
			ci.draw_circle(Vector2(cx + s * 0.4, cy - s * 0.2), s * 0.75, c)
		"skull":
			ci.draw_circle(Vector2(cx, cy - s * 0.15), s * 0.7, fg)
			ci.draw_rect(Rect2(cx - s * 0.4, cy + s * 0.3, s * 0.8, s * 0.5), fg)
			ci.draw_circle(Vector2(cx - s * 0.28, cy - s * 0.15), s * 0.18, c)
			ci.draw_circle(Vector2(cx + s * 0.28, cy - s * 0.15), s * 0.18, c)
		"axe":
			ci.draw_rect(Rect2(cx - s * 0.1, cy - s, s * 0.2, s * 2.1), fg)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(cx, cy - s * 0.8), Vector2(cx + s * 0.9, cy - s * 1.0), Vector2(cx + s * 0.9, cy + s * 0.2), Vector2(cx, cy)]), fg)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(cx, cy - s * 0.8), Vector2(cx - s * 0.9, cy - s * 1.0), Vector2(cx - s * 0.9, cy + s * 0.2), Vector2(cx, cy)]), fg)
		_:
			ci.draw_circle(Vector2(cx, cy), s * 0.6, fg)
