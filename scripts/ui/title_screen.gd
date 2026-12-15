class_name TitleScreen
extends Control
## Title screen, built from the painted title menu kit in assets/ui/title: the world
## map behind, the brass-cornered parchment panel, the five faction standards waving in
## a row, and carved wooden buttons. Everything moves a little: the world drifts under
## cloud shadows, the panel and buttons arrive in turn, and buttons lift, gleam and sink.
##
## Menu: add or reorder entries in _menu_entries(); layout and animation follow.
## Three layouts share the same parts: "column" (desktop, tablets), "narrow" (phones
## held upright) and "wide" (phones on their side: title on top, two columns of buttons,
## so every button stays thumb-sized on a short screen).

const ART := "res://assets/ui/title/"
const BANNER_ORDER := ["men", "elves", "darkelves", "goblins", "barbarians"]
const INK := Color("#412820")
const INK_SOFT := Color("#50382a")
const CREAM := Color("#fff1d0")
const BTN := Vector2(493, 78)
const BTN_GAP := 10.0
const BASE_SCALE := 650.0 / 879.0   # the kit's panel is drawn 650 wide on a desktop

static var _cache := {}

var main
## Set to "column", "narrow" or "wide" to force a layout (tests).
var force_layout := ""

var _t := 0.0
var _look := Vector2.ZERO
var _look_target := Vector2.ZERO
var _bg: TextureRect
## Ollie's 20 second battle scene, looping silently behind the menu (null if it
## could not play: the painted world shows instead).
var _film: VideoStreamPlayer
var _film_age := 0.0
var _film_last := -1.0
var _film_still := 0.0
var _film_live := false
const FILM := "res://assets/video/title_loop.ogv"
var _shade: ColorRect
var _motes: CPUParticles2D
var _mode := ""
var _column: Control
var _column_size := Vector2.ZERO
var _banners: Array = []
var _buttons: Array = []   # {button, shine, hover, primary, tween}
var _entered := false


## The menu, top to bottom. Each entry: text, action, and optionally disabled / primary.
func _menu_entries() -> Array:
	var e := []
	e.append({"text": "Campaign: The Broken Crown", "action": func(): main.show_campaign()})
	e.append({"text": "New Game", "action": func(): main.show_setup(), "primary": true})
	e.append({"text": "Continue Saved Game", "action": _continue, "disabled": not Game.has_save()})
	e.append({"text": "Settings", "action": func(): SettingsMenu.open(self)})
	e.append({"text": "Achievements", "action": func(): AchievementsDialog.open(self)})
	if not OS.has_feature("ios") and not OS.has_feature("web"):
		e.append({"text": "Quit", "action": func(): get_tree().quit()})
	return e


func _continue() -> void:
	if Game.load_game():
		main.start_game()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_backdrop()
	resized.connect(_layout)
	_layout()


# ------------------------------------------------------------------ backdrop

func _build_backdrop() -> void:
	var under := ColorRect.new()
	under.color = Color("#252c23")
	under.name = "Under"
	under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(under)
	_bg = TextureRect.new()
	for p in [ART + "world.webp", "res://assets/map/terrain.png"]:
		if ResourceLoader.exists(p):
			_bg.texture = load(p)
			break
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_build_film()
	_shade = ColorRect.new()
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/title_vignette.gdshader")
	_shade.material = sm
	add_child(_shade)
	# Warm motes drifting up past the panel.
	_motes = CPUParticles2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var dot := GradientTexture2D.new()
	dot.gradient = g
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 32
	dot.height = 32
	_motes.texture = dot
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_motes.material = add
	_motes.amount = 46
	_motes.lifetime = 12.0
	_motes.preprocess = 12.0
	_motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_motes.direction = Vector2(0.4, -1)
	_motes.spread = 40.0
	_motes.gravity = Vector2(2, -4)
	_motes.initial_velocity_min = 5.0
	_motes.initial_velocity_max = 18.0
	_motes.scale_amount_min = 0.1
	_motes.scale_amount_max = 0.34
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.75, 1.0])
	fade.colors = PackedColorArray([Color(1, 0.8, 0.45, 0), Color(1, 0.86, 0.55, 0.7), Color(1, 0.78, 0.45, 0.5), Color(1, 0.6, 0.3, 0)])
	_motes.color_ramp = fade
	add_child(_motes)


