class_name SettingsMenu
extends Control
## The full Settings dialog: Graphics, Sound, Interface and Controls pages.
## Every change applies at once; "Done" saves to user://settings.cfg.

var on_close := Callable()
var _page_box: VBoxContainer
var _tabs: HBoxContainer
var _page := ""
var _waiting_bind: Button = null
var _waiting_action := ""


## Opens the dialog over `parent`. on_close runs after it is dismissed.
static func open(parent: Node, close_cb := Callable(), page := "") -> SettingsMenu:
	var s := SettingsMenu.new()
	s.on_close = close_cb
	parent.add_child(s)
	s._show_page(page if page != "" else s._pages()[0])
	return s


func _pages() -> Array:
	var p := []
	if Settings.is_desktop():
		p.append("Graphics")
	p.append("Sound")
	p.append("Interface")
	p.append("Controls")
	return p


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var back := ColorRect.new()
	back.color = Color(0, 0, 0, 0.45)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(640, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	panel.add_child(v)
	v.add_child(UIKit.title_row("Settings", UIKit.back_button(_done)))
	_tabs = HBoxContainer.new()
	_tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_tabs)
	for name in _pages():
		var b := UIKit.button(name, func(): _show_page(name), 130, 48)
		b.toggle_mode = true
		b.name = name
		_tabs.add_child(b)
	# Pages can be long (controls); scroll on short screens.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(600, 0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	_page_box = VBoxContainer.new()
	_page_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_page_box)
	v.add_child(UIKit.button("Done", _done))
	resized.connect(_fit)
	_fit.call_deferred()


## Keep the scrolling area inside the screen whatever the UI scale.
func _fit() -> void:
	if not is_inside_tree():
		return
	var scroll: ScrollContainer = _page_box.get_parent()
	var avail := size.y - 56 - 48 - 34 - 60
	scroll.custom_minimum_size.y = clampf(minf(_page_box.get_combined_minimum_size().y, avail), 100.0, 560.0)


func _done() -> void:
	Settings.save_settings()
	Sound.save_settings()
	queue_free()
	if on_close.is_valid():
		on_close.call()


func _show_page(name: String) -> void:
	_page = name
	_waiting_bind = null
	for b in _tabs.get_children():
		b.button_pressed = b.name == name
	for c in _page_box.get_children():
		c.queue_free()
	match name:
		"Graphics": _graphics_page()
		"Sound": _sound_page()
		"Interface": _interface_page()
		"Controls": _controls_page()
	_fit.call_deferred()


# ------------------------------------------------------------ pages

func _graphics_page() -> void:
	_page_box.add_child(_choice_row("Display", ["Windowed", "Fullscreen", "Borderless"], Settings.window_mode, func(i):
		Settings.window_mode = i
		Settings.apply_graphics()))
	_page_box.add_child(_toggle("Vertical sync (smooth, no tearing)", Settings.vsync, func(on):
		Settings.vsync = on
		Settings.apply_graphics()))
	var fps_labels: Array = Settings.FPS_CHOICES.map(func(f): return "No limit" if f == 0 else str(f))
	_page_box.add_child(_choice_row("Frame limit", fps_labels, maxi(0, Settings.FPS_CHOICES.find(Settings.max_fps)), func(i):
		Settings.max_fps = Settings.FPS_CHOICES[i]
		Settings.apply_graphics()))
	_page_box.add_child(_toggle("Villages and folk when zoomed in", Settings.map_details, func(on): Settings.map_details = on))
	_page_box.add_child(_toggle("Mist over lands you have not explored", Settings.map_fog, func(on): Settings.map_fog = on))
	_page_box.add_child(_toggle("Snow in winter, golden autumns", Settings.map_seasons, func(on): Settings.map_seasons = on))
	_page_box.add_child(_toggle("Battle film behind the title menu", Settings.title_film, func(on): Settings.title_film = on))


func _sound_page() -> void:
	_page_box.add_child(_slider("Music", Sound.music_volume, 0.0, 1.0, 0.05, func(x): Sound.set_music_volume(x), "%"))
	var last_preview := [0]
	_page_box.add_child(_slider("Effects", Sound.sfx_volume, 0.0, 1.0, 0.05, func(x):
		Sound.set_sfx_volume(x)
		var now := Time.get_ticks_msec()
		if now - last_preview[0] > 180:
			last_preview[0] = now
			Sound.play("select"), "%"))
	_page_box.add_child(_toggle("Mute all sound", Sound.muted, func(on): Sound.set_muted(on)))


