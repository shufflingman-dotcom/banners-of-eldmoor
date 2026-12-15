class_name HelpBook
extends RefCounted
## "How it works": short, plain pages on the economy and the map, opened from the
## ? buttons (Build, Hire, Sell, Realm, the turn guide) and Menu > How to Play.
## Every number is read from Data / Game, so the pages stay true when balance changes.
##
## To explain a new feature, add a page to pages(): {"id", "tab", "title", "lines"}.
## "lines" is a list of short paragraphs; a line starting with "• " is a bullet.
## Keep lines short: people read these on a phone.


static func pages() -> Array:
	return [
		{"id": "lands", "tab": "Your lands", "title": "Your castle and lands", "lines": _lands()},
		{"id": "gold", "tab": "Gold", "title": "How you get gold", "lines": _gold()},
		{"id": "people", "tab": "People", "title": "People", "lines": _people()},
		{"id": "goods", "tab": "Goods", "title": "Food, wood, stone and iron", "lines": _goods()},
		{"id": "build", "tab": "Building", "title": "Building castles", "lines": _build()},
		{"id": "army", "tab": "Soldiers", "title": "Raising soldiers", "lines": _army()},
	]


static func _me() -> Dictionary:
	if Game.current >= 0 and Game.current < Game.lords.size():
		return Game.lords[Game.current]
	return {}


static func _race() -> Dictionary:
	var me := _me()
	return Data.faction(me["faction"]) if not me.is_empty() else {}


## Gold your lands pay in taxes each season right now (as Game._start_turn_economy,
## without the autumn fair).
static func taxes_per_season(lord_id: int) -> int:
	if lord_id < 0 or lord_id >= Game.lords.size():
		return 0
	var lord: Dictionary = Game.lords[lord_id]
	var fac := Data.faction(lord["faction"])
	var g := 0
	for p in Game.lord_provinces(lord_id):
		g += int(p["pop"] * 0.07 * fac["tax"] * Data.CASTLES[p["castle"]]["tax"])
	return int(g * float(lord.get("income", 1.0)))


static func _lands() -> Array:
	var out := [
		"Your lands have a shining gold edge on the map, and your banner flies over each one.",
		"Your capital has a gold arrow marked ♛ Your castle. Press My Castle (or the ♛ Home button at the edge of the map) to fly back to it.",
		"Press My Castle, or tap your castle, to see what your realm makes each season, land by land, and what the lands next door would add if you took them.",
		"Tap any of your lands to open its card: its people, its stores of goods and its soldiers. The Sell, Hire, Build and March buttons are on that card.",
		"Tap any other land to attack it: its card shows a big Attack button and which of your armies next door will go. If none can reach it, the card says why.",
		"Mist hides lands you have not explored yet. Your lands and their neighbours are always clear.",
	]
	if Game.in_game and Game.campaign.is_empty():
		out.append("Rule %d of the %d lands, or destroy every rival, to win." % [int(Game.provinces.size() * Game.WIN_SHARE), Game.provinces.size()])
	out.append("Menu > Show My Lands plays the opening fly-over again.")
	return out


