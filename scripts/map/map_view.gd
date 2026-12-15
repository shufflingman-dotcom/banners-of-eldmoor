class_name MapView
extends Node2D
## The world map: terrain sprite + province shader, markers, and a
## camera that pans with drag and zooms with wheel / pinch.

signal province_tapped(id: int)

const MIN_ZOOM := 0.3
const MAX_ZOOM := 12.0
const TAP_SLOP := 14.0
## Colour laid over villages, woods and hills standing in unexplored lands.
const FOG_TINT := Color(0.84, 0.86, 0.9, 0.62)

var sprite: Sprite2D
var camera: Camera2D
var overlay: MapOverlay
var detail: DetailLayer
var id_image: Image
var pal_image: Image
var pal_tex: ImageTexture
var marks_image: Image
var marks_tex: ImageTexture
var selected := -1
var targets: Array = []
var input_enabled := true
## How strongly your own lands glow: 0 normally (a steady gold edge), 1 during the
## start-of-game reveal (IntroReveal).
var realm_glow := 0.0
## False if this device could not run the province shader (seen on iPhone): the
## painted map then shows plain, and the HUD marks targets with buttons instead.
var shader_ok := true
signal shader_checked(ok: bool)

## How quickly the camera settles (per second). Higher is snappier, lower is floatier.
const ZOOM_EASE := 13.0
const GLIDE_EASE := 7.0
const FLING_FRICTION := 4.5

var _touches := {}  # index -> position
var _press_pos := Vector2.ZERO
var _dragged := false
var _time := 0.0
# Camera motion. Wheel and button zooms ease towards _zoom_goal while the map point under
# _zoom_anchor stays put; a released drag keeps sliding at _vel; focus_on glides to _glide_to.
var _zoom_goal := 0.6
var _zoom_seen := 0.6
var _zoom_anchor := Vector2.ZERO
var _anchor_world := Vector2.ZERO
var _vel := Vector2.ZERO  # screen px / s
var _glide_to := Vector2.INF
var _last_drag_ms := 0
var _mat: ShaderMaterial
## The season's look on the map: snow cover and a colour tint, by Game.season
## (spring, summer, autumn, winter). Eased over a second or two when the season turns.
const SEASON_LOOK := [
	[0.0, Vector3(1.0, 1.0, 1.0)],
	[0.0, Vector3(1.03, 1.02, 0.96)],
	[0.0, Vector3(1.07, 0.99, 0.86)],
	[0.7, Vector3(0.93, 0.97, 1.05)],
]
var season_snow := -1.0
var season_tint := Vector3.ONE


var _painted_hd := false
var _fog_setting := true
## Full-size pieces of the painting for close zoom (null without them).
var hires: HiResLayer
## Painted roads and bridges between the towns (null if not baked).
var roads: RoadLayer
## Ollie's painted mountains, hills and woods standing on the map.
var terrain_art: TerrainOverlay


func _ready() -> void:
	sprite = Sprite2D.new()
	# The painted HD map (2 px per map unit) when it has been built, else the original art.
	var hd := "res://assets/map/terrain_hd.jpg"
	_painted_hd = ResourceLoader.exists(hd)
	sprite.texture = load(hd) if _painted_hd else load("res://assets/map/terrain.png")
	sprite.scale = Game.map_size / sprite.texture.get_size()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.centered = false
	var mat := ShaderMaterial.new()
	_mat = mat
	mat.shader = load("res://shaders/map_painted.gdshader" if _painted_hd else "res://shaders/map.gdshader")
	var id_tex: Texture2D = load("res://assets/map/province_ids.png")
	id_image = id_tex.get_image()
	if id_image.is_compressed():
		id_image.decompress()
	mat.set_shader_parameter("id_map", id_tex)
	# Border, realm and coast distances baked by tools/mapgen/bake_field.py.
	mat.set_shader_parameter("near_map", load("res://assets/map/province_near.png"))
	mat.set_shader_parameter("field_map", load("res://assets/map/province_field.png"))
	mat.set_shader_parameter("noise_map", load("res://assets/map/noise.png"))
	# Mip level that averages about 12 map units of the painted map (used to keep its relief).
	if not _painted_hd:
		mat.set_shader_parameter("relief_lod", 3.6 + log(sprite.texture.get_width() / Game.map_size.x) / log(2.0))
	mat.set_shader_parameter("map_px", Game.map_size)
	pal_image = Image.create(256, 1, false, Image.FORMAT_RGBA8)
	pal_tex = ImageTexture.create_from_image(pal_image)
	marks_image = Image.create(256, 1, false, Image.FORMAT_RGBA8)
	marks_tex = ImageTexture.create_from_image(marks_image)
	mat.set_shader_parameter("owner_pal", pal_tex)
	mat.set_shader_parameter("marks", marks_tex)
	_setup_ground(mat)
	sprite.material = mat
	add_child(sprite)
	if _painted_hd and HiResLayer.available():
		hires = HiResLayer.new()
		hires.view = self
		hires.setup(mat)
		add_child(hires)
	if RoadLayer.available():
		roads = RoadLayer.new()
		roads.view = self
		add_child(roads)
	terrain_art = TerrainOverlay.new()
	terrain_art.view = self
	add_child(terrain_art)
	detail = DetailLayer.new()
	detail.view = self
	add_child(detail)
	overlay = MapOverlay.new()
	overlay.view = self
	overlay.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(overlay)
	camera = Camera2D.new()
	add_child(camera)
	camera.make_current()
	camera.zoom = Vector2.ONE * 0.6
	camera.position = Game.map_size / 2
	Perf.setup()
	refresh()
	if DisplayServer.get_name() != "headless":
		_probe_shader.call_deferred()


