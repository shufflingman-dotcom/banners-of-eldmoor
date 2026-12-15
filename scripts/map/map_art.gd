class_name MapArt
## Painted map art that drops in by file name (see the asset list doc and assets/map/README.txt).
##
## Sprites:  res://assets/map/sprites/<name>.png, with variants <name>_1.png, <name>_2.png ...
##           and optional race versions <name>_<race>_1.png (e.g. house_elves_1.png).
## Ground:   res://assets/map/ground/<name>.png (seamless tiles); if missing, the generated
##           tile in res://assets/map/ground_gen/ is used instead.
## A sprite's ground point is its bottom middle, 1/16 of its height above the bottom edge.

const SPRITES := "res://assets/map/sprites/"
const MAX_VARIANTS := 12
const FOOT_V := 15.0 / 16.0

const STAND_INS := {"ground_meadow": "ground_grass", "ground_marsh": "ground_forest"}

static var _cache := {}
## Village sprites packed onto shared pages (tools/art/build_sprite_atlas.py): drawn from one
## picture, a whole village goes to the graphics chip in a few draw calls instead of hundreds.
const ATLAS_DIR := "res://assets/map/atlas/"
static var _atlas := {}  # set name ("sprites", "terrain") -> {name: [page, x, y, w, h]}
static var _pages := {}  # set name -> Array of page textures


## A sprite by file name: its place on an atlas page if packed there, else its own file.
static func _sprite(name: String) -> Texture2D:
	var key := "s:" + name
	if not _cache.has(key):
		var t := packed("sprites", name)
		_cache[key] = t if t else _load(SPRITES + name + ".png")
	return _cache[key]


## A picture cut from the `set` atlas (tools/art/build_sprite_atlas.py), or null if not packed.
static func packed(set: String, name: String) -> Texture2D:
	var key := "a:%s:%s" % [set, name]
	if _cache.has(key):
		return _cache[key]
	if not _atlas.has(set):
		_read_atlas(set)
	var t: Texture2D = null
	var table: Dictionary = _atlas[set]
	if table.has(name):
		var e: Array = table[name]
		var at := AtlasTexture.new()
		at.atlas = _pages[set][int(e[0])]
		at.region = Rect2(e[1], e[2], e[3], e[4])
		t = at
	_cache[key] = t
	return t


