class_name TerrainOverlay
extends Node2D
## Ollie's painted terrain pieces (assets/map/overlays/mountain_N, hill_N, forest_N.png)
## standing on the painted map for depth: a few per mountain, hill and forest province,
## clear of the castle, the village houses, fields and pastures.
##
## Each province's pieces are one cached drawing (redrawn never), so the engine skips the
## ones off screen and nothing here runs per frame once they are built.

const DIR := "res://assets/map/overlays/"
## kind -> [art name, pieces per province, width in map units]
const KINDS := {
	"mountains": ["mountain", 3, 44.0],
	"hills": ["hill", 2, 38.0],
	"forest": ["forest", 3, 32.0],
}
## Kept this far from the castle (its banner and name tab stand there).
const CLEAR_R := 22.0
## A village is worked out per province (the same one DetailLayer draws later), so a few a frame.
const BUILD_PER_FRAME := 3

var view: MapView
var _art := {}  # art name -> Array[Texture2D]
var _next := 0
var pieces := 0
var _fog_seen := -1


## The pieces are painted brighter than the map; this brings them into its late-afternoon light.
const TONE := Color(0.86, 0.85, 0.8)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	modulate = TONE
	for k in KINDS.values():
		var list: Array[Texture2D] = []
		for i in range(1, 13):
			# From the shared terrain picture when packed (all pieces then draw in one go).
			var tex := MapArt.packed("terrain", "%s_%d" % [k[0], i])
			var path := DIR + "%s_%d.png" % [k[0], i]
			if tex:
				list.append(tex)
			elif ResourceLoader.exists(path):
				list.append(load(path))
		_art[k[0]] = list


## True once every province's pieces are placed.
func done() -> bool:
	return _next >= Game.provinces.size()


func _process(_d: float) -> void:
	if _fog_seen != view.fog_version:
		_fog_seen = view.fog_version
		for n in get_children():
			n.modulate = MapView.FOG_TINT if view.is_fogged(n.pid) else Color.WHITE
	if _next >= Game.provinces.size():
		return
	var end := mini(_next + BUILD_PER_FRAME, Game.provinces.size())
	while _next < end:
		_build(Game.provinces[_next])
		_next += 1


func _build(p: Dictionary) -> void:
	if not KINDS.has(p["terrain"]):
		return
	var k: Array = KINDS[p["terrain"]]
	var art: Array = _art[k[0]]
	if art.is_empty():
		return
	var pid: int = p["id"]
	var c: Vector2 = p["center"]
	var rng := RandomNumberGenerator.new()
	rng.seed = pid * 4517 + 3
	var placed: Array = []  # [pos, tex, width]
	var keep_clear: Array = []  # [point, radius] the village uses
	if view.detail:
		var v: Dictionary = view.detail._village(pid)
		for h in v["houses"]:
			keep_clear.append([h["pos"], 6.0])
		for f in v["fields"]:
			keep_clear.append([f["pos"], f["size"].x * 0.6])
		for ps in v["pastures"]:
			keep_clear.append([ps["pos"], ps["r"] + 2.0])
		if v["mill"] != null:
			keep_clear.append([v["mill"], 7.0])
	var tries := 0
	while placed.size() < int(k[1]) and tries < 120:
		tries += 1
		var w: float = k[2] * rng.randf_range(0.85, 1.15)
		var a := rng.randf() * TAU
		var q := c + Vector2(cos(a), sin(a) * 0.85) * rng.randf_range(CLEAR_R + w * 0.2, CLEAR_R + 70.0)
		if not _fits(pid, q, w):
			continue
		var ok := true
		for kc in keep_clear:
			# Footprint: an oval round the ground point, wider than tall.
			var d: Vector2 = kc[0] - (q - Vector2(0, w * 0.2))
			if Vector2(d.x / (w * 0.5), d.y / (w * 0.4)).length() < 1.0 + kc[1] / (w * 0.45):
				ok = false
				break
		for o in placed:
			if o[0].distance_to(q) < (w + o[2]) * 0.55:
				ok = false
				break
		if ok:
			placed.append([q, art[(pid * 3 + placed.size() * 5 + rng.randi()) % art.size()], w])
	if placed.is_empty():
		return
	placed.sort_custom(func(x, y): return x[0].y < y[0].y)
	var node := Piece.new()
	node.items = placed
	node.pid = pid
	node.modulate = MapView.FOG_TINT if view.is_fogged(pid) else Color.WHITE
	add_child(node)
	pieces += placed.size()


## The piece's footprint (its lower half, where it meets the ground) lies inside the province on land.
func _fits(pid: int, q: Vector2, w: float) -> bool:
	var hw := w * 0.4
	for d in [Vector2.ZERO, Vector2(-hw, -w * 0.05), Vector2(hw, -w * 0.05), Vector2(0, -w * 0.3)]:
		var at: Vector2 = q + d
		if view.province_at(at) != pid or view.is_water_art(at):
			return false
	return true


class Piece extends Node2D:
	var items: Array
	var pid := -1

	func _draw() -> void:
		for it in items:
			var tex: Texture2D = it[1]
			var w: float = it[2]
			var h := w * tex.get_height() / tex.get_width()
			# Ground point: bottom middle, 1/16 of the height above the bottom edge.
			draw_texture_rect(tex, Rect2(it[0] - Vector2(w * 0.5, h * MapArt.FOOT_V), Vector2(w, h)), false)