static func _gold() -> Array:
	var fac := _race()
	var out := [
		"Gold pays for soldiers and castles. It is shared by your whole realm (the Gold number on the left).",
		"• Taxes. At the start of every season each of your lands pays about 7 gold for every 100 people living there. More people, more gold.",
	]
	if not fac.is_empty() and not is_equal_approx(fac["tax"], 1.0):
		out.append("   %s pay %s taxes (x%.2f)." % [fac["name"], "higher" if fac["tax"] > 1.0 else "lower", fac["tax"]])
	var bonus := []
	for i in range(1, Data.CASTLES.size()):
		bonus.append("%s +%d%%" % [Data.CASTLES[i]["name"], int(round((Data.CASTLES[i]["tax"] - 1.0) * 100))])
	out.append("• Castles. A castle raises its own land's taxes: %s." % ", ".join(bonus))
	var prices := []
	for r in Data.RESOURCES:
		prices.append("%s %d" % [r, Data.SELL_PRICE[r]])
	out.append("• Selling. Press Sell on a land's card to turn spare goods into gold: %s gold each." % ", ".join(prices))
	out.append("• Autumn fair. Each autumn the harvest markets bring in an extra %d%% of that season's taxes." % int(round(Data.HARVEST_GOLD * 100)))
	out.append("• Conquest. Every land you take pays taxes from the next season.")
	out.append("• Luck. Random events now and then bring (or cost) gold.")
	var me := _me()
	if not me.is_empty():
		out.append("Right now your lands pay about %s gold each season." % UIKit.num(taxes_per_season(me["id"])))
	return out


static func _people() -> Array:
	var fac := _race()
	var caps := []
	for t in ["plains", "forest", "hills", "marsh", "mountains"]:
		caps.append("%s %s" % [Data.TERRAIN[t]["name"].to_lower(), UIKit.num(_room(t, 0))])
	var out := [
		"People pay your taxes, work the land and become your soldiers.",
		"• Each land's people grow by about 4%% every season except winter%s, until the land is full." % ("" if fac.is_empty() or is_equal_approx(fac["growth"], 1.0) else " (%s x%.2f)" % [fac["name"], fac["growth"]]),
		"• Room for people: %s. Each castle level makes room for %s more." % [", ".join(caps), UIKit.num(60 * Data.SCALE)],
		"• Soldiers are hired from the people of that land; about a third are willing to serve at once.",
		"• If your realm runs out of food, people starve and soldiers desert.",
		"• Conquered lands keep most of their people (a fifth flee the fighting).",
	]
	return out


static func _room(terrain: String, castle: int) -> int:
	return ({"plains": 450, "forest": 300, "hills": 300, "mountains": 200, "marsh": 220}[terrain] + castle * 60) * Data.SCALE


static func _goods() -> Array:
	var out := [
		"Each of your lands makes goods every season from its ground. The more people live there, the more it makes. Per 100 people a season:",
	]
	for t in Data.TERRAIN:
		var d: Dictionary = Data.TERRAIN[t]
		var bits := []
		for r in Data.RESOURCES:
			if d[r] > 0:
				bits.append("%d %s" % [d[r], r])
		out.append("• %s: %s" % [d["name"], ", ".join(bits)])
	out.append("Food grows most in autumn (x1.5), well in summer (x1.2), a little less in spring (x0.9), and hardly at all in winter (x0.3).")
	out.append("Goods stay in the land that made them. Wood, stone and iron are spent where you build or hire, so build stone castles in the hills and mountains, and hire iron-hungry troops there.")
	out.append("A land that lacks building materials can buy them from merchants when it builds: %s. That is dearer than what Sell pays, so your own goods are always worth more." % _buy_prices())
	out.append("Food: every soldier and every person eats each season. A hungry land is fed from your other lands' stores, but if the whole realm runs out there is famine. Sell only the food you can spare.")
	return out


static func _build() -> Array:
	var out := [
		"How: tap one of your lands, press Defences. Or tap Build defences on the Turn Menu.",
		"You build castles, one level at a time:",
	]
	for i in range(1, Data.CASTLES.size()):
		var c: Dictionary = Data.CASTLES[i]
		out.append("• %s: %s" % [c["name"], cost_text(c)])
	out.append("The gold comes from your treasury. The wood, stone and iron must be stored in that land itself.")
	out.append("Short of wood, stone or iron? Merchants sell it: %s. Press Buy & Build and the missing materials are bought for you. Making your own is cheaper, so buy only what you lack." % _buy_prices())
	var defs := []
	for i in range(1, Data.CASTLES.size()):
		defs.append("x%.2f" % Data.CASTLES[i]["def"])
	out.append("A castle makes the land's defenders fight much harder (%s), raises its taxes and makes room for %s more people." % [" / ".join(defs), UIKit.num(60 * Data.SCALE)])
	out.append("Forests cut wood; hills and mountains dig stone and iron. Plains grow food and people, and so gold.")
	var fac := _race()
	if not fac.is_empty() and not is_equal_approx(fac["castle_bonus"], 0.0):
		out.append("%s %s behind walls (%+d%%)." % [fac["name"], "fight better" if fac["castle_bonus"] > 0 else "fight worse", int(round(fac["castle_bonus"] * 100))])
	out.append("Your capital starts with a Keep. A castle you capture loses one level in the fighting.")
	return out


