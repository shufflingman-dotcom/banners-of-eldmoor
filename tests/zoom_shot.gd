extends SceneTree
## Screenshots of the map at increasing zoom around a capital.
## godot --rendering-driver opengl3 -s res://tests/zoom_shot.gd -- <outdir>

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp"
	var game = root.get_node("Game")
	var cfg := []
	for i in 5:
		cfg.append({"name": "L%d" % i, "house": "H%d" % i, "faction": Data.FACTION_ORDER[i], "ai": i != 0, "color": Data.LORD_COLORS[i]})
	game.new_game(cfg, 1)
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
	var cap = game.provinces[game.lords[0]["capital"]]
	for z in [1.2, 2.2, 4.0, 7.0, 12.0]:
		gs.map_view.camera.zoom = Vector2(z, z)
		gs.map_view.camera.position = cap["center"] + Vector2(10, 12)
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("%s/zoom_%04.1f.png" % [out, z])
		print("saved zoom ", z)
	quit()
