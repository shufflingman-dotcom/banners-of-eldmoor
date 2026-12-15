class_name MapOverlay
extends Node2D
## Castles, army banners with troop counts, capitals, sea lanes and names.
##
## Every province has its own small marker whose drawing is cached by the engine and only
## redone when that province changes (new owner, castle, army). Banners and pennants wave in
## shaders, so nothing here runs per frame unless the camera zoom is changing.

const POLL_SECONDS := 0.2
const CASTLE_ART := ["", "castle_palisade", "castle_keep", "castle_citadel"]
# Painted castles keep at least this real width (map units) when zoomed right in, so they
# stay bigger than the village houses (7 units) around them.
const CASTLE_MIN_W := [0.0, 13.0, 16.0, 20.0]

var view: MapView
var _markers: Array = []      # Marker per province
var _counts: Array = []       # MapLabel per province (troop count)
var _names: Array = []        # MapLabel per province (name)
var _lanes: Lanes
var _zoom := -1.0
var _poll := 0.0
var _seen_at := Vector2.ZERO


func _ready() -> void:
	_lanes = Lanes.new()
	add_child(_lanes)
	# Drawing levels: the map and fields 0, village sprites 1 (DetailLayer.SPRITE_Z), castles and
	# banners 2, name tabs/outlines/letters 3-5, troop counts 6-8, heroes 10 (HeroOverlay).
	var marker_layer := Node2D.new()
	marker_layer.z_index = 2
	add_child(marker_layer)
	var label_layer := Node2D.new()
	add_child(label_layer)
	for p in Game.provinces:
		var m := Marker.new()
		m.position = p["center"]
		marker_layer.add_child(m)
		_markers.append(m)
		var cl := MapLabel.new()
		cl.boxed = true
		cl.tab_h = 1.9
		cl.min_w = 2.4
		cl.base_z = 6  # troop counts draw as their own batches above the names
		label_layer.add_child(cl)
		_counts.append(cl)
		var nl := MapLabel.new()
		nl.text = p["name"]
		nl.colour = Color(1, 0.97, 0.88)
		nl.tab = MapLabel.tab_for("")
		label_layer.add_child(nl)
		_names.append(nl)
	refresh()


func _process(delta: float) -> void:
	_poll += delta
	if _poll >= POLL_SECONDS:
		_sync()
	var zoom: float = view.camera.zoom.x
	if zoom != _zoom:
		_zoom = zoom
		_layout()
	elif view.camera.position.distance_to(_seen_at) * _zoom > 120.0:
		# Panned far enough that other names came on screen: sort them out again.
		_seen_at = view.camera.position
		_decluttered = -1.0
		for i in _names.size():
			_names[i].visible = _zoom > NAME_ZOOM
		_declutter()


## Call after the game state changes. (It is also checked a few times a second, so AI turns
## and battles show up without every caller remembering to ask.)
func refresh() -> void:
	_sync()
	if view and view.camera:
		_zoom = view.camera.zoom.x
		_decluttered = -1.0
		_layout()


func _sync() -> void:
	_poll = 0.0
	for i in Game.provinces.size():
		var p: Dictionary = Game.provinces[i]
		var o: int = p["owner"]
		var men := Battle.total(p["army"])
		var fid: String = Game.lords[o]["faction"] if o >= 0 else ""
		var col: Color = Game.lords[o]["color"] if o >= 0 else Color(0.55, 0.5, 0.45)
		var is_cap: bool = o >= 0 and Game.lords[o]["capital"] == p["id"]
		# Under the mist you can tell whose land it is, but not how many men stand there.
		var hidden: bool = view != null and view.is_fogged(p["id"])
		var sig := [o, p["castle"], men, p["moved"], is_cap, fid, col, hidden]
		var m: Marker = _markers[i]
		if m.sig == sig:
			continue
		m.sig = sig
		m.set_state(p["id"], p["castle"], col, fid, is_cap, men if o >= 0 else 0, p["moved"], o >= 0)
		m.set_zoom(_zoom if _zoom > 0.0 else 1.0)
		var cl: MapLabel = _counts[i]
		cl.text = "?" if hidden else UIKit.short_num(men)
		cl.colour = Color(1, 0.95, 0.8) if o >= 0 else Color(0.8, 0.8, 0.8)
		cl.tab = MapLabel.tab_for(fid)
		var nl: MapLabel = _names[i]
		var tab := MapLabel.tab_for(fid)
		if nl.tab != tab:
			nl.tab = tab
			nl.queue_redraw()
		# Which names give way when tabs would overlap: your lands, then capitals, then other lords'.
		nl.priority = (4 if o >= 0 and not Game.lords[o].get("ai", true) else 0) + (2 if is_cap else 0) + (1 if o >= 0 else 0)
		cl.has_text = men > 0
		cl.always = o >= 0
		cl.queue_redraw()
		_place_labels(i, _zoom if _zoom > 0.0 else 1.0)
		_decluttered = -1.0


