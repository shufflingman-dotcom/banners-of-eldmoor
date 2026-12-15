class_name DetailLayer
extends Node2D
## Close-up life on the map. Fades in as the camera zooms in:
##   zoom > ~1.6  villages: houses, fields, pastures, windmills
##   zoom > ~3    trees, props, people and livestock
## Everything is generated once per province from a fixed seed.
##
## Each village is two cached drawings (the far view and the close-up extras). The engine
## keeps them, so a village costs no script time per frame once drawn: zooming and panning
## only move the camera. Villages off screen are hidden, at most one new village is built per
## frame, and the art is loaded a little at a time before it is needed, so zooming in never
## stalls.

const ROAD_ZOOM := 0.9
const VILLAGE_ZOOM := 1.6
const LIFE_ZOOM := 3.0

## Ollie asked for the small animations to be off (walking folk, wandering animals, smoke):
## everything stands still as a painted scene. When on, the close-up layer of each visible
## village is repainted every frame.
const SMALL_ANIMATIONS := false

## Painted art warmed up in the background after the map opens (one file per frame).
const WARM_UP := ["house", "house_stone", "cottage", "tree_oak", "tree_small", "tree_pine", "windmill", "watermill",
	"fence_across", "fence_away", "stook", "sheep", "sheep_grazing", "cow", "cow_grazing", "goat", "goat_grazing",
	"pig", "pig_grazing", "goose", "goose_grazing", "villager", "villager_1_walk", "rock", "coast_rock", "bush",
	"flowers", "reeds", "market_stall", "cart_1", "well_1", "props"]

var view: MapView
var t := 0.0
var villages := {}  # province id -> Dictionary
var _nodes := {}    # province id -> Village
var _ci: CanvasItem  # what the _draw_* functions are painting on right now
var _warm := 0
var _frame := 0


func _ready() -> void:
	# Painted art is tiled (fields) and drawn far below its painted size.
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _process(delta: float) -> void:
	_frame += 1
	if not visible:
		return
	var zoom: float = view.camera.zoom.x
	var showing := zoom >= VILLAGE_ZOOM
	if not showing:
		for pid in _nodes:
			if _nodes[pid].visible:
				_nodes[pid].visible = false
		_prepare_ahead(zoom)
		return
	if SMALL_ANIMATIONS:
		t += delta
	var vis := _visible_rect().grow(80)
	var va := clampf((zoom - VILLAGE_ZOOM) / 0.6, 0.0, 1.0)
	var life := clampf((zoom - LIFE_ZOOM) / 0.8, 0.0, 1.0)
	var built := false
	for p in Game.provinces:
		var pid: int = p["id"]
		var node: Village = _nodes.get(pid)
		if not vis.has_point(p["center"]):
			if node and node.visible:
				node.visible = false
			continue
		if node == null:
			if built:
				continue  # one new village per frame; the rest follow on the next frames
			built = true
			node = _make_node(p)
		node.visible = true
		node.show_at(p, va, life, SMALL_ANIMATIONS, view.is_fogged(pid))


## While the map is zoomed out: load the painted art a file at a time, then build the villages
## nearest the middle of the screen, so they are ready by the time the player zooms in.
func _prepare_ahead(zoom: float) -> void:
	if _frame % 2 != 0:
		return
	if _warm < WARM_UP.size():
		MapArt.variants(WARM_UP[_warm])
		for race in Data.FACTION_ORDER:
			MapArt.variants(WARM_UP[_warm], race)
		_warm += 1
		return
	if zoom < VILLAGE_ZOOM * 0.45 or _frame % 4 != 0:
		return
	var best: Dictionary = {}
	var best_d := INF
	var c: Vector2 = view.camera.position
	for p in Game.provinces:
		if _nodes.has(p["id"]):
			continue
		var d: float = c.distance_squared_to(p["center"])
		if d < best_d:
			best_d = d
			best = p
	var reach: Vector2 = get_viewport_rect().size / zoom
	if not best.is_empty() and best_d < reach.length_squared():
		_make_node(best).visible = false


func _make_node(p: Dictionary) -> Village:
	var node := Village.new(self, p, _village(p["id"]))
	_nodes[p["id"]] = node
	add_child(node)
	return node


func _visible_rect() -> Rect2:
	var size := get_viewport_rect().size / view.camera.zoom.x
	return Rect2(view.camera.position - size * 0.5, size)


## Drawing levels. Every village's fields go on the map's own level, then all the villages'
## painted sprites one level up, then the castles and banners (MapOverlay) above. Split like
## this, the engine draws all the fields on screen in one go and all the sprites (one shared
## picture) in another, instead of switching pictures many times per village.
const SPRITE_Z := 1


## The fields of a village (crops and edges), drawn on `ci`.
func paint_ground(ci: CanvasItem, v: Dictionary) -> void:
	_ci = ci
	var fields: Array = v["fields"]
	var sheet := MapArt.field_sheet()
	for f in fields:
		_draw_field(f, 1.0, 0, sheet)
	for f in fields:
		_draw_field(f, 1.0, 1, sheet)
	_ci = null


