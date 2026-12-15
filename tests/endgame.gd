extends SceneTree
## The game-improvements check: the title film plays behind the menu, the map stops
## drawing under full-screen pages (turn guide, battle, results), battles count in each
## lord's record, and the Victory / Defeat results screen shows that record.
## godot --rendering-driver opengl3 --resolution 1640x860 -s res://tests/endgame.gd -- <outdir>
## The test itself is in tests/endgame_body.gd (see tests/late_test.gd for why).


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	root.add_child(load("res://tests/endgame_body.gd").new())
