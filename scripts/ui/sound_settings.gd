class_name SoundSettings
## The "Sound" dialog: music and effects volume sliders plus a mute switch.

## Opens the dialog over `parent`. on_close runs after it is dismissed.
static func open(parent: Node, on_close := Callable()) -> void:
	var m := UIKit.modal(parent, "Sound", Vector2(520, 0))
	var back: Control = m[0]
	var v: VBoxContainer = m[1]
	v.add_child(_slider_row("Music", Sound.music_volume, func(x): Sound.set_music_volume(x)))
	var last_preview := [0]
	v.add_child(_slider_row("Effects", Sound.sfx_volume, func(x):
		Sound.set_sfx_volume(x)
		var now := Time.get_ticks_msec()
		if now - last_preview[0] > 180:
			last_preview[0] = now
			Sound.play("select")))
	var mute := CheckButton.new()
	mute.text = "Mute all sound"
	mute.button_pressed = Sound.muted
	mute.custom_minimum_size = Vector2(0, 52)
	mute.add_theme_color_override("font_color", UIKit.INK)
	mute.add_theme_color_override("font_hover_color", UIKit.ACCENT)
	mute.add_theme_color_override("font_pressed_color", UIKit.INK)
	mute.toggled.connect(func(on): Sound.set_muted(on))
	v.add_child(mute)
	v.add_child(UIKit.button("Done", func():
		Sound.save_settings()
		back.queue_free()
		if on_close.is_valid():
			on_close.call()))


static func _slider_row(title: String, value: float, cb: Callable) -> Control:
	var row := HBoxContainer.new()
	var l := UIKit.label(title, 20)
	l.custom_minimum_size = Vector2(110, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.custom_minimum_size = Vector2(300, 48)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var pct := UIKit.label("%d%%" % roundi(value * 100), 18, UIKit.WOOD, HORIZONTAL_ALIGNMENT_RIGHT)
	pct.custom_minimum_size = Vector2(60, 0)
	s.value_changed.connect(func(x):
		pct.text = "%d%%" % roundi(x * 100)
		cb.call(x))
	row.add_child(s)
	row.add_child(pct)
	return row
