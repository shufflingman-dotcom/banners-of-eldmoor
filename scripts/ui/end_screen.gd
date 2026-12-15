class_name EndScreen
extends Control
## The end of a game: Victory or Defeat, the player's record (battles, lands, the fallen),
## a chart of how much land every lord held year by year, and the final standings.
## Full screen, so the map underneath stops drawing while it is up (see GameScreen).
## "View Map" hides it to look at the final map; the Results button brings it back.

var gs  # GameScreen
var _panel_root: Control
var _results_btn: Button


## The lord whose record is shown: the winner if a person won, else the first person.
static func focus_lord() -> int:
	if Game.winner >= 0 and not Game.is_ai(Game.winner):
		return Game.winner
	for l in Game.lords:
		if not l["ai"]:
			return l["id"]
	return maxi(Game.winner, 0)


static func player_won() -> bool:
	return Game.winner >= 0 and not Game.is_ai(Game.winner)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_root = Control.new()
	_panel_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel_root)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.05, 0.03, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel_root.add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 6)
	_panel_root.add_child(margin)
	var panel := PanelContainer.new()
	var sb: StyleBoxFlat = get_theme_stylebox("panel", "PanelContainer").duplicate()
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", sb)
	margin.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	_build_header(v)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)
	_build_record(body)
	_build_chart(body)
	_build_standings(body)
	_build_buttons(v)
	# Brought back after "View Map".
	_results_btn = UIKit.button("Results", show_results, 150, 56)
	_results_btn.name = "ResultsButton"
	_results_btn.anchor_left = 1.0
	_results_btn.anchor_right = 1.0
	_results_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_results_btn.offset_right = -10
	_results_btn.offset_top = 10
	_results_btn.visible = false
	add_child(_results_btn)


func _narrow() -> bool:
	return get_viewport_rect().size.x < 1100.0


# ------------------------------------------------------------ parts

