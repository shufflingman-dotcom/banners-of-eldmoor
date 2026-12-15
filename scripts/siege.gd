class_name Siege
extends RefCounted
## Sieges: an army can camp outside a walled province instead of storming it.
##
## province["siege"] = {lord, army, from, turns, need, owner}
##   lord   the besieger;  army  the troops in the camp;  from  where they came from
##   turns  seasons the camp has stood;  need  seasons until the walls are breached
##   owner  who held the castle when the siege began (if that changes, the siege ends)
##
## Each of the besieger's turns: the garrison goes hungry (loses men), the camp loses a
## few to sickness, and the walls crumble. Once breached, the camp can storm the castle
## with no wall bonus at all. The besieged land is cut off: no taxes, harvest or hiring,
## and its garrison may not march away, only sally out against the camp. Any army of the
## owner marching in from next door fights the camp first, to break the siege.
## Storming at once (the old way) is still allowed, against the full walls.

## Seasons to breach, by castle level (Palisade, Keep, Citadel). Men build better walls: +1.
const TURNS := [0, 1, 2, 3]
const GARRISON_LOSS := 0.12
const CAMP_LOSS := 0.03


static func of(p: Dictionary) -> Dictionary:
	var s = p.get("siege", {})
	return s if typeof(s) == TYPE_DICTIONARY else {}


static func is_besieged(p: Dictionary) -> bool:
	return not of(p).is_empty()


static func turns_needed(p: Dictionary) -> int:
	var n: int = TURNS[clampi(p["castle"], 0, TURNS.size() - 1)]
	if n > 0 and p["owner"] >= 0 and Data.faction(Game.lords[p["owner"]]["faction"])["castle_bonus"] >= 0.2:
		n += 1
	return n


## Seasons until the walls fall (0 = breached).
static func walls_left(p: Dictionary) -> int:
	var s := of(p)
	if s.is_empty():
		return turns_needed(p)
	return maxi(0, int(s["need"]) - int(s["turns"]))


static func breached(p: Dictionary) -> bool:
	return is_besieged(p) and walls_left(p) == 0


## May `lord_id` lay siege to `p`? (Walls, an owner, and nobody camped there yet.)
static func can_besiege(lord_id: int, p: Dictionary) -> bool:
	return p["castle"] > 0 and p["owner"] >= 0 and p["owner"] != lord_id and not is_besieged(p)


## The besieger's camp outside `p`, as the player sees it.
static func describe(p: Dictionary) -> String:
	var s := of(p)
	if s.is_empty():
		return ""
	var left := walls_left(p)
	var walls := "The walls are breached!" if left == 0 else "The walls hold %d more season%s." % [left, "" if left == 1 else "s"]
	return "Besieged by %s with %s men. %s" % [Game.owner_name(int(s["lord"])), UIKit.num(Battle.total(s["army"])), walls]


## Every siege a lord is running: Array of provinces.
static func camps_of(lord_id: int) -> Array:
	return Game.provinces.filter(func(p): return int(of(p).get("lord", -9)) == lord_id)


## Lord's own provinces under siege.
static func besieged_lands(lord_id: int) -> Array:
	return Game.provinces.filter(func(p): return p["owner"] == lord_id and is_besieged(p))


# ------------------------------------------------------------ actions

## Moves `troops` out of `src` into a camp outside `dst`.
static func start(lord_id: int, src: Dictionary, dst: Dictionary, troops: Dictionary) -> void:
	if not can_besiege(lord_id, dst):
		return
	Diplomacy.note_attack(lord_id, dst["owner"])
	for k in troops:
		src["army"][k] = src["army"].get(k, 0) - troops[k]
		if src["army"][k] <= 0:
			src["army"].erase(k)
	dst["siege"] = {"lord": lord_id, "army": troops.duplicate(), "from": src["id"], "turns": 0, "need": turns_needed(dst), "owner": dst["owner"]}
	var line := "%s lays siege to %s. Its walls will hold %d season%s." % [Game.owner_name(lord_id), dst["name"], dst["siege"]["need"], "" if dst["siege"]["need"] == 1 else "s"]
	if not Game.is_ai(lord_id) or not Game.is_ai(dst["owner"]):
		Game.chronicle.append(line)
	Game.message.emit(line)
	Game.state_changed.emit()


## Breaks camp: the troops go home (or to the nearest land of theirs), or are lost.
static func lift(p: Dictionary, why := "") -> void:
	var s := of(p)
	p.erase("siege")
	if s.is_empty():
		return
	var lord := int(s["lord"])
	var home := _home_for(lord, int(s["from"]), p)
	if home >= 0:
		var h: Dictionary = Game.provinces[home]
		for k in s["army"]:
			h["army"][k] = h["army"].get(k, 0) + int(s["army"][k])
	if why != "" and (not Game.is_ai(lord) or not Game.is_ai(p["owner"])):
		Game.chronicle.append(why)
	Game.state_changed.emit()


