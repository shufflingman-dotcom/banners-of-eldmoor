extends SceneTree
## Screenshots of the painted UI (setup, turn guide, an event pop-up, a hire dialog)
## at iPhone 15 size, drawn at 2x so they're sharp:
## godot --rendering-driver opengl3 --resolution 1704x786 -s res://tests/ui_style_shot.gd -- <outdir>
## The test itself is in tests/ui_style_shot_body.gd (see tests/late_test.gd for why).


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	root.add_child(load("res://tests/ui_style_shot_body.gd").new())
