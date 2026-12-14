class_name AI
## Computer lord behaviour. Simple but purposeful:
## sell surplus, fortify, recruit on the frontier, attack weak neighbours,
## and march idle interior armies towards the front.


static func take_turn(lord_id: int) -> void:
	var lord: Dictionary = Game.lords[lord_id]
	var owned := Game.lord_provinces(lord_id)
	_sell_surplus(owned)
	_build(lord_id, owned)
	_recruit(lord_id, owned)
	_attack(lord_id)
	_consolidate(lord_id)


static func _is_frontier(p: Dictionary) -> bool:
	for n in p["neighbors"]:
		if Game.provinces[n]["owner"] != p["owner"]:
			return true
	return false


static func _threat(p: Dictionary) -> float:
	var t := 0.0
	for n in p["neighbors"]:
		var q: Dictionary = Game.provinces[n]
		if q["owner"] >= 0 and q["owner"] != p["owner"]:
			t += Battle.strength(q["army"])
	return t


static func _sell_surplus(owned: Array) -> void:
	for p in owned:
		var keep_food := int(Game.food_upkeep(p["army"]) * 6 + p["pop"] * 0.3)
		if p["food"] > keep_food:
			Game.sell(p, "food", p["food"] - keep_food)
		if p["wood"] > 40:
			Game.sell(p, "wood", p["wood"] - 40)
		if p["stone"] > 110:
			Game.sell(p, "stone", p["stone"] - 110)
		if p["iron"] > 40:
			Game.sell(p, "iron", p["iron"] - 40)


static func _build(lord_id: int, owned: Array) -> void:
	var lord: Dictionary = Game.lords[lord_id]
	var cap: Dictionary = Game.provinces[lord["capital"]]
	if cap["owner"] == lord_id and lord["gold"] > 250 and Game.can_build(cap):
		Game.build(cap)
	for p in owned:
		if p["castle"] == 0 and _threat(p) > 60 and lord["gold"] > 160 and Game.can_build(p):
			Game.build(p)


static func _recruit(lord_id: int, owned: Array) -> void:
	var lord: Dictionary = Game.lords[lord_id]
	var units: Array = Data.faction(lord["faction"])["units"]
	var frontier := owned.filter(func(x): return _is_frontier(x))
	if frontier.is_empty():
		frontier = owned
	# Recruit where the threat is greatest and the people are many.
	frontier.sort_custom(func(a, b): return _threat(a) + a["pop"] > _threat(b) + b["pop"])
	var targets := frontier.slice(0, 6)
	var reserve := int(lord["gold"] * 0.15)
	for idx in targets.size():
		var p: Dictionary = targets[idx]
		var spendable: int = lord["gold"] - reserve
		if spendable <= 10:
			break
		# Earlier (more threatened) provinces get a bigger share.
		var share := int(spendable * (0.5 if idx < targets.size() - 1 else 1.0))
		# Mix: mostly line troops, some ranged, a few heavies.
		var plan := [[0, 0.35], [1, 0.25], [3, 0.2], [2, 0.1], [4, 0.1]]
		for entry in plan:
			var u: Dictionary = units[entry[0]]
			var n := int(share * entry[1] / u["gold"])
			n = mini(n, Game.max_recruits(p))
			if u["iron"] > 0 and u["iron"] * n > p["iron"]:
				n = int(p["iron"] / u["iron"])
			if n > 0 and Game.can_hire(p, u["id"], n):
				Game.hire(p, u["id"], n)


static func _defence_estimate(q: Dictionary) -> float:
	var army: Dictionary = q["army"]
	if Battle.total(army) == 0 and q["owner"] >= 0:
		army = {"militia": int(q["pop"] / 8.0)}
	return Battle.strength(army) * Data.CASTLES[q["castle"]]["def"] * (1.0 + Data.TERRAIN[q["terrain"]]["def"])


static func _attack(lord_id: int) -> void:
	var ratio: float = Data.AI_ATTACK_RATIO[Game.difficulty]
	var owned := Game.lord_provinces(lord_id)
	owned.sort_custom(func(a, b): return Battle.strength(a["army"]) > Battle.strength(b["army"]))
	for p in owned:
		if p["owner"] != lord_id or p["moved"] or Battle.total(p["army"]) < 10:
			continue
		var best = null
		var best_score := -INF
		var my := Battle.strength(p["army"])
		for n in p["neighbors"]:
			var q: Dictionary = Game.provinces[n]
			if q["owner"] == lord_id:
				continue
			var d := _defence_estimate(q)
			if my * 0.85 < d * ratio:
				continue
			# Prefer weak, populous, and enemy-capital targets.
			var score: float = q["pop"] * 0.5 - d + (300.0 if q["owner"] >= 0 and Game.lords[q["owner"]]["capital"] == q["id"] else 0.0)
			if score > best_score:
				best_score = score
				best = q
		if best == null:
			continue
		# Leave a small garrison if this province is itself exposed.
		var troops := {}
		var keep := 0.2 if _threat(p) > 0 else 0.0
		for k in p["army"]:
			var send := int(p["army"][k] * (1.0 - keep))
			if send > 0:
				troops[k] = send
		if troops.is_empty():
			continue
		var b := Game.move_army(p, best, troops)
		if b != null:
			b.resolve_all()
			Game.conclude_battle(b)
			if Game.winner != -1:
				return


static func _consolidate(lord_id: int) -> void:
	for p in Game.lord_provinces(lord_id):
		if p["moved"] or _is_frontier(p) or Battle.total(p["army"]) == 0:
			continue
		var step := _step_towards_front(p)
		if step >= 0:
			Game.move_army(p, Game.provinces[step], p["army"].duplicate())


## BFS through own land; returns the first step towards the nearest frontier.
static func _step_towards_front(start: Dictionary) -> int:
	var owner: int = start["owner"]
	var prev := {start["id"]: -1}
	var queue := [start["id"]]
	while not queue.is_empty():
		var cur: int = queue.pop_front()
		var cp: Dictionary = Game.provinces[cur]
		if cur != start["id"] and _is_frontier(cp):
			var s := cur
			while prev[s] != start["id"]:
				s = prev[s]
			return s
		for n in cp["neighbors"]:
			if not prev.has(n) and Game.provinces[n]["owner"] == owner:
				prev[n] = cur
				queue.append(n)
	return -1
