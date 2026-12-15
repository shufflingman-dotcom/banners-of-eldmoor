class_name AI
## Computer lords.
##
## Each turn a lord:
##   1. keeps enough food for the coming winter and sells the rest,
##   2. fortifies its capital and its most threatened border provinces,
##   3. recruits where the danger is, with a unit mix that answers the enemy,
##   4. attacks only when a quick war-game says it will probably win,
##      preferring rich, weak, capital and "rounding off" targets, and
##      combines several border armies against a target none could take alone,
##   5. sends idle troops from the interior to the border that needs them most.
##
## Difficulty changes how sure it must be before attacking and its income
## (Data.AI_GOLD_BONUS). Easy lords also skip the war-game and guess.
##
## War fever: a lord whose realm has stopped growing (or who sits on a fat treasury)
## grows bolder: it needs worse odds to attack, keeps fewer men at home and raises
## troops in every province, so long games don't freeze into a stalemate.
## In the final showdown (Game.showdown) everyone else turns on the leader and the
## allies leave each other alone while they share a border with the leader.

const WIN_CHANCE := [0.85, 0.65, 0.55]  # needed odds before attacking, by difficulty
const SIM_TRIALS := 3
const FEVER_AFTER := 4  # seasons without new land before war fever starts
const FEVER_FULL := 12  # further seasons until it is at full strength


static func take_turn(lord_id: int) -> void:
	var owned := Game.lord_provinces(lord_id)
	if owned.is_empty():
		return
	_note_growth(lord_id, owned.size())
	Diplomacy.ai_turn(lord_id)
	_sell_surplus(lord_id, owned)
	_build(lord_id, owned)
	_recruit(lord_id, owned)
	_attack(lord_id)
	if Game.winner != -1:
		return
	if Game.difficulty > 0:
		_combined_assaults(lord_id)
		if Game.winner != -1:
			return
	_reinforce(lord_id)


# ------------------------------------------------------------ helpers

## Counts the lord's seasons without new land (kept in the save as "ai_still").
static func _note_growth(lord_id: int, lands: int) -> void:
	var lord: Dictionary = Game.lords[lord_id]
	var last := int(lord.get("ai_last", 0))
	lord["ai_still"] = 0 if lands > last else int(lord.get("ai_still", 0)) + 1
	lord["ai_last"] = lands


## 0 (calm) to 1 (desperate to break the deadlock).
static func fever(lord_id: int) -> float:
	var lord: Dictionary = Game.lords[lord_id]
	var f := clampf((int(lord.get("ai_still", 0)) - FEVER_AFTER) / float(FEVER_FULL), 0.0, 1.0)
	# A hoard of gold is no use in the vaults.
	f = maxf(f, clampf((lord["gold"] - 1500.0 * Data.SCALE) / (6000.0 * Data.SCALE), 0.0, 0.7))
	return f


## Odds this lord needs before attacking lord `foe`'s land.
static func _need_odds(lord_id: int, foe: int) -> float:
	var need: float = WIN_CHANCE[Game.difficulty] + _winter_caution() - 0.2 * fever(lord_id)
	if foe >= 0 and foe == Game.showdown and lord_id != foe:
		need -= 0.1  # the whole realm is at stake
	return maxf(need, 0.4)


## True if this lord leaves `q` alone: an ally in the showdown, while there is a
## border with the leader to fight on instead.
static func _spares(lord_id: int, q: Dictionary) -> bool:
	if not Diplomacy.can_attack(lord_id, q["owner"]):
		return true  # a truce or alliance: the AI keeps its word
	if not Game.allied(lord_id, q["owner"]):
		return false
	return _borders(lord_id, Game.showdown)


static func _borders(lord_id: int, other: int) -> bool:
	for p in Game.provinces:
		if p["owner"] != lord_id:
			continue
		for n in p["neighbors"]:
			if Game.provinces[n]["owner"] == other:
				return true
	return false


static func _is_frontier(p: Dictionary) -> bool:
	for n in p["neighbors"]:
		if Game.provinces[n]["owner"] != p["owner"]:
			return true
	return false


## Strength of the enemy lords' armies next to `p` (free folk never attack).
static func _threat(p: Dictionary) -> float:
	var t := 0.0
	var biggest := 0.0
	for n in p["neighbors"]:
		var q: Dictionary = Game.provinces[n]
		if q["owner"] >= 0 and q["owner"] != p["owner"] and not Diplomacy.at_peace(q["owner"], p["owner"]):
			var s := Battle.strength(q["army"])
			t += s
			biggest = maxf(biggest, s)
	# Several neighbours rarely attack together: weight the biggest stack.
	return biggest + (t - biggest) * 0.35


