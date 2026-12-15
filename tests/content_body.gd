extends "res://tests/late_test.gd"
## Headless test for heroes, random events and the campaign.
## Run: godot --headless -s res://tests/content.gd

var fails := 0


func _setup() -> void:
	pass


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)


func _run() -> void:
	var game = root.get_node("Game")
	var cfg := []
	for i in 5:
		cfg.append({"name": "L%d" % i, "house": "H%d" % i, "faction": Data.FACTION_ORDER[i], "ai": i != 0, "color": Data.LORD_COLORS[i]})
	game.new_game(cfg, 1)
	_check(game.heroes.size() == 5, "each lord starts with a hero")
	# Every event fires and every choice applies without errors.
	for e in Events.data()["events"]:
		var prov: int = -1 if e["scope"] == "realm" else game.lords[0]["capital"]
		game.lords[0]["gold"] = 100000
		Events.fire(e, 0, prov)
		if e.has("choices"):
			for i in e["choices"].size():
				Events.choose(e, 0, prov, i)
		game.provinces[game.lords[0]["capital"]]["owner"] = 0
	print("events fired: ", Events.data()["events"].size(), " pending for human: ", game.pending_events.size())
	# Signature heroes: each lord starts with their race's leader; nobody else is for hire.
	for l in game.lords:
		var si: int = Heroes.signature_of(l["id"])
		_check(si >= 0 and game.heroes[si]["key"] == Heroes.signature_key(l["faction"]), "%s starts with its signature hero" % l["faction"])
		_check(si >= 0 and game.heroes[si]["prov"] == l["capital"], "%s hero starts at the capital" % l["faction"])
	game.lords[0]["gold"] = 100000
	_check(not Heroes.can_hire(0) and Heroes.available_for(0).is_empty(), "no extra heroes for hire outside the campaign")
	_check(Heroes.join_free(0, game.lords[0]["capital"]) == "", "no wandering heroes outside the campaign")
	_check(not Heroes.skill_offer(Heroes.signature_of(3)).has("healer"), "the Hydra is never offered Field Surgeon")
	# A fallen signature hero returns to the capital after 3 seasons.
	var sig: int = Heroes.signature_of(0)
	Heroes.kill(sig, "fell in a test.")
	_check(not game.heroes[sig]["alive"] and Heroes.recovering(0) == 3, "signature hero is wounded, not lost")
	for k in 3:
		Heroes.start_turn(0)
	_check(game.heroes[sig]["alive"] and game.heroes[sig]["prov"] == game.lords[0]["capital"], "signature hero returns to the capital")
	_check(game.save_game() and game.load_game() and Heroes.signature_of(0) == sig, "signature hero survives save/load")
	# Old saves (no signature heroes) get them on load.
	game.heroes.clear()
	Heroes.spawn("edric", 0, game.lords[0]["capital"])
	_check(game.save_game() and game.load_game(), "old-style save loads")
	_check(Heroes.signature_of(0) >= 0 and Heroes.signature_of(4) >= 0, "old save gains signature heroes")
	_check(Heroes.at(game.lords[0]["capital"]) >= 0, "old hero kept")
	# Traits.
	var hy: int = Heroes.signature_of(3)
	_check(Heroes.battle_mult(hy, "melee", false, true) > Heroes.battle_mult(hy, "ranged", true, true), "Hydra boosts melee")
	_check(Heroes.wall_mult(Heroes.signature_of(2)) < 1.0, "Evilina curses walls")
	_check(Heroes.never_snowbound(Heroes.signature_of(4)), "Pale King is never snowbound")
	_check(Heroes.defence_mult(Heroes.signature_of(0)) > 1.0, "Red Queen toughens defenders")
	var h0: int = Heroes.signature_of(0)
	game.heroes[h0]["prov"] = game.lords[0]["capital"]
	# Hero follows army and gets xp in battle.
	var cap: Dictionary = game.provinces[game.lords[0]["capital"]]
	cap["army"] = {"knights": 800, "swordsmen": 2000}
	var target: Array = cap["neighbors"].filter(func(n): return game.provinces[n]["owner"] != 0)
	if not target.is_empty():
		var hid := Heroes.at(cap["id"])
		var b: Battle = game.move_army(cap, game.provinces[target[0]], cap["army"].duplicate(), 1)
		_check(b != null and b.att_hero == hid, "hero joins the attack")
		b.resolve_all()
		game.conclude_battle(b)
		print("hero battle: ", b.winner, " hero now at ", game.heroes[hid]["prov"], " xp ", game.heroes[hid]["xp"])
		if b.winner == "attacker":
			_check(game.heroes[hid]["prov"] == target[0], "hero moved with the winners")
	# Long all-AI game with heroes and events.
	for c in cfg:
		c["ai"] = true
	var t0 := Time.get_ticks_msec()
	game.new_game(cfg, 1)
	print("AI game: ", game.season_name(), " winner=", game.winner, " ", Time.get_ticks_msec() - t0, " ms")
	for h in game.heroes:
		print("  %-22s lord=%d lvl=%d alive=%s" % [Heroes.def(h["key"])["name"], h["lord"], h["level"], h["alive"]])
	# Save / load keeps heroes.
	game.lords[0]["ai"] = false
	game.lords[0]["alive"] = true
	var n_heroes: int = game.heroes.size()
	_check(game.save_game() and game.load_game(), "save/load")
	_check(game.heroes.size() == n_heroes, "heroes survive save/load")
	# Every campaign chapter starts, and plays out with the player on autopilot.
	Campaign.reset_progress()
	for i in Campaign.chapters().size():
		Campaign.start(i)
		_check(game.campaign.get("chapter", -1) == i, "chapter %d starts" % i)
		_check(Heroes.of_lord(0).size() >= 1, "chapter %d player hero" % i)
		var cap_name: String = game.provinces[game.lords[0]["capital"]]["name"]
		game.lords[0]["ai"] = true
		var t1 := Time.get_ticks_msec()
		var turns := 0
		while game.winner == -1 and turns < 400:
			game.end_turn()
			turns += 1
		print("chapter %d (%s) seat %s: winner=%d at %s, %d ms, objective: %s" % [i, Campaign.chapter(i)["title"], cap_name, game.winner, game.season_name(), Time.get_ticks_msec() - t1, Campaign.objective_text()])
		if game.winner == 0:
			Campaign.complete()
	print("campaign progress: ", Campaign.progress())
	Campaign.reset_progress()
	# UI: campaign screen, briefing, hero list, events, game over.
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.show_campaign()
	await process_frame
	var cs = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
	cs._briefing(0)
	await process_frame
	Campaign.start(0)
	main.start_game()
	await process_frame
	var gs = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
	gs._show_heroes()
	game.pending_events.append({"id": "sellswords", "lord": 0, "prov": game.lords[0]["capital"]})
	game.pending_events.append({"id": "plague", "lord": 0, "prov": game.lords[0]["capital"], "result": "-30 people"})
	gs._show_pending_events()
	gs.selected = game.lords[0]["capital"]
	gs._fill_card()
	gs._show_move_dialog(game.provinces[gs.selected]["neighbors"][0])
	await process_frame
	game.winner = 0
	gs._check_game_over()
	await process_frame
	print("UI ok")
	Campaign.reset_progress()
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)
