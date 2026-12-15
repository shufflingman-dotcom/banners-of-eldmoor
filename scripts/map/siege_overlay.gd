class_name SiegeOverlay
extends Node2D
## Marks besieged castles: a ring of tents in the besieger's colour around the province,
## crossed swords, and how many seasons the walls still hold ("Breached!" once they fall).

var view: MapView


func _ready() -> void:
	z_index = 2


func _process(_d: float) -> void:
	queue_redraw()


func _draw() -> void:
	if view == null or view.camera == null:
		return
	var font := UIKit.ui_font()
	var s := clampf(1.0 / view.camera.zoom.x, 0.7, 3.5)
	var t := Time.get_ticks_msec() / 1000.0
	var viewer := Game.viewer()
	for p in Game.provinces:
		var sg := Siege.of(p)
		if sg.is_empty() or not Game.is_explored(viewer, p["id"]):
			continue
		var by := int(sg["lord"])
		if by < 0 or by >= Game.lords.size():
			continue
		var col: Color = Game.lords[by]["color"]
		var c: Vector2 = p["center"]
		var r := 34.0 * s
		# The ring of the siege lines, dashed.
		for i in 24:
			if i % 2 == 0:
				var a0 := TAU * i / 24.0
				draw_arc(c, r, a0, a0 + TAU / 24.0, 4, Color(col, 0.9), 2.2 * s)
		# Tents around it.
		for i in 6:
			var a := TAU * i / 6.0 + 0.3
			var at := c + Vector2(cos(a), sin(a) * 0.75) * r
			var w := 7.0 * s
			var tent := PackedVector2Array([at + Vector2(-w, w * 0.6), at + Vector2(w, w * 0.6), at + Vector2(0, -w)])
			draw_colored_polygon(tent, Color(0.93, 0.88, 0.76))
			draw_polyline(PackedVector2Array([tent[0], tent[2], tent[1], tent[0]]), col.darkened(0.3), 1.4 * s)
			draw_line(at + Vector2(0, -w), at + Vector2(0, -w * 1.6), Color(0.2, 0.14, 0.08), 1.2 * s)
			draw_rect(Rect2(at + Vector2(0, -w * 1.6), Vector2(w * 0.7, w * 0.4)), col)
		# Crossed swords above the castle, pulsing gently.
		var pulse := 1.0 + 0.06 * sin(t * 3.0)
		var top := c + Vector2(0, -r - 10.0 * s)
		var k := 9.0 * s * pulse
		draw_circle(top, k * 1.4, Color(0.12, 0.08, 0.05, 0.85))
		draw_arc(top, k * 1.4, 0, TAU, 20, col, 2.0 * s)
		draw_line(top + Vector2(-k, -k), top + Vector2(k, k), Color(0.92, 0.92, 0.95), 2.2 * s)
		draw_line(top + Vector2(k, -k), top + Vector2(-k, k), Color(0.92, 0.92, 0.95), 2.2 * s)
		var left := Siege.walls_left(p)
		var txt := "Breached!" if left == 0 else "Siege: %d" % left
		var fs := int(13 * s)
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos := top + Vector2(-tw * 0.5, -k * 1.4 - 5.0 * s)
		draw_string_outline(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.9))
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.85, 0.6) if left == 0 else Color(1, 0.95, 0.85))