## Runs `_draw_village` with its output going to `ci`.
func paint(ci: CanvasItem, p: Dictionary, v: Dictionary, close: bool) -> void:
	_ci = ci
	_draw_village(p, v, close)
	_ci = null


# ------------------------------------------------------------ village nodes

## A drawing the engine caches: `painter` runs once, then again only after queue_redraw().
class Layer extends Node2D:
	var painter: Callable

	func _init(fn: Callable) -> void:
		painter = fn

	func _draw() -> void:
		painter.call(self)


class Village extends Node2D:
	var owner_id := -2
	var ground: Layer # field crops and their edges, below every village's houses (see GROUND_Z)
	var far: Layer    # stooks, pastures, mill, houses
	var near: Layer   # houses again in depth order with trees, props, animals and villagers
	var _a := -1.0
	var _life := -1.0
	var _fogged := false

	func _init(layer: DetailLayer, p: Dictionary, v: Dictionary) -> void:
		owner_id = p["owner"]
		ground = Layer.new(func(ci): layer.paint_ground(ci, v))
		add_child(ground)
		far = Layer.new(func(ci): layer.paint(ci, p, v, false))
		far.z_index = DetailLayer.SPRITE_Z
		add_child(far)
		near = Layer.new(func(ci): layer.paint(ci, p, v, true))
		near.z_index = DetailLayer.SPRITE_Z
		near.visible = false
		add_child(near)

	## Fades the village in. Repaints it if the province changed hands (roofs and race art).
	func show_at(p: Dictionary, a: float, life: float, animated: bool, fogged := false) -> void:
		if p["owner"] != owner_id:
			owner_id = p["owner"]
			far.queue_redraw()
			near.queue_redraw()
		if a != _a or fogged != _fogged:
			_a = a
			_fogged = fogged
			# Villages in unexplored lands stand pale in the mist.
			modulate = Color(MapView.FOG_TINT, a * MapView.FOG_TINT.a) if fogged else Color(1, 1, 1, a)
		if life != _life:
			_life = life
			near.visible = life > 0.0
			near.modulate.a = life
			# Once the close-up layer is fully in, it covers the far layer's houses.
		if animated and life > 0.0:
			near.queue_redraw()


# ------------------------------------------------------------ generation

