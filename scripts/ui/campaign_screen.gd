class_name CampaignScreen
extends Control
## Chapter select for the story campaign, plus each chapter's briefing.

var main
var modal_layer: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := TextureRect.new()
	bg.texture = load("res://assets/map/terrain.png")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.modulate = Color(0.55, 0.5, 0.45)
	add_child(bg)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(640, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	panel.add_child(v)
	v.add_child(UIKit.title_row(Campaign.data()["title"], UIKit.back_button(func(): main.show_title()), 36))
	var blurb := UIKit.label(Campaign.data()["blurb"], 16, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.custom_minimum_size = Vector2(600, 0)
	v.add_child(blurb)
	var prog := Campaign.progress()
	for i in Campaign.chapters().size():
		var ch := Campaign.chapter(i)
		var open: bool = i < prog["unlocked"]
		var done: bool = i < prog["unlocked"] - 1 or (i == Campaign.chapters().size() - 1 and prog.get("finished", false))
		var row := HBoxContainer.new()
		v.add_child(row)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		col.add_child(UIKit.label(ch["title"] + ("  ✓" if done else ""), 22, UIKit.INK if open else Color(0.45, 0.4, 0.35)))
		var ot := UIKit.label(ch["objective_text"] if open else "Locked: win the chapter before to continue the story.", 14, UIKit.WOOD)
		ot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ot.custom_minimum_size = Vector2(420, 0)
		col.add_child(ot)
		var b := UIKit.button("Replay" if done else "Play", func(): _open_chapter(i), 120, 52)
		b.disabled = not open
		row.add_child(b)
	var heroes: Dictionary = prog["heroes"]
	if not heroes.is_empty():
		var parts := []
		for k in heroes:
			parts.append("%s (Lvl %d)" % [Heroes.def(k)["name"], int(heroes[k]["level"])])
		var hl := UIKit.label("Your heroes: " + ", ".join(parts), 15, UIKit.ACCENT)
		hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hl.custom_minimum_size = Vector2(600, 0)
		v.add_child(hl)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(btns)
	btns.add_child(UIKit.button("Back", func(): main.show_title(), 160))
	if prog["unlocked"] > 1 or not heroes.is_empty():
		btns.add_child(UIKit.button("Restart Story", _confirm_reset, 200))
	modal_layer = Control.new()
	modal_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(modal_layer)


## Chapter I opens with the campaign's intro film (tap to skip), then its briefing.
func _open_chapter(i: int) -> void:
	if i == 0 and Cutscene.available(Cutscene.CAMPAIGN_INTRO):
		Cutscene.play(modal_layer, Cutscene.CAMPAIGN_INTRO, _briefing.bind(i))
	else:
		_briefing(i)


func _briefing(i: int) -> void:
	var ch := Campaign.chapter(i)
	var m := UIKit.modal(modal_layer, ch["title"], Vector2(680, 0))
	var v: VBoxContainer = m[1]
	var pl: Dictionary = ch["player"]
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(hb)
	hb.add_child(Banner.new(Data.LORD_COLORS[0], Data.faction(pl["faction"])["emblem"], 52))
	for j in ch["rivals"].size():
		hb.add_child(Banner.new(Data.LORD_COLORS[j + 1], Data.faction(ch["rivals"][j]["faction"])["emblem"], 40))
	var story := UIKit.label(ch["intro"], 17, UIKit.INK)
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story.custom_minimum_size = Vector2(640, 0)
	v.add_child(story)
	var foes := []
	for r in ch["rivals"]:
		foes.append("%s of %s (%s)" % [r["name"], r["house"], Data.faction(r["faction"])["name"]])
	var fl := UIKit.label("Enemies: " + ", ".join(foes), 15, UIKit.WOOD)
	fl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fl.custom_minimum_size = Vector2(640, 0)
	v.add_child(fl)
	v.add_child(UIKit.label("Goal: " + ch["objective_text"], 18, UIKit.ACCENT))
	v.get_child(v.get_child_count() - 1).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(btns)
	btns.add_child(UIKit.button("Ride Out!", func():
		Campaign.start(i)
		main.start_game(), 200))


func _confirm_reset() -> void:
	var m := UIKit.modal(modal_layer, "Restart the story?", Vector2(480, 0))
	var v: VBoxContainer = m[1]
	var l := UIKit.label("This locks every chapter after the first and resets your heroes' experience.", 16, UIKit.WOOD)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(440, 0)
	v.add_child(l)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(btns)
	btns.add_child(UIKit.button("Cancel", func(): m[0].queue_free(), 140))
	btns.add_child(UIKit.button("Restart", func():
		Campaign.reset_progress()
		main.show_campaign(), 140))