func _build_header(v: VBoxContainer) -> void:
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 14)
	v.add_child(head)
	var won := player_won()
	if Game.winner >= 0:
		var w: Dictionary = Game.lords[Game.winner]
		var b := Banner.new(w["color"], Data.faction(w["faction"])["emblem"], 56 if _narrow() else 72)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(b)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	head.add_child(tv)
	var title := UIKit.label("Victory!" if won else "Defeat", 34 if _narrow() else 42, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	title.name = "Title"
	tv.add_child(title)
	var line := ""
	if Game.winner >= 0:
		var w: Dictionary = Game.lords[Game.winner]
		line = "%s of %s rules Eldmoor. %s." % [w["name"], w["house"], Game.season_name()]
	else:
		line = "Every human lord has fallen. %s." % Game.season_name()
	var sub := UIKit.label(line, 17, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size.x = 420
	tv.add_child(sub)


func _heading(parent: Control, text: String) -> void:
	parent.add_child(UIKit.label(text, 22, UIKit.ACCENT))


## The player's own record as a grid of big number tiles.
func _build_record(body: VBoxContainer) -> void:
	var id := focus_lord()
	var l: Dictionary = Game.lords[id]
	var st := Game.stats(id)
	_heading(body, "The reign of %s of %s" % [l["name"], l["house"]])
	var tiles := [
		["Years of war", str(Game.year)],
		["Battles won", UIKit.num(st["battles_won"])],
		["Battles lost", UIKit.num(st["battles_lost"])],
		["Lands taken", UIKit.num(st["lands_taken"])],
		["Lands lost", UIKit.num(st["lands_lost"])],
		["Most lands held", UIKit.num(st["peak_lands"])],
		["Foes slain", UIKit.short_num(st["slain"])],
		["Men fallen", UIKit.short_num(st["fallen"])],
		["Soldiers raised", UIKit.short_num(st["hired"])],
		["Castles built", UIKit.num(st["castles"])],
		["Gold gathered", UIKit.short_num(st["gold_earned"])],
		["Lands at the end", UIKit.num(Game.province_count(id))],
	]
	var grid := GridContainer.new()
	grid.name = "Record"
	grid.columns = 4 if _narrow() else 6
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	body.add_child(grid)
	for t in tiles:
		grid.add_child(_tile(t[0], t[1]))


func _tile(name_text: String, value: String) -> Control:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = UIKit.PARCHMENT_DARK
	sb.border_color = UIKit.WOOD
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	v.add_child(UIKit.label(value, 26, UIKit.INK, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UIKit.label(name_text, 14, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER))
	return p


func _build_chart(body: VBoxContainer) -> void:
	_heading(body, "Lands held, year by year")
	var c := LandChart.new()
	c.name = "LandChart"
	c.custom_minimum_size = Vector2(0, 170 if _narrow() else 220)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(c)


## Every lord, the winner first, then by land held.
func _build_standings(body: VBoxContainer) -> void:
	_heading(body, "Final standings")
	var order: Array = Game.lords.duplicate()
	order.sort_custom(func(a, b):
		if a["id"] == Game.winner:
			return true
		if b["id"] == Game.winner:
			return false
		var la := Game.province_count(a["id"])
		var lb := Game.province_count(b["id"])
		if la != lb:
			return la > lb
		return Game.stats(a["id"])["peak_lands"] > Game.stats(b["id"])["peak_lands"])
	var grid := GridContainer.new()
	grid.name = "Standings"
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 4)
	body.add_child(grid)
	for h in ["Lord", "Lands", "Most", "Battles won / lost", "Foes slain", "Men fallen"]:
		grid.add_child(UIKit.label(h, 15, UIKit.WOOD))
	var me := focus_lord()
	for l in order:
		var st := Game.stats(l["id"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var b := Banner.new(l["color"], Data.faction(l["faction"])["emblem"], 28)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
		var who := "%s of %s" % [l["name"], l["house"]]
		if l["id"] == me:
			who += " (you)"
		elif not l["alive"]:
			who += " (fallen)"
		var ink := UIKit.ACCENT if l["id"] == Game.winner else UIKit.INK
		row.add_child(UIKit.label(who, 17, ink))
		grid.add_child(row)
		grid.add_child(UIKit.label(str(Game.province_count(l["id"])), 17, ink))
		grid.add_child(UIKit.label(str(st["peak_lands"]), 17, ink))
		grid.add_child(UIKit.label("%d / %d" % [st["battles_won"], st["battles_lost"]], 17, ink))
		grid.add_child(UIKit.label(UIKit.short_num(st["slain"]), 17, ink))
		grid.add_child(UIKit.label(UIKit.short_num(st["fallen"]), 17, ink))


func _build_buttons(v: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	row.add_child(UIKit.button("View Map", view_map, 150))
	var ng := UIKit.button("New Game", func(): gs.main.show_setup(), 170)
	ng.name = "NewGameButton"
	row.add_child(ng)
	var tb := UIKit.button("Title Screen", func(): gs.main.show_title(), 190)
	tb.name = "TitleButton"
	row.add_child(tb)


# ------------------------------------------------------------ map peek

## Hide the results to look over the final map (pan and zoom work).
func view_map() -> void:
	_panel_root.visible = false
	_results_btn.visible = true
	if gs:
		gs.map_view.input_enabled = true


func show_results() -> void:
	_panel_root.visible = true
	_results_btn.visible = false
	if gs:
		gs.map_view.input_enabled = false


## True while the results cover the whole screen (the map need not draw).
func covers_map() -> bool:
	return _panel_root.visible


## A line per lord: lands held at the start of each year and at the end.
class LandChart:
	extends Control

	func _draw() -> void:
		var font := UIKit.ui_font()
		var r := Rect2(Vector2(40, 8), size - Vector2(52, 30))
		if r.size.x < 20 or r.size.y < 20:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(UIKit.PARCHMENT_DARK, 0.45))
		var most := 1
		var years := 1
		for l in Game.lords:
			var h: Array = Game.stats(l["id"])["history"]
			years = maxi(years, h.size())
			for n in h:
				most = maxi(most, int(n))
		# Grid lines and labels.
		var step := maxi(1, int(ceil(most / 4.0)))
		var y := 0
		while y <= most:
			var py := r.end.y - r.size.y * y / float(most)
			draw_line(Vector2(r.position.x, py), Vector2(r.end.x, py), Color(UIKit.WOOD, 0.25), 1.0)
			draw_string(font, Vector2(4, py + 5), str(y), HORIZONTAL_ALIGNMENT_LEFT, 34, 13, UIKit.WOOD)
			y += step
		draw_line(r.position + Vector2(0, r.size.y), r.end, UIKit.WOOD, 2.0)
		draw_string(font, Vector2(r.position.x, size.y - 4), "Year 1", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIKit.WOOD)
		draw_string(font, Vector2(r.end.x - 80, size.y - 4), "Year %d" % Game.year, HORIZONTAL_ALIGNMENT_RIGHT, 80, 13, UIKit.WOOD)
		var x_of := func(i: int) -> float:
			return r.position.x + (r.size.x * i / float(years - 1) if years > 1 else r.size.x * 0.5)
		# The winner last, so their line is on top.
		var order: Array = Game.lords.duplicate()
		order.sort_custom(func(a, b): return a["id"] != Game.winner and b["id"] == Game.winner)
		for l in order:
			var h: Array = Game.stats(l["id"])["history"]
			if h.is_empty():
				continue
			var pts := PackedVector2Array()
			for i in h.size():
				pts.append(Vector2(x_of.call(i), r.end.y - r.size.y * int(h[i]) / float(most)))
			var w := 4.0 if l["id"] == Game.winner else 2.5
			var col: Color = l["color"]
			if pts.size() > 1:
				draw_polyline(pts, Color(0, 0, 0, 0.35), w + 2.0, true)
				draw_polyline(pts, col, w, true)
			draw_circle(pts[pts.size() - 1], w + 1.5, col)