func _village(pid: int) -> Dictionary:
	if villages.has(pid):
		return villages[pid]
	var p: Dictionary = Game.provinces[pid]
	var c: Vector2 = p["center"]
	var rng := RandomNumberGenerator.new()
	rng.seed = pid * 7919 + 17
	var inside := func(q: Vector2) -> bool: return view.province_at(q) == pid and not view.is_water_art(q)
	var v := {"houses": [], "fields": [], "pastures": [], "mill": null, "walkers": [], "smoke": [], "plaza": c + Vector2(0, 4)}
	# Houses in a loose ring around the castle/plaza.
	var want := clampi(int(p["pop"] / (22.0 * Data.SCALE)), 4, 16)
	var tries := 0
	while v["houses"].size() < want and tries < 300:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(13.0, 30.0 + want * 1.4)
		var q := c + Vector2(cos(a), sin(a) * 0.8) * r
		if not inside.call(q):
			continue
		var ok := true
		for h in v["houses"]:
			if h["pos"].distance_to(q) < 7.5:
				ok = false
				break
		if ok:
			var house := {"pos": q, "w": rng.randf_range(5.0, 7.5), "d": rng.randf_range(3.5, 5.0), "flip": rng.randf() < 0.5, "chimney": rng.randf() < 0.6, "tone": rng.randf()}
			v["houses"].append(house)
			if house["chimney"]:
				v["smoke"].append(q + Vector2(house["w"] * 0.25, -house["d"] - 3.0))
	# Fields: tilted strips of crops further out.
	tries = 0
	while v["fields"].size() < 3 + want / 4 and tries < 200:
		tries += 1
		var a := rng.randf() * TAU
		var q := c + Vector2(cos(a), sin(a)) * rng.randf_range(30.0, 52.0)
		var size := Vector2(rng.randf_range(11.0, 18.0), rng.randf_range(7.0, 11.0))
		if not (inside.call(q) and inside.call(q + size * 0.6) and inside.call(q - size * 0.6)):
			continue
		var clash := false
		for f in v["fields"]:
			if f["pos"].distance_to(q) < 16.0:
				clash = true
		if clash:
			continue
		var kinds := ["wheat", "wheat", "green", "furrow", "flax"]
		v["fields"].append({"pos": q, "size": size, "rot": rng.randf_range(-0.6, 0.6), "kind": kinds[rng.randi() % kinds.size()]})
	# Pasture with a fence and animals.
	var animal: String = {"plains": "cow", "hills": "sheep", "mountains": "goat", "forest": "pig", "marsh": "goose"}[p["terrain"]]
	for k in 2:
		for attempt in 40:
			var a := rng.randf() * TAU
			var q := c + Vector2(cos(a), sin(a)) * rng.randf_range(26.0, 46.0)
			var rad := rng.randf_range(8.0, 11.0)
			if inside.call(q) and inside.call(q + Vector2(rad, 0)) and inside.call(q - Vector2(rad, 0)) and inside.call(q + Vector2(0, rad)):
				var herd := []
				for i in rng.randi_range(3, 6):
					herd.append({"home": q + Vector2(rng.randf_range(-rad, rad), rng.randf_range(-rad, rad)) * 0.6, "phase": rng.randf() * TAU, "speed": rng.randf_range(0.15, 0.35), "kind": animal if rng.randf() < 0.85 else "sheep"})
				v["pastures"].append({"pos": q, "r": rad, "herd": herd})
				break
	if p["terrain"] in ["plains", "hills"] and rng.randf() < 0.7:
		for attempt in 30:
			var a := rng.randf() * TAU
			var q := c + Vector2(cos(a), sin(a)) * rng.randf_range(22.0, 40.0)
			if inside.call(q):
				v["mill"] = q
				# A mill by a river or lake is a watermill.
				v["mill_water"] = false
				for k in 8:
					var dir := Vector2.RIGHT.rotated(k * TAU / 8.0)
					if view.is_water_art(q + dir * 5.0) or view.is_water_art(q + dir * 8.0):
						v["mill_water"] = true
				break
	# Crisp trees around the village for close-up views.
	var tree_n := {"forest": 70, "plains": 18, "hills": 22, "marsh": 14, "mountains": 10}[p["terrain"]] as int
	v["trees"] = []
	tries = 0
	while v["trees"].size() < tree_n and tries < tree_n * 8:
		tries += 1
		var a := rng.randf() * TAU
		var q := c + Vector2(cos(a), sin(a)) * rng.randf_range(16.0, 62.0)
		if not inside.call(q):
			continue
		var clear := true
		for h in v["houses"]:
			if h["pos"].distance_to(q) < 5.5:
				clear = false
		for f in v["fields"]:
			if f["pos"].distance_to(q) < f["size"].x * 0.7:
				clear = false
		for ps in v["pastures"]:
			if ps["pos"].distance_to(q) < ps["r"] + 2.0:
				clear = false
		if q.distance_to(c) < 14.0:
			clear = false
		if clear:
			v["trees"].append({"pos": q, "s": rng.randf_range(0.8, 1.3), "kind": 0 if p["terrain"] in ["forest", "mountains"] and rng.randf() < 0.7 else 1, "ph": rng.randf() * TAU})
	_add_deco(v, p, rng, inside)
	# Everything that stands up, sorted top to bottom so nearer things overlap farther ones.
	var stand: Array = []
	for h in v["houses"]:
		stand.append({"y": h["pos"].y, "kind": 0, "item": h})
	v["houses_sorted"] = stand.duplicate()
	v["houses_sorted"].sort_custom(func(x, y): return x["y"] < y["y"])
	for tr in v["trees"]:
		stand.append({"y": tr["pos"].y, "kind": 1, "item": tr})
	for d in v["deco"]:
		stand.append({"y": d["pos"].y, "kind": 2, "item": d})
	stand.sort_custom(func(x, y): return x["y"] < y["y"])
	v["stand"] = stand
	# Villagers walking between houses, plaza, fields and pastures.
	var spots: Array = [v["plaza"]]
	for h in v["houses"]:
		spots.append(h["pos"] + Vector2(0, 3))
	for f in v["fields"]:
		spots.append(f["pos"])
	for ps in v["pastures"]:
		spots.append(ps["pos"] + Vector2(ps["r"], 0))
	for i in clampi(want + 2, 4, 18):
		var a: Vector2 = spots[rng.randi() % spots.size()]
		var b: Vector2 = spots[rng.randi() % spots.size()]
		if a.distance_to(b) < 6.0:
			b = v["plaza"]
		var cols := [Color(0.55, 0.18, 0.15), Color(0.2, 0.3, 0.55), Color(0.35, 0.45, 0.2), Color(0.6, 0.5, 0.3), Color(0.45, 0.3, 0.5)]
		v["walkers"].append({"a": a, "b": b, "phase": rng.randf(), "speed": rng.randf_range(0.03, 0.07), "col": cols[rng.randi() % cols.size()], "carry": rng.randf() < 0.3})
	villages[pid] = v
	return v


# ------------------------------------------------------------ drawing

func _roof_colour(owner: int, tone: float) -> Color:
	var fid: String = Game.lords[owner]["faction"] if owner >= 0 else ""
	var base: Color = {
		"men": Color(0.66, 0.28, 0.18), "elves": Color(0.42, 0.55, 0.30), "darkelves": Color(0.30, 0.25, 0.38),
		"goblins": Color(0.50, 0.42, 0.22), "barbarians": Color(0.55, 0.45, 0.25), "": Color(0.62, 0.52, 0.30),
	}[fid]
	return base.lightened(tone * 0.15).darkened((1.0 - tone) * 0.1)


