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
		img = Image.create(24, 24, false, Image.FORMAT_RGBA8)
		_mount(img, mount, 2)
		_person(img, fid, race, look, team, 3, -1, true)
	else:
		img = Image.create(16, 20, false, Image.FORMAT_RGBA8)
		_r(img, 3, 19, 10, 1, SHADOW)
		_person(img, fid, race, look, team, 0, 0, false)
	return img


static func _r(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	var rect := Rect2i(x, y, w, h).intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
	if rect.size.x > 0 and rect.size.y > 0:
		img.fill_rect(rect, c)


## How each race stands. `oy` lifts (-) or sinks (+) everything above the
## feet, so elves are tall and goblins short; `hx` pushes the head forward for
## a goblin's hunch. The lord's colour goes where each race would wear it.
const BUILD := {
	"men": {"oy": 0, "hx": 0, "style": "tabard"},
	"": {"oy": 0, "hx": 0, "style": "tabard"},
	"elves": {"oy": -1, "hx": 0, "style": "elf"},
	"darkelves": {"oy": -1, "hx": 0, "style": "darkelf"},
	"goblins": {"oy": 3, "hx": 1, "style": "goblin"},
	"barbarians": {"oy": -1, "hx": 0, "style": "barbarian"},
}
const FUR := Color(0.62, 0.52, 0.40)
const ELF_HAIR := Color(0.93, 0.83, 0.52)
const DARK_HAIR := Color(0.90, 0.90, 0.96)
const BARB_HAIR := Color(0.72, 0.36, 0.14)
const CAPE_DARK := Color(0.30, 0.05, 0.12)


## A foot soldier (or a rider's top half when `mounted`), offset by ox/oy.
static func _person(img: Image, fid: String, race: Dictionary, look: Array, team: Color, ox: int, oy: int, mounted: bool) -> void:
	var skin: Color = race["skin"]
	var armour: Color = race["armour"]
	var cloth: Color = race["cloth"]
	var helm: String = look[0]
	var weapon: String = look[1]
	var extra: String = look[3]
	var build: Dictionary = BUILD.get(fid, BUILD[""])
	var style: String = build["style"]
	var by: int = oy + int(build["oy"])
	var hx: int = build["hx"]
	# R: body and weapons; F: anchored to the feet; H: the head (hunch shift).
	var R := func(x: int, y: int, w: int, h: int, c: Color) -> void: _r(img, x + ox, y + by, w, h, c)
	var F := func(x: int, y: int, w: int, h: int, c: Color) -> void: _r(img, x + ox, y + oy, w, h, c)
	var H := func(x: int, y: int, w: int, h: int, c: Color) -> void: _r(img, x + ox + hx, y + by, w, h, c)
	var eye := INK
	if fid == "darkelves":
		eye = Color(1.0, 0.25, 0.2)
	elif fid == "goblins":
		eye = Color(1.0, 0.85, 0.2)
	# Capes and long hair hang behind everything else.
	match style:
		"elf":
			R.call(4, 9, 2, 7 if not mounted else 4, cloth.darkened(0.25))
			R.call(4, 16 if not mounted else 13, 1, 1, cloth.darkened(0.25))
			if helm in ["none", "leafhelm"]:
				H.call(5, 4, 2, 6, ELF_HAIR)
		"darkelf":
			var cape_h := 9 if not mounted else 5
			R.call(3, 9, 3, cape_h, CAPE_DARK)
			R.call(3, 9 + cape_h, 1, 1, CAPE_DARK)
			R.call(5, 9 + cape_h, 1, 1, CAPE_DARK)
			R.call(3, 9, 1, cape_h, CAPE_DARK.lightened(0.12))
			if helm in ["none", "crown"]:
				H.call(5, 4, 2, 7, DARK_HAIR)
		"barbarian":
			if helm in ["none", "horned"]:
				H.call(5, 4, 2, 4, BARB_HAIR)
	# Shield on the far arm, drawn first so the body overlaps it.
	if weapon in ["sword", "axe"] and extra != "mask":
		if style == "barbarian":
			# A round painted shield.
			R.call(2, 10, 4, 5, team.darkened(0.3))
			R.call(3, 9, 2, 7, team.darkened(0.3))
			R.call(3, 12, 2, 1, METAL)
		elif style == "darkelf":
			# A narrow kite shield, pointed at the foot.
			R.call(3, 9, 3, 5, armour.lightened(0.1))
			R.call(4, 10, 1, 3, team)
			R.call(4, 14, 1, 1, armour.lightened(0.1))
		else:
			R.call(3, 9, 3, 6, team.darkened(0.35))
			R.call(4, 11, 1, 2, METAL)
	if weapon == "javelin":
		R.call(4, 7, 1, 8, WOOD)
		R.call(5, 6, 1, 8, WOOD)
	if weapon == "twinblade":
		R.call(4, 8, 1, 6, METAL)
	# Legs and boots, from the bottom of the body down to the feet.
	var body_top := 9
	var body_h := 6
	if style == "goblin":
		body_h = 4
	if mounted:
		body_h = 4
	if not mounted:
		var leg_top := body_top + by + body_h - oy
		var leg_h := 19 - leg_top
		match style:
			"goblin":
				# Short bowed green legs and big bare feet.
				F.call(6, leg_top, 1, leg_h - 1, skin.darkened(0.1))
				F.call(10, leg_top, 1, leg_h - 1, skin.darkened(0.1))
				F.call(5, 18, 3, 1, skin.darkened(0.3))
				F.call(9, 18, 3, 1, skin.darkened(0.3))
			"elf", "darkelf":
				var leg := cloth.darkened(0.45) if style == "elf" else armour.darkened(0.2)
				F.call(7, leg_top, 1, leg_h, leg)
				F.call(9, leg_top, 1, leg_h, leg)
				var boot := LEATHER if style == "elf" else INK
				F.call(7, 16, 1, 3, boot)
				F.call(9, 16, 1, 3, boot)
				F.call(10, 18, 1, 1, boot)
			"barbarian":
				var trousers := cloth.darkened(0.2)
				F.call(5, leg_top, 3, leg_h, trousers)
				F.call(9, leg_top, 3, leg_h, trousers)
				F.call(5, 17, 3, 2, FUR.darkened(0.2))
				F.call(9, 17, 3, 2, FUR.darkened(0.2))
			_:
				var trousers := cloth.darkened(0.45)
				F.call(6, leg_top, 2, leg_h, trousers)
				F.call(9, leg_top, 2, leg_h, trousers)
				F.call(6, 18, 2, 1, LEATHER.darkened(0.3))
				F.call(9, 18, 2, 1, LEATHER.darkened(0.3))
	# The body, and where the lord's colour goes.
	match style:
		"elf":
			R.call(6, 9, 5, body_h, cloth)
			R.call(7, 9, 3, body_h, team)
			R.call(7, 9, 3, 1, team.lightened(0.25))
			R.call(6, 9, 1, 2, GOLD)
			R.call(10, 9, 1, 2, GOLD)
			if not mounted:
				R.call(6, 13, 5, 1, GOLD.darkened(0.3))
		"darkelf":
			R.call(6, 9, 5, body_h, armour)
			R.call(7, 10, 3, body_h - 1, team.darkened(0.15))
			R.call(8, 10, 1, body_h - 1, armour.lightened(0.15))
			# Spiked pauldrons.
			R.call(5, 9, 2, 2, armour.lightened(0.2))
			R.call(10, 9, 2, 2, armour.lightened(0.2))
			R.call(5, 8, 1, 1, armour.lightened(0.35))
			R.call(11, 8, 1, 1, armour.lightened(0.35))
			if not mounted:
				R.call(6, 13, 5, 1, Color(0.55, 0.15, 0.45))
		"goblin":
			# Hunched, ragged leather; the lord's colour as a rag tunic.
			R.call(5, 9, 7, body_h, LEATHER.lightened(0.1))
			R.call(6, 10, 5, body_h - 1, team.darkened(0.1))
			R.call(5, 9, 7, 1, LEATHER)
			if not mounted:
				R.call(6, 9 + body_h, 1, 1, team.darkened(0.1))
				R.call(9, 9 + body_h, 1, 1, team.darkened(0.1))
		"barbarian":
			# Broad bare chest, fur over the shoulders, a kilt in the lord's colour.
			R.call(4, 9, 9, body_h, skin)
			R.call(6, 11, 1, 1, skin.darkened(0.15))
			R.call(9, 11, 1, 1, skin.darkened(0.15))
			R.call(4, 9, 9, 2, FUR)
			R.call(4, 11, 1, 1, FUR)
			R.call(7, 11, 1, 1, FUR)
			R.call(12, 11, 1, 1, FUR)
			if not mounted:
				R.call(4, 13, 9, 3, team)
				R.call(4, 13, 9, 1, LEATHER)
				R.call(5, 16, 1, 1, team.darkened(0.2))
				R.call(8, 16, 1, 1, team.darkened(0.2))
				R.call(11, 16, 1, 1, team.darkened(0.2))
			else:
				R.call(4, 12, 9, 1, team)
		_:
			R.call(5, 9, 7, body_h, team)
			R.call(5, 9, 7, 1, team.lightened(0.25))
			if helm != "none" or extra == "troll":
				R.call(5, 9, 2, 2, armour)
				R.call(10, 9, 2, 2, armour)
			if not mounted:
				R.call(5, 13, 7, 1, LEATHER)
	# Arm reaching to the weapon hand at (12, 12).
	var arm := skin if (helm == "none" or style in ["goblin", "barbarian"]) else armour
	R.call(11, 10, 2, 3, arm)
	R.call(12, 12, 1, 1, skin)
	# Head.
	H.call(6, 4, 5, 5, skin)
	H.call(9, 6, 1, 1, eye)
	match race["ears"]:
		"long":
			H.call(5, 3, 1, 3, skin)
			H.call(4, 2, 1, 1, skin)
		"huge":
			H.call(3, 5, 3, 2, skin)
			H.call(2, 4, 2, 1, skin)
			H.call(4, 6, 1, 1, skin.darkened(0.2))
	if style == "goblin":
		# Long hooked nose.
		H.call(11, 6, 1, 2, skin)
	if style == "darkelf":
		H.call(10, 7, 1, 1, skin.darkened(0.25))
	if extra == "beard":
		H.call(7, 8, 4, 2, BARB_HAIR if style == "barbarian" else Color(0.45, 0.28, 0.14))
		H.call(8, 10, 2, 1, BARB_HAIR if style == "barbarian" else Color(0.45, 0.28, 0.14))
	if extra == "grin":
		H.call(8, 8, 3, 1, Color(0.95, 0.92, 0.8))
		H.call(9, 8, 1, 1, INK)
	if extra == "mask":
		H.call(8, 7, 3, 1, INK)
	if extra == "glow":
		H.call(9, 6, 1, 1, Color(0.6, 1.0, 0.9))
	if style == "barbarian":
		# War paint across the eyes.
		H.call(8, 6, 1, 1, Color(0.25, 0.4, 0.75))
		H.call(10, 6, 1, 1, Color(0.25, 0.4, 0.75))
	# Helmets.
	match helm:
		"cap":
			H.call(6, 3, 5, 2, cloth.darkened(0.2))
		"kettle":
			H.call(6, 2, 5, 2, armour)
			H.call(5, 4, 7, 1, armour.darkened(0.15))
		"hood":
			var hood := cloth.darkened(0.3)
			if style == "darkelf":
				hood = Color(0.12, 0.10, 0.16)
			H.call(5, 3, 6, 2, hood)
			H.call(5, 5, 2, 4, hood)
			if style in ["elf", "darkelf"]:
				H.call(10, 2, 1, 2, hood)  # pointed hood
		"sallet":
			H.call(6, 3, 5, 2, armour)
			H.call(4, 4, 3, 1, armour)
		"greathelm":
			H.call(6, 3, 5, 6, armour)
			H.call(9, 6, 2, 1, INK)
		"leafhelm":
			H.call(6, 3, 5, 2, GOLD)
			H.call(4, 2, 3, 1, GOLD)
			H.call(9, 1, 2, 2, GOLD.lightened(0.2))
		"spiked":
			H.call(6, 3, 5, 2, armour)
			H.call(8, 1, 1, 2, armour.lightened(0.3))
			if style == "darkelf":
				H.call(6, 2, 1, 1, armour.lightened(0.3))
				H.call(10, 2, 1, 1, armour.lightened(0.3))
				H.call(5, 5, 1, 2, armour)
		"horned":
			H.call(6, 3, 5, 2, armour)
			H.call(4, 1, 2, 2, Color(0.92, 0.88, 0.76))
			H.call(11, 1, 2, 2, Color(0.92, 0.88, 0.76))
			H.call(4, 0, 1, 1, Color(0.92, 0.88, 0.76))
			H.call(12, 0, 1, 1, Color(0.92, 0.88, 0.76))
		"crown":
			H.call(6, 3, 5, 1, GOLD)
			H.call(6, 2, 1, 1, GOLD)
			H.call(8, 2, 1, 1, GOLD)
			H.call(10, 2, 1, 1, GOLD)
			if style == "darkelf":
				H.call(8, 1, 1, 1, Color(0.75, 0.45, 1.0))
		"none":
			var hair := Color(0.35, 0.22, 0.12)
			match style:
				"elf":
					hair = ELF_HAIR
				"darkelf":
					hair = DARK_HAIR
				"barbarian":
					hair = BARB_HAIR
				"goblin":
					hair = Color(0, 0, 0, 0)
			if hair.a > 0:
				H.call(6, 3, 5, 2, hair)
				H.call(5, 4, 1, 3, hair)
			if style == "barbarian":
				H.call(5, 2, 1, 1, hair)
				H.call(7, 2, 1, 1, hair)
				H.call(9, 2, 1, 1, hair)
			if style == "goblin":
				# Bald, warty scalp with a topknot.
				H.call(7, 3, 3, 1, skin.lightened(0.05))
				H.call(8, 1, 1, 2, INK.lightened(0.15))
	if extra == "plume":
		H.call(7, 0, 2, 3, team.lightened(0.2))
	# Weapons, held at the hand.
	match weapon:
		"pike":
			R.call(12, 0, 1, 18, WOOD)
			R.call(12, 0, 1, 2, METAL)
			if style == "goblin":
				R.call(11, 1, 1, 1, METAL)
				R.call(13, 2, 1, 1, METAL)
		"spear":
			R.call(13, 1, 1, 14, WOOD)
			R.call(13, 0, 1, 2, METAL)
			if style == "darkelf":
				R.call(14, 1, 1, 1, METAL)
		"halberd":
			R.call(12, 0, 1, 18, WOOD)
			R.call(12, 0, 1, 2, METAL)
			R.call(13, 2, 2, 3, METAL)
			if style == "darkelf":
				R.call(15, 1, 1, 2, METAL)  # barbed hook
				R.call(11, 3, 1, 1, METAL)
		"sword", "twinblade":
			if style == "darkelf":
				# Curved black-steel blade.
				R.call(12, 7, 1, 5, Color(0.55, 0.52, 0.62))
				R.call(13, 5, 1, 3, Color(0.55, 0.52, 0.62))
				R.call(11, 11, 3, 1, Color(0.55, 0.15, 0.45))
			elif style == "elf":
				# Long slender leaf blade.
				R.call(12, 4, 1, 8, METAL.lightened(0.1))
				R.call(11, 11, 3, 1, GOLD)
			else:
				R.call(12, 6, 1, 6, METAL)
				R.call(11, 11, 3, 1, GOLD)
		"club":
			R.call(12, 6, 2, 6, WOOD)
			R.call(12, 5, 2, 1, WOOD.darkened(0.3))
			if style == "goblin":
				R.call(14, 6, 1, 1, METAL)  # nail
		"axe":
			R.call(12, 5, 1, 8, WOOD)
			R.call(13, 5, 2, 3, METAL)
			if style == "barbarian":
				R.call(15, 5, 1, 4, METAL)
		"greataxe":
			R.call(12, 2, 1, 11, WOOD)
			R.call(13, 2, 3, 4, METAL)
			R.call(11, 3, 1, 2, METAL)
		"knife":
			R.call(12, 9, 1, 3, METAL)
			R.call(13, 9, 1, 1, METAL)
		"bow":
			var bow := WOOD
			if style == "elf":
				bow = GOLD.darkened(0.15)
			R.call(13, 7, 1, 9, bow)
			R.call(12, 6, 1, 1, bow)
			R.call(12, 16, 1, 1, bow)
			if style == "elf":
				R.call(13, 5, 1, 2, bow)  # tall longbow
				R.call(12, 4, 1, 1, bow)
			R.call(11, 7, 1, 9, Color(0.95, 0.92, 0.8, 0.6))
		"crossbow":
			R.call(11, 11, 5, 1, WOOD if style != "darkelf" else INK)
			R.call(15, 9, 1, 5, (WOOD if style != "darkelf" else INK).darkened(0.2))
			if style == "darkelf":
				R.call(14, 11, 2, 1, Color(0.75, 0.45, 1.0))  # hex bolt
		"javelin":
			R.call(12, 2, 1, 13, WOOD)
			R.call(12, 1, 1, 2, METAL)
		"staff":
			R.call(12, 2, 1, 16, WOOD if style != "darkelf" else INK)
			R.call(11, 0, 3, 3, Color(0.75, 0.45, 1.0))
		"lance":
			for i in 11:
				R.call(13 + i, 11 - i / 2, 1, 1, WOOD if i < 9 else METAL)


static func _mount(img: Image, kind: String, dy := 0) -> void:
	var M := func(x: int, y: int, w: int, h: int, c: Color) -> void: _r(img, x, y + dy, w, h, c)
	M.call(3, 21, 17, 1, SHADOW)
	match kind:
		"wolf":
			var c := Color(0.45, 0.44, 0.42)
			M.call(5, 13, 12, 4, c)
			M.call(6, 17, 2, 4, c.darkened(0.3))
			M.call(9, 17, 1, 4, c.darkened(0.3))
			M.call(14, 17, 2, 4, c.darkened(0.3))
			M.call(16, 17, 1, 4, c.darkened(0.3))
			M.call(16, 10, 6, 4, c)
			M.call(21, 12, 2, 1, c.darkened(0.4))
			M.call(17, 8, 1, 2, c)
			M.call(19, 8, 1, 2, c)
			M.call(20, 11, 1, 1, Color(1, 0.85, 0.2))
			M.call(2, 12, 3, 2, c)
		_:
			var c := Color(0.42, 0.27, 0.15)
			if kind == "stag":
				c = Color(0.66, 0.48, 0.28)
			elif kind == "nightmare":
				c = Color(0.12, 0.10, 0.14)
			M.call(5, 11, 12, 6, c)
			for lx in [6, 9, 13, 16]:
				M.call(lx, 17, 1 if lx % 2 else 2, 4, c.darkened(0.3))
			M.call(15, 7, 3, 6, c)
			M.call(17, 6, 5, 3, c)
			M.call(21, 7, 1, 2, c.darkened(0.3))
			M.call(16, 5, 1, 1, c)
			M.call(2, 11, 3, 6, c.darkened(0.25))
			if kind == "stag":
				M.call(17, 1, 1, 5, Color(0.9, 0.85, 0.7))
				M.call(19, 2, 1, 4, Color(0.9, 0.85, 0.7))
				M.call(16, 2, 4, 1, Color(0.9, 0.85, 0.7))
			elif kind == "nightmare":
				M.call(20, 7, 1, 1, Color(1, 0.2, 0.15))
				M.call(14, 5, 2, 3, Color(0.6, 0.25, 0.85))
			else:
				M.call(14, 6, 2, 3, c.darkened(0.5))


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