static func _read_atlas(set: String) -> void:
	_atlas[set] = {}
	_pages[set] = []
	var f := FileAccess.open(ATLAS_DIR + ("atlas.json" if set == "sprites" else set + ".json"), FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return
	var n := 0
	for k in d:
		n = maxi(n, int(d[k][0]) + 1)
	var pages := []
	for i in n:
		# Pages are imported with mipmaps (project default), so no need to read them back.
		var path := ATLAS_DIR + "%s_%d.png" % [set, i]
		var page: Texture2D = load(path) if ResourceLoader.exists(path) else null
		if page == null:
			return  # a page is missing: use the single files
		pages.append(page)
	_pages[set] = pages
	_atlas[set] = d


static func _load(path: String) -> Texture2D:
	if not _cache.has(path):
		_cache[path] = _with_mipmaps(load(path)) if ResourceLoader.exists(path) else null
	return _cache[path]


## Painted art is drawn much smaller than it is painted, so it needs mipmaps to stay smooth.
static func _with_mipmaps(t: Texture2D) -> Texture2D:
	if t == null:
		return null
	var img := t.get_image()
	if img == null:
		return t
	if img.is_compressed():
		img.decompress()
	if img.has_mipmaps():
		return t  # imported with mipmaps already (the project default), nothing to rebuild
	if not _pot(img.get_width()) or not _pot(img.get_height()):
		return t  # iPhone draws nothing for mipmaps on sides that are not powers of two
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _pot(n: int) -> bool:
	return n > 0 and (n & (n - 1)) == 0


## All variants of a sprite, preferring the race's own versions.
static func variants(base: String, race := "") -> Array:
	var key := "v:%s:%s" % [base, race]
	if _cache.has(key):
		return _cache[key]
	var out := []
	if race != "":
		out = _numbered(base + "_" + race)
	if out.is_empty():
		out = _numbered(base)
	_cache[key] = out
	return out


static func _numbered(name: String) -> Array:
	var out := []
	var single := _sprite(name)
	if single:
		out.append(single)
	for i in range(1, MAX_VARIANTS + 1):
		var t := _sprite("%s_%d" % [name, i])
		if t:
			out.append(t)
		elif i > 1:
			break
	return out


## One variant picked steadily by `seed`, or null if none has been supplied.
static func pick(base: String, seed: int, race := "") -> Texture2D:
	var v := variants(base, race)
	if v.is_empty():
		return null
	return v[absi(seed) % v.size()]


static func has(base: String) -> bool:
	return not variants(base).is_empty()


## Draws a sprite standing on `foot`, scaled to `width` map units.
## `region` (in texture pixels) picks one frame of a sheet; empty = the whole texture.
static func draw(ci: CanvasItem, tex: Texture2D, foot: Vector2, width: float, flip := false, tint := Color.WHITE, region := Rect2()) -> void:
	var src := region if region.has_area() else Rect2(Vector2.ZERO, tex.get_size())
	var h := width * src.size.y / src.size.x
	var r := Rect2(foot - Vector2(width * 0.5, h * FOOT_V), Vector2(width, h))
	if flip:
		ci.draw_set_transform(Vector2(foot.x * 2.0, 0.0), 0.0, Vector2(-1, 1))
	ci.draw_texture_rect_region(tex, r, src, tint)
	if flip:
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## True if the race has its own painted version of a sprite (e.g. house_elves_1).
static func has_race(base: String, race: String) -> bool:
	return race != "" and not _numbered(base + "_" + race).is_empty()


## The field crops (wheat, crops, ploughed) and a plain white patch on one shared picture, so
## every field on screen, and its edge, can be drawn in one go. {"tex": Texture2D, name: Rect2}.
## Empty if a crop tile is missing.
static func field_sheet() -> Dictionary:
	if _cache.has("fieldsheet"):
		return _cache["fieldsheet"]
	var out := {}
	# Baked by tools/art/build_sprite_atlas.py (loads fast, with mipmaps); else built here.
	if packed("fields", "white"):
		out["tex"] = _pages["fields"][0]
		for n in _atlas["fields"]:
			var e: Array = _atlas["fields"][n]
			out[n] = Rect2(e[1], e[2], e[3], e[4])
		_cache["fieldsheet"] = out
		return out
	var names := ["ground_wheat", "ground_crops", "ground_ploughed"]
	var sheet := Image.create(1024, 1024, false, Image.FORMAT_RGBA8)
	sheet.fill(Color.WHITE)  # the bottom-right quarter stays white (field edges)
	for i in names.size():
		var t := ground(names[i])
		var img: Image = t.get_image() if t else null
		if img == null:
			_cache["fieldsheet"] = {}
			return {}
		img = img.duplicate()
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		img.convert(Image.FORMAT_RGBA8)
		if img.get_size() != Vector2i(512, 512):
			img.resize(512, 512)
		var at := Vector2i((i % 2) * 512, (i / 2) * 512)
		sheet.blit_rect(img, Rect2i(0, 0, 512, 512), at)
		out[names[i]] = Rect2(Vector2(at), Vector2(512, 512))
	out["white"] = Rect2(640, 640, 256, 256)
	sheet.generate_mipmaps()
	out["tex"] = ImageTexture.create_from_image(sheet)
	_cache["fieldsheet"] = out
	return out


## A seamless ground tile with mipmaps (Ollie's painted one if supplied, else the generated one).
static func ground(name: String) -> Texture2D:
	var key := "g:" + name
	if _cache.has(key):
		return _cache[key]
	var t := _load("res://assets/map/ground/%s.png" % name)
	# Until painted meadow/marsh arrive, painted grass/forest blend better than the generated stand-ins.
	if t == null and name in STAND_INS:
		t = _load("res://assets/map/ground/%s.png" % STAND_INS[name])
	if t == null:
		t = _load("res://assets/map/ground_gen/%s.png" % name)
	_cache[key] = t
	return t
