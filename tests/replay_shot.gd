extends SceneTree
## Rival turns on the map, Skip, and the victory confetti. Run under xvfb:
## godot --rendering-driver opengl3 --resolution 1640x860 -s res://tests/replay_shot.gd -- <outdir>
## The test itself is in tests/replay_shot_body.gd (see tests/late_test.gd for why).


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	root.add_child(load("res://tests/replay_shot_body.gd").new())
