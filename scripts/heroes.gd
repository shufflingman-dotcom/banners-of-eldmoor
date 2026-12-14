class_name Heroes
## Named hero characters who lead armies. Definitions live in data/heroes.json;
## live heroes are dictionaries in Game.heroes:
##   {key, lord, prov, level, xp, alive}

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open("res://data/heroes.json", FileAccess.READ)
		_data = JSON.parse_string(f.get_as_text())
	return _data


static func def(key: String) -> Dictionary:
	for fid in data()["heroes"]:
		for h in data()["heroes"][fid]:
			if h["key"] == key:
				return h
	return {}


static func faction_of(key: String) -> String:
	for fid in data()["heroes"]:
		for h in data()["heroes"][fid]:
			if h["key"] == key:
				return fid
	return ""


static func trait_info(key: String) -> Dictionary:
	return data()["traits"][def(key)["trait"]]


static func display_name(h: Dictionary) -> String:
	return "%s (Lvl %d %s)" % [def(h["key"])["name"], h["level"], trait_info(h["key"])["name"]]


# ------------------------------------------------------------ queries

static func at(prov_id: int) -> int:
	## Index of the living hero standing in a province, or -1.
	for i in Game.heroes.size():
		var h: Dictionary = Game.heroes[i]
		if h["alive"] and h["prov"] == prov_id:
			return i
	return -1


static func of_lord(lord_id: int) -> Array:
	var out := []
	for i in Game.heroes.size():
		var h: Dictionary = Game.heroes[i]
		if h["alive"] and h["lord"] == lord_id:
			out.append(i)
	return out


static func taken(key: String) -> bool:
	for h in Game.heroes:
		if h["alive"] and h["key"] == key:
			return true
	return false


static func available_for(lord_id: int) -> Array:
	## Hero definitions of this lord's race that nobody currently has.
	var fid: String = Game.lords[lord_id]["faction"]
	return data()["heroes"][fid].filter(func(h): return not taken(h["key"]))


static func hire_cost(lord_id: int) -> int:
	return (int(data()["hire_base"]) + int(data()["hire_step"]) * of_lord(lord_id).size()) * Data.SCALE


static func can_hire(lord_id: int) -> bool:
	var lord: Dictionary = Game.lords[lord_id]
	return of_lord(lord_id).size() < int(data()["max_per_lord"]) \
		and not available_for(lord_id).is_empty() \
		and lord["gold"] >= hire_cost(lord_id) \
		and Game.provinces[lord["capital"]]["owner"] == lord_id \
		and at(lord["capital"]) == -1


# ------------------------------------------------------------ changes

static func spawn(key: String, lord_id: int, prov_id: int, level := 1, xp := 0) -> int:
	if key == "" or def(key).is_empty() or taken(key):
		return -1
	Game.heroes.append({"key": key, "lord": lord_id, "prov": prov_id, "level": level, "xp": xp, "alive": true})
	return Game.heroes.size() - 1


static func hire(lord_id: int, key: String) -> int:
	if not can_hire(lord_id):
		return -1
	var lord: Dictionary = Game.lords[lord_id]
	lord["gold"] -= hire_cost(lord_id)
	var idx := spawn(key, lord_id, lord["capital"])
	Game.state_changed.emit()
	return idx


static func join_free(lord_id: int, prov_id: int) -> String:
	## A wandering hero joins for free (events). Returns the hero's name or "".
	var avail := available_for(lord_id)
	if avail.is_empty() or of_lord(lord_id).size() >= int(data()["max_per_lord"]):
		return ""
	var h: Dictionary = avail.pick_random()
	var dest: int = prov_id if at(prov_id) == -1 else Game.lords[lord_id]["capital"]
	if at(dest) != -1:
		for p in Game.lord_provinces(lord_id):
			if at(p["id"]) == -1:
				dest = p["id"]
				break
	if at(dest) != -1:
		return ""
	spawn(h["key"], lord_id, dest)
	return h["name"]


static func gain_xp(idx: int, amount: int) -> void:
	if idx < 0:
		return
	var h: Dictionary = Game.heroes[idx]
	h["xp"] += amount
	var lv: Array = data()["levels"]
	while h["level"] < lv.size() and h["xp"] >= int(lv[h["level"]]):
		h["level"] += 1
		if not Game.lords[h["lord"]]["ai"]:
			Game.chronicle.append("%s has grown in renown and is now level %d!" % [def(h["key"])["name"], h["level"]])


static func kill(idx: int, why: String) -> void:
	var h: Dictionary = Game.heroes[idx]
	h["alive"] = false
	Game.chronicle.append("%s %s" % [def(h["key"])["name"], why])


static func lord_destroyed(lord_id: int) -> void:
	for i in of_lord(lord_id):
		kill(i, "is lost with the fall of their house.")


# ------------------------------------------------------------ battle

## Multiplier a hero gives to troops of `role` on one side of a battle.
static func battle_mult(idx: int, role: String, ranged_volley: bool, attacking: bool) -> float:
	if idx < 0:
		return 1.0
	var h: Dictionary = Game.heroes[idx]
	var m: float = 1.0 + 0.05 * h["level"]
	match def(h["key"])["trait"]:
		"warlord":
			if not ranged_volley and role in ["melee", "pike", "elite"]:
				m += 0.25
		"marksman":
			if ranged_volley:
				m += 0.3
		"rider":
			if not ranged_volley and role == "cavalry":
				m += 0.3
		"raider":
			if attacking:
				m += 0.15
		"steward":
			m += 0.0
	return m


