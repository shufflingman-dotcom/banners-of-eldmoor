class_name Bench
extends Node
## Frame-rate check for the real web build. Open the game with #bench on the end of the address
## (…/banners-of-eldmoor/#bench): it starts a game, flies the camera around for about 20
## seconds and shows the average and worst frame times for each stage on screen.

var main: Node
var _lines: PackedStringArray = []
var _label: Label


static func wanted() -> bool:
	return OS.has_feature("web") and str(JavaScriptBridge.eval("window.location.hash", true)) == "#bench"


func _ready() -> void:
	_run.call_deferred()


func _stage(title: String, frames: int, step: Callable) -> void:
	var total := 0.0
	var worst := 0.0
	var slow := 0
	var last := Time.get_ticks_usec()
	for i in frames:
		step.call(i)
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		if i == 0:
			continue  # the first frame includes the jump to a new place
		total += ms
		worst = maxf(worst, ms)
		if ms > 25.0:
			slow += 1
	var avg := total / (frames - 1)
	_say("%-16s %5.1f fps   avg %5.1f ms   worst %5.1f ms   slow frames %d" % [title, 1000.0 / avg, avg, worst, slow])


func _say(line: String) -> void:
	_lines.append(line)
	print("BENCH ", line)
	if _label:
		_label.text = "\n".join(_lines)


func _run() -> void:
	var cfg := []
	for i in 5:
		cfg.append({"name": Data.DEFAULT_LORD_NAMES[i], "house": Data.DEFAULT_HOUSES[i], "faction": Data.FACTION_ORDER[i], "ai": i != 0, "color": Data.LORD_COLORS[i]})
	Game.new_game(cfg, 1)
	main.start_game()
	await get_tree().create_timer(1.0).timeout
	var gs: Node = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
	for m in gs.modal_layer.get_children():
		m.queue_free()
	for c in gs.get_children():
		if c is TurnGuide:
			c.visible = false  # the full-screen turn guide would hide the map being measured
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 15)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	_label.position = Vector2(12, 12)
	layer.add_child(_label)
	var size := get_viewport().get_visible_rect().size
	_say("screen %d x %d px, window %s" % [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y, size])
	var mv: Node = main.map_view
	var cam: Camera2D = mv.camera
	var cap: Vector2 = Game.provinces[Game.lords[0]["capital"]]["center"]
	var put := func(z: float, pos: Vector2) -> void:
		cam.zoom = Vector2(z, z)
		cam.position = pos
	for z in [0.6, 1.2, 2.2, 4.0, 7.0, 12.0]:
		await _stage("hold zoom %.1f" % z, 90, func(_i): put.call(z, cap))
	await _stage("zoom in and out", 240, func(i: int): put.call(0.5 * pow(20.0, 0.5 - 0.5 * cos(i / 240.0 * TAU)), cap))
	await _stage("pan at zoom 4", 240, func(i: int): put.call(4.0, cap + Vector2(cos(i / 240.0 * TAU), sin(i / 240.0 * TAU)) * 260.0))
	await _stage("confetti", 120, func(i: int):
		if i == 1:
			Confetti.burst(gs.modal_layer, 1.5))
	# Rival turns played on the map (a few quiet turns first so they have armies to move).
	var watch := Settings.watch_enemy_turns
	Settings.watch_enemy_turns = false
	for t in 5:
		gs._end_turn()
		for m in gs.modal_layer.get_children():
			m.queue_free()
	Settings.watch_enemy_turns = true
	await get_tree().process_frame
	gs._end_turn()
	await _stage("rival turns", 240, func(_i): pass)
	Settings.watch_enemy_turns = watch
	for m in gs.modal_layer.get_children():
		if m is TurnReplay:
			m._skip()
	_say("done")