static func _defence_mult(q: Dictionary) -> float:
	var cb := 0.0
	if q["owner"] >= 0 and q["castle"] > 0:
		cb = Data.faction(Game.lords[q["owner"]]["faction"])["castle_bonus"]
	var m: float = (Data.CASTLES[q["castle"]]["def"] + cb) * (1.0 + Data.TERRAIN[q["terrain"]]["def"])
	if q["owner"] >= 0 and Game.shaken(q["owner"]) > 0:
		m *= Game.SHAKEN_DEF
	return m


static func _defenders(q: Dictionary) -> Dictionary:
	var army: Dictionary = q["army"]
	if Battle.total(army) == 0 and q["owner"] >= 0:
		army = {"militia": int(q["pop"] / 8.0)}
	return army


## How strong `p`'s garrison effectively is, walls and terrain included.
static func _garrison(p: Dictionary) -> float:
	return Battle.strength(p["army"]) * _defence_mult(p)


static func _is_capital(p: Dictionary) -> bool:
	return p["owner"] >= 0 and Game.lords[p["owner"]]["capital"] == p["id"]


## Garrison strength a province wants to keep at home.
static func _wanted_garrison(p: Dictionary) -> float:
	var need := _threat(p) * 0.9
	if _is_capital(p):
		need = maxf(need * 1.2, 40.0 * Data.SCALE)
	return need


# ------------------------------------------------------------ economy

static func _sell_surplus(lord_id: int, owned: Array) -> void:
	var lord: Dictionary = Game.lords[lord_id]
	# Seasons until (and including) the next winter: keep food for all of them.
	var seasons_left: int = [4, 3, 2, 1][Game.season]
	for p in owned:
		var need_per_turn: float = Game.food_upkeep(p["army"]) + p["pop"] * 0.03
		var keep_food := int(need_per_turn * (seasons_left + 1) + 10 * Data.SCALE)
		if p["food"] > keep_food:
			Game.sell(p, "food", p["food"] - keep_food)
		# Hold building materials where a castle might go; sell the rest.
		var builds: bool = _is_capital(p) or _is_frontier(p)
		var keep_wood := (40 if builds else 10) * Data.SCALE
		var keep_stone := (110 if builds else 0) * Data.SCALE
		if p["wood"] > keep_wood:
			Game.sell(p, "wood", p["wood"] - keep_wood)
		if p["stone"] > keep_stone:
			Game.sell(p, "stone", p["stone"] - keep_stone)
		# Iron feeds the best troops; only sell a real hoard, or when broke.
		var keep_iron := (60 if lord["gold"] > 40 * Data.SCALE else 15) * Data.SCALE
		if p["iron"] > keep_iron:
			Game.sell(p, "iron", p["iron"] - keep_iron)


static func _build(lord_id: int, owned: Array) -> void:
	var lord: Dictionary = Game.lords[lord_id]
	var cap: Dictionary = Game.provinces[lord["capital"]]
	if cap["owner"] == lord_id and Game.can_build_buying(cap):
		var nx: Dictionary = Data.CASTLES[cap["castle"] + 1]
		if lord["gold"] > nx["gold"] + Game.shortfall_cost(cap) + 120 * Data.SCALE:
			Game.build_buying(cap)
	# Fortify the most valuable threatened border provinces.
	var exposed := owned.filter(func(p): return p["castle"] < 2 and _threat(p) > _garrison(p) * 0.8 and _threat(p) > 40 * Data.SCALE)
	exposed.sort_custom(func(a, b): return a["pop"] > b["pop"])
	# A rich lord walls its populous provinces too: castles raise taxes.
	if lord["gold"] > 900 * Data.SCALE:
		var rest := owned.filter(func(p): return p["castle"] < 2 and not p in exposed)
		rest.sort_custom(func(a, b): return a["pop"] > b["pop"])
		exposed.append_array(rest.slice(0, 3))
	for p in exposed.slice(0, 5):
		if not Game.can_build_buying(p):
			continue
		# Missing wood or stone is bought from merchants, but only with gold to spare.
		var nx: Dictionary = Data.CASTLES[p["castle"] + 1]
		if lord["gold"] > nx["gold"] + Game.shortfall_cost(p) * 2 + 80 * Data.SCALE:
			Game.build_buying(p)


