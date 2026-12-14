extends SceneTree
## Achievements + Steam layer test, with a fake Steam object standing in for
## GodotSteam. Run: godot --headless -s res://tests/platform_test.gd

class FakeSteam extends Object:
	var achieved := {}
	var files := {}
	var stored := 0
	func steamInitEx(): return {"status": 0, "verbal": "Steamworks active."}
	func run_callbacks(): pass
	func getPersonaName(): return "Tester"
	func setAchievement(id): achieved[id] = true; return true
	func getAchievement(id): return {"ret": true, "achieved": achieved.get(id, false)}
	func storeStats(): stored += 1; return true
	func isCloudEnabledForAccount(): return true
	func isCloudEnabledForApp(): return true
	func fileWrite(n, data, size): files[n] = {"buf": data, "time": int(Time.get_unix_time_from_system()) + 5}; return true
	func fileExists(n): return files.has(n)
	func getFileTimestamp(n): return files[n]["time"]
	func getFileSize(n): return files[n]["buf"].size()
	func fileRead(n, size): return {"ret": size, "buf": files[n]["buf"]}

var fails := 0

func _check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		fails += 1


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var platform = root.get_node("Platform")
	var game = root.get_node("Game")
	platform.reset_local_achievements()
	# --- without Steam (web, iPhone, plain desktop builds)
	_check(not platform.steam_running, "Steam is off by default (app id 0): " + platform.steam_status)
	var cfg := []
	for i in 3:
		cfg.append({"name": "L%d" % i, "house": "H%d" % i, "faction": Data.FACTION_ORDER[i], "ai": i != 0, "color": Data.LORD_COLORS[i]})
	game.new_game(cfg, 2)
	var cap: Dictionary = game.provinces[game.lords[0]["capital"]]
	var k := int(load("res://scripts/data.gd").get_script_constant_map().get("SCALE", 1))
	cap["wood"] = 999 * k; cap["stone"] = 999 * k; cap["iron"] = 999 * k
	game.lords[0]["gold"] = 5000 * k
	game.build(cap)
	_check(platform.is_unlocked("STONE_WALLS"), "building a castle unlocks STONE_WALLS")
	game.state_changed.emit()
	_check(platform.is_unlocked("WAR_CHEST"), "a big treasury unlocks WAR_CHEST")
	var tgt: int = cap["neighbors"].filter(func(n): return game.provinces[n]["owner"] != 0)[0]
	cap["army"] = {"knights": 400 * k}
	var b = game.move_army(cap, game.provinces[tgt], {"knights": 400 * k})
	b.resolve_all()
	game.conclude_battle(b)
	_check(b.winner == "attacker" and platform.is_unlocked("FIRST_BLOOD"), "winning an attack unlocks FIRST_BLOOD")
	game.winner = 0
	game.state_changed.emit()
	_check(platform.is_unlocked("CROWNED") and platform.is_unlocked("CROWNED_HARD") and platform.is_unlocked("WIN_MEN"), "winning on Hard as Men unlocks CROWNED, CROWNED_HARD, WIN_MEN")
	_check(not platform.unlock("CROWNED"), "an achievement unlocks only once")
	# --- with (fake) Steam
	var fake := FakeSteam.new()
	fake.achieved["KINGSLAYER"] = true  # earned on another computer
	Engine.register_singleton("Steam", fake)
	ProjectSettings.set_setting("eldmoor/steam/app_id", 480)
	platform._init_steam()
	_check(platform.steam_running, "Steam starts when GodotSteam is present and app id set")
	platform._sync_achievements()
	_check(fake.achieved.get("CROWNED", false), "offline achievements are pushed to Steam")
	_check(platform.is_unlocked("KINGSLAYER"), "Steam achievements are pulled down")
	platform.unlock("TEN_YEARS")
	_check(fake.achieved.get("TEN_YEARS", false) and fake.stored > 0, "new unlock goes to Steam and stats are stored")
	_check(game.save_game() and fake.files.has("savegame.json"), "saving uploads to Steam Cloud")
	var cloud_bytes: PackedByteArray = fake.files["savegame.json"]["buf"]
	var f := FileAccess.open(game.SAVE_PATH, FileAccess.WRITE)
	f.store_string("{}")
	f.close()
	platform.cloud_pull(game.SAVE_PATH)
	_check(FileAccess.get_file_as_bytes(game.SAVE_PATH) == cloud_bytes, "a newer cloud save is brought down")
	Engine.unregister_singleton("Steam")
	platform.steam_running = false
	platform.reset_local_achievements()
	fake.free()
	print("%d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
