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
	# Guided turn: opens at Hire, walks Build and March, and hiring through it works.
	var settings = root.get_node("Settings")
	if settings.guided_turns and not gs.guide.visible:
		push_error("turn guide did not open at the start of the turn")
	gs.open_guide(0)
	await process_frame
	var g = gs.guide
	if g.STEPS[g.step]["key"] != "menu" or g._body.find_child("Choice_hire", true, false) == null:
		push_error("turn guide does not open on the start-of-turn menu")
	gs.open_guide("scouts")
	await process_frame
	# The Scouts' Report: every living lord gets a row.
	if g._body.find_child("ScoutTable", true, false) == null:
		push_error("the Scouts' Report has no table")
	gs.open_guide("hire")
	await process_frame
	var men_before: int = game.lord_men(0)
	var gold_before: int = game.lords[0]["gold"]
	var hire_btn = null
	for btn in g._body.find_children("*", "Button", true, false):
		if btn.text == "Max":
			btn.pressed.emit()  # max of the first unit only
			break
	for btn in g._body.find_children("*", "Button", true, false):
		if btn.text == "Hire":
			hire_btn = btn
	if hire_btn and not hire_btn.disabled:
		hire_btn.pressed.emit()
	await process_frame
	await process_frame
	print("guide hire: men %d -> %d, gold %d -> %d" % [men_before, game.lord_men(0), gold_before, game.lords[0]["gold"]])
	if game.lord_men(0) <= men_before:
		push_error("hiring through the turn guide did nothing")
	g.next()
	await process_frame
	g.next()
	await process_frame
	g.next()
	await process_frame
	var attack_btns = g._body.find_children("*", "Button", true, false).filter(func(x): return x.text.begins_with("⚔"))
	print("guide march: %d attack choices, strip %d" % [attack_btns.size(), g._strip.get_child_count()])
	if attack_btns.is_empty():
		push_error("turn guide shows no attack targets")
	g.next()
	await process_frame
	print("guide end step: ", g.step, " next button '", g._next_btn.text, "'")
	g.back()
	gs.close_guide()
	if not gs.map_view.input_enabled:
		push_error("map input stays off after closing the guide")
	# Tutorial: step 2 waits for the capital to be selected.
	gs._start_tutorial()
	await process_frame
	gs.tutorial._advance()
	var tut_step: int = gs.tutorial.step
	gs.selected = game.lords[0]["capital"]
	gs._dirty = true
	await process_frame
	await process_frame
	print("tutorial advanced on selecting capital: ", gs.tutorial.step == tut_step + 1)
	if gs.tutorial.step != tut_step + 1:
		push_error("tutorial did not advance")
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
	# Audio: every track and effect loads, music follows the screens, settings round-trip.
	var snd = root.get_node("Sound")
	for c in gs.modal_layer.get_children():
		c.free()
	await process_frame
	var missing := []
	for f in ["music/realm_theme", "music/battle_theme", "sfx/click", "sfx/select", "sfx/coins", "sfx/hire",
			"sfx/build", "sfx/march", "sfx/clash", "sfx/victory", "sfx/defeat", "sfx/turn", "sfx/error"]:
		if not ResourceLoader.exists("res://assets/audio/%s.ogg" % f):
			missing.append(f)
	var track_on_map: String = snd._current_track
	var bt = game.provinces[game.lords[0]["capital"]]
	var bs = load("res://scripts/ui/battle_screen.gd").new(load("res://scripts/battle.gd").new(0, -1, bt["id"], bt["id"], {"militia": 5}, {"militia": 5}, 0, bt["terrain"]))
	main.ui_root.add_child(bs)
	var track_in_battle: String = snd._current_track
	bs.queue_free()
	await process_frame
	load("res://scripts/ui/sound_settings.gd").open(main.ui_root)
	snd.set_music_volume(0.3)
	snd.save_settings()
	snd.music_volume = 1.0
	snd.load_settings()
	print("audio: missing=%s map=%s battle=%s after=%s music_vol=%.2f" % [missing, track_on_map, track_in_battle, snd._current_track, snd.music_volume])
	if not missing.is_empty() or track_on_map != "realm_theme" or track_in_battle != "battle_theme" or snd._current_track != "realm_theme":
		push_error("audio smoke test failed")
		quit(1)
		return
	quit()
