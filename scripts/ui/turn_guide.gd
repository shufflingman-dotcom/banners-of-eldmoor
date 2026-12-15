class_name TurnGuide
extends Control
## The guided turn: a full-screen walk through the Scouts' Report, then Hire,
## Build and March, ending on End Turn. Each step has a strip of the player's provinces to pick
## from, big thumb-sized buttons, and Back / Next. "Map" hides the guide for
## free play on the map; the Turn Guide button on the map brings it back.

const STEPS := [
	{"key": "scouts", "title": "Scouts' Report", "hint": ""},
	{"key": "hire", "title": "Hire troops",
		"hint": "Pick a province, then choose how many soldiers to raise there. They cost gold, and come from that land's people.", "help": "army"},
	{"key": "build", "title": "Build defences",
		"hint": "Castles make a land safer and richer. Building one costs gold from your treasury plus wood, stone and iron stored in that land: forests cut wood, hills and mountains dig stone and iron. Anything missing can be bought from merchants.", "help": "build"},
	{"key": "march", "title": "Attack or march",
		"hint": "Pick an army, then tap the land you want to attack, here or on the map. Any time on your turn you can also press ⚔ Map and tap any land to attack it."},
	{"key": "end", "title": "End your turn",
		"hint": ""},
]
const BTN_H := 60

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

## The index of the step with this key ("scouts", "hire", "build", "march", "end").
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
	step += 1
	refresh()


## Back a step; from the first step, back out to the map.
func back() -> void:
	if step > 0:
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
	_title.text = s["title"]
	var where := "Step %d of %d" % [step + 1, STEPS.size() - 1] if step < STEPS.size() - 1 else Game.season_name()
	_sub.text = "%s · %s gold (+%s a season)" % [where, UIKit.num(lord["gold"]), UIKit.num(HelpBook.taxes_per_season(Game.current))]
	_next_btn.text = "End Turn" if step == STEPS.size() - 1 else "Next ›"
	for c in _strip.get_children():
		c.queue_free()
	for c in _body.get_children():
		c.queue_free()
	var key: String = s["key"]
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
	return p["name"]


func _empty_text(key: String) -> String:
	match key:
		"build":
			return "Every province you hold already has the mightiest fortress."
		"march":
			return "No army is ready to march. Armies that marched this season rest until next turn, so hire troops first or press Next."
	return "You hold no provinces."


# ------------------------------------------------------------ step pages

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
	row.add_child(UIKit.button("‹ Go back", back, 180, BTN_H + 8))
	row.add_child(UIKit.button("Look at the map", show_map, 220, BTN_H + 8))
	var end := UIKit.button("End Turn", func(): gs._request_end_turn(), 220, BTN_H + 8)
	end.add_theme_font_size_override("font_size", 26)
	row.add_child(end)