## Paints one of a village's two cached layers onto `_ci`.
## close = false: fields, pastures, mill and houses (shown from VILLAGE_ZOOM).
## close = true: the same houses again in depth order with trees and props, plus animals and
## villagers (fades in over the first layer from LIFE_ZOOM).
func _draw_village(p: Dictionary, v: Dictionary, close: bool) -> void:
	var race: String = Game.lords[p["owner"]]["faction"] if p["owner"] >= 0 else ""
	if not close:
		# The crops and edges are on the ground layer (paint_ground); only the stooks here.
		for f in v["fields"]:
			_draw_field(f, 1.0, 2)
		if v["mill"] != null:
			_draw_mill(v["mill"], 1.0, v.get("mill_water", false))
	for ps in v["pastures"]:
		_draw_pasture(ps, 1.0, 1.0 if close else 0.0)
	# Houses, trees and props sorted top to bottom (trees and props only up close).
	for e in (v["stand"] if close else v["houses_sorted"]):
		match e["kind"]:
			0: _draw_house(e["item"], _roof_colour(p["owner"], e["item"]["tone"]), 1.0, 1.0 if close else 0.0, race)
			1: _draw_tree(e["item"], 1.0)
			2: _draw_deco(e["item"], 1.0)
	if not close:
		return
	if SMALL_ANIMATIONS:
		for s in v["smoke"]:
			_draw_smoke(s, 1.0)
	for w in v["walkers"]:
		_draw_walker(w, 1.0, race)


const FIELD_TEX := {"wheat": "ground_wheat", "green": "ground_crops", "furrow": "ground_ploughed", "flax": "ground_crops"}
const FIELD_PX_PER_UNIT := 22.0


## pass 0: the crop, 1: its edge, 2: stooks on wheat (see _draw_village).
## `sheet` is MapArt.field_sheet() (crops and edges are cut from it).
func _draw_field(f: Dictionary, a: float, pass_no := 0, sheet := {}) -> void:
	var gt := MapArt.ground(FIELD_TEX[f["kind"]])
	if gt and (pass_no == 2 or not sheet.is_empty()):
		var fsz: Vector2 = f["size"]
		if pass_no < 2:
			var tex: Texture2D = sheet["tex"]
			_ci.draw_set_transform(f["pos"], f["rot"], Vector2.ONE)
			if pass_no == 0:
				# A patch of the crop picture, at a steady place per field (kept inside the tile).
				var src: Rect2 = sheet[FIELD_TEX[f["kind"]]]
				var px := fsz * FIELD_PX_PER_UNIT
				var room := (src.size - px - Vector2(16, 16)).max(Vector2.ONE)
				var off := Vector2(fmod(f["pos"].x * 37.0, room.x), fmod(f["pos"].y * 53.0, room.y)) + Vector2(8, 8)
				_ci.draw_texture_rect_region(tex, Rect2(-fsz / 2, fsz), Rect2(src.position + off, px), Color(1, 1, 1, a))
			else:
				# The edge: four thin strips of the sheet's white patch, tinted.
				var w: Rect2 = sheet["white"]
				var c := Color(0.30, 0.24, 0.14, 0.5 * a)
				var h := fsz / 2
				var t := 0.3
				_ci.draw_texture_rect_region(tex, Rect2(-h.x - t / 2, -h.y - t / 2, fsz.x + t, t), w, c)
				_ci.draw_texture_rect_region(tex, Rect2(-h.x - t / 2, h.y - t / 2, fsz.x + t, t), w, c)
				_ci.draw_texture_rect_region(tex, Rect2(-h.x - t / 2, -h.y + t / 2, t, fsz.y - t), w, c)
				_ci.draw_texture_rect_region(tex, Rect2(h.x - t / 2, -h.y + t / 2, t, fsz.y - t), w, c)
			_ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		elif f["kind"] == "wheat":
			for i in 3:
				var st := MapArt.pick("stook", i)
				if st:
					var q: Vector2 = f["pos"] + Vector2(-fsz.x * 0.3 + i * fsz.x * 0.3, fsz.y * 0.1).rotated(f["rot"])
					MapArt.draw(_ci, st, q, 1.5, false, Color(1, 1, 1, a))
		return
	if pass_no != 0:
		return
	var col: Color = {"wheat": Color(0.85, 0.72, 0.36), "green": Color(0.48, 0.66, 0.28), "furrow": Color(0.50, 0.38, 0.24), "flax": Color(0.55, 0.62, 0.78)}[f["kind"]]
	_ci.draw_set_transform(f["pos"], f["rot"], Vector2.ONE)
	var sz: Vector2 = f["size"]
	_ci.draw_rect(Rect2(-sz / 2, sz), Color(col, 0.85 * a))
	# Rows.
	var rows := int(sz.y / 1.6)
	for i in rows:
		var y := -sz.y / 2 + (i + 0.5) * sz.y / rows
		_ci.draw_line(Vector2(-sz.x / 2 + 0.5, y), Vector2(sz.x / 2 - 0.5, y), Color(col.darkened(0.25), 0.6 * a), 0.35)
	_ci.draw_rect(Rect2(-sz / 2, sz), Color(0.35, 0.28, 0.16, 0.6 * a), false, 0.4)
	if f["kind"] == "wheat":
		for i in 3:
			var q := Vector2(-sz.x * 0.3 + i * sz.x * 0.3, sz.y * 0.1)
			_ci.draw_circle(q, 0.8, Color(0.75, 0.6, 0.25, a))
	_ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_pasture(ps: Dictionary, a: float, life: float) -> void:
	var c: Vector2 = ps["pos"]
	var r: float = ps["r"]
	if not MapArt.has("fence_across"):
		_ci.draw_circle(c, r, Color(0.48, 0.70, 0.30, 0.45 * a))
	# Fence: posts and rails.
	var pts := PackedVector2Array()
	for i in 25:
		var ang := TAU * i / 24.0
		pts.append(c + Vector2(cos(ang), sin(ang) * 0.85) * r)
	var across := MapArt.pick("fence_across", 0)
	var away := MapArt.pick("fence_away", 0)
	if across and away:
		# Back half first so the animals stand in front of it; front half is drawn after them.
		_fence_sprites(pts, across, away, a, true)
	else:
		_ci.draw_polyline(pts, Color(0.42, 0.30, 0.16, 0.9 * a), 0.35, true)
		for i in 24:
			_ci.draw_line(pts[i], pts[i] + Vector2(0, -0.9), Color(0.35, 0.24, 0.12, a), 0.35)
	for an in (ps["herd"] if life > 0.0 else []):
		# Wander slowly around a home spot, pausing to graze.
		var ph: float = an["phase"] + t * an["speed"]
		var off := Vector2(sin(ph) * r * 0.35, sin(ph * 1.7 + 1.0) * r * 0.25)
		var pos: Vector2 = c + (an["home"] - c) * 0.6 + off
		var facing := 1.0 if cos(ph) >= 0.0 else -1.0
		var grazing := sin(ph * 3.0) > 0.3
		_draw_animal(pos, an["kind"], facing, grazing, life)
	if across and away:
		_fence_sprites(pts, across, away, a, false)


