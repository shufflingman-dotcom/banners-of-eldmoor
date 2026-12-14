extends SceneTree
## Headless smoke test: an all-computer game, plus building every screen.
## Run: godot --headless -s res://tests/sim.gd

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var game = root.get_node("Game")
	var cfg := []
	for i in 6:
		cfg.append({"name": "L%d" % i, "house": "H%d" % i, "faction": Data.FACTION_ORDER[i % 5], "ai": true, "color": Data.LORD_COLORS[i]})
	var t0 := Time.get_ticks_msec()
	game.new_game(cfg, 1)
	print("after %d lord-turns: %s, winner=%d, %d ms" % [1000, game.season_name(), game.winner, Time.get_ticks_msec() - t0])
	for l in game.lords:
		print("  %s %-10s alive=%s provs=%d men=%d gold=%d" % [l["name"], l["faction"], l["alive"], game.province_count(l["id"]), game.lord_men(l["id"]), l["gold"]])
	print("  free provinces: %d" % game.province_count(-1))
	# UI construction smoke test with one human.
	cfg[0]["ai"] = false
	game.new_game(cfg, 1)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.show_setup()
	await process_frame
	main.start_game()
	await process_frame
	await process_frame
	var gs = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
	gs.selected = game.lords[0]["capital"]
	gs._dirty = true
	await process_frame
	gs._show_sell()
	gs._show_hire()
	gs._show_build()
	gs._show_realm()
	gs._show_menu()
	var cap = game.provinces[game.lords[0]["capital"]]
	var target = cap["neighbors"].filter(func(n): return game.provinces[n]["owner"] != 0)
	print("save ok: ", game.save_game(), " load ok: ", game.load_game())
	cap = game.provinces[game.lords[0]["capital"]]
	if not target.is_empty():
		gs.selected = cap["id"]
		gs._show_move_dialog(target[0])
		var b = game.move_army(cap, game.provinces[target[0]], cap["army"].duplicate())
		if b:
			gs._run_battle(b)
			await process_frame
			b.resolve_all()
			print("battle: ", b.winner, " rounds ", b.round_no, " ", b.att, " vs ", b.def)
	gs._end_turn()
	await process_frame
	print("UI smoke test done; now ", game.season_name(), " current=", game.current)
	quit()
