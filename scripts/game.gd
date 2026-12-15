extends Node
## Global game state and rules (autoload "Game").

signal state_changed
signal message(text: String)
signal battle_concluded(b: Battle)
signal castle_built(p: Dictionary)
## Something big happened that a human lord should be told about with a full card
## (a showdown begins or ends, a capital falls). See take_announcements().
signal announced


const SAVE_PATH := "user://savegame.json"
const WIN_SHARE := 0.66  # the normal game's win line (kept for old callers)

## How a normal game is won, chosen at setup: the share of all lands to rule.
## "conquest" is won only by destroying every rival lord.
const VICTORY_MODES := ["quick", "normal", "conquest"]
const VICTORY_SHARE := {"quick": 0.5, "normal": 0.66, "conquest": 1.0}
const VICTORY_NAMES := {"quick": "Quick Game", "normal": "Normal Game", "conquest": "Total Conquest"}
const VICTORY_INFO := {
	"quick": "Rule half of Eldmoor to win.",
	"normal": "Rule two thirds of Eldmoor to win.",
	"conquest": "Destroy every rival lord to win.",
}
## The final showdown: once a lord holds this share of the map, every other lord bands
## together against them. It ends if they fall SHOWDOWN_SLACK lands below the line.
const SHOWDOWN_SHARE := {"quick": 0.43, "normal": 0.57, "conquest": 0.66}
const SHOWDOWN_SLACK := 6
## Capitals that matter: taking a lord's capital shakes the rest of their realm.
## For SHAKEN_TURNS of that lord's turns their defenders fight at SHAKEN_DEF strength,
## and the captor carries off PLUNDER_SHARE of their treasury.
const SHAKEN_TURNS := 2
const SHAKEN_DEF := 0.75
const PLUNDER_SHARE := 0.33

var map_size := Vector2(2048, 1280)
var provinces: Array = []  # Array of Dictionary
var sea_lanes: Array = []
var lords: Array = []
var current := 0
var season := 0
var year := 1
var difficulty := 1
var in_game := false
var winner := -1
var chronicle: Array[String] = []  # events since the last human turn
var heroes: Array = []  # see heroes.gd
var pending_events: Array = []  # random events waiting for a human lord (see events.gd)
var campaign: Dictionary = {}  # set while a story chapter is played (see campaign.gd)
var diplo: Dictionary = {}  # truces, alliances, trust and offers (see diplomacy.gd)
var victory := "normal"  # one of VICTORY_MODES
var showdown := -1  # the lord everyone else has banded against, or -1
var showdowns_seen := 0  # how many showdowns this game has had (for tests)
## Cards waiting for a human lord: [{kind: "showdown"/"showdown_over"/"capital", ...}]
var announcements: Array = []

# Rival turns on the map: while record_ai_turns is on, each AI lord's marches and attacks
# are noted with the map as it looked before and after, so the game screen can play them
# back (see TurnReplay). The rules run exactly as before; only the notes are new.
var record_ai_turns := false
var replay: Array = []  # [{kind, lord, from, to, men, ...}] since the last end_turn()
var _ai_acting := -1  # lord whose AI is moving right now
var _pending_attack := {}


func _ready() -> void:
	randomize()
	load_map_data()


