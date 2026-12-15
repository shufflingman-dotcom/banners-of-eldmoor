extends "res://tests/late_test.gd"
## See tests/scouts_shot.gd.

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
	seed(11)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var cfg := []
	for i in 5:
		cfg.append({"name": Data.DEFAULT_LORD_NAMES[i], "house": Data.DEFAULT_HOUSES[i], "faction": Data.FACTION_ORDER[i], "ai": i != 0, "color": Data.LORD_COLORS[i]})
	Game.new_game(cfg, 1)
	main.start_game()
	var gs = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
	await create_timer(0.5).timeout
	for c in gs.modal_layer.get_children():
		if c is IntroReveal:
			c.finish()
	await create_timer(0.8).timeout
	for c in gs.modal_layer.get_children():
		c.queue_free()
	await process_frame

	# The rules side.
	var t := Scouts.totals(0)
	_check("totals count your lands", t["lands"] == Game.province_count(0))
	_check("totals count your soldiers", t["men"] == Game.lord_men(0))
	_check("totals count your gold", t["gold"] == Game.lords[0]["gold"])
	var food := 0
	for p in Game.lord_provinces(0):
		food += p["food"]
	_check("totals add up every granary", t["food"] == food)
	_check("estimate 1,234 -> 1,200", Scouts.estimate(1234) == 1200)
	_check("estimate 87 -> 90", Scouts.estimate(87) == 90)
	_check("estimate 25,600 -> 26,000", Scouts.estimate(25600) == 26000)
	_check("you see your own exact army", Scouts.shown(0, 0, "men", 1234) == 1234)
	_check("rivals' army is a guess", Scouts.shown(0, 1, "men", 1234) == 1200)
	_check("rivals' land is exact", Scouts.shown(0, 1, "lands", 13) == 13)
	# Make lord 2 the clear gold leader.
	Game.lords[2]["gold"] = 999999
	var rep := Scouts.report(0)
	_check("gold leader is lord 2", rep["leaders"]["gold"] == [2])
	_check("rank works", Scouts.rank(rep["all"], 2, "gold") == 1)
	_check("first turn: no arrows yet", rep["prev"].is_empty())

	# The guide opens on the start-of-turn menu; its Scouts' Report button opens the report.
	gs.open_guide(0)
	await process_frame
	var sc: Button = gs.guide._body.find_child("MenuScouts", true, false)
	_check("menu has a Scouts' Report button", sc != null)
	if sc:
		sc.pressed.emit()
	await process_frame
	_check("the button opens the Scouts' Report", gs.guide.STEPS[gs.guide.step]["key"] == "scouts")
	var table: GridContainer = gs.guide._body.find_child("ScoutTable", true, false)
	_check("report table is there", table != null)
	if table:
		_check("one row per living lord", table.get_child_count() == table.columns * (1 + Scouts.living().size()))
	await _snap("1_guide_scouts")

	# Next season: armies grow, the arrows show it.
	var stamp := Game.year * 4 + Game.season
	var cap: Dictionary = Game.provinces[Game.lords[0]["capital"]]
	Game.season = (Game.season + 1) % 4
	if Game.season == 0:
		Game.year += 1
	cap["army"]["militia"] = cap["army"].get("militia", 0) + 500
	Game.lords[0]["gold"] -= 100
	Scouts.note_turn(0)
	_check("turn noted", int(Game.lords[0]["scouts"]["stamp"]) != stamp)
	rep = Scouts.report(0)
	_check("army up arrow", Scouts.change(0, rep, 0, "men") == 1)
	_check("gold down arrow", Scouts.change(0, rep, 0, "gold") == -1)
	_check("land unchanged", Scouts.change(0, rep, 0, "lands") == 0)
	Scouts.note_turn(0)
	_check("noting twice in a season keeps the arrows", Scouts.change(0, Scouts.report(0), 0, "men") == 1)
	gs.open_guide("scouts")
	await _snap("2_guide_scouts_arrows")
	gs.guide._body_scroll.scroll_vertical = 10000
	await _snap("3_guide_scouts_table")

	# Saved and loaded: the record survives (JSON turns keys into strings).
	_check("saved", Game.save_game())
	_check("loaded", Game.load_game())
	rep = Scouts.report(0)
	_check("arrows survive a save", Scouts.change(0, rep, 0, "men") == 1)
	# An old save has no record: no arrows, no errors.
	Game.lords[0].erase("scouts")
	rep = Scouts.report(0)
	_check("old save: report works without a record", rep["prev"].is_empty() and rep["all"].size() == Scouts.living().size())
	Scouts.note_turn(0)
	_check("old save: first turn noted", Game.lords[0].has("scouts"))

	# From the Realm page.
	gs.close_guide()
	gs._show_realm()
	await process_frame
	var btn: Button = gs.modal_layer.find_child("ScoutsButton", true, false)
	_check("Realm page has a Scouts' Report button", btn != null)
	if btn:
		btn.pressed.emit()
	await _snap("4_realm_scouts_dialog")
	var n: int = gs.modal_layer.find_children("ScoutTable", "", true, false).size()
	_check("dialog shows the table", n == 1)
	print("scouts_shot: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