func _fence_sprites(pts: PackedVector2Array, across: Texture2D, away: Texture2D, a: float, back: bool) -> void:
	var c := Vector2.ZERO
	for q in pts:
		c += q
	c /= pts.size()
	for i in pts.size() - 1:
		var m := (pts[i] + pts[i + 1]) * 0.5
		if (m.y < c.y) != back:
			continue
		var d := pts[i + 1] - pts[i]
		var horizontal := absf(d.x) >= absf(d.y)
		var tex := across if horizontal else away
		var w := maxf(absf(d.x), 1.0) * 1.15 if horizontal else 1.6
		MapArt.draw(_ci, tex, m + Vector2(0, 0.4), w, false, Color(1, 1, 1, a))


const ANIMAL_W := {"sheep": 2.5, "cow": 3.5, "goat": 2.5, "pig": 2.5, "goose": 1.5}


func _draw_animal(pos: Vector2, kind: String, facing: float, grazing: bool, a: float) -> void:
	var painted: Texture2D = MapArt.pick(kind + "_grazing", 0) if grazing else null
	if painted == null:
		painted = MapArt.pick(kind, 0)
	if painted:
		MapArt.draw(_ci, painted, pos + Vector2(0, 0.9), ANIMAL_W.get(kind, 2.5), facing < 0.0, Color(1, 1, 1, a))
		return
	var body: Color
	var head: Color
	var size := 1.0
	match kind:
		"cow":
			body = Color(0.92, 0.90, 0.86)
			head = Color(0.25, 0.20, 0.18)
			size = 1.25
		"sheep":
			body = Color(0.93, 0.91, 0.84)
			head = Color(0.22, 0.20, 0.18)
		"goat":
			body = Color(0.72, 0.62, 0.48)
			head = Color(0.55, 0.45, 0.35)
		"pig":
			body = Color(0.90, 0.68, 0.64)
			head = Color(0.86, 0.60, 0.58)
		_:
			body = Color(0.97, 0.97, 0.95)
			head = Color(0.95, 0.65, 0.2)
			size = 0.7
	var s := size
	_ci.draw_set_transform(pos, 0.0, Vector2(facing * s, s))
	_ci.draw_circle(Vector2(0.2, 0.9), 1.1, Color(0, 0, 0, 0.25 * a))
	# Legs.
	for lx in [-0.7, 0.6]:
		_ci.draw_line(Vector2(lx, 0.2), Vector2(lx, 0.9), Color(0.2, 0.15, 0.1, a), 0.3)
	_ci.draw_colored_polygon(_oval(Vector2.ZERO, Vector2(1.2, 0.7)), Color(body, a))
	if kind == "cow":
		_ci.draw_circle(Vector2(-0.3, -0.1), 0.3, Color(0.2, 0.18, 0.16, a))
	var hp := Vector2(1.3, 0.3) if grazing else Vector2(1.3, -0.4)
	_ci.draw_circle(hp, 0.45, Color(head, a))
	_ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _oval(c: Vector2, r: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var ang := TAU * i / 10.0
		pts.append(c + Vector2(cos(ang) * r.x, sin(ang) * r.y))
	return pts


func _draw_house(h: Dictionary, roof: Color, a: float, life: float, race := "") -> void:
	var p: Vector2 = h["pos"]
	var w: float = h["w"]
	var seed := int(p.x * 13.0 + p.y * 7.0)
	var kind := "house" if h["tone"] < 0.6 else ("house_stone" if h["tone"] < 0.85 else "cottage")
	if MapArt.has_race("house", race) and h["tone"] < 0.8:
		kind = "house"  # races with their own painted houses mostly build those
	var tex := MapArt.pick(kind, seed, race)
	if tex == null:
		tex = MapArt.pick("house", seed, race)
	if tex:
		# Never mirrored: the painted light comes from the upper left.
		MapArt.draw(_ci, tex, p, w * (1.25 if kind != "cottage" else 1.0), false, Color(1, 1, 1, a))
		return
	var d: float = h["d"]
	var wall := Color(0.86, 0.80, 0.66)
	var wall_dark := Color(0.68, 0.60, 0.48)
	# Shadow.
	_ci.draw_colored_polygon(_oval(p + Vector2(1.2, 0.4), Vector2(w * 0.62, 1.3)), Color(0, 0, 0, 0.18 * a))
	# Front wall and side wall.
	var front := Rect2(p + Vector2(-w / 2, -d * 0.55), Vector2(w, d * 0.55))
	_ci.draw_rect(front, Color(wall, a))
	_ci.draw_rect(Rect2(p + Vector2(w * 0.25, -d * 0.55), Vector2(w * 0.25, d * 0.55)), Color(wall_dark, a))
	# Timber frame, door and lit windows.
	_ci.draw_rect(front, Color(0.30, 0.20, 0.12, a), false, 0.3)
	_ci.draw_line(front.position + Vector2(w * 0.25, 0), front.position + Vector2(w * 0.25, d * 0.55), Color(0.30, 0.20, 0.12, a), 0.3)
	_ci.draw_rect(Rect2(p + Vector2(-w * 0.1, -d * 0.35), Vector2(w * 0.16, d * 0.35)), Color(0.30, 0.18, 0.10, a))
	if life > 0.0:
		var glow := 0.6 + 0.4 * sin(t * 1.3 + p.x)
		var wc := Color(1.0, 0.82, 0.4, a * (0.6 + 0.4 * glow))
		_ci.draw_rect(Rect2(p + Vector2(-w * 0.38, -d * 0.42), Vector2(w * 0.14, d * 0.14)), wc)
		_ci.draw_rect(Rect2(p + Vector2(w * 0.3, -d * 0.42), Vector2(w * 0.12, d * 0.14)), wc)
	# Pitched roof.
	var eave_l := p + Vector2(-w / 2 - 0.6, -d * 0.55)
	var eave_r := p + Vector2(w / 2 + 0.6, -d * 0.55)
	var ridge_l := p + Vector2(-w / 2 + d * 0.3, -d * 1.15)
	var ridge_r := p + Vector2(w / 2 - d * 0.3, -d * 1.15)
	_ci.draw_colored_polygon(PackedVector2Array([eave_l, ridge_l, ridge_r, eave_r]), Color(roof, a))
	_ci.draw_colored_polygon(PackedVector2Array([ridge_l.lerp(eave_l, 0.0), ridge_r, eave_r, eave_r.lerp(eave_l, 0.35)]), Color(roof.darkened(0.18), a * 0.6))
	for i in 3:
		var u := (i + 1) / 4.0
		_ci.draw_line(eave_l.lerp(ridge_l, u), eave_r.lerp(ridge_r, u), Color(roof.darkened(0.3), a * 0.6), 0.25)
	_ci.draw_line(ridge_l, ridge_r, Color(roof.darkened(0.4), a), 0.4)
	if h["chimney"]:
		_ci.draw_rect(Rect2(p + Vector2(w * 0.2, -d * 1.35), Vector2(0.9, d * 0.5)), Color(0.45, 0.40, 0.36, a))


func _draw_tree(tr: Dictionary, a: float) -> void:
	var p: Vector2 = tr["pos"]
	var s: float = tr["s"]
	var seed := int(p.x * 11.0 + p.y * 5.0)
	var painted: Texture2D
	if tr["kind"] == 0:
		painted = MapArt.pick("tree_pine", seed)
	else:
		painted = MapArt.pick("tree_oak" if s > 1.1 else "tree_small", seed)
		if painted == null:
			painted = MapArt.pick("tree_oak", seed)
	if painted:
		MapArt.draw(_ci, painted, p, s * (5.5 if tr["kind"] == 0 else 7.5), false, Color(1, 1, 1, a))
		return
	var sway := sin(t * 1.1 + tr["ph"]) * 0.25 * s
	_ci.draw_colored_polygon(_oval(p + Vector2(1.0, 0.3) * s, Vector2(2.2, 0.8) * s), Color(0, 0, 0, 0.22 * a))
	if tr["kind"] == 0:
		for k in 3:
			var y := -k * 1.6 * s
			var w := (2.4 - k * 0.55) * s
			var top := p + Vector2(sway * (k + 1) * 0.5, y - 3.2 * s)
			_ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-w, y), top, p + Vector2(w, y)]), Color(0.16, 0.32, 0.18, a))
			_ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-w, y), top, p + Vector2(-w * 0.1, y)]), Color(0.26, 0.44, 0.24, a))
	else:
		_ci.draw_line(p, p + Vector2(0, -2.2 * s), Color(0.38, 0.26, 0.14, a), 0.5 * s)
		var top := p + Vector2(sway, -3.6 * s)
		_ci.draw_circle(top, 2.3 * s, Color(0.24, 0.42, 0.18, a))
		_ci.draw_circle(top + Vector2(-0.7, -0.6) * s, 1.4 * s, Color(0.38, 0.56, 0.26, a))


