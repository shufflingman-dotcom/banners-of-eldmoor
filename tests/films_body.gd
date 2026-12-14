extends "res://tests/late_test.gd"
## See tests/films.gd.

var out := "/tmp"
var fails := 0


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _confetti(gs) -> int:
	var n := 0
	for c in gs.modal_layer.get_children():
		if c is Confetti:
			n += 1
	return n


func _army(fid: String, n: int) -> Dictionary:
	var a := {}
	for u in Data.faction(fid)["units"]:
		a[u["id"]] = n
	return a


func _clear(gs) -> void:
	for c in gs.modal_layer.get_children():
		c.free()
	await process_frame


func _battle(gs, att: int, dfn: int, big: bool) -> BattleScreen:
	var pid: int = Game.lords[dfn]["capital"]
	var b := Battle.new(att, dfn, pid, pid, _army(Game.lords[att]["faction"], 900 if big else 5),
		_army(Game.lords[dfn]["faction"], 5 if big else 900), 0, "plains")
	gs._run_battle(b)
	var bs = gs.modal_layer.get_child(gs.modal_layer.get_child_count() - 1)
	bs._skip()
	await process_frame
	await process_frame
	return bs


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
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
	await _clear(gs)

	# The player (lord 0) plays each race in turn, attacks and wins: film, then confetti.
	for fid in Data.FACTION_ORDER:
		Game.lords[0]["faction"] = fid
		var bs := await _battle(gs, 0, 1, true)
		_check("%s: attacker won" % fid, bs.battle.winner == "attacker")
		_check("%s: film is %s" % [fid, Cutscene.VICTORY_FILMS[fid]], bs._film != null and bs._film.path == Cutscene.VICTORY_FILMS[fid])
		_check("%s: no confetti during the film" % fid, _confetti(gs) == 0)
		if bs._film != null:
			await create_timer(1.5).timeout
			_check("%s: film still playing at 1.5 s" % fid, bs._film != null and bs._film._player.is_playing())
			await RenderingServer.frame_post_draw
			root.get_viewport().get_texture().get_image().save_png("%s/film_%s.png" % [out, fid])
			bs._film._finish()
			await process_frame
		_check("%s: confetti after the film" % fid, _confetti(gs) == 1)
		await _clear(gs)

	# A rival race beats the player: its film plays, no confetti.
	Game.lords[0]["faction"] = "men"
	var bs2 := await _battle(gs, 3, 0, true)
	_check("rival goblins win: goblin film", bs2._film != null and bs2._film.path == Cutscene.VICTORY_FILMS["goblins"])
	if bs2._film != null:
		bs2._film._finish()
		await process_frame
	_check("rival win: no confetti", _confetti(gs) == 0)
	await _clear(gs)

	# Player attacks and loses: no film (defenders won), no confetti.
	var bs3 := await _battle(gs, 0, 4, false)
	_check("lost attack: defender won", bs3.battle.winner == "defender")
	_check("lost attack: no film", bs3._film == null)
	_check("lost attack: no confetti", _confetti(gs) == 0)
	await _clear(gs)

	# Back during a film: screen waits for the film, then closes, confetti still falls.
	Game.lords[0]["faction"] = "barbarians"
	var bs4 := await _battle(gs, 0, 1, true)
	bs4._back()
	_check("back during film: screen stays for the film", is_instance_valid(bs4) and not bs4.is_queued_for_deletion())
	bs4._film._finish()
	await process_frame
	_check("back during film: screen closed after film", not is_instance_valid(bs4) or bs4.is_queued_for_deletion())
	_check("back during film: confetti", _confetti(gs) == 1)

	print("films: %d failures" % fails)
	quit(1 if fails > 0 else 0)