## Gold value of each unit's battle strength; used to pick efficient troops.
## When the treasury is full, men (not gold) are the limit: favour strength per man.
static func _efficiency(u: Dictionary, rich: bool) -> float:
	var s := Battle.strength({u["id"]: 1})
	if rich:
		return s / (1.0 + u["iron"] * 0.5)
	return s / float(u["gold"] + u["iron"] * 4)


## Recruiting weights per unit slot, answering what the enemy fields.
static func _unit_plan(lord_id: int, near: Dictionary, rich: bool) -> Array:
	var units: Array = Data.faction(Game.lords[lord_id]["faction"])["units"]
	var enemy_cav := 0.0
	var enemy_rng := 0.0
	var enemy_tot := 0.0
	for n in near:
		var q: Dictionary = Game.provinces[n]
		for k in q["army"]:
			var r: String = Data.unit_any(k)["role"]
			var c: float = q["army"][k]
			enemy_tot += c
			if r == "cavalry":
				enemy_cav += c
			elif r == "ranged":
				enemy_rng += c
	var cav_share := enemy_cav / enemy_tot if enemy_tot > 0 else 0.0
	var rng_share := enemy_rng / enemy_tot if enemy_tot > 0 else 0.0
	var plan := []
	var total_w := 0.0
	for i in units.size():
		var u: Dictionary = units[i]
		var w := _efficiency(u, rich)
		match u["role"]:
			"pike":
				w *= 0.7 + cav_share * 2.0
			"cavalry":
				w *= 0.6 + rng_share * 1.5
			"ranged":
				w *= 0.9
		plan.append([i, w])
		total_w += w
	for e in plan:
		e[1] /= total_w
	plan.sort_custom(func(a, b): return a[1] > b[1])
	return plan


static func _recruit(lord_id: int, owned: Array) -> void:
	var lord: Dictionary = Game.lords[lord_id]
	var units: Array = Data.faction(lord["faction"])["units"]
	var frontier := owned.filter(func(x): return _is_frontier(x))
	if frontier.is_empty():
		frontier = owned
	# Need: missing garrison first, then populous staging grounds next to weak prey.
	var need := {}
	for p in frontier:
		var deficit := maxf(0.0, _wanted_garrison(p) - _garrison(p))
		var prey := 0.0
		for n in p["neighbors"]:
			var q: Dictionary = Game.provinces[n]
			if q["owner"] != lord_id:
				prey = maxf(prey, q["pop"] / (1.0 + Battle.strength(_defenders(q)) * _defence_mult(q) * 0.05 / Data.SCALE))
		need[p["id"]] = deficit * 2.0 + prey + p["pop"] * 0.1
	frontier.sort_custom(func(a, b): return need[a["id"]] > need[b["id"]])
	var rich: bool = lord["gold"] > 600 * Data.SCALE
	var targets := frontier if rich else frontier.slice(0, 5)
	if rich and fever(lord_id) > 0.0:
		# Raise men in the heartland too; _reinforce marches them to the front.
		var inner := owned.filter(func(x): return not x in frontier)
		inner.sort_custom(func(a, b): return a["pop"] > b["pop"])
		targets = targets + inner
	# Keep a reserve for walls.
	var reserve := int(lord["gold"] * 0.12)
	for idx in targets.size():
		var p: Dictionary = targets[idx]
		var spendable: int = lord["gold"] - reserve
		if spendable <= 8 * Data.SCALE:
			break
		var share := int(spendable * (0.55 if idx < targets.size() - 1 else 1.0))
		# Don't strip the land bare: leave people to farm and pay taxes.
		var men_left: int = Game.max_recruits(p) if rich else mini(Game.max_recruits(p), int(p["pop"] * 0.25))
		for entry in _unit_plan(lord_id, _enemy_neighbours(p), rich):
			var u: Dictionary = units[entry[0]]
			var n := int(share * entry[1] / u["gold"])
			n = mini(n, men_left)
			if u["iron"] > 0:
				n = mini(n, int(p["iron"] / u["iron"]))
			if n > 0 and Game.can_hire(p, u["id"], n):
				Game.hire(p, u["id"], n)
				men_left -= n


static func _enemy_neighbours(p: Dictionary) -> Dictionary:
	var d := {}
	for n in p["neighbors"]:
		if Game.provinces[n]["owner"] != p["owner"]:
			d[n] = true
	return d


