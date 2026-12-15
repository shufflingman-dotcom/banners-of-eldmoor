class_name IntroReveal
extends Control
## The start of a game: "this is you". The camera shows the whole of Eldmoor with
## your lands glowing gold, then flies down to your castle, where a big arrow says
## "Your castle", and a card names your capital and lands. "Begin my reign" ends it
## and the turn carries on (welcome news, the turn guide). Menu > Show My Lands
## plays it again. Lives in GameScreen.modal_layer, so the tutorial waits behind it.

signal finished

var gs  # GameScreen
var _t := 0.0
var _from_pos := Vector2.ZERO
var _from_zoom := 1.0
var _to_pos := Vector2.ZERO
var _to_zoom := 1.0
var _card: PanelContainer
var _done := false

const SHOW_ALL := 1.3   # seconds looking at the whole map
const FLY := 2.2        # seconds flying down to the castle


## Should this lord see the reveal now? (New games set intro_seen = false; saves from
## before it existed have no flag and skip it.)
static func wanted(lord: Dictionary) -> bool:
	return not lord.get("intro_seen", true) and not lord.get("ai", false)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # the map holds still while it flies
	var me: int = Game.current
	var lord: Dictionary = Game.lords[me]
	lord["intro_seen"] = true
	var view: MapView = gs.map_view
	view.input_enabled = false
	view.realm_glow = 1.0
	if gs.home_marker:
		gs.home_marker.big = 1.0
	# Start: the whole map.
	var vp := view.get_viewport_rect().size
	_from_zoom = clampf(minf(vp.x / Game.map_size.x, vp.y / Game.map_size.y) * 1.02, MapView.MIN_ZOOM, 1.0)
	_from_pos = Game.map_size * 0.5
	view.jump_to(_from_pos, _from_zoom)
	# End: your lands framed in the open part of the screen above the card.
	var box := Rect2(Game.provinces[lord["capital"]]["center"], Vector2.ZERO)
	for p in Game.lord_provinces(me):
		box = box.expand(p["center"])
	box = box.grow(70.0)
	var side := 0.0
	if gs.sidebar and gs.sidebar.visible:
		side = gs.sidebar.get_global_rect().end.x
	var area := Rect2(side, vp.y * 0.08, vp.x - side, vp.y * 0.52)
	if area.size.x < vp.x * 0.4:
		area = Rect2(0, vp.y * 0.08, vp.x, vp.y * 0.52)
	_to_zoom = clampf(minf(area.size.x / box.size.x, area.size.y / box.size.y), 0.9, 2.4)
	var cap_c: Vector2 = Game.provinces[lord["capital"]]["center"]
	# Put the capital (not just the middle of the lands) near the middle of that area.
	var focus := cap_c.lerp(box.get_center(), 0.35)
	_to_pos = focus - (area.get_center() - vp * 0.5) / _to_zoom
	_build_card(lord)
	Sound.play("turn")


func _build_card(lord: Dictionary) -> void:
	_card = PanelContainer.new()
	_card.anchor_left = 0.5
	_card.anchor_right = 0.5
	_card.anchor_top = 1.0
	_card.anchor_bottom = 1.0
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_card.offset_bottom = -8
	_card.modulate.a = 0.0
	add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_card.add_child(v)
	var cap: Dictionary = Game.provinces[lord["capital"]]
	var n := Game.province_count(lord["id"])
	var t := UIKit.label("♛ Your castle: %s" % cap["name"], 24, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(t)
	var body := UIKit.label("This is your capital, Lord %s. The lands with the shining gold edge are yours: %d %s. Tap one any time to see its people, goods and soldiers. Lost? Press My Castle or the ♛ Home button to fly back here." % [lord["name"], n, "province" if n == 1 else "provinces"], 16, UIKit.INK, HORIZONTAL_ALIGNMENT_CENTER)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.name = "Body"
	v.add_child(body)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	row.add_child(UIKit.button("How do I get richer?", func(): HelpBook.open(gs.modal_layer, "gold"), 0, 50))
	var go := UIKit.button("Begin my reign ›", finish, 220, 50)
	go.name = "IntroDone"
	row.add_child(go)
	_fit_card.call_deferred()
	resized.connect(_fit_card)


func _fit_card() -> void:
	if not is_instance_valid(_card):
		return
	var side := 0.0
	if gs.sidebar and gs.sidebar.visible and gs.sidebar.modulate.a > 0.5:
		side = gs.sidebar.get_global_rect().end.x - get_global_rect().position.x
	var room := size.x - side - 16.0
	if room < 380.0:
		side = 0.0
		room = size.x - 16.0
	var w := minf(560.0, room)
	for c in _card.get_children():
		for l in c.get_children():
			if l is Label and l.autowrap_mode != TextServer.AUTOWRAP_OFF:
				l.custom_minimum_size.x = w - 40.0
	_card.custom_minimum_size.x = w
	# Centre it in the open map right of the sidebar.
	var mid := side + (size.x - side) * 0.5
	_card.offset_left = mid - size.x * 0.5 - w * 0.5
	_card.offset_right = mid - size.x * 0.5 + w * 0.5


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	var view: MapView = gs.map_view
	if _t < SHOW_ALL:
		view.jump_to(_from_pos, _from_zoom)
		return
	var k := clampf((_t - SHOW_ALL) / FLY, 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)  # ease in and out
	# Zoom in a steady ratio (log space) so the fly-in doesn't lurch at the end.
	var z := _from_zoom * pow(_to_zoom / _from_zoom, e)
	view.jump_to(_from_pos.lerp(_to_pos, e), z)
	_card.modulate.a = clampf((_t - SHOW_ALL - FLY * 0.6) / 0.5, 0.0, 1.0)


## Ends the reveal (the button, or skipped): the glow settles to the steady gold edge.
func finish() -> void:
	if _done:
		return
	_done = true
	var view: MapView = gs.map_view
	view.jump_to(_to_pos, _to_zoom)
	_settle()
	finished.emit()
	queue_free()


func _settle() -> void:
	var view: MapView = gs.map_view
	if is_instance_valid(view):
		view.input_enabled = true
		var tw: Tween = gs.create_tween()
		tw.tween_property(view, "realm_glow", 0.0, 0.8)
	if gs.home_marker:
		var tw2: Tween = gs.create_tween()
		tw2.tween_property(gs.home_marker, "big", 0.0, 0.8)


func _exit_tree() -> void:
	# Freed without finishing (tests clear the dialogs): leave the map as normal.
	if not _done:
		_done = true
		if is_instance_valid(gs) and is_instance_valid(gs.map_view):
			gs.map_view.realm_glow = 0.0
			gs.map_view.input_enabled = true
		if is_instance_valid(gs) and gs.home_marker:
			gs.home_marker.big = 0.0
