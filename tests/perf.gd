extends SceneTree
## Frame-time benchmark for the map. Holds the camera at several zoom levels,
## then sweeps zoom in and out, and prints average / worst frame times.
## godot --rendering-driver opengl3 -s res://tests/perf.gd [-- <width> <height>]
## Under xvfb this runs on a software GPU, so read the numbers as relative.

func _initialize() -> void:
	call_deferred("_run")


func _measure(label: String, frames: int, step: Callable) -> void:
	var worst := 0.0
	var total := 0.0
	var script := 0.0
	for i in frames:
		step.call(i)
		var t0 := Time.get_ticks_usec()
		await process_frame
		var dt := (Time.get_ticks_usec() - t0) / 1000.0
		total += dt
		worst = maxf(worst, dt)
		script += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	print("%-22s avg %6.2f ms  worst %6.2f ms  script %5.2f ms  draws %4d  items %5d" % [
		label, total / frames, worst, script / frames,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))])


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 2:
		root.size = Vector2i(int(args[0]), int(args[1]))
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var game = root.get_node("Game")
	var cfg := []
	for i in 5:
		cfg.append({"name": "L%d" % i, "house": "H%d" % i, "faction": Data.FACTION_ORDER[i], "ai": i != 0, "color": Data.LORD_COLORS[i]})
	game.new_game(cfg, 1, {"seed": 4242})  # same map setup every run, so runs compare
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	await process_frame
	var gs = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
	await create_timer(0.6).timeout
	for m in gs.modal_layer.get_children():
		m.queue_free()
	if gs.has_method("close_guide"):
		gs.close_guide()  # the full-screen turn guide hides (and pauses) the map
	var mv = gs.map_view
	var cam: Camera2D = mv.camera
	var cap: Vector2 = game.provinces[game.lords[0]["capital"]]["center"]
	var set_cam := func(z: float, pos: Vector2) -> void:
		if mv.has_method("jump_to"):
			mv.jump_to(pos, z)
		else:
			cam.zoom = Vector2(z, z)
			cam.position = pos
	print("viewport ", root.size)
	for z in [0.6, 1.2, 2.2, 4.0, 7.0, 12.0]:
		set_cam.call(z, cap)
		for i in 10:
			await process_frame
		await _measure("hold zoom %4.1f" % z, 60, func(_i): pass)
	await _measure("sweep zoom 0.5-10", 120, func(i: int):
		set_cam.call(0.5 * pow(20.0, 0.5 - 0.5 * cos(i / 120.0 * TAU)), cap))
	await _measure("pan at zoom 4", 120, func(i: int):
		set_cam.call(4.0, cap + Vector2(cos(i / 120.0 * TAU), sin(i / 120.0 * TAU)) * 260.0))
	quit()
