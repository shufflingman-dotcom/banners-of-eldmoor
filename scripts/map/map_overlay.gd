class_name MapOverlay
extends Node2D
## Draws castles, army banners with troop counts, capitals, sea lanes and names.

var view: MapView
var t := 0.0


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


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
		var s := clampf(inv, 0.32, 2.2)
		var castle_w := castle_width(p["castle"], s)
		if p["castle"] <= 0 and o < 0 and p["id"] % 3 == 0 and zoom > 1.2:
			# Some unclaimed lands keep the ruin of an old stronghold.
			var ruin := MapArt.pick("castle_ruin", p["id"])
			if ruin:
				MapArt.draw(self, ruin, c + Vector2(0, -4) * s, castle_width(1, s), false, Color(1, 1, 1, clampf((zoom - 1.2) / 0.5, 0.0, 1.0)))
		if p["castle"] > 0:
			_draw_castle(c + Vector2(0, -6) * s, p["castle"], col, s, p["id"], Game.lords[o]["faction"] if o >= 0 else "")
		if is_cap:
			_draw_crown(c + Vector2(0, -42) * s, s)
		var men := Battle.total(p["army"])
		if men > 0 and o >= 0:
			var fid: String = Game.lords[o]["faction"]
			# Bigger armies carry bigger standards.
			var big := clampf(0.9 + men / (400.0 * Data.SCALE), 0.9, 1.35)
			var foot := c + Vector2(maxf(26.0 * s, castle_w * 0.5 + 2.0), 4.0 * s)
			Cloth.draw_painted_banner(self, fid, foot, 52 * s * big, t, p["id"] * 1.7, col, p["moved"])
		if men > 0 and (o >= 0 or zoom > 0.8):
			var fs := minf(16.0 * s * zoom, 26.0)
			_label(c + Vector2(0, 22 * s), UIKit.short_num(men), fs, Color(1, 0.95, 0.8) if o >= 0 else Color(0.8, 0.8, 0.8), true)
		if zoom > 0.9:
			_label(c + Vector2(0, 42 * s), p["name"], minf(14.0 * s * zoom, 22.0), Color(1, 0.97, 0.88), false)


