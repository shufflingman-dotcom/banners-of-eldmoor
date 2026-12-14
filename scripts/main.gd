extends Node
## Root: owns the UI layer and switches between title, setup and game.

var ui_root: Control
var map_view: MapView


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	ui_root = Control.new()
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.theme = UIKit.make_theme()
	layer.add_child(ui_root)
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	show_title()


func _clear() -> void:
	for c in ui_root.get_children():
		c.queue_free()
	if map_view:
		map_view.queue_free()
		map_view = null


func show_title() -> void:
	_clear()
	var t := TitleScreen.new()
	t.main = self
	ui_root.add_child(t)


func show_setup() -> void:
	_clear()
	var s := SetupScreen.new()
	s.main = self
	ui_root.add_child(s)


func show_campaign() -> void:
	_clear()
	var c := CampaignScreen.new()
	c.main = self
	ui_root.add_child(c)


func start_game() -> void:
	_clear()
	map_view = MapView.new()
	add_child(map_view)
	var g := GameScreen.new()
	g.main = self
	g.map_view = map_view
	ui_root.add_child(g)
