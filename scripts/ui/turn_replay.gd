class_name TurnReplay
extends Control
## Plays the rival lords' turns back on the map: the camera follows each attack, an arrow
## marches from the army's home to its target, and the result shows over the province.
## Friendly marches are shown together in one short beat. "Skip" jumps to the end.
##
## Game.end_turn() has already run the rules; Game.replay holds what each lord did with the
## map as it looked before and after. We rewind the map to each lord's start, step through
## their moves, and always finish by putting the true end-of-turn map back.

signal finished

const INTRO := 0.75      # "<Lord>'s turn" card
const GLIDE := 0.55      # camera move to an attack
const MARCH := 0.85      # arrow grows from home to target
const RESULT := 0.85     # result shown over the province
const MARCHES := 0.9     # all of a lord's own-land marches, together

var view: MapView
var _records: Array
var _final: Dictionary
var _skipped := false
var _done := false
var _arrows: ReplayArrows
var _caption: PanelContainer
var _cap_swatch: StyleBoxFlat
var _cap_text: Label
var _float: Label  # "Seized!" / "Held!" over the province
var _float_at := Vector2.INF


func _init(map: MapView, records: Array, final_frame: Dictionary) -> void:
	view = map
	_records = records
	_final = final_frame


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # the HUD below waits; only Skip works
	_arrows = ReplayArrows.new()
	_arrows.view = view
	_arrows.z_index = 20
	view.add_child(_arrows)
	# Caption along the top centre.
	_caption = PanelContainer.new()
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_caption.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_caption.position.y = 8
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.add_child(h)
	# A shield-shaped swatch in the lord's colour (the painted banners are far too big here).
	var sw := Panel.new()
	sw.custom_minimum_size = Vector2(26, 30)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cap_swatch = StyleBoxFlat.new()
	_cap_swatch.border_color = UIKit.WOOD
	_cap_swatch.set_border_width_all(2)
	_cap_swatch.corner_radius_bottom_left = 13
	_cap_swatch.corner_radius_bottom_right = 13
	sw.add_theme_stylebox_override("panel", _cap_swatch)
	h.add_child(sw)
	_cap_text = UIKit.label("", 19, UIKit.INK)
	_cap_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cap_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cap_text.custom_minimum_size.x = clampf(get_viewport_rect().size.x - 380.0, 260.0, 620.0)
	h.add_child(_cap_text)
	add_child(_caption)
	_caption.visible = false
	_float = UIKit.label("", 26, Color(1, 0.95, 0.8), HORIZONTAL_ALIGNMENT_CENTER)
	_float.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.02))
	_float.add_theme_constant_override("outline_size", 8)
	_float.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_float.visible = false
	add_child(_float)
	# Skip, bottom right, big enough for a thumb.
	var skip := UIKit.button("Skip ▸▸", _skip, 150, 56)
	skip.name = "SkipButton"
	skip.add_theme_font_size_override("font_size", 22)
	skip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	skip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	skip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	skip.position -= Vector2(14, 14)
	add_child(skip)
	_run()


func _process(_d: float) -> void:
	_caption.position.x = (size.x - _caption.size.x) * 0.5
	if _float.visible and _float_at != Vector2.INF:
		var at := view.world_to_screen(_float_at) - get_global_rect().position
		_float.position = (at - _float.size * 0.5 - Vector2(0, 40)).round()


func _skip() -> void:
	if _skipped:
		return
	_skipped = true
	_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	Game.apply_frame(_final)
	if is_instance_valid(_arrows):
		_arrows.queue_free()
	finished.emit()
	queue_free()


## Waits, or stops at once if the player pressed Skip. Returns false once skipped.
func _wait(seconds: float) -> bool:
	var t := 0.0
	while t < seconds:
		if _skipped or not is_inside_tree():
			return false
		await get_tree().process_frame
		t += get_process_delta_time()
	return not _skipped


func _say(lord: int, text: String) -> void:
	var l: Dictionary = Game.lords[lord]
	_cap_swatch.bg_color = l["color"]
	_cap_text.text = text
	_caption.visible = true
	_caption.reset_size()


func _is_human(lord: int) -> bool:
	return lord >= 0 and not Game.lords[lord]["ai"]


func _run() -> void:
	var i := 0
	while i < _records.size():
		var r: Dictionary = _records[i]
		if r["kind"] == "start":
			Game.apply_frame(r["map"])
			_say(r["lord"], "%s's turn" % Game.owner_name(r["lord"]))
			if not await _wait(INTRO):
				return
			i += 1
		elif r["kind"] == "attack":
			if not await _attack(r):
				return
			i += 1
		else:
			var group := []
			while i < _records.size() and _records[i]["kind"] == "march":
				group.append(_records[i])
				i += 1
			if not await _marches(group):
				return
	_finish()


