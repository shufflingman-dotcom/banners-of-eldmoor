class_name IncomeScreen
extends RefCounted
## "Your realm's wealth": what every land you hold makes each season (gold, food, wood,
## stone, iron, new people), the realm's totals, and what the lands next to yours would
## add if you took them, so it's plain that more land means more of everything.
## Opened by the My Castle button and by tapping your own castle on the map.
## Numbers come from Game.province_yield, the same sums the start of each turn uses.

const COLS := ["gold", "food", "wood", "stone", "iron", "people"]
const NAMES := {"gold": "Gold", "food": "Food", "wood": "Wood", "stone": "Stone", "iron": "Iron", "people": "People"}


## Next season's yield for a land, as the lord `me` would get it.
static func _next(p: Dictionary, me: int) -> Dictionary:
	return Game.province_yield(p, me, (Game.season + 1) % 4)


## Roughly what `p` would make for `me` once taken (a fifth of its people flee, its castle loses a level).
static func _if_taken(p: Dictionary, me: int) -> Dictionary:
	var q := p.duplicate()
	q.erase("siege")
	q["pop"] = int(p["pop"] * 0.8)
	q["castle"] = maxi(0, p["castle"] - 1)
	return _next(q, me)


## "+40 gold, +12 stone, +6 iron"
static func gains_text(y: Dictionary, skip_zero := true) -> String:
	var bits := []
	for k in COLS:
		if y[k] > 0 or not skip_zero:
			bits.append("+%s %s" % [UIKit.num(y[k]), k])
	return ", ".join(bits) if not bits.is_empty() else "nothing yet"


