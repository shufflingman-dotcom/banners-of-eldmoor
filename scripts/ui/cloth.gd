class_name Cloth
## Draws waving cloth: hanging heraldic shields (menus) and flags on poles (map).
## Cloth is built from small shaded strips that ripple with time, and the
## faction emblem is bent along with the cloth.

const CIRCLE_STEPS := 18


## Emblem shapes in uv space (0..1 across the cloth). Each entry: [points, use_cloth_colour].
static func emblem_polys(em: String, aspect: float) -> Array:
	# cx, cy, s: emblem centre and size in uv; s_u/s_v keep it square on screen.
	var cx := 0.5
	var cy := 0.42
	var su := 0.28
	var sv := 0.28 / aspect
	var out := []
	match em:
		"cross":
			out.append([_rect(cx - su * 0.18, cy - sv, su * 0.36, sv * 2), false])
			out.append([_rect(cx - su * 0.8, cy - sv * 0.35, su * 1.6, sv * 0.36), false])
		"leaf":
			out.append([PackedVector2Array([Vector2(cx, cy - sv * 1.1), Vector2(cx + su * 0.6, cy), Vector2(cx, cy + sv * 1.1), Vector2(cx - su * 0.6, cy)]), false])
			out.append([_rect(cx - su * 0.04, cy - sv, su * 0.08, sv * 2), true])
		"crescent":
			out.append([_circle(cx, cy, su * 0.9, sv * 0.9), false])
			out.append([_circle(cx + su * 0.4, cy - sv * 0.2, su * 0.75, sv * 0.75), true])
		"skull":
			out.append([_circle(cx, cy - sv * 0.15, su * 0.7, sv * 0.7), false])
			out.append([_rect(cx - su * 0.4, cy + sv * 0.3, su * 0.8, sv * 0.5), false])
			out.append([_circle(cx - su * 0.28, cy - sv * 0.15, su * 0.18, sv * 0.18), true])
			out.append([_circle(cx + su * 0.28, cy - sv * 0.15, su * 0.18, sv * 0.18), true])
		"axe":
			out.append([_rect(cx - su * 0.1, cy - sv, su * 0.2, sv * 2.1), false])
			out.append([PackedVector2Array([Vector2(cx, cy - sv * 0.8), Vector2(cx + su * 0.9, cy - sv * 1.0), Vector2(cx + su * 0.9, cy + sv * 0.2), Vector2(cx, cy)]), false])
			out.append([PackedVector2Array([Vector2(cx, cy - sv * 0.8), Vector2(cx - su * 0.9, cy - sv * 1.0), Vector2(cx - su * 0.9, cy + sv * 0.2), Vector2(cx, cy)]), false])
		_:
			out.append([_circle(cx, cy, su * 0.6, sv * 0.6), false])
	return out


static func _rect(x: float, y: float, w: float, h: float) -> PackedVector2Array:
	# Subdivided so the shape bends smoothly with the cloth.
	var pts := PackedVector2Array()
	for i in 5:
		pts.append(Vector2(x + w * i / 4.0, y))
	for i in 5:
		pts.append(Vector2(x + w, y + h * i / 4.0))
	for i in 5:
		pts.append(Vector2(x + w - w * i / 4.0, y + h))
	for i in 5:
		pts.append(Vector2(x, y + h - h * i / 4.0))
	return pts


