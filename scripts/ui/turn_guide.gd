class_name TurnGuide
extends Control
## The guided turn. It opens on the start-of-turn menu: four big painted choices
## (Build your army, Manage your resources, Build defences, Attack). Tapping one
## jumps to its step; Next walks them in that order, ending on End Turn. Each step
## has a strip of the player's provinces to pick from, big thumb-sized buttons,
## and Back / Next. The Scouts' Report (who leads in land, army and resources) is
## a smaller button on the menu, outside the Next walk. "Map" hides the guide for free play on the map; the Turn Menu
## button on the map brings it back.

const STEPS := [
	{"key": "menu", "title": "Your turn", "hint": ""},
	{"key": "scouts", "title": "Scouts' Report", "hint": ""},
	{"key": "hire", "title": "Build your army",
		"hint": "Pick a province, then choose how many soldiers to raise there. They cost gold, and come from that land's people.", "help": "army"},
	{"key": "resources", "title": "Manage your resources",
		"hint": "Every land makes gold, food, wood, stone and iron each season, and keeps its goods. Sell what you can spare for gold, or see your whole realm's wealth. More land means more of everything.", "help": "gold"},
	{"key": "build", "title": "Build defences",
		"hint": "Walls and castles make a land safer, richer and slow to besiege. Building one costs gold from your treasury plus wood, stone and iron stored in that land: forests cut wood, hills and mountains dig stone and iron. Anything missing can be bought from merchants. If a foe lays siege to a land, march an army in to break it.", "help": "build"},
	{"key": "march", "title": "Attack",
		"hint": "Pick an army, then tap the land you want to attack, here or on the map. Any time on your turn you can also press ⚔ Map and tap any land to attack it."},
	{"key": "end", "title": "End your turn",
		"hint": ""},
]
const BTN_H := 60
## The four big choices on the start-of-turn menu, in turn order.
const CHOICES := [
	{"key": "hire", "title": "Build your army", "desc": "Hire soldiers in your lands"},
	{"key": "resources", "title": "Manage your resources", "desc": "What your lands make, sell goods, buy materials"},
	{"key": "build", "title": "Build defences", "desc": "Raise walls and castles to keep your lands safe"},
	{"key": "march", "title": "Attack", "desc": "March an army on an enemy land and take it"},
]

var gs  # GameScreen
var step := 0
var picked := {}  # step key -> province id chosen in that step

