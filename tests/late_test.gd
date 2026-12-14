extends Node
## Base for test bodies that name the game's own classes (Game, Settings, ...).
##
## Since Godot 4.8 a script started with `-s` is compiled before the autoloads
## exist, so it cannot depend on scripts that use them. Such a test is split in
## two: `tests/x.gd` is a tiny SceneTree that loads `tests/x_body.gd` once the
## game is up, and the body extends this class, which offers the same names a
## SceneTree script had (root, process_frame, create_timer, quit).

var root: Window
var process_frame: Signal


func _ready() -> void:
	root = get_tree().root
	process_frame = get_tree().process_frame
	_setup()
	_run.call_deferred()


func _setup() -> void:
	pass


func _run() -> void:
	pass


func create_timer(seconds: float) -> SceneTreeTimer:
	return get_tree().create_timer(seconds)


func quit(code := 0) -> void:
	get_tree().quit(code)
