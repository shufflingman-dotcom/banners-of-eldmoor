class_name RotatePrompt
extends Control
## Full-screen "turn your phone sideways" card, shown on phones held upright.
## The game is laid out for landscape; native iOS is locked to landscape, but
## the web version (Safari / home-screen app) can't lock, so we ask instead.

var _t := 0.0
var _phone: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.11, 0.08, 0.06)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 28)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(v)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(Banner.new(Data.LORD_COLORS[0], "cross", 72))
	hb.add_child(Banner.new(Data.LORD_COLORS[1], "leaf", 72))
	hb.add_child(Banner.new(Data.LORD_COLORS[2], "skull", 72))
	v.add_child(hb)
	_phone = Control.new()
	_phone.custom_minimum_size = Vector2(220, 220)
	_phone.draw.connect(_draw_phone)
	v.add_child(_phone)
	var title := UIKit.label("Turn your phone sideways", 54, UIKit.PARCHMENT, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(title)
	var hint := UIKit.label("Banners of Eldmoor is played in landscape.\nIf the screen doesn't turn, switch off Rotation Lock in Control Centre.", 30, UIKit.PARCHMENT_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(620, 0)
	v.add_child(hint)


func _process(delta: float) -> void:
	_t += delta
	_phone.queue_redraw()


## A phone outline that tips from upright to sideways and back.
func _draw_phone() -> void:
	var c := _phone.size * 0.5
	var phase := fmod(_t, 3.0)
	var a := 0.0
	if phase > 0.8 and phase < 1.6:
		a = smoothstep(0.8, 1.6, phase) * -PI * 0.5
	elif phase >= 1.6 and phase < 2.4:
		a = -PI * 0.5
	elif phase >= 2.4:
		a = (1.0 - smoothstep(2.4, 3.0, phase)) * -PI * 0.5
	_phone.draw_set_transform(c, a)
	var r := Rect2(-48, -88, 96, 176)
	_phone.draw_rect(r, UIKit.PARCHMENT, false, 8.0)
	_phone.draw_rect(Rect2(-14, -78, 28, 6), UIKit.PARCHMENT)
	_phone.draw_circle(Vector2(0, 70), 7, UIKit.PARCHMENT)
	_phone.draw_set_transform(Vector2.ZERO, 0.0)
