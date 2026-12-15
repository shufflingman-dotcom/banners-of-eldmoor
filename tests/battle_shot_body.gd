extends "res://tests/late_test.gd"
## Screenshots of the animated battlefield with huge armies on several
## terrains. Run under xvfb:
## godot --rendering-driver opengl3 -s res://tests/battle_shot.gd -- <outdir>

var out := "/tmp"


func _setup() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]


func _snap(name: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	print("saved ", name)


func _find(terrain: String, castle: int) -> int:
	var game = root.get_node("Game")
	for p in game.provinces:
		if p["terrain"] == terrain:
			p["castle"] = castle
			return p["id"]
	return 0


func _run() -> void:
	var game = root.get_node("Game")
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var cfg := []
	for i in 5:
		cfg.append({"name": Data.DEFAULT_LORD_NAMES[i], "house": Data.DEFAULT_HOUSES[i], "faction": Data.FACTION_ORDER[i], "ai": i != 0, "color": Data.LORD_COLORS[i]})
	game.new_game(cfg, 1)
	var layer := CanvasLayer.new()
	layer.layer = 50
	var theme := UIKit.make_theme()
	root.add_child(layer)
	var cases := [
		["plains", 0, 0, 3, {"swordsmen": 900, "archers": 700, "pikemen": 600, "knights": 300, "crossbowmen": 400}, {"stabbers": 1800, "shortbows": 900, "spikegang": 700, "wolfriders": 400, "cavetrolls": 40}],
		["forest", 0, 1, 4, {"bladedancers": 120, "longbows": 160, "stagriders": 40, "spearwardens": 90}, {"axemen": 150, "throwers": 80, "raiders": 40, "berserkers": 30}],
		["hills", 2, 2, 0, {"shadeblades": 600, "hexbolts": 500, "halberds": 400, "nightriders": 200, "witchguard": 60}, {"swordsmen": 300, "archers": 300, "pikemen": 200, "militia": 150}],
		["marsh", 1, 3, 2, {"stabbers": 400, "shortbows": 200}, {"shadeblades": 100, "hexbolts": 80}],
		["mountains", 3, 0, 1, {"knights": 120, "swordsmen": 300}, {"longbows": 200, "spearwardens": 150, "bladedancers": 100}],
	]
	var idx := 0
	for c in cases:
		var pid := _find(c[0], c[1])
		var b := Battle.new(c[2], c[3], pid, pid, c[4], c[5], c[1], c[0])
		var bs := BattleScreen.new(b)
		bs.theme = theme
		layer.add_child(bs)
		await _snap("battle_%d_%s_start" % [idx, c[0]])
		bs._fight_round()
		await create_timer(0.55).timeout
		await _snap("battle_%d_%s_volley" % [idx, c[0]])
		await create_timer(0.5).timeout
		await _snap("battle_%d_%s_clash" % [idx, c[0]])
		if idx == 2:
			bs.field.zoom_at(bs.field.size * Vector2(0.5, 0.5), 2.5)
			await _snap("battle_%d_%s_zoom" % [idx, c[0]])
		await create_timer(1.0).timeout
		if idx == 0:
			# Zoomed in on the clash, as a pinch or the + button would.
			bs._fight_round()
			await create_timer(0.95).timeout
			bs.field.zoom_at(bs.field.size / 2.0, 3.0)
			await _snap("battle_%d_%s_zoom3" % [idx, c[0]])
			bs.field.zoom_at(bs.field.size / 2.0, 1.0)
			await create_timer(1.0).timeout
			for r in 3:
				bs._fight_round()
				await create_timer(1.9).timeout
			await _snap("battle_%d_%s_later" % [idx, c[0]])
			bs._start_auto()
			bs._skip()
			await process_frame
			if is_instance_valid(bs._film):
				bs._film.queue_free()  # show the field under the victory film
			await create_timer(0.6).timeout
			await _snap("battle_%d_%s_won" % [idx, c[0]])
			await create_timer(1.9).timeout
			await _snap("battle_%d_%s_end" % [idx, c[0]])
		bs.queue_free()
		idx += 1
	await _touch_zoom_check(layer, theme)
	# Frame time with the biggest case, for a rough performance check.
	var pid := _find("plains", 0)
	var big := Battle.new(0, 3, pid, pid, {"swordsmen": 5000, "archers": 4000, "knights": 2000}, {"stabbers": 9000, "shortbows": 4000, "wolfriders": 2000}, 0, "plains")
	var bs := BattleScreen.new(big)
	layer.add_child(bs)
	await process_frame
	bs._fight_round()
	var t0 := Time.get_ticks_usec()
	var proc := 0.0
	for i in 60:
		await process_frame
		proc += Performance.get_monitor(Performance.TIME_PROCESS)
	var t1 := Time.get_ticks_usec()
	for i in 20:
		bs.field._place(0.016)
	print("figures: %d, placing them takes %.2f ms" % [bs.field.blocks.reduce(func(a, b): return a + b["n"], 0), (Time.get_ticks_usec() - t1) / 20000.0])
	print("script process time: %.2f ms per frame" % (proc / 60.0 * 1000.0))
	print("60 frames, big battle: %.1f ms per frame" % ((Time.get_ticks_usec() - t0) / 60000.0))
	quit()


func _touch(idx: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = pos
	e.pressed = pressed
	root.push_input(e)


func _drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = pos
	e.relative = rel
	root.push_input(e)


## A two-finger pinch on the battlefield must zoom the field, not the whole
## interface, and a one-finger drag then pans it.
func _touch_zoom_check(layer: CanvasLayer, theme: Theme) -> void:
	var pid := _find("plains", 0)
	var b := Battle.new(0, 3, pid, pid, {"swordsmen": 300}, {"stabbers": 300}, 0, "plains")
	var bs := BattleScreen.new(b)
	bs.theme = theme
	layer.add_child(bs)
	await _frames_n(4)
	var f: BattleField = bs.field
	var ui0: float = Settings.ui_scale
	var xf := root.get_final_transform()
	var c := xf * f.get_global_rect().get_center()
	_touch(0, c - Vector2(30, 0), true)
	_touch(1, c + Vector2(30, 0), true)
	for i in 10:
		_drag(0, c - Vector2(30 + i * 8, 0), Vector2(-8, 0))
		_drag(1, c + Vector2(30 + i * 8, 0), Vector2(8, 0))
		await process_frame
	_touch(0, c - Vector2(110, 0), false)
	_touch(1, c + Vector2(110, 0), false)
	await process_frame
	var z := f.get_zoom()
	var pan0: Vector2 = f._pan
	_touch(0, c, true)
	for i in 5:
		_drag(0, c + Vector2(i * 10, 0), Vector2(10, 0))
		await process_frame
	_touch(0, c + Vector2(40, 0), false)
	await process_frame
	var ok := z > 2.0 and is_equal_approx(Settings.ui_scale, ui0) and f._pan.x > pan0.x
	print("touch zoom: field zoom %.2f, ui scale %.2f -> %.2f, pan %.0f -> %.0f: %s" % [z, ui0, Settings.ui_scale, pan0.x, f._pan.x, "OK" if ok else "FAIL"])
	bs.queue_free()
	await process_frame


func _frames_n(n: int) -> void:
	for i in n:
		await process_frame