var _title: Label
var _sub: Label
var _back_btn: Button
var _next_btn: Button
var _strip_scroll: ScrollContainer
var _strip: HBoxContainer
var _body_scroll: ScrollContainer
var _body: VBoxContainer
var _hint: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.02, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 6)
	add_child(margin)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.paint_panel(16, 14))
	margin.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)

	# Header: [Back]  title / step + gold  [Map] [Next]
	var head := HBoxContainer.new()
	v.add_child(head)
	_back_btn = UIKit.button("‹ Back", back, 110, BTN_H)
	head.add_child(_back_btn)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(tv)
	_title = UIKit.label("", 26, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	tv.add_child(_title)
	_sub = UIKit.label("", 15, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER)
	tv.add_child(_sub)
	# Leaves the guide for the map, where tapping any land offers to attack it.
	var map_btn := UIKit.button("⚔ Map", show_map, 110, BTN_H)
	map_btn.tooltip_text = "Go to the map: tap any land there to attack it"
	map_btn.name = "MapButton"
	head.add_child(map_btn)
	_next_btn = UIKit.button("Next ›", next, 130, BTN_H)
	head.add_child(_next_btn)

	# Province picker: a sideways-scrolling strip of big buttons.
	_strip_scroll = ScrollContainer.new()
	_strip_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_strip_scroll.custom_minimum_size = Vector2(0, BTN_H + 4)
	v.add_child(_strip_scroll)
	_strip = HBoxContainer.new()
	_strip_scroll.add_child(_strip)

	_body_scroll = ScrollContainer.new()
	_body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_body_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_scroll.add_child(_body)


# ------------------------------------------------------------ navigation

## The step number for a key ("menu", "scouts", "hire", "resources", "build", "march", "end").
static func step_of(key: String) -> int:
	for i in STEPS.size():
		if STEPS[i]["key"] == key:
			return i
	return 0


## Opens at a step: its index, or its key (e.g. "march").
func open(at = 0) -> void:
	if at is String:
		at = step_of(at)
	step = clampi(at, 0, STEPS.size() - 1)
	if step == 0:
		picked.clear()
	visible = true
	refresh()


func next() -> void:
	if step == STEPS.size() - 1:
		gs._request_end_turn()
		return
	var key: String = STEPS[step]["key"]
	step = step_of("hire") if key == "menu" or key == "scouts" else step + 1
	refresh()


## Back a step (the first job and the Scouts' Report go back to the menu);
## from the menu, back out to the map.
func back() -> void:
	var key: String = STEPS[step]["key"]
	if key == "hire" or key == "scouts":
		step = 0
		refresh()
	elif step > 0:
		step -= 1
		refresh()
	else:
		show_map()


## Hide the guide and play on the map, looking at the province in hand.
func show_map() -> void:
	var key: String = STEPS[step]["key"]
	var pid: int = picked.get(key, -1)
	gs.close_guide()
	if pid >= 0:
		gs.selected = pid
		gs.map_view.focus_on(pid)
		gs._dirty = true


# ------------------------------------------------------------ building the page

func refresh() -> void:
	if not visible or Game.current < 0 or Game.current >= Game.lords.size():
		return
	var s: Dictionary = STEPS[step]
	var lord: Dictionary = Game.lords[Game.current]
	_title.text = s["title"] if s["key"] != "menu" else "Your turn, Lord %s" % lord["name"]
	var first := step_of("hire")
	var jobs := step_of("end") - first
	var where := "Step %d of %d" % [step - first + 1, jobs] if step >= first and step < first + jobs else Game.season_name()
	_sub.text = "%s · %s gold (+%s a season)" % [where, UIKit.num(lord["gold"]), UIKit.num(HelpBook.taxes_per_season(Game.current))]
	_next_btn.text = "End Turn" if step == STEPS.size() - 1 else ("Start ›" if step == 0 else "Next ›")
	for c in _strip.get_children():
		c.queue_free()
	for c in _body.get_children():
		c.queue_free()
	var key: String = s["key"]
	if key == "menu":
		_strip_scroll.visible = false
		_fill_menu()
		return
	if key == "end":
		_strip_scroll.visible = false
		_fill_end()
		return
	if key == "scouts":
		_strip_scroll.visible = false
		ScoutsReport.fill(_body, gs)
		_body_scroll.scroll_vertical = 0
		return
	_strip_scroll.visible = true
	_hint = UIKit.label(s["hint"], 16, UIKit.WOOD)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if s.has("help"):
		# The hint, with a "?" beside it that opens the full explanation.
		var hrow := HBoxContainer.new()
		hrow.add_child(_hint)
		var hb := HelpBook.button(gs.modal_layer, s["help"], "? More")
		hb.custom_minimum_size = Vector2(96, 48)
		hrow.add_child(hb)
		_body.add_child(hrow)
	else:
		_body.add_child(_hint)
	var list := _provinces_for(key)
	if list.is_empty():
		_strip_scroll.visible = false
		var none := UIKit.label(_empty_text(key), 20, UIKit.INK, HORIZONTAL_ALIGNMENT_CENTER)
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(none)
		_body.add_child(UIKit.button("Next ›", next, 0, BTN_H))
		return
	var pid: int = picked.get(key, -1)
	if not list.any(func(p): return p["id"] == pid):
		pid = list[0]["id"]
		picked[key] = pid
	for p in list:
		var b := UIKit.button(_strip_text(key, p), func(): pass, 0, BTN_H)
		b.toggle_mode = true
		b.button_pressed = p["id"] == pid
		var id: int = p["id"]
		b.pressed.connect(func():
			Sound.play("select", 0.05)
			picked[key] = id
			refresh())
		_strip.add_child(b)
		if p["id"] == pid:
			_scroll_into_view.call_deferred(b)
	var prov: Dictionary = Game.provinces[pid]
	match key:
		"hire": _fill_hire(prov)
		"resources": _fill_resources(prov)
		"build": _fill_build(prov)
		"march": _fill_march(prov)
	_body_scroll.scroll_vertical = 0


func _scroll_into_view(b: Button) -> void:
	if is_instance_valid(b) and b.is_inside_tree():
		_strip_scroll.ensure_control_visible(b)


## The player's provinces that make sense for this step, capital first.
func _provinces_for(key: String) -> Array:
	var me: int = Game.current
	var cap: int = Game.lords[me]["capital"]
	var list := Game.lord_provinces(me)
	if key == "march":
		list = list.filter(func(p): return not p["moved"] and Battle.total(p["army"]) > 0 and not Siege.is_besieged(p))
	elif key == "build":
		list = list.filter(func(p): return p["castle"] < Data.CASTLES.size() - 1)
	list.sort_custom(func(a, b):
		if (a["id"] == cap) != (b["id"] == cap):
			return a["id"] == cap
		if key == "march":
			return Battle.total(a["army"]) > Battle.total(b["army"])
		return a["pop"] > b["pop"])
	return list


func _strip_text(key: String, p: Dictionary) -> String:
	var star := "♛ " if p["id"] == Game.lords[Game.current]["capital"] else ""
	match key:
		"hire":
			return "%s%s · %s men" % [star, p["name"], UIKit.short_num(Battle.total(p["army"]))]
		"build":
			return "%s%s · %s" % [star, p["name"], "no walls" if p["castle"] == 0 else Data.CASTLES[p["castle"]]["name"]]
		"march":
			return "%s%s · %s men" % [star, p["name"], UIKit.short_num(Battle.total(p["army"]))]
		"resources":
			return "%s%s · +%s gold" % [star, p["name"], UIKit.short_num(Game.province_yield(p, Game.current)["gold"])]
	return p["name"]


func _empty_text(key: String) -> String:
	match key:
		"build":
			return "Every province you hold already has the mightiest fortress."
		"march":
			return "No army is ready to march. Armies that marched this season rest until next turn, so hire troops first or press Next."
	return "You hold no provinces."


# ------------------------------------------------------------ start-of-turn menu

## Four big painted choices in a 2x2 grid, each with a picture, its name, one
## line on what it does and how things stand; then the smaller extras.
func _fill_menu() -> void:
	var me: int = Game.current
	var fid: String = Game.lords[me]["faction"]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL  # big screens: the choices fill the page
	_body.add_child(grid)
	var units: Array = Data.faction(fid)["units"]
	var pics := {
		"hire": "res://assets/units/%s.jpg" % units[0]["id"],
		"resources": "res://assets/map/sprites/market_stall_1.png",
		"build": "res://assets/map/sprites/castle_keep_%s.png" % fid,
		"march": "res://assets/units/%s.jpg" % units[units.size() - 1]["id"],
	}
	# Each choice is half the panel wide; small phones get a smaller picture and type.
	var col := (size.x - 60.0) * 0.5
	var tier := 0 if col < 400.0 else (1 if col < 520.0 else 2)
	for c in CHOICES:
		var key: String = c["key"]
		var b := _choice_button(c["title"], c["desc"], _choice_status(key), pics.get(key, ""), tier)
		b.name = "Choice_" + key
		if key == "march":
			UIKit.hostile(b)
		b.pressed.connect(func():
			Sound.play("select", 0.05)
			open(step_of(key)))
		grid.add_child(b)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	_body.add_child(row)
	extra_menu_buttons(row)
	row.add_child(UIKit.button("Look at the map", show_map, 200, BTN_H - 4))
	var end := UIKit.button("End Turn", func(): open(STEPS.size() - 1), 200, BTN_H - 4)
	end.name = "MenuEndTurn"
	row.add_child(end)
	_body_scroll.scroll_vertical = 0


## Hook for smaller extra buttons on the menu (e.g. the Scouts' Report).
func extra_menu_buttons(row: HBoxContainer) -> void:
	var sc := UIKit.button("Scouts' Report", func():
		Sound.play("select", 0.05)
		open(step_of("scouts")), 200, BTN_H - 4)
	sc.name = "MenuScouts"
	sc.tooltip_text = "Who leads in land, army and resources"
	row.add_child(sc)


## tier 0 = small phone, 1 = big phone, 2 = tablet / desktop.
func _choice_button(title: String, desc: String, status: String, pic: String, tier := 1) -> Button:
	var compact := tier == 0
	var b := UIKit.button("", func(): pass, 0, 112 if compact else 132)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 12 if compact else 18)
	for side in ["top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 8 if compact else 10)
	b.add_child(m)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 8 if compact else 12)
	m.add_child(h)
	if pic != "" and ResourceLoader.exists(pic):
		var frame := PanelContainer.new()
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fs := StyleBoxFlat.new()
		fs.bg_color = Color(0.12, 0.08, 0.05, 0.55)
		fs.border_color = UIKit.GOLD.darkened(0.25)
		fs.set_border_width_all(2)
		fs.set_corner_radius_all(8)
		frame.add_theme_stylebox_override("panel", fs)
		frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(frame)
		var tr := TextureRect.new()
		tr.texture = load(pic)
		var px: int = [64, 72, 120][tier]
		tr.custom_minimum_size = Vector2(px, px)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(tr)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	h.add_child(v)
	var t := UIKit.label(title, [22, 23, 34][tier], UIKit.GOLD)
	t.add_theme_font_override("font", UIKit.serif(700))
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(80, 0)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.02))
	t.add_theme_constant_override("outline_size", 4)
	v.add_child(t)
	var lines := [[desc, [15, 16, 20][tier], UIKit.CREAM]]
	if not compact:
		lines.append([status, [15, 14, 18][tier], UIKit.CREAM.darkened(0.12)])
	for line in lines:
		if line[0] == "":
			continue
		var l := UIKit.label(line[0], line[1], line[2])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(80, 0)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(l)
	return b


