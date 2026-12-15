extends Node
## Autoload "Settings": graphics, interface and control options.
## Audio volumes live in the "Sound" autoload; both share user://settings.cfg.

signal changed

const PATH := "user://settings.cfg"

const WINDOWED := 0
const FULLSCREEN := 1
const BORDERLESS := 2
const FPS_CHOICES := [0, 30, 60, 120, 144]

## Rebindable keyboard actions: [action, label, default physical keys].
const ACTIONS := [
	["end_turn", "End turn", [KEY_E]],
	["open_menu", "Menu", [KEY_ESCAPE]],
	["go_capital", "Go to my castle", [KEY_HOME]],
	["realm", "Realm overview", [KEY_R]],
	["scouts", "Scouts' Report", [KEY_T]],
	["pan_up", "Scroll map up", [KEY_W, KEY_UP]],
	["pan_down", "Scroll map down", [KEY_S, KEY_DOWN]],
	["pan_left", "Scroll map left", [KEY_A, KEY_LEFT]],
	["pan_right", "Scroll map right", [KEY_D, KEY_RIGHT]],
	["zoom_in", "Zoom in", [KEY_EQUAL, KEY_KP_ADD]],
	["zoom_out", "Zoom out", [KEY_MINUS, KEY_KP_SUBTRACT]],
]

# --- graphics (desktop only)
var window_mode := WINDOWED
var vsync := true
var max_fps := 0
var map_details := true  ## villages, fields and folk when zoomed in
var map_fog := true  ## mist over lands you have not explored yet
var map_seasons := true  ## winter snow and autumn colours on the map (looks only)
var title_film := true  ## the battle film behind the title menu (off: the painted world)

# --- interface
var ui_scale := 0.0  ## 0 = automatic (bigger on phones)
var screen_margin := 0  ## extra safe margin in points, for odd screens

# --- controls
var pan_speed := 1.0
var invert_zoom := false
var confirm_end_turn := false
var guided_turns := true  ## open each turn with the Hire > Build > March guide
var watch_enemy_turns := true  ## play each rival lord's marches and attacks on the map (Skip ends it)
var bindings := {}  ## action -> Array of physical keycodes

## Testing hook: pretend the device has these safe-area insets (left, top, right, bottom).
var debug_safe_insets := Vector4.ZERO
## Testing hook: behave like a phone (automatic UI scale for touch).
var debug_touch := false


func _ready() -> void:
	for a in ACTIONS:
		bindings[a[0]] = a[2].duplicate()
	load_settings()
	get_tree().root.size_changed.connect(apply_ui_scale)


# ------------------------------------------------------------ platform facts

static func is_desktop() -> bool:
	return OS.has_feature("pc") and not OS.has_feature("web")


func is_touch_device() -> bool:
	return debug_touch or OS.has_feature("mobile") or OS.has_feature("web_ios") or OS.has_feature("web_android") or (OS.has_feature("web") and DisplayServer.is_touchscreen_available())


static func has_keyboard() -> bool:
	return not OS.has_feature("mobile")


# ------------------------------------------------------------ load / save

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		window_mode = int(cfg.get_value("graphics", "window_mode", window_mode))
		vsync = bool(cfg.get_value("graphics", "vsync", vsync))
		max_fps = int(cfg.get_value("graphics", "max_fps", max_fps))
		map_details = bool(cfg.get_value("graphics", "map_details", map_details))
		map_fog = bool(cfg.get_value("graphics", "map_fog", map_fog))
		map_seasons = bool(cfg.get_value("graphics", "map_seasons", map_seasons))
		title_film = bool(cfg.get_value("graphics", "title_film", title_film))
		ui_scale = float(cfg.get_value("interface", "ui_scale", ui_scale))
		screen_margin = int(cfg.get_value("interface", "screen_margin", screen_margin))
		pan_speed = float(cfg.get_value("controls", "pan_speed", pan_speed))
		invert_zoom = bool(cfg.get_value("controls", "invert_zoom", invert_zoom))
		confirm_end_turn = bool(cfg.get_value("controls", "confirm_end_turn", confirm_end_turn))
		guided_turns = bool(cfg.get_value("controls", "guided_turns", guided_turns))
		watch_enemy_turns = bool(cfg.get_value("controls", "watch_enemy_turns", watch_enemy_turns))
		var saved: Dictionary = cfg.get_value("controls", "bindings", {})
		for k in saved:
			if bindings.has(k) and saved[k] is Array:
				bindings[k] = (saved[k] as Array).map(func(x): return int(x))
	apply_all()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(PATH)  # keep the audio section
	cfg.set_value("graphics", "window_mode", window_mode)
	cfg.set_value("graphics", "vsync", vsync)
	cfg.set_value("graphics", "max_fps", max_fps)
	cfg.set_value("graphics", "map_details", map_details)
	cfg.set_value("graphics", "map_fog", map_fog)
	cfg.set_value("graphics", "map_seasons", map_seasons)
	cfg.set_value("graphics", "title_film", title_film)
	cfg.set_value("interface", "ui_scale", ui_scale)
	cfg.set_value("interface", "screen_margin", screen_margin)
	cfg.set_value("controls", "pan_speed", pan_speed)
	cfg.set_value("controls", "invert_zoom", invert_zoom)
	cfg.set_value("controls", "confirm_end_turn", confirm_end_turn)
	cfg.set_value("controls", "guided_turns", guided_turns)
	cfg.set_value("controls", "watch_enemy_turns", watch_enemy_turns)
	cfg.set_value("controls", "bindings", bindings)
	cfg.save(PATH)


