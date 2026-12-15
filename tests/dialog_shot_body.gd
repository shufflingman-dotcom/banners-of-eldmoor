extends "res://tests/late_test.gd"
## See tests/dialog_shot.gd.

var out := "/tmp"
var fails := 0


func _snap(name: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var size := DisplayServer.window_get_size()
	root.get_viewport().get_texture().get_image().save_png("%s/%s_%dx%d.png" % [out, name, size.x, size.y])


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


## True if any sidebar number is partly (not wholly) hidden by the open dialog's panel.
func _numbers_clipped(gs, panel: Control) -> bool:
	if not gs.sidebar.is_visible_in_tree() or gs.sidebar.modulate.a < 0.01:
		return false
	var pr: Rect2 = panel.get_global_rect()
	for key in gs.sidebar.stat_values:
		var r: Rect2 = gs.sidebar.stat_values[key].get_global_rect()
		if pr.intersects(r):
			return true
	return false


func _panel_of(back: Control) -> Control:
	return back.get_child(0).get_child(0)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if "touch" in args:
		Settings.debug_touch = true
	Settings.ui_scale = 0.0
	Settings.apply_ui_scale()
	seed(99)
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
	gs.map_view.input_enabled = true
	gs._start_tutorial()
	gs.selected = Game.lords[0]["capital"]
	gs._dirty = true
	await _snap("dialog_none")
	_check("tutorial shows on the open map", gs.tutorial.is_visible_in_tree())
	var dialogs := {
		"hire": gs._show_hire, "sell": gs._show_sell, "fortify": gs._show_build,
		"realm": gs._show_realm, "menu": gs._show_menu, "heroes": gs._show_heroes,
	}
	for name in dialogs:
		dialogs[name].call()
		await _snap("dialog_" + name)
		var back: Control = gs.modal_layer.get_child(gs.modal_layer.get_child_count() - 1)
		_check("%s: tutorial hidden under the dialog" % name, not gs.tutorial.is_visible_in_tree())
		_check("%s: sidebar numbers not cut by the dialog" % name, not _numbers_clipped(gs, _panel_of(back)))
		back.queue_free()
		await _snap("dialog_closed")
		_check("%s: tutorial back after closing" % name, gs.tutorial.is_visible_in_tree())
	# An event's "Show me" over the full-screen turn guide (Ollie's iPhone report).
	gs.tutorial.queue_free()
	gs.open_guide(0)
	var prov: int = Game.lords[0]["capital"]
	Game.pending_events.append({"lord": 0, "id": Events.data()["events"][0]["id"], "prov": prov})
	gs._show_pending_events()
	await _snap("event_over_guide")
	var ev: Control = gs.modal_layer.get_child(gs.modal_layer.get_child_count() - 1)
	var show_btn: Button = null
	for b in ev.find_children("*", "Button", true, false):
		if b.text == "Show me":
			show_btn = b
	_check("event has a Show me button", show_btn != null)
	if show_btn:
		show_btn.pressed.emit()
		await _snap("event_show_me")
		_check("show me: event dialog set aside", not ev.visible)
		_check("show me: turn guide set aside", not gs.guide.visible)
		_check("show me: map is visible and takes input", gs.map_view.visible and gs.map_view.input_enabled)
		_check("show me: land selected", gs.selected == prov)
		_check("show me: back bar shown", gs._peek_bar.visible)
		gs.end_show_on_map()
		await _snap("event_back")
		_check("back: event dialog returns", ev.visible)
		_check("back: turn guide returns", gs.guide.visible)
		_check("back: bar gone", not gs._peek_bar.visible)
	print("dialog_shot: %d failures" % fails)
	quit(1 if fails > 0 else 0)
