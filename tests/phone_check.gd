extends SceneTree
## Phone layout check: renders every screen at real iPhone/iPad sizes (in
## points, landscape) with each device's notch / home-indicator insets, then
## reports any button, slider or toggle that is
##   * smaller than Apple's 44 x 44 pt minimum touch target, or
##   * outside the safe area (under a notch, corner or the home bar).
## The test itself is in tests/phone_check_body.gd (see tests/late_test.gd for why).


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	root.add_child(load("res://tests/phone_check_body.gd").new())