## One short line on how things stand for each choice.
func _choice_status(key: String) -> String:
	var me: int = Game.current
	var lord: Dictionary = Game.lords[me]
	match key:
		"hire":
			return "%s soldiers · %s gold to spend" % [UIKit.num(Game.lord_men(me)), UIKit.num(lord["gold"])]
		"resources":
			return "+%s gold a season from %d lands" % [UIKit.num(HelpBook.taxes_per_season(me)), Game.province_count(me)]
		"build":
			var open_lands := _provinces_for("build").size()
			var besieged := Siege.besieged_lands(me).size()
			if besieged > 0:
				return "%d of your lands besieged!" % besieged
			return "%d lands could be stronger" % open_lands if open_lands > 0 else "Every land has the mightiest fortress"
		"march":
			var ready := _provinces_for("march").size()
			return ("1 army ready to march" if ready == 1 else "%d armies ready to march" % ready) if ready > 0 else "No army can march this season"
	return ""


# ------------------------------------------------------------ step pages

func _fill_resources(p: Dictionary) -> void:
	var me: int = Game.current
	var y := Game.province_yield(p, me)
	_body.add_child(UIKit.label("%s makes each season" % p["name"], 22, UIKit.ACCENT))
	var made := UIKit.label(IncomeScreen.gains_text(y), 20, UIKit.INK)
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(made)
	var stored := UIKit.label("Stored here: %s food · %s wood · %s stone · %s iron" % [UIKit.num(p["food"]), UIKit.num(p["wood"]), UIKit.num(p["stone"]), UIKit.num(p["iron"])], 18, UIKit.WOOD)
	stored.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(stored)
	var row := HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 6)
	_body.add_child(row)
	var sell := UIKit.button("Sell goods here for gold", func():
		gs.selected = p["id"]
		gs._show_sell(), 0, BTN_H)
	sell.name = "ResourcesSell"
	row.add_child(sell)
	var wealth := UIKit.button("Your whole realm's wealth", func(): gs.show_income(), 0, BTN_H)
	wealth.name = "ResourcesWealth"
	row.add_child(wealth)
	if p["castle"] < Data.CASTLES.size() - 1:
		row.add_child(UIKit.button("Buy materials & build here ›", func():
			picked["build"] = p["id"]
			open(step_of("build")), 0, BTN_H))


