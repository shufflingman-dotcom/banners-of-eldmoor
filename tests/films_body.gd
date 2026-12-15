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


func _battle(gs, att: int, dfn: int, big: bool, castle := 0, retreat := false) -> BattleScreen:
	var pid: int = Game.lords[dfn]["capital"]
	var b := Battle.new(att, dfn, pid, pid, _army(Game.lords[att]["faction"], 900 if big else 5),
		_army(Game.lords[dfn]["faction"], 5 if big else 900), castle, "plains")
	gs._run_battle(b)
	var bs = gs.modal_layer.get_child(gs.modal_layer.get_child_count() - 1)
	if retreat:
		bs._retreat()
	else:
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

	# Player attacks and loses: the defeat film, no confetti.
	var bs3 := await _battle(gs, 0, 4, false)
	_check("lost attack: defender won", bs3.battle.winner == "defender")
	_check("lost attack: defeat film", bs3._film != null and bs3._film.path == Cutscene.DEFEAT_FILM)
	if bs3._film != null:
		await create_timer(1.5).timeout
		_check("defeat film still playing at 1.5 s", bs3._film != null and bs3._film._player.is_playing())
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("%s/film_defeat.png" % out)
		bs3._film._finish()
		await process_frame
	_check("lost attack: no confetti", _confetti(gs) == 0)
	await _clear(gs)

	# Player sounds the retreat: no film.
	var bsr := await _battle(gs, 0, 4, false, 0, true)
	_check("retreat: no film", bsr.battle.retreated and bsr._film == null)
	await _clear(gs)

	# Player takes a castle: the castle film (not the race film), then confetti.
	Game.lords[0]["faction"] = "elves"
	var bsc := await _battle(gs, 0, 1, true, 2)
	_check("castle taken: castle film", bsc._film != null and bsc._film.path == Cutscene.CASTLE_FILM)
	if bsc._film != null:
		await create_timer(1.5).timeout
		_check("castle film still playing at 1.5 s", bsc._film != null and bsc._film._player.is_playing())
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("%s/film_castle.png" % out)
		bsc._film._finish()
		await process_frame
	_check("castle taken: confetti after the film", _confetti(gs) == 1)
	await _clear(gs)

	# A rival taking the player's castle still gets its own race film.
	var bsc2 := await _battle(gs, 3, 0, true, 2)
	_check("rival takes castle: goblin film", bsc2._film != null and bsc2._film.path == Cutscene.VICTORY_FILMS["goblins"])
	if bsc2._film != null:
		bsc2._film._finish()
		await process_frame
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

	await _clear(gs)

	# The player is beaten: the defeat film plays first, then the end screen.
	Game.winner = 2
	gs._check_game_over()
	await process_frame
	var over_film: Cutscene = null
	for c in gs.modal_layer.get_children():
		if c is Cutscene:
			over_film = c
	_check("game lost: defeat film", over_film != null and over_film.path == Cutscene.DEFEAT_FILM)
	var kids: int = gs.modal_layer.get_child_count()
	_check("game lost: nothing else until the film ends", kids == 1)
	if over_film != null:
		over_film._finish()
		await process_frame
	_check("game lost: end screen after the film", gs.modal_layer.get_child_count() >= 1 and not (gs.modal_layer.get_child(0) is Cutscene and not gs.modal_layer.get_child(0).is_queued_for_deletion()))

	# The campaign: chapter I opens with the intro film, then its briefing.
	Game.winner = -1
	main.show_campaign()
	await process_frame
	var cs = main.ui_root.get_child(main.ui_root.get_child_count() - 1)
	cs._open_chapter(0)
	await process_frame
	var intro: Cutscene = null
	for c in cs.modal_layer.get_children():
		if c is Cutscene:
			intro = c
	_check("campaign: intro film for chapter I", intro != null and intro.path == Cutscene.CAMPAIGN_INTRO)
	if intro != null:
		await create_timer(1.5).timeout
		_check("intro film still playing at 1.5 s", intro._player.is_playing())
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("%s/film_intro.png" % out)
		intro._finish()
		await process_frame
	_check("campaign: briefing after the intro", cs.modal_layer.get_child_count() == 1 and not (cs.modal_layer.get_child(0) is Cutscene))
	for c in cs.modal_layer.get_children():
		c.free()
	cs._open_chapter(1)
	await process_frame
	_check("campaign: no intro film for chapter II", cs.modal_layer.get_child_count() == 1 and not (cs.modal_layer.get_child(0) is Cutscene))

	print("films: %d failures" % fails)
	quit(1 if fails > 0 else 0)
