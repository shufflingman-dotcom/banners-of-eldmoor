extends SceneTree
## Saves every race's battlefield soldiers side by side, enlarged, for checking
## the pixel art. godot --headless -s res://tests/sprite_sheet.gd -- <out.png>


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	root.add_child(load("res://tests/sprite_sheet_body.gd").new())