func _interface_page() -> void:
	var auto := Settings.ui_scale <= 0.0
	var current := Settings.effective_ui_scale()
	# Resizing the UI under a finger mid-drag is jarring: apply on release.
	var slider_row := _slider("Size", current, TouchInput.MIN_SCALE, TouchInput.MAX_SCALE, 0.05, func(x):
		Settings.ui_scale = x
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			Settings.apply_ui_scale(), "x")
	var slider: HSlider = slider_row.get_child(1)
	slider.drag_ended.connect(func(_c): Settings.apply_ui_scale())
	slider.editable = not auto
	_page_box.add_child(_toggle("Automatic size for this screen", auto, func(on):
		Settings.ui_scale = 0.0 if on else Settings.effective_ui_scale()
		slider.editable = not on
		Settings.apply_ui_scale()
		slider.set_value_no_signal(Settings.effective_ui_scale())))
	_page_box.add_child(slider_row)
	_page_box.add_child(_slider("Edge margin", Settings.screen_margin, 0, 48, 4, func(x):
		Settings.screen_margin = int(x)
		Settings.changed.emit(), " pt"))
	var hint := UIKit.label("Edge margin keeps buttons clear of rounded corners and notches on screens that need more room.", 15, UIKit.WOOD)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(560, 0)
	_page_box.add_child(hint)


func _controls_page() -> void:
	_page_box.add_child(_slider("Scroll speed", Settings.pan_speed, 0.4, 2.5, 0.1, func(x): Settings.pan_speed = x, "x"))
	_page_box.add_child(_toggle("Invert mouse-wheel zoom", Settings.invert_zoom, func(on): Settings.invert_zoom = on))
	_page_box.add_child(_toggle("Ask before ending a turn", Settings.confirm_end_turn, func(on): Settings.confirm_end_turn = on))
	_page_box.add_child(_toggle("Guide me through each turn (Hire, Build, March)", Settings.guided_turns, func(on): Settings.guided_turns = on))
	_page_box.add_child(_toggle("Watch the other lords take their turns", Settings.watch_enemy_turns, func(on): Settings.watch_enemy_turns = on))
	if Settings.has_keyboard():
		_page_box.add_child(UIKit.label("Keyboard (tap a key to change it)", 18, UIKit.ACCENT))
		var grid := GridContainer.new()
		grid.columns = 2
		_page_box.add_child(grid)
		for a in Settings.ACTIONS:
			var l := UIKit.label(a[1], 18)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(l)
			var action: String = a[0]
			var b := UIKit.button(Settings.binding_text(action), Callable(), 220, 48)
			b.pressed.connect(func(): _begin_bind(b, action))
			grid.add_child(b)
	_page_box.add_child(UIKit.button("Reset controls", func():
		Settings.reset_controls()
		_show_page("Controls")))


# ------------------------------------------------------------ rebinding

func _begin_bind(b: Button, action: String) -> void:
	if _waiting_bind and is_instance_valid(_waiting_bind):
		_waiting_bind.text = Settings.binding_text(_waiting_action)
	_waiting_bind = b
	_waiting_action = action
	b.text = "Press a key…"


func _input(event: InputEvent) -> void:
	if _waiting_bind == null or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	get_viewport().set_input_as_handled()
	var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if code == KEY_ESCAPE and _waiting_action != "open_menu":
		_waiting_bind.text = Settings.binding_text(_waiting_action)
		_waiting_bind = null
		return
	# A key does one thing: take it away from any other action first.
	for a in Settings.bindings:
		Settings.bindings[a] = (Settings.bindings[a] as Array).filter(func(k): return k != code)
	Settings.bindings[_waiting_action] = [code]
	Settings.apply_bindings()
	_waiting_bind = null
	_show_page("Controls")


# ------------------------------------------------------------ widgets

func _toggle(text: String, on: bool, cb: Callable) -> CheckButton:
	var t := CheckButton.new()
	t.text = text
	t.button_pressed = on
	t.custom_minimum_size = Vector2(0, 52)
	t.add_theme_color_override("font_color", UIKit.INK)
	t.add_theme_color_override("font_hover_color", UIKit.ACCENT)
	t.add_theme_color_override("font_pressed_color", UIKit.INK)
	t.add_theme_color_override("font_hover_pressed_color", UIKit.ACCENT)
	t.toggled.connect(cb)
	return t


func _choice_row(title: String, options: Array, selected: int, cb: Callable) -> Control:
	var row := HBoxContainer.new()
	var l := UIKit.label(title, 20)
	l.custom_minimum_size = Vector2(150, 0)
	row.add_child(l)
	var group := ButtonGroup.new()
	for i in options.size():
		var b := UIKit.button(options[i], func(): cb.call(i), 0, 48)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == selected
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 17)
		row.add_child(b)
	return row


func _slider(title: String, value: float, lo: float, hi: float, step: float, cb: Callable, unit: String) -> Control:
	var row := HBoxContainer.new()
	var l := UIKit.label(title, 20)
	l.custom_minimum_size = Vector2(150, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(300, 48)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fmt := func(x: float) -> String:
		match unit:
			"%": return "%d%%" % roundi(x * 100)
			"x": return "%.2fx" % x
			_: return "%d%s" % [roundi(x), unit]
	var val := UIKit.label(fmt.call(value), 18, UIKit.WOOD, HORIZONTAL_ALIGNMENT_RIGHT)
	val.custom_minimum_size = Vector2(80, 0)
	s.value_changed.connect(func(x):
		val.text = fmt.call(x)
		cb.call(x))
	row.add_child(s)
	row.add_child(val)
	return row