func _draw_smoke(at: Vector2, a: float) -> void:
	for i in 4:
		var u := fmod(t * 0.25 + i * 0.25 + at.x * 0.013, 1.0)
		var pos := at + Vector2(u * 4.0 + sin(u * 6.0 + at.y) * 0.8, -u * 9.0)
		_ci.draw_circle(pos, 0.6 + u * 1.8, Color(0.85, 0.83, 0.78, (1.0 - u) * 0.45 * a))


func _draw_mill(q: Vector2, a: float, by_water := false) -> void:
	var painted := MapArt.pick("watermill", int(q.x)) if by_water else null
	if painted:
		MapArt.draw(_ci, painted, q, 14.0, false, Color(1, 1, 1, a))
		return
	painted = MapArt.pick("windmill", int(q.x))
	if painted:
		MapArt.draw(_ci, painted, q, 8.0, false, Color(1, 1, 1, a))
		return
	_ci.draw_colored_polygon(PackedVector2Array([q + Vector2(-2.2, 0), q + Vector2(2.2, 0), q + Vector2(1.3, -7), q + Vector2(-1.3, -7)]), Color(0.82, 0.76, 0.62, a))
	_ci.draw_colored_polygon(PackedVector2Array([q + Vector2(-1.6, -7), q + Vector2(1.6, -7), q + Vector2(0, -9)]), Color(0.45, 0.30, 0.20, a))
	var hub := q + Vector2(0, -7)
	for i in 4:
		var ang := t * 0.9 + i * TAU / 4.0
		var dir := Vector2(cos(ang), sin(ang))
		var tip := hub + dir * 6.0
		var side := dir.orthogonal() * 1.1
		_ci.draw_line(hub, tip, Color(0.35, 0.25, 0.15, a), 0.35)
		_ci.draw_colored_polygon(PackedVector2Array([hub + dir * 1.5, tip, tip + side, hub + dir * 1.5 + side]), Color(0.92, 0.90, 0.84, a * 0.9))
	_ci.draw_circle(hub, 0.5, Color(0.25, 0.18, 0.1, a))