## Markers keep a steady size on screen until you zoom well in, then grow with the map.
func _layout() -> void:
	var s := clampf(1.0 / _zoom, 0.32, 2.2)
	for i in _markers.size():
		_markers[i].scale = Vector2(s, s)
		_markers[i].set_zoom(_zoom)
		_place_labels(i, _zoom)
	_lanes.set_zoom(_zoom)
	_declutter()


func _place_labels(i: int, zoom: float) -> void:
	var s := clampf(1.0 / zoom, 0.32, 2.2)
	var c: Vector2 = Game.provinces[i]["center"]
	var cl: MapLabel = _counts[i]
	cl.visible = cl.has_text and (cl.always or zoom > 0.8)
	if cl.visible:
		cl.place(c + Vector2(0, 26 * s), minf(15.0 * s * zoom, 24.0), zoom)
	var nl: MapLabel = _names[i]
	nl.visible = zoom > NAME_ZOOM
	if nl.visible:
		# The name tab flies above the castle (painted castles stop shrinking when zoomed in).
		nl.place(c - Vector2(0, maxf(62.0 * s, 34.0)), minf(14.0 * s * zoom, 22.0), zoom)


## Names show from this zoom; where tabs would overlap, the less important one is hidden
## (the lettering never shrinks below a readable size).
const NAME_ZOOM := 0.75
var _decluttered := -1.0


func _declutter() -> void:
	if _zoom <= NAME_ZOOM:
		return
	if _decluttered > 0.0 and absf(_zoom - _decluttered) < _decluttered * 0.04:
		return
	_decluttered = _zoom
	var vis := view.visible_map_rect().grow(200.0 / _zoom)
	var taken: Array[Rect2] = []
	for cl in _counts:
		if cl.visible and vis.has_point(cl.position):
			taken.append(cl.map_rect())
	var order: Array = []
	for nl in _names:
		if vis.has_point(nl.position):
			order.append(nl)
		else:
			nl.visible = false
	order.sort_custom(func(a, b): return a.priority > b.priority)
	for nl in order:
		var r: Rect2 = nl.map_rect().grow(2.0 / _zoom)
		var free := true
		for t in taken:
			if t.intersects(r):
				free = false
				break
		nl.visible = free
		if free:
			taken.append(r)


# ------------------------------------------------------------ sea lanes

class Lanes extends Node2D:
	var _drawn_zoom := -1.0
	var _z := 1.0

	func set_zoom(z: float) -> void:
		_z = z
		# Line width follows the zoom; redraw only when it has drifted enough to notice.
		if _drawn_zoom < 0.0 or absf(z - _drawn_zoom) > _drawn_zoom * 0.06:
			queue_redraw()

	func _draw() -> void:
		_drawn_zoom = _z
		var inv := 1.0 / _z
		for lane in Game.sea_lanes:
			var a: Vector2 = Game.provinces[lane[0]]["center"]
			var b: Vector2 = Game.provinces[lane[1]]["center"]
			draw_dashed_line(a, b, Color(0.95, 0.9, 0.7, 0.8), 3.0 * inv, 14.0 * inv)


