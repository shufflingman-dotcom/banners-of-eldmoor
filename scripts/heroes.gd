class_name Heroes
## Named hero characters who lead armies. Definitions live in data/heroes.json;
## live heroes are dictionaries in Game.heroes:
##   {key, lord, prov, level, xp, alive, skills: [skill ids], picks: [[id, id], ...]}
## Heroes learn a skill at each new level. "picks" are choices still waiting for a
## human player (two skills offered); AI heroes take one straight away.
## Each race has one signature hero (Red Queen, Green Wizard, Evil Evilina, the
## Hydra, the Pale King) who starts with every lord of that race, can't be hired,
## and comes back to the capital SIGNATURE_RETURN seasons after falling
## (hero dict then has alive=false and "back_in" > 0).

const SIGNATURE_RETURN := 3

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


static func is_signature(key: String) -> bool:
	return bool(def(key).get("signature", false))


## Key of a race's signature hero, or "".
static func signature_key(fid: String) -> String:
	for h in data()["heroes"].get(fid, []):
		if h.get("signature", false):
			return h["key"]
	return ""


## Portrait (assets/heroes/<key>.jpg/png/webp) or round map token
## (<key>_token.png), or null until Ollie's painting arrives.
static var _tex_cache := {}


static func art(key: String, token := false) -> Texture2D:
	var name := key + ("_token" if token else "")
	if not _tex_cache.has(name):
		_tex_cache[name] = null
		for ext in ["png", "jpg", "webp"]:
			var path := "res://assets/heroes/%s.%s" % [name, ext]
			if ResourceLoader.exists(path):
				_tex_cache[name] = load(path)
				break
	return _tex_cache[name]


static func trait_info(key: String) -> Dictionary:
	return data()["traits"][def(key)["trait"]]


static func display_name(h: Dictionary) -> String:
	return "%s (Lvl %d %s)" % [def(h["key"])["name"], h["level"], trait_info(h["key"])["name"]]


static func skill_info(id: String) -> Dictionary:
	return data()["skills"].get(id, {"name": id, "desc": ""})


static func has_skill(idx: int, id: String) -> bool:
	return idx >= 0 and id in Game.heroes[idx].get("skills", [])


## "Veteran, Pathfinder" or "" when the hero has none yet.
static func skills_text(h: Dictionary) -> String:
	return ", ".join(h.get("skills", []).map(func(s): return skill_info(s)["name"]))


## Renown still needed for the next level, or -1 at the top level.
static func xp_to_next(h: Dictionary) -> int:
	var lv: Array = data()["levels"]
	return -1 if h["level"] >= lv.size() else int(lv[h["level"]]) - int(h["xp"])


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
	## Hero definitions of this lord's race that nobody currently has and that
	## can be hired (signature heroes come on their own).
	var fid: String = Game.lords[lord_id]["faction"]
	## Outside the campaign only the signature heroes exist, so nobody is for hire.
	var campaign := not Game.campaign.is_empty()
	return data()["heroes"][fid].filter(func(h): return not taken(h["key"]) and not h.get("signature", false) \
		and (campaign or not h.get("campaign_only", false)))


## Index of this lord's signature hero in Game.heroes (alive or recovering), or -1.
static func signature_of(lord_id: int) -> int:
	var key := signature_key(Game.lords[lord_id]["faction"])
	for i in Game.heroes.size():
		if Game.heroes[i]["key"] == key and Game.heroes[i]["lord"] == lord_id:
			return i
	return -1


## Gives a lord its race's signature hero if it has none (new games, old saves).
static func ensure_signature(lord_id: int) -> int:
	var key := signature_key(Game.lords[lord_id]["faction"])
	if key == "" or signature_of(lord_id) >= 0 or taken(key):
		return -1
	var dest := _free_home(lord_id)
	return spawn(key, lord_id, dest) if dest >= 0 else -1


## The lord's capital if they hold it and no hero stands there, else any free land.
static func _free_home(lord_id: int) -> int:
	var cap: int = Game.lords[lord_id]["capital"]
	if cap >= 0 and Game.provinces[cap]["owner"] == lord_id and at(cap) == -1:
		return cap
	for p in Game.lord_provinces(lord_id):
		if at(p["id"]) == -1:
			return p["id"]
	return -1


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
	Game.heroes.append({"key": key, "lord": lord_id, "prov": prov_id, "level": 1, "xp": xp, "alive": true, "skills": [], "picks": []})
	var idx := Game.heroes.size() - 1
	# Heroes who join above level 1 (campaign rewards) learn their skills at once.
	while Game.heroes[idx]["level"] < level:
		_level_up(idx, false)
	return idx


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
	if idx < 0 or amount <= 0:
		return
	var h: Dictionary = Game.heroes[idx]
	h["xp"] += amount
	var lv: Array = data()["levels"]
	while h["level"] < lv.size() and h["xp"] >= int(lv[h["level"]]):
		_level_up(idx, true)


