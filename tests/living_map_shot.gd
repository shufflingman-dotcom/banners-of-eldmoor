extends SceneTree
## Screenshots for the living map: watercolour realm washes, mist over unexplored lands,
## painted roads and bridges, moving water and cloud shadows.
## godot --rendering-driver opengl3 --resolution 1280x720 -s res://tests/living_map_shot.gd -- <outdir>
## Prints a few checks ("living map: ...") and quits with an error code if one fails.

var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _snap(path: String, frames := 8) -> void:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)


## Like the game: the camera stays over the map (jump_to alone does not keep it there).
func _go(mv, at: Vector2, zoom: float) -> void:
	mv.jump_to(at, zoom)
	mv._clamp_camera()


func _check(ok: bool, what: String) -> void:
	print("living map: ", "ok   " if ok else "FAIL ", what)
	if not ok:
		failed = true


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp"
	var game = root.get_node("Game")
	var settings = root.get_node("Settings")
	settings.map_fog = true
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

	# Fog: own lands and their neighbours are clear, the rest is misted; the AI is not affected.
	mv.refresh()
	var me := 0
	var cap = game.provinces[game.lords[me]["capital"]]
	_check(not mv.is_fogged(cap["id"]), "own capital is clear")
	var all_near_clear := true
	for n in cap["neighbors"]:
		if mv.is_fogged(n):
			all_near_clear = false
	_check(all_near_clear, "neighbours of own land are clear")
	_check(mv.fogged.size() > 60, "most of the world starts misted (%d of %d)" % [mv.fogged.size(), game.provinces.size()])
	_check(mv.roads != null and mv.roads.roads.size() > 100, "roads loaded (%d, bridges %d)" % [mv.roads.roads.size() if mv.roads else 0, mv.roads.bridges.size() if mv.roads else 0])
	# The explored lands survive a save and load.
	var before: int = game.lords[me]["explored"].size()
	game.save_game()
	game.load_game()
	_check(game.lords[me]["explored"].size() == before and game.is_explored(me, cap["id"]), "explored lands kept in the save (%d)" % before)
	mv.refresh()

	_go(mv, cap["center"], 0.62)
	await _snap(out + "/1_overview_fog.png")
	_go(mv, cap["center"] + Vector2(40, 0), 1.4)
	await _snap(out + "/2_realm_wash.png")
	# Up close on the nearest bridge, and on the capital's roads.
	var best = null
	for b in mv.roads.bridges:
		if best == null or b["pos"].distance_to(cap["center"]) < best["pos"].distance_to(cap["center"]):
			best = b
	if best:
		settings.map_fog = false
		await _snap(out + "/x.png", 2)
		_go(mv, best["pos"], 5.0)
		await _snap(out + "/3_bridge_close.png")
		_go(mv, best["pos"], 2.2)
		await _snap(out + "/4_river_a.png")
		await create_timer(2.0).timeout
		await _snap(out + "/5_river_b.png")
		if OS.get_cmdline_user_args().has("--frames"):
			# Frames for a short clip of the moving water (tools can make a GIF of them).
			for f in 24:
				await create_timer(0.2).timeout
				await _snap(out + "/frame_%02d.png" % f, 1)
		settings.map_fog = true
	_go(mv, cap["center"] + Vector2(0, 20), 3.2)
	await _snap(out + "/6_town_roads.png")
	# The mist's edge up close, and the same view with the mist turned off.
	var edge = null
	for n in cap["neighbors"]:
		for m in game.provinces[n]["neighbors"]:
			if mv.is_fogged(m) and edge == null:
				edge = (game.provinces[n]["center"] + game.provinces[m]["center"]) * 0.5
	if edge:
		_go(mv, edge, 1.6)
		await _snap(out + "/7_fog_edge.png")
	settings.map_fog = false
	await _snap(out + "/8_fog_off.png")
	_check(mv.fogged.is_empty(), "mist off in settings clears the map")
	# A rival lord's realm and its watercolour wash, with the mist off.
	var rival = game.provinces[game.lords[1]["capital"]]
	_go(mv, rival["center"], 1.1)
	await _snap(out + "/9_rival_wash.png")
	_go(mv, game.map_size / 2, 0.45)
	await _snap(out + "/10_world_no_fog.png")
	settings.map_fog = true
	quit(1 if failed else 0)