static func _home_for(lord: int, from: int, p: Dictionary) -> int:
	if lord < 0 or lord >= Game.lords.size() or not Game.lords[lord]["alive"]:
		return -1
	if from >= 0 and Game.provinces[from]["owner"] == lord:
		return from
	for n in p["neighbors"]:
		if Game.provinces[n]["owner"] == lord:
			return n
	return -1


## The camp storms the castle. Breached walls give no bonus. Returns the Battle to run.
static func assault(p: Dictionary) -> Battle:
	var s := of(p)
	if s.is_empty():
		return null
	var defenders: Dictionary = p["army"].duplicate()
	if Battle.total(defenders) == 0:
		defenders = {"militia": maxi(1, int(p["pop"] / 8.0))}
	var b := Battle.new(int(s["lord"]), p["owner"], p["id"], int(s["from"]), s["army"], defenders, p["castle"], p["terrain"])
	b.kind = "assault"
	if breached(p):
		b.castle_mult = 1.0 + Data.TERRAIN[p["terrain"]]["def"]
	b.set_heroes(-1, Heroes.at(p["id"]))
	# The camp is now fighting; whoever survives a failed storm goes home.
	var from := _home_for(int(s["lord"]), int(s["from"]), p)
	b.from_id = from if from >= 0 else p["id"]
	p.erase("siege")
	Diplomacy.note_attack(int(s["lord"]), p["owner"])
	return b


## The owner's army attacks the camp outside `p` (from `src`, or sallying out of `p`).
static func relief(lord_id: int, src: Dictionary, p: Dictionary, troops: Dictionary, hero := -1) -> Battle:
	var s := of(p)
	if s.is_empty():
		return null
	for k in troops:
		src["army"][k] = src["army"].get(k, 0) - troops[k]
		if src["army"][k] <= 0:
			src["army"].erase(k)
	var b := Battle.new(lord_id, int(s["lord"]), p["id"], src["id"], troops, s["army"], 0, p["terrain"])
	b.kind = "relief"
	if hero >= 0:
		Game.heroes[hero]["prov"] = -1
	b.set_heroes(hero, -1)
	return b


## Applies a relief battle: a win breaks the siege, a loss leaves the camp standing.
static func conclude_relief(b: Battle) -> void:
	var p: Dictionary = Game.provinces[b.province_id]
	var src: Dictionary = Game.provinces[b.from_id]
	var s := of(p)
	if b.winner == "attacker":
		if not s.is_empty():
			s["army"] = b.def.duplicate()
			lift(p)
		for k in b.att:
			p["army"][k] = p["army"].get(k, 0) + b.att[k]
		Game._clean_army(p)
		Game._post("%s broke the siege of %s." % [Game.owner_name(b.attacker_lord), p["name"]], b)
	else:
		if not s.is_empty():
			s["army"] = b.def.duplicate()
			Game._clean_army({"army": s["army"]})
			if Battle.total(s["army"]) == 0:
				p.erase("siege")
		if src["owner"] == b.attacker_lord:
			for k in b.att:
				src["army"][k] = src["army"].get(k, 0) + b.att[k]
			Game._clean_army(src)
		Game._post("The siege of %s holds against %s." % [p["name"], Game.owner_name(b.attacker_lord)], b)


## A province changed hands: the camp outside it moves in (if it was the winner's) or goes home.
static func on_captured(p: Dictionary) -> void:
	var s := of(p)
	if s.is_empty():
		return
	if int(s["lord"]) == p["owner"]:
		p.erase("siege")
		for k in s["army"]:
			p["army"][k] = p["army"].get(k, 0) + int(s["army"][k])
	else:
		lift(p)


# ------------------------------------------------------------ turns