static func _level_up(idx: int, announce: bool) -> void:
	var h: Dictionary = Game.heroes[idx]
	h["level"] += 1
	if not h.has("skills"):
		h["skills"] = []
	if not h.has("picks"):
		h["picks"] = []
	var offer := skill_offer(idx)
	var human: bool = not Game.lords[h["lord"]]["ai"]
	if offer.is_empty():
		pass
	elif human and announce:
		h["picks"].append(offer)
	else:
		h["skills"].append(_ai_choice(h, offer))
	if human and announce:
		Game.chronicle.append("%s has grown in renown and is now level %d!" % [def(h["key"])["name"], h["level"]])


## Two skills the hero hasn't learned (or offered in a pick still waiting).
static func skill_offer(idx: int) -> Array:
	var h: Dictionary = Game.heroes[idx]
	var known: Array = h.get("skills", []).duplicate()
	for pk in h.get("picks", []):
		known.append_array(pk)
	var never: Array = def(h["key"]).get("no_skills", [])
	var pool: Array = data()["skills"].keys().filter(func(s): return not s in known and not s in never)
	pool.shuffle()
	return pool.slice(0, 2)


static func _ai_choice(h: Dictionary, offer: Array) -> String:
	# Rivals favour plain fighting strength, then staying alive.
	for pref in ["veteran", "ironhide", "siegebreaker", "shieldwall", "healer", "pathfinder", "forager"]:
		if pref in offer:
			return pref
	return offer[0]


## Heroes of this lord with a skill choice waiting.
static func pending_picks(lord_id: int) -> Array:
	return of_lord(lord_id).filter(func(i): return not Game.heroes[i].get("picks", []).is_empty())


static func choose_skill(idx: int, skill: String) -> void:
	var h: Dictionary = Game.heroes[idx]
	var picks: Array = h.get("picks", [])
	if picks.is_empty() or not skill in picks[0]:
		return
	picks.pop_front()
	h["skills"].append(skill)
	Game.state_changed.emit()


static func kill(idx: int, why: String) -> void:
	var h: Dictionary = Game.heroes[idx]
	h["alive"] = false
	h["picks"] = []
	if is_signature(h["key"]) and not why.begins_with("is lost with the fall"):
		# Signature heroes are only wounded: they return to the capital later.
		h["back_in"] = SIGNATURE_RETURN
		if not Game.lords[h["lord"]]["ai"]:
			Game.chronicle.append("%s %s They will return to your capital in %d seasons." % [def(h["key"])["name"], why.replace("fell", "was struck down").replace("was slain", "was struck down"), SIGNATURE_RETURN])
		return
	h.erase("back_in")
	if Game.lords[h["lord"]]["ai"] or h["level"] < 2:
		Game.chronicle.append("%s %s" % [def(h["key"])["name"], why])
	else:
		Game.chronicle.append("%s %s A level %d hero is lost." % [def(h["key"])["name"], why, h["level"]])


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
	if "veteran" in h.get("skills", []):
		m += 0.1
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
		"sovereign":
			m += 0.1
		"archmage":
			m += 0.3 if ranged_volley else 0.1
		"witch":
			if attacking:
				m += 0.15
		"beast":
			if not ranged_volley and role in ["melee", "pike", "elite"]:
				m += 0.3
		"dread":
			m += 0.25 if Game.is_winter() else 0.1
	return m


## Extra toughness for the defending side.
static func defence_mult(idx: int) -> float:
	if idx < 0:
		return 1.0
	var tr: String = def(Game.heroes[idx]["key"])["trait"]
	var m := 1.25 if tr == "warden" else (1.05 if tr == "sovereign" else 1.0)
	if has_skill(idx, "shieldwall"):
		m += 0.15
	return m


## How much a castle's walls still count against this attacking hero.
static func wall_mult(idx: int) -> float:
	var m := 0.8 if has_skill(idx, "siegebreaker") else 1.0
	if idx >= 0 and def(Game.heroes[idx]["key"])["trait"] == "witch":
		m *= 0.75
	return m


## True if this hero's army never gets snowbound (Pathfinder skill, the Pale King).
static func never_snowbound(idx: int) -> bool:
	return idx >= 0 and (has_skill(idx, "pathfinder") or def(Game.heroes[idx]["key"])["trait"] == "dread")


## Chance of dying scaled by the hero's skills.
static func _death_roll(idx: int, chance: float) -> bool:
	if has_skill(idx, "ironhide"):
		chance *= 0.5
	if def(Game.heroes[idx]["key"])["trait"] == "beast":
		chance *= 0.25  # it regrows its heads
	return randf() < chance