## Extra toughness for the defending side.
static func defence_mult(idx: int) -> float:
	if idx < 0:
		return 1.0
	return 1.25 if def(Game.heroes[idx]["key"])["trait"] == "warden" else 1.0


static func after_battle(b: Battle, plunder_prov: Dictionary) -> void:
	var dst_id := b.province_id
	var attacker_won := b.winner == "attacker"
	# Attacking hero.
	if b.att_hero >= 0 and Game.heroes[b.att_hero]["alive"]:
		var h: Dictionary = Game.heroes[b.att_hero]
		if attacker_won:
			h["prov"] = dst_id
			# Beating a rival lord's army earns more renown than scattering free folk.
			gain_xp(b.att_hero, 2 if b.defender_lord >= 0 else (1 if randf() < 0.5 else 0))
			if def(h["key"])["trait"] == "raider":
				var loot := 20 * Data.SCALE + int(plunder_prov["pop"] * 0.15)
				Game.lords[h["lord"]]["gold"] += loot
				if not Game.lords[h["lord"]]["ai"]:
					Game.chronicle.append("%s plunders %d gold from %s." % [def(h["key"])["name"], loot, plunder_prov["name"]])
		else:
			var src: Dictionary = Game.provinces[b.from_id]
			var survivors := Battle.total(b.att)
			if randf() < (0.15 if survivors > 0 else 0.45) or src["owner"] != h["lord"]:
				kill(b.att_hero, "fell in the attack on %s." % Game.provinces[dst_id]["name"])
			else:
				h["prov"] = b.from_id
	# Defending hero.
	if b.def_hero >= 0 and Game.heroes[b.def_hero]["alive"]:
		var h: Dictionary = Game.heroes[b.def_hero]
		if attacker_won:
			var refuge := _refuge(h["lord"], dst_id)
			if refuge < 0 or randf() < 0.3:
				kill(b.def_hero, "was slain defending %s." % Game.provinces[dst_id]["name"])
			else:
				h["prov"] = refuge
				if not Game.lords[h["lord"]]["ai"]:
					Game.chronicle.append("%s escaped the fall of %s and fled to %s." % [def(h["key"])["name"], Game.provinces[dst_id]["name"], Game.provinces[refuge]["name"]])
		else:
			gain_xp(b.def_hero, 1)


static func _refuge(lord_id: int, from_id: int) -> int:
	if lord_id < 0:
		return -1
	for n in Game.provinces[from_id]["neighbors"]:
		var q: Dictionary = Game.provinces[n]
		if q["owner"] == lord_id and at(n) == -1:
			return n
	for p in Game.lord_provinces(lord_id):
		if at(p["id"]) == -1:
			return p["id"]
	return -1


# ------------------------------------------------------------ turns

static func start_turn(lord_id: int) -> void:
	for i in of_lord(lord_id):
		var h: Dictionary = Game.heroes[i]
		var p: Dictionary = Game.provinces[h["prov"]]
		if p["owner"] != lord_id:
			# Province lost without a fight (e.g. a revolt): fall back home.
			var r := _refuge(lord_id, h["prov"])
			if r < 0:
				kill(i, "has vanished into the wilds.")
				continue
			h["prov"] = r
			p = Game.provinces[r]
		if def(h["key"])["trait"] == "steward":
			p["food"] += (10 + 6 * h["level"]) * Data.SCALE
			p["pop"] += 4 * h["level"] * Data.SCALE


static func ai_turn(lord_id: int) -> void:
	var lord: Dictionary = Game.lords[lord_id]
	if lord["gold"] > hire_cost(lord_id) + 150 * Data.SCALE and can_hire(lord_id) and randf() < 0.35:
		hire(lord_id, available_for(lord_id).pick_random()["key"])
	# Heroes idling in the capital join the biggest frontier army next door.
	for i in of_lord(lord_id):
		var h: Dictionary = Game.heroes[i]
		var p: Dictionary = Game.provinces[h["prov"]]
		if Battle.total(p["army"]) >= 15 * Data.SCALE:
			continue
		var best := -1
		var best_n := 15 * Data.SCALE
		for n in p["neighbors"]:
			var q: Dictionary = Game.provinces[n]
			if q["owner"] == lord_id and at(n) == -1 and Battle.total(q["army"]) > best_n:
				best_n = Battle.total(q["army"])
				best = n
		if best >= 0:
			h["prov"] = best


## Called before troops march; returns the index of the hero in `src` who goes
## along, or -1. mode: 1 = yes, 0 = no, -1 = auto (goes if half the army marches).
static func follows(src: Dictionary, dst: Dictionary, troops: Dictionary, mode: int) -> int:
	var idx := at(src["id"])
	if idx < 0 or mode == 0:
		return -1
	if dst["owner"] == src["owner"] and at(dst["id"]) != -1:
		return -1  # one hero per province
	if mode == 1:
		return idx
	return idx if Battle.total(troops) * 2 >= Battle.total(src["army"]) else -1
