class_name DiplomacyUI
extends RefCounted
## The game screen's diplomacy and siege dialogs (rules live in diplomacy.gd and siege.gd).


## The envoys' table: every living rival, how they feel, and what you can offer them.
static func open(gs, note := "") -> void:
	var me: int = Game.current
	var narrow: bool = gs.get_viewport_rect().size.x < 1100.0
	var m: Array = gs._modal("Diplomacy", 760)
	var v: VBoxContainer = m[1]
	var intro := UIKit.label("Lords at truce or in alliance never attack each other. A truce lasts two years. Gold sweetens any offer. Breaking your word ends the pact and every lord will distrust you for two years.", 15, UIKit.WOOD)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size = Vector2(520 if narrow else 700, 0)
	v.add_child(intro)
	if Diplomacy.is_oathbreaker(me):
		v.add_child(UIKit.label("You broke your word: lords will hardly trust you until the shame fades.", 15, UIKit.ACCENT))
	if note != "":
		var nl := UIKit.label(note, 18, UIKit.ACCENT)
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nl.custom_minimum_size = Vector2(520 if narrow else 700, 0)
		v.add_child(nl)
	var reopen := func(text: String):
		gs._close(m[0])
		open(gs, text)
	var any := false
	for l in Game.lords:
		var o: int = l["id"]
		if o == me or not l["alive"]:
			continue
		any = true
		var panel := PanelContainer.new()
		v.add_child(panel)
		var box := VBoxContainer.new()
		panel.add_child(box)
		var head := HBoxContainer.new()
		box.add_child(head)
		head.add_child(Banner.new(l["color"], Data.faction(l["faction"])["emblem"], 34))
		var hv := VBoxContainer.new()
		hv.add_theme_constant_override("separation", 0)
		hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(hv)
		hv.add_child(UIKit.label(Game.owner_name(o), 19, UIKit.INK))
		var line := "%s · %s · %d lands%s" % [Diplomacy.status_text(me, o), Diplomacy.mood_word(o, me) if l["ai"] else "Human player",
			Game.province_count(o), "" if Diplomacy.borders(me, o) else " · not your neighbour"]
		hv.add_child(UIKit.label(line, 14, UIKit.WOOD))
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 6)
		row.add_theme_constant_override("v_separation", 6)
		box.add_child(row)
		var p := Diplomacy.pact(me, o)
		if p.is_empty():
			row.add_child(_offer_button(gs, me, o, "truce", reopen))
		if p.get("kind", "") != "alliance":
			row.add_child(_offer_button(gs, me, o, "alliance", reopen))
		var gift := Diplomacy.tribute_size(me)
		var tb := UIKit.button("Send %s gold" % UIKit.short_num(gift), func():
			Sound.play("coins")
			Diplomacy.send_tribute(me, o, gift)
			reopen.call("%s accepts your gift and thinks better of you." % Game.owner_name(o)), 0, 48)
		tb.disabled = Game.lords[me]["gold"] < gift
		tb.tooltip_text = "A gift of gold: makes them like you more, so they say yes more easily."
		row.add_child(tb)
		if not p.is_empty():
			var bb := UIKit.button("Break the %s" % ("alliance" if p["kind"] == "alliance" else "truce"), func():
				_confirm_break(gs, me, o, func(): reopen.call("You have broken your word to %s." % Game.owner_name(o))), 0, 48)
			bb.add_theme_color_override("font_color", UIKit.ACCENT)
			row.add_child(bb)
	if not any:
		v.add_child(UIKit.label("No rival lords remain.", 16, UIKit.WOOD))
	v.add_child(UIKit.button("Close", func(): gs._close(m[0])))


## "Offer truce" with the likely answer on the button: yes, yes for some gold, or no.
static func _offer_button(gs, me: int, o: int, kind: String, reopen: Callable) -> Button:
	var name := "truce" if kind == "truce" else "alliance"
	var human: bool = not Game.lords[o]["ai"]
	var cost := 0 if human else Diplomacy.price(me, o, kind)
	var txt: String
	if human:
		txt = "Offer %s" % name
	elif cost == 0:
		txt = "Offer %s (they will agree)" % name
	elif cost > 0:
		txt = "Offer %s + %s gold" % [name, UIKit.short_num(cost)]
	else:
		txt = "Offer %s (they refuse)" % name
	var b := UIKit.button(txt, func():
		if human:
			Diplomacy._d()["offers"].append({"from": me, "to": o, "kind": kind, "gold": 0, "made": Diplomacy.now()})
			reopen.call("Your envoy rides to %s. They will answer on their turn." % Game.owner_name(o))
			return
		if Diplomacy.propose(me, o, kind, cost):
			Sound.play("coins" if cost > 0 else "select")
			reopen.call("%s agrees to the %s!" % [Game.owner_name(o), name])
		else:
			reopen.call("%s sends your envoy away." % Game.owner_name(o)), 0, 48)
	b.disabled = cost < 0 or Game.lords[me]["gold"] < cost
	b.tooltip_text = "A truce: two years without war between you." if kind == "truce" else "An alliance: lasting peace, and they fight those who attack you."
	return b


static func _confirm_break(gs, me: int, o: int, then: Callable) -> void:
	var m: Array = gs._modal("Break your word?", 520)
	var v: VBoxContainer = m[1]
	var t := UIKit.label("Ending the pact with %s makes them your sworn enemy, and every other lord will trust you less for two years. Allies may turn on you." % Game.owner_name(o), 17)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(480, 0)
	v.add_child(t)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	row.add_child(UIKit.button("Keep my word", func(): gs._close(m[0]), 190))
	var b := UIKit.button("Break it", func():
		Diplomacy.betray(me, o)
		gs._close(m[0])
		then.call(), 190)
	b.add_theme_color_override("font_color", UIKit.ACCENT)
	row.add_child(b)


