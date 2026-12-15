extends "res://tests/late_test.gd"
## Phone layout check: renders every screen at real iPhone/iPad sizes (in
## points, landscape) with each device's notch / home-indicator insets, then
## reports any button, slider or toggle that is
##   * smaller than Apple's 44 x 44 pt minimum touch target, or
##   * outside the safe area (under a notch, corner or the home bar).
## Run all devices with tools/phone_check.sh, or one device under a display:
##   xvfb-run -a -s "-screen 0 1400x1000x24" godot --rendering-driver opengl3 \
##     --resolution 852x393 -s res://tests/phone_check.gd -- <outdir> 1
## (the --resolution must match the device's size in DEVICES).
## Exits with code 1 if anything fails, so CI can gate on it.

const MIN_PT := 44.0
## name, size in points (landscape), safe insets left/top/right/bottom in points
const DEVICES := [
	["iPhone SE", Vector2i(667, 375), Vector4(0, 0, 0, 0)],
	["iPhone 15", Vector2i(852, 393), Vector4(59, 0, 59, 21)],
	["iPhone 15 Pro Max", Vector2i(932, 430), Vector4(59, 0, 59, 21)],
	["iPad Air", Vector2i(1180, 820), Vector4(0, 24, 0, 20)],
	["iPhone 15 upright", Vector2i(393, 852), Vector4(0, 59, 0, 34)],
]

var out := "/tmp"
var only := -1
var failures := 0
var report: Array[String] = []


func _setup() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		only = int(args[1])


