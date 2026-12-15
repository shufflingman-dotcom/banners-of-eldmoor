extends SceneTree
## The Scouts' Report: first step of the turn guide and a dialog from the Realm page.
## Checks the leaders, rounded guesses for rivals, the "since last turn" arrows,
## saving/loading the record and old saves without it. Run under xvfb, e.g.
## godot --rendering-driver opengl3 --resolution 852x393 -s res://tests/scouts_shot.gd -- <outdir> touch
## Exits 1 on failure. The test itself is in tests/scouts_shot_body.gd (see tests/late_test.gd).


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	root.add_child(load("res://tests/scouts_shot_body.gd").new())