# ------------------------------------------------------------ text

## Text kept crisp at any zoom: drawn at a whole-pixel font size and scaled to the exact size wanted.
## With a tab (Ollie's painted banner labels, assets/ui/map/label_<race>.png) the text sits in
## ivory on the banner, which stretches in the middle to fit the name; otherwise it is outlined text
## (or, for troop counts, a dark box). Centred on its position.
class MapLabel extends Node2D:
	const TAB_DIR := "res://assets/ui/map/label_%s.png"
	## The painted tab's swallowtail ends, as a share of its height (55 of 88 px).
	const CAP := 0.625
	## Transparent rows between tabs on the shared picture (keeps the small mipmaps apart).
	const TAB_GAP := 16
	static var _tabs := {}
	static var _font: Font
	var text := ""
	var colour := Color.WHITE
	var boxed := false
	var tab: Texture2D
	var tab_h := 2.15   # tab height in font sizes
	var min_w := 4.4    # least tab width in tab heights (154 x 35 px for a name)
	var has_text := true
	var always := true
	var priority := 0
	var _fs := 0

	## A race's name tab (neutral for "" or a race without one). Null if the art is missing.
	## All tabs are cut from one shared picture, so a screenful of them is one draw call.
	static func tab_for(fid: String) -> Texture2D:
		if _tabs.is_empty():
			_build_tabs()
		var key := fid if fid != "" else "neutral"
		if _tabs.has(key):
			return _tabs[key]
		return _tabs.get("neutral")

	static func _build_tabs() -> void:
		var imgs := {}
		var w := 0
		var h := 0
		for key in ["neutral"] + Array(Data.FACTION_ORDER):
			var path := TAB_DIR % key
			if not ResourceLoader.exists(path):
				continue
			var img: Image = (load(path) as Texture2D).get_image()
			if img.is_compressed():
				img.decompress()
			img.clear_mipmaps()
			img.convert(Image.FORMAT_RGBA8)
			imgs[key] = img
			w = maxi(w, img.get_width())
			h += img.get_height() + TAB_GAP
		if imgs.is_empty():
			_tabs["neutral"] = null
			return
		var sheet := Image.create(w, h, false, Image.FORMAT_RGBA8)
		var y := 0
		var places := {}
		for key in imgs:
			var img: Image = imgs[key]
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(0, y))
			places[key] = Rect2(0, y, img.get_width(), img.get_height())
			y += img.get_height() + TAB_GAP
		sheet.generate_mipmaps()
		var tex := ImageTexture.create_from_image(sheet)
		for key in places:
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = places[key]
			_tabs[key] = at

	static func font() -> Font:
		if _font == null:
			_font = load("res://assets/fonts/Gelasio.ttf") if ResourceLoader.exists("res://assets/fonts/Gelasio.ttf") else ThemeDB.fallback_font
		return _font

	func place(at: Vector2, screen_px: float, zoom: float) -> void:
		position = at
		var fs := maxi(8, int(ceil(screen_px)))
		if fs != _fs:
			_fs = fs
			queue_redraw()
		var k := maxf(screen_px, 8.0) / (fs * zoom)
		scale = Vector2(k, k)

	## What it covers on the map, for keeping names apart.
	func map_rect() -> Rect2:
		var sz := _box(maxi(_fs, 8)) * scale.x
		return Rect2(position - sz * 0.5, sz)

	func _box(fs: int) -> Vector2:
		var sz := font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		if tab == null:
			return sz + Vector2(10, 4)
		var h := fs * tab_h
		return Vector2(maxf(sz.x + 2.0 * h * CAP * 0.8, h * min_w), h)

	## The letters are drawn by two child nodes a level or two above the label (outline, then
	## fill), so all the tabs on screen go first in one batch, then all outlines, then all
	## letters, instead of switching pictures three times per label.
	var _outline: LabelInk
	var _fill: LabelInk
	## Drawing level of the tab; the outline and letters are one and two above it.
	var base_z := 3

	func _ready() -> void:
		z_index = base_z
		_outline = LabelInk.new()
		_outline.outline = true
		_outline.z_index = 1
		add_child(_outline)
		_fill = LabelInk.new()
		_fill.z_index = 2
		add_child(_fill)

	func _draw() -> void:
		if _outline:
			_outline.queue_redraw()
			_fill.queue_redraw()
		if _fs <= 0 or text == "":
			return
		var f := font()
		var sz := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs)
		var tp := Vector2(-sz.x / 2, (f.get_ascent(_fs) - f.get_descent(_fs)) * 0.5)
		if tab:
			var box := _box(_fs)
			var o := -box * 0.5
			var cap := box.y * CAP
			var tw := float(tab.get_width())
			var th := float(tab.get_height())
			var ct := th * CAP
			draw_texture_rect_region(tab, Rect2(o, Vector2(cap, box.y)), Rect2(0, 0, ct, th))
			draw_texture_rect_region(tab, Rect2(o + Vector2(cap, 0), Vector2(box.x - 2.0 * cap, box.y)), Rect2(ct, 0, tw - 2.0 * ct, th))
			draw_texture_rect_region(tab, Rect2(o + Vector2(box.x - cap, 0), Vector2(cap, box.y)), Rect2(tw - ct, 0, ct, th))
		elif boxed:
			draw_rect(Rect2(tp + Vector2(-5, -sz.y + 4), sz + Vector2(10, 2)), Color(0.1, 0.07, 0.05, 0.72))

	## Outline (outline = true) or fill of the letters, drawn on `ci`.
	func draw_text_on(ci: CanvasItem, outline: bool) -> void:
		if _fs <= 0 or text == "":
			return
		var f := font()
		var sz := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs)
		# Baseline that puts the letters in the middle.
		var tp := Vector2(-sz.x / 2, (f.get_ascent(_fs) - f.get_descent(_fs)) * 0.5)
		if tab:
			var ink := Color(1.0, 0.965, 0.867) if colour.v > 0.85 else colour
			if outline:
				ci.draw_string_outline(f, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs, maxi(2, _fs / 7), Color(0.1, 0.06, 0.03, 0.9))
			else:
				ci.draw_string(f, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs, ink)
			return
		if outline:
			if not boxed:
				ci.draw_string_outline(f, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs, maxi(3, _fs / 5), Color(0, 0, 0, 0.7))
		else:
			ci.draw_string(f, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs, colour)


