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
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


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
	var single := _load(SPRITES + name + ".png")
	if single:
		out.append(single)
	for i in range(1, MAX_VARIANTS + 1):
		var t := _load(SPRITES + "%s_%d.png" % [name, i])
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
