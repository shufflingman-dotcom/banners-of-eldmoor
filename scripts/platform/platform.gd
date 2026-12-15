extends Node
## Autoload "Platform": store services (Steam achievements and cloud saves).
##
## Steam is behind a feature flag and only switches on when ALL of these hold:
##   * the GodotSteam GDExtension is installed (addons/godotsteam, see
##     tools/steam/install_godotsteam.sh), so Engine.has_singleton("Steam");
##   * project setting eldmoor/steam/enabled is true and eldmoor/steam/app_id > 0;
##   * this is a desktop build (never web, iOS or Android);
##   * the game was not started with --no-steam.
## Everywhere else (the web build, iPhone, plain desktop builds) achievements
## are kept locally in user://achievements.cfg and saves stay on the device,
## so the same code runs on every platform.

signal achievement_unlocked(id: String)

const LOCAL_ACH_PATH := "user://achievements.cfg"
const CLOUD_FILES := ["savegame.json"]

var steam: Object = null
var steam_running := false
var steam_status := "off"  ## shown in the Achievements dialog for support
var _local := ConfigFile.new()


func _ready() -> void:
	_local.load(LOCAL_ACH_PATH)
	_init_steam()
	if steam_running:
		_sync_achievements()
		for f in CLOUD_FILES:
			cloud_pull("user://" + f)
	_watch_web_updates()


# ------------------------------------------------------------ Web app updates

## How long after launch a new version may still reload the page by itself (ms). Later than
## that a game may be under way, so the update waits for the next launch, where it is applied
## straight away.
const WEB_UPDATE_WINDOW_MS := 45000


## The home-screen web app (iPhone) keeps the game in its offline cache and would go on running
## an old version. When a new one has been downloaded, switch to it at once while still on the
## title screen, instead of only after the app has been fully closed.
func _watch_web_updates() -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.pwa_update_available.connect(_on_web_update)
	if JavaScriptBridge.pwa_needs_update():
		_on_web_update()


func _on_web_update() -> void:
	if Time.get_ticks_msec() > WEB_UPDATE_WINDOW_MS:
		return
	print("New version found: reloading")
	JavaScriptBridge.pwa_update()


func _process(_d: float) -> void:
	if steam_running:
		steam.call("run_callbacks")


# ------------------------------------------------------------ Steam

static func steam_wanted() -> bool:
	if not bool(ProjectSettings.get_setting("eldmoor/steam/enabled", false)):
		return false
	if int(ProjectSettings.get_setting("eldmoor/steam/app_id", 0)) <= 0:
		return false
	if OS.has_feature("web") or OS.has_feature("mobile"):
		return false
	if "--no-steam" in OS.get_cmdline_args() or "--no-steam" in OS.get_cmdline_user_args():
		return false
	return true


func _init_steam() -> void:
	if not steam_wanted():
		steam_status = "off (not a Steam build)"
		return
	if not Engine.has_singleton("Steam"):
		steam_status = "off (GodotSteam not installed)"
		return
	var app_id := int(ProjectSettings.get_setting("eldmoor/steam/app_id", 0))
	# Same effect as a steam_appid.txt next to the game, which Steam itself
	# provides when launched from the client.
	OS.set_environment("SteamAppId", str(app_id))
	OS.set_environment("SteamGameId", str(app_id))
	steam = Engine.get_singleton("Steam")
	var res = steam.call("steamInitEx")
	var ok := false
	if typeof(res) == TYPE_DICTIONARY:
		ok = int(res.get("status", 1)) == 0
		steam_status = "on" if ok else "failed: %s" % res.get("verbal", res.get("status"))
	elif typeof(res) == TYPE_BOOL:
		ok = res
		steam_status = "on" if ok else "failed"
	steam_running = ok
	if not ok:
		push_warning("Steam did not start (%s); using local achievements." % steam_status)


func steam_name() -> String:
	return str(steam.call("getPersonaName")) if steam_running else ""


# ------------------------------------------------------------ achievements

func is_unlocked(id: String) -> bool:
	return bool(_local.get_value("unlocked", id, false))


## Unlocks an achievement once. Returns true if it was new.
func unlock(id: String) -> bool:
	if is_unlocked(id):
		return false
	_local.set_value("unlocked", id, true)
	_local.set_value("when", id, Time.get_datetime_string_from_system())
	_local.save(LOCAL_ACH_PATH)
	if steam_running:
		steam.call("setAchievement", id)
		steam.call("storeStats")
	achievement_unlocked.emit(id)
	return true


## Testing / support: forget every local achievement.
func reset_local_achievements() -> void:
	_local = ConfigFile.new()
	_local.save(LOCAL_ACH_PATH)


## Two-way merge: anything earned offline goes up to Steam, anything Steam
## already has (another computer) is marked here.
func _sync_achievements() -> void:
	var pushed := false
	for a in preload("res://scripts/platform/achievements.gd").LIST:
		var id: String = a["id"]
		var st = steam.call("getAchievement", id)
		var on_steam: bool = typeof(st) == TYPE_DICTIONARY and bool(st.get("achieved", false))
		if on_steam and not is_unlocked(id):
			_local.set_value("unlocked", id, true)
		elif is_unlocked(id) and not on_steam:
			steam.call("setAchievement", id)
			pushed = true
	_local.save(LOCAL_ACH_PATH)
	if pushed:
		steam.call("storeStats")


# ------------------------------------------------------------ cloud saves

func cloud_available() -> bool:
	return steam_running and bool(steam.call("isCloudEnabledForAccount")) and bool(steam.call("isCloudEnabledForApp"))


## Copies a user:// file up to Steam Cloud (no-op without Steam).
func cloud_push(path: String) -> void:
	if not cloud_available():
		return
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return
	if not steam.call("fileWrite", path.get_file(), bytes, bytes.size()):
		push_warning("Steam Cloud: could not upload " + path.get_file())


## If Steam Cloud holds a newer copy of a user:// file, bring it down.
func cloud_pull(path: String) -> void:
	if not cloud_available():
		return
	var name := path.get_file()
	if not steam.call("fileExists", name):
		return
	var cloud_time := int(steam.call("getFileTimestamp", name))
	var local_time := int(FileAccess.get_modified_time(path)) if FileAccess.file_exists(path) else 0
	if cloud_time <= local_time:
		return
	var size := int(steam.call("getFileSize", name))
	var res = steam.call("fileRead", name, size)
	if typeof(res) != TYPE_DICTIONARY or not res.has("buf"):
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_buffer(res["buf"])