## The letters of a MapLabel (its outline or its fill), drawn a level above the tabs.
class LabelInk extends Node2D:
	var outline := false

	func _draw() -> void:
		(get_parent() as MapLabel).draw_text_on(self, outline)


# ------------------------------------------------------------ pennants and banners

## A little flag waved by shaders/pennant.gdshader. Its top-left corner is the node's origin.
class Pennant extends Node2D:
	static var _mat: ShaderMaterial
	static var _white: ImageTexture
	var colour := Color.WHITE
	var size := Vector2(13, 6)
	var phase := 0

	func _init() -> void:
		if _mat == null:
			_mat = ShaderMaterial.new()
			_mat.shader = load("res://shaders/pennant.gdshader")
			var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
			img.fill(Color.WHITE)
			_white = ImageTexture.create_from_image(img)
		material = _mat

	func setup(c: Color, sz: Vector2, ph: int) -> void:
		if c == colour and sz == size and ph == phase:
			return
		colour = c
		size = sz
		phase = ph
		queue_redraw()

	func _draw() -> void:
		# 2.2 flags tall so the wave has room; the whole-number part of UV.x is the phase.
		draw_texture_rect_region(_white, Rect2(0, -0.6 * size.y, size.x, 2.2 * size.y), Rect2(phase % 16, 0, 1, 1), colour)


