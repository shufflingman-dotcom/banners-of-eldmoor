extends SceneTree
## Every race's victory film: plays when that race attacks an army and wins, then confetti.
## Run under xvfb (screenshots of each film go to <outdir>):
## godot --rendering-driver opengl3 --resolution 1640x860 -s res://tests/films.gd -- <outdir>
## The test itself is in tests/films_body.gd (see tests/late_test.gd for why).


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	root.add_child(load("res://tests/films_body.gd").new())