## Text rendered at screen resolution (crisp at any zoom), centred on `at`.
func _label(at: Vector2, txt: String, screen_px: float, col: Color, boxed: bool) -> void:
	var font := ThemeDB.fallback_font
	var zoom: float = view.camera.zoom.x
	var fs := maxi(8, int(screen_px))
	var sz := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	draw_set_transform(at, 0.0, Vector2.ONE / zoom)
	var tp := Vector2(-sz.x / 2, 0)
	if boxed:
		draw_rect(Rect2(tp + Vector2(-5, -sz.y + 4), sz + Vector2(10, 2)), Color(0.1, 0.07, 0.05, 0.72))
	else:
		draw_string_outline(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(3, fs / 5), Color(0, 0, 0, 0.7))
	draw_string(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


const CASTLE_ART := ["", "castle_palisade", "castle_keep", "castle_citadel"]
# Painted castles keep at least this real width (map units) when zoomed right in, so they
# stay bigger than the village houses (7 units) around them.
const CASTLE_MIN_W := [0.0, 13.0, 16.0, 20.0]


func castle_width(level: int, s: float) -> float:
	if level <= 0:
		return 0.0
	var w := (18 + level * 6) * s * 1.45
	if MapArt.pick(CASTLE_ART[level], 0) != null:
		w = maxf(w, CASTLE_MIN_W[level])
	return w


func _draw_castle(c: Vector2, level: int, col: Color, s: float, seed_id: int, race := "") -> void:
	var painted := MapArt.pick(CASTLE_ART[level], seed_id, race)
	if painted:
		MapArt.draw(self, painted, c + Vector2(0, 2) * s, castle_width(level, s))
		return
	var ink := Color(0.16, 0.11, 0.07)
	var stone := Color(0.86, 0.83, 0.76) if level >= 2 else Color(0.62, 0.44, 0.26)
	var dark := stone.darkened(0.3)
	var roof := col.darkened(0.25)
	var w := (18 + level * 6) * s
	var h := (11 + level * 4) * s
	# Ground shadow.
	_ellipse(c + Vector2(3 * s, 1 * s), Vector2(w * 0.75, 5 * s), Color(0, 0, 0, 0.3))
	# Curtain wall: lit front, shaded side, crenellations.
	var base := Rect2(c + Vector2(-w / 2, -h), Vector2(w, h))
	draw_rect(base, stone)
	draw_rect(Rect2(base.position + Vector2(w * 0.62, 0), Vector2(w * 0.38, h)), dark)
	var merlon := 3.0 * s
	var x := -w / 2
	while x < w / 2 - merlon * 0.5:
		draw_rect(Rect2(c + Vector2(x, -h - merlon), Vector2(merlon, merlon)), stone if x < w * 0.12 else dark)
		x += merlon * 2
	draw_rect(base, ink, false, 1.2 * s)
	# Gate.
	draw_rect(Rect2(c + Vector2(-3 * s, -7 * s), Vector2(6 * s, 7 * s)), ink)
	draw_circle(c + Vector2(0, -7 * s), 3 * s, ink)
	# Towers with conical roofs in the owner's colour.
	var tw := (6 + level) * s
	var th := h + 8 * s
	for tx in [-w / 2 - tw / 2, w / 2 - tw / 2]:
		var tr := Rect2(c + Vector2(tx, -th), Vector2(tw, th))
		draw_rect(tr, stone if tx < 0 else dark)
		draw_rect(tr, ink, false, 1.2 * s)
		draw_rect(Rect2(tr.position + Vector2(tw * 0.35, th * 0.25), Vector2(tw * 0.3, 3 * s)), ink)
		if level >= 2:
			var tip := tr.position + Vector2(tw / 2, -tw * 1.1)
			draw_colored_polygon(PackedVector2Array([tr.position + Vector2(-1 * s, 0), tip, tr.position + Vector2(tw + 1 * s, 0)]), roof)
			draw_polyline(PackedVector2Array([tr.position + Vector2(-1 * s, 0), tip, tr.position + Vector2(tw + 1 * s, 0)]), ink, 1.0 * s)
	var top := c + Vector2(0, -h - 4 * s)
	if level >= 3:
		# Central keep.
		var kw := 11 * s
		var kh := 16 * s
		var keep := Rect2(c + Vector2(-kw / 2, -h - kh), Vector2(kw, kh))
		draw_rect(keep, stone)
		draw_rect(Rect2(keep.position + Vector2(kw * 0.55, 0), Vector2(kw * 0.45, kh)), dark)
		draw_rect(keep, ink, false, 1.2 * s)
		var tip := keep.position + Vector2(kw / 2, -kw)
		draw_colored_polygon(PackedVector2Array([keep.position + Vector2(-1.5 * s, 0), tip, keep.position + Vector2(kw + 1.5 * s, 0)]), roof)
		top = tip
	Cloth.draw_pole_flag(self, top + Vector2(0, -12 * s), 13 * s, 6 * s, col, "", t, seed_id * 2.3, true)


func _ellipse(c: Vector2, r: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, color)


func _draw_crown(c: Vector2, s: float) -> void:
	var gold := Color(1, 0.82, 0.2)
	var pts := PackedVector2Array([
		c + Vector2(-9, 5) * s, c + Vector2(-9, -4) * s, c + Vector2(-4.5, 1) * s, c + Vector2(0, -6) * s,
		c + Vector2(4.5, 1) * s, c + Vector2(9, -4) * s, c + Vector2(9, 5) * s])
	draw_colored_polygon(pts, gold)
	pts.append(pts[0])
	draw_polyline(pts, Color(0.35, 0.2, 0.05), 1.2 * s)
