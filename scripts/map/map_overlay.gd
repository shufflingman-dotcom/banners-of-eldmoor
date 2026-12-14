class_name MapOverlay
extends Node2D
## Draws castles, army banners with troop counts, capitals, sea lanes and names.

var view: MapView


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var zoom: float = view.camera.zoom.x
	var inv := 1.0 / zoom
	# Sea lanes.
	for lane in Game.sea_lanes:
		var a: Vector2 = Game.provinces[lane[0]]["center"]
		var b: Vector2 = Game.provinces[lane[1]]["center"]
		draw_dashed_line(a, b, Color(0.95, 0.9, 0.7, 0.8), 3.0 * inv, 14.0 * inv)
	for p in Game.provinces:
		var c: Vector2 = p["center"]
		var o: int = p["owner"]
		var col: Color = Game.lords[o]["color"] if o >= 0 else Color(0.55, 0.5, 0.45)
		var is_cap: bool = o >= 0 and Game.lords[o]["capital"] == p["id"]
		var s := clampf(inv, 0.7, 2.2)
		if p["castle"] > 0:
			_draw_castle(c + Vector2(0, -6) * s, p["castle"], col, s)
		if is_cap:
			_draw_crown(c + Vector2(0, -42) * s, s)
		var men := Battle.total(p["army"])
		if men > 0 and o >= 0:
			var pos := c + Vector2(22, -4) * s
			draw_line(pos, pos + Vector2(0, -34) * s, Color(0.25, 0.15, 0.08), 3 * s)
			draw_rect(Rect2(pos + Vector2(0, -34) * s, Vector2(22, 14) * s), col)
			if p["moved"]:
				draw_rect(Rect2(pos + Vector2(0, -34) * s, Vector2(22, 14) * s), Color(0, 0, 0, 0.35))
		if men > 0 and (o >= 0 or zoom > 0.8):
			var txt := str(men)
			var fs := int(16 * s)
			var tsz := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
			var tp := c + Vector2(-tsz.x / 2, 22 * s)
			draw_rect(Rect2(tp + Vector2(-4 * s, -tsz.y + 2 * s), tsz + Vector2(8 * s, 2 * s)), Color(0.1, 0.07, 0.05, 0.7))
			draw_string(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.95, 0.8) if o >= 0 else Color(0.8, 0.8, 0.8))
		if zoom > 0.9:
			var fs2 := int(14 * s)
			var nsz := font.get_string_size(p["name"], HORIZONTAL_ALIGNMENT_CENTER, -1, fs2)
			draw_string_outline(font, c + Vector2(-nsz.x / 2, 42 * s), p["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, 4, Color(0, 0, 0, 0.7))
			draw_string(font, c + Vector2(-nsz.x / 2, 42 * s), p["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(1, 0.97, 0.88))


func _draw_castle(c: Vector2, level: int, col: Color, s: float) -> void:
	var wall := Color(0.88, 0.86, 0.8) if level >= 2 else Color(0.6, 0.42, 0.25)
	var w := (18 + level * 6) * s
	var h := (12 + level * 4) * s
	var base := Rect2(c + Vector2(-w / 2, -h), Vector2(w, h))
	draw_rect(base, wall)
	draw_rect(base, Color(0.2, 0.15, 0.1), false, 1.5 * s)
	# Towers.
	var tw := 6 * s
	for x in [-w / 2 - tw / 2, w / 2 - tw / 2]:
		var tr := Rect2(c + Vector2(x, -h - 8 * s), Vector2(tw, h + 8 * s))
		draw_rect(tr, wall)
		draw_rect(tr, Color(0.2, 0.15, 0.1), false, 1.5 * s)
	if level >= 3:
		var keep := Rect2(c + Vector2(-5 * s, -h - 14 * s), Vector2(10 * s, 14 * s))
		draw_rect(keep, wall)
		draw_rect(keep, Color(0.2, 0.15, 0.1), false, 1.5 * s)
	draw_rect(Rect2(c + Vector2(-3 * s, -7 * s), Vector2(6 * s, 7 * s)), Color(0.2, 0.12, 0.06))
	# Pennant in owner colour.
	var top := c + Vector2(0, -h - (14 if level >= 3 else 4) * s)
	draw_line(top, top + Vector2(0, -12 * s), Color(0.2, 0.15, 0.1), 1.5 * s)
	draw_colored_polygon(PackedVector2Array([top + Vector2(0, -12 * s), top + Vector2(10 * s, -9 * s), top + Vector2(0, -6 * s)]), col)


func _draw_crown(c: Vector2, s: float) -> void:
	var gold := Color(1, 0.82, 0.2)
	var pts := PackedVector2Array([
		c + Vector2(-9, 5) * s, c + Vector2(-9, -4) * s, c + Vector2(-4.5, 1) * s, c + Vector2(0, -6) * s,
		c + Vector2(4.5, 1) * s, c + Vector2(9, -4) * s, c + Vector2(9, 5) * s])
	draw_colored_polygon(pts, gold)
	pts.append(pts[0])
	draw_polyline(pts, Color(0.35, 0.2, 0.05), 1.2 * s)
