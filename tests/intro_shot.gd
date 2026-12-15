extends SceneTree
## Start of a game: the fly-over to your castle (IntroReveal), your lands' gold edge,
## the "Your castle" arrow, the Home button when the castle is off screen, the
## Build dialog's explanations and the How it works pages. Run under xvfb, e.g.
## godot --rendering-driver opengl3 --resolution 852x393 -s res://tests/intro_shot.gd -- <outdir> touch
## Exits 1 on failure. The test itself is in tests/intro_shot_body.gd (see tests/late_test.gd).


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	root.add_child(load("res://tests/intro_shot_body.gd").new())
