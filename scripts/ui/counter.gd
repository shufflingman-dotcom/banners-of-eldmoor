class_name Counter
extends HBoxContainer
## Touch-friendly number picker: [0] [-10] [-] value [+] [+10] [Max]

signal changed(value: int)

var value := 0
var max_value := 0
var _label: Label


func _init(maxv: int, start := 0) -> void:
	max_value = maxv
	value = clampi(start, 0, maxv)
	add_child(UIKit.small_button("0", func(): _set_value(0)))
	add_child(UIKit.small_button("-10", func(): _set_value(value - 10)))
	add_child(UIKit.small_button("-", func(): _set_value(value - 1)))
	_label = UIKit.label(str(value), 22, UIKit.INK, HORIZONTAL_ALIGNMENT_CENTER)
	_label.custom_minimum_size = Vector2(64, 0)
	add_child(_label)
	add_child(UIKit.small_button("+", func(): _set_value(value + 1)))
	add_child(UIKit.small_button("+10", func(): _set_value(value + 10)))
	add_child(UIKit.small_button("Max", func(): _set_value(max_value)))


func set_max(m: int) -> void:
	max_value = maxi(0, m)
	_set_value(value)


func _set_value(v: int) -> void:
	value = clampi(v, 0, max_value)
	_label.text = str(value)
	changed.emit(value)
