class_name Sidebar
extends Control
## The in-game lord sidebar, built from the parchment art kit and themed per race:
## crest, house title, realm stats and the four main buttons.

signal castle_pressed
signal realm_pressed
signal heroes_pressed
signal menu_pressed
signal end_turn_pressed

const WIDTH := 240.0
const INK := Color("#2a1f24")

var fid := ""
var panel: NinePatchRect
var crest: TextureRect
var watermark: TextureRect
var title: Label
var subtitle: Label
var lord_line: Label
var goal_lbl: Label  # campaign objective, empty outside the campaign
var stat_values := {}
var stat_labels := {}
var buttons: Array[Button] = []
var end_btn: Button
var dividers: Array = []
var _t := 0.0


func _ready() -> void:
	anchor_bottom = 1.0
	offset_right = WIDTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	panel = NinePatchRect.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.patch_margin_left = 48
	panel.patch_margin_right = 48
	panel.patch_margin_top = 90
	panel.patch_margin_bottom = 90
	add_child(panel)
	var m := MarginContainer.new()
	margins = m
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 24)
	m.add_theme_constant_override("margin_right", 24)
	m.add_theme_constant_override("margin_top", 20)
	m.add_theme_constant_override("margin_bottom", 22)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	m.add_child(v)
	crest = TextureRect.new()
	crest.custom_minimum_size = Vector2(110, 110)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(crest)
	title = _label("", 17, true)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(title)
	subtitle = _label("", 13, false)
	v.add_child(subtitle)
	lord_line = _label("", 12, false)
	v.add_child(lord_line)
	v.add_child(_divider())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("v_separation", 2)
	v.add_child(grid)
	for key in ["Gold", "Season", "Provinces", "Warband"]:
		var l := _label(key, 15, false, HORIZONTAL_ALIGNMENT_LEFT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var val := _label("", 15, true, HORIZONTAL_ALIGNMENT_RIGHT)
		grid.add_child(l)
		grid.add_child(val)
		stat_labels[key] = l
		stat_values[key] = val
	goal_lbl = _label("", 12, true)
	goal_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goal_lbl.add_theme_color_override("font_color", Color("#7a1c14"))
	v.add_child(goal_lbl)
	var mid := Control.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.clip_contents = true
	v.add_child(mid)
	watermark = TextureRect.new()
	watermark.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	watermark.custom_minimum_size = Vector2(96, 96)
	watermark.offset_left = -48
	watermark.offset_top = -48
	watermark.offset_right = 48
	watermark.offset_bottom = 48
	watermark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	watermark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	watermark.modulate = Color(0.45, 0.32, 0.2, 0.14)
	mid.add_child(watermark)
	v.add_child(_divider())
	for entry in [["My Castle", castle_pressed], ["Heroes", heroes_pressed], ["Realm", realm_pressed], ["Menu", menu_pressed], ["End Turn", end_turn_pressed]]:
		var b := Button.new()
		b.text = entry[0]
		# 46 px fits five buttons on desktop; phones need 48+ to reach 44 pt.
		b.custom_minimum_size = Vector2(0, 50 if Settings.is_touch_device() else 46)
		b.add_theme_font_override("font", RaceArt.serif(true))
		b.add_theme_font_size_override("font_size", 18)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, Color("#f3e6d0"))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var sig: Signal = entry[1]
		b.pressed.connect(func(): sig.emit())
		v.add_child(b)
		buttons.append(b)
	end_btn = buttons[buttons.size() - 1]


func _label(text: String, size: int, bold: bool, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_override("font", RaceArt.serif(bold))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", INK)
	return l


func _divider() -> Control:
	var d := Control.new()
	d.custom_minimum_size = Vector2(0, 14)
	d.draw.connect(func():
		var w := d.size.x
		var y := d.size.y * 0.5
		var col: Color = RaceArt.TRIM.get(fid, Color("#5a3a66"))
		d.draw_line(Vector2(4, y), Vector2(w * 0.5 - 9, y), Color(col, 0.7), 1.0)
		d.draw_line(Vector2(w * 0.5 + 9, y), Vector2(w - 4, y), Color(col, 0.7), 1.0)
		d.draw_colored_polygon(PackedVector2Array([Vector2(w * 0.5, y - 5), Vector2(w * 0.5 + 5, y), Vector2(w * 0.5, y + 5), Vector2(w * 0.5 - 5, y)]), col))
	dividers.append(d)
	return d


## On short screens (phones at a touch-friendly UI size) drop the decorative
## parts so the stats and all four buttons still fit.
var _fit_h := -1.0
var margins: MarginContainer

func _fit_height() -> void:
	var h := get_parent_area_size().y
	if is_equal_approx(h, _fit_h):
		return
	_fit_h = h
	var compact := h < 640.0
	crest.visible = not compact
	subtitle.visible = not compact
	lord_line.visible = h >= 520.0
	watermark.get_parent().visible = not compact
	title.visible = h >= 430.0
	# Phones in landscape: also drop the dividers and tighten the frame so the
	# stats and all five full-size buttons fit.
	var tight := h < 470.0
	for d in dividers:
		d.visible = not tight
	margins.add_theme_constant_override("margin_top", 12 if tight else 20)
	margins.add_theme_constant_override("margin_bottom", 12 if tight else 22)


func _process(delta: float) -> void:
	_t += delta
	_fit_height()
	# The crest sways gently, like a hanging shield.
	if crest.size.x > 0:
		crest.pivot_offset = Vector2(crest.size.x * 0.5, 0)
		crest.rotation = sin(_t * 1.2) * 0.035
		var br := 1.0 + sin(_t * 0.8) * 0.012
		crest.scale = Vector2(br, br)


## Applies a race theme and the lord's current figures.
func show_lord(l: Dictionary) -> void:
	var f: String = l["faction"]
	if f != fid:
		fid = f
		panel.texture = RaceArt.panel(f)
		crest.texture = RaceArt.crest(f)
		watermark.texture = RaceArt.crest(f)
		for i in buttons.size():
			var b := buttons[i]
			var et := i == buttons.size() - 1
			b.add_theme_stylebox_override("normal", RaceArt.button_style(f, "normal", et))
			b.add_theme_stylebox_override("hover", RaceArt.button_style(f, "hover", et))
			b.add_theme_stylebox_override("pressed", RaceArt.button_style(f, "pressed", et))
			b.add_theme_stylebox_override("disabled", RaceArt.button_style(f, "pressed", et))
		var trim: Color = RaceArt.TRIM.get(f, INK)
		subtitle.add_theme_color_override("font_color", trim)
		lord_line.add_theme_color_override("font_color", trim.darkened(0.2))
		for d in dividers:
			d.queue_redraw()
	title.text = ("The House of %s" % l["house"]).to_upper()
	subtitle.text = RaceArt.SUBTITLE.get(f, Data.faction(f)["name"])
	lord_line.text = "Lord %s" % l["name"]
	stat_values["Gold"].text = UIKit.num(l["gold"])
	stat_values["Season"].text = ("❄ " if Game.is_winter() else "") + "%s, Yr %d" % [Data.SEASONS[Game.season], Game.year]
	stat_values["Provinces"].text = "%02d" % Game.province_count(l["id"])
	stat_values["Warband"].text = UIKit.num(Game.lord_men(l["id"]))
	goal_lbl.text = Campaign.objective_text()
	goal_lbl.visible = goal_lbl.text != ""
