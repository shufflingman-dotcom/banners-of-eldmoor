class_name BuildInfo
## The version line shown on the title screen and in the in-game Menu, so it's easy
## to tell whether a device has the latest build. CI writes data/build_info.json
## (tools/write_build_info.sh) before exporting; local runs just say "dev".

const PATH := "res://data/build_info.json"

static var _text := ""


static func text() -> String:
	if _text != "":
		return _text
	var v := "v" + str(ProjectSettings.get_setting("application/config/version"))
	var info = null
	if FileAccess.file_exists(PATH):
		info = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if info is Dictionary and info.has("build"):
		_text = "%s · build %s · %s" % [v, info["build"], info.get("date", "")]
	else:
		_text = v + " · dev"
	return _text