## The battle film behind the menu. It starts invisible over the painted world and
## fades in once its picture is really moving; if it never moves (a browser that
## cannot decode it), it is removed and the painting stays.
func _build_film() -> void:
	if not Settings.title_film or not ResourceLoader.exists(FILM):
		return
	var stream = load(FILM)
	if stream == null:
		return
	_film = VideoStreamPlayer.new()
	_film.name = "TitleFilm"
	_film.stream = stream
	_film.expand = true
	_film.loop = true
	_film.volume_db = -80.0  # silent: the title music plays over it
	_film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_film.modulate.a = 0.0
	add_child(_film)
	_film.finished.connect(func():
		if is_instance_valid(_film):
			_film.play())  # in case a browser ignores loop
	_film.play()


func _update_film(delta: float) -> void:
	if _film == null:
		return
	_film_age += delta
	var pos := _film.stream_position
	if not is_equal_approx(pos, _film_last):
		_film_last = pos
		_film_still = 0.0
		if _film_age > 0.3:
			_film_live = true
	else:
		_film_still += delta
	if _film_live:
		_film.modulate.a = minf(1.0, _film.modulate.a + delta * 1.5)
		_bg.visible = _film.modulate.a < 1.0  # nothing to draw under a solid film
	# Never started, or froze mid-way: give up on the film and show the painting.
	if (not _film_live and _film_age > 4.0) or (_film_live and _film_still > 3.0):
		print("Title film stopped; showing the painted world")
		_film.queue_free()
		_film = null
		_bg.visible = true


# ------------------------------------------------------------------ the panel

func _pick_mode(entries: int) -> String:
	if force_layout != "":
		return force_layout
	if size.y > size.x * 1.15:
		return "narrow"
	if Settings.is_touch_device() and size.x > size.y * 1.6:
		return "wide"
	return "column"


func _build_column(mode: String) -> void:
	if _column:
		_column.queue_free()
	_banners.clear()
	_buttons.clear()
	_mode = mode
	var entries := _menu_entries()
	_column = Control.new()
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column)
	var head := _build_head(mode)
	var nav := _build_nav(entries, 2 if mode == "wide" else 1)
	_column.add_child(head)
	_column.add_child(nav)
	var w := 879.0
	var h := 0.0
	if mode == "wide":
		w = nav.size.x + 220.0
		head.position = Vector2((w - head.size.x) * 0.5, 44.0)
		nav.position = Vector2(110.0, head.position.y + head.size.y + 14.0)
		h = nav.position.y + nav.size.y + 84.0  # room for the version line under the buttons
	else:
		if mode == "narrow":
			w = 640.0
		head.position = Vector2((w - head.size.x) * 0.5, 62.0)
		var rule := TitleRule.new()
		rule.size = Vector2(minf(627.0, w - 110.0), 16)
		rule.position = Vector2((w - rule.size.x) * 0.5, head.position.y + head.size.y + 24.0)
		rule.name = "Rule"
		_column.add_child(rule)
		nav.position = Vector2((w - nav.size.x) * 0.5, rule.position.y + 16.0 + 20.0)
		h = nav.position.y + nav.size.y + 112.0
	_column_size = Vector2(w, h)
	_column.size = _column_size
	_column.pivot_offset = _column_size * 0.5

	# Soft shadow, then the painted panel, behind the contents.
	var shadow := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#0c110f")
	sb.set_corner_radius_all(30)
	sb.shadow_color = Color(0.047, 0.067, 0.059, 0.6)
	sb.shadow_size = 80
	sb.shadow_offset = Vector2(0, 30)
	shadow.add_theme_stylebox_override("panel", sb)
	shadow.position = Vector2(14, 14)
	shadow.size = _column_size - Vector2(28, 28)
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_child(shadow)
	_column.move_child(shadow, 0)
	var tex: Texture2D = load(ART + "panel.webp")
	var panel: Control
	if mode == "narrow":
		# Squeezed whole, as the design does on a phone, so the brass corners stay small.
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		panel = tr
	else:
		var np := NinePatchRect.new()
		np.texture = tex
		np.patch_margin_left = 200
		np.patch_margin_right = 200
		np.patch_margin_top = 200
		np.patch_margin_bottom = 200
		panel = np
	panel.size = _column_size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_column.add_child(panel)
	_column.move_child(panel, 1)

	var inset := Vector2(38, 30) if mode == "narrow" else Vector2(70, 34)
	# Clear of the frame and big enough to read on a phone: Ollie checks it to see
	# whether the home-screen app has the latest build.
	var ver := _label(BuildInfo.text(), null, 20, Color("#2e1d12"))
	ver.size = Vector2(460, 26)
	ver.position = Vector2((w - 460.0) * 0.5, nav.position.y + nav.size.y + (14.0 if mode == "wide" else 30.0))
	ver.name = "Version"
	_column.add_child(ver)