func _draw_walker(w: Dictionary, a: float, race := "") -> void:
	var wseed := int(w["a"].x * 31.0 + w["b"].y * 17.0)
	# Half the villagers wear their race's look where it's painted.
	var villager := MapArt.pick("villager", wseed, race if wseed % 2 == 0 else "")
	var walk_sheet := MapArt.pick("villager_1_walk", 0) if wseed % 5 == 0 else null
	# Walk from a to b and back, with a short pause at each end.
	var cyc := fmod(w["phase"] + t * w["speed"], 1.0)
	var u: float
	if cyc < 0.42:
		u = cyc / 0.42
	elif cyc < 0.5:
		u = 1.0
	elif cyc < 0.92:
		u = 1.0 - (cyc - 0.5) / 0.42
	else:
		u = 0.0
	u = smoothstep(0.0, 1.0, u)
	var pos: Vector2 = w["a"].lerp(w["b"], u)
	var moving := (cyc < 0.42) or (cyc > 0.5 and cyc < 0.92)
	var step := sin(t * 9.0 + w["phase"] * 20.0) if moving else 0.0
	var going_left: bool = (w["b"].x < w["a"].x) == (cyc < 0.5)
	if walk_sheet:
		# Four-frame painted walk cycle at about 6 fps; first frame when standing.
		var fw := walk_sheet.get_width() / 4.0
		var frame := int(t * 6.0 + w["phase"] * 4.0) % 4 if moving else 0
		MapArt.draw(_ci, walk_sheet, pos, 1.4, going_left, Color(1, 1, 1, a), Rect2(frame * fw, 0, fw, walk_sheet.get_height()))
		return
	if villager:
		MapArt.draw(_ci, villager, pos + Vector2(0, -absf(step) * 0.15), 1.4, going_left, Color(1, 1, 1, a))
		return
	_ci.draw_circle(pos + Vector2(0.3, 0.2), 0.6, Color(0, 0, 0, 0.25 * a))
	# Legs.
	_ci.draw_line(pos + Vector2(-0.2, -0.6), pos + Vector2(-0.2 + step * 0.35, 0), Color(0.25, 0.18, 0.12, a), 0.3)
	_ci.draw_line(pos + Vector2(0.2, -0.6), pos + Vector2(0.2 - step * 0.35, 0), Color(0.25, 0.18, 0.12, a), 0.3)
	# Body and head.
	_ci.draw_colored_polygon(PackedVector2Array([pos + Vector2(-0.5, -0.6), pos + Vector2(0.5, -0.6), pos + Vector2(0.35, -1.8), pos + Vector2(-0.35, -1.8)]), Color(w["col"], a))
	_ci.draw_circle(pos + Vector2(0, -2.2), 0.42, Color(0.92, 0.76, 0.6, a))
	if w["carry"]:
		_ci.draw_rect(Rect2(pos + Vector2(0.4, -1.6), Vector2(0.7, 0.6)), Color(0.6, 0.45, 0.25, a))


