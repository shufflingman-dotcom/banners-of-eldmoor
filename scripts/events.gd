class_name Events
## Random events (plague, bandits, bumper harvests, sellswords...).
## Definitions live in data/events.json. At the start of each lord's season
## there is a chance one strikes. Events without choices apply at once;
## events with choices wait in Game.pending_events for a human lord to decide.

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open("res://data/events.json", FileAccess.READ)
		_data = JSON.parse_string(f.get_as_text())
	return _data


static func by_id(id: String) -> Dictionary:
	for e in data()["events"]:
		if e["id"] == id:
			return e
	return {}


static func roll(lord_id: int) -> void:
	if Game.campaign.get("no_events", false):
		return
	if randf() >= float(data()["chance"]):
		return
	var options := []
	var total := 0.0
	for e in data()["events"]:
		var prov := _pick_province(e, lord_id)
		if prov == -2:
			continue
		options.append([e, prov])
		total += float(e["weight"])
	if options.is_empty():
		return
	var r := randf() * total
	for o in options:
		r -= float(o[0]["weight"])
		if r <= 0.0:
			fire(o[0], lord_id, o[1])
			return


## Returns a province id that suits the event, -1 for realm events, -2 if none fits.
static func _pick_province(e: Dictionary, lord_id: int) -> int:
	if e.has("seasons") and not (Game.season in e["seasons"].map(func(x): return int(x))):
		return -2
	if Game.year < int(e.get("min_year", 0)):
		return -2
	# A wandering champion only comes when a hero could actually join.
	if e["id"] == "champion" and Heroes.available_for(lord_id).is_empty():
		return -2
	if e["scope"] == "realm":
		return -1
	var lord: Dictionary = Game.lords[lord_id]
	var cands := Game.lord_provinces(lord_id).filter(func(p):
		if e.has("terrain") and not (p["terrain"] in e["terrain"]):
			return false
		if e.get("not_capital", false) and p["id"] == lord["capital"]:
			return false
		var men := Battle.total(p["army"])
		if e.has("max_garrison") and men > int(e["max_garrison"]) * Data.SCALE:
			return false
		if e.has("min_garrison") and men < int(e["min_garrison"]) * Data.SCALE:
			return false
		if e.has("min_castle") and p["castle"] < int(e["min_castle"]):
			return false
		if e["id"] == "revolt" and Heroes.at(p["id"]) != -1:
			return false
		return true)
	if cands.is_empty():
		return -2
	return cands.pick_random()["id"]


static func describe(e: Dictionary, prov: int) -> String:
	return e["text"].replace("{province}", Game.provinces[prov]["name"] if prov >= 0 else "your realm")


static func fire(e: Dictionary, lord_id: int, prov: int) -> void:
	var human: bool = not Game.lords[lord_id]["ai"]
	if e.has("choices"):
		if human:
			Game.pending_events.append({"id": e["id"], "lord": lord_id, "prov": prov})
		else:
			for i in e["choices"].size():
				if Game.lords[lord_id]["gold"] >= cost_of(e["choices"][i]) + 100 * Data.SCALE or i == e["choices"].size() - 1:
					choose(e, lord_id, prov, i)
					break
		return
	var result := apply(e["effects"], lord_id, prov)
	if human:
		Game.pending_events.append({"id": e["id"], "lord": lord_id, "prov": prov, "result": result})


## Applies a human's (or AI's) choice. Returns a line describing what happened.
static func choose(e: Dictionary, lord_id: int, prov: int, idx: int) -> String:
	var c: Dictionary = e["choices"][idx]
	var cost := cost_of(c)
	var lord: Dictionary = Game.lords[lord_id]
	if lord["gold"] < cost:
		return "You cannot afford that."
	if prov >= 0 and Game.provinces[prov]["owner"] != lord_id:
		return "The moment has passed."
	lord["gold"] -= cost
	var out := apply(c["effects"], lord_id, prov)
	Game.state_changed.emit()
	return out


## Gold price of a choice (data is in pre-scale units, like the rest of the JSON).
static func cost_of(choice: Dictionary) -> int:
	return int(choice.get("gold", 0)) * Data.SCALE


## Applies a list of effects. Returns a short summary for the player.
static func apply(effects: Array, lord_id: int, prov: int) -> String:
	var lord: Dictionary = Game.lords[lord_id]
	var p: Dictionary = Game.provinces[prov] if prov >= 0 else {}
	var notes := []
	for fx in effects:
		var v := float(fx.get("v", 0))
		match fx["type"]:
			"pop_pct":
				var d := int(p["pop"] * v / 100.0)
				p["pop"] = maxi(20 * Data.SCALE, p["pop"] + d)
				notes.append("%+d people" % d)
			"army_pct":
				var lost := 0
				for k in p["army"].keys():
					var d := int(round(p["army"][k] * v / 100.0))
					p["army"][k] = maxi(0, p["army"][k] + d)
					lost += d
					if p["army"][k] == 0:
						p["army"].erase(k)
				if lost != 0:
					notes.append("%+d soldiers" % lost)
			"res":
				var amt := int(v) * Data.SCALE
				p[fx["res"]] = maxi(0, p[fx["res"]] + amt)
				notes.append("%+d %s" % [amt, fx["res"]])
			"res_pct":
				var d := int(p[fx["res"]] * v / 100.0)
				p[fx["res"]] += d
				notes.append("%+d %s" % [d, fx["res"]])
			"realm_res_pct":
				var sum := 0
				for q in Game.lord_provinces(lord_id):
					var d := int(q[fx["res"]] * v / 100.0)
					q[fx["res"]] += d
					sum += d
				notes.append("%+d %s across the realm" % [sum, fx["res"]])
			"realm_pop_pct":
				var sum := 0
				for q in Game.lord_provinces(lord_id):
					var d := int(q["pop"] * v / 100.0)
					q["pop"] += d
					sum += d
				notes.append("%+d people across the realm" % sum)
			"gold":
				var amt := int(v) * Data.SCALE
				lord["gold"] = maxi(0, lord["gold"] + amt)
				notes.append("%+d gold" % amt)
			"castle_down":
				p["castle"] = maxi(0, p["castle"] - 1)
				notes.append("defences reduced to %s" % ("nothing" if p["castle"] == 0 else Data.CASTLES[p["castle"]]["name"]))
			"revolt":
				p["owner"] = -1
				p["army"] = {"militia": maxi(10 * Data.SCALE, Battle.total(p["army"]) + int(p["pop"] / 6.0))}
				p["castle"] = maxi(0, p["castle"] - 1)
				notes.append("%s is lost" % p["name"])
			"troops":
				var u: Dictionary = Data.faction(lord["faction"])["units"][int(fx["slot"])]
				var n := int(fx["n"]) * Data.SCALE
				p["army"][u["id"]] = p["army"].get(u["id"], 0) + n
				notes.append("+%d %s" % [n, u["name"]])
			"hero_join":
				var n := Heroes.join_free(lord_id, prov)
				if n == "":
					lord["gold"] += 150 * Data.SCALE
					notes.append("no hero was free, so the gold is returned")
				else:
					notes.append("%s joins your cause" % n)
	return ", ".join(notes)
