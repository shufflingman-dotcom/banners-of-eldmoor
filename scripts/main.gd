extends Node
## Root: owns the UI layer and switches between title, setup and game.

var ui_root: Control
var map_view: MapView
var rotate_prompt: RotatePrompt
var touch: TouchInput


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	ui_root = Control.new()
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.theme = UIKit.make_theme()
	layer.add_child(ui_root)
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(apply_safe_area)
	Settings.changed.connect(apply_safe_area)
	apply_safe_area()
	# Above everything (dialogs, toasts) while a phone is held upright.
	var top := CanvasLayer.new()
	top.layer = 100
	add_child(top)
	rotate_prompt = RotatePrompt.new()
	rotate_prompt.theme = ui_root.theme
	top.add_child(rotate_prompt)
	_update_rotate_prompt()
	get_viewport().size_changed.connect(_update_rotate_prompt)
	touch = TouchInput.new()
	touch.main = self
	add_child(touch)
	show_title()
	if OS.has_feature("web"):
		JavaScriptBridge.pwa_update_available.connect(_on_pwa_update)
		if JavaScriptBridge.pwa_needs_update():
			_on_pwa_update()
	if Bench.wanted():
		var b := Bench.new()
		b.main = self
		add_child(b)


func _update_rotate_prompt() -> void:
	rotate_prompt.visible = Settings.is_portrait_phone()


## Keeps every menu and HUD button clear of notches, rounded corners and the
## home indicator. The map itself still fills the whole screen.
func apply_safe_area() -> void:
	var m := Settings.safe_insets(get_viewport())
	ui_root.offset_left = m.x
	ui_root.offset_top = m.y
	ui_root.offset_right = -m.z
	ui_root.offset_bottom = -m.w


func _clear() -> void:
	for c in ui_root.get_children():
		c.queue_free()
	if map_view:
		map_view.queue_free()
		map_view = null


func show_title() -> void:
	_clear()
	var t := TitleScreen.new()
	t.main = self
	ui_root.add_child(t)
	_check_for_update()


# ------------------------------------------------------------ web app updates
# The web build is a PWA: its service worker serves the cached game, so a phone's
# home-screen app kept the old build until it was killed and opened twice. Now the
# game asks for a newer build whenever the title screen shows or the app comes back
# to the front, and once one is downloaded it switches to it on the title screen
# (never mid-game, so nothing is lost).

var _update_ready := false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_check_for_update()


func _check_for_update() -> void:
	if not OS.has_feature("web"):
		return
	if _update_ready:
		_apply_update()
		return
	JavaScriptBridge.eval("navigator.serviceWorker && navigator.serviceWorker.getRegistration().then(function(r){ if (r) r.update(); }).catch(function(){});")


func _on_pwa_update() -> void:
	_update_ready = true
	_apply_update()


## Reloads into the new build, but only while the title screen is up.
func _apply_update() -> void:
	var on_title := ui_root.get_children().any(func(c): return c is TitleScreen and not c.is_queued_for_deletion())
	if not on_title:
		return
	var note := UIKit.label("Updating to the newest version…", 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	note.offset_top = -60
	note.add_theme_color_override("font_outline_color", Color.BLACK)
	note.add_theme_constant_override("outline_size", 6)
	ui_root.add_child(note)
	JavaScriptBridge.pwa_update()


func show_setup() -> void:
	_clear()
	var s := SetupScreen.new()
	s.main = self
	ui_root.add_child(s)


func show_campaign() -> void:
	_clear()
	var c := CampaignScreen.new()
	c.main = self
	ui_root.add_child(c)


func start_game() -> void:
	_clear()
	map_view = MapView.new()
	add_child(map_view)
	var g := GameScreen.new()
	g.main = self
	g.map_view = map_view
	ui_root.add_child(g)
