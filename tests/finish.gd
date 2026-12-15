extends SceneTree
## Do all-computer games end? Plays N games and reports when each was won, and
## (with "trace") how the lands, battles and treasuries moved year by year.
## Run: godot --headless -s res://tests/finish.gd -- [games] [difficulty] [mode] [trace]
##   mode: quick / normal / conquest (default normal). Fails if any game is unfinished.

var battles := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var games := int(args[0]) if args.size() > 0 else 10
	var diff := int(args[1]) if args.size() > 1 else 1
	var mode: String = args[2] if args.size() > 2 else "normal"
	var trace := args.size() > 3 and args[3] == "trace"
	var game = root.get_node("Game")
	game.battle_concluded.connect(func(_b): battles += 1)
	var unfinished := 0
	var years := []
	var showdowns := 0
	var t0 := Time.get_ticks_msec()
	for g in games:
		var order: Array = Data.FACTION_ORDER.duplicate()
		order.shuffle()
		var cfg := []
		for i in order.size():
			cfg.append({"name": "L%d" % i, "house": "H%d" % i, "faction": order[i], "ai": true, "color": Data.LORD_COLORS[i]})
		battles = 0
		game.new_game(cfg, diff, {"victory": mode})
		var w: int = game.winner
		var line := "game %d: " % g
		if w < 0:
			unfinished += 1
			line += "UNFINISHED by %s" % game.season_name()
		else:
			years.append(game.year)
			line += "%s won in year %d" % [game.lords[w]["faction"], game.year]
		line += ", battles %d, showdowns %d |" % [battles, int(game.get("showdowns_seen") if game.get("showdowns_seen") != null else 0)]
		showdowns += int(game.get("showdowns_seen") if game.get("showdowns_seen") != null else 0)
		for l in game.lords:
			line += " %s:%d/%dk" % [l["faction"].substr(0, 4), game.province_count(l["id"]), l["gold"] / 1000]
		print(line)
		if trace:
			for l in game.lords:
				print("   %-10s %s" % [l["faction"], game.stats(l["id"])["history"]])
	var avg := 0.0
	for y in years:
		avg += y
	print("%d games (%s, %s): %d unfinished, avg finish year %.1f, showdowns %d, %d ms" % [games, mode, Data.DIFFICULTY[diff], unfinished, avg / maxf(1, years.size()), showdowns, Time.get_ticks_msec() - t0])
	quit(1 if unfinished > 0 else 0)
