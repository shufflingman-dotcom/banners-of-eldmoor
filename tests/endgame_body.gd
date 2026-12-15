extends "res://tests/late_test.gd"
## See tests/endgame.gd.

var out := "/tmp"
var fails := 0


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _frame_ms(n: int) -> float:
	await process_frame
	var gpu := 0.0
	for i in n:
		await RenderingServer.frame_post_draw
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()) + RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
	var vp := root.get_viewport_rid()
	print("  draw calls %d, items %d, gpu %.2f cpu %.2f" % [RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME), RenderingServer.viewport_get_measured_render_time_gpu(vp), RenderingServer.viewport_get_measured_render_time_cpu(vp)])
	return gpu / n


func _clear(gs) -> void:
	for c in gs.modal_layer.get_children():
		c.free()
	await process_frame
	await process_frame


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	seed(7)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)

	# Title: the battle film fades in over the painted world.
	await create_timer(2.5).timeout
	var ts = main.ui_root.get_child(0)
	_check("title film exists", ts._film != null)
	if ts._film != null:
		_check("title film is playing", ts._film.is_playing())
		_check("title film faded in", ts._film.modulate.a > 0.9)
		_check("painting hidden under the film", not ts._bg.visible)
	await _snap("end_0_title")

	var cfg := []
	for i in 5:
		cfg.append({"name": Data.DEFAULT_LORD_NAMES[i], "house": Data.DEFAULT_HOUSES[i], "faction": Data.FACTION_ORDER[i], "ai": i != 0, "color": Data.LORD_COLORS[i]})
	Game.new_game(cfg, 1)
	Settings.guided_turns = true
	main.start_game()
	var gs = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
	await create_timer(0.5).timeout
	await _clear(gs)
	_check("stats start with one year of lands", Game.stats(0)["history"].size() == 1)

	# Frame time on the map, then under the guide (software GPU here: relative only).
	gs.close_guide()
	gs.map_view.jump_to(Game.provinces[Game.lords[0]["capital"]]["center"], 4.0)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	await create_timer(0.5).timeout
	var on_map := await _frame_ms(90)
	gs.open_guide(0)
	await process_frame
	await process_frame
	var under_guide := await _frame_ms(90)
	# The same guide with the map forced to draw underneath (how it was before).
	gs.map_view.visible = true
	gs.map_view.process_mode = Node.PROCESS_MODE_INHERIT
	var guide_over_map := await _frame_ms(90)
	print("render time: map %.2f ms, guide (map hidden) %.2f ms, guide over map %.2f ms" % [on_map, under_guide, guide_over_map])
	gs.close_guide()
	await process_frame
	await process_frame

	# The turn guide covers the map: the map stops drawing.
	gs.open_guide(0)
	await process_frame
	await process_frame
	_check("map hidden under the turn guide", not gs.map_view.visible)
	_check("sidebar hidden under the turn guide", not gs.sidebar.visible)
	await _snap("end_1_guide")
	gs.close_guide()
	await process_frame
	await process_frame
	_check("map back after the guide", gs.map_view.visible and gs.sidebar.visible)

	# A battle: stats count it, and the map is hidden while it plays.
	var pid: int = Game.lords[1]["capital"]
	var b := Battle.new(0, 1, pid, pid, {"knights": 900, "swordsmen": 900}, {"militia": 5}, 0, "plains")
	gs._run_battle(b)
	await process_frame
	await process_frame
	_check("map hidden under a battle", not gs.map_view.visible)
	var bs = gs.modal_layer.get_child(gs.modal_layer.get_child_count() - 1)
	bs._skip()
	await process_frame
	await process_frame
	if bs._film != null:
		bs._film._finish()
	await process_frame
	if is_instance_valid(bs):
		bs._close()
	await _clear(gs)
	_check("map back after the battle", gs.map_view.visible)
	var st := Game.stats(0)
	_check("battle won counted", st["battles_won"] == 1)
	_check("land taken counted", st["lands_taken"] == 1)
	_check("foes slain counted", st["slain"] > 0)
	_check("rival's loss counted", Game.stats(1)["battles_lost"] == 1 and Game.stats(1)["lands_lost"] == 1)

	# A few years go by so the chart has lines.
	for y in 3:
		for l in Game.lords:
			for p in Game.provinces:
				if p["owner"] == -1 and p["neighbors"].any(func(n): return Game.provinces[n]["owner"] == l["id"]) and randf() < 0.5:
					p["owner"] = l["id"]
		Game.note_lands()

	# Save and load keep the record.
	Game.save_game()
	Game.load_game()
	_check("record survives save/load", Game.stats(0)["battles_won"] == 1 and Game.stats(0)["history"].size() == 4)

	# Victory.
	Game.winner = 0
	gs._check_game_over()
	await create_timer(0.6).timeout
	var es = null
	for c in gs.modal_layer.get_children():
		if c is EndScreen:
			es = c
	_check("results screen shown", es != null)
	_check("map hidden under the results", not gs.map_view.visible)
	if es != null:
		_check("says Victory", es.find_child("Title", true, false).text == "Victory!")
	await _snap("end_2_victory")
	if es != null:
		es.view_map()
		await process_frame
		await process_frame
		_check("View Map shows the map", gs.map_view.visible and gs.map_view.input_enabled)
		await _snap("end_3_view_map")
		es.show_results()
		await process_frame
		await process_frame
		_check("Results hides it again", not gs.map_view.visible)

	# Defeat (a rival rules).
	await _clear(gs)
	gs._over_shown = false
	Game.winner = 2
	gs._check_game_over()
	await process_frame
	# A beaten player sees the defeat film first (the map stays hidden under it).
	for c in gs.modal_layer.get_children():
		if c is Cutscene:
			await process_frame
			await process_frame
			_check("map hidden under the defeat film", not gs.map_view.visible)
			c._finish()
	await create_timer(0.6).timeout
	var es2 = gs.modal_layer.get_children().filter(func(c): return c is EndScreen)
	_check("defeat screen shown", es2.size() == 1 and es2[0].find_child("Title", true, false).text == "Defeat")
	await _snap("end_4_defeat")

	print("%d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
