extends "res://tests/late_test.gd"
## See tests/replay_shot.gd. Checks that watching rival turns ends with exactly the map the
## rules produced (played to the end, and skipped halfway), and screenshots both effects.

var out := "/tmp"
var fails := 0


func _snap(name: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	print("saved ", name)


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _same(a: Dictionary, b: Dictionary) -> bool:
	return var_to_str(a) == var_to_str(b)


func _replay_node(gs) -> Node:
	for c in gs.modal_layer.get_children():
		if c is TurnReplay:
			return c
	return null


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	seed(4242)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var cfg := []
	for i in 5:
		cfg.append({"name": Data.DEFAULT_LORD_NAMES[i], "house": Data.DEFAULT_HOUSES[i], "faction": Data.FACTION_ORDER[i], "ai": i != 0, "color": Data.LORD_COLORS[i]})
	Game.new_game(cfg, 1)
	Settings.guided_turns = false
	main.start_game()
	var gs = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
	await create_timer(0.3).timeout
	for c in gs.modal_layer.get_children():
		c.queue_free()
	# A few quick turns so the rivals have armies and start attacking.
	Settings.watch_enemy_turns = false
	for t in 6:
		gs._end_turn()
		for c in gs.modal_layer.get_children():
			c.queue_free()
		await process_frame
	# Played to the end.
	Settings.watch_enemy_turns = true
	var watched := false
	for attempt in 8:
		gs._end_turn()
		var tr = _replay_node(gs)
		if tr == null:
			for c in gs.modal_layer.get_children():
				c.queue_free()
			await process_frame
			continue
		watched = true
		var truth: Dictionary = tr._final
		var kinds := {}
		for r in tr._records:
			kinds[r["kind"]] = kinds.get(r["kind"], 0) + 1
		print("replay records: ", kinds)
		var shot := 0
		while is_instance_valid(tr) and shot < 4:
			await create_timer(1.1).timeout
			if is_instance_valid(tr):
				await _snap("replay_%d" % shot)
				shot += 1
		var t0 := Time.get_ticks_msec()
		while is_instance_valid(tr) and Time.get_ticks_msec() - t0 < 120000:
			await process_frame
		_check("replay finished by itself", not is_instance_valid(tr))
		_check("map after watching matches the rules", _same(Game.map_frame(), truth))
		_check("watching mode ended", not gs._replaying)
		break
	_check("a rival turn was shown", watched)
	for c in gs.modal_layer.get_children():
		c.queue_free()
	await process_frame
	# Skipped part way.
	var skipped := false
	for attempt in 8:
		gs._end_turn()
		var tr = _replay_node(gs)
		if tr == null:
			for c in gs.modal_layer.get_children():
				c.queue_free()
			await process_frame
			continue
		var truth: Dictionary = tr._final
		await create_timer(1.6).timeout
		if not is_instance_valid(tr):
			continue
		_check("map is rewound while watching", not _same(Game.map_frame(), truth) or tr._records.size() < 3)
		var skip: Button = tr.find_child("SkipButton", true, false)
		skip.pressed.emit()
		await process_frame
		skipped = true
		_check("skip closes it at once", not is_instance_valid(tr))
		_check("map after skip matches the rules", _same(Game.map_frame(), truth))
		break
	_check("skip was tried", skipped)
	for c in gs.modal_layer.get_children():
		c.queue_free()
	await process_frame
	# Confetti.
	Confetti.burst(gs.modal_layer)
	await create_timer(0.35).timeout
	await _snap("confetti_early")
	await create_timer(0.8).timeout
	await _snap("confetti_mid")
	print("replay test: %d problem(s)" % fails)
	quit(1 if fails > 0 else 0)


