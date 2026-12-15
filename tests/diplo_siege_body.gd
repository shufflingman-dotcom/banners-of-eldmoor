extends "res://tests/late_test.gd"
## See tests/diplo_siege.gd.

var fails := 0


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _cfg(human := true) -> Array:
	var cfg := []
	for i in 4:
		cfg.append({"name": "L%d" % i, "house": "H%d" % i, "faction": Data.FACTION_ORDER[i], "ai": i > 0 or not human, "color": Data.LORD_COLORS[i]})
	return cfg


## Two neighbouring provinces: one of `a`'s next to one of `b`'s.
func _border(a: int, b: int) -> Array:
	for p in Game.provinces:
		if p["owner"] != a:
			continue
		for n in p["neighbors"]:
			if Game.provinces[n]["owner"] == b:
				return [p, Game.provinces[n]]
	return []


func _run() -> void:
	# ---- difficulty
	Game.new_game(_cfg(), 0, {"seed": 11})
	var easy_gold: int = Game.lords[0]["gold"]
	var easy_ai := Game.lord_men(1)
	Game.new_game(_cfg(), 2, {"seed": 11})
	_check("easy gives the player more starting gold (%d vs %d)" % [easy_gold, Game.lords[0]["gold"]], easy_gold > Game.lords[0]["gold"])
	_check("hard gives rivals bigger armies (%d vs %d)" % [Game.lord_men(1), easy_ai], Game.lord_men(1) > easy_ai)
	_check("every difficulty is explained", Data.DIFFICULTY_INFO.size() == Data.DIFFICULTY.size())

	# ---- diplomacy
	Game.new_game(_cfg(), 1, {"seed": 5})
	# Give lord 1 land next to lord 0 so they border.
	var cap0: Dictionary = Game.provinces[Game.lords[0]["capital"]]
	var nb: Dictionary = Game.provinces[cap0["neighbors"][0]]
	for n in cap0["neighbors"]:
		if Game.provinces[n]["owner"] != 0:
			nb = Game.provinces[n]
			break
	nb["owner"] = 1
	_check("lords start at war", not Diplomacy.at_peace(0, 1))
	Diplomacy.make_pact(0, 1, "truce")
	_check("a truce means peace", Diplomacy.at_peace(0, 1) and Diplomacy.at_peace(1, 0))
	_check("AI may not attack a truce partner", not Diplomacy.can_attack(1, 0))
	_check("truce lasts two years", Diplomacy.seasons_left(0, 1) == Diplomacy.TRUCE_SEASONS)
	Game.year += 3
	_check("truce runs out", not Diplomacy.at_peace(0, 1))
	Game.year -= 3
	_check("price is shown for a reluctant lord", Diplomacy.price(0, 1, "alliance") != 0 or Diplomacy.willingness(0, 1, "alliance") >= 0.0)
	var gold_before: int = Game.lords[0]["gold"]
	var t_before := Diplomacy.trust(1, 0)
	Game.lords[0]["gold"] += 500 * Data.SCALE
	Diplomacy.send_tribute(0, 1, 200 * Data.SCALE)
	_check("tribute moves gold and buys trust", Game.lords[0]["gold"] == gold_before + 300 * Data.SCALE and Diplomacy.trust(1, 0) > t_before)
	_check("gold makes a truce likelier", Diplomacy.willingness(0, 2, "truce", 400 * Data.SCALE) > Diplomacy.willingness(0, 2, "truce", 0))
	# Breaking your word.
	Diplomacy.betray(0, 1)
	_check("betrayal ends the pact", not Diplomacy.at_peace(0, 1))
	_check("betrayed lord hates you", Diplomacy.trust(1, 0) <= -99.0)
	_check("others trust you less", Diplomacy.trust(2, 0) < 0.0)
	_check("oathbreaker for two years", Diplomacy.is_oathbreaker(0))
	_check("oathbreakers find no peace", Diplomacy.willingness(0, 2, "truce") < Diplomacy.willingness(3, 2, "truce"))
	# Attacking a truce partner through the rules counts as betrayal.
	Diplomacy.make_pact(2, 3, "truce")
	Diplomacy.note_attack(2, 3)
	_check("attacking at peace is a betrayal", Diplomacy.is_oathbreaker(2) and not Diplomacy.at_peace(2, 3))
	# Offers to a human: accept and decline.
	Game.diplo["offers"].append({"from": 3, "to": 0, "kind": "truce", "gold": 0, "made": Diplomacy.now()})
	var o: Dictionary = Diplomacy.offers_for(0)[0]
	Diplomacy.answer(o, true)
	_check("accepting an offer signs it", Diplomacy.at_peace(0, 3) and Diplomacy.offers_for(0).is_empty())
	Game.diplo["offers"].append({"from": 2, "to": 0, "kind": "demand", "gold": 100 * Data.SCALE, "made": Diplomacy.now()})
	var g0: int = Game.lords[0]["gold"]
	Diplomacy.answer(Diplomacy.offers_for(0)[0], true)
	_check("paying a demand buys a truce", Diplomacy.at_peace(0, 2) and Game.lords[0]["gold"] == g0 - 100 * Data.SCALE)
	Diplomacy.make_pact(1, 3, "truce")
	Diplomacy.form_coalition(0)
	_check("showdown: pacts with the leader end, without shame", not Diplomacy.at_peace(0, 2) and not Diplomacy.at_peace(0, 3) and Diplomacy.at_peace(1, 3) and not Diplomacy.is_oathbreaker(3))

	# ---- sieges
	Game.new_game(_cfg(), 1, {"seed": 9})
	var pair := _border(0, 0)
	# Build a front: put a castle province of lord 1 next to lord 0's capital.
	var src: Dictionary = Game.provinces[Game.lords[0]["capital"]]
	var dst: Dictionary = Game.provinces[src["neighbors"][0]]
	dst["owner"] = 1
	dst["castle"] = 2
	dst["army"] = {"militia": 100}
	src["army"] = {"swordsmen": 3000}
	_check("a Keep can be besieged", Siege.can_besiege(0, dst))
	var need := Siege.turns_needed(dst)
	_check("a Keep holds 2 seasons (3 for Men)", need == (3 if Game.lords[1]["faction"] == "men" else 2))
	Siege.start(0, src, dst, {"swordsmen": 2000})
	_check("the camp takes the troops", Siege.is_besieged(dst) and src["army"]["swordsmen"] == 1000)
	_check("garrison can't march out", Game.move_army(dst, Game.provinces[dst["neighbors"][1]], {"militia": 10}) == null and dst["army"]["militia"] == 100)
	_check("no hiring in a besieged land", not Game.can_hire(dst, "militia", 1))
	var before_g: int = dst["army"]["militia"]
	for i in need:
		Siege.start_turn(0)
	_check("hunger thins the garrison (%d -> %d)" % [before_g, dst["army"].get("militia", 0)], dst["army"].get("militia", 0) < before_g)
	_check("walls breached after %d seasons" % need, Siege.breached(dst))
	var b := Siege.assault(dst)
	_check("breached walls give no castle bonus", is_equal_approx(b.castle_mult, 1.0 + Data.TERRAIN[dst["terrain"]]["def"]))
	b.resolve_all()
	Game.conclude_battle(b)
	_check("storming the breached castle takes it", dst["owner"] == 0 and not Siege.is_besieged(dst))
	# Relief: the owner breaks a siege.
	Game.new_game(_cfg(), 1, {"seed": 9})
	src = Game.provinces[Game.lords[0]["capital"]]
	dst = Game.provinces[src["neighbors"][0]]
	dst["owner"] = 1
	dst["castle"] = 1
	dst["army"] = {"militia": 50}
	src["army"] = {"swordsmen": 300}
	Siege.start(0, src, dst, {"swordsmen": 200})
	var rel: Dictionary = {}
	for n in dst["neighbors"]:
		if n != src["id"]:
			rel = Game.provinces[n]
			break
	rel["owner"] = 1
	rel["army"] = {"axemen": 5000}
	Game.lords[1]["ai"] = false  # a human relief army gets a battle to watch
	var rb := Game.move_army(rel, dst, {"axemen": 5000})
	_check("marching into a besieged land fights the camp", rb != null and rb.kind == "relief")
	rb.resolve_all()
	Game.conclude_battle(rb)
	_check("winning the relief breaks the siege and the army moves in", not Siege.is_besieged(dst) and dst["army"].get("axemen", 0) > 0 and dst["owner"] == 1)
	_check("the beaten camp goes home", src["army"].get("swordsmen", 0) >= 100)
	# The computer relieves its own sieges straight away (no battle screen).
	Game.lords[1]["ai"] = true
	src["army"] = {"swordsmen": 300}
	dst["army"] = {"militia": 50}
	Siege.start(0, src, dst, {"swordsmen": 200})
	rel["army"] = {"axemen": 5000}
	_check("AI relief fights at once", Game.move_army(rel, dst, {"axemen": 5000}) == null and not Siege.is_besieged(dst))
	# Save / load keeps sieges and pacts; old saves without them still load.
	Game.new_game(_cfg(), 1, {"seed": 9})
	src = Game.provinces[Game.lords[0]["capital"]]
	dst = Game.provinces[src["neighbors"][0]]
	dst["owner"] = 1
	dst["castle"] = 3
	src["army"] = {"swordsmen": 300}
	Siege.start(0, src, dst, {"swordsmen": 200})
	Diplomacy.make_pact(2, 3, "alliance")
	Game.save_game()
	Game.new_game(_cfg(), 1, {"seed": 3})
	Game.load_game()
	var d2: Dictionary = Game.provinces[dst["id"]]
	_check("siege survives save/load", Siege.is_besieged(d2) and int(Siege.of(d2)["army"]["swordsmen"]) == 200)
	_check("alliance survives save/load", Diplomacy.allied(2, 3))
	var f := FileAccess.open(Game.SAVE_PATH, FileAccess.READ)
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	data.erase("diplo")
	for p in data["provinces"]:
		p.erase("siege")
	f = FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	_check("an old save (no diplomacy, no sieges) loads", Game.load_game() and not Diplomacy.at_peace(2, 3))
	Game.end_turn()
	_check("and plays on", Game.in_game)

	# ---- all-computer games use it all, and never break their word
	var counts := {"truce": 0, "alliance": 0, "siege": 0, "broke": 0, "breaks_seige": 0}
	var on_msg := func(line: String):
		if line.contains("two-year truce"):
			counts["truce"] += 1
		elif line.contains("lasting alliance"):
			counts["alliance"] += 1
		elif line.contains("lays siege"):
			counts["siege"] += 1
		elif line.contains("breaks the"):
			counts["broke"] += 1
		elif line.contains("broke the siege"):
			counts["breaks_seige"] += 1
	Game.message.connect(on_msg)
	var cfg6 := []
	for i in 6:
		cfg6.append({"name": "L%d" % i, "house": "H%d" % i, "faction": Data.FACTION_ORDER[i % 5], "ai": true, "color": Data.LORD_COLORS[i]})
	for g in 3:
		Game.new_game(cfg6, 1)
		print("  game %d: %s, winner %d" % [g, Game.season_name(), Game.winner])
	Game.message.disconnect(on_msg)
	print("  AI diplomacy and sieges in 3 games: ", counts)
	_check("AI lords make truces", counts["truce"] > 0)
	_check("AI lords lay sieges", counts["siege"] > 0)
	_check("AI lords keep their word", counts["broke"] == 0)
	print("DIPLO_SIEGE %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails > 0 else 0)