func reset_controls() -> void:
	for a in ACTIONS:
		bindings[a[0]] = a[2].duplicate()
	pan_speed = 1.0
	invert_zoom = false
	confirm_end_turn = false
	guided_turns = true
	watch_enemy_turns = true
	apply_all()


# ------------------------------------------------------------ apply

func apply_all() -> void:
	apply_graphics()
	apply_ui_scale()
	apply_bindings()
	changed.emit()


func apply_graphics() -> void:
	Engine.max_fps = max_fps
	if not is_desktop() or DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	var want: int = {
		WINDOWED: DisplayServer.WINDOW_MODE_WINDOWED,
		FULLSCREEN: DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,
		BORDERLESS: DisplayServer.WINDOW_MODE_FULLSCREEN,
	}.get(window_mode, DisplayServer.WINDOW_MODE_WINDOWED)
	if DisplayServer.window_get_mode() != want:
		DisplayServer.window_set_mode(want)


## The UI scale actually used: the player's choice, or an automatic one that
## keeps buttons at least ~44 points tall on small touch screens.
func effective_ui_scale() -> float:
	if ui_scale > 0.0:
		return ui_scale
	if not is_touch_device():
		return 1.0
	var win := Vector2(DisplayServer.window_get_size()) * points_per_pixel()
	var base := Vector2(
		ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	var stretch := minf(win.x / base.x, win.y / base.y)
	# Our smallest buttons are 48 px at scale 1; aim for 44 points on screen.
	return clampf(44.0 / (48.0 * stretch), 1.0, 1.8)


## Screen points (CSS px on the web) per window pixel. Asking the browser for
## its CSS size avoids guessing how the canvas was scaled for the device.
func points_per_pixel() -> float:
	if DisplayServer.get_name() == "headless":
		return 1.0
	var win_w := float(DisplayServer.window_get_size().x)
	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge") and win_w > 0:
		var css = Engine.get_singleton("JavaScriptBridge").call("eval", "window.innerWidth", true)
		if typeof(css) in [TYPE_INT, TYPE_FLOAT] and float(css) > 0:
			return float(css) / win_w
	return 1.0 / maxf(DisplayServer.screen_get_scale(), 1.0)


## Phones held upright: the game is built for landscape, so we ask to rotate.
func is_portrait_phone() -> bool:
	if not is_touch_device():
		return false
	var w := DisplayServer.window_get_size()
	return w.y > w.x


func apply_ui_scale() -> void:
	var s := effective_ui_scale()
	if not is_equal_approx(get_tree().root.content_scale_factor, s):
		get_tree().root.content_scale_factor = s


func apply_bindings() -> void:
	for a in ACTIONS:
		var action: String = a[0]
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		for code in bindings.get(action, []):
			var ev := InputEventKey.new()
			ev.physical_keycode = code
			InputMap.action_add_event(action, ev)


static func key_name(code: int) -> String:
	return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(code)) if DisplayServer.get_name() != "headless" else OS.get_keycode_string(code)


func binding_text(action: String) -> String:
	var keys: Array = bindings.get(action, [])
	if keys.is_empty():
		return "(none)"
	return " / ".join(keys.map(func(k): return key_name(k)))


# ------------------------------------------------------------ safe area

## Insets (left, top, right, bottom) in UI units that the HUD must stay clear of:
## notches, rounded corners and the home indicator, plus the player's margin.
func safe_insets(vp: Viewport) -> Vector4:
	var win := Vector2(DisplayServer.window_get_size())
	var vis := vp.get_visible_rect().size
	if win.x <= 0 or win.y <= 0:
		return Vector4.ZERO
	var px := debug_safe_insets
	if px == Vector4.ZERO:
		px = _platform_insets(win)
	var k := vis / win
	var m := float(screen_margin) / points_per_pixel()
	return Vector4((px.x + m) * k.x, (px.y + m) * k.y, (px.z + m) * k.x, (px.w + m) * k.y)


func _platform_insets(win: Vector2) -> Vector4:
	if OS.has_feature("web"):
		return _web_insets() / points_per_pixel()
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var safe := DisplayServer.get_display_safe_area()
	if safe.size.x <= 0:
		return Vector4.ZERO
	var screen := Vector2(DisplayServer.screen_get_size())
	return Vector4(safe.position.x, safe.position.y,
		maxf(0.0, screen.x - safe.end.x), maxf(0.0, screen.y - safe.end.y))


## Mobile Safari reports notches through CSS env(safe-area-inset-*), in CSS px;
## the page needs viewport-fit=cover (set in the Web export's head include).
func _web_insets() -> Vector4:
	if not Engine.has_singleton("JavaScriptBridge"):
		return Vector4.ZERO
	var js := """(function(){var d=document.getElementById('eldmoor-safe');
		if(!d){d=document.createElement('div');d.id='eldmoor-safe';
		d.style.cssText='position:fixed;visibility:hidden;pointer-events:none;padding:env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left)';
		document.body.appendChild(d);}var s=getComputedStyle(d);
		return [s.paddingLeft,s.paddingTop,s.paddingRight,s.paddingBottom].map(function(v){return parseFloat(v)||0;}).join(',');})()"""
	var res = Engine.get_singleton("JavaScriptBridge").call("eval", js, true)
	if typeof(res) != TYPE_STRING:
		return Vector4.ZERO
	var p: PackedStringArray = (res as String).split(",")
	if p.size() != 4:
		return Vector4.ZERO
	return Vector4(p[0].to_float(), p[1].to_float(), p[2].to_float(), p[3].to_float())