## At the start of `lord_id`'s turn: its camps tighten the noose.
static func start_turn(lord_id: int) -> void:
	for p in Game.provinces:
		var s := of(p)
		if s.is_empty():
			continue
		var by := int(s["lord"])
		if by >= Game.lords.size() or not Game.lords[by]["alive"]:
			p.erase("siege")
			continue
		if p["owner"] == by:
			on_captured(p)
			continue
		if p["owner"] != int(s.get("owner", p["owner"])) or p["castle"] <= 0:
			lift(p, "The siege of %s is over: the land changed hands." % p["name"])
			continue
		if by != lord_id:
			continue
		s["turns"] = int(s["turns"]) + 1
		for k in s["army"].keys():
			s["army"][k] = int(s["army"][k] * (1.0 - CAMP_LOSS))
			if s["army"][k] <= 0:
				s["army"].erase(k)
		if Battle.total(s["army"]) == 0:
			p.erase("siege")
			continue
		for k in p["army"].keys():
			p["army"][k] = int(p["army"][k] * (1.0 - GARRISON_LOSS))
		Game._clean_army(p)
		p["pop"] = maxi(20 * Data.SCALE, int(p["pop"] * 0.95))
		var human := not Game.is_ai(by) or not Game.is_ai(p["owner"])
		if human:
			var left := walls_left(p)
			if left == 0:
				Game.chronicle.append("The walls of %s are breached! %s" % [p["name"], "Storm the castle now." if not Game.is_ai(by) else "The enemy will storm it."])
			else:
				Game.chronicle.append("The siege of %s goes on: hunger thins the garrison, the walls hold %d more season%s." % [p["name"], left, "" if left == 1 else "s"])


## The computer's sieges: break sieges of its own lands, storm breached walls, lay new ones.
static func ai_turn(lord_id: int) -> void:
	# 1. Break sieges of our own lands when we can.
	for p in besieged_lands(lord_id):
		var s := of(p)
		var camp := Battle.strength(s["army"])
		var best: Dictionary = {}
		var best_str := camp * 1.4
		for src in [p] + p["neighbors"].map(func(n): return Game.provinces[n]):
			if src["owner"] != lord_id or (src != p and (src["moved"] or is_besieged(src))):
				continue
			var st := Battle.strength(src["army"])
			if st > best_str:
				best_str = st
				best = src
		if best.is_empty():
			continue
		var troops: Dictionary = best["army"].duplicate()
		var b := relief(lord_id, best, p, troops, Heroes.at(best["id"]) if best != p else -1)
		if b:
			b.resolve_all()
			Game.conclude_battle(b)
			if Game.winner != -1:
				return
	# 2. Our camps: storm breached walls (or strong enough to storm now), give up hopeless ones.
	for p in camps_of(lord_id):
		var s := of(p)
		var mine := Battle.strength(s["army"])
		var theirs := Battle.strength(p["army"]) if Battle.total(p["army"]) > 0 else Battle.strength({"militia": int(p["pop"] / 8.0)})
		var walls: float = 1.0 if breached(p) else Data.CASTLES[p["castle"]]["def"]
		if mine > theirs * walls * 1.3:
			var b := assault(p)
			if b:
				b.resolve_all()
				Game.conclude_battle(b)
				if Game.winner != -1:
					return
		elif mine < theirs * 0.6:
			lift(p, "%s gives up the siege of %s." % [Game.owner_name(lord_id), p["name"]])
	# 3. Lay one new siege where storming looks too costly but the garrison can be starved.
	if not camps_of(lord_id).is_empty():
		return
	var best_q: Dictionary = {}
	var best_src: Dictionary = {}
	var best_v := 0.0
	for src in Game.lord_provinces(lord_id):
		if src["moved"] or is_besieged(src) or Battle.total(src["army"]) < 10 * Data.SCALE:
			continue
		var send := Battle.strength(src["army"]) * 0.7
		for n in src["neighbors"]:
			var q: Dictionary = Game.provinces[n]
			if not can_besiege(lord_id, q) or not Diplomacy.can_attack(lord_id, q["owner"]):
				continue
			var d: float = Battle.strength(q["army"]) * (1.0 + Data.TERRAIN[q["terrain"]]["def"])
			var walls: float = Data.CASTLES[q["castle"]]["def"]
			if send < d * 1.3 or send > d * walls * 1.6:
				continue  # too weak even for open ground, or strong enough to just storm it
			var v: float = 1.0 + q["castle"] + (3.0 if Game.lords[q["owner"]]["capital"] == q["id"] else 0.0)
			if v > best_v:
				best_v = v
				best_q = q
				best_src = src
	if best_q.is_empty():
		return
	var troops := {}
	for k in best_src["army"]:
		var n := int(best_src["army"][k] * 0.7)
		if n > 0:
			troops[k] = n
	start(lord_id, best_src, best_q, troops)
	best_src["moved"] = true


# ------------------------------------------------------------ save

static func to_save(p: Dictionary):
	return of(p).duplicate(true) if is_besieged(p) else null


static func from_save(p: Dictionary, s) -> void:
	p.erase("siege")
	if typeof(s) != TYPE_DICTIONARY or s.is_empty():
		return
	var army := {}
	for k in s.get("army", {}):
		army[k] = int(s["army"][k])
	p["siege"] = {"lord": int(s["lord"]), "army": army, "from": int(s.get("from", -1)), "turns": int(s.get("turns", 0)),
		"need": int(s.get("need", 1)), "owner": int(s.get("owner", p["owner"]))}