## Standards, eyebrow, title and tag line. Returns a Control sized to fit them.
func _build_head(mode: String) -> Control:
	var head := Control.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.name = "Head"
	var w := 627.0 if mode != "narrow" else 540.0
	var wide := mode == "wide"
	var y := 0.0
	# The five standards.
	var ids := BANNER_ORDER.filter(func(f): return not RaceArt.anim(f).is_empty())
	var row_w := minf(w, 540.0)
	var bh := 104.0 if wide else 126.0
	for i in ids.size():
		var b := TitleBanner.new()
		b.fid = ids[i]
		b.phase = i * 1.9
		b.height = bh
		b.position = Vector2((w - row_w) * 0.5 + row_w * (i + 0.5) / ids.size(), y + bh)
		head.add_child(b)
		_banners.append(b)
	y += bh + (4.0 if wide else 10.0)
	var eyebrow := _label("A CAMPAIGN OF FIVE FACTIONS", null, 15, INK_SOFT)
	var ef := FontVariation.new()
	ef.base_font = ThemeDB.fallback_font
	ef.variation_embolden = 0.9
	ef.spacing_glyph = 4
	eyebrow.add_theme_font_override("font", ef)
	eyebrow.position = Vector2(0, y)
	eyebrow.size = Vector2(w, 22)
	eyebrow.name = "Eyebrow"
	if not wide:
		head.add_child(eyebrow)
		y += 22.0 + 4.0
	var two_lines := mode == "column"
	var px := 80 if two_lines else (58 if wide else 54)
	var title := _label("Banners of\nEldmoor" if two_lines else "Banners of Eldmoor", _serif(700, false, -3), px, INK)
	title.add_theme_constant_override("line_spacing", -int(px * 0.2))
	title.add_theme_color_override("font_shadow_color", Color("#f2cd89"))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 2)
	title.position = Vector2(-40, y)
	title.size = Vector2(w + 80, (176.0 if two_lines else 70.0))
	title.pivot_offset = title.size * 0.5
	title.name = "Title"
	head.add_child(title)
	y += title.size.y + (0.0 if wide else 8.0)
	var tag := _label("Raise armies. Build castles. Conquer the realm.", _serif(400, true), 25, Color("#453022"))
	tag.position = Vector2(-40, y)
	tag.size = Vector2(w + 80, 30 if wide else 34)
	tag.name = "Tag"
	head.add_child(tag)
	y += tag.size.y
	head.size = Vector2(w, y)
	return head


func _build_nav(entries: Array, cols := 1) -> Control:
	var nav := Control.new()
	nav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav.name = "Nav"
	var bw := BTN.x if cols == 1 else 430.0
	var gap_x := 14.0
	var rows := int(ceil(entries.size() / float(cols)))
	nav.size = Vector2(cols * bw + (cols - 1) * gap_x, rows * (BTN.y + BTN_GAP) - BTN_GAP)
	for i in entries.size():
		var holder := Control.new()
		var in_row := mini(cols, entries.size() - (i / cols) * cols)
		var row_w := in_row * bw + (in_row - 1) * gap_x
		holder.position = Vector2((nav.size.x - row_w) * 0.5 + (i % cols) * (bw + gap_x), (i / cols) * (BTN.y + BTN_GAP))
		holder.size = Vector2(bw, BTN.y)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nav.add_child(holder)
		_buttons.append(_make_button(holder, entries[i], 23 if cols > 1 else 25))
	return nav


