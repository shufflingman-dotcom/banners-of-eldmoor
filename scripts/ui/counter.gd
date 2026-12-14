class_name Counter
extends HBoxContainer
## Touch-friendly number picker: [0] [-100] [-10] value [+10] [+100] [Max]
## Armies run to the thousands, so the steps are big; Max and 0 do the rest.

signal changed(value: int)

var value := 0
var max_value := 0
var _label: Label


func _init(maxv: int, start := 0) -> void:
	max_value = maxv
	value = clampi(start, 0, maxv)
	var zero := UIKit.small_button("0", func(): _set_value(0))
	zero.name = "Zero"
	add_child(zero)
	add_child(UIKit.small_button("-100", func(): _set_value(value - 100)))
	add_child(UIKit.small_button("-10", func(): _set_value(value - 10)))
	_label = UIKit.label(UIKit.num(value), 22, UIKit.INK, HORIZONTAL_ALIGNMENT_CENTER)
	_label.custom_minimum_size = Vector2(84, 0)
	add_child(_label)
	add_child(UIKit.small_button("+10", func(): _set_value(value + 10)))
	add_child(UIKit.small_button("+100", func(): _set_value(value + 100)))
	add_child(UIKit.small_button("Max", func(): _set_value(max_value)))


## On narrow screens (phones at touch size) drop the [0] button: [-100] and
## the value still get there, and the rest keep full-size touch targets.
func _ready() -> void:
	get_node("Zero").visible = get_viewport_rect().size.x >= 1100.0 or not Settings.is_touch_device()


func set_max(m: int) -> void:
	max_value = maxi(0, m)
	_set_value(value)


func _set_value(v: int) -> void:
	value = clampi(v, 0, max_value)
	_label.text = UIKit.num(value)
	changed.emit(value)