func load_map_data() -> void:
	var f := FileAccess.open("res://data/provinces.json", FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	map_size = Vector2(d["width"], d["height"])
	sea_lanes = d["sea_lanes"]
	provinces.clear()
	for p in d["provinces"]:
		provinces.append({
			"id": int(p["id"]), "name": p["name"], "terrain": p["terrain"],
			"center": Vector2(p["center"][0], p["center"][1]), "area": int(p["area"]),
			"coastal": p["coastal"], "neighbors": p["neighbors"].map(func(x): return int(x)),
			"owner": -1, "pop": 0, "food": 0, "wood": 0, "stone": 0, "iron": 0,
			"army": {}, "castle": 0, "moved": false, "snowbound": false,
		})


# ---------------------------------------------------------------- setup

## config: Array of {name, house, faction, ai(bool), color, gold(optional)}; only active slots.
## opts: seed (fixed map setup), no_start_heroes.
func new_game(config: Array, diff: int, opts := {}) -> void:
	if int(opts.get("seed", 0)) != 0:
		seed(int(opts["seed"]))
	load_map_data()
	difficulty = diff
	lords.clear()
	chronicle.clear()
	heroes.clear()
	pending_events.clear()
	campaign = {}
	diplo = {}
	victory = opts.get("victory", "normal")
	if not victory in VICTORY_MODES:
		victory = "normal"
	showdown = -1
	showdowns_seen = 0
	announcements.clear()
	season = 0
	year = 1
	winner = -1
	for i in config.size():
		var c: Dictionary = config[i]
		lords.append({
			"id": i, "name": c["name"], "house": c["house"], "faction": c["faction"],
			"ai": c["ai"], "color": c["color"], "alive": true, "gold": int(c.get("gold", 200)) * Data.SCALE, "capital": -1, "income": float(c.get("income", 1.0)),
			"intro_seen": bool(c["ai"]),  # humans get the "here is your castle" fly-over first (IntroReveal)
		})
		if c.get("legacy_ai", false):
			lords[i]["legacy_ai"] = true  # balance testing only
	for p in provinces:
		var sc := Data.SCALE
		p["pop"] = (randi_range(60, 160) + (60 if p["terrain"] == "plains" else 0)) * sc
		p["food"] = randi_range(10, 40) * sc
		p["wood"] = randi_range(0, 20) * sc
		p["stone"] = randi_range(0, 15) * sc
		p["iron"] = randi_range(0, 8) * sc
		p["army"] = {"militia": _militia_for(p)}
	_place_capitals()
	note_lands()
	if not opts.get("no_start_heroes", false):
		for l in lords:
			# Every army starts led by its race's signature hero.
			Heroes.ensure_signature(l["id"])
	randomize()
	current = 0
	in_game = true
	_run_from_current()


func _militia_for(p: Dictionary) -> int:
	return int(p["pop"] / 3.5 * Data.TERRAIN[p["terrain"]]["militia"])


func _place_capitals() -> void:
	var candidates := provinces.filter(func(p): return p["terrain"] != "mountains" and p["neighbors"].size() >= 3)
	var chosen: Array = [candidates.pick_random()]
	while chosen.size() < lords.size():
		var best = null
		var best_d := -1.0
		for p in candidates:
			if p in chosen:
				continue
			var dmin := INF
			for c in chosen:
				dmin = minf(dmin, p["center"].distance_to(c["center"]))
			# Avoid the map edge a little.
			if dmin > best_d:
				best_d = dmin
				best = p
		chosen.append(best)
	chosen.shuffle()
	for i in lords.size():
		var cap: Dictionary = chosen[i]
		var lord: Dictionary = lords[i]
		lord["capital"] = cap["id"]
		_claim(cap, i)
		cap["castle"] = 2
		cap["pop"] = 220 * Data.SCALE
		cap["food"] = 60 * Data.SCALE
		cap["wood"] = 30 * Data.SCALE
		cap["stone"] = 20 * Data.SCALE
		cap["army"] = _starter_army(lord["faction"])
		if lord["ai"]:
			var am: float = Data.AI_START_ARMY[clampi(difficulty, 0, 2)]
			for k in cap["army"]:
				cap["army"][k] = int(cap["army"][k] * am)
		else:
			lord["gold"] = int(lord["gold"] * Data.PLAYER_START_GOLD[clampi(difficulty, 0, 2)])
		var n := 0
		for nid in cap["neighbors"]:
			var q: Dictionary = provinces[nid]
			if q["owner"] == -1 and n < 2:
				_claim(q, i)
				q["army"] = {}
				n += 1


func _starter_army(fid: String) -> Dictionary:
	var units: Array = Data.faction(fid)["units"]
	var budget := [120, 70, 60, 50, 0]  # gold spent per unit slot
	var army := {}
	for j in units.size():
		var u: Dictionary = units[j]
		var c := int(budget[j] * Data.SCALE / u["gold"])
		if c > 0:
			army[u["id"]] = c
	return army


func _claim(p: Dictionary, lord_id: int) -> void:
	p["owner"] = lord_id


# ---------------------------------------------------------------- queries

func is_ai(lord_id: int) -> bool:
	return lord_id < 0 or lords[lord_id]["ai"]


func lord_provinces(lord_id: int) -> Array:
	return provinces.filter(func(p): return p["owner"] == lord_id)


## Lands needed to win the normal game in the chosen victory mode.
func win_target() -> int:
	return int(provinces.size() * VICTORY_SHARE.get(victory, WIN_SHARE))


## Lands at which the other lords band together against the leader.
func showdown_at() -> int:
	return int(provinces.size() * SHOWDOWN_SHARE.get(victory, 0.57))


## True while the normal-game rules (victory modes, showdown, shaken realms) apply.
func open_rules() -> bool:
	return campaign.is_empty()


## The strongest living lord other than `lord_id` (most land), or -1.
func strongest_rival(lord_id: int) -> int:
	var best := -1
	var best_n := -1
	for l in lords:
		if l["id"] == lord_id or not l["alive"]:
			continue
		var n := province_count(l["id"])
		if n > best_n:
			best_n = n
			best = l["id"]
	return best


## Turns of shaking left for a lord whose capital has fallen (0 = steady).
func shaken(lord_id: int) -> int:
	if lord_id < 0 or lord_id >= lords.size():
		return 0
	return int(lords[lord_id].get("shaken", 0))


## Allies in the showdown: neither is the leader, so they don't fight each other.
func allied(a: int, b: int) -> bool:
	return showdown >= 0 and a >= 0 and b >= 0 and a != b and a != showdown and b != showdown


## Hands over (and clears) the cards waiting for human lords.
func take_announcements() -> Array:
	var out := announcements.duplicate()
	announcements.clear()
	return out


func province_count(lord_id: int) -> int:
	var n := 0
	for p in provinces:
		if p["owner"] == lord_id:
			n += 1
	return n


## A lord's record for the end-of-game screen (kept in the save with the lord).
## Keys: battles_won, battles_lost, lands_taken, lands_lost, slain, fallen, hired,
## castles, gold_earned, peak_lands, history (lands held at the start of each year).
const STAT_KEYS := ["battles_won", "battles_lost", "lands_taken", "lands_lost", "slain", "fallen", "hired", "castles", "gold_earned", "peak_lands"]


func stats(lord_id: int) -> Dictionary:
	var l: Dictionary = lords[lord_id]
	if not l.has("stats") or typeof(l["stats"]) != TYPE_DICTIONARY:
		l["stats"] = {}
	var st: Dictionary = l["stats"]
	for k in STAT_KEYS:
		st[k] = int(st.get(k, 0))
	if not st.has("history"):
		st["history"] = []
	st["history"] = st["history"].map(func(x): return int(x))
	return st


func _stat_add(lord_id: int, key: String, n: int) -> void:
	if lord_id < 0 or lord_id >= lords.size() or n == 0:
		return
	var st := stats(lord_id)
	st[key] += n


## Notes how much land every lord holds (once a year, and when the game ends).
## Fog over the map: lands a human lord has explored (owned, bordered, or once so).
## Only for drawing; the AI and the rules never look at it. Kept in the lord's save entry.
var _viewer := -1


## The human lord whose eyes the map shows: the one whose turn it is, or the last one
## (during rival turns). -1 when nobody human plays (no fog then).
func viewer() -> int:
	if current >= 0 and current < lords.size() and not lords[current]["ai"]:
		_viewer = current
	if _viewer < 0 or _viewer >= lords.size() or lords[_viewer]["ai"]:
		_viewer = -1
		for l in lords:
			if not l["ai"]:
				_viewer = l["id"]
				break
	return _viewer


## Adds every human lord's own lands and their neighbours to what it has explored.
## Returns true if anything new came out of the fog.
func update_explored() -> bool:
	var grew := false
	for l in lords:
		if l["ai"]:
			continue
		var seen: Dictionary = l.get("_seen", {})
		if seen.is_empty():
			for x in l.get("explored", []):
				seen[int(x)] = true
		var more := false
		for p in provinces:
			if p["owner"] != l["id"]:
				continue
			for q in [p["id"]] + p["neighbors"]:
				if not seen.has(q):
					seen[q] = true
					more = true
		l["_seen"] = seen
		if more or not l.has("explored"):
			l["explored"] = seen.keys()
		grew = grew or more
	return grew


func is_explored(lord_id: int, pid: int) -> bool:
	if lord_id < 0 or lord_id >= lords.size():
		return true
	var l: Dictionary = lords[lord_id]
	if not l.has("_seen"):
		update_explored()
	return l.get("_seen", {}).has(pid)


func note_lands() -> void:
	for l in lords:
		var st := stats(l["id"])
		var n := province_count(l["id"])
		st["history"].append(n)
		st["peak_lands"] = maxi(st["peak_lands"], n)


func lord_men(lord_id: int) -> int:
	var n := 0
	for p in provinces:
		if p["owner"] == lord_id:
			n += Battle.total(p["army"])
	return n


func owner_name(o: int) -> String:
	return "Free folk" if o < 0 else "%s of %s" % [lords[o]["name"], lords[o]["house"]]


func season_name() -> String:
	return "%s, Year %d" % [Data.SEASONS[season], year]


func is_winter() -> bool:
	return season == Data.WINTER


## True if an army marching now (led by `hero`, or -1) gets snowbound: in winter
## it can't march again next season. Pathfinder heroes know the passes.
func snow_stops(hero := -1) -> bool:
	return is_winter() and not Heroes.never_snowbound(hero)


func food_upkeep(army: Dictionary) -> float:
	var f := 0.0
	for k in army:
		f += army[k] * Data.unit_any(k)["food"] * 0.25
	return f


func max_recruits(p: Dictionary) -> int:
	return int(p["pop"] * 0.35)


# ---------------------------------------------------------------- economy

func _start_turn_economy(lord_id: int) -> void:
	var lord: Dictionary = lords[lord_id]
	if shaken(lord_id) > 0:
		lord["shaken"] = shaken(lord_id) - 1
		if lord["shaken"] == 0:
			lord.erase("shaken")
			if not lord["ai"]:
				chronicle.append("Your realm has steadied after the fall of your old capital.")
	var income := 0
	for p in provinces:
		if p["owner"] != lord_id:
			continue
		# Armies that marched through winter snow stay put for one more season.
		p["moved"] = p.get("snowbound", false)
		p["snow_rest"] = p["moved"]
		p["snowbound"] = false
		if p.has("siege"):
			continue  # cut off by a siege camp: no harvest, taxes or growth
		var y := province_yield(p, lord_id)
		for r in Data.RESOURCES:
			p[r] += y[r]
		income += y["gold"]
		p["pop"] += y["people"]
	_feed_realm(lord_id)
	if lord["ai"]:
		income = int(income * Data.AI_GOLD_BONUS[difficulty])
	income = int(income * float(lord.get("income", 1.0)))  # campaign handicaps
	if season == Data.AUTUMN and income > 0:
		var harvest := int(income * Data.HARVEST_GOLD)
		income += harvest
		if not lord["ai"]:
			chronicle.append("Autumn harvest fair: the markets bring in %s extra gold." % UIKit.num(harvest))
	lord["gold"] += income
	_stat_add(lord_id, "gold_earned", income)


## What one land makes for `lord_id` in a season (`at_season`, default the current one):
## taxes (before the lord's handicaps and the autumn fair), goods and new people.
## The start of each turn adds exactly this; the realm income screen shows it.
func province_yield(p: Dictionary, lord_id: int, at_season := -1) -> Dictionary:
	var s := season if at_season < 0 else at_season
	var y := {"gold": 0, "food": 0, "wood": 0, "stone": 0, "iron": 0, "people": 0}
	if p.has("siege") or lord_id < 0 or lord_id >= lords.size():
		return y
	var fac := Data.faction(lords[lord_id]["faction"])
	var t: Dictionary = Data.TERRAIN[p["terrain"]]
	var scale: float = p["pop"] / 100.0
	y["food"] = int(t["food"] * scale * [0.9, 1.2, 1.5, 0.3][s])
	y["wood"] = int(t["wood"] * scale)
	y["stone"] = int(t["stone"] * scale)
	y["iron"] = int(t["iron"] * scale)
	y["gold"] = int(p["pop"] * 0.07 * fac["tax"] * Data.CASTLES[p["castle"]]["tax"])
	if p["pop"] < _pop_cap(p) and s != 3:
		y["people"] = mini(int(p["pop"] * 0.04 * fac["growth"]) + 1, _pop_cap(p) - p["pop"])
	return y


## Soldiers and peasants eat. Each province feeds itself first, then the
## lord's other granaries make up any shortfall. A realm-wide shortage is famine.
func _feed_realm(lord_id: int) -> void:
	var owned := lord_provinces(lord_id)
	var short := 0.0
	var surplus := []
	for p in owned:
		var need: float = food_upkeep(p["army"]) + p["pop"] * 0.03
		var n := int(ceil(need))
		if p["food"] >= n:
			p["food"] -= n
			surplus.append(p)
		else:
			short += n - p["food"]
			p["food"] = 0
	for p in surplus:
		if short <= 0:
			break
		var take := mini(p["food"], int(ceil(short)))
		p["food"] -= take
		short -= take
	if short > 0:
		for p in owned:
			for k in p["army"].keys():
				p["army"][k] = int(p["army"][k] * 0.92)
			p["pop"] = maxi(20 * Data.SCALE, int(p["pop"] * 0.97))
			_clean_army(p)
		if not lords[lord_id]["ai"]:
			chronicle.append("Famine! Your granaries are empty and soldiers desert. Keep more food.")


func _pop_cap(p: Dictionary) -> int:
	return ({"plains": 450, "forest": 300, "hills": 300, "mountains": 200, "marsh": 220}[p["terrain"]] + p["castle"] * 60) * Data.SCALE


func _clean_army(p: Dictionary) -> void:
	for k in p["army"].keys():
		if p["army"][k] <= 0:
			p["army"].erase(k)


# ---------------------------------------------------------------- actions

func sell(p: Dictionary, res: String, amount: int) -> int:
	amount = clampi(amount, 0, p[res])
	var gold: int = amount * Data.SELL_PRICE[res]
	p[res] -= amount
	lords[p["owner"]]["gold"] += gold
	state_changed.emit()
	return gold


func hire_cost(fid: String, uid: String, n: int) -> Dictionary:
	var u := Data.unit(fid, uid)
	return {"gold": u["gold"] * n, "iron": u["iron"] * n}


func can_hire(p: Dictionary, uid: String, n: int) -> bool:
	var lord: Dictionary = lords[p["owner"]]
	var c := hire_cost(lord["faction"], uid, n)
	return n > 0 and lord["gold"] >= c["gold"] and p["iron"] >= c["iron"] and n <= max_recruits(p) and not p.has("siege")


func hire(p: Dictionary, uid: String, n: int) -> bool:
	if not can_hire(p, uid, n):
		return false
	var lord: Dictionary = lords[p["owner"]]
	var c := hire_cost(lord["faction"], uid, n)
	lord["gold"] -= c["gold"]
	p["iron"] -= c["iron"]
	p["pop"] -= n
	p["army"][uid] = p["army"].get(uid, 0) + n
	_stat_add(p["owner"], "hired", n)
	state_changed.emit()
	return true


func can_build(p: Dictionary) -> bool:
	if p["castle"] >= Data.CASTLES.size() - 1 or p.has("siege"):
		return false
	var c: Dictionary = Data.CASTLES[p["castle"] + 1]
	return lords[p["owner"]]["gold"] >= c["gold"] and p["wood"] >= c["wood"] and p["stone"] >= c["stone"] and p["iron"] >= c["iron"]


## Wood, stone and iron this land still lacks for its next castle level (resource -> amount).
func build_shortfall(p: Dictionary) -> Dictionary:
	var out := {}
	if p["castle"] >= Data.CASTLES.size() - 1:
		return out
	var c: Dictionary = Data.CASTLES[p["castle"] + 1]
	for r in Data.BUY_PRICE:
		if c[r] > p[r]:
			out[r] = c[r] - p[r]
	return out


## Gold to buy the missing materials for the next castle level from merchants.
func shortfall_cost(p: Dictionary) -> int:
	var short := build_shortfall(p)
	var g := 0
	for r in short:
		g += short[r] * Data.BUY_PRICE[r]
	return g


## True if the lord can afford the castle once the missing materials are bought.
func can_build_buying(p: Dictionary) -> bool:
	if p["castle"] >= Data.CASTLES.size() - 1 or p.has("siege"):
		return false
	var c: Dictionary = Data.CASTLES[p["castle"] + 1]
	return lords[p["owner"]]["gold"] >= c["gold"] + shortfall_cost(p)


## Buys whatever wood, stone and iron is missing, then builds the next castle level.
func build_buying(p: Dictionary) -> bool:
	if not can_build_buying(p):
		return false
	var short := build_shortfall(p)
	var cost := shortfall_cost(p)
	lords[p["owner"]]["gold"] -= cost
	for r in short:
		p[r] += short[r]
	return build(p)


func build(p: Dictionary) -> bool:
	if not can_build(p):
		return false
	var c: Dictionary = Data.CASTLES[p["castle"] + 1]
	lords[p["owner"]]["gold"] -= c["gold"]
	for r in ["wood", "stone", "iron"]:
		p[r] -= c[r]
	p["castle"] += 1
	_stat_add(p["owner"], "castles", 1)
	castle_built.emit(p)
	state_changed.emit()
	return true


## Moves troops between the lord's own provinces. Returns null.
## If the target is hostile, returns a Battle for the caller to run.
## hero_mode: 1 = the hero here marches too, 0 = stays, -1 = auto (see Heroes.follows).
func move_army(src: Dictionary, dst: Dictionary, troops: Dictionary, hero_mode := -1) -> Battle:
	var lord_id: int = src["owner"]
	if src.has("siege") and src != dst:
		return null  # a besieged garrison can only sally out against the camp
	if dst["owner"] == lord_id and dst.has("siege"):
		# Marching into our own besieged land means fighting the camp outside it first.
		var hr := Heroes.follows(src, dst, troops, hero_mode)
		var rb := Siege.relief(lord_id, src, dst, troops, hr)
		var rr := _note_start(lord_id, src, dst, troops)
		if not rr.is_empty():
			rr["kind"] = "attack"
			rr["defender"] = int(dst["siege"]["lord"])
			_pending_attack = rr
		if rb != null and is_ai(lord_id):
			# The computer's marches don't wait for a battle screen: fight it out now.
			rb.resolve_all()
			conclude_battle(rb)
			return null
		return rb
	var rec := _note_start(lord_id, src, dst, troops)
	var hero := Heroes.follows(src, dst, troops, hero_mode)
	for k in troops:
		src["army"][k] = src["army"].get(k, 0) - troops[k]
	_clean_army(src)
	if dst["owner"] == lord_id:
		for k in troops:
			dst["army"][k] = dst["army"].get(k, 0) + troops[k]
		dst["moved"] = true
		if snow_stops(hero):
			dst["snowbound"] = true
		if hero >= 0:
			heroes[hero]["prov"] = dst["id"]
		if not rec.is_empty():
			rec["kind"] = "march"
			rec["after"] = _touched(rec)
			replay.append(rec)
		state_changed.emit()
		return null
	Diplomacy.note_attack(lord_id, dst["owner"])
	var defenders: Dictionary = dst["army"].duplicate()
	if Battle.total(defenders) == 0 and dst["owner"] >= 0:
		defenders = {"militia": int(dst["pop"] / 8.0)}
	var b := Battle.new(lord_id, dst["owner"], dst["id"], src["id"], troops, defenders, dst["castle"], dst["terrain"])
	if hero >= 0:
		heroes[hero]["prov"] = -1  # on the march
	b.set_heroes(hero, Heroes.at(dst["id"]))
	if not rec.is_empty():
		rec["kind"] = "attack"
		rec["defender"] = dst["owner"]
		_pending_attack = rec
	return b


## Applies a finished battle's result to the map.
func conclude_battle(b: Battle) -> void:
	var dst: Dictionary = provinces[b.province_id]
	var src: Dictionary = provinces[b.from_id]
	var att_name: String = owner_name(b.attacker_lord)
	var dfn_name: String = owner_name(b.defender_lord)
	var lost_lord := b.defender_lord
	var att_lost := Battle.total(b.att_start) - Battle.total(b.att)
	var def_lost := Battle.total(b.def_start) - Battle.total(b.def)
	var att_won := b.winner == "attacker"
	_stat_add(b.attacker_lord, "battles_won" if att_won else "battles_lost", 1)
	_stat_add(b.defender_lord, "battles_lost" if att_won else "battles_won", 1)
	_stat_add(b.attacker_lord, "slain", def_lost)
	_stat_add(b.attacker_lord, "fallen", att_lost)
	_stat_add(b.defender_lord, "slain", att_lost)
	_stat_add(b.defender_lord, "fallen", def_lost)
	if b.kind == "relief":
		Siege.conclude_relief(b)
		Heroes.after_battle(b, dst)
		_finish_battle(b)
		return
	if att_won:
		_stat_add(b.attacker_lord, "lands_taken", 1)
		_stat_add(b.defender_lord, "lands_lost", 1)
	var took_capital: bool = att_won and lost_lord >= 0 and lords[lost_lord]["capital"] == dst["id"]
	if b.winner == "attacker":
		dst["owner"] = b.attacker_lord
		dst["army"] = b.att.duplicate()
		_clean_army(dst)
		dst["moved"] = true
		dst["snowbound"] = snow_stops(b.att_hero)
		dst["castle"] = maxi(0, dst["castle"] - 1)
		dst["pop"] = int(dst["pop"] * 0.8)
		var line := "%s seized %s from %s." % [att_name, dst["name"], dfn_name]
		_post(line, b)
		Siege.on_captured(dst)
		if lost_lord >= 0:
			_check_lord(lost_lord)
			if took_capital and open_rules():
				_capital_fell(b.attacker_lord, lost_lord, dst)
	else:
		dst["army"] = b.def.duplicate()
		_clean_army(dst)
		# Survivors limp home if home is still theirs.
		if src["owner"] == b.attacker_lord:
			for k in b.att:
				src["army"][k] = src["army"].get(k, 0) + b.att[k]
			_clean_army(src)
		_post("%s held %s against %s." % [dfn_name, dst["name"], att_name], b)
	Heroes.after_battle(b, dst)
	_finish_battle(b)


func _finish_battle(b: Battle) -> void:
	if not _pending_attack.is_empty() and _pending_attack["to"] == b.province_id:
		_pending_attack["won"] = b.winner == "attacker"
		_pending_attack["lost"] = Battle.total(b.att_start) - Battle.total(b.att)
		_pending_attack["after"] = _touched(_pending_attack)
		replay.append(_pending_attack)
	_pending_attack = {}
	_check_victory()
	battle_concluded.emit(b)
	state_changed.emit()


## Starts a note of an AI lord's move (empty when nobody is watching).
func _note_start(lord_id: int, src: Dictionary, dst: Dictionary, troops: Dictionary) -> Dictionary:
	if not record_ai_turns or lord_id != _ai_acting:
		return {}
	if replay.is_empty() or replay[-1]["lord"] != lord_id:
		# The first move of this lord's turn: keep the whole map as it stood (after their
		# hiring and building), so playback starts from what they really had.
		replay.append({"kind": "start", "lord": lord_id, "from": -1, "to": -1, "map": map_frame()})
	return {"lord": lord_id, "from": src["id"], "to": dst["id"], "men": Battle.total(troops)}


func _touched(rec: Dictionary) -> Dictionary:
	var out := {}
	for id in [rec["from"], rec["to"]]:
		var p: Dictionary = provinces[id]
		out[id] = [p["owner"], p["army"].duplicate(), p["castle"]]
	out["capitals"] = lords.map(func(l): return l["capital"])
	return out


## What the map shows (owners, armies, castles, capitals), to rewind and replay rival turns.
func map_frame() -> Dictionary:
	var out := {}
	for p in provinces:
		out[p["id"]] = [p["owner"], p["army"].duplicate(), p["castle"]]
	out["capitals"] = lords.map(func(l): return l["capital"])
	return out


## Puts a frame (whole or partial) from map_frame() back on the map.
func apply_frame(f: Dictionary) -> void:
	for k in f:
		if k is String:
			continue
		var p: Dictionary = provinces[k]
		p["owner"] = f[k][0]
		p["army"] = f[k][1].duplicate()
		p["castle"] = f[k][2]
	if f.has("capitals"):
		for i in mini(lords.size(), f["capitals"].size()):
			lords[i]["capital"] = f["capitals"][i]
	state_changed.emit()


func _post(line: String, b: Battle) -> void:
	var involves_human: bool = (b.attacker_lord >= 0 and not lords[b.attacker_lord]["ai"]) or (b.defender_lord >= 0 and not lords[b.defender_lord]["ai"])
	if involves_human or b.defender_lord >= 0:
		chronicle.append(line)
	message.emit(line)


## Capitals that matter: the captor plunders the treasury, and the rest of the realm is
## shaken (defenders fight at SHAKEN_DEF strength) for SHAKEN_TURNS of its lord's turns.
func _capital_fell(taker: int, loser: int, p: Dictionary) -> void:
	var lord: Dictionary = lords[loser]
	var loot := int(lord["gold"] * PLUNDER_SHARE)
	lord["gold"] -= loot
	lords[taker]["gold"] += loot
	_stat_add(taker, "gold_earned", loot)
	if not lord["alive"]:
		return
	lord["shaken"] = SHAKEN_TURNS
	var line := "%s took %s, the capital of %s, and carried off %s gold. Their realm is shaken." % [owner_name(taker), p["name"], owner_name(loser), UIKit.num(loot)]
	chronicle.append(line)
	if not lords[taker]["ai"] or not lord["ai"]:
		announcements.append({"kind": "capital", "taker": taker, "loser": loser, "prov": p["id"], "loot": loot, "seat": lord["capital"]})
		announced.emit()


func _check_lord(lord_id: int) -> void:
	var lord: Dictionary = lords[lord_id]
	var owned := lord_provinces(lord_id)
	if owned.is_empty():
		lord["alive"] = false
		chronicle.append("%s has been destroyed!" % owner_name(lord_id))
		Heroes.lord_destroyed(lord_id)
		return
	if provinces[lord["capital"]]["owner"] != lord_id:
		owned.sort_custom(func(a, b): return a["castle"] * 1000 + a["pop"] > b["castle"] * 1000 + b["pop"])
		lord["capital"] = owned[0]["id"]
		chronicle.append("%s flees to a new seat at %s." % [owner_name(lord_id), owned[0]["name"]])


func _check_victory() -> void:
	if not campaign.is_empty():
		var r := Campaign.check()
		if r == 1:
			winner = 0
			return
		if r == -1:
			winner = -3  # campaign chapter failed
		return  # in the campaign only the chapter's own goal (or losing everything) ends the game
	var alive := lords.filter(func(l): return l["alive"])
	if alive.size() == 1:
		winner = alive[0]["id"]
		return
	if victory != "conquest":
		for l in alive:
			if province_count(l["id"]) >= win_target():
				winner = l["id"]
				return
	_update_showdown()
	var had_humans := lords.any(func(l): return not l["ai"])
	if had_humans and lords.all(func(l): return l["ai"] or not l["alive"]):
		winner = -2  # every human lord has fallen


## The final showdown starts when a lord reaches showdown_at() lands and ends when they
## fall well below it (or are destroyed). Only one leader at a time.
func _update_showdown(quiet := false) -> void:
	if not open_rules() or lords.size() < 3:
		showdown = -1
		return
	var at := showdown_at()
	if showdown >= 0:
		var l: Dictionary = lords[showdown]
		if l["alive"] and province_count(showdown) >= at - SHOWDOWN_SLACK:
			return
		var was := showdown
		showdown = -1
		if not quiet:
			chronicle.append("The alliance against %s breaks apart. Every lord fights for their own crown again." % owner_name(was))
			announcements.append({"kind": "showdown_over", "lord": was})
			announced.emit()
	var lead := -1
	for l in lords:
		if l["alive"] and province_count(l["id"]) >= at and (lead < 0 or province_count(l["id"]) > province_count(lead)):
			lead = l["id"]
	if lead < 0:
		return
	showdown = lead
	if quiet:
		return
	Diplomacy.form_coalition(lead)
	showdowns_seen += 1
	chronicle.append("%s nears victory! The other lords band together against them." % owner_name(lead))
	announcements.append({"kind": "showdown", "lord": lead})
	announced.emit()


# ---------------------------------------------------------------- turns

## Ends the current lord's turn and runs AI lords until a human must act.
## Returns the id of the next human lord, or -1 if the game ended.
func end_turn() -> int:
	replay.clear()
	_pending_attack = {}
	_advance_index()
	return _run_from_current()


func _run_from_current() -> int:
	for _guard in 1000:
		if winner != -1:
			return -1
		var lord: Dictionary = lords[current]
		_start_turn_economy(current)
		Diplomacy.start_turn(current)
		Siege.start_turn(current)
		Heroes.start_turn(current)
		Events.roll(current)
		_check_victory()
		if winner != -1:
			state_changed.emit()
			return -1
		if not lord["ai"]:
			state_changed.emit()
			return current
		Heroes.ai_turn(current)
		_ai_acting = current
		if lord.get("legacy_ai", false):
			load("res://tests/ai_legacy.gd").take_turn(current)
		else:
			Siege.ai_turn(current)
			if winner == -1:
				AI.take_turn(current)
		_ai_acting = -1
		_check_victory()
		if winner != -1:
			state_changed.emit()
			return -1
		_advance_index()
	return -1


func _advance_index() -> void:
	for i in lords.size():
		current += 1
		if current >= lords.size():
			current = 0
			season += 1
			_regrow_free_folk()
			if season > 3:
				season = 0
				year += 1
				note_lands()
		if lords[current]["alive"]:
			return


func _regrow_free_folk() -> void:
	for p in provinces:
		if p["owner"] == -1:
			p["army"]["militia"] = mini(_militia_for(p), p["army"].get("militia", 0) + 4 * Data.SCALE)


func human_count() -> int:
	return lords.filter(func(l): return not l["ai"] and l["alive"]).size()


# ---------------------------------------------------------------- save / load

func save_game() -> bool:
	var dyn := []
	for p in provinces:
		var pd := {"owner": p["owner"], "pop": p["pop"], "food": p["food"], "wood": p["wood"], "stone": p["stone"], "iron": p["iron"], "army": p["army"], "castle": p["castle"], "moved": p["moved"], "snowbound": p.get("snowbound", false)}
		if p.has("siege"):
			pd["siege"] = Siege.to_save(p)
		dyn.append(pd)
	var ls := []
	for l in lords:
		var c: Dictionary = l.duplicate()
		c.erase("_seen")
		c["color"] = l["color"].to_html()
		ls.append(c)
	var data := {"version": 2, "lords": ls, "provinces": dyn, "current": current, "season": season, "year": year, "difficulty": difficulty,
		"heroes": heroes, "pending_events": pending_events, "campaign": campaign, "diplo": diplo,
		"victory": victory, "showdown": showdown}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	Platform.cloud_push(SAVE_PATH)
	return true


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func load_game() -> bool:
	if not has_save():
		return false
	var d = JSON.parse_string(FileAccess.open(SAVE_PATH, FileAccess.READ).get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return false
	load_map_data()
	lords.clear()
	for l in d["lords"]:
		l["color"] = Color.html(l["color"])
		for k in ["id", "gold", "capital"]:
			l[k] = int(l[k])
		lords.append(l)
		stats(lords.size() - 1)
	for i in provinces.size():
		var s: Dictionary = d["provinces"][i]
		var p: Dictionary = provinces[i]
		for k in ["owner", "pop", "food", "wood", "stone", "iron", "castle"]:
			p[k] = int(s[k])
		p["moved"] = s["moved"]
		p["snowbound"] = bool(s.get("snowbound", false))  # older saves have no snow
		var army := {}
		for k in s["army"]:
			army[k] = int(s["army"][k])
		p["army"] = army
		Siege.from_save(p, s.get("siege", null))
	current = int(d["current"])
	season = int(d["season"])
	year = int(d["year"])
	difficulty = int(d["difficulty"])
	heroes.clear()
	for h in d.get("heroes", []):
		for k in ["lord", "prov", "level", "xp"]:
			h[k] = int(h[k])
		h["skills"] = Array(h.get("skills", []))
		h["picks"] = Array(h.get("picks", []))
		if h.has("back_in"):
			h["back_in"] = int(h["back_in"])
		heroes.append(h)
	# Heroes from saves made before skills existed learn the ones their level earned.
	for i in heroes.size():
		var h: Dictionary = heroes[i]
		while h["skills"].size() + h["picks"].size() < h["level"] - 1:
			var offer := Heroes.skill_offer(i)
			if offer.is_empty():
				break
			h["skills"].append(offer[0])
	pending_events.clear()
	for e in d.get("pending_events", []):
		e["lord"] = int(e["lord"])
		e["prov"] = int(e["prov"])
		pending_events.append(e)
	diplo = {}
	Diplomacy.from_save(d.get("diplo", {}))
	campaign = d.get("campaign", {})
	for k in campaign:
		campaign[k] = int(campaign[k])
	# Saves from before victory modes are normal games.
	victory = str(d.get("victory", "normal"))
	if not victory in VICTORY_MODES:
		victory = "normal"
	showdown = int(d.get("showdown", -1))
	announcements.clear()
	for l in lords:
		if l.has("shaken"):
			l["shaken"] = int(l["shaken"])
	if showdown < 0 or showdown >= lords.size():
		showdown = -1
		_update_showdown(true)  # old saves: pick up a leader already over the line, quietly
	# Saves from before signature heroes: every living lord gets their race's leader.
	if campaign.is_empty():
		for l in lords:
			if l["alive"]:
				Heroes.ensure_signature(l["id"])
	winner = -1
	chronicle.clear()
	in_game = true
	state_changed.emit()
	return true