func _frames(n := 4) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var settings = root.get_node("Settings")
	var game = root.get_node("Game")
	settings.debug_touch = true
	settings.ui_scale = 0.0
	settings.screen_margin = 0
	for di in DEVICES.size():
		if only >= 0 and di != only:
			continue
		var dev: Array = DEVICES[di]
		var name: String = dev[0]
		var slug := name.to_lower().replace(" ", "_")
		if DisplayServer.window_get_size() != dev[1]:
			report.append("!! window is %s, expected %s: pass --resolution %dx%d" % [DisplayServer.window_get_size(), dev[1], dev[1].x, dev[1].y])
			failures += 1
			continue
		settings.debug_safe_insets = dev[2]
		await _frames(6)
		settings.apply_ui_scale()
		var main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		await _frames()
		main.apply_safe_area()
		report.append("== %s %dx%d pt, UI scale %.2f" % [name, dev[1].x, dev[1].y, settings.effective_ui_scale()])
		if dev[1].y > dev[1].x:
			# Upright phone: the game must cover everything with the rotate card.
			await _frames()
			await RenderingServer.frame_post_draw
			root.get_viewport().get_texture().get_image().save_png("%s/%s_rotate.png" % [out, slug])
			if main.rotate_prompt.visible:
				report.append("  ok   rotate prompt")
			else:
				failures += 1
				report.append("  FAIL rotate prompt not shown")
			main.queue_free()
			await _frames()
			continue
		await _check(main, slug, "title", dev)
		var s = SettingsMenu.open(main.ui_root.get_child(0))
		for page in s._pages():
			s._show_page(page)
			await _check(main, slug, "settings_" + page.to_lower(), dev)
		s.queue_free()
		AchievementsDialog.open(main.ui_root.get_child(0))
		await _check(main, slug, "achievements", dev)
		main.show_setup()
		await _check(main, slug, "setup", dev)
		var cfg := []
		for i in 5:
			cfg.append({"name": Data.DEFAULT_LORD_NAMES[i], "house": Data.DEFAULT_HOUSES[i], "faction": Data.FACTION_ORDER[i], "ai": i != 0, "color": Data.LORD_COLORS[i]})
		game.new_game(cfg, 1)
		main.start_game()
		await _frames()
		var gs = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
		await _check(main, slug, "turn_start", dev)
		for c in gs.modal_layer.get_children():
			c.free()
		for gi in gs.guide.STEPS.size():
			gs.open_guide(gi)
			await _check(main, slug, "guide_" + gs.guide.STEPS[gi]["key"], dev)
		gs.close_guide()
		gs.map_view.input_enabled = true
		gs.selected = game.lords[0]["capital"]
		gs._dirty = true
		await _check(main, slug, "province", dev)
		gs._show_hire()
		await _check(main, slug, "hire", dev)
		for c in gs.modal_layer.get_children():
			c.free()
		gs._show_build()
		await _check(main, slug, "build", dev)
		for c in gs.modal_layer.get_children():
			c.free()
		HelpBook.open(gs.modal_layer, "build")
		await _check(main, slug, "help", dev)
		for c in gs.modal_layer.get_children():
			c.free()
		gs._show_realm()
		await _check(main, slug, "realm", dev)
		for c in gs.modal_layer.get_children():
			c.free()
		ScoutsReport.open(gs)
		await _check(main, slug, "scouts_dialog", dev)
		for c in gs.modal_layer.get_children():
			c.free()
		gs.show_income()
		await _check(main, slug, "wealth", dev)
		for c in gs.modal_layer.get_children():
			c.free()
		gs._show_menu()
		await _check(main, slug, "menu", dev)
		for c in gs.modal_layer.get_children():
			c.free()
		# Diplomacy: the envoys' table (with a truce to break), an envoy's offer.
		Diplomacy.make_pact(0, 1, "truce")
		DiplomacyUI.open(gs)
		await _check(main, slug, "diplomacy", dev)
		for c in gs.modal_layer.get_children():
			c.free()
		Game.diplo["offers"].append({"from": 2, "to": 0, "kind": "demand", "gold": 500, "made": Diplomacy.now()})
		DiplomacyUI.show_offers(gs)
		await _check(main, slug, "envoy", dev)
		for c in gs.modal_layer.get_children():
			c.free()
		Diplomacy.end_pact(0, 1)
		# Sieges: the storm-or-siege dialog, the camp on the map and its card, the breach prompt.
		var cap: Dictionary = Game.provinces[game.lords[0]["capital"]]
		var walled: Dictionary = Game.provinces[cap["neighbors"][0]]
		walled["owner"] = 1
		walled["castle"] = 2
		walled["army"] = {"militia": 300}
		gs.selected = cap["id"]
		gs._show_move_dialog(walled["id"])
		await _check(main, slug, "siege_or_storm", dev)
		for c in gs.modal_layer.get_children():
			c.free()
		Siege.start(0, cap, walled, {cap["army"].keys()[0]: int(cap["army"].values()[0] / 2)})
		Siege.of(walled)["turns"] = 9
		gs.map_view.input_enabled = true
		gs.selected = walled["id"]
		gs._dirty = true
		gs.map_view.focus_on(walled["id"])
		await _check(main, slug, "siege_card", dev)
		DiplomacyUI.show_breaches(gs)
		await _check(main, slug, "siege_breached", dev)
		for c in gs.modal_layer.get_children():
			c.free()
		Siege.lift(walled)
		gs.selected = game.lords[0]["capital"]
		gs._dirty = true
		# Tap any land to attack it: a neighbour's card (Attack button), a far land's card (why not).
		var cap2: Dictionary = Game.provinces[game.lords[0]["capital"]]
		var foe: Dictionary = Game.provinces[cap2["neighbors"][1]]
		foe["owner"] = 1
		gs.map_view.input_enabled = true
		gs._on_tap(foe["id"])
		gs.map_view.focus_on(foe["id"])
		await create_timer(0.6).timeout
		await _check(main, slug, "tap_attack", dev)
		if gs.card.find_child("TapAttackButton", true, false) == null:
			failures += 1
			report.append("  FAIL no Attack button on a neighbouring enemy land")
		gs._show_move_dialog(foe["id"], gs.attackers_of(foe)[0]["id"])
		await _check(main, slug, "tap_attack_dialog", dev)
		for c in gs.modal_layer.get_children():
			c.free()
		gs.map_view.input_enabled = true
		var far := -1
		var best := 0.0
		for q in Game.provinces:
			var d: float = q["center"].distance_to(cap2["center"])
			if q["owner"] != 0 and d > best and gs.attackers_of(q).is_empty() and q["neighbors"].all(func(n): return Game.provinces[n]["owner"] != 0):
				best = d
				far = q["id"]
		gs._on_tap(far)
		gs.map_view.focus_on(far)
		await create_timer(0.6).timeout
		await _check(main, slug, "tap_too_far", dev)
		if gs.card.find_child("AttackWayButton", true, false) == null:
			failures += 1
			report.append("  FAIL no way-there button on a far land")
		# Attack step: picking a target happens on the map.
		gs.open_guide("march")
		gs.pick_target_on_map(game.lords[0]["capital"])
		await create_timer(1.2).timeout
		await _check(main, slug, "march_on_map", dev)
		gs._back_from_move()
		gs.close_guide()
		gs.map_view.input_enabled = true
		# A big battle, Dark Elves (lord 2) attacking, so the victory film shows too.
		var pid: int = game.lords[0]["capital"]
		var b := Battle.new(2, 0, pid, pid, {"shadeblades": 900, "hexbolts": 700, "halberds": 600, "nightriders": 300, "witchguard": 80}, {"swordsmen": 300, "archers": 300, "pikemen": 200, "militia": 150, "knights": 50}, 0, "plains")
		gs._run_battle(b)
		await _check(main, slug, "battle", dev)
		var bs = gs.modal_layer.get_child(gs.modal_layer.get_child_count() - 1)
		bs._skip()
		await _frames(3)
		if bs._film != null:
			await create_timer(1.0).timeout
			await _check(main, slug, "battle_film", dev)
			bs._film._finish()
		await _check(main, slug, "battle_end", dev)
		for c in gs.modal_layer.get_children():
			c.free()
		await _frames()
		# Watching the rival lords: a made-up attack on one of our lands, held there.
		var mine: Dictionary = Game.provinces[Game.lords[0]["capital"]]
		var from_id: int = mine["neighbors"][0]
		var fr := Game.map_frame()
		var recs := [{"kind": "start", "lord": 1, "from": -1, "to": -1, "map": fr},
			{"kind": "attack", "lord": 1, "from": from_id, "to": mine["id"], "men": 1234, "defender": 0, "won": false, "lost": 300, "after": {}}]
		var tr := TurnReplay.new(gs.map_view, recs, fr)
		gs.modal_layer.add_child(tr)
		await create_timer(1.6).timeout
		await _check(main, slug, "rival_turn", dev)
		if is_instance_valid(tr):
			tr._skip()
		for c in gs.modal_layer.get_children():
			c.free()
		# The end of the game: the full-screen results, and the final map behind them.
		Game.winner = 0
		gs._over_shown = false
		gs._check_game_over()
		await create_timer(0.3).timeout
		await _check(main, slug, "game_over", dev)
		for c in gs.modal_layer.get_children():
			if c is EndScreen:
				c.view_map()
		await _check(main, slug, "game_over_map", dev)
		for c in gs.modal_layer.get_children():
			c.free()
		Game.winner = -1
		main.queue_free()
		await _frames()
	report.append("")
	report.append("%d problem(s)" % failures)
	var f := FileAccess.open(out + "/phone_report_%d.txt" % only, FileAccess.WRITE)
	f.store_string("\n".join(report) + "\n")
	f.close()
	print("\n".join(report))
	quit(1 if failures > 0 else 0)


