class_name Scouts
## The Scouts' Report: who holds the most land, soldiers and goods, lord by lord.
## Rules side only (the page is scripts/ui/scouts_report.gd).
##
## What the scouts know:
## - Land: exact for everyone (the same counts as the race bar).
## - Your own realm and your allies': exact.
## - Everyone else: rounded estimates ("about 2,000"), because the mist and their
##   walls hide the true numbers. Who leads is still judged on the true numbers.
##
## Changes since last turn: at the start of each human turn note_turn() stores the
## real numbers in lord["scouts"] (saved with the lord). The page compares what it
## shows now with what it would have shown at the start of the previous turn.
## Old saves have no record, so they simply show no arrows on their first turn.

const CATS := [
	{"key": "lands", "name": "Land", "most": "Most land", "unit": "lands"},
	{"key": "men", "name": "Army", "most": "Biggest army", "unit": "soldiers"},
	{"key": "gold", "name": "Gold", "most": "Most gold", "unit": "gold"},
	{"key": "food", "name": "Food", "most": "Most food", "unit": "food"},
	{"key": "wood", "name": "Wood", "most": "Most wood", "unit": "wood"},
	{"key": "stone", "name": "Stone", "most": "Most stone", "unit": "stone"},
	{"key": "iron", "name": "Iron", "most": "Most iron", "unit": "iron"},
	{"key": "people", "name": "People", "most": "Most people", "unit": "people"},
]


## The true totals of one lord: lands, soldiers, gold and every stockpile.
static func totals(lord_id: int) -> Dictionary:
	var t := {"lands": 0, "men": 0, "gold": 0, "food": 0, "wood": 0, "stone": 0, "iron": 0, "people": 0}
	if lord_id < 0 or lord_id >= Game.lords.size():
		return t
	t["gold"] = int(Game.lords[lord_id]["gold"])
	for p in Game.provinces:
		if p["owner"] != lord_id:
			continue
		t["lands"] += 1
		t["men"] += Battle.total(p["army"])
		t["people"] += int(p["pop"])
		for r in Data.RESOURCES:
			t[r] += int(p[r])
	return t


## True if `viewer` sees `lord_id`'s numbers exactly (their own realm or an ally's).
static func exact(viewer: int, lord_id: int) -> bool:
	if viewer < 0 or viewer == lord_id:
		return true
	return Diplomacy.allied(viewer, lord_id)


## A scout's guess: two significant figures, at least to the nearest ten (1,234 -> 1,200; 87 -> 90).
static func estimate(n: int) -> int:
	if n <= 0:
		return 0
	if n < 10:
		return 10
	var step := maxi(10, int(pow(10, floor(log(float(n)) / log(10.0)) - 1)))
	return int(round(float(n) / step)) * step


## The number the report shows for `value` in category `key`.
static func shown(viewer: int, lord_id: int, key: String, value: int) -> int:
	if key == "lands" or exact(viewer, lord_id):
		return value
	return estimate(value)


## Lords still in the game, in seat order.
static func living() -> Array:
	return Game.lords.filter(func(l): return l["alive"]).map(func(l): return int(l["id"]))


## For each category: the ids of the lord(s) holding the most (true numbers).
static func leaders(all: Dictionary) -> Dictionary:
	var out := {}
	for c in CATS:
		var k: String = c["key"]
		var best := 0
		var who := []
		for lid in all:
			var v: int = all[lid][k]
			if v > best:
				best = v
				who = [lid]
			elif v == best and best > 0:
				who.append(lid)
		out[k] = who
	return out


## Where `lord_id` ranks in category `key` (1 = first; ties share a place).
static func rank(all: Dictionary, lord_id: int, key: String) -> int:
	var mine: int = all[lord_id][key]
	var r := 1
	for lid in all:
		if all[lid][key] > mine:
			r += 1
	return r


## The whole report for `viewer`: {"lords": [ids], "all": {id: totals},
## "prev": {id: totals at the start of last turn} (may be empty), "leaders": {...}}.
static func report(viewer: int) -> Dictionary:
	var all := {}
	for lid in living():
		all[lid] = totals(lid)
	var prev := {}
	if viewer >= 0 and viewer < Game.lords.size():
		var rec: Dictionary = Game.lords[viewer].get("scouts", {})
		var raw: Dictionary = rec.get("prev", {})
		for k in raw:
			var d := {}
			for c in CATS:
				d[c["key"]] = int(raw[k].get(c["key"], 0))
			prev[int(k)] = d
	return {"lords": all.keys(), "all": all, "prev": prev, "leaders": leaders(all)}


## -1, 0 or +1: how the number shown for `key` moved since the start of last turn.
## Compares shown numbers, so a rival's rounded guess only moves when the rounding does.
static func change(viewer: int, rep: Dictionary, lord_id: int, key: String) -> int:
	if not rep["prev"].has(lord_id):
		return 0
	var now := shown(viewer, lord_id, key, rep["all"][lord_id][key])
	var was := shown(viewer, lord_id, key, rep["prev"][lord_id][key])
	return signi(now - was)


## Notes this lord's view at the start of their turn (once per season).
static func note_turn(lord_id: int) -> void:
	if lord_id < 0 or lord_id >= Game.lords.size() or Game.lords[lord_id]["ai"]:
		return
	var stamp := Game.year * 4 + Game.season
	var lord: Dictionary = Game.lords[lord_id]
	var rec: Dictionary = lord.get("scouts", {})
	if int(rec.get("stamp", -1)) == stamp:
		return  # already noted this season (e.g. the game was saved and loaded)
	var now := {}
	for lid in living():
		now[str(lid)] = totals(lid)
	lord["scouts"] = {"stamp": stamp, "prev": rec.get("start", {}), "start": now}