## Field Surgeon: a quarter of the fallen rejoin the army in `prov`.
static func _heal(idx: int, start: Dictionary, now: Dictionary, prov: Dictionary) -> void:
	if not has_skill(idx, "healer") or prov["owner"] != Game.heroes[idx]["lord"]:
		return
	var back := 0
	for k in start:
		var n := int((int(start[k]) - int(now.get(k, 0))) * 0.25)
		if n > 0:
			prov["army"][k] = prov["army"].get(k, 0) + n
			back += n
	if back > 0 and not Game.lords[prov["owner"]]["ai"]:
		Game.chronicle.append("%s tends the wounded: %d soldiers return to the ranks." % [def(Game.heroes[idx]["key"])["name"], back])


static func after_battle(b: Battle, plunder_prov: Dictionary) -> void:
	var dst_id := b.province_id
	var attacker_won := b.winner == "attacker"
	# Attacking hero.
	if b.att_hero >= 0 and Game.heroes[b.att_hero]["alive"]:
		var h: Dictionary = Game.heroes[b.att_hero]
		if attacker_won:
			h["prov"] = dst_id
			# Beating a rival lord's army earns more renown than scattering free folk.
			_heal(b.att_hero, b.att_start, b.att, Game.provinces[dst_id])
			gain_xp(b.att_hero, 3 if b.defender_lord >= 0 else 1)
			if def(h["key"])["trait"] == "raider":
				var loot := 20 * Data.SCALE + int(plunder_prov["pop"] * 0.15)
				Game.lords[h["lord"]]["gold"] += loot
				if not Game.lords[h["lord"]]["ai"]:
					Game.chronicle.append("%s plunders %d gold from %s." % [def(h["key"])["name"], loot, plunder_prov["name"]])
		else:
			var src: Dictionary = Game.provinces[b.from_id]
			var survivors := Battle.total(b.att)
			if _death_roll(b.att_hero, 0.15 if survivors > 0 else 0.45) or src["owner"] != h["lord"]:
				kill(b.att_hero, "fell in the attack on %s." % Game.provinces[dst_id]["name"])
			else:
				h["prov"] = b.from_id
				gain_xp(b.att_hero, 1)  # a hard lesson
	# Defending hero.
	if b.def_hero >= 0 and Game.heroes[b.def_hero]["alive"]:
		var h: Dictionary = Game.heroes[b.def_hero]
		if attacker_won:
			var refuge := _refuge(h["lord"], dst_id)
			if refuge < 0 or _death_roll(b.def_hero, 0.3):
				kill(b.def_hero, "was slain defending %s." % Game.provinces[dst_id]["name"])
			else:
				h["prov"] = refuge
				if not Game.lords[h["lord"]]["ai"]:
					Game.chronicle.append("%s escaped the fall of %s and fled to %s." % [def(h["key"])["name"], Game.provinces[dst_id]["name"], Game.provinces[refuge]["name"]])
		else:
			_heal(b.def_hero, b.def_start, b.def, Game.provinces[dst_id])
			gain_xp(b.def_hero, 2 if b.attacker_lord >= 0 else 1)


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
	_signature_return(lord_id)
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
		if "forager" in h.get("skills", []):
			p["food"] += 15 * Data.SCALE
		# Rival lords' heroes never leave a choice waiting.
		if Game.lords[lord_id]["ai"]:
			for pk in h.get("picks", []):
				h["skills"].append(_ai_choice(h, pk))
			h["picks"] = []


## A fallen signature hero counts down and then rejoins at the capital.
static func _signature_return(lord_id: int) -> void:
	var i := signature_of(lord_id)
	if i < 0 or Game.heroes[i]["alive"] or int(Game.heroes[i].get("back_in", 0)) <= 0:
		return
	var h: Dictionary = Game.heroes[i]
	h["back_in"] = int(h["back_in"]) - 1
	if h["back_in"] > 0:
		return
	var dest := _free_home(lord_id)
	if dest < 0:
		h["back_in"] = 1  # no free land yet: try again next season
		return
	h.erase("back_in")
	h["alive"] = true
	h["prov"] = dest
	if not Game.lords[lord_id]["ai"]:
		Game.chronicle.append("%s has recovered and returns to %s!" % [def(h["key"])["name"], Game.provinces[dest]["name"]])


## Seasons until a fallen signature hero returns, or 0.
static func recovering(lord_id: int) -> int:
	var i := signature_of(lord_id)
	if i < 0 or Game.heroes[i]["alive"]:
		return 0
	return int(Game.heroes[i].get("back_in", 0))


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
