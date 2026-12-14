class_name BattleSprites
## Tiny pixel-art soldiers for the battlefield, painted into Images in code.
## One texture per unit type and side: race sets skin, ears and armour (same
## look table as the portraits), the lord's colour goes on every tabard so the
## two armies read apart even as a crowd. Figures face right; feet sit on the
## bottom row so the battlefield can anchor them at the feet.

const WOOD := Color(0.45, 0.30, 0.16)
const METAL := Color(0.82, 0.84, 0.88)
const GOLD := Color(0.92, 0.76, 0.30)
const INK := Color(0.10, 0.07, 0.05)
const LEATHER := Color(0.30, 0.20, 0.12)
const SHADOW := Color(0, 0, 0, 0.32)

static var _cache := {}


static func texture(uid: String, fid: String, team: Color) -> ImageTexture:
	var key := "%s|%s|%s" % [uid, fid, team.to_html()]
	if _cache.has(key):
		return _cache[key]
	var tex := ImageTexture.create_from_image(paint(uid, fid, team))
	_cache[key] = tex
	return tex


static func paint(uid: String, fid: String, team: Color) -> Image:
	if fid == "" and uid != "militia":
		fid = UnitPortrait.faction_of(uid)
	var race: Dictionary = UnitPortrait.RACE.get(fid, UnitPortrait.RACE[""])
	var look: Array = UnitPortrait.LOOK.get(uid, UnitPortrait.LOOK["militia"])
	var mount: String = look[2]
	var img: Image
	if look[3] == "troll":
		img = Image.create(22, 26, false, Image.FORMAT_RGBA8)
		_troll(img, race, team)
	elif mount != "":
		img = Image.create(24, 22, false, Image.FORMAT_RGBA8)
		_mount(img, mount)
		_person(img, race, look, team, 3, -3, true)
	else:
		img = Image.create(16, 20, false, Image.FORMAT_RGBA8)
		_r(img, 3, 19, 10, 1, SHADOW)
		_person(img, race, look, team, 0, 0, false)
	return img