func _serif(weight: int, italic := false, tracking := 0) -> Font:
	var key := "%d:%s:%d" % [weight, italic, tracking]
	if not _cache.has(key):
		var path := "res://assets/fonts/Gelasio-Italic.ttf" if italic else "res://assets/fonts/Gelasio.ttf"
		if ResourceLoader.exists(path):
			var fv := FontVariation.new()
			fv.base_font = load(path)
			fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
			fv.spacing_glyph = tracking
			_cache[key] = fv
		else:
			_cache[key] = RaceArt.serif(weight >= 600)
	return _cache[key]


func _label(text: String, font: Font, px: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	if font:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button_style(state: String) -> StyleBoxTexture:
	var key := "btn:" + state
	if not _cache.has(key):
		var sb := StyleBoxTexture.new()
		sb.texture = load(ART + state + ".webp")
		sb.content_margin_left = 30
		sb.content_margin_right = 30
		_cache[key] = sb
	return _cache[key]


func _make_button(holder: Control, e: Dictionary, font_px := 25) -> Dictionary:
	var b := Button.new()
	b.text = e["text"]
	b.size = holder.size
	b.pivot_offset = holder.size * 0.5
	b.disabled = e.get("disabled", false)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.add_theme_font_override("font", _serif(700))
	b.add_theme_font_size_override("font_size", font_px)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, CREAM)
	b.add_theme_color_override("font_outline_color", Color(0.09, 0.055, 0.03, 0.85))
	b.add_theme_constant_override("outline_size", 5)
	b.add_theme_stylebox_override("normal", _button_style("normal"))
	b.add_theme_stylebox_override("hover", _button_style("hover"))
	b.add_theme_stylebox_override("focus", _button_style("hover"))
	b.add_theme_stylebox_override("pressed", _button_style("pressed"))
	b.add_theme_stylebox_override("disabled", _button_style("normal"))
	b.pressed.connect(e["action"])
	holder.add_child(b)
	var d := {"button": b, "shine": null, "hover": 0.0, "primary": e.get("primary", false), "tween": null}
	if b.disabled:
		var gm := ShaderMaterial.new()
		gm.shader = load("res://shaders/button_disabled.gdshader")
		b.material = gm
		return d
	var shine := ColorRect.new()
	shine.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/button_shine.gdshader")
	m.set_shader_parameter("mask", load(ART + "normal.webp"))
	shine.material = m
	b.add_child(shine)
	d["shine"] = m
	b.mouse_entered.connect(_lift.bind(d, true))
	b.mouse_exited.connect(_lift.bind(d, false))
	b.focus_entered.connect(_lift.bind(d, true))
	b.focus_exited.connect(_lift.bind(d, false))
	b.button_down.connect(_press.bind(d, true))
	b.button_up.connect(_press.bind(d, false))
	return d


# ------------------------------------------------------------------ button motion

func _retween(d: Dictionary) -> Tween:
	if d["tween"] and (d["tween"] as Tween).is_valid():
		(d["tween"] as Tween).kill()
	var tw := create_tween().set_parallel(true)
	d["tween"] = tw
	return tw


func _settle(d: Dictionary, y: float, sc: float, glow: float, bright: float, secs: float, trans := Tween.TRANS_BACK) -> void:
	var b: Button = d["button"]
	var tw := _retween(d)
	tw.tween_property(b, "position:y", y, secs).set_trans(trans).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "scale", Vector2.ONE * sc, secs).set_trans(trans).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "self_modulate", Color(bright, bright, bright), secs * 0.6)
	tw.tween_method(func(v: float): d["hover"] = v, d["hover"], glow, secs * 0.7)


