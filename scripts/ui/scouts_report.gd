class_name ScoutsReport
## The Scouts' Report page: who leads in land, army and each kind of goods, with
## arrows for what changed since last turn. Shown as the first step of the turn
## guide and from the Realm page (open()). Numbers come from Scouts (scripts/scouts.gd).

const UP := Color("#2f6b2a")
const DOWN := Color(0.62, 0.12, 0.10)
const LEAD_BG := Color(0.96, 0.86, 0.55, 0.85)
const CARD_BG := Color(0.97, 0.92, 0.80, 0.75)


## Opens the report as a dialog (from the Realm page or a key).
static func open(gs) -> Control:
	var m: Array = UIKit.modal(gs.modal_layer, "Scouts' Report", Vector2(900, 0))
	fill(m[1], gs)
	var close := UIKit.button("Close", func(): m[0].queue_free(), 180, 52)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	m[1].add_child(close)
	return m[0]


## Fills `v` with the report for the lord whose turn it is.
static func fill(v: VBoxContainer, gs) -> void:
	var me: int = Game.current
	var rep := Scouts.report(me)
	var narrow: bool = gs.get_viewport_rect().size.x < 1100.0
	var intro := UIKit.label("Your scouts ride out each season. Here is who is ahead, %s." % Game.season_name(), 16, UIKit.WOOD)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(intro)

	# Who leads each category: one card each.
	var grid := GridContainer.new()
	grid.name = "ScoutLeaders"
	grid.columns = 2 if narrow else 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(grid)
	for c in Scouts.CATS:
		grid.add_child(_leader_card(c, rep, me))

	# Everyone, every number: a table that pans sideways on small screens.
	v.add_child(UIKit.label("Every lord, side by side", 20, UIKit.ACCENT))
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	var table := _table(rep, me)
	scroll.add_child(table)
	# As tall as the table; ScrollContainer gives no height by itself.
	var fit := func():
		if is_instance_valid(scroll) and is_instance_valid(table):
			var hbar: float = scroll.get_h_scroll_bar().get_combined_minimum_size().y + 4 if table.get_combined_minimum_size().x > scroll.size.x else 0.0
			scroll.custom_minimum_size.y = table.get_combined_minimum_size().y + hbar
	table.minimum_size_changed.connect(fit)
	scroll.resized.connect(fit)
	fit.call_deferred()

	var key := "▲ ▼ changed since last turn.  ~ is your scouts' guess: rivals hide their true numbers behind the mist and their walls, so army and goods are rounded. Land is always exact. Allies share their true numbers."
	if rep["prev"].is_empty():
		key = "Arrows showing what changed appear from next turn.  ~ is your scouts' guess: rivals hide their true numbers behind the mist and their walls, so army and goods are rounded. Land is always exact. Allies share their true numbers."
	var foot := UIKit.label(key, 14, UIKit.WOOD)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.custom_minimum_size.x = 300
	v.add_child(foot)
	v.add_child(UIKit.spacer(10))


