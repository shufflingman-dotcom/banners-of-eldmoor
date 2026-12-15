class_name Campaign
## The story campaign: linked chapters defined in data/campaign.json.
## Progress (unlocked chapters, hero levels) is kept in user://campaign.json.
## While a chapter is played, Game.campaign holds {chapter, target_prov, start_capital}.

const PROGRESS_PATH := "user://campaign.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open("res://data/campaign.json", FileAccess.READ)
		_data = JSON.parse_string(f.get_as_text())
	return _data


static func chapters() -> Array:
	return data()["chapters"]


static func chapter(i: int) -> Dictionary:
	return chapters()[i]


static func progress() -> Dictionary:
	var p := {"unlocked": 1, "heroes": {}, "companions": []}
	if FileAccess.file_exists(PROGRESS_PATH):
		var d = JSON.parse_string(FileAccess.open(PROGRESS_PATH, FileAccess.READ).get_as_text())
		if typeof(d) == TYPE_DICTIONARY:
			p.merge(d, true)
	p["unlocked"] = int(p["unlocked"])
	return p


static func save_progress(p: Dictionary) -> void:
	var f := FileAccess.open(PROGRESS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(p))


static func reset_progress() -> void:
	save_progress({"unlocked": 1, "heroes": {}, "companions": []})


## Starts chapter `i` as a fresh game.
static func start(i: int) -> void:
	var ch := chapter(i)
	var cfg := []
	var pl: Dictionary = ch["player"]
	cfg.append({"name": pl["name"], "house": pl["house"], "faction": pl["faction"], "ai": false, "color": Data.LORD_COLORS[0], "gold": int(ch.get("player_gold", 200))})
	var ci := 1
	for r in ch["rivals"]:
		cfg.append({"name": r["name"], "house": r["house"], "faction": r["faction"], "ai": true, "color": Data.LORD_COLORS[ci], "gold": int(r.get("gold", 200)), "income": float(ch.get("rival_income", 1.0))})
		ci += 1
	Game.new_game(cfg, int(ch.get("difficulty", 1)), {"seed": int(ch.get("seed", 0)), "no_start_heroes": true})
	# Heroes: the player's champion and companions keep their experience.
	var prog := progress()
	var keys: Array = [pl["hero"]]
	for k in prog["companions"]:
		if not k in keys:
			keys.append(k)
	var cap: int = Game.lords[0]["capital"]
	var spots: Array = [cap] + Game.provinces[cap]["neighbors"].filter(func(n): return Game.provinces[n]["owner"] == 0)
	var si := 0
	for k in keys:
		var saved: Dictionary = prog["heroes"].get(k, {})
		if si < spots.size():
			var hi := Heroes.spawn(k, 0, spots[si], int(saved.get("level", 1)), int(saved.get("xp", 0)))
			if hi >= 0 and saved.has("skills"):
				Game.heroes[hi]["skills"] = saved["skills"].duplicate()
				Game.heroes[hi]["picks"] = []
			si += 1
	for j in ch["rivals"].size():
		var r: Dictionary = ch["rivals"][j]
		if r.has("hero"):
			Heroes.spawn(r["hero"], j + 1, Game.lords[j + 1]["capital"], 1 + i / 2)
	var obj: Dictionary = ch["objective"]
	Game.campaign = {"chapter": i, "start_capital": cap}
	if obj["type"] == "capture_capital":
		Game.campaign["target_prov"] = Game.lords[int(obj["lord"])]["capital"]


static func objective_text() -> String:
	if Game.campaign.is_empty():
		return ""
	var ch := chapter(int(Game.campaign["chapter"]))
	var t: String = ch["objective_text"]
	if Game.campaign.has("target_prov"):
		t += " (%s)" % Game.provinces[int(Game.campaign["target_prov"])]["name"]
	return t


static func _time_index(year: int, season: int) -> int:
	return (year - 1) * 4 + season


## 1 = chapter won, -1 = chapter lost, 0 = still going.
static func check() -> int:
	var ch := chapter(int(Game.campaign["chapter"]))
	var obj: Dictionary = ch["objective"]
	var me: Dictionary = Game.lords[0]
	if not me["alive"]:
		return -1
	var expired := false
	if ch.has("deadline"):
		expired = _time_index(Game.year, Game.season) > _time_index(int(ch["deadline"]["year"]), int(ch["deadline"]["season"]))
	match obj["type"]:
		"destroy":
			if not Game.lords[int(obj["lord"])]["alive"]:
				return 1
		"provinces":
			if Game.province_count(0) >= int(obj["count"]):
				return 1
		"capture_capital":
			if Game.provinces[int(Game.campaign["target_prov"])]["owner"] == 0:
				return 1
		"survive":
			if obj.get("keep_capital", false) and Game.provinces[int(Game.campaign["start_capital"])]["owner"] != 0:
				return -1
			if expired:
				return 1
		"conquest":
			pass  # the normal victory rules apply
	return -1 if expired else 0


## Records a won chapter: unlocks the next and banks hero experience.
static func complete() -> void:
	var i := int(Game.campaign["chapter"])
	var ch := chapter(i)
	var prog := progress()
	prog["unlocked"] = maxi(prog["unlocked"], mini(i + 2, chapters().size()))
	if i + 1 >= chapters().size():
		prog["finished"] = true
	for idx in Heroes.of_lord(0):
		var h: Dictionary = Game.heroes[idx]
		prog["heroes"][h["key"]] = {"level": h["level"], "xp": h["xp"], "skills": h.get("skills", []) + h.get("picks", []).map(func(pk): return pk[0])}
		if h["key"] != ch["player"]["hero"] and not h["key"] in prog["companions"]:
			prog["companions"].append(h["key"])
	if ch.has("reward_hero") and not ch["reward_hero"] in prog["companions"]:
		prog["companions"].append(ch["reward_hero"])
	# Companions who died stay with the story, but start again at level 1.
	save_progress(prog)
