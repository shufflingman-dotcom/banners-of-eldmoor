class_name SoundSettings
## Kept for older callers: opens the Settings dialog on its Sound page.

static func open(parent: Node, on_close := Callable()) -> void:
	SettingsMenu.open(parent, on_close, "Sound")