## Hover or focus: the button lifts and brightens.
func _lift(d: Dictionary, on: bool) -> void:
	if on:
		_settle(d, -3.0, 1.03, 1.0, 1.12, 0.22)
	else:
		_settle(d, 0.0, 1.0, 0.0, 1.0, 0.22)


## Press: it sinks into the panel, then springs back.
func _press(d: Dictionary, down: bool) -> void:
	var b: Button = d["button"]
	if down:
		_settle(d, 4.0, 0.975, 0.6, 0.9, 0.07, Tween.TRANS_SINE)
	elif b.is_hovered() and not DisplayServer.is_touchscreen_available():
		_settle(d, -3.0, 1.03, 1.0, 1.12, 0.4, Tween.TRANS_ELASTIC)
	else:
		_settle(d, 0.0, 1.0, 0.0, 1.0, 0.4, Tween.TRANS_ELASTIC)


func _play_entrance() -> void:
	var target := _column.scale
	_column.modulate.a = 0.0
	_column.scale = target * 0.94
	var pt := create_tween().set_parallel(true)
	pt.tween_property(_column, "modulate:a", 1.0, 0.45).set_delay(0.1)
	pt.tween_property(_column, "scale", target, 0.6).set_delay(0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in _banners.size():
		var b: TitleBanner = _banners[i]
		b.modulate.a = 0.0
		b.scale = Vector2(0.5, 0.5)
		var bt := create_tween().set_parallel(true)
		var delay := 0.4 + i * 0.09
		bt.tween_property(b, "modulate:a", 1.0, 0.25).set_delay(delay)
		bt.tween_property(b, "scale", Vector2.ONE, 0.5).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var title: Control = _column.find_child("Title", true, false)
	title.modulate.a = 0.0
	title.scale = Vector2.ONE * 1.08
	var tt := create_tween().set_parallel(true)
	tt.tween_property(title, "modulate:a", 1.0, 0.5).set_delay(0.6)
	tt.tween_property(title, "scale", Vector2.ONE, 0.7).set_delay(0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for n in ["Eyebrow", "Tag", "Rule"]:
		var c: Control = _column.find_child(n, true, false)
		if c:
			c.modulate.a = 0.0
			create_tween().tween_property(c, "modulate:a", 1.0, 0.5).set_delay(0.85)
	for i in _buttons.size():
		var b: Button = _buttons[i]["button"]
		b.modulate.a = 0.0
		b.position.y = 30.0
		var bt := create_tween().set_parallel(true)
		var delay := 0.95 + i * 0.1
		bt.tween_property(b, "modulate:a", 1.0, 0.3).set_delay(delay)
		bt.tween_property(b, "position:y", 0.0, 0.5).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ------------------------------------------------------------------ layout and motion

func _layout() -> void:
	var s := size
	if s.x <= 0.0 or s.y <= 0.0:
		return
	var mode := _pick_mode(_menu_entries().size())
	if mode != _mode:
		_build_column(mode)
	# Fit the panel: the design's size on a desktop, as large as fits on a phone.
	var most := BASE_SCALE if mode == "column" else 3.0
	var edge := 14.0 if mode == "wide" else 40.0
	var k := minf(most, minf(s.x * 0.95 / _column_size.x, (s.y - edge) / _column_size.y))
	_column.scale = Vector2(k, k)
	(_shade.material as ShaderMaterial).set_shader_parameter("aspect", s.x / s.y)
	_motes.position = s * 0.5
	_motes.emission_rect_extents = s * 0.55
	_apply_motion()
	if not _entered:
		_entered = true
		_play_entrance()


func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and size.x > 0.0:
		_look_target = ((ev as InputEventMouseMotion).position / size - Vector2(0.5, 0.5)) * 2.0


func _process(delta: float) -> void:
	_t += delta
	_look = _look.lerp(_look_target, 1.0 - exp(-delta * 3.0))
	_update_film(delta)
	_apply_motion()
	# Buttons: a gleam runs down the menu every few seconds; highlighted ones glow.
	var cycle := fmod(_t, 6.0)
	for i in _buttons.size():
		var d: Dictionary = _buttons[i]
		var m: ShaderMaterial = d["shine"]
		if m == null:
			continue
		m.set_shader_parameter("progress", -0.3 + (cycle - 2.2 - i * 0.18) / 0.8 * 1.6)
		var glow: float = d["hover"]
		if d["primary"]:
			glow = maxf(glow, 0.32 + 0.26 * sin(_t * 2.2))
		m.set_shader_parameter("glow", glow)


func _apply_motion() -> void:
	var s := size
	# The eye wanders a little by itself, so the scene is alive on touch screens too.
	var look := _look * 0.7 + Vector2(sin(_t * 0.19), cos(_t * 0.15)) * 0.6
	# The backdrop fills the whole window, even where the menu is inset for a notch.
	var full := Rect2(-global_position, get_viewport_rect().size)
	for r in [get_node("Under"), _shade]:
		(r as Control).position = full.position
		(r as Control).size = full.size
	if _bg.texture:
		var ts := _bg.texture.get_size()
		var zoom := maxf(full.size.x / ts.x, full.size.y / ts.y) * (1.09 + 0.02 * sin(_t * 0.07))
		_bg.size = ts * zoom
		_bg.position = full.position + (full.size - _bg.size) * Vector2(0.5, 0.53) - look * Vector2(18, 11)
	if _film:
		# Cover the window (16:9 film, cropped), drifting a little with the eye.
		var fz := maxf(full.size.x / 16.0, full.size.y / 9.0) * 1.06
		_film.size = Vector2(16.0, 9.0) * fz
		_film.position = full.position + (full.size - _film.size) * 0.5 - look * Vector2(10, 6)
	(_shade.material as ShaderMaterial).set_shader_parameter("drift", look * 0.01)
	if _column:
		# The panel floats a touch nearer than the world.
		_column.position = (s - _column_size) * 0.5 + look * Vector2(5, 3) + Vector2(0, sin(_t * 0.8) * 2.0)


# ------------------------------------------------------------------ parts

## One painted standard, placed by its pole foot. Blends neighbouring frames of the
## wind loop so the cloth moves smoothly at any frame rate.
class TitleBanner:
	extends Control
	var fid := ""
	var phase := 0.0
	var height := 126.0
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var sheet := RaceArt.anim(fid)
		if sheet.is_empty():
			return
		var w: float = height * sheet["aspect"]
		var n: int = sheet["frames"]
		var cols: int = sheet["columns"]
		var cell: Vector2 = sheet["cell"]
		var pos: float = _t * sheet["fps"] + phase * 5.3
		var a := int(floor(pos)) % n
		var b := (a + 1) % n
		var frac: float = pos - floor(pos)
		var ra := Rect2(Vector2(a % cols, a / cols) * cell, cell)
		var rb := Rect2(Vector2(b % cols, b / cols) * cell, cell)
		# Centred on the cell, standing on its bottom edge; a soft drop shadow on the parchment.
		var dst := Rect2(-w * 0.5, -height, w, height)
		draw_texture_rect_region(sheet["tex"], Rect2(dst.position + Vector2(1.5, 4), dst.size), ra, Color(0.13, 0.09, 0.11, 0.4))
		draw_texture_rect_region(sheet["tex"], dst, ra)
		draw_texture_rect_region(sheet["tex"], dst, rb, Color(1, 1, 1, frac))


## The thin ink rule with a diamond between the title and the menu.
class TitleRule:
	extends Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var ink := Color("#6d513a")
		for sgn in [-1.0, 1.0]:
			var pts := PackedVector2Array()
			var cols := PackedColorArray()
			for i in 9:
				var u := i / 8.0
				pts.append(c + Vector2(sgn * (20.0 + u * (size.x * 0.5 - 20.0)), 0))
				cols.append(Color(ink, 1.0 - u))
			draw_polyline_colors(pts, cols, 1.5, true)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(7, 0), c + Vector2(0, 7), c + Vector2(-7, 0)]), Color("#684c35"))
