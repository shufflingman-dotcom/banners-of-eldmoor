extends "res://tests/late_test.gd"
## Screenshots of the seasons on the map (winter snow, autumn colours) and the hero skill choice.
## godot --rendering-driver opengl3 --resolution 1280x720 -s res://tests/season_shot.gd -- <outdir>


func _snap(path: String, frames := 8) -> void:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp"
	var game = root.get_node("Game")
	root.get_node("Settings").map_fog = false
	var cfg := []
	for i in 5:
		cfg.append({"name": "L%d" % i, "house": "H%d" % i, "faction": Data.FACTION_ORDER[i], "ai": i != 0, "color": Data.LORD_COLORS[i]})
	game.new_game(cfg, 1, {"seed": 4242})
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	await process_frame
	var gs = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
	await create_timer(0.6).timeout
	for m in gs.modal_layer.get_children():
		m.queue_free()
	gs.map_view.input_enabled = true
	gs.close_guide()
	var mv = gs.map_view
	var t0 := Time.get_ticks_msec()
	while not mv.terrain_art.done() and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	var cap = game.provinces[game.lords[0]["capital"]]
	var names := ["spring", "summer", "autumn", "winter"]
	for s in [0, 2, 3]:
		game.season = s
		mv.season_snow = -1.0  # no fade in screenshots
		for z in [[0.7, "far"], [1.6, "mid"], [5.0, "close"]]:
			mv.jump_to(cap["center"] + Vector2(30, 10), z[0])
			mv._clamp_camera()
			await create_timer(0.4).timeout
			await _snap("%s/%s_%s.png" % [out, names[s], z[1]])
	# The skill choice after a hero levels up, in winter (snowflake in the sidebar).
	var h: int = Heroes.of_lord(0)[0]
	Heroes.gain_xp(h, 3)
	gs._show_hero_picks()
	await _snap(out + "/skill_choice.png")
	for m in gs.modal_layer.get_children():
		m.queue_free()
	Heroes.choose_skill(h, game.heroes[h]["picks"][0][0])
	Heroes.gain_xp(h, 6)
	Heroes.choose_skill(h, game.heroes[h]["picks"][0][1])
	gs._show_heroes()
	await _snap(out + "/heroes_list.png")
	for m in gs.modal_layer.get_children():
		m.queue_free()
	cap["moved"] = true
	cap["snowbound"] = true
	gs.selected = cap["id"]
	gs._fill_card()
	await _snap(out + "/snowbound_card.png")
	gs._show_move_dialog(cap["neighbors"][0])
	await _snap(out + "/winter_march.png")
	quit()