func _attack(r: Dictionary) -> bool:
	var src: Dictionary = Game.provinces[r["from"]]
	var dst: Dictionary = Game.provinces[r["to"]]
	var me := _is_human(r["defender"])
	var who := Game.owner_name(r["lord"])
	if me:
		_say(r["lord"], "%s attacks YOUR land of %s with %s men!" % [who, dst["name"], UIKit.num(r["men"])])
	elif r["defender"] >= 0:
		_say(r["lord"], "%s attacks %s (%s) with %s men" % [who, dst["name"], Game.owner_name(r["defender"]), UIKit.num(r["men"])])
	else:
		_say(r["lord"], "%s marches on the free land of %s" % [who, dst["name"]])
	# Attacks on you get the full show; rivals fighting each other go a bit quicker.
	var pace := 1.0 if me else 0.7
	view.frame_provinces(dst["id"], [src["id"]])
	if not await _wait(GLIDE * pace):
		return false
	Sound.play("march")
	var a := _arrows.add(src["center"], dst["center"], Game.lords[r["lord"]]["color"], true)
	var t := 0.0
	while t < MARCH * pace:
		if not await _wait(0.0001):
			return false
		t += get_process_delta_time()
		a["t"] = clampf(t / (MARCH * pace), 0.0, 1.0)
		_arrows.queue_redraw()
	Sound.play("clash", 0.08)
	Game.apply_frame(r["after"])
	var won: bool = r["won"]
	if me:
		_float.text = "%s falls!" % dst["name"] if won else "You held %s!" % dst["name"]
		if not won:
			Confetti.burst(get_parent(), 0.6)
			Sound.play("victory")
	else:
		_float.text = "Seized!" if won else "Repelled!"
	_float.add_theme_color_override("font_color", Color(1, 0.5, 0.4) if me and won else Color(1, 0.95, 0.8))
	_float_at = dst["center"]
	_float.visible = true
	var ok := await _wait(RESULT * (1.6 if me else pace))
	_float.visible = false
	_arrows.clear()
	return ok


func _marches(group: Array) -> bool:
	var lord: int = group[0]["lord"]
	_say(lord, "%s moves armies (%d marches)" % [Game.owner_name(lord), group.size()] if group.size() > 1 else "%s moves an army" % Game.owner_name(lord))
	var ids := []
	for r in group:
		ids.append(r["from"])
		ids.append(r["to"])
	view.frame_provinces(ids[0], ids.slice(1))
	if not await _wait(GLIDE):
		return false
	var col: Color = Game.lords[lord]["color"]
	var list := []
	for r in group:
		list.append(_arrows.add(Game.provinces[r["from"]]["center"], Game.provinces[r["to"]]["center"], col, false))
	var t := 0.0
	while t < MARCHES:
		if not await _wait(0.0001):
			return false
		t += get_process_delta_time()
		for a in list:
			a["t"] = clampf(t / MARCHES, 0.0, 1.0)
		_arrows.queue_redraw()
	for r in group:
		Game.apply_frame(r["after"])
	var ok := await _wait(0.25)
	_arrows.clear()
	return ok


## Arrows drawn on the map (world space), a fixed thickness on screen at any zoom.
## Only redrawn while a replay is moving them.
class ReplayArrows extends Node2D:
	var view: MapView
	var items: Array = []  # {a, b, col, t, attack}

	func add(a: Vector2, b: Vector2, col: Color, attack: bool) -> Dictionary:
		var it := {"a": a, "b": b, "col": col, "t": 0.0, "attack": attack}
		items.append(it)
		queue_redraw()
		return it

	func clear() -> void:
		items.clear()
		queue_redraw()

	func _draw() -> void:
		var z: float = view.camera.zoom.x if view and view.camera else 1.0
		var px := 1.0 / z
		for it in items:
			var a: Vector2 = it["a"]
			var b: Vector2 = it["b"]
			var t: float = it["t"]
			if t <= 0.0:
				continue
			# A gentle bow so arrows that cross can be told apart.
			var mid := (a + b) * 0.5 + (b - a).orthogonal() * 0.18
			var pts := PackedVector2Array()
			var n := 18
			for i in n + 1:
				var s := t * float(i) / n
				pts.append(a.lerp(mid, s).lerp(mid.lerp(b, s), s))
			var w := (9.0 if it["attack"] else 6.0) * px
			var col: Color = it["col"]
			draw_polyline(pts, Color(0.08, 0.05, 0.03, 0.85), w + 4.0 * px, true)
			draw_polyline(pts, col.lightened(0.15), w, true)
			# Arrow head at the tip.
			var tip: Vector2 = pts[-1]
			var dir: Vector2 = (pts[-1] - pts[-2]).normalized() if pts.size() > 1 else Vector2.RIGHT
			var hs := (26.0 if it["attack"] else 18.0) * px
			var head := PackedVector2Array([tip + dir * hs * 0.6, tip - dir * hs * 0.6 + dir.orthogonal() * hs * 0.6, tip - dir * hs * 0.6 - dir.orthogonal() * hs * 0.6])
			draw_colored_polygon(head, Color(0.08, 0.05, 0.03, 0.9))
			var inner := PackedVector2Array()
			var c := (head[0] + head[1] + head[2]) / 3.0
			for p in head:
				inner.append(c + (p - c) * 0.62)
			draw_colored_polygon(inner, col.lightened(0.15))
