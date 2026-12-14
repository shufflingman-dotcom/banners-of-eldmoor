class_name RaceArt
## Loads and caches each race's art: map banner, crest, sidebar panel and buttons.
## Textures are built from art_src/ by tools/art/build_art.py.

const EMBLEM_TO_FACTION := {"cross": "men", "leaf": "elves", "crescent": "darkelves", "skull": "goblins", "axe": "barbarians"}
const TRIM := {
	"men": Color("#2d4a80"), "elves": Color("#1f5a48"), "darkelves": Color("#5a3a66"),
	"goblins": Color("#4a5a20"), "barbarians": Color("#7a3a22"),
}
const SUBTITLE := {
	"men": "Kingdom of the West", "elves": "Sylvan Realm", "darkelves": "Dark Elf Dominion",
	"goblins": "Goblin Warcamp", "barbarians": "Barbarian Clanhold",
}
# Pole foot in the banner image (288 x 360), as a fraction of its size.
const BANNER_FOOT := Vector2(68.0 / 288.0, 338.0 / 360.0)
const BANNER_POLE_U := 0.27

static var _cache := {}


static func fid_for_emblem(em: String) -> String:
	return EMBLEM_TO_FACTION.get(em, "")


static func _tex(path: String) -> Texture2D:
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]


static func banner(fid: String) -> Texture2D:
	return _tex("res://assets/banners/%s.png" % fid)


## Painted wind-loop sprite sheet for a race, or {} if it has none (the waving strip banner is used then).
## Keys: tex, columns, rows, frames, fps, foot (fraction of a cell), aspect (cell w / h), cell (px).
static func anim(fid: String) -> Dictionary:
	var key := "anim:" + fid
	if _cache.has(key):
		return _cache[key]
	var d := {}
	if not _cache.has("anim_meta"):
		var f := FileAccess.open("res://assets/banners/anim/frames.json", FileAccess.READ)
		_cache["anim_meta"] = JSON.parse_string(f.get_as_text()) if f else {}
	var meta: Dictionary = _cache["anim_meta"]
	var tex := _tex("res://assets/banners/anim/%s.png" % fid)
	if meta.has(fid) and tex:
		d = (meta[fid] as Dictionary).duplicate()
		d["tex"] = tex
		d["foot"] = Vector2(d["foot"][0], d["foot"][1])
		d["cell"] = Vector2(tex.get_width() / float(d["columns"]), tex.get_height() / float(d["rows"]))
	_cache[key] = d
	return d


static func crest(fid: String) -> Texture2D:
	return _tex("res://assets/ui/%s/crest.png" % fid)


static func panel(fid: String) -> Texture2D:
	return _tex("res://assets/ui/%s/panel.png" % fid)


static func button_style(fid: String, state: String, end_turn := false) -> StyleBoxTexture:
	var key := "style:%s:%s:%s" % [fid, state, end_turn]
	if _cache.has(key):
		return _cache[key]
	var sb := StyleBoxTexture.new()
	sb.texture = _tex("res://assets/ui/%s/%s-%s.png" % [fid, "end-turn" if end_turn else "button", state])
	# 9-slice: keep the bevelled ends crisp, stretch the middle.
	sb.texture_margin_left = 44
	sb.texture_margin_right = 44
	sb.texture_margin_top = 24
	sb.texture_margin_bottom = 24
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	_cache[key] = sb
	return sb


static func serif(bold := true) -> Font:
	return _tex_font("res://assets/fonts/DejaVuSerif-Bold.ttf" if bold else "res://assets/fonts/DejaVuSerif.ttf")


static func _tex_font(path: String) -> Font:
	if not _cache.has(path):
		_cache[path] = load(path)
	return _cache[path]