func _fill_hire(p: Dictionary) -> void:
	_body.add_child(UIKit.label("Hire in %s" % p["name"], 22, UIKit.ACCENT))
	var page := VBoxContainer.new()
	_body.add_child(page)
	gs.fill_hire(page, p, func(): refresh())
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_body.add_child(row)
	row.add_child(UIKit.button("Sell goods here for gold", func():
		gs.selected = p["id"]
		gs._show_sell(), 0, BTN_H))
	row.add_child(UIKit.button("How do I get more gold?", func(): HelpBook.open(gs.modal_layer, "gold"), 0, BTN_H))


func _fill_build(p: Dictionary) -> void:
	var page := VBoxContainer.new()
	_body.add_child(page)
	gs.fill_build(page, p, func(): refresh())
	for b in page.find_children("*", "Button", true, false):
		b.custom_minimum_size.y = BTN_H


func _fill_march(src: Dictionary) -> void:
	_body.add_child(UIKit.label("Army in %s: %s men" % [src["name"], UIKit.num(Battle.total(src["army"]))], 20, UIKit.INK))
	var go := UIKit.button("⚔  Show me on the map", func(): gs.pick_target_on_map(src["id"]), 0, BTN_H)
	go.name = "AttackOnMap"
	_body.add_child(go)
	var targets: Array = src["neighbors"].map(func(n): return Game.provinces[n])
	# Enemies first (weakest first), then your own lands to reinforce.
	targets.sort_custom(func(a, b):
		var ha: bool = a["owner"] != Game.current
		var hb: bool = b["owner"] != Game.current
		if ha != hb:
			return ha
		return _defenders(a) < _defenders(b))
	var foes := targets.filter(func(d): return d["owner"] != Game.current).size()
	_body.add_child(UIKit.label("Or tap a land next to it:" if foes > 0 else "No enemies border this army. Tap one of your lands to march there:", 16, UIKit.WOOD))
	for dst in targets:
		var hostile: bool = dst["owner"] != Game.current
		var txt: String
		if hostile:
			txt = "⚔ Attack %s · %s · about %s defenders%s" % [dst["name"], Game.owner_name(dst["owner"]), UIKit.num(_defenders(dst)),
				"" if dst["castle"] == 0 else " · " + Data.CASTLES[dst["castle"]]["name"] + (" (siege or storm)" if Siege.can_besiege(Game.current, dst) else "")]
			if dst["owner"] >= 0 and Diplomacy.at_peace(Game.current, dst["owner"]):
				txt += " · " + Diplomacy.status_text(Game.current, dst["owner"])
		elif Siege.is_besieged(dst):
			txt = "⚔ Break the siege of %s (%s men in the camp)" % [dst["name"], UIKit.num(Battle.total(Siege.of(dst)["army"]))]
		else:
			txt = "➜ March to %s (yours, %s men)" % [dst["name"], UIKit.num(Battle.total(dst["army"]))]
		var b := UIKit.button(txt, func(): pass, 0, BTN_H)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.clip_text = true
		if hostile:
			UIKit.hostile(b)
		var did: int = dst["id"]
		b.pressed.connect(func():
			gs.selected = src["id"]
			gs._show_move_dialog(did))
		_body.add_child(b)


