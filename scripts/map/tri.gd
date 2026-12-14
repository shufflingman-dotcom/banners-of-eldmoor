class_name Tri
## Flat-colour shapes for the drawn stand-in art (castles, houses, trees, animals).
##
## Between begin() and end() every shape is collected into one mesh that lives on the GPU, so a
## whole village of stand-in art is a single draw call with nothing to rebuild each frame.
## (Drawn one by one, Godot gives every polygon, circle and outline its own draw call.)
## Call flush() before drawing a texture in between, so things stay in order.

static var _ci: CanvasItem
static var _verts := PackedVector2Array()
static var _cols := PackedColorArray()
static var _xf := Transform2D.IDENTITY
static var _cache := {}


static func begin(ci: CanvasItem) -> void:
	_ci = ci
	_xf = Transform2D.IDENTITY
	_verts.clear()
	_cols.clear()
	# The canvas item does not keep its meshes alive, so they are parked on it.
	ci.set_meta("tri_meshes", [])


## Shapes added from now on are placed at `pos`, turned by `rot` (like draw_set_transform).
static func set_transform(pos := Vector2.ZERO, rot := 0.0) -> void:
	_xf = Transform2D(rot, pos)


## Draws what has been collected so far.
static func flush() -> void:
	if _ci == null or _verts.is_empty():
		return
	var mesh := _build()
	_ci.get_meta("tri_meshes").append(mesh)
	_ci.draw_mesh(mesh, null)
	_verts.clear()
	_cols.clear()


static func end() -> void:
	flush()
	_ci = null
	_xf = Transform2D.IDENTITY


static func _build() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_COLOR] = _cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A mesh built once by `painter` (which receives a canvas item to pass back to the shape
## functions) and shared by everything that asks for the same `key`.
static func cached(key: String, painter: Callable) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var holder := Node2D.new()
	begin(holder)
	painter.call(holder)
	var mesh: ArrayMesh = _build() if not _verts.is_empty() else null
	_verts.clear()
	_cols.clear()
	_ci = null
	holder.free()
	_cache[key] = mesh
	return mesh


static func tri(ci: CanvasItem, a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	if ci == _ci:
		_verts.append(_xf * a)
		_verts.append(_xf * b)
		_verts.append(_xf * c)
		_cols.append(col)
		_cols.append(col)
		_cols.append(col)
	else:
		ci.draw_primitive(PackedVector2Array([a, b, c]), PackedColorArray([col, col, col]), PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]))


## Convex polygon as a fan.
static func poly(ci: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	for i in range(1, pts.size() - 1):
		tri(ci, pts[0], pts[i], pts[i + 1], col)


static func rect(ci: CanvasItem, r: Rect2, col: Color) -> void:
	var a := r.position
	var c := r.end
	tri(ci, a, Vector2(c.x, a.y), c, col)
	tri(ci, a, c, Vector2(a.x, c.y), col)


## Outline of a rectangle, `w` thick.
static func frame(ci: CanvasItem, r: Rect2, col: Color, w: float) -> void:
	var a := r.position
	var c := r.end
	line(ci, a, Vector2(c.x, a.y), col, w)
	line(ci, Vector2(c.x, a.y), c, col, w)
	line(ci, c, Vector2(a.x, c.y), col, w)
	line(ci, Vector2(a.x, c.y), a, col, w)


static func line(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, w: float) -> void:
	var d := b - a
	if d.length_squared() < 0.000001:
		return
	var n := d.normalized().orthogonal() * (w * 0.5)
	tri(ci, a - n, b - n, b + n, col)
	tri(ci, a - n, b + n, a + n, col)


static func polyline(ci: CanvasItem, pts: PackedVector2Array, col: Color, w: float) -> void:
	for i in pts.size() - 1:
		line(ci, pts[i], pts[i + 1], col, w)


static func oval(ci: CanvasItem, c: Vector2, r: Vector2, col: Color, steps := 12) -> void:
	var prev := c + Vector2(r.x, 0)
	for i in range(1, steps + 1):
		var ang := TAU * i / steps
		var q := c + Vector2(cos(ang) * r.x, sin(ang) * r.y)
		tri(ci, c, prev, q, col)
		prev = q


static func disc(ci: CanvasItem, c: Vector2, r: float, col: Color, steps := 12) -> void:
	oval(ci, c, Vector2(r, r), col, steps)