## Draws the map with its shader and without into a tiny off-screen picture and
## looks at it. If a browser cannot run the shader (or hold the big painting),
## the map would be blank, so fall back to what does draw.
func _probe_shader() -> void:
	var sub := SubViewport.new()
	sub.size = Vector2i(16, 8)
	sub.transparent_bg = true
	sub.disable_3d = true
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sub)
	for i in 2:
		var s := Sprite2D.new()
		s.texture = sprite.texture
		s.centered = false
		s.scale = Vector2(8.0, 8.0) / sprite.texture.get_size()
		s.position = Vector2(8.0 * i, 0.0)
		if i == 0:
			s.material = sprite.material
		sub.add_child(s)
	for k in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := sub.get_texture().get_image()
	sub.queue_free()
	if img == null or img.is_empty():
		return
	var shaded := img.get_pixel(4, 4).a > 0.5
	var plain := img.get_pixel(12, 4).a > 0.5
	print("Map check: shader %s, painting %s" % ["ok" if shaded else "FAILED", "ok" if plain else "FAILED"])
	if not plain and _painted_hd:
		# The 4096 px painting did not load: use the 2048 px map art instead.
		sprite.texture = load("res://assets/map/terrain.png")
		sprite.scale = Game.map_size / sprite.texture.get_size()
		if hires:
			hires.disable()
	if not shaded:
		shader_ok = false
		sprite.material = null
		if hires:
			hires.drop_shader()
	shader_checked.emit(shader_ok)


## True while the camera is gliding, easing its zoom or sliding after a flick (not while the
## player's own finger moves it). Heavy work such as loading map pieces waits for it.
func is_easing() -> bool:
	return _glide_to != Vector2.INF or _vel != Vector2.ZERO or absf(camera.zoom.x - _zoom_goal) > _zoom_goal * 0.01


## The part of the map on screen, in map units.
func visible_map_rect() -> Rect2:
	var size := get_viewport_rect().size / camera.zoom.x
	return Rect2(camera.position - size * 0.5, size)


## Map point -> position in the viewport (the same units the HUD uses).
func world_to_screen(world: Vector2) -> Vector2:
	return (world - camera.position) * camera.zoom.x + get_viewport_rect().size * 0.5


## Close-up ground tiles (painted ones from assets/map/ground/ win over the generated stand-ins).
func _setup_ground(mat: ShaderMaterial) -> void:
	var order := ["plains", "forest", "hills", "mountains", "marsh"]
	var tp := Image.create(256, 1, false, Image.FORMAT_RGBA8)
	for p in Game.provinces:
		tp.set_pixel(p["id"] + 1, 0, Color((order.find(p["terrain"]) + 1) / 8.0, 0, 0, 1))
	# Ollie's hand-painted world map shows at every zoom, so the tiles stay off (and unloaded).
	if _painted_hd:
		return  # map_painted.gdshader has no ground tiles at all
	mat.set_shader_parameter("terrain_pal", ImageTexture.create_from_image(tp))
	var all_there := true
	for pair in [["g_grass", "ground_grass"], ["g_meadow", "ground_meadow"], ["g_forest", "ground_forest"], ["g_hills", "ground_hills"],
			["g_rock", "ground_rock"], ["g_marsh", "ground_marsh"], ["g_sand", "ground_sand"]]:
		var t := MapArt.ground(pair[1])
		if t == null:
			all_there = false
		mat.set_shader_parameter(pair[0], t)
	mat.set_shader_parameter("has_ground", all_there)


