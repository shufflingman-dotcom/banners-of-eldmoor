class_name HeroOverlay
extends Node2D
## Marks provinces where a hero stands: a gold star with the hero's level,
## ringed in the owner's colour. Sits above the main map overlay.

var view: MapView


func _ready() -> void:
	z_index = 10  # above the map labels (levels 3-8, see MapOverlay)


func _process(_d: float) -> void:
	queue_redraw()


func _draw() -> void:
	if view == null or view.camera == null:
		return
	var font := ThemeDB.fallback_font
	var s := clampf(1.0 / view.camera.zoom.x, 0.7, 2.2)
	var pulse := 1.0 + 0.08 * sin(Time.get_ticks_msec() / 260.0)
	for h in Game.heroes:
		if not h["alive"] or h["prov"] < 0:
			continue
		var c: Vector2 = Game.provinces[h["prov"]]["center"] + Vector2(-26, -10) * s
		var col: Color = Game.lords[h["lord"]]["color"]
		draw_circle(c, 11 * s * pulse, Color(0.12, 0.08, 0.05, 0.85))
		draw_arc(c, 11 * s * pulse, 0, TAU, 24, col, 2.5 * s)
		var tok := Heroes.art(h["key"], true)
		if tok != null:
			# Ollie's painted round token replaces the star once it exists.
			var r := 10.0 * s * pulse
			draw_texture_rect(tok, Rect2(c - Vector2(r, r), Vector2(r, r) * 2), false)
			draw_arc(c, r, 0, TAU, 24, col, 2.5 * s)
		else:
			_star(c, s)
		var fs := int(11 * s)
		draw_string_outline(font, c + Vector2(7, 12) * s, str(h["level"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0, 0, 0, 0.9))
		draw_string(font, c + Vector2(7, 12) * s, str(h["level"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.95, 0.75))


func _star(c: Vector2, s: float) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var r := (8.0 if i % 2 == 0 else 3.6) * s
		var a := -PI / 2 + i * PI / 5
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(pts, Color(1, 0.84, 0.25))
