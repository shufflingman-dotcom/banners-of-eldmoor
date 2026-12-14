extends SceneTree
## Renders screenshots of each screen. Run under a display (xvfb) with:
## godot --rendering-driver opengl3 -s res://tests/shot.gd -- <outdir>

var out := "/tmp"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	call_deferred("_run")


func _snap(name: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	print("saved ", name)


func _run() -> void:
	var game = root.get_node("Game")
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _snap("01_title")
	main.show_setup()
	await _snap("02_setup")
	var cfg := []
	for i in 5:
		cfg.append({"name": Data.DEFAULT_LORD_NAMES[i], "house": Data.DEFAULT_HOUSES[i], "faction": Data.FACTION_ORDER[i], "ai": i != 0, "color": Data.LORD_COLORS[i]})
	game.new_game(cfg, 1)
	main.start_game()
	var gs = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
	await _snap("03_turn_start")
	await create_timer(0.5).timeout
	gs.modal_layer.get_child(0).queue_free()
	gs.close_guide()
	gs.map_view.input_enabled = true
	gs.map_view.camera.zoom = Vector2(0.62, 0.62)
	gs.map_view.camera.position = game.map_size / 2
	await _snap("04_map_overview")
	var cap = game.lords[0]["capital"]
	gs.selected = cap
	gs.map_view.camera.position = game.provinces[cap]["center"]
	gs.map_view.camera.zoom = Vector2(1.1, 1.1)
	gs._dirty = true
	await _snap("05_province")
	gs._show_hire()
	await _snap("06_hire")
	gs.modal_layer.get_child(gs.modal_layer.get_child_count() - 1).queue_free()
	gs._show_sell()
	await _snap("07_sell")
	gs.modal_layer.get_child(gs.modal_layer.get_child_count() - 1).queue_free()
	gs._start_move()
	await _snap("08_march")
	var p = game.provinces[cap]
	var tgt = p["neighbors"].filter(func(n): return game.provinces[n]["owner"] != 0)[0]
	var b = game.move_army(p, game.provinces[tgt], p["army"].duplicate())
	gs._cancel_move()
	gs._run_battle(b)
	b.step(); b.step()
	gs.modal_layer.get_child(gs.modal_layer.get_child_count() - 1)._update()
	await _snap("09_battle")
	for m in gs.modal_layer.get_children():
		m.queue_free()
	# Fast-forward an all-AI realm for a late-game map.
	for c in cfg:
		c["ai"] = true
	cfg[0]["ai"] = false
	game.new_game(cfg, 1)
	for i in 40:
		game.lords[0]["ai"] = true
		game.end_turn()
	game.lords[0]["ai"] = false
	gs.selected = -1
	gs.map_view.camera.zoom = Vector2(0.62, 0.62)
	gs.map_view.camera.position = game.map_size / 2
	gs._dirty = true
	await _snap("10_midgame")
	gs.map_view.camera.zoom = Vector2(1.6, 1.6)
	gs.map_view.camera.position = game.provinces[game.lords[1]["capital"]]["center"]
	await _snap("11_closeup")
	# Portrait sheet: every unit of every race.
	var sheet := GridContainer.new()
	sheet.columns = 5
	for fid in Data.FACTION_ORDER:
		for u in Data.FACTIONS[fid]["units"]:
			sheet.add_child(UnitPortrait.new(fid, u["id"], 110))
	main.ui_root.add_child(sheet)
	await _snap("12_portraits")
	quit()