# ------------------------------------------------------------ war

## Odds that `troops` take `q`, from a few quick simulated battles.
static func _win_odds(lord_id: int, src: Dictionary, q: Dictionary, troops: Dictionary) -> float:
	var wins := 0
	var defenders := _defenders(q)
	for _i in SIM_TRIALS:
		var b := Battle.new(lord_id, q["owner"], q["id"], src["id"], troops, defenders, q["castle"], q["terrain"])
		b.resolve_all()
		if b.winner == "attacker":
			wins += 1
	return float(wins) / SIM_TRIALS


static func _target_value(lord_id: int, q: Dictionary) -> float:
	var v: float = q["pop"] * 0.5 / Data.SCALE + 20.0
	var t: Dictionary = Data.TERRAIN[q["terrain"]]
	v += (t["iron"] * 4 + t["stone"] * 2 + t["food"]) * 1.5
	if _is_capital(q):
		v += 250.0
	# Rounding off the realm: targets mostly surrounded by our land are safer to hold.
	var ours := 0
	for n in q["neighbors"]:
		if Game.provinces[n]["owner"] == lord_id:
			ours += 1
	v += 25.0 * ours / maxf(1, q["neighbors"].size()) * 4.0
	if q["owner"] >= 0:
		var foe: Dictionary = Game.lords[q["owner"]]
		# Gang up on whoever is winning, and finish off the dying.
		var foe_land := Game.province_count(q["owner"])
		if foe_land > Game.provinces.size() * 0.35:
			v += 80.0
		if foe_land <= 3:
			v += 120.0
		if not foe["ai"]:
			v += 15.0 * Game.difficulty
		if q["owner"] == Game.showdown and lord_id != Game.showdown:
			v += 200.0  # stop them before they win
		if Game.shaken(q["owner"]) > 0:
			v += 60.0  # strike while their realm reels
	return v


static func _troops_to_send(p: Dictionary) -> Dictionary:
	# Keep enough at home to deter the strongest neighbour.
	var keep_frac := 0.0
	var home := Battle.strength(p["army"])
	if home > 0:
		var want := _wanted_garrison(p) / _defence_mult(p)
		keep_frac = clampf(want / home, 0.0, 0.6 - 0.3 * fever(p["owner"]))
	var troops := {}
	for k in p["army"]:
		var send := int(p["army"][k] * (1.0 - keep_frac))
		if send > 0:
			troops[k] = send
	return troops


static func _attack(lord_id: int) -> void:
	var owned := Game.lord_provinces(lord_id)
	owned.sort_custom(func(a, b): return Battle.strength(a["army"]) > Battle.strength(b["army"]))
	for p in owned:
		if p["owner"] != lord_id or p["moved"] or Battle.total(p["army"]) < 8 * Data.SCALE:
			continue
		var troops := _troops_to_send(p)
		if Battle.total(troops) < 6 * Data.SCALE:
			continue
		var my := Battle.strength(troops)
		var best = null
		var best_score := -INF
		for n in p["neighbors"]:
			var q: Dictionary = Game.provinces[n]
			if q["owner"] == lord_id or _spares(lord_id, q):
				continue
			var need_odds := _need_odds(lord_id, q["owner"])
			var d := Battle.strength(_defenders(q)) * _defence_mult(q)
			# Cheap filter before the war-game.
			if my < d * 0.7:
				continue
			var odds: float
			if Game.difficulty == 0:
				odds = 1.0 if my * 0.85 > d * 1.9 else 0.0
			else:
				odds = _win_odds(lord_id, p, q, troops)
			if odds < need_odds:
				continue
			var score := _target_value(lord_id, q) * odds - d * 0.4 / Data.SCALE
			if score > best_score:
				best_score = score
				best = q
		if best == null:
			continue
		var b := Game.move_army(p, best, troops)
		if b != null:
			b.resolve_all()
			Game.conclude_battle(b)
			if Game.winner != -1:
				return


