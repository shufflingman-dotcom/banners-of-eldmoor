class_name RoadLayer
extends Node2D
## Painted dirt roads between neighbouring towns, with stone bridges over the rivers.
##
## The road network is baked by tools/mapgen/bake_roads.py into data/roads.json. The meshes are
## kept by the engine and rebuilt only when the mist moves (roads in unexplored lands fade).
## Zoomed out, one coarse mesh draws every road with few points; zoomed in, the full roads are
## cut into the same 8 x 4 grid as the painted map pieces, so only those on screen are drawn.

const PATH := "res://data/roads.json"
const BRIDGE_W := 4.6  # map units across
## Below this zoom the coarse roads (every COARSE-th point) are drawn, above it the full ones.
const LOD_ZOOM := 1.6
const COARSE := 3
const COLS := 8
const ROWS := 4

var view: MapView
var roads: Array = []    # {a, b, pts: PackedVector2Array}
var bridges: Array = []  # {pos, angle, len}
var _coarse_node: Painter
var _fine_nodes: Array[Painter] = []
var _bridges_node: Painter
var _road_mat: ShaderMaterial
var _bridge_mat: ShaderMaterial
var _fog_seen := -1
var _zoom := -1.0


static func available() -> bool:
	return FileAccess.file_exists(PATH)


func _ready() -> void:
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		set_process(false)
		return
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	for r in d.get("roads", []):
		var pts := PackedVector2Array()
		for p in r["pts"]:
			pts.append(Vector2(p[0], p[1]))
		roads.append({"a": int(r["a"]), "b": int(r["b"]), "pts": pts})
	for b in d.get("bridges", []):
		bridges.append({"pos": Vector2(b["x"], b["y"]), "angle": float(b["angle"]), "len": float(b["len"])})
	var noise: Texture2D = load("res://assets/map/noise.png")
	_road_mat = ShaderMaterial.new()
	_road_mat.shader = load("res://shaders/road.gdshader")
	_road_mat.set_shader_parameter("noise_map", noise)
	_road_mat.set_shader_parameter("dirt", load("res://assets/map/ground/ground_sand.png"))
	_bridge_mat = ShaderMaterial.new()
	_bridge_mat.shader = load("res://shaders/bridge.gdshader")
	_bridge_mat.set_shader_parameter("noise_map", noise)
	_bridge_mat.set_shader_parameter("stone", load("res://assets/map/ground/ground_rock.png"))
	_coarse_node = Painter.new()
	_coarse_node.material = _road_mat
	add_child(_coarse_node)
	for i in COLS * ROWS:
		var n := Painter.new()
		n.material = _road_mat
		n.visible = false
		add_child(n)
		_fine_nodes.append(n)
	_bridges_node = Painter.new()
	_bridges_node.material = _bridge_mat
	add_child(_bridges_node)
	_rebuild()


func _process(_d: float) -> void:
	if view.fog_version != _fog_seen:
		_rebuild()
	var z: float = view.camera.zoom.x
	if z != _zoom:
		_zoom = z
		_road_mat.set_shader_parameter("zoom", z)
		_bridge_mat.set_shader_parameter("zoom", z)
		var fine := z >= LOD_ZOOM
		_coarse_node.visible = not fine
		for n in _fine_nodes:
			n.visible = fine

	var t: float = view._time
	_road_mat.set_shader_parameter("time_s", t)
	_bridge_mat.set_shader_parameter("time_s", t)


func set_season(snow: float, tint: Vector3) -> void:
	_road_mat.set_shader_parameter("snow", snow)
	_road_mat.set_shader_parameter("season_tint", tint)


## How clear of the mist a point on a road between lands a and b is (0.3 under it).
func _clear(pid: int) -> float:
	return 0.3 if view.is_fogged(pid) else 1.0


func _rebuild() -> void:
	_fog_seen = view.fog_version
	_coarse_node.set_mesh(_build_roads(roads, COARSE))
	var cell := Game.map_size / Vector2(COLS, ROWS)
	var groups := []
	groups.resize(COLS * ROWS)
	for i in groups.size():
		groups[i] = []
	for r in roads:
		var pts: PackedVector2Array = r["pts"]
		var mid: Vector2 = pts[pts.size() / 2]
		var c := clampi(int(mid.x / cell.x), 0, COLS - 1)
		var w := clampi(int(mid.y / cell.y), 0, ROWS - 1)
		groups[w * COLS + c].append(r)
	for i in groups.size():
		_fine_nodes[i].set_mesh(_build_roads(groups[i], 1))
	_bridges_node.set_mesh(_build_bridges())