static func open(gs) -> Control:
	var me: int = Game.current
	var lord: Dictionary = Game.lords[me]
	var m := UIKit.modal(gs.modal_layer, "Your Realm's Wealth", Vector2(780, 0))
	var back: Control = m[0]
	var v: VBoxContainer = m[1]
	back.set_meta("income_screen", true)
	var wrap_w := clampf(gs.modal_layer.size.x - 110.0 if gs.modal_layer.size.x > 0 else 700.0, 300.0, 740.0)
	var next_name: String = Data.SEASONS[(Game.season + 1) % 4]
	var owned := Game.lord_provinces(me)
	var cap: int = lord["capital"]
	owned.sort_custom(func(a, b):
		if (a["id"] == cap) != (b["id"] == cap):
			return a["id"] == cap
		return a["pop"] > b["pop"])

	# ---- Realm totals
	var tot := {}
	for k in COLS:
		tot[k] = 0
	var eats := 0
	for p in owned:
		var y := _next(p, me)
		for k in COLS:
			tot[k] += y[k]
		eats += int(ceil(Game.food_upkeep(p["army"]) + p["pop"] * 0.03))
	var gold_mult := float(lord.get("income", 1.0))
	tot["gold"] = int(tot["gold"] * gold_mult)
	var fair := int(tot["gold"] * Data.HARVEST_GOLD) if (Game.season + 1) % 4 == Data.AUTUMN else 0
	tot["gold"] += fair
	v.add_child(_wrap(UIKit.label("Next season (%s) your %d %s will bring in:" % [next_name, owned.size(), "land" if owned.size() == 1 else "lands"], 18, UIKit.INK), wrap_w))
	var flow := HFlowContainer.new()
	flow.custom_minimum_size.x = wrap_w
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	v.add_child(flow)
	for k in COLS:
		var cell := PanelContainer.new()
		cell.add_theme_stylebox_override("panel", _cell_style())
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 0)
		cell.add_child(cv)
		cv.add_child(UIKit.label(NAMES[k], 15, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER))
		cv.add_child(UIKit.label("+" + UIKit.num(tot[k]), 26, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
		var note := ""
		match k:
			"gold":
				note = "taxes" + (" + fair" if fair > 0 else "")
			"food":
				note = "eats %s" % UIKit.num(eats)
			"people":
				note = "no growth in winter" if tot[k] == 0 and (Game.season + 1) % 4 == Data.WINTER else "new folk"
			_:
				note = "made here"
		cv.add_child(UIKit.label(note, 12, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER))
		cell.custom_minimum_size.x = 104
		flow.add_child(cell)
	v.add_child(_wrap(UIKit.label("You hold %s gold now. Gold goes to your treasury; goods stay in the land that made them." % UIKit.num(lord["gold"]), 15, UIKit.WOOD), wrap_w))

	# ---- Per land
	v.add_child(UIKit.label("Land by land", 22, UIKit.ACCENT))
	var grid := GridContainer.new()
	grid.columns = 2 + COLS.size()
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 2)
	v.add_child(grid)
	for h in ["Land", "Ground"] + COLS.map(func(k): return NAMES[k]):
		grid.add_child(UIKit.label(h, 14, UIKit.WOOD))
	for p in owned:
		var y := _next(p, me)
		var name: String = ("♛ " if p["id"] == cap else "") + p["name"]
		var nl := UIKit.label(name, 16, UIKit.INK)
		grid.add_child(nl)
		grid.add_child(UIKit.label(Data.TERRAIN[p["terrain"]]["name"], 15, UIKit.WOOD))
		for k in COLS:
			var amount: int = int(y[k] * gold_mult) if k == "gold" else y[k]
			grid.add_child(UIKit.label("—" if amount == 0 else "+" + UIKit.num(amount), 16, UIKit.INK if amount > 0 else UIKit.WOOD, HORIZONTAL_ALIGNMENT_RIGHT))
		if p.has("siege"):
			nl.text += " (besieged)"

	# ---- Lands you could take
	var near := {}
	for p in owned:
		for n in p["neighbors"]:
			var q: Dictionary = Game.provinces[n]
			if q["owner"] != me and Game.is_explored(me, n):
				near[n] = true
	var targets: Array = near.keys().map(func(n): return Game.provinces[n])
	targets.sort_custom(func(a, b): return _if_taken(a, me)["gold"] > _if_taken(b, me)["gold"])
	if not targets.is_empty():
		v.add_child(UIKit.label("Take more land, make more", 22, UIKit.ACCENT))
		v.add_child(_wrap(UIKit.label("Each land you conquer adds its taxes and goods every season. Your neighbours would bring about:", 15, UIKit.WOOD), wrap_w))
		for q in targets.slice(0, 6):
			var row := HBoxContainer.new()
			var col := VBoxContainer.new()
			col.add_theme_constant_override("separation", 0)
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(col)
			var who := Game.owner_name(q["owner"]) if q["owner"] >= 0 else "free folk"
			col.add_child(_wrap(UIKit.label("%s · %s · %s · about %s defenders" % [q["name"], Data.TERRAIN[q["terrain"]]["name"], who, UIKit.num(_defenders(q))], 16, UIKit.INK), wrap_w - 120.0))
			col.add_child(_wrap(UIKit.label(gains_text(_if_taken(q, me)) + " a season", 15, UIKit.ACCENT), wrap_w - 120.0))
			var qid: int = q["id"]
			var show := UIKit.button("Show", func(): gs.show_on_map(qid), 100, 48)
			show.name = "ShowLand"
			row.add_child(show)
			v.add_child(row)

	# ---- Why ground matters
	v.add_child(_wrap(UIKit.label("Plains grow food and people (so gold), forests cut wood, hills and mountains dig stone and iron. More people in a land means more of everything it makes.", 15, UIKit.WOOD), wrap_w))
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(btns)
	btns.add_child(UIKit.button("How it works", func(): HelpBook.open(gs.modal_layer, "gold"), 0, 52))
	btns.add_child(UIKit.button("Close", func(): gs._close(back), 160, 52))
	return back


static func _defenders(p: Dictionary) -> int:
	var n := Battle.total(p["army"])
	return n if n > 0 or p["owner"] >= 0 else int(p["pop"] / 8.0)


static func _wrap(l: Label, w: float) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = w
	return l


static func _cell_style() -> StyleBox:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.22)
	sb.border_color = Color(0.45, 0.3, 0.16, 0.6)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb
