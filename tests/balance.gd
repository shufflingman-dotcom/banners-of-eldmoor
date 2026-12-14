extends SceneTree
## Headless balance report: many all-computer games, one lord per race.
## Run: godot --headless -s res://tests/balance.gd -- [games] [difficulty] [legacy]
##   "mixed": half the lords use the old v0.1 AI (tests/ai_legacy.gd), to measure the new AI.
##   The old AI predates Data.SCALE, so set SCALE to 1 for a fair mixed run.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var games := int(args[0]) if args.size() > 0 else 200
	var diff := int(args[1]) if args.size() > 1 else 1
	var mixed := args.size() > 2 and args[2] == "mixed"
	var game = root.get_node("Game")
	var wins := {}
	var share := {}
	var unfinished := 0
	var new_ai_wins := 0
	var lengths := []
	for fid in Data.FACTION_ORDER:
		wins[fid] = 0.0
		share[fid] = 0.0
	var t0 := Time.get_ticks_msec()
	for g in games:
		var order: Array = Data.FACTION_ORDER.duplicate()
		order.shuffle()
		var cfg := []
		for i in order.size():
			cfg.append({"name": "L%d" % i, "house": "H%d" % i, "faction": order[i], "ai": true, "color": Data.LORD_COLORS[i],
				"legacy_ai": mixed and (i + g) % 2 == 0})
		game.new_game(cfg, diff)
		var w: int = game.winner
		if w < 0:
			unfinished += 1
			var best := -1
			for l in game.lords:
				if best < 0 or game.province_count(l["id"]) > game.province_count(best):
					best = l["id"]
			w = best
		else:
			lengths.append(game.year)
		wins[game.lords[w]["faction"]] += 1.0
		if mixed and not game.lords[w].get("legacy_ai", false):
			new_ai_wins += 1
		for l in game.lords:
			share[l["faction"]] += game.province_count(l["id"]) / float(game.provinces.size())
	print("%d games, difficulty %s, %d ms" % [games, Data.DIFFICULTY[diff], Time.get_ticks_msec() - t0])
	for fid in Data.FACTION_ORDER:
		print("  %-11s wins %5.1f%%   avg land at end %5.1f%%" % [fid, 100.0 * wins[fid] / games, 100.0 * share[fid] / games])
	var avg_len := 0.0
	for y in lengths:
		avg_len += y
	print("  unfinished after 1000 lord-turns: %d; avg finish year %.1f" % [unfinished, avg_len / maxf(1, lengths.size())])
	print("RAW ", JSON.stringify({"games": games, "wins": wins, "share": share, "new": new_ai_wins}))
	if mixed:
		print("  new-AI lords won %.1f%% of games (they were %s of the lords)" % [100.0 * new_ai_wins / games, "about half"])
	quit()
