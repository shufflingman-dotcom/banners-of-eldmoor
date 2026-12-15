class_name HiResLayer
extends Node2D
## Ollie's painted world map at full size (4 px per map unit) for close zoom.
##
## The whole painting is 8192 x 5120, far too much for an iPhone to hold at once, so it ships
## cut into 32 pieces (assets/map/hd/hd_r<row>_c<col>.jpg, made by tools/art/build_world_art.py).
## Zoomed out, the map shows the 4096 px terrain_hd.jpg as before. Once the screen shows more
## than SHOW_PX pixels per map unit, the pieces on screen load (one per frame), draw with the
## same province shader, and the whole-map sprite underneath is hidden. Pieces that scroll
## away are dropped again, so only a handful are ever in memory.

const DIR := "res://assets/map/hd/"
const COLS := 8
const ROWS := 4
## Screen pixels per map unit above which the sharper pieces take over (terrain_hd has 2).
const SHOW_PX := 2.3
## Most pieces kept loaded (each 1024 x 1280: about 4-5 MB of graphics memory).
const MAX_LOADED := 12
## Map units round the screen whose pieces load ahead of time.
const PREFETCH := 120.0
## Seconds zoomed out before all pieces are let go.
const FORGET_S := 5.0

var view: MapView
var enabled := true
var _pieces: Array[Sprite2D] = []
var _mats: Array[ShaderMaterial] = []
var _loaded: Array[int] = []  # oldest first
var _away := 0.0
var active := false  # true while the pieces cover the screen


static func available() -> bool:
	return ResourceLoader.exists(DIR + "hd_r1_c1.jpg")


func setup(base_mat: ShaderMaterial) -> void:
	var cell := Game.map_size / Vector2(COLS, ROWS)
	for r in ROWS:
		for c in COLS:
			var s := Sprite2D.new()
			s.centered = false
			s.position = Vector2(c, r) * cell
			s.visible = false
			s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			s.set_meta("path", DIR + "hd_r%d_c%d.jpg" % [r + 1, c + 1])
			s.set_meta("rect", Rect2(s.position, cell))
			var m: ShaderMaterial = base_mat.duplicate() if base_mat else null
			if m:
				m.set_shader_parameter("uv_rect", Vector4(float(c) / COLS, float(r) / ROWS, 1.0 / COLS, 1.0 / ROWS))
				s.material = m
			_mats.append(m)
			add_child(s)
			_pieces.append(s)


func set_season(snow: float, tint: Vector3) -> void:
	for m in _mats:
		if m:
			m.set_shader_parameter("snow", snow)
			m.set_shader_parameter("season_tint", tint)


## The device could not run the province shader: draw the pieces plain, like the base map.
func drop_shader() -> void:
	for s in _pieces:
		s.material = null
	_mats.fill(null)


func disable() -> void:
	enabled = false
	for i in _loaded.duplicate():
		_unload(i)
	active = false


## Called every frame by MapView. Returns true when the whole-map sprite can be hidden.
func tick(delta: float, time_s: float) -> bool:
	if not enabled:
		return false
	var px := view.camera.zoom.x * view.get_viewport().get_final_transform().get_scale().x
	var want: Array[int] = []   # on screen
	var ahead: Array[int] = []  # just off screen: loaded early so panning rarely waits
	if px >= SHOW_PX:
		var vis := view.visible_map_rect().grow(8.0)
		var near := vis.grow(PREFETCH)
		for i in _pieces.size():
			var r: Rect2 = _pieces[i].get_meta("rect")
			if r.intersects(vis):
				want.append(i)
			elif r.intersects(near):
				ahead.append(i)
	if want.is_empty():
		for s in _pieces:
			s.visible = false
		active = false
		_away += delta
		if _away > FORGET_S and not _loaded.is_empty():
			for i in _loaded.duplicate():
				_unload(i)
		return false
	_away = 0.0
	var ready := true
	# A piece takes a moment to unpack: don't stall a glide or zoom with it, load once it settles.
	var loaded_one := view.is_easing()
	for i in want:
		if _pieces[i].texture == null:
			if loaded_one:
				ready = false
				continue
			if not _load(i):
				disable()
				return false
			loaded_one = true
	if not loaded_one:
		for i in ahead:
			if _pieces[i].texture == null and _loaded.size() < MAX_LOADED:
				if not _load(i):
					disable()
					return false
				break
	# Let go of the pieces that have been off screen longest.
	var k := 0
	while _loaded.size() > MAX_LOADED and k < _loaded.size():
		if not want.has(_loaded[k]) and not ahead.has(_loaded[k]):
			_unload(_loaded[k])
		else:
			k += 1
	for i in _pieces.size():
		var on := want.has(i) and _pieces[i].texture != null
		_pieces[i].visible = on
		if on and _mats[i]:
			_mats[i].set_shader_parameter("time_s", time_s)
			_mats[i].set_shader_parameter("zoom", view.camera.zoom.x)
			_mats[i].set_shader_parameter("mine_glow", view.realm_glow)
	active = ready
	return ready


func _load(i: int) -> bool:
	var tex: Texture2D = load(_pieces[i].get_meta("path"))
	if tex == null:
		return false
	_pieces[i].texture = tex
	_pieces[i].scale = (_pieces[i].get_meta("rect") as Rect2).size / tex.get_size()
	_loaded.append(i)
	return true


func _unload(i: int) -> void:
	_pieces[i].texture = null
	_pieces[i].visible = false
	_loaded.erase(i)


func loaded_count() -> int:
	return _loaded.size()