## Several border armies strike the same strong target one after another,
## each wave wearing the defenders down. Breaks stalemates against big garrisons.
static func _combined_assaults(lord_id: int) -> void:
	var seen := {}
	for p in Game.lord_provinces(lord_id):
		for n in p["neighbors"]:
			var q: Dictionary = Game.provinces[n]
			if q["owner"] == lord_id or seen.has(n) or _spares(lord_id, q):
				continue
			seen[n] = true
			var need_odds := _need_odds(lord_id, q["owner"])
			var waves := []
			var total := 0.0
			for m in q["neighbors"]:
				var src: Dictionary = Game.provinces[m]
				if src["owner"] != lord_id or src["moved"]:
					continue
				var troops := _troops_to_send(src)
				if Battle.total(troops) < 6 * Data.SCALE:
					continue
				waves.append([src, troops])
				total += Battle.strength(troops)
			if waves.size() < 2 or total < Battle.strength(_defenders(q)) * _defence_mult(q) * 0.8:
				continue
			waves.sort_custom(func(a, b): return Battle.strength(a[1]) > Battle.strength(b[1]))
			if _wave_odds(lord_id, q, waves) < need_odds:
				continue
			for w in waves:
				if q["owner"] == lord_id or w[0]["owner"] != lord_id:
					break
				var b := Game.move_army(w[0], q, w[1])
				if b != null:
					b.resolve_all()
					Game.conclude_battle(b)
					if Game.winner != -1:
						return


static func _wave_odds(lord_id: int, q: Dictionary, waves: Array) -> float:
	var wins := 0
	for _i in SIM_TRIALS:
		var defenders := _defenders(q)
		for w in waves:
			var b := Battle.new(lord_id, q["owner"], q["id"], w[0]["id"], w[1], defenders, q["castle"], q["terrain"])
			b.resolve_all()
			if b.winner == "attacker":
				wins += 1
				break
			defenders = b.def
	return float(wins) / SIM_TRIALS


## Interior troops march toward the border province that most needs them.
static func _reinforce(lord_id: int) -> void:
	var owned := Game.lord_provinces(lord_id)
	var frontier := owned.filter(func(x): return _is_frontier(x))
	if frontier.is_empty():
		return
	var need := {}
	for f in frontier:
		var deficit := _wanted_garrison(f) - _garrison(f)
		# A border next to weak prey is a good staging ground too.
		var prey := 0.0
		for n in f["neighbors"]:
			var q: Dictionary = Game.provinces[n]
			if q["owner"] != lord_id:
				prey = maxf(prey, _target_value(lord_id, q) * Data.SCALE / (1.0 + Battle.strength(_defenders(q)) * _defence_mult(q) * 0.02 / Data.SCALE))
		need[f["id"]] = deficit + prey
	for p in owned:
		if p["moved"] or _is_frontier(p) or Battle.total(p["army"]) == 0:
			continue
		var step := _step_towards_need(p, need)
		if step >= 0:
			Game.move_army(p, Game.provinces[step], p["army"].duplicate())
	# Border armies with nothing to fear may shift to a neighbouring border in need.
	for f in frontier:
		if f["moved"] or Battle.total(f["army"]) == 0 or _is_capital(f):
			continue
		var spare := _garrison(f) - _wanted_garrison(f) * 1.3
		if spare <= 0 or _threat(f) > 0:
			continue
		var best := -1
		var best_need: float = need[f["id"]] + 30.0 * Data.SCALE
		for n in f["neighbors"]:
			if need.has(n) and need[n] > best_need:
				best_need = need[n]
				best = n
		if best >= 0:
			Game.move_army(f, Game.provinces[best], f["army"].duplicate())


## BFS through own land; returns the first step towards the neediest
## frontier province (need discounted by distance), or -1.
static func _step_towards_need(start: Dictionary, need: Dictionary) -> int:
	var owner: int = start["owner"]
	var prev := {start["id"]: -1}
	var dist := {start["id"]: 0}
	var queue := [start["id"]]
	var best := -1
	var best_score := -INF
	while not queue.is_empty():
		var cur: int = queue.pop_front()
		if need.has(cur) and cur != start["id"]:
			var sc: float = need[cur] - dist[cur] * 15.0 * Data.SCALE
			if sc > best_score:
				best_score = sc
				best = cur
			continue  # don't path through the border
		for n in Game.provinces[cur]["neighbors"]:
			if not prev.has(n) and Game.provinces[n]["owner"] == owner:
				prev[n] = cur
				dist[n] = dist[cur] + 1
				queue.append(n)
	if best < 0:
		return -1
	var s := best
	while prev[s] != start["id"]:
		s = prev[s]
	return s


## Winter attacks leave the army snowbound for a season, so only take surer fights.
static func _winter_caution() -> float:
	return 0.05 if Game.snow_stops() else 0.0