func _process(delta: float) -> void:
	_time += delta
	if input_enabled:
		_keyboard_pan(delta)
	_move_camera(delta)
	var covered := hires != null and hires.tick(delta, _time)
	sprite.visible = not covered
	if not covered:
		_mat.set_shader_parameter("time_s", _time)
		_mat.set_shader_parameter("zoom", camera.zoom.x)
		_mat.set_shader_parameter("mine_glow", realm_glow)
	_ease_season(delta)
	detail.visible = Settings.map_details
	if Settings.map_fog != _fog_setting:
		_fog_setting = Settings.map_fog
		refresh()


func _ease_season(delta: float) -> void:
	var look: Array = SEASON_LOOK[clampi(Game.season, 0, 3)]
	var snow_goal: float = look[0] if Settings.map_seasons else 0.0
	var tint_goal: Vector3 = look[1] if Settings.map_seasons else Vector3.ONE
	if season_snow < 0.0:
		season_snow = snow_goal  # first frame: no fade
		season_tint = tint_goal
	elif is_equal_approx(season_snow, snow_goal) and season_tint.is_equal_approx(tint_goal):
		return
	else:
		var k := minf(1.0, delta * 1.5)
		season_snow = move_toward(season_snow, snow_goal, delta * 0.6)
		season_tint = season_tint.lerp(tint_goal, k)
		if season_tint.distance_to(tint_goal) < 0.002:
			season_tint = tint_goal
	_mat.set_shader_parameter("snow", season_snow)
	_mat.set_shader_parameter("season_tint", season_tint)
	if hires:
		hires.set_season(season_snow, season_tint)
	if roads:
		roads.set_season(season_snow, season_tint)
	# Villages, fields and painted terrain pieces sit on top of the shader: give them the
	# season's light too (a tint only; snow is the ground's).
	var lit := Color(season_tint.x, season_tint.y, season_tint.z).lerp(Color(0.9, 0.93, 1.0), season_snow * 0.5)
	detail.modulate = lit
	terrain_art.modulate = TerrainOverlay.TONE * lit


## Eases the camera: zoom towards its goal, glide to a focus point, slide after a flick.
func _move_camera(delta: float) -> void:
	var z := camera.zoom.x
	if not is_equal_approx(z, _zoom_seen):
		_zoom_goal = z  # something set the zoom directly (tests do)
	var centre := get_viewport_rect().size * 0.5
	if _glide_to != Vector2.INF:
		camera.position = camera.position.lerp(_glide_to, 1.0 - exp(-delta * GLIDE_EASE))
		if camera.position.distance_to(_glide_to) * z < 0.5:
			camera.position = _glide_to
			_glide_to = Vector2.INF
		_zoom_anchor = centre
		_anchor_world = camera.position
		_clamp_camera()
	elif _vel != Vector2.ZERO and _touches.is_empty() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		var step := _vel * delta / z
		camera.position -= step
		_anchor_world -= step
		_vel *= exp(-delta * FLING_FRICTION)
		if _vel.length() < 12.0:
			_vel = Vector2.ZERO
		var before := camera.position
		_clamp_camera()
		if before != camera.position:
			_vel = Vector2.ZERO
	if absf(_zoom_goal - z) > z * 0.0005:
		var nz := z * pow(_zoom_goal / z, 1.0 - exp(-delta * ZOOM_EASE))
		if absf(nz - _zoom_goal) < _zoom_goal * 0.002:
			nz = _zoom_goal
		_set_zoom(nz, _zoom_anchor, _anchor_world)
	_zoom_seen = camera.zoom.x


## Arrow keys / WASD scroll the map (speed from Settings).
func _keyboard_pan(delta: float) -> void:
	var dir := Input.get_vector("pan_left", "pan_right", "pan_up", "pan_down")
	if dir == Vector2.ZERO:
		return
	var step := dir * 900.0 * Settings.pan_speed * delta / camera.zoom.x
	_glide_to = Vector2.INF
	camera.position += step
	_anchor_world += step
	_clamp_camera()


