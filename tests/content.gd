extends SceneTree
## Headless test for heroes, random events and the campaign.
## Run: godot --headless -s res://tests/content.gd
## The test itself is in tests/content_body.gd (see tests/late_test.gd for why).


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	root.add_child(load("res://tests/content_body.gd").new())
