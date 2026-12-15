class_name UIKit
## Theme and small builders for the code-built, touch-friendly UI.

const PARCHMENT := Color(0.91, 0.84, 0.68)
const PARCHMENT_DARK := Color(0.80, 0.70, 0.52)
const INK := Color(0.22, 0.14, 0.08)
const ACCENT := Color(0.62, 0.12, 0.10)
const WOOD := Color(0.30, 0.20, 0.12)


const CREAM := Color("#f3e4c2")
const GOLD := Color("#f2cd89")
## Ink that reads on the dark wooden buttons, for "this one attacks" choices.
const HOSTILE_ON_WOOD := Color("#ffa585")
## Small copies of Ollie's title kit (tools/art/build_ui_kit.py).
const KIT := "res://assets/ui/kit/"

static var _kit_cache := {}


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 20
	t.default_font = ui_font()
	t.set_stylebox("panel", "PanelContainer", paint_panel())
	t.set_stylebox("panel", "Panel", paint_panel())
	# Buttons: the painted wooden planks from the title menu, cream lettering.
	t.set_stylebox("normal", "Button", _plank("normal"))
	t.set_stylebox("hover", "Button", _plank("hover"))
	t.set_stylebox("pressed", "Button", _plank("pressed"))
	t.set_stylebox("hover_pressed", "Button", _plank("pressed"))
	t.set_stylebox("disabled", "Button", _plank("disabled"))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_font("font", "Button", serif(700))
	for c in ["font_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, "Button", CREAM)
	t.set_color("font_hover_color", "Button", GOLD)
	t.set_color("font_hover_pressed_color", "Button", GOLD)
	t.set_color("font_disabled_color", "Button", Color(0.78, 0.72, 0.64))
	t.set_color("font_outline_color", "Button", Color(0.09, 0.055, 0.03, 0.85))
	t.set_constant("outline_size", "Button", 4)
	# Toggles sit on parchment as plain ink text with their switch, no plank.
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		t.set_stylebox(st, "CheckButton", StyleBoxEmpty.new())
	t.set_font("font", "CheckButton", serif(600))
	for c in ["font_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, "CheckButton", INK)
	t.set_color("font_hover_color", "CheckButton", ACCENT)
	t.set_color("font_hover_pressed_color", "CheckButton", ACCENT)
	t.set_constant("outline_size", "CheckButton", 0)
	t.set_color("font_color", "Label", INK)
	# Text boxes: a pale inset in the parchment, edged in brown ink.
	var le := _box(Color(0.99, 0.95, 0.85, 0.82), Color(0.42, 0.28, 0.16), 2, 5)
	le.shadow_size = 0
	le.border_width_top = 3
	le.content_margin_left = 12
	le.content_margin_right = 12
	t.set_stylebox("normal", "LineEdit", le)
	var lef := le.duplicate() as StyleBoxFlat
	lef.border_color = Color(0.62, 0.42, 0.14)
	t.set_stylebox("focus", "LineEdit", lef)
	t.set_font("font", "LineEdit", serif(600))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", INK)
	# Scroll bars: a thin walnut grip in a faint groove.
	for bar in ["VScrollBar", "HScrollBar"]:
		var groove := _box(Color(0.24, 0.15, 0.08, 0.18), Color(0, 0, 0, 0), 0, 4)
		groove.shadow_size = 0
		groove.content_margin_left = 4
		groove.content_margin_right = 4
		groove.content_margin_top = 4
		groove.content_margin_bottom = 4
		var grip := _box(Color(0.40, 0.25, 0.13), Color(0.62, 0.45, 0.22), 1, 4)
		grip.shadow_size = 0
		t.set_stylebox("scroll", bar, groove)
		t.set_stylebox("grabber", bar, grip)
		var grip_hi := grip.duplicate() as StyleBoxFlat
		grip_hi.bg_color = Color(0.52, 0.33, 0.16)
		t.set_stylebox("grabber_highlight", bar, grip_hi)
		t.set_stylebox("grabber_pressed", bar, grip_hi)
	t.set_constant("separation", "VBoxContainer", 8)
	t.set_constant("separation", "HBoxContainer", 8)
	t.set_constant("h_separation", "GridContainer", 10)
	t.set_constant("v_separation", "GridContainer", 6)
	return t


## Ollie's painted parchment with brass corners, as a 9-slice. Pass margins to
## change the inner padding (full-screen panels use a little less).
static func paint_panel(mx := 22, my := 18) -> StyleBox:
	var key := "panel:%d:%d" % [mx, my]
	if _kit_cache.has(key):
		return _kit_cache[key]
	var tex: Texture2D = load(KIT + "panel.webp") if ResourceLoader.exists(KIT + "panel.webp") else null
	var sb: StyleBox
	if tex:
		var st := StyleBoxTexture.new()
		st.texture = tex
		st.set_texture_margin_all(50)
		sb = st
	else:
		sb = _box(PARCHMENT, WOOD, 4, 10)
	sb.content_margin_left = mx
	sb.content_margin_right = mx
	sb.content_margin_top = my
	sb.content_margin_bottom = my
	_kit_cache[key] = sb
	return sb


## The wooden plank button from the title kit, in one of normal/hover/pressed.
## small = the rivetless plank for tiny buttons; state "disabled" is a greyed normal.
static func _plank(state: String, small := false) -> StyleBox:
	var key := "plank:%s:%s" % [state, small]
	if _kit_cache.has(key):
		return _kit_cache[key]
	var path := KIT + ("btn_small_%s.webp" if small else "btn_%s.webp") % ("normal" if state == "disabled" else state)
	var sb: StyleBox
	if ResourceLoader.exists(path):
		var st := StyleBoxTexture.new()
		st.texture = load(path)
		if state == "disabled":
			st.modulate_color = Color(0.62, 0.58, 0.55, 0.85)
		st.texture_margin_left = 16 if small else 30
		st.texture_margin_right = 16 if small else 30
		st.texture_margin_top = 18
		st.texture_margin_bottom = 18
		sb = st
	else:
		sb = _box(Color(0.30, 0.19, 0.11), Color(0.62, 0.45, 0.22), 2, 8)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	_kit_cache[key] = sb
	return sb


## Gelasio (the title screen's serif) at a weight, with the symbol fallback.
static func serif(weight := 400) -> Font:
	var key := "serif:%d" % weight
	if _kit_cache.has(key):
		return _kit_cache[key]
	var path := "res://assets/fonts/Gelasio.ttf"
	var f := FontVariation.new()
	f.base_font = load(path) if ResourceLoader.exists(path) else ThemeDB.fallback_font
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	var sym = load("res://assets/fonts/EldmoorSymbols.ttf")
	if sym:
		var dv = load("res://assets/fonts/DejaVuSerif.ttf")
		f.fallbacks = [sym, dv] if dv else [sym]
	_kit_cache[key] = f
	return f


## Marks a button as an attack/hostile choice in a colour that reads on wood.
static func hostile(b: Button) -> void:
	b.add_theme_color_override("font_color", HOSTILE_ON_WOOD)
	b.add_theme_color_override("font_pressed_color", HOSTILE_ON_WOOD)


## The built-in UI font plus a tiny symbol font (★ ⚔ ♛ ✓ ...). Browsers have no
## system fonts to fall back on, so without it those showed as empty boxes on iPhone.
static func ui_font() -> Font:
	return serif(400)


static func _box(bg: Color, border: Color, bw: int, radius: int, copy_margins: StyleBoxFlat = null) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 3
	if copy_margins:
		s.content_margin_left = copy_margins.content_margin_left
		s.content_margin_right = copy_margins.content_margin_right
		s.content_margin_top = copy_margins.content_margin_top
		s.content_margin_bottom = copy_margins.content_margin_bottom
	return s


static func label(text: String, size := 20, color := INK, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	if size >= 24:
		l.add_theme_font_override("font", serif(700))
	return l


static func button(text: String, cb: Callable, min_w := 0, min_h := 56) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.pressed.connect(cb)
	return b


static func small_button(text: String, cb: Callable) -> Button:
	var b := button(text, cb, 60, 48)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, _plank(st if st != "hover_pressed" else "pressed", true))
	b.add_theme_stylebox_override("disabled", _plank("disabled", true))
	return b


## A centred modal panel on a dimmed backdrop, with a "‹ Back" button in its
## top-left corner. Back runs on_back(backdrop) if given, else just closes it;
## pass with_back = false only where leaving makes no sense (game over).
## Returns [backdrop, vbox, back_button or null].
static func modal(parent: Node, title: String, min_size := Vector2(560, 0), on_back := Callable(), with_back := true) -> Array:
	var back := ColorRect.new()
	back.color = Color(0.04, 0.025, 0.015, 0.55)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(back)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = min_size
	center.add_child(panel)
	# Never ask for more width than the screen has (phones at large UI sizes).
	var clamp_w := func():
		if is_instance_valid(back) and is_instance_valid(panel) and back.size.x > 0:
			panel.custom_minimum_size.x = minf(min_size.x, back.size.x - 16)
	back.resized.connect(clamp_w)
	clamp_w.call_deferred()
	var v := VBoxContainer.new()
	panel.add_child(fit_scroll(v, back, 56))
	var back_btn: Button = null
	if with_back:
		back_btn = back_button(func():
			if on_back.is_valid():
				on_back.call(back)
			elif is_instance_valid(back):
				back.queue_free())
		v.add_child(title_row(title, back_btn))
	elif title != "":
		v.add_child(label(title, 28, ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	return [back, v, back_btn]


## The standard "‹ Back" button: same size and place on every screen.
static func back_button(cb: Callable) -> Button:
	var b := button("‹ Back", cb, 104, 48)
	b.name = "BackButton"
	return b


## [Back]  Title  [balancing gap], so the title stays centred.
static func title_row(title: String, back_btn: Button, size := 28) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_child(back_btn)
	var t := label(title, size, ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = 120
	row.add_child(t)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(back_btn.custom_minimum_size.x, 0)
	row.add_child(gap)
	return row


## Wraps `content` in a ScrollContainer that is exactly as tall as the content
## until that would overflow `frame` (minus `reserve` px), then scrolls.
## Keeps dialogs usable on short phone screens at large UI sizes.
static func fit_scroll(content: Control, frame: Control, reserve := 40) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	# Too wide for a phone? It pans sideways (drag) rather than running off the screen.
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	scroll.add_child(content)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fit := func():
		if not is_instance_valid(scroll) or not is_instance_valid(frame) or not frame.is_inside_tree():
			return
		var want := content.get_combined_minimum_size()
		var avail := frame.size.y - reserve
		if avail <= 0:
			avail = frame.get_viewport_rect().size.y - reserve
		# Leave room for the scrollbar when it shows, so it never covers buttons.
		var bar := scroll.get_v_scroll_bar().get_combined_minimum_size().x + 6 if want.y > avail else 0.0
		var wide := frame.size.x - 48 if frame.size.x > 0 else frame.get_viewport_rect().size.x - 48
		var w := minf(want.x + bar, wide)
		var hbar := scroll.get_h_scroll_bar().get_combined_minimum_size().y + 4 if want.x + bar > wide else 0.0
		scroll.custom_minimum_size = Vector2(w, minf(want.y + hbar, avail))
	content.minimum_size_changed.connect(fit)
	frame.resized.connect(fit)
	fit.call_deferred()
	return scroll


## 950 -> "950", 1234 -> "1.2k", 25300 -> "25k". For tight spots like map labels.
static func short_num(n: int) -> String:
	if n < 1000:
		return str(n)
	if n < 10000:
		return "%.1fk" % (n / 1000.0)
	return "%dk" % int(n / 1000.0)


## 12345 -> "12,345".
static func num(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


static func spacer(h := 8) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c
