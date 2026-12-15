extends "res://tests/late_test.gd"
## Headless test for hero skills and the seasons (winter snow, autumn harvest).
## Run: godot --headless -s res://tests/seasons.gd

var fails := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)
	else:
		print("ok: ", what)


func _own_neighbor(game, p: Dictionary) -> Dictionary:
	for n in p["neighbors"]:
		if game.provinces[n]["owner"] == p["owner"]:
			return game.provinces[n]
	# Hand the lord a neighbour so the test can march there.
	var q: Dictionary = game.provinces[p["neighbors"][0]]
	q["owner"] = p["owner"]
	q["army"] = {}
	return q


func _run() -> void:
	var game = root.get_node("Game")
	var cfg := []
	for i in 5:
		cfg.append({"name": "L%d" % i, "house": "H%d" % i, "faction": Data.FACTION_ORDER[i], "ai": i != 0, "color": Data.LORD_COLORS[i]})
	game.new_game(cfg, 1)
	var cap: Dictionary = game.provinces[game.lords[0]["capital"]]
	cap["army"] = {"militia": 500}

	# --- Winter snow: a winter march stays put next season.
	game.season = Data.WINTER
	var dst := _own_neighbor(game, cap)
	_check(game.move_army(cap, dst, {"militia": 100}, 0) == null, "winter march")
	_check(dst["snowbound"], "winter march leaves the army snowbound")
	game._start_turn_economy(0)
	_check(dst["moved"] and dst["snow_rest"], "snowbound army cannot march the next season")
	game._start_turn_economy(0)
	_check(not dst["moved"], "and can march the season after")
	game.season = 0
	cap["army"] = {"militia": 500}
	var dst2 := _own_neighbor(game, cap)
	game.move_army(cap, dst2, {"militia": 100}, 0)
	_check(not dst2["snowbound"], "spring march is not snowbound")

	# --- Pathfinder ignores the snow.
	var h0: int = Heroes.of_lord(0)[0]
	game.heroes[h0]["prov"] = cap["id"]
	game.heroes[h0]["skills"] = ["pathfinder"]
	game.season = Data.WINTER
	var dst3 := _own_neighbor(game, cap)
	if Heroes.at(dst3["id"]) != -1:
		game.heroes[Heroes.at(dst3["id"])]["prov"] = cap["neighbors"][-1]
	game.move_army(cap, dst3, {"militia": 50}, 1)
	_check(game.heroes[h0]["prov"] == dst3["id"], "pathfinder marched")
	_check(not dst3["snowbound"], "pathfinder's army is not snowbound")
	game.heroes[h0]["skills"] = []

	# --- Autumn harvest gold.
	var snap: int = game.lords[0]["gold"]
	game.chronicle.clear()
	game.season = 1
	game._start_turn_economy(0)
	var summer: int = game.lords[0]["gold"] - snap
	game.season = Data.AUTUMN
	snap = game.lords[0]["gold"]
	game._start_turn_economy(0)
	var autumn: int = game.lords[0]["gold"] - snap
	print("summer income %d, autumn income %d" % [summer, autumn])
	_check(autumn > summer, "autumn brings harvest gold")
	_check(game.chronicle.any(func(l): return "harvest" in l), "harvest is in the news")

	# --- Hero levels and skills.
	var h: Dictionary = game.heroes[h0]
	h["level"] = 1
	h["xp"] = 0
	h["skills"] = []
	h["picks"] = []
	Heroes.gain_xp(h0, 3)
	_check(h["level"] == 2, "3 renown makes level 2")
	_check(h["picks"].size() == 1 and h["picks"][0].size() == 2, "human hero is offered two skills")
	_check(Heroes.pending_picks(0) == [h0], "pick is pending")
	var pick: String = h["picks"][0][1]
	Heroes.choose_skill(h0, pick)
	_check(h["skills"] == [pick] and h["picks"].is_empty(), "choosing learns the skill")
	Heroes.gain_xp(h0, 30)
	_check(h["level"] == 5 and h["picks"].size() == 3, "several levels queue several picks")
	for pk in h["picks"].duplicate():
		Heroes.choose_skill(h0, h["picks"][0][0])
	_check(h["skills"].size() == 4, "a level 5 hero knows four skills")
	var uniq := {}
	for s in h["skills"]:
		uniq[s] = true
	_check(uniq.size() == 4, "no skill learned twice")
	var ai_h: int = Heroes.of_lord(1)[0]
	Heroes.gain_xp(ai_h, 8)
	_check(game.heroes[ai_h]["skills"].size() == 2 and game.heroes[ai_h]["picks"].is_empty(), "rival heroes pick at once")

	# --- Skills in battle.
	var foe: Dictionary = game.provinces[game.lords[1]["capital"]]
	foe["castle"] = 2
	var b := Battle.new(0, 1, foe["id"], cap["id"], {"militia": 10}, {"militia": 10}, 2, foe["terrain"])
	var plain: float = b.castle_mult
	game.heroes[h0]["skills"] = ["siegebreaker"]
	b.set_heroes(h0, -1)
	print("castle mult %.3f -> %.3f with siegebreaker" % [plain, b.castle_mult])
	_check(b.castle_mult < plain and b.castle_mult > 1.0, "siegebreaker weakens walls")
	game.heroes[h0]["skills"] = ["veteran", "shieldwall"]
	_check(Heroes.battle_mult(h0, "melee", false, true) > 1.0 + 0.05 * game.heroes[h0]["level"] + 0.09, "veteran adds 10%")
	_check(Heroes.defence_mult(h0) >= 1.15, "shield wall")

	# --- Old saves (no skills, picks or snow) still load, and heroes catch up on skills.
	game.lords[0]["ai"] = false
	_check(game.save_game(), "save")
	var f := FileAccess.open(game.SAVE_PATH, FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	for hh in d["heroes"]:
		hh.erase("skills")
		hh.erase("picks")
	for pp in d["provinces"]:
		pp.erase("snowbound")
	d["heroes"][0]["level"] = 3
	f = FileAccess.open(game.SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	_check(game.load_game(), "old save loads")
	_check(game.heroes[0]["skills"].size() == 2, "old level 3 hero gets 2 skills")
	_check(game.provinces.all(func(p): return p["snowbound"] == false), "old save has no snow")

	# --- A long all-AI game with seasons and skills.
	for c in cfg:
		c["ai"] = true
	var t0 := Time.get_ticks_msec()
	game.new_game(cfg, 1)
	for i in 600:
		if game.winner != -1:
			break
		game.end_turn()
	print("AI game: ", game.season_name(), " winner=", game.winner, " ", Time.get_ticks_msec() - t0, " ms")
	for hh in game.heroes:
		print("  %-22s lord=%d lvl=%d alive=%s skills=%s" % [Heroes.def(hh["key"])["name"], hh["lord"], hh["level"], hh["alive"], Heroes.skills_text(hh)])

	# --- UI: the skill choice, heroes list and a snowbound province card.
	cfg[0]["ai"] = false
	game.new_game(cfg, 1)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	await process_frame
	var gs = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
	game.season = Data.WINTER
	var me: int = Heroes.of_lord(0)[0]
	Heroes.gain_xp(me, 3)
	gs._show_hero_picks()
	gs._show_heroes()
	var c2: Dictionary = game.provinces[game.lords[0]["capital"]]
	c2["moved"] = true
	c2["snowbound"] = true
	gs.selected = c2["id"]
	gs._fill_card()
	gs._show_move_dialog(c2["neighbors"][0])
	await process_frame
	print("UI ok")
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)