func _defenders(p: Dictionary) -> int:
	var n := Battle.total(p["army"])
	return n if n > 0 or p["owner"] >= 0 else int(p["pop"] / 8.0)


func _fill_end() -> void:
	var me: int = Game.current
	var lord: Dictionary = Game.lords[me]
	var c := VBoxContainer.new()
	c.alignment = BoxContainer.ALIGNMENT_CENTER
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(c)
	c.add_child(UIKit.label("Your orders are given, Lord %s." % lord["name"], 24, UIKit.INK, HORIZONTAL_ALIGNMENT_CENTER))
	c.add_child(UIKit.label("%d provinces · %s soldiers · %s gold" % [Game.province_count(me), UIKit.num(Game.lord_men(me)), UIKit.num(lord["gold"])], 18, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER))
	var idle := Game.lord_provinces(me).filter(func(p): return not p["moved"] and Battle.total(p["army"]) > 0).size()
	if idle > 0:
		c.add_child(UIKit.label(("1 army could still march this season." if idle == 1 else "%d armies could still march this season." % idle), 16, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER))
	for p in Siege.camps_of(me):
		c.add_child(UIKit.label("Your siege of %s: %s" % [p["name"], "the walls are breached, storm it from the map!" if Siege.breached(p) else "the walls hold %d more season(s)." % Siege.walls_left(p)], 16, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	for p in Siege.besieged_lands(me):
		c.add_child(UIKit.label("%s is besieged! March an army in or sally out to break it." % p["name"], 16, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	var dip := UIKit.button("Diplomacy: talk to the other lords", func(): DiplomacyUI.open(gs), 0, BTN_H)
	dip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c.add_child(dip)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	c.add_child(row)
	row.add_child(UIKit.button("‹ Turn menu", func(): open(0), 180, BTN_H + 8))
	row.add_child(UIKit.button("Look at the map", show_map, 220, BTN_H + 8))
	var end := UIKit.button("End Turn", func(): gs._request_end_turn(), 220, BTN_H + 8)
	end.add_theme_font_size_override("font_size", 26)
	row.add_child(end)