static func _r(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	var rect := Rect2i(x, y, w, h).intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
	if rect.size.x > 0 and rect.size.y > 0:
		img.fill_rect(rect, c)


## A foot soldier (or a rider's top half when `mounted`), offset by ox/oy.
static func _person(img: Image, race: Dictionary, look: Array, team: Color, ox: int, oy: int, mounted: bool) -> void:
	var skin: Color = race["skin"]
	var armour: Color = race["armour"]
	var cloth: Color = race["cloth"]
	var helm: String = look[0]
	var weapon: String = look[1]
	var extra: String = look[3]
	var R := func(x: int, y: int, w: int, h: int, c: Color) -> void: _r(img, x + ox, y + oy, w, h, c)
	# Shield on the far arm, drawn first so the body overlaps it.
	if weapon in ["sword", "axe"] and extra != "mask":
		R.call(3, 9, 3, 6, team.darkened(0.35))
		R.call(4, 11, 1, 2, METAL)
	if weapon == "javelin":
		R.call(4, 7, 1, 8, WOOD)
		R.call(5, 6, 1, 8, WOOD)
	if weapon == "twinblade":
		R.call(4, 8, 1, 6, METAL)
	# Legs and boots.
	if not mounted:
		var trousers := cloth.darkened(0.45)
		R.call(6, 15, 2, 4, trousers)
		R.call(9, 15, 2, 4, trousers)
		R.call(6, 18, 2, 1, LEATHER.darkened(0.3))
		R.call(9, 18, 2, 1, LEATHER.darkened(0.3))
	# Body in the lord's colours, with race armour on the shoulders.
	var body_h := 4 if mounted else 6
	R.call(5, 9, 7, body_h, team)
	R.call(5, 9, 7, 1, team.lightened(0.25))
	if helm != "none" or extra == "troll":
		R.call(5, 9, 2, 2, armour)
		R.call(10, 9, 2, 2, armour)
	if not mounted:
		R.call(5, 13, 7, 1, LEATHER)
	# Arm reaching to the weapon hand at (12, 12).
	R.call(11, 10, 2, 3, skin if helm == "none" else armour)
	R.call(12, 12, 1, 1, skin)
	# Head.
	R.call(6, 4, 5, 5, skin)
	R.call(9, 6, 1, 1, INK)
	match race["ears"]:
		"long":
			R.call(5, 3, 1, 3, skin)
		"huge":
			R.call(3, 5, 3, 2, skin)
			R.call(3, 4, 1, 1, skin)
	if extra == "beard":
		R.call(7, 8, 4, 2, Color(0.45, 0.28, 0.14))
	if extra == "grin":
		R.call(9, 8, 2, 1, Color(0.95, 0.92, 0.8))
	if extra == "mask":
		R.call(8, 7, 3, 1, INK)
	if extra == "glow":
		R.call(9, 6, 1, 1, Color(0.6, 1.0, 0.9))
	# Helmets.
	match helm:
		"cap":
			R.call(6, 3, 5, 2, cloth.darkened(0.2))
		"kettle":
			R.call(6, 2, 5, 2, armour)
			R.call(5, 4, 7, 1, armour.darkened(0.15))
		"hood":
			R.call(5, 3, 6, 2, cloth.darkened(0.3))
			R.call(5, 5, 2, 4, cloth.darkened(0.3))
		"sallet":
			R.call(6, 3, 5, 2, armour)
			R.call(4, 4, 3, 1, armour)
		"greathelm":
			R.call(6, 3, 5, 6, armour)
			R.call(9, 6, 2, 1, INK)
		"leafhelm":
			R.call(6, 3, 5, 2, GOLD)
			R.call(4, 2, 3, 1, GOLD)
		"spiked":
			R.call(6, 3, 5, 2, armour)
			R.call(8, 1, 1, 2, armour.lightened(0.3))
		"horned":
			R.call(6, 3, 5, 2, armour)
			R.call(4, 1, 2, 2, Color(0.92, 0.88, 0.76))
			R.call(11, 1, 2, 2, Color(0.92, 0.88, 0.76))
		"crown":
			R.call(6, 3, 5, 1, GOLD)
			R.call(6, 2, 1, 1, GOLD)
			R.call(8, 2, 1, 1, GOLD)
			R.call(10, 2, 1, 1, GOLD)
		"none":
			var hair := Color(0.85, 0.85, 0.9) if race["ears"] == "long" else Color(0.35, 0.22, 0.12)
			R.call(6, 3, 5, 2, hair)
			R.call(5, 4, 1, 3, hair)
	if extra == "plume":
		R.call(7, 0, 2, 3, team.lightened(0.2))
	# Weapons, held at the hand.
	match weapon:
		"pike":
			R.call(12, 0, 1, 18, WOOD)
			R.call(12, 0, 1, 2, METAL)
		"spear":
			R.call(13, 1, 1, 14, WOOD)
			R.call(13, 0, 1, 2, METAL)
		"halberd":
			R.call(12, 0, 1, 18, WOOD)
			R.call(12, 0, 1, 2, METAL)
			R.call(13, 2, 2, 3, METAL)
		"sword", "twinblade":
			R.call(12, 6, 1, 6, METAL)
			R.call(11, 11, 3, 1, GOLD)
		"club":
			R.call(12, 6, 2, 6, WOOD)
			R.call(12, 5, 2, 1, WOOD.darkened(0.3))
		"axe":
			R.call(12, 5, 1, 8, WOOD)
			R.call(13, 5, 2, 3, METAL)
		"greataxe":
			R.call(12, 2, 1, 11, WOOD)
			R.call(13, 2, 3, 4, METAL)
			R.call(11, 3, 1, 2, METAL)
		"knife":
			R.call(12, 10, 2, 1, METAL)
		"bow":
			R.call(13, 7, 1, 9, WOOD)
			R.call(12, 6, 1, 1, WOOD)
			R.call(12, 16, 1, 1, WOOD)
			R.call(11, 7, 1, 9, Color(0.95, 0.92, 0.8, 0.6))
		"crossbow":
			R.call(11, 11, 5, 1, WOOD)
			R.call(15, 9, 1, 5, WOOD.darkened(0.2))
		"javelin":
			R.call(12, 2, 1, 13, WOOD)
			R.call(12, 1, 1, 2, METAL)
		"staff":
			R.call(12, 2, 1, 16, WOOD)
			R.call(11, 0, 3, 3, Color(0.75, 0.45, 1.0))
		"lance":
			for i in 11:
				R.call(13 + i, 11 - i / 2, 1, 1, WOOD if i < 9 else METAL)


static func _mount(img: Image, kind: String) -> void:
	_r(img, 3, 21, 17, 1, SHADOW)
	match kind:
		"wolf":
			var c := Color(0.45, 0.44, 0.42)
			_r(img, 5, 13, 12, 4, c)
			_r(img, 6, 17, 2, 4, c.darkened(0.3))
			_r(img, 9, 17, 1, 4, c.darkened(0.3))
			_r(img, 14, 17, 2, 4, c.darkened(0.3))
			_r(img, 16, 17, 1, 4, c.darkened(0.3))
			_r(img, 16, 10, 6, 4, c)
			_r(img, 21, 12, 2, 1, c.darkened(0.4))
			_r(img, 17, 8, 1, 2, c)
			_r(img, 19, 8, 1, 2, c)
			_r(img, 20, 11, 1, 1, Color(1, 0.85, 0.2))
			_r(img, 2, 12, 3, 2, c)
		_:
			var c := Color(0.42, 0.27, 0.15)
			if kind == "stag":
				c = Color(0.66, 0.48, 0.28)
			elif kind == "nightmare":
				c = Color(0.12, 0.10, 0.14)
			_r(img, 5, 11, 12, 6, c)
			for lx in [6, 9, 13, 16]:
				_r(img, lx, 17, 1 if lx % 2 else 2, 4, c.darkened(0.3))
			_r(img, 15, 7, 3, 6, c)
			_r(img, 17, 6, 5, 3, c)
			_r(img, 21, 7, 1, 2, c.darkened(0.3))
			_r(img, 16, 5, 1, 1, c)
			_r(img, 2, 11, 3, 6, c.darkened(0.25))
			if kind == "stag":
				_r(img, 17, 1, 1, 5, Color(0.9, 0.85, 0.7))
				_r(img, 19, 2, 1, 4, Color(0.9, 0.85, 0.7))
				_r(img, 16, 2, 4, 1, Color(0.9, 0.85, 0.7))
			elif kind == "nightmare":
				_r(img, 20, 7, 1, 1, Color(1, 0.2, 0.15))
				_r(img, 14, 5, 2, 3, Color(0.6, 0.25, 0.85))
			else:
				_r(img, 14, 6, 2, 3, c.darkened(0.5))


static func _troll(img: Image, race: Dictionary, team: Color) -> void:
	var c := Color(0.44, 0.52, 0.38)
	_r(img, 3, 25, 16, 1, SHADOW)
	_r(img, 6, 19, 4, 6, c.darkened(0.2))
	_r(img, 12, 19, 4, 6, c.darkened(0.2))
	_r(img, 5, 8, 12, 12, c)
	_r(img, 6, 16, 10, 4, team)
	_r(img, 3, 10, 3, 9, c.darkened(0.1))
	_r(img, 16, 10, 3, 8, c.darkened(0.1))
	_r(img, 8, 2, 7, 7, c.lightened(0.05))
	_r(img, 12, 4, 2, 1, INK)
	_r(img, 12, 7, 3, 1, Color(0.95, 0.9, 0.75))
	_r(img, 17, 2, 3, 13, WOOD)
	_r(img, 16, 1, 5, 4, WOOD.darkened(0.3))
