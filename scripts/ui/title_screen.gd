class_name TitleScreen
extends Control

var main


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := TextureRect.new()
	bg.texture = load("res://assets/map/terrain.png")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.modulate = Color(0.75, 0.7, 0.6)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(480, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(UIKit.fit_scroll(v, self, 40))
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(Banner.new(Data.LORD_COLORS[0], "cross", 56))
	hb.add_child(Banner.new(Data.LORD_COLORS[1], "leaf", 56))
	hb.add_child(Banner.new(Data.LORD_COLORS[3], "crescent", 56))
	hb.add_child(Banner.new(Data.LORD_COLORS[2], "skull", 56))
	hb.add_child(Banner.new(Data.LORD_COLORS[4], "axe", 56))
	v.add_child(hb)
	v.add_child(UIKit.label("Banners of Eldmoor", 44, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UIKit.label("Raise armies. Build castles. Conquer the realm.", 18, UIKit.INK, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UIKit.spacer(10))
	v.add_child(UIKit.button("Campaign: The Broken Crown", func(): main.show_campaign()))
	v.add_child(UIKit.button("New Game", func(): main.show_setup()))
	var cont := UIKit.button("Continue Saved Game", _continue)
	cont.disabled = not Game.has_save()
	v.add_child(cont)
	v.add_child(UIKit.button("Settings", func(): SettingsMenu.open(self)))
	v.add_child(UIKit.button("Achievements", func(): AchievementsDialog.open(self)))
	if not OS.has_feature("ios") and not OS.has_feature("web"):
		v.add_child(UIKit.button("Quit", func(): get_tree().quit()))
	v.add_child(UIKit.label("v" + str(ProjectSettings.get_setting("application/config/version")), 14, UIKit.WOOD, HORIZONTAL_ALIGNMENT_RIGHT))


func _continue() -> void:
	if Game.load_game():
		main.start_game()