# ------------------------------------------------------------ painted props

const DECO_W := {"rock": 4.0, "coast_rock": 10.0, "bush": 3.0, "flowers": 2.0, "reeds": 2.0,
	"market_stall": 5.0, "cart_1": 4.0, "well_1": 3.0, "props": 2.0}
const DECO_COUNT := {
	"plains": {"rock": 3, "bush": 8, "flowers": 14},
	"forest": {"rock": 4, "bush": 8, "flowers": 4},
	"hills": {"rock": 10, "bush": 6, "flowers": 6},
	"mountains": {"rock": 16, "bush": 3, "flowers": 2},
	"marsh": {"rock": 2, "bush": 4, "flowers": 3, "reeds": 16},
}


## Painted props: rocks, bushes, flowers and reeds in the countryside, a little market by
## the castle, and rocks along the shore. Only drawn when Ollie's art for them is present.
func _add_deco(v: Dictionary, p: Dictionary, rng: RandomNumberGenerator, inside: Callable) -> void:
	var c: Vector2 = p["center"]
	var deco: Array = []
	var clear := func(q: Vector2, gap: float) -> bool:
		for h in v["houses"]:
			if h["pos"].distance_to(q) < 4.5 + gap:
				return false
		for f in v["fields"]:
			if f["pos"].distance_to(q) < f["size"].x * 0.6:
				return false
		for ps in v["pastures"]:
			if ps["pos"].distance_to(q) < ps["r"] + 1.5:
				return false
		if v["mill"] != null and v["mill"].distance_to(q) < 7.0:
			return false
		for d in deco:
			if d["pos"].distance_to(q) < gap:
				return false
		return true
	for base in DECO_COUNT[p["terrain"]]:
		var want: int = DECO_COUNT[p["terrain"]][base]
		var tries := 0
		var placed := 0
		while placed < want and tries < want * 10:
			tries += 1
			var a := rng.randf() * TAU
			var q := c + Vector2(cos(a), sin(a)) * rng.randf_range(15.0, 62.0)
			if inside.call(q) and clear.call(q, 2.0) and q.distance_to(c) > 14.0:
				deco.append({"pos": q, "base": base, "w": DECO_W[base] * rng.randf_range(0.85, 1.15), "seed": rng.randi()})
				placed += 1
	# Market square below the castle: stalls, a well, a cart and a few barrels and sacks.
	var market := [["market_stall", Vector2(-9, 11)], ["market_stall", Vector2(9, 12)], ["well_1", Vector2(0, 15)],
		["cart_1", Vector2(-14, 16)], ["props", Vector2(-5, 13)], ["props", Vector2(5, 14)], ["props", Vector2(13, 8)]]
	if p["pop"] > 60:
		for m in market:
			var q: Vector2 = c + m[1]
			if inside.call(q) and clear.call(q, 1.5):
				deco.append({"pos": q, "base": m[0], "w": DECO_W[m[0]], "seed": rng.randi()})
	# Rocks where the land meets the sea.
	var coast := 0
	for k in 28:
		if coast >= 5:
			break
		var dir := Vector2.RIGHT.rotated(k * TAU / 28.0 + rng.randf() * 0.1)
		var last_land := Vector2.INF
		for step in range(14, 66, 3):
			var q := c + dir * step
			if view.is_water_art(q):
				if last_land != Vector2.INF and rng.randf() < 0.45 and view.province_at(q) <= 0:
					deco.append({"pos": last_land + dir * 1.5, "base": "coast_rock", "w": DECO_W["coast_rock"] * rng.randf_range(0.7, 1.0), "seed": rng.randi()})
					coast += 1
				break
			if view.province_at(q) != p["id"]:
				break
			last_land = q
	v["deco"] = deco


func _draw_deco(d: Dictionary, a: float) -> void:
	var tex := MapArt.pick(d["base"], d["seed"])
	if tex:
		MapArt.draw(_ci, tex, d["pos"], d["w"], false, Color(1, 1, 1, a))
