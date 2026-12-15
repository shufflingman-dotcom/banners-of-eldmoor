class_name SetupScreen
extends Control
## Pick up to six lords: name, house, race and who controls them.

const CONTROL_NAMES := ["Human", "Computer", "Off"]

var main
var slots: Array = []  # Array of Dictionary with widget refs and values
var difficulty := 1
var victory := "normal"  # see Game.VICTORY_MODES
var diff_btn: Button
var victory_btn: Button
var victory_lbl: Label
var start_btn: Button
var warn: Label
var diff_info: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Ollie's painted world from the title screen, darkened so the cards stand out.
	var world: Texture2D = load("res://assets/ui/title/world.webp") if ResourceLoader.exists("res://assets/ui/title/world.webp") else null
	if world:
		var art := TextureRect.new()
		art.texture = world
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(art)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.045, 0.025, 0.62) if world else Color(0.17, 0.12, 0.08)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	scroll.add_child(margin)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(v)
	var head := UIKit.title_row("Choose the Lords of Eldmoor", UIKit.back_button(func(): main.show_title()), 32)
	var title := head.get_child(1) as Label
	title.add_theme_color_override("font_color", UIKit.CREAM)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.add_theme_constant_override("shadow_outline_size", 6)
	v.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(grid)
	# Three cards across when they fit, else two (small phones), else one.
	var fit_cols := func():
		var w := size.x if size.x > 0 else get_viewport_rect().size.x
		grid.columns = clampi(int((w - 32.0) / 245.0), 1, 3)
	resized.connect(fit_cols)
	fit_cols.call_deferred()
	var factions := Data.FACTION_ORDER.duplicate()
	for i in 6:
		var s := {
			"name": Data.DEFAULT_LORD_NAMES[i], "house": Data.DEFAULT_HOUSES[i],
			"faction": factions[i % factions.size()], "control": 0 if i == 0 else (1 if i < 4 else 2),
			"color": Data.LORD_COLORS[i],
		}
		grid.add_child(_make_slot(s))
		slots.append(s)
	# How to win: quick (half the map), normal (two thirds) or total conquest.
	var vrow := HBoxContainer.new()
	vrow.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(vrow)
	victory_btn = UIKit.button("", _cycle_victory, 280)
	vrow.add_child(victory_btn)
	victory_lbl = UIKit.label("", 17, UIKit.PARCHMENT)
	victory_lbl.custom_minimum_size = Vector2(260, 0)
	victory_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vrow.add_child(victory_lbl)
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(bottom)
	bottom.add_child(UIKit.button("Back", func(): main.show_title(), 140))
	diff_btn = UIKit.button("", _cycle_diff, 240)
	bottom.add_child(diff_btn)
	start_btn = UIKit.button("Begin Conquest", _start, 240)
	bottom.add_child(start_btn)
	diff_info = UIKit.label("", 16, UIKit.PARCHMENT, HORIZONTAL_ALIGNMENT_CENTER)
	diff_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(diff_info)
	warn = UIKit.label("", 18, Color(1, 0.6, 0.5), HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(warn)
	_refresh()


func _make_slot(s: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	panel.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var banner := Banner.new(s["color"], Data.faction(s["faction"])["emblem"], 48)
	top.add_child(banner)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(names)
	var name_edit := LineEdit.new()
	name_edit.text = s["name"]
	name_edit.max_length = 14
	name_edit.custom_minimum_size = Vector2(0, 48)
	name_edit.text_changed.connect(func(t): s["name"] = t)
	names.add_child(name_edit)
	var house_edit := LineEdit.new()
	house_edit.text = s["house"]
	house_edit.max_length = 14
	house_edit.custom_minimum_size = Vector2(0, 48)
	house_edit.text_changed.connect(func(t): s["house"] = t)
	names.add_child(house_edit)
	var fbtn := UIKit.button("", func(): _cycle_faction(s), 0, 48)
	v.add_child(fbtn)
	var blurb := UIKit.label("", 14)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.custom_minimum_size = Vector2(0, 40)
	v.add_child(blurb)
	var cbtn := UIKit.button("", func(): _cycle_control(s), 0, 48)
	v.add_child(cbtn)
	s["w_banner"] = banner
	s["w_faction"] = fbtn
	s["w_blurb"] = blurb
	s["w_control"] = cbtn
	s["w_panel"] = panel
	return panel


func _cycle_faction(s: Dictionary) -> void:
	var i := Data.FACTION_ORDER.find(s["faction"])
	s["faction"] = Data.FACTION_ORDER[(i + 1) % Data.FACTION_ORDER.size()]
	_refresh()


func _cycle_control(s: Dictionary) -> void:
	s["control"] = (s["control"] + 1) % 3
	_refresh()


func _cycle_diff() -> void:
	difficulty = (difficulty + 1) % 3
	_refresh()


func _cycle_victory() -> void:
	var i := Game.VICTORY_MODES.find(victory)
	victory = Game.VICTORY_MODES[(i + 1) % Game.VICTORY_MODES.size()]
	_refresh()


func _refresh() -> void:
	var active := 0
	var humans := 0
	for s in slots:
		var f := Data.faction(s["faction"])
		s["w_banner"].emblem = f["emblem"]
		s["w_faction"].text = f["name"]
		_race_style(s["w_faction"], s["faction"])
		s["w_blurb"].text = f["blurb"]
		s["w_control"].text = CONTROL_NAMES[s["control"]]
		s["w_panel"].modulate = Color(1, 1, 1, 0.45) if s["control"] == 2 else Color.WHITE
		if s["control"] != 2:
			active += 1
		if s["control"] == 0:
			humans += 1
	diff_btn.text = "Difficulty: " + Data.DIFFICULTY[difficulty]
	diff_info.text = Data.DIFFICULTY_INFO[difficulty]
	victory_btn.text = "Victory: " + Game.VICTORY_NAMES[victory]
	victory_lbl.text = Game.VICTORY_INFO[victory]
	start_btn.disabled = active < 2 or humans < 1
	warn.text = "" if not start_btn.disabled else "You need at least two lords and one human player."


## The race button wears that race's own painted sidebar button, so each
## card shows its colours at a glance.
func _race_style(b: Button, fid: String) -> void:
	if RaceArt.button_style(fid, "normal").texture == null:
		return
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, RaceArt.button_style(fid, st))
	b.add_theme_stylebox_override("hover_pressed", RaceArt.button_style(fid, "pressed"))


func _start() -> void:
	var cfg := []
	for s in slots:
		if s["control"] == 2:
			continue
		cfg.append({
			"name": s["name"].strip_edges() if s["name"].strip_edges() != "" else "Nameless",
			"house": s["house"].strip_edges() if s["house"].strip_edges() != "" else "the Wilds",
			"faction": s["faction"], "ai": s["control"] == 1, "color": s["color"],
		})
	Game.new_game(cfg, difficulty, {"victory": victory})
	main.start_game()
