extends "res://tests/late_test.gd"
## See tests/winning.gd.

var out := "/tmp"
var fails := 0


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _snap(name: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _cfg(n: int) -> Array:
	var cfg := []
	for i in n:
		cfg.append({"name": Data.DEFAULT_LORD_NAMES[i], "house": Data.DEFAULT_HOUSES[i], "faction": Data.FACTION_ORDER[i % 5], "ai": i != 0, "color": Data.LORD_COLORS[i]})
	return cfg


## Hands `lord` free or rival lands (never capitals) until they hold `n`.
func _grow(lord: int, n: int) -> void:
	var caps := Game.lords.map(func(l): return l["capital"])
	for p in Game.provinces:
		if Game.province_count(lord) >= n:
			return
		if p["owner"] != lord and not p["id"] in caps:
			p["owner"] = lord


func _shrink(lord: int, n: int) -> void:
	for p in Game.provinces:
		if Game.province_count(lord) <= n:
			return
		if p["owner"] == lord and p["id"] != Game.lords[lord]["capital"]:
			p["owner"] = -1


func _modals(gs) -> Array:
	return gs.modal_layer.get_children().filter(func(c): return not (c is Confetti))


func _clear(gs) -> void:
	for c in gs.modal_layer.get_children():
		c.free()
	gs.map_view.input_enabled = true
	await process_frame


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	seed(99)

	# ---- victory modes
	for mode in ["quick", "normal", "conquest"]:
		Game.new_game(_cfg(4), 1, {"victory": mode})
		_check("%s target %d" % [mode, Game.win_target()], Game.win_target() == {"quick": 64, "normal": 84, "conquest": 128}[mode])
		_grow(2, 85)
		Game._check_victory()
		_check("%s: 85 lands %s" % [mode, "is no win yet" if mode == "conquest" else "wins"], (Game.winner == 2) == (mode != "conquest"))
	Game.new_game(_cfg(4), 1, {"victory": "nonsense"})
	_check("unknown mode falls back to normal", Game.victory == "normal")

	# ---- capitals that matter
	Game.new_game(_cfg(4), 1)
	var cap1: int = Game.lords[1]["capital"]
	Game.lords[1]["gold"] = 9000
	var gold0: int = Game.lords[0]["gold"]
	var b := Battle.new(0, 1, cap1, Game.lords[0]["capital"], {"knights": 5000}, Game.provinces[cap1]["army"], Game.provinces[cap1]["castle"], Game.provinces[cap1]["terrain"])
	b.resolve_all()
	_check("the assault on the capital won", b.winner == "attacker")
	Game.conclude_battle(b)
	_check("captor plunders a third of the treasury", Game.lords[0]["gold"] == gold0 + 2970 and Game.lords[1]["gold"] == 6030)
	_check("loser's realm is shaken for 2 turns", Game.shaken(1) == 2)
	_check("loser has a new seat", Game.lords[1]["capital"] != cap1 and Game.provinces[Game.lords[1]["capital"]]["owner"] == 1)
	var ann: Array = Game.announcements.filter(func(a): return a["kind"] == "capital")
	_check("player is told about the capital", ann.size() == 1 and ann[0]["taker"] == 0 and ann[0]["loot"] == 2970)
	var other: Dictionary = Game.provinces[Game.lords[1]["capital"]]
	var shaken_b := Battle.new(0, 1, other["id"], cap1, {"knights": 1}, other["army"], other["castle"], other["terrain"])
	Game.lords[1]["shaken"] = 0
	var steady_b := Battle.new(0, 1, other["id"], cap1, {"knights": 1}, other["army"], other["castle"], other["terrain"])
	Game.lords[1]["shaken"] = 2
	_check("shaken defenders fight at 3/4", is_equal_approx(shaken_b.castle_mult, steady_b.castle_mult * 0.75))
	_check("AI sees the shaken walls too", is_equal_approx(AI._defence_mult(other), steady_b.castle_mult * 0.75))
	Game.end_turn()  # every rival takes a turn, lord 1's first one counts down
	_check("shaking wears off with the loser's turns (1 left)", Game.shaken(1) == 1 or not Game.lords[1]["alive"])
	Game.end_turn()
	_check("shaking over after 2 turns", Game.shaken(1) == 0)

	# ---- final showdown
	Game.new_game(_cfg(4), 1)
	Game.announcements.clear()
	_grow(2, Game.showdown_at() - 1)
	Game._check_victory()
	_check("no showdown below the line", Game.showdown == -1)
	_grow(2, Game.showdown_at())
	Game._check_victory()
	_check("showdown against the leader at %d lands" % Game.showdown_at(), Game.showdown == 2 and Game.showdowns_seen == 1)
	_check("everyone is warned", Game.announcements.any(func(a): return a["kind"] == "showdown" and a["lord"] == 2))
	_check("allies: 0 and 1 allied, nobody allied with the leader", Game.allied(0, 1) and Game.allied(1, 3) and not Game.allied(0, 2) and not Game.allied(2, 1))
	var p0: Dictionary = Game.provinces[Game.lords[0]["capital"]]
	_check("AI ally spares the player while bordering the leader", AI._spares(1, p0) == AI._borders(1, 2))
	_check("AI needs worse odds against the leader", AI._need_odds(1, 2) < AI._need_odds(1, 3))
	var q2 = Game.provinces.filter(func(p): return p["owner"] == 2)[0]
	var q3 = Game.provinces.filter(func(p): return p["owner"] == 3)[0]
	_check("AI values the leader's lands more", AI._target_value(1, q2) > AI._target_value(1, q3) or q3["id"] == Game.lords[3]["capital"])
	Game.save_game()
	Game.load_game()
	_check("showdown survives save/load", Game.showdown == 2 and Game.victory == "normal")
	Game.announcements.clear()
	_shrink(2, Game.showdown_at() - Game.SHOWDOWN_SLACK + 1)
	Game._check_victory()
	_check("showdown holds just under the line", Game.showdown == 2)
	_shrink(2, Game.showdown_at() - Game.SHOWDOWN_SLACK - 1)
	Game._check_victory()
	_check("alliance breaks when the leader falls back", Game.showdown == -1 and Game.announcements.any(func(a): return a["kind"] == "showdown_over"))

	# ---- old saves (no victory / showdown keys) load as normal games
	Game.new_game(_cfg(4), 1, {"victory": "quick"})
	Game.lords[1]["shaken"] = 1
	Game.save_game()
	var d: Dictionary = JSON.parse_string(FileAccess.open(Game.SAVE_PATH, FileAccess.READ).get_as_text())
	_check("save keeps the mode", d["victory"] == "quick")
	Game.load_game()
	_check("loaded mode quick, shaken kept", Game.victory == "quick" and Game.shaken(1) == 1)
	d.erase("victory")
	d.erase("showdown")
	for l in d["lords"]:
		l.erase("shaken")
	var f := FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	_check("old save loads", Game.load_game())
	_check("old save is a normal game with no showdown", Game.victory == "normal" and Game.showdown == -1 and Game.win_target() == 84)

	# ---- setup screen offers the choice
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.show_setup()
	await process_frame
	await process_frame
	var setup = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
	setup._cycle_victory()
	_check("setup cycles to Total Conquest", setup.victory == "conquest" and setup.victory_btn.text.ends_with("Total Conquest"))
	setup._cycle_victory()
	_check("setup cycles to Quick Game", setup.victory_btn.text.ends_with("Quick Game"))
	await _snap("win_setup")
	setup._start()
	await process_frame
	await process_frame
	_check("game started in the chosen mode", Game.victory == "quick" and Game.win_target() == 64)
	var gs = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
	await create_timer(0.3).timeout
	await _clear(gs)
	gs.close_guide()
	await process_frame
	await process_frame
	var bar: VictoryBar = gs.victory_bar
	_check("race bar shows on the map", bar.visible and bar.is_visible_in_tree())
	_check("race bar is tall enough to tap (44)", bar.size.y >= 44)
	var sb_right: float = gs.sidebar.position.x + gs.sidebar.size.x
	_check("race bar clear of the sidebar and Turn Guide", bar.position.x >= sb_right and bar.position.x + bar.size.x <= gs.guide_btn.position.x)
	_check("race bar counts you and the strongest rival", bar._you == Game.province_count(0) and bar._rival == Game.strongest_rival(0))
	await _snap("win_bar")
	bar.pressed.emit()
	await process_frame
	_check("tapping the bar opens the Realm", _modals(gs).size() == 1)
	await _snap("win_realm")
	await _clear(gs)

	# The showdown and capital cards.
	_grow(2, Game.showdown_at())
	Game._check_victory()
	gs._dirty = true
	await process_frame
	gs._show_announcements()
	await process_frame
	_check("showdown card shown", _modals(gs).size() == 1)
	await _snap("win_showdown_card")
	await _clear(gs)
	_grow(0, Game.showdown_at() + 2)
	_shrink(2, 10)
	Game._check_victory()
	gs._show_announcements()
	await process_frame
	_check("cards for alliance broken and the player as leader", _modals(gs).size() == 2)
	await _snap("win_you_lead_card")
	await _clear(gs)
	gs._dirty = true
	await process_frame
	await process_frame
	await _snap("win_bar_showdown")
	# A rival with land to spare loses its capital (lord 1 gets some back first).
	for p in Game.provinces:
		if p["owner"] == -1 and Game.province_count(1) < 6:
			p["owner"] = 1
	var cap1b: int = Game.lords[1]["capital"]
	var b3 := Battle.new(0, 1, cap1b, Game.lords[0]["capital"], {"knights": 5000}, Game.provinces[cap1b]["army"], 0, "plains")
	b3.resolve_all()
	Game.conclude_battle(b3)
	_check("rival survives with a new seat", Game.lords[1]["alive"] and Game.shaken(1) == 2)
	gs._show_announcements()
	await process_frame
	await _snap("win_capital_card")
	await _clear(gs)
	gs.selected = Game.lords[1]["capital"]
	gs._dirty = true
	await process_frame
	await process_frame
	await _snap("win_shaken_card")
	var card_txt := ""
	for l in gs.card_box.find_children("*", "Label", true, false):
		card_txt += l.text
	_check("province card explains the shaken realm", card_txt.contains("shaken"))

	# ---- the campaign keeps its own goals
	Campaign.start(0)
	main.start_game()
	await process_frame
	await process_frame
	gs = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
	await _clear(gs)
	gs.close_guide()
	await process_frame
	_check("no race bar in the campaign", not gs.victory_bar.visible)
	_grow(1, 100)
	Game._check_victory()
	_check("no showdown and no land win in the campaign", Game.showdown == -1 and Game.winner != 1)

	print("winning: %d failures" % fails)
	quit(1 if fails > 0 else 0)
