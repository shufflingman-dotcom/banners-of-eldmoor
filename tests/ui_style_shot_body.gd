extends "res://tests/late_test.gd"

var out := "/tmp"


func _setup() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	# iPhone 15 (852x393 pt at the phone's auto scale 1.68), rendered at 2x.
	Settings.ui_scale = 1.68  # the window stretch doubles it at 1704x786
	Settings.apply_ui_scale()


func _snap(name: String) -> void:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	print("saved ", name)


func _run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(0.5).timeout
	main.show_setup()
	await _snap("setup")
	var cfg := []
	for i in 4:
		cfg.append({"name": Data.DEFAULT_LORD_NAMES[i], "house": Data.DEFAULT_HOUSES[i], "faction": Data.FACTION_ORDER[i], "ai": i != 0, "color": Data.LORD_COLORS[i]})
	Game.new_game(cfg, 1)
	main.start_game()
	await create_timer(0.6).timeout
	var gs = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
	for c in gs.modal_layer.get_children():
		c.queue_free()
	await _snap("guide_hire")
	# A Bandit Uprising pop-up over the guide.
	var mine: Array = Game.provinces.filter(func(p): return p["owner"] == 0)
	Game.pending_events.append({"id": "revolt", "lord": 0, "prov": mine[mine.size() - 1]["id"],
		"result": mine[mine.size() - 1]["name"] + " is lost"})
	gs._show_pending_events()
	await create_timer(0.4).timeout
	await _snap("event")
	for c in gs.modal_layer.get_children():
		c.queue_free()
	gs.close_guide()
	gs.selected = Game.lords[0]["capital"]
	gs._show_hire()
	await create_timer(0.4).timeout
	await _snap("hire")
	quit()