static func _army() -> Array:
	return [
		"How: tap one of your lands, press Army (or tap Build your army on the Turn Menu).",
		"• Soldiers cost gold from your treasury; the best also need iron stored in that land.",
		"• They come from that land's people, so a busy town can raise a bigger army.",
		"• Every soldier eats each season, so a big army needs full granaries.",
		"Spears beat cavalry, cavalry rides down archers, and archers shoot before the melee starts.",
	]


## "wood 5, stone 7, iron 10 gold each".
static func _buy_prices() -> String:
	var bits := []
	for r in Data.BUY_PRICE:
		bits.append("%s %d" % [r, Data.BUY_PRICE[r]])
	return ", ".join(bits) + " gold each"


## "600 gold, 300 wood" for a castle level.
static func cost_text(c: Dictionary) -> String:
	var bits := ["%s gold" % UIKit.num(c["gold"])]
	for r in ["wood", "stone", "iron"]:
		if c[r] > 0:
			bits.append("%s %s" % [UIKit.num(c[r]), r])
	return ", ".join(bits)


## A small "?" button that opens the book at `topic`.
static func button(parent_layer: Control, topic: String, text := "? How it works") -> Button:
	var b := UIKit.button(text, func(): open(parent_layer, topic), 0, 48)
	b.name = "HelpButton"
	return b


## Opens the book on `topic` as a dialog in `parent` (GameScreen.modal_layer).
static func open(parent: Control, topic := "gold") -> Control:
	var m := UIKit.modal(parent, "How it works", Vector2(680, 0))
	var back: Control = m[0]
	var v: VBoxContainer = m[1]
	var wrap_w := clampf((parent.size.x if parent.size.x > 0 else 800.0) - 110.0, 300.0, 640.0)
	var tabs := HFlowContainer.new()
	tabs.custom_minimum_size.x = wrap_w
	tabs.add_theme_constant_override("h_separation", 6)
	tabs.add_theme_constant_override("v_separation", 6)
	v.add_child(tabs)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	v.add_child(body)
	var show_page := func(id: String) -> void:
		pass
	var buttons := {}
	show_page = func(id: String) -> void:
		for c in body.get_children():
			c.queue_free()
		for pid in buttons:
			buttons[pid].button_pressed = pid == id
		for pg in pages():
			if pg["id"] != id:
				continue
			body.add_child(UIKit.label(pg["title"], 22, UIKit.ACCENT))
			for line in pg["lines"]:
				var bullet: bool = line.begins_with("• ") or line.begins_with("   ")
				var l := UIKit.label(line, 16, UIKit.INK if not bullet else UIKit.WOOD)
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				l.custom_minimum_size.x = wrap_w
				body.add_child(l)
	for pg in pages():
		var id: String = pg["id"]
		var b := UIKit.button(pg["tab"], func(): pass, 0, 48)
		b.toggle_mode = true
		b.pressed.connect(func(): show_page.call(id))
		buttons[id] = b
		tabs.add_child(b)
	show_page.call(topic if buttons.has(topic) else "lands")
	v.add_child(UIKit.button("Close", func(): back.queue_free(), 0, 52))
	back.set_meta("help_book", true)
	return back