func refresh() -> void:
	pal_image.fill(Color(0, 0, 0, 0))
	for p in Game.provinces:
		var o: int = p["owner"]
		if o >= 0:
			var c: Color = Game.lords[o]["color"]
			pal_image.set_pixel(p["id"] + 1, 0, Color(c.r, c.g, c.b, 1))
	pal_tex.update(pal_image)
	_update_fog()
	marks_image.fill(Color(0, 0, 0, 0))
	for pid in fogged:
		marks_image.set_pixel(pid + 1, 0, Color(0, 0, 1, 0))
	# Alpha marks the watching player's own lands (drawn with a gold edge).
	var me := Game.viewer() if Game.in_game else -1
	if me >= 0:
		for p in Game.provinces:
			if p["owner"] == me:
				var m := marks_image.get_pixel(p["id"] + 1, 0)
				marks_image.set_pixel(p["id"] + 1, 0, Color(m.r, m.g, m.b, 1))
	for t in targets:
		var m := marks_image.get_pixel(t + 1, 0)
		marks_image.set_pixel(t + 1, 0, Color(1, m.g, m.b, m.a))
	if selected >= 0:
		var m := marks_image.get_pixel(selected + 1, 0)
		marks_image.set_pixel(selected + 1, 0, Color(m.r, 1, m.b, m.a))
	marks_tex.update(marks_image)
	overlay.refresh()


## Provinces under the fog for the lord watching (province id -> true).
var fogged := {}
## Goes up each time the fog changes, so layers drawn on the map can follow it.
var fog_version := 0


func is_fogged(pid: int) -> bool:
	return fogged.has(pid)


## Lands the watching human lord has not explored yet lie under mist (drawing only).
func _update_fog() -> void:
	var now := {}
	var who := Game.viewer() if Settings.map_fog and Game.in_game else -1
	if who >= 0:
		Game.update_explored()
		for p in Game.provinces:
			if not Game.is_explored(who, p["id"]):
				now[p["id"]] = true
	if now != fogged:
		fogged = now
		fog_version += 1


var terrain_image: Image


## True where the painted map shows water (sea, lakes, rivers).
func is_water_art(world: Vector2) -> bool:
	if terrain_image == null:
		# Always the 1 px-per-unit art, whose water colours this test was tuned for.
		terrain_image = (load("res://assets/map/terrain.png") as Texture2D).get_image()
		if terrain_image.is_compressed():
			terrain_image.decompress()
	var x := clampi(int(world.x), 0, terrain_image.get_width() - 1)
	var y := clampi(int(world.y), 0, terrain_image.get_height() - 1)
	var c := terrain_image.get_pixel(x, y)
	return c.b > c.r + 0.12 and c.b > c.g + 0.02


func province_at(world: Vector2) -> int:
	var x := int(world.x)
	var y := int(world.y)
	if x < 0 or y < 0 or x >= id_image.get_width() or y >= id_image.get_height():
		return -1
	return int(round(id_image.get_pixel(x, y).r * 255.0)) - 1


## Zoom by a factor around the centre of the screen (used by the +/- buttons).
func zoom_step(factor: float) -> void:
	_zoom_at(factor, get_viewport_rect().size * 0.5)


## Glide to a province.
func focus_on(id: int) -> void:
	_glide_to = Game.provinces[id]["center"]
	_vel = Vector2.ZERO


## Glide and zoom so a province and all of `others` are on screen together
## (used when picking where to attack, so every target can be seen and tapped).
func frame_provinces(id: int, others: Array) -> void:
	var box := Rect2(Game.provinces[id]["center"], Vector2.ZERO)
	for o in others:
		box = box.expand(Game.provinces[o]["center"])
	box = box.grow(90.0)
	# Leave room for the HUD: the sidebar on the left, the bar along the top.
	var view := get_viewport_rect().size * Vector2(0.62, 0.7)
	_zoom_goal = clampf(minf(view.x / box.size.x, view.y / box.size.y), MIN_ZOOM, 3.0)
	# Centre them in the part of the screen to the right of the sidebar.
	# (and a little below the bar of instructions along the top).
	_glide_to = box.get_center() - get_viewport_rect().size * Vector2(0.14, 0.05) / _zoom_goal
	_vel = Vector2.ZERO


## Put the camera somewhere at once, with no easing.
func jump_to(pos: Vector2, zoom: float) -> void:
	_glide_to = Vector2.INF
	_vel = Vector2.ZERO
	_zoom_goal = clampf(zoom, MIN_ZOOM, MAX_ZOOM)
	_zoom_seen = _zoom_goal
	camera.zoom = Vector2(_zoom_goal, _zoom_goal)
	camera.position = pos


func _screen_to_world(screen: Vector2) -> Vector2:
	return camera.position + (screen - get_viewport_rect().size * 0.5) / camera.zoom.x


func _clamp_camera() -> void:
	var view := get_viewport_rect().size / camera.zoom
	var lo := view * 0.5 - Vector2(40, 40) / camera.zoom
	var hi := Game.map_size - view * 0.5 + Vector2(40, 40) / camera.zoom
	for axis in 2:
		if lo[axis] > hi[axis]:
			camera.position[axis] = Game.map_size[axis] * 0.5
		else:
			camera.position[axis] = clampf(camera.position[axis], lo[axis], hi[axis])