## A race's painted banner on its pole, animated by a shader.
class BannerSprite extends Node2D:
	const PHASES := 4
	static var _mats := {}
	var _tex: Texture2D
	var _rect := Rect2()

	static func _material(fid: String, ph: int) -> ShaderMaterial:
		var key := "%s:%d" % [fid, ph]
		if _mats.has(key):
			return _mats[key]
		var m := ShaderMaterial.new()
		var sheet := RaceArt.anim(fid)
		if sheet.is_empty():
			m.shader = load("res://shaders/banner_still.gdshader")
			m.set_shader_parameter("pole_u", RaceArt.BANNER_POLE_U)
			m.set_shader_parameter("phase", ph * 1.7)
		else:
			m.shader = load("res://shaders/banner_sheet.gdshader")
			m.set_shader_parameter("columns", float(sheet["columns"]))
			m.set_shader_parameter("rows", float(sheet["rows"]))
			m.set_shader_parameter("frames", float(sheet["frames"]))
			m.set_shader_parameter("fps", float(sheet["fps"]))
			m.set_shader_parameter("phase", ph * float(sheet["frames"]) / PHASES)
		_mats[key] = m
		return m

	func setup(fid: String, ph: int, tex: Texture2D, r: Rect2) -> void:
		material = _material(fid, ph % PHASES)
		if tex != _tex or r != _rect:
			_tex = tex
			_rect = r
			queue_redraw()

	func _draw() -> void:
		if _tex:
			draw_texture_rect(_tex, _rect, false)


# ------------------------------------------------------------ province marker

