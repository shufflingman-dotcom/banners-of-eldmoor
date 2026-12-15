extends "res://tests/late_test.gd"

const Z := 6


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var path: String = args[0] if args.size() > 0 else "/tmp/sprites.png"
	var team := Color(0.75, 0.16, 0.16)
	var cols := 0
	for fid in Data.FACTION_ORDER:
		cols = maxi(cols, Data.FACTIONS[fid]["units"].size())
	var cw := 26 * Z
	var ch := 28 * Z
	var sheet := Image.create(cw * (cols + 1), ch * Data.FACTION_ORDER.size(), false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.47, 0.58, 0.29))
	var row := 0
	for fid in Data.FACTION_ORDER:
		var units: Array = Data.FACTIONS[fid]["units"].map(func(u): return u["id"])
		units.append("militia")
		for i in units.size():
			var img: Image = BattleSprites.paint(units[i], fid if units[i] == "militia" else "", team)
			img.resize(img.get_width() * Z, img.get_height() * Z, Image.INTERPOLATE_NEAREST)
			var dst := Vector2i(i * cw + (cw - img.get_width()) / 2, row * ch + ch - img.get_height() - 2 * Z)
			sheet.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), dst)
		row += 1
	sheet.save_png(path)
	print("saved ", path)
	quit()
