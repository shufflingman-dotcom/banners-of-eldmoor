extends "res://tests/late_test.gd"
## See tests/intro_shot.gd.

var out := "/tmp"
var fails := 0


func _snap(name: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if "touch" in args:
		Settings.debug_touch = true
	Settings.ui_scale = 0.0
	Settings.apply_ui_scale()
	Settings.guided_turns = true
	seed(7)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var cfg := []
	for i in 5:
		cfg.append({"name": Data.DEFAULT_LORD_NAMES[i], "house": Data.DEFAULT_HOUSES[i], "faction": Data.FACTION_ORDER[i], "ai": i != 0, "color": Data.LORD_COLORS[i]})
	Game.new_game(cfg, 1)
	main.start_game()
	var gs = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
	await create_timer(0.5).timeout
	var intro = gs.modal_layer.get_children().filter(func(c): return c is IntroReveal)
	_check("the reveal plays at the start of a new game", intro.size() == 1)
	_check("the turn guide waits for it", not gs.guide.visible)
	_check("your lands glow", gs.map_view.realm_glow > 0.9)
	await _snap("1_whole_map")
	await create_timer(2.0).timeout
	await _snap("2_flying_in")
	await create_timer(2.2).timeout
	await _snap("3_your_castle")
	var cap: Vector2 = gs.map_view.world_to_screen(Game.provinces[Game.lords[0]["capital"]]["center"])
	_check("castle on screen after the fly-in", Rect2(Vector2.ZERO, gs.map_view.get_viewport_rect().size).has_point(cap))
	if intro.size() == 1:
		intro[0].finish()
	await create_timer(1.0).timeout
	_check("the guide opens after it", gs.guide.visible)
	_check("glow settles", gs.map_view.realm_glow < 0.05)
	_check("not shown again", not IntroReveal.wanted(Game.lords[0]))
	for c in gs.modal_layer.get_children():
		c.queue_free()
	gs.open_guide("build")
	await _snap("4_guide_build")
	gs.close_guide()
	await create_timer(0.3).timeout
	gs.map_view.focus_on(Game.lords[0]["capital"])
	await create_timer(1.0).timeout
	await _snap("5_map_your_castle")
	# Far from home: the Home button shows and points the way.
	var cap_c: Vector2 = Game.provinces[Game.lords[0]["capital"]]["center"]
	var far := Game.map_size - cap_c
	gs.map_view.jump_to(far, 1.4)
	await create_timer(0.3).timeout
	_check("Home button when the castle is off screen", gs.home_marker.home_btn.is_visible_in_tree())
	await _snap("6_home_button")
	gs.home_marker.home_btn.pressed.emit()
	await create_timer(1.5).timeout
	_check("Home flies back", not gs.home_marker.home_btn.visible)
	gs._deselect()
	gs.selected = Game.lords[0]["capital"]
	gs._show_build()
	await _snap("7_build_dialog")
	for c in gs.modal_layer.get_children():
		c.queue_free()
	await process_frame
	# Build somewhere without stone, to see the "where from" tips.
	for p in Game.lord_provinces(0):
		if p["castle"] == 0:
			gs.selected = p["id"]
			break
	gs._show_build()
	await _snap("8_build_dialog_unwalled")
	for c in gs.modal_layer.get_children():
		c.queue_free()
	# Buying the missing materials: costs gold at the merchants' price and builds.
	var bp: Dictionary = Game.provinces[gs.selected]
	if bp["castle"] == 0:
		bp["wood"] = 0
		Game.lords[0]["gold"] = 5000
		var cost: int = Game.shortfall_cost(bp)
		_check("missing wood priced at the merchants' rate", cost == Data.CASTLES[1]["wood"] * Data.BUY_PRICE["wood"])
		_check("can't plain-build without wood", not Game.can_build(bp))
		_check("Buy & Build works", Game.build_buying(bp) and bp["castle"] == 1 and Game.lords[0]["gold"] == 5000 - cost - Data.CASTLES[1]["gold"])
	for id in ["gold", "goods", "build"]:
		HelpBook.open(gs.modal_layer, id)
		await _snap("9_help_" + id)
		for c in gs.modal_layer.get_children():
			c.queue_free()
		await process_frame
	gs._show_realm()
	await _snap("10_realm")
	for c in gs.modal_layer.get_children():
		c.queue_free()
	await process_frame
	# My Castle: the realm's wealth screen, with sums that match the real start of turn.
	gs._go_capital()
	await create_timer(0.5).timeout
	var inc = gs.modal_layer.get_children().filter(func(c): return c.has_meta("income_screen"))
	_check("My Castle opens the wealth screen", inc.size() == 1)
	await _snap("11_wealth")
	var sc = inc[0].find_child("*", true, false) if inc.size() == 1 else null
	for c in gs.modal_layer.get_children():
		if c is CanvasItem:
			var scs = c.find_children("*", "ScrollContainer", true, false)
			if not scs.is_empty():
				scs[0].scroll_vertical = 100000
	await _snap("12_wealth_lands_to_take")
	for c in gs.modal_layer.get_children():
		c.queue_free()
	await process_frame
	gs._on_tap(Game.lords[0]["capital"])
	await process_frame
	_check("tapping your castle opens it too", gs.modal_layer.get_children().any(func(c): return c.has_meta("income_screen")))
	# province_yield is what the start of a turn really adds.
	var cp: Dictionary = Game.provinces[Game.lords[0]["capital"]]
	cp["pop"] = 1000
	var y: Dictionary = Game.province_yield(cp, 0)
	var before: int = cp["wood"]
	Game._start_turn_economy(0)
	_check("yield matches the turn's wood", cp["wood"] >= before + y["wood"] - 1 or cp.has("siege"))
	print("%d problem(s)" % fails)
	quit(1 if fails > 0 else 0)
