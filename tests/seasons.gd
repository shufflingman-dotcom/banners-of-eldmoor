extends SceneTree
## Headless test for hero skills and the seasons (winter snow, autumn harvest).
## Run: godot --headless -s res://tests/seasons.gd
## The test itself is in tests/seasons_body.gd (see tests/late_test.gd for why).


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	root.add_child(load("res://tests/seasons_body.gd").new())
