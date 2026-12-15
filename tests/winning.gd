extends SceneTree
## Checks the ways to win: victory modes, capitals that matter (plunder + shaken realm),
## the final showdown (alliance, warnings, AI truce), the race bar on the map, the
## setup choice, old saves, and that the campaign keeps its own goals.
## xvfb-run -a godot --rendering-driver opengl3 --resolution 852x393 -s res://tests/winning.gd -- <outdir>
## The test itself is in tests/winning_body.gd (see tests/late_test.gd for why).


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	root.add_child(load("res://tests/winning_body.gd").new())