## One mesh for these roads, using every `stride`-th point of each.
func _build_roads(list: Array, stride: int) -> ArrayMesh:
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	for r in list:
		var pts: PackedVector2Array = r["pts"]
		if stride > 1:
			var thin := PackedVector2Array()
			for i in range(0, pts.size(), stride):
				thin.append(pts[i])
			if thin[thin.size() - 1] != pts[pts.size() - 1]:
				thin.append(pts[pts.size() - 1])
			pts = thin
		var n := pts.size()
		if n < 2:
			continue
		var ca := _clear(r["a"])
		var cb := _clear(r["b"])
		var along := 0.0
		var prev_l_col := Color()
		var prev_r_col := Color()
		var prev_s := 0.0
		for i in n:
			var dir: Vector2
			if i == 0:
				dir = pts[1] - pts[0]
			elif i == n - 1:
				dir = pts[i] - pts[i - 1]
			else:
				dir = pts[i + 1] - pts[i - 1]
			var side := dir.normalized().orthogonal()
			if i > 0:
				along += pts[i].distance_to(pts[i - 1])
			var t := float(i) / (n - 1)
			var c := lerpf(ca, cb, smoothstep(0.3, 0.7, t))
			var cl := Color(0.5 - side.x * 0.5, 0.5 - side.y * 0.5, 0, c)
			var cr := Color(0.5 + side.x * 0.5, 0.5 + side.y * 0.5, 0, c)
			if i > 0:
				# Two triangles between the last cross-section and this one (sides widen in the shader).
				verts.append_array([pts[i - 1], pts[i - 1], pts[i], pts[i - 1], pts[i], pts[i]])
				cols.append_array([prev_l_col, prev_r_col, cr, prev_l_col, cr, cl])
				uvs.append_array([Vector2(prev_s, 0), Vector2(prev_s, 1), Vector2(along, 1), Vector2(prev_s, 0), Vector2(along, 1), Vector2(along, 0)])
			prev_l_col = cl
			prev_r_col = cr
			prev_s = along
	return _mesh(verts, cols, uvs)


func _build_bridges() -> ArrayMesh:
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	for b in bridges:
		var pos: Vector2 = b["pos"]
		var c := 0.3 if view.is_fogged(view.province_at(pos)) else 1.0
		var ax: Vector2 = Vector2.from_angle(b["angle"]) * (b["len"] * 0.5)
		var ay: Vector2 = Vector2.from_angle(b["angle"]).orthogonal() * (BRIDGE_W * 0.5)
		# Shadow first, a little down and to the right (the light is from the upper left).
		for kind in [0.0, 1.0]:
			var o := Vector2(0.9, 1.3) if kind == 0.0 else Vector2.ZERO
			var grow := 1.25 if kind == 0.0 else 1.0
			var col := Color(b["len"] / 32.0, 0, kind, c)
			var p0: Vector2 = pos + o - ax - ay * grow
			var p1: Vector2 = pos + o + ax - ay * grow
			var p2: Vector2 = pos + o + ax + ay * grow
			var p3: Vector2 = pos + o - ax + ay * grow
			verts.append_array([p0, p1, p2, p0, p2, p3])
			for k in 6:
				cols.append(col)
			uvs.append_array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)])
	return _mesh(verts, cols, uvs)


func _mesh(verts: PackedVector2Array, cols: PackedColorArray, uvs: PackedVector2Array) -> ArrayMesh:
	if verts.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Draws one mesh; the engine keeps the drawing until the mesh changes.
class Painter extends Node2D:
	var mesh: ArrayMesh  # kept here: the canvas item alone does not keep it alive

	func set_mesh(m: ArrayMesh) -> void:
		mesh = m
		queue_redraw()

	func _draw() -> void:
		if mesh:
			draw_mesh(mesh, null)
