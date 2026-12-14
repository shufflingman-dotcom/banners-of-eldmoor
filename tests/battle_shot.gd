extends SceneTree
## Screenshots of the animated battlefield with huge armies on several
## terrains. Run under xvfb:
## godot --rendering-driver opengl3 -s res://tests/battle_shot.gd -- <outdir>

var out := "/tmp"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	call_deferred("_run")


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
		await create_timer(1.0).timeout
		if idx == 0:
			for r in 3:
				bs._fight_round()
				await create_timer(1.9).timeout
			await _snap("battle_%d_%s_later" % [idx, c[0]])
			bs._start_auto()
			bs._skip()
			await create_timer(2.5).timeout
			await _snap("battle_%d_%s_end" % [idx, c[0]])
		bs.queue_free()
		idx += 1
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
