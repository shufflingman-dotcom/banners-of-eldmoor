class_name MapView
extends Node2D
## The world map: terrain sprite + province shader, markers, and a
## camera that pans with drag and zooms with wheel / pinch.

signal province_tapped(id: int)

const MIN_ZOOM := 0.3
const MAX_ZOOM := 12.0
const TAP_SLOP := 14.0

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

var _touches := {}  # index -> position
var _press_pos := Vector2.ZERO
var _dragged := false
var _pinch_dist := 0.0
var _time := 0.0


func _ready() -> void:
	sprite = Sprite2D.new()
	# The painted HD map (2 px per map unit) when it has been built, else the original art.
	var hd := "res://assets/map/terrain_hd.jpg"
	sprite.texture = load(hd) if ResourceLoader.exists(hd) else load("res://assets/map/terrain.png")
	sprite.scale = Game.map_size / sprite.texture.get_size()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.centered = false
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/map.gdshader")
	var id_tex: Texture2D = load("res://assets/map/province_ids.png")
	id_image = id_tex.get_image()
	if id_image.is_compressed():
		id_image.decompress()
	mat.set_shader_parameter("id_map", id_tex)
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
	refresh()


## Close-up ground tiles (painted ones from assets/map/ground/ win over the generated stand-ins).
func _setup_ground(mat: ShaderMaterial) -> void:
	var order := ["plains", "forest", "hills", "mountains", "marsh"]
	var tp := Image.create(256, 1, false, Image.FORMAT_RGBA8)
	for p in Game.provinces:
		tp.set_pixel(p["id"] + 1, 0, Color((order.find(p["terrain"]) + 1) / 8.0, 0, 0, 1))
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
	var mat := sprite.material as ShaderMaterial
	mat.set_shader_parameter("time_s", _time)
	mat.set_shader_parameter("zoom", camera.zoom.x)
	detail.visible = Settings.map_details
	if input_enabled:
		_keyboard_pan(delta)


## Arrow keys / WASD scroll the map (speed from Settings).
func _keyboard_pan(delta: float) -> void:
	var dir := Input.get_vector("pan_left", "pan_right", "pan_up", "pan_down")
	if dir == Vector2.ZERO:
		return
	camera.position += dir * 900.0 * Settings.pan_speed * delta / camera.zoom.x
	_clamp_camera()


func refresh() -> void:
	pal_image.fill(Color(0, 0, 0, 0))
	for p in Game.provinces:
		var o: int = p["owner"]
		if o >= 0:
			var c: Color = Game.lords[o]["color"]
			pal_image.set_pixel(p["id"] + 1, 0, Color(c.r, c.g, c.b, 1))
	pal_tex.update(pal_image)
	marks_image.fill(Color(0, 0, 0, 0))
	for t in targets:
		marks_image.set_pixel(t + 1, 0, Color(1, 0, 0, 1))
	if selected >= 0:
		var m := marks_image.get_pixel(selected + 1, 0)
		marks_image.set_pixel(selected + 1, 0, Color(m.r, 1, 0, 1))
	marks_tex.update(marks_image)
	overlay.queue_redraw()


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
	var c := get_viewport_rect().size * 0.5
	var start := camera.zoom.x
	var end := clampf(start * factor, MIN_ZOOM, MAX_ZOOM)
	var tw := create_tween()
	tw.tween_method(func(z: float): _zoom_at(z / camera.zoom.x, c), start, end, 0.25).set_trans(Tween.TRANS_SINE)


func focus_on(id: int) -> void:
	var tw := create_tween()
	tw.tween_property(camera, "position", Game.provinces[id]["center"], 0.35).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(_clamp_camera)


func _screen_to_world(screen: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen


func _clamp_camera() -> void:
	var view := get_viewport_rect().size / camera.zoom
	var lo := view * 0.5 - Vector2(40, 40) / camera.zoom
	var hi := Game.map_size - view * 0.5 + Vector2(40, 40) / camera.zoom
	for axis in 2:
		if lo[axis] > hi[axis]:
			camera.position[axis] = Game.map_size[axis] * 0.5
		else:
			camera.position[axis] = clampf(camera.position[axis], lo[axis], hi[axis])


func _zoom_at(factor: float, screen_pos: Vector2) -> void:
	var before := _screen_to_world(screen_pos)
	var z := clampf(camera.zoom.x * factor, MIN_ZOOM, MAX_ZOOM)
	camera.zoom = Vector2(z, z)
	force_update_transform()
	camera.force_update_scroll()
	var after := _screen_to_world(screen_pos)
	camera.position += before - after
	_clamp_camera()
	overlay.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	# --- touch (iPhone / touchscreens)
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_press_pos = event.position
				_dragged = false
			elif _touches.size() == 2:
				_pinch_dist = _touches.values()[0].distance_to(_touches.values()[1])
				_dragged = true
		else:
			_touches.erase(event.index)
			if _touches.is_empty() and not _dragged:
				_tap(event.position)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			var pts: Array = _touches.values()
			var d: float = pts[0].distance_to(pts[1])
			if _pinch_dist > 0.0:
				_zoom_at(d / _pinch_dist, (pts[0] + pts[1]) * 0.5)
			_pinch_dist = d
		else:
			if event.position.distance_to(_press_pos) > TAP_SLOP:
				_dragged = true
			if _dragged:
				camera.position -= event.relative / camera.zoom
				_clamp_camera()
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
				_press_pos = event.position
				_dragged = false
			elif not _dragged:
				_tap(event.position)
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		if event.position.distance_to(_press_pos) > TAP_SLOP:
			_dragged = true
		if _dragged:
			camera.position -= event.relative / camera.zoom
			_clamp_camera()
	elif event is InputEventMagnifyGesture:
		_zoom_at(event.factor, event.position)
	elif event is InputEventPanGesture:
		camera.position += event.delta * 12.0 / camera.zoom
		_clamp_camera()


func _tap(screen: Vector2) -> void:
	var id := province_at(_screen_to_world(screen))
	province_tapped.emit(id)