## One province's castle, crown and army banner. Drawn at size 1 and scaled by the overlay.
class Marker extends Node2D:
	var sig: Array = []
	var _id := 0
	var _level := 0
	var _col := Color.WHITE
	var _race := ""
	var _cap := false
	var _owned := false
	var _men := 0
	var _moved := false
	var _s := 1.0
	var _castle_w := 0.0
	var _ruin: Sprite2D
	var _castle_flag: Pennant
	var _banner: BannerSprite
	var _streamer: Pennant

	func set_state(id: int, level: int, col: Color, fid: String, is_cap: bool, men: int, moved: bool, owned: bool) -> void:
		_id = id
		_level = level
		_col = col
		_race = fid
		_cap = is_cap
		_owned = owned
		_men = men
		_moved = moved
		_castle_w = _castle_width(_level)
		queue_redraw()
		_set_castle_flag()
		_set_banner(fid, men, moved)
		_set_ruin()

	## Castle width in the marker's own units (the marker is scaled by _s on the map).
	func _castle_width(level: int) -> float:
		if level <= 0:
			return 0.0
		var w := (18 + level * 6) * 1.45
		if MapArt.pick(MapOverlay.CASTLE_ART[level], 0) != null:
			w = maxf(w, MapOverlay.CASTLE_MIN_W[level] / _s)
		return w

	## Called when the zoom changes: painted castles stop shrinking once zoomed right in,
	## the banner steps aside for them, and ruins fade in.
	func set_zoom(zoom: float) -> void:
		_s = clampf(1.0 / zoom, 0.32, 2.2)
		var w := _castle_width(_level)
		if absf(w - _castle_w) > 0.01:
			_castle_w = w
			queue_redraw()
			_set_banner(_race, _men, _moved)
		elif _banner and _banner.visible and _s < 0.5:
			_set_banner(_race, _men, _moved)
		if _ruin:
			_ruin.visible = zoom > 1.2
			_ruin.modulate.a = clampf((zoom - 1.2) / 0.5, 0.0, 1.0)
			var rw := _castle_width(1)
			_ruin.scale = Vector2.ONE * (rw / _ruin.texture.get_width())

	## Some unclaimed lands keep the ruin of an old stronghold.
	func _set_ruin() -> void:
		var tex: Texture2D = MapArt.pick("castle_ruin", _id) if (_level <= 0 and not _owned and _id % 3 == 0) else null
		if tex == null:
			if _ruin:
				_ruin.queue_free()
				_ruin = null
			return
		if _ruin == null:
			_ruin = Sprite2D.new()
			_ruin.centered = false
			add_child(_ruin)
			move_child(_ruin, 0)
		_ruin.texture = tex
		# Stands on (0, -4): bottom middle of the art, 1/16 of its height above the bottom edge.
		_ruin.offset = Vector2(-tex.get_width() * 0.5, -tex.get_height() * MapArt.FOOT_V)
		_ruin.position = Vector2(0, -4)

	func _painted_castle() -> Texture2D:
		return MapArt.pick(MapOverlay.CASTLE_ART[_level], _id, _race) if _level > 0 else null

	func _set_castle_flag() -> void:
		var want := _level > 0 and _painted_castle() == null
		if not want:
			if _castle_flag:
				_castle_flag.visible = false
			return
		if _castle_flag == null:
			_castle_flag = Pennant.new()
			add_child(_castle_flag)
		_castle_flag.visible = true
		_castle_flag.position = _flag_top() + Vector2(0, -12)
		_castle_flag.setup(_col, Vector2(13, 6), _id)

	func _set_banner(fid: String, men: int, moved: bool) -> void:
		if men <= 0 or fid == "":
			if _banner:
				_banner.visible = false
				_streamer.visible = false
			return
		if _banner == null:
			_banner = BannerSprite.new()
			add_child(_banner)
			_streamer = Pennant.new()
			add_child(_streamer)
		# Bigger armies carry bigger standards.
		var big := clampf(0.9 + men / (400.0 * Data.SCALE), 0.9, 1.35)
		var height := 52.0 * big
		var foot := Vector2(maxf(26.0, _castle_w * 0.5 + 2.0 / _s), 4)
		var sheet := RaceArt.anim(fid)
		var tex: Texture2D
		var w: float
		var o: Vector2
		var knot: Vector2
		var ssz: Vector2
		if not sheet.is_empty():
			tex = sheet["tex"]
			w = height * sheet["aspect"]
			var f: Vector2 = sheet["foot"]
			o = foot - Vector2(f.x * w, f.y * height)
			knot = o + Vector2(f.x * w + w * 0.03, height * 0.17)
			ssz = Vector2(w * 0.4, height * 0.05)
		else:
			tex = RaceArt.banner(fid)
			w = height * 0.8
			o = foot - Vector2(RaceArt.BANNER_FOOT.x * w, RaceArt.BANNER_FOOT.y * height)
			knot = o + Vector2(RaceArt.BANNER_FOOT.x * w + w * 0.02, height * 0.16)
			ssz = Vector2(w * 0.42, height * 0.055)
		_banner.visible = tex != null
		_streamer.visible = tex != null
		if tex == null:
			return
		_banner.setup(fid, _id, tex, Rect2(o, Vector2(w, height)))
		# Armies that have already marched this turn are greyed.
		_banner.modulate = Color(0.62, 0.62, 0.66) if moved else Color.WHITE
		_streamer.position = knot
		_streamer.setup(_col.darkened(0.35) if moved else _col, ssz, _id + 5)

	func _castle_size() -> Vector2:
		return Vector2(18 + _level * 6, 11 + _level * 4)

	## Where the pennant pole stands on the drawn castle.
	func _flag_top() -> Vector2:
		var c := Vector2(0, -6)
		var sz := _castle_size()
		if _level >= 3:
			return c + Vector2(0, -sz.y - 16.0 - 11.0)
		return c + Vector2(0, -sz.y - 4.0)

	func _draw() -> void:
		Tri.begin(self)
		if _level > 0:
			_draw_castle(Vector2(0, -6))
		if _cap:
			_draw_crown(Vector2(0, -42))
		Tri.end()

	func _draw_castle(c: Vector2) -> void:
		var painted := _painted_castle()
		if painted:
			Tri.flush()
			MapArt.draw(self, painted, c + Vector2(0, 2), _castle_w)
			return
		var ink := Color(0.16, 0.11, 0.07)
		var stone := Color(0.86, 0.83, 0.76) if _level >= 2 else Color(0.62, 0.44, 0.26)
		var dark := stone.darkened(0.3)
		var roof := _col.darkened(0.25)
		var sz := _castle_size()
		var w := sz.x
		var h := sz.y
		# Ground shadow.
		Tri.oval(self, c + Vector2(3, 1), Vector2(w * 0.75, 5), Color(0, 0, 0, 0.3), 16)
		# Curtain wall: lit front, shaded side, crenellations.
		var base := Rect2(c + Vector2(-w / 2, -h), Vector2(w, h))
		Tri.rect(self, base, stone)
		Tri.rect(self, Rect2(base.position + Vector2(w * 0.62, 0), Vector2(w * 0.38, h)), dark)
		var merlon := 3.0
		var x := -w / 2
		while x < w / 2 - merlon * 0.5:
			Tri.rect(self, Rect2(c + Vector2(x, -h - merlon), Vector2(merlon, merlon)), stone if x < w * 0.12 else dark)
			x += merlon * 2
		Tri.frame(self, base, ink, 1.2)
		# Gate.
		Tri.rect(self, Rect2(c + Vector2(-3, -7), Vector2(6, 7)), ink)
		Tri.disc(self, c + Vector2(0, -7), 3, ink)
		# Towers with conical roofs in the owner's colour.
		var tw := 6.0 + _level
		var th := h + 8.0
		for tx in [-w / 2 - tw / 2, w / 2 - tw / 2]:
			var tr := Rect2(c + Vector2(tx, -th), Vector2(tw, th))
			Tri.rect(self, tr, stone if tx < 0 else dark)
			Tri.frame(self, tr, ink, 1.2)
			Tri.rect(self, Rect2(tr.position + Vector2(tw * 0.35, th * 0.25), Vector2(tw * 0.3, 3)), ink)
			if _level >= 2:
				var tip := tr.position + Vector2(tw / 2, -tw * 1.1)
				var cone := PackedVector2Array([tr.position + Vector2(-1, 0), tip, tr.position + Vector2(tw + 1, 0)])
				Tri.poly(self, cone, roof)
				Tri.polyline(self, cone, ink, 1.0)
		if _level >= 3:
			# Central keep.
			var kw := 11.0
			var kh := 16.0
			var keep := Rect2(c + Vector2(-kw / 2, -h - kh), Vector2(kw, kh))
			Tri.rect(self, keep, stone)
			Tri.rect(self, Rect2(keep.position + Vector2(kw * 0.55, 0), Vector2(kw * 0.45, kh)), dark)
			Tri.frame(self, keep, ink, 1.2)
			var tip := keep.position + Vector2(kw / 2, -kw)
			Tri.poly(self, PackedVector2Array([keep.position + Vector2(-1.5, 0), tip, keep.position + Vector2(kw + 1.5, 0)]), roof)
		# Pennant pole and finial; the pennant itself is a child node.
		var top := _flag_top() + Vector2(0, -12)
		Tri.line(self, top + Vector2(0, -1.5), top + Vector2(0, 14.4), Color(0.28, 0.17, 0.08), 1.5)
		Tri.disc(self, top + Vector2(0, -1.5), 1.2, Color(0.95, 0.8, 0.35), 8)

	func _draw_crown(c: Vector2) -> void:
		var gold := Color(1, 0.82, 0.2)
		var ink := Color(0.35, 0.2, 0.05)
		var pts := PackedVector2Array([
			c + Vector2(-9, 5), c + Vector2(-9, -4), c + Vector2(-4.5, 1), c + Vector2(0, -6),
			c + Vector2(4.5, 1), c + Vector2(9, -4), c + Vector2(9, 5)])
		# Band plus three points (the outline is not convex, so it is built from pieces).
		Tri.poly(self, PackedVector2Array([pts[0], pts[2], pts[4], pts[6]]), gold)
		Tri.tri(self, pts[0], pts[1], pts[2], gold)
		Tri.tri(self, pts[2], pts[3], pts[4], gold)
		Tri.tri(self, pts[4], pts[5], pts[6], gold)
		pts.append(pts[0])
		Tri.polyline(self, pts, ink, 1.2)
