extends SceneTree
## Screenshots of the seasons on the map (winter snow, autumn colours) and the hero skill choice.
## godot --rendering-driver opengl3 --resolution 1280x720 -s res://tests/season_shot.gd -- <outdir>
## The test itself is in tests/season_shot_body.gd (see tests/late_test.gd for why).


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	root.add_child(load("res://tests/season_shot_body.gd").new())
