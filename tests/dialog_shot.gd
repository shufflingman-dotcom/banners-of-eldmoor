extends SceneTree
## Dialogs over the map: the sidebar's numbers are never half-covered by a dialog,
## and the tutorial box hides while a dialog is open. Run under xvfb, e.g.
## godot --rendering-driver opengl3 --resolution 852x393 -s res://tests/dialog_shot.gd -- <outdir> touch
## ("touch" makes the UI scale as on a phone). Exits 1 on failure.
## The test itself is in tests/dialog_shot_body.gd (see tests/late_test.gd for why).


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	root.add_child(load("res://tests/dialog_shot_body.gd").new())
