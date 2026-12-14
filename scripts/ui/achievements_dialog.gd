class_name AchievementsDialog
## Lists every achievement and whether this player has earned it.

static func open(parent: Node) -> void:
	var m := UIKit.modal(parent, "Achievements", Vector2(620, 0))
	var back: Control = m[0]
	var v: VBoxContainer = m[1]
	var earned := Achievements.LIST.filter(func(a): return Platform.is_unlocked(a["id"])).size()
	var sub := "%d of %d earned" % [earned, Achievements.LIST.size()]
	if Platform.steam_running:
		sub += " · synced with Steam"
	v.add_child(UIKit.label(sub, 16, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(580, clampf(parent.get_viewport().get_visible_rect().size.y - 260, 160, 440))
	v.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for a in Achievements.LIST:
		var got := Platform.is_unlocked(a["id"])
		var row := HBoxContainer.new()
		var mark := UIKit.label("★" if got else "☆", 26, UIKit.ACCENT if got else UIKit.PARCHMENT_DARK)
		mark.custom_minimum_size = Vector2(36, 0)
		row.add_child(mark)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.add_child(UIKit.label(a["name"], 19, UIKit.INK if got else UIKit.WOOD))
		var d := UIKit.label(a["desc"], 15, UIKit.WOOD)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(500, 0)
		col.add_child(d)
		row.add_child(col)
		list.add_child(row)
	v.add_child(UIKit.button("Close", func(): back.queue_free()))
