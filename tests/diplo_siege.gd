extends SceneTree
## Rules check for difficulty, diplomacy and sieges (no window needed).
## godot --headless -s res://tests/diplo_siege.gd
## The test itself is in tests/diplo_siege_body.gd (see tests/late_test.gd for why).


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	root.add_child(load("res://tests/diplo_siege_body.gd").new())
