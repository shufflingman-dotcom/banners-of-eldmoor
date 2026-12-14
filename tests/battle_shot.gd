extends SceneTree
## Screenshots of the animated battlefield with huge armies on several
## terrains. Run under xvfb:
## godot --rendering-driver opengl3 -s res://tests/battle_shot.gd -- <outdir>
## The test itself is in tests/battle_shot_body.gd (see tests/late_test.gd for why).


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	root.add_child(load("res://tests/battle_shot_body.gd").new())