## Envoys waiting for the current human lord: one dialog each. Back = decline.
static func show_offers(gs) -> void:
	for o in Diplomacy.offers_for(Game.current):
		var from := int(o["from"])
		var title: String = {"truce": "An offer of truce", "alliance": "An offer of alliance", "demand": "A demand for tribute"}.get(o["kind"], "Envoy")
		var m: Array = gs._modal(title, 560, func(bk):
			var r := Diplomacy.answer(o, false)
			if r != "":
				Game.chronicle.append(r)
			gs._close(bk))
		var v: VBoxContainer = m[1]
		var l: Dictionary = Game.lords[from]
		var b := Banner.new(l["color"], Data.faction(l["faction"])["emblem"], 56)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(b)
		var t := UIKit.label(Diplomacy.offer_text(o), 18)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size = Vector2(520, 0)
		v.add_child(t)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(row)
		var no_txt: String = "Refuse" if o["kind"] == "demand" else "Decline"
		var yes_txt: String = "Pay %s gold" % UIKit.num(int(o["gold"])) if o["kind"] == "demand" else "Accept"
		row.add_child(UIKit.button(no_txt, func():
			Game.chronicle.append(Diplomacy.answer(o, false))
			gs._close(m[0]), 180))
		var yb := UIKit.button(yes_txt, func():
			var r := Diplomacy.answer(o, true)
			Game.chronicle.append(r)
			gs._close(m[0])
			gs._dirty = true, 180)
		yb.disabled = o["kind"] == "demand" and Game.lords[Game.current]["gold"] < int(o["gold"])
		row.add_child(yb)


## The current lord's camps whose walls have fallen: storm now, or wait.
static func show_breaches(gs) -> void:
	for p in Siege.camps_of(Game.current):
		if not Siege.breached(p):
			continue
		var m: Array = gs._modal("The walls of %s are breached!" % p["name"], 560)
		var v: VBoxContainer = m[1]
		var t := UIKit.label("Your siege has worn the walls down and hunger has thinned the garrison. Storm the castle now and its walls give the defenders no help at all.\n\n%s" % Siege.describe(p), 17)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size = Vector2(520, 0)
		v.add_child(t)
		var pid: int = p["id"]
		v.add_child(UIKit.button("Show me", func(): gs.map_view.focus_on(pid), 0, 48))
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(row)
		row.add_child(UIKit.button("Wait", func(): gs._close(m[0]), 160))
		row.add_child(UIKit.button("Storm the castle!", func():
			gs._close(m[0])
			storm(gs, Game.provinces[pid]), 240))


static func storm(gs, p: Dictionary) -> void:
	var b := Siege.assault(p)
	if b == null:
		return
	Sound.play("march")
	gs._run_battle(b)


static func sally(gs, p: Dictionary) -> void:
	var troops: Dictionary = p["army"].duplicate()
	if Battle.total(troops) == 0:
		return
	var b := Siege.relief(Game.current, p, p, troops, Heroes.at(p["id"]))
	if b:
		Sound.play("march")
		gs._run_battle(b)


## Siege lines and buttons on the province card.
static func fill_card(gs, p: Dictionary, box: VBoxContainer) -> void:
	var s := Siege.of(p)
	if s.is_empty():
		return
	var me: int = Game.current
	var l := UIKit.label(Siege.describe(p), 15, UIKit.ACCENT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(340, 0)
	box.add_child(l)
	if int(s["lord"]) == me:
		var row := HBoxContainer.new()
		box.add_child(row)
		row.add_child(UIKit.button("Storm now" if Siege.breached(p) else "Storm the walls", func(): storm(gs, p), 0, 48))
		row.add_child(UIKit.button("Lift siege", func():
			Siege.lift(p)
			gs._dirty = true, 0, 48))
	elif p["owner"] == me:
		var hint := UIKit.label("Cut off: no taxes, harvest or hiring here. Sally out, or march an army in from next door to break the siege.", 14, UIKit.WOOD)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.custom_minimum_size = Vector2(340, 0)
		box.add_child(hint)
		var b := UIKit.button("Sally out against the camp", func(): sally(gs, p), 0, 48)
		b.disabled = Battle.total(p["army"]) == 0 or p["moved"]
		box.add_child(b)


## Words for the attack dialog when the target has walls or a pact.
static func attack_notes(me: int, dst: Dictionary) -> Array:
	var out := []
	if dst["owner"] >= 0 and Diplomacy.at_peace(me, dst["owner"]):
		out.append("You have a %s with %s. Attacking breaks your word: they become your sworn enemy and every lord will trust you less." % [Diplomacy.pact(me, dst["owner"])["kind"], Game.owner_name(dst["owner"])])
	if Siege.can_besiege(me, dst):
		var n := Siege.turns_needed(dst)
		out.append("Storm the walls now and fight a garrison made %d%% tougher by its %s. Or lay siege: camp outside for %d season%s while hunger thins the garrison, then storm the breached walls. Beware: the enemy may march in to break the siege." % [
			int(round((Data.CASTLES[dst["castle"]]["def"] - 1.0) * 100.0)), Data.CASTLES[dst["castle"]]["name"], n, "" if n == 1 else "s"])
	elif Siege.is_besieged(dst) and dst["owner"] != me:
		out.append(Siege.describe(dst))
	return out