## Smooth zoom by `factor`, keeping the map point under `screen_pos` where it is (wheel, buttons).
func _zoom_at(factor: float, screen_pos: Vector2) -> void:
	_glide_to = Vector2.INF
	_vel = Vector2.ZERO
	_zoom_anchor = screen_pos
	_anchor_world = _screen_to_world(screen_pos)
	_zoom_goal = clampf(_zoom_goal * factor, MIN_ZOOM, MAX_ZOOM)


## Sets the zoom right now so that map point `world` sits under `screen_pos` (pinch follows fingers 1:1).
func _set_zoom(z: float, screen_pos: Vector2, world: Vector2) -> void:
	z = clampf(z, MIN_ZOOM, MAX_ZOOM)
	camera.zoom = Vector2(z, z)
	camera.position = world - (screen_pos - get_viewport_rect().size * 0.5) / z
	_zoom_seen = z
	_clamp_camera()


func _zoom_now(factor: float, screen_pos: Vector2, world: Vector2) -> void:
	_glide_to = Vector2.INF
	_set_zoom(camera.zoom.x * factor, screen_pos, world)
	_zoom_goal = camera.zoom.x


## Drag the map by a screen distance, remembering the speed for the slide after release.
func _pan_by(screen_delta: Vector2) -> void:
	_glide_to = Vector2.INF
	var step := screen_delta / camera.zoom.x
	camera.position -= step
	_anchor_world -= step
	_clamp_camera()
	var now := Time.get_ticks_msec()
	var dt := clampf((now - _last_drag_ms) / 1000.0, 0.004, 0.1)
	_vel = _vel.lerp(screen_delta / dt, 0.45)
	_last_drag_ms = now


func _press(pos: Vector2) -> void:
	_press_pos = pos
	_dragged = false
	_vel = Vector2.ZERO
	_last_drag_ms = Time.get_ticks_msec()


## Finger or button lifted: keep sliding only if the map was still moving at that moment.
func _release() -> void:
	if Time.get_ticks_msec() - _last_drag_ms > 70 or _vel.length() < 60.0:
		_vel = Vector2.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	# --- touch (iPhone / touchscreens)
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_press(event.position)
			elif _touches.size() == 2:
				_dragged = true
				_vel = Vector2.ZERO
		else:
			_touches.erase(event.index)
			if _touches.is_empty():
				if _dragged:
					_release()
				else:
					_tap(event.position)
			else:
				_vel = Vector2.ZERO  # one finger of a pinch lifted: no slide
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag:
		if _touches.size() >= 2:
			# Pinch: the map points under both fingers follow them, so it zooms and pans together.
			var was: Array = _touches.values()
			_touches[event.index] = event.position
			var pts: Array = _touches.values()
			var d0: float = was[0].distance_to(was[1])
			var d1: float = pts[0].distance_to(pts[1])
			if d0 > 1.0 and d1 > 1.0:
				_zoom_now(d1 / d0, (pts[0] + pts[1]) * 0.5, _screen_to_world((was[0] + was[1]) * 0.5))
		else:
			_touches[event.index] = event.position
			if event.position.distance_to(_press_pos) > TAP_SLOP:
				_dragged = true
			if _dragged:
				_pan_by(event.relative)
		get_viewport().set_input_as_handled()
		return
	# --- keyboard
	if event.is_action_pressed("zoom_in"):
		zoom_step(1.4)
		return
	if event.is_action_pressed("zoom_out"):
		zoom_step(1.0 / 1.4)
		return
	# --- mouse (desktop)
	if event is InputEventMouseButton:
		var wheel := 1.12 if not Settings.invert_zoom else 1.0 / 1.12
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom_at(wheel, event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom_at(1.0 / wheel, event.position)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press(event.position)
			elif _dragged:
				_release()
			else:
				_tap(event.position)
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		if event.position.distance_to(_press_pos) > TAP_SLOP:
			_dragged = true
		if _dragged:
			_pan_by(event.relative)
	elif event is InputEventMagnifyGesture:
		_zoom_now(event.factor, event.position, _screen_to_world(event.position))
	elif event is InputEventPanGesture:
		_pan_by(-event.delta * 12.0)
		_vel = Vector2.ZERO


func _tap(screen: Vector2) -> void:
	var id := province_at(_screen_to_world(screen))
	province_tapped.emit(id)
