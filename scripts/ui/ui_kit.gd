class_name UIKit
## Theme and small builders for the code-built, touch-friendly UI.

const PARCHMENT := Color(0.91, 0.84, 0.68)
const PARCHMENT_DARK := Color(0.80, 0.70, 0.52)
const INK := Color(0.22, 0.14, 0.08)
const ACCENT := Color(0.62, 0.12, 0.10)
const WOOD := Color(0.30, 0.20, 0.12)


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 20
	t.default_font = ui_font()
	var panel := _box(PARCHMENT, WOOD, 4, 10)
	panel.content_margin_left = 16
	panel.content_margin_right = 16
	panel.content_margin_top = 12
	panel.content_margin_bottom = 12
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	var btn := _box(PARCHMENT_DARK, WOOD, 3, 8)
	btn.content_margin_left = 14
	btn.content_margin_right = 14
	btn.content_margin_top = 8
	btn.content_margin_bottom = 8
	t.set_stylebox("normal", "Button", btn)
	t.set_stylebox("hover", "Button", _box(Color(0.86, 0.76, 0.56), WOOD, 3, 8, btn))
	t.set_stylebox("pressed", "Button", _box(Color(0.70, 0.58, 0.40), WOOD, 3, 8, btn))
	t.set_stylebox("disabled", "Button", _box(Color(0.75, 0.70, 0.62), Color(0.5, 0.45, 0.4), 3, 8, btn))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", ACCENT)
	t.set_color("font_pressed_color", "Button", INK)
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.4, 0.35))
	t.set_color("font_focus_color", "Button", INK)
	t.set_color("font_color", "Label", INK)
	var le := _box(Color(0.97, 0.93, 0.82), WOOD, 2, 6)
	le.content_margin_left = 10
	le.content_margin_right = 10
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", le)
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", INK)
	t.set_constant("separation", "VBoxContainer", 8)
	t.set_constant("separation", "HBoxContainer", 8)
	t.set_constant("h_separation", "GridContainer", 10)
	t.set_constant("v_separation", "GridContainer", 6)
	return t


## The built-in UI font plus a tiny symbol font (★ ⚔ ♛ ✓ ...). Browsers have no
## system fonts to fall back on, so without it those showed as empty boxes on iPhone.
static func ui_font() -> Font:
	var f := FontVariation.new()
	f.base_font = ThemeDB.fallback_font
	var sym = load("res://assets/fonts/EldmoorSymbols.ttf")
	if sym:
		f.fallbacks = [sym]
	return f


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
	return l


static func button(text: String, cb: Callable, min_w := 0, min_h := 56) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.pressed.connect(cb)
	return b


static func small_button(text: String, cb: Callable) -> Button:
	return button(text, cb, 56, 48)


## A centred modal panel on a dimmed backdrop, with a "‹ Back" button in its
## top-left corner. Back runs on_back(backdrop) if given, else just closes it;
## pass with_back = false only where leaving makes no sense (game over).
## Returns [backdrop, vbox, back_button or null].
static func modal(parent: Node, title: String, min_size := Vector2(560, 0), on_back := Callable(), with_back := true) -> Array:
	var back := ColorRect.new()
	back.color = Color(0, 0, 0, 0.45)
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