static func _circle(cx: float, cy: float, ru: float, rv: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in CIRCLE_STEPS:
		var a := TAU * i / CIRCLE_STEPS
		pts.append(Vector2(cx + cos(a) * ru, cy + sin(a) * rv))
	return pts


static func _fg_for(c: Color) -> Color:
	return Color(0.98, 0.95, 0.85) if c.get_luminance() < 0.6 else Color(0.15, 0.1, 0.08)


# ---------------------------------------------------------------- hanging shield

## A shield-shaped banner hanging from a bar, rippling sideways.
static func draw_hanging_shield(ci: CanvasItem, r: Rect2, c: Color, em: String, t: float, phase := 0.0, amp := 1.0) -> void:
	var w := r.size.x
	var h := r.size.y
	var o := r.position
	var wave := func(u: float, v: float) -> Vector2:
		var a := v * 5.0 - t * 3.2 + phase + u * 1.3
		var dx := sin(a) * w * 0.045 * v * amp
		var dy := sin(u * 6.0 + t * 2.0 + phase) * h * 0.008 * amp
		return o + Vector2(u * w + dx, v * h + dy)
	var shade := func(u: float, v: float) -> float:
		return 1.0 + 0.16 * cos(v * 5.0 - t * 3.2 + phase + u * 1.3) * clampf(v * 1.6, 0.0, 1.0) * amp
	var rows := 10
	var cols := 6
	for j in rows:
		var v0 := float(j) / rows
		var v1 := float(j + 1) / rows
		for i in cols:
			var cell := PackedVector2Array()
			var u0 := float(i) / cols
			var u1 := float(i + 1) / cols
			for uv in [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]:
				cell.append(_shield_clip(uv))
			var pts := PackedVector2Array()
			for uv in cell:
				var q: Vector2 = wave.call(uv.x, uv.y)
				if pts.is_empty() or pts[pts.size() - 1].distance_to(q) > 0.01:
					pts.append(q)
			if pts.size() > 3 and pts[0].distance_to(pts[pts.size() - 1]) <= 0.01:
				pts.remove_at(pts.size() - 1)
			if pts.size() < 3 or _area(pts) < 0.2:
				continue
			var s: float = shade.call((u0 + u1) * 0.5, (v0 + v1) * 0.5)
			ci.draw_colored_polygon(pts, Color(c.r * s, c.g * s, c.b * s))
	var fg := _fg_for(c)
	for e in emblem_polys(em, h / w):
		var pts := PackedVector2Array()
		for uv in e[0]:
			pts.append(wave.call(uv.x, uv.y))
		var col: Color = c if e[1] else fg
		ci.draw_colored_polygon(pts, col)
	# Gold trim along the outline.
	var outline := PackedVector2Array()
	for uv in _shield_outline():
		outline.append(wave.call(uv.x, uv.y))
	outline.append(outline[0])
	ci.draw_polyline(outline, Color(0.95, 0.82, 0.42), maxf(1.5, w * 0.05), true)
	# Hanging bar.
	ci.draw_line(o + Vector2(-w * 0.08, 0), o + Vector2(w * 1.08, 0), Color(0.35, 0.22, 0.1), maxf(2.0, w * 0.06))


## Clamps a uv point into the shield shape (square top, pointed bottom).
static func _shield_clip(uv: Vector2) -> Vector2:
	if uv.y <= 0.55:
		return uv
	var k := 1.0 - (uv.y - 0.55) / 0.45  # 1 at shoulder, 0 at point
	var half := 0.5 * k
	return Vector2(0.5 + (uv.x - 0.5) * (half / 0.5), uv.y)


static func _shield_outline() -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 7:
		pts.append(Vector2(i / 6.0, 0))
	for i in range(1, 7):
		pts.append(Vector2(1, 0.55 * i / 6.0))
	for i in range(1, 7):
		pts.append(Vector2(1 - 0.5 * i / 6.0, 0.55 + 0.45 * i / 6.0))
	for i in range(1, 7):
		pts.append(Vector2(0.5 - 0.5 * i / 6.0, 1 - 0.45 * i / 6.0))
	for i in range(1, 6):
		pts.append(Vector2(0, 0.55 - 0.55 * i / 6.0))
	return pts


static func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		var q := p[(i + 1) % p.size()]
		a += p[i].x * q.y - q.x * p[i].y
	return absf(a) * 0.5


# ---------------------------------------------------------------- flags on poles

## A flag fixed to a pole at `top` (its top-left corner), streaming to the right.
## pennant = true tapers it to a point.
static func draw_pole_flag(ci: CanvasItem, top: Vector2, w: float, h: float, c: Color, em: String, t: float, phase: float, pennant := false, dim := false, with_pole := true) -> void:
	var wave := func(u: float, v: float) -> Vector2:
		var a := u * 7.0 - t * 5.0 + phase
		var vv := v
		if pennant:
			vv = 0.5 + (v - 0.5) * (1.0 - u * 0.92)
		var dy := sin(a) * h * 0.18 * u
		var dx := -absf(sin(a * 0.5)) * w * 0.04 * u
		return top + Vector2(u * w + dx, vv * h + dy)
	var strips := 8
	for i in strips:
		var u0 := float(i) / strips
		var u1 := float(i + 1) / strips
		var pts := PackedVector2Array([wave.call(u0, 0.0), wave.call(u1, 0.0), wave.call(u1, 1.0), wave.call(u0, 1.0)])
		var s := 1.0 + 0.22 * cos((u0 + u1) * 3.5 - t * 5.0 + phase)
		var col := Color(c.r * s, c.g * s, c.b * s)
		if dim:
			col = col.darkened(0.35)
		ci.draw_colored_polygon(pts, col)
	if not pennant and em != "" and h >= 9.0:
		var fg := _fg_for(c)
		if dim:
			fg = fg.darkened(0.35)
		for e in emblem_polys(em, h / w):
			var pts := PackedVector2Array()
			for uv in e[0]:
				# Emblems are drawn for a shield; squeeze into the flag's middle.
				pts.append(wave.call(0.2 + uv.x * 0.6, 0.05 + uv.y * 0.95))
			var col: Color = (c.darkened(0.35) if dim else c) if e[1] else fg
			ci.draw_colored_polygon(pts, col)
	if not with_pole:
		return
	# Pole and finial.
	ci.draw_line(top + Vector2(0, -h * 0.25), top + Vector2(0, h * 2.4), Color(0.28, 0.17, 0.08), maxf(1.5, h * 0.14))
	ci.draw_circle(top + Vector2(0, -h * 0.25), maxf(1.2, h * 0.12), Color(0.95, 0.8, 0.35))


# ---------------------------------------------------------------- painted banners

## Draws a painted race banner (pole + flag image) standing with its pole foot at `foot`,
## `height` tall. The pole stays still while the cloth ripples. A small streamer in the
## lord's colour is tied under the finial so two lords of the same race can be told apart.
## Draws a race's painted banner with its pole foot at `foot`. Races with a painted wind-loop
## sprite sheet play it (12 fps, offset per banner by `phase`); others wave their still image in strips.
static func draw_painted_banner(ci: CanvasItem, fid: String, foot: Vector2, height: float, t: float, phase: float, lord_colour: Color, dim := false) -> void:
	var tint := Color(0.62, 0.62, 0.66) if dim else Color.WHITE
	var sheet := RaceArt.anim(fid)
	if not sheet.is_empty():
		var w: float = height * sheet["aspect"]
		var f: Vector2 = sheet["foot"]
		var o := foot - Vector2(f.x * w, f.y * height)
		var n: int = sheet["frames"]
		var frame := int(floor(t * sheet["fps"] + phase * 5.3)) % n
		if frame < 0:
			frame += n
		var cell: Vector2 = sheet["cell"]
		var src := Rect2(Vector2(frame % int(sheet["columns"]), frame / int(sheet["columns"])) * cell, cell)
		ci.draw_texture_rect_region(sheet["tex"], Rect2(o, Vector2(w, height)), src, tint)
		var k := o + Vector2(f.x * w + w * 0.03, height * 0.17)
		draw_pole_flag(ci, k, w * 0.4, height * 0.05, lord_colour, "", t * 1.3, phase + 1.0, true, dim, false)
		return
	var tex := RaceArt.banner(fid)
	if tex == null:
		return
	var w := height * 0.8
	var origin := foot - Vector2(RaceArt.BANNER_FOOT.x * w, RaceArt.BANNER_FOOT.y * height)
	var strips := 12
	var pole_u := RaceArt.BANNER_POLE_U
	var pt := func(u: float, v: float) -> Vector2:
		var amt := clampf((u - pole_u) / (1.0 - pole_u), 0.0, 1.0)
		var a := u * 6.5 - t * 4.2 + phase
		var dy := sin(a) * height * 0.032 * amt
		var dx := -(1.0 - cos(a * 0.5)) * w * 0.015 * amt
		return origin + Vector2(u * w + dx, v * height + dy)
	for i in strips:
		var u0 := float(i) / strips
		var u1 := float(i + 1) / strips
		var amt := clampf(((u0 + u1) * 0.5 - pole_u) / (1.0 - pole_u), 0.0, 1.0)
		var shade := 1.0 + 0.13 * cos((u0 + u1) * 3.25 - t * 4.2 + phase) * amt
		var col := Color(tint.r * shade, tint.g * shade, tint.b * shade, 1.0)
		var pts := PackedVector2Array([pt.call(u0, 0.0), pt.call(u1, 0.0), pt.call(u1, 1.0), pt.call(u0, 1.0)])
		var uvs := PackedVector2Array([Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1), Vector2(u0, 1)])
		ci.draw_polygon(pts, PackedColorArray([col, col, col, col]), uvs, tex)
	# Lord's streamer just below the finial.
	var knot := origin + Vector2(RaceArt.BANNER_FOOT.x * w + w * 0.02, height * 0.16)
	draw_pole_flag(ci, knot, w * 0.42, height * 0.055, lord_colour, "", t * 1.3, phase + 1.0, true, dim, false)
