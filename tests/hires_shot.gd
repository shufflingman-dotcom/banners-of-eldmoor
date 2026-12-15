extends SceneTree
## Screenshots for the full-size painted map pieces, terrain overlays, name tabs and frame.
## godot --rendering-driver opengl3 -s res://tests/hires_shot.gd -- <outdir>
## Saves overview, a mountain land up close, and the same close-up with and without the
## full-size pieces (hires_on / hires_off), and prints how many pieces were loaded.

func _initialize() -> void:
	call_deferred("_run")


func _snap(path: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)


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
	var mv = gs.map_view
	var t0 := Time.get_ticks_msec()
	while mv.terrain_art.is_processing() and Time.get_ticks_msec() - t0 < 20000:
		await process_frame  # terrain pieces build over a few frames
	print("terrain overlay pieces: ", mv.terrain_art.pieces)
	mv.jump_to(game.map_size / 2, 0.62)
	await _snap(out + "/overview.png")
	# The mountain land nearest the middle of the central range.
	var mountain = null
	for p in game.provinces:
		if p["terrain"] == "mountains" and (mountain == null or p["center"].distance_to(Vector2(1000, 420)) < mountain["center"].distance_to(Vector2(1000, 420))):
			mountain = p
	if mountain:
		mv.jump_to(mountain["center"], 2.4)
		await _snap(out + "/mountains.png")
	var cap = game.provinces[game.lords[0]["capital"]]
	mv.jump_to(cap["center"] + Vector2(-60, 40), 6.0)
	await _snap(out + "/hires_on.png")
	print("pieces loaded: ", mv.hires.loaded_count() if mv.hires else -1, ", whole-map sprite hidden: ", not mv.sprite.visible)
	if mv.hires:
		mv.hires.disable()
	await _snap(out + "/hires_off.png")
	quit()