static func _box(bg: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(UIKit.WOOD, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


static func _lord_name(lid: int, me: int) -> String:
	return "You" if lid == me else "%s of %s" % [Game.lords[lid]["name"], Game.lords[lid]["house"]]


static func _value_text(me: int, lid: int, key: String, value: int) -> String:
	var n := Scouts.shown(me, lid, key, value)
	return ("" if key == "lands" or Scouts.exact(me, lid) else "~") + UIKit.num(n)


static func _ordinal(n: int) -> String:
	var suf := "th"
	if n % 100 < 11 or n % 100 > 13:
		suf = ["th", "st", "nd", "rd", "th", "th", "th", "th", "th", "th"][n % 10]
	return "%d%s" % [n, suf]


static func _arrow(d: int) -> Label:
	var a := UIKit.label("▲" if d > 0 else ("▼" if d < 0 else ""), 14, UP if d > 0 else DOWN)
	a.custom_minimum_size.x = 14
	return a


static func _leader_card(c: Dictionary, rep: Dictionary, me: int) -> PanelContainer:
	var k: String = c["key"]
	var lead: Array = rep["leaders"][k]
	var you_lead: bool = me in lead
	var card := PanelContainer.new()
	card.name = "Lead_" + k
	card.add_theme_stylebox_override("panel", _box(LEAD_BG if you_lead else CARD_BG))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 0)
	card.add_child(cv)
	cv.add_child(UIKit.label(c["most"], 15, UIKit.WOOD))
	if lead.is_empty():
		cv.add_child(UIKit.label("Nobody yet", 18, UIKit.INK))
		return card
	var lid: int = lead[0]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	cv.add_child(row)
	var l: Dictionary = Game.lords[lid]
	row.add_child(Banner.new(l["color"], Data.faction(l["faction"])["emblem"], 22))
	var who := _lord_name(lid, me) + (" + %d more" % (lead.size() - 1) if lead.size() > 1 else "")
	if lead.size() > 1 and lead.size() == rep["all"].size():
		who = "All tied"
	var nl := UIKit.label("★ " + who, 17, UIKit.ACCENT if you_lead else UIKit.INK)
	nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nl.clip_text = true
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nl.custom_minimum_size.x = 90
	row.add_child(nl)
	var vrow := HBoxContainer.new()
	vrow.add_theme_constant_override("separation", 2)
	cv.add_child(vrow)
	vrow.add_child(UIKit.label("%s %s" % [_value_text(me, lid, k, rep["all"][lid][k]), c["unit"]], 16, UIKit.INK))
	vrow.add_child(_arrow(Scouts.change(me, rep, lid, k)))
	if rep["all"].has(me):
		var r := Scouts.rank(rep["all"], me, k)
		var txt := "You: %s of %d" % [_ordinal(r), rep["all"].size()]
		if you_lead:
			txt = "You share the lead" if lead.size() > 1 else "You lead!"
		cv.add_child(UIKit.label(txt, 14, UIKit.ACCENT if you_lead else UIKit.WOOD))
	return card


static func _table(rep: Dictionary, me: int) -> GridContainer:
	var t := GridContainer.new()
	t.name = "ScoutTable"
	t.columns = 2 + Scouts.CATS.size()
	t.add_theme_constant_override("h_separation", 4)
	t.add_theme_constant_override("v_separation", 3)
	t.add_child(Control.new())
	t.add_child(UIKit.label("Lord", 15, UIKit.WOOD))
	for c in Scouts.CATS:
		t.add_child(UIKit.label(c["name"], 15, UIKit.WOOD, HORIZONTAL_ALIGNMENT_RIGHT))
	# Most land first, then biggest army.
	var order: Array = rep["lords"].duplicate()
	var all: Dictionary = rep["all"]
	order.sort_custom(func(a, b):
		if all[a]["lands"] != all[b]["lands"]:
			return all[a]["lands"] > all[b]["lands"]
		return all[a]["men"] > all[b]["men"])
	for lid in order:
		var l: Dictionary = Game.lords[lid]
		t.add_child(Banner.new(l["color"], Data.faction(l["faction"])["emblem"], 22))
		var tag := ""
		if lid != me and Diplomacy.allied(me, lid):
			tag = " (ally)"
		var nm := UIKit.label(("You" if lid == me else l["name"]) + tag, 16, UIKit.ACCENT if lid == me else UIKit.INK)
		nm.custom_minimum_size.x = 110
		t.add_child(nm)
		for c in Scouts.CATS:
			var k: String = c["key"]
			var cell := PanelContainer.new()
			var lead: bool = lid in rep["leaders"][k]
			var sb: StyleBox = _box(LEAD_BG) if lead else StyleBoxEmpty.new()
			if not lead:
				sb.content_margin_left = 8
				sb.content_margin_right = 8
			cell.add_theme_stylebox_override("panel", sb)
			var h := HBoxContainer.new()
			h.alignment = BoxContainer.ALIGNMENT_END
			h.add_theme_constant_override("separation", 2)
			cell.add_child(h)
			var vl := UIKit.label(("★" if lead else "") + _value_text(me, lid, k, all[lid][k]), 16, UIKit.ACCENT if lead else UIKit.INK, HORIZONTAL_ALIGNMENT_RIGHT)
			h.add_child(vl)
			h.add_child(_arrow(Scouts.change(me, rep, lid, k)))
			cell.custom_minimum_size.x = 76
			t.add_child(cell)
	return t