func _check(main: Node, slug: String, screen: String, dev: Array) -> void:
	await _frames()
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, slug, screen])
	var win := Vector2(dev[1])
	var ins: Vector4 = dev[2]
	var safe := Rect2(ins.x, ins.y, win.x - ins.x - ins.z, win.y - ins.y - ins.w).grow(0.5)
	# UI units -> screen points (the window is sized in points here).
	var k := win.x / root.get_visible_rect().size.x
	var xf := Transform2D(0.0, Vector2(k, k), 0.0, Vector2.ZERO)
	var bad := []
	for c in _controls(main.ui_root):
		var r: Rect2 = xf * c.get_global_rect()
		if r.size.x < 1 or r.size.y < 1:
			continue
		# Only the visible part matters for buttons inside scroll areas.
		var clip := _clip_rect(c, xf)
		if clip.size != Vector2.ZERO:
			r = r.intersection(clip)
			if r.size.y < 2:
				continue
		var what := "%s '%s'" % [c.get_class(), c.get("text") if c.get("text") != null else ""]
		if r.size.y < MIN_PT - 0.5 or r.size.x < MIN_PT - 0.5:
			if clip.size == Vector2.ZERO or (xf * c.get_global_rect()).size.y < MIN_PT - 0.5:
				bad.append("small %s %.0fx%.0f pt" % [what, r.size.x, r.size.y])
		if not safe.encloses(r):
			bad.append("unsafe %s at %s" % [what, r])
	if bad.is_empty():
		report.append("  ok   %s" % screen)
	else:
		failures += bad.size()
		report.append("  FAIL %s" % screen)
		for b in bad:
			report.append("       " + b)


func _controls(n: Node) -> Array:
	var res := []
	for c in n.get_children():
		if c is Control and not c.is_visible_in_tree():
			continue
		if (c is BaseButton or c is Slider or c is LineEdit) and c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			res.append(c)
		res.append_array(_controls(c))
	return res


func _clip_rect(c: Control, xf: Transform2D) -> Rect2:
	var p := c.get_parent()
	while p:
		if p is ScrollContainer:
			return xf * (p as Control).get_global_rect()
		p = p.get_parent()
	return Rect2()
