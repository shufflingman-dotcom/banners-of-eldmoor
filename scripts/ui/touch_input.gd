class_name TouchInput
extends Node
## Phone touch helpers that run before the GUI sees a touch:
##  * a one-finger drag scrolls the list or page under the finger, even when it
##    starts on a button or text box (the press is cancelled, so nothing fires),
##    and keeps gliding a little after the finger lifts;
##  * a two-finger pinch on any menu, dialog or full screen (the turn guide,
##    the battle) zooms the whole interface in or out, and is remembered.
## On the open map the map keeps its own drag and pinch: this stays out of the way.

const SLOP := 10.0  ## screen px a finger must move before a touch becomes a drag
const MIN_SCALE := 0.7
const MAX_SCALE := 2.5
const SYNTH := "eldmoor_synthetic"

var main  ## Main, to ask whether the map is taking touches

var _touches := {}  # index -> position in window pixels
var _start_px := Vector2.ZERO
var _scroll: ScrollContainer = null
var _scrolling := false
var _acc := Vector2.ZERO  # fractional scroll not yet applied
var _vel := Vector2.ZERO  # viewport units per second, for the glide
var _last_ms := 0
var _fling: ScrollContainer = null
var _pinching := false
var _pinch_d0 := 1.0
var _pinch_s0 := 1.0
var _applied_ms := 0
var _eat_mouse := false  # swallow the emulated mouse events of a drag or pinch
var _claimed := false  # a control in group "touch_claim" (the battlefield) owns this gesture


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _px(pos: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * pos


## True when a control in the "touch_claim" group (it has
## claims_touch(pos, fingers)) wants this gesture for itself, e.g. the
## battlefield's own pinch-zoom and drag.
func _claimed_by(fingers: int) -> bool:
	for n in get_tree().get_nodes_in_group("touch_claim"):
		if not n.has_method("claims_touch"):
			continue
		for p in _touches.values():
			if n.claims_touch(get_viewport().get_final_transform().affine_inverse() * p, fingers):
				return true
	return false


## True when a pinch should zoom the interface rather than the map.
func ui_owns_pinch() -> bool:
	if main == null or main.map_view == null or not is_instance_valid(main.map_view):
		return true
	return not main.map_view.input_enabled


func _input(event: InputEvent) -> void:
	if event.has_meta(SYNTH):
		return
	if event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag:
		_on_drag(event)
	elif _eat_mouse and (event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)):
		get_viewport().set_input_as_handled()
		# Godot sends the emulated mouse release just before the finger's own release.
		if event is InputEventMouseButton and not event.pressed:
			_eat_mouse = false


func _on_touch(e: InputEventScreenTouch) -> void:
	if e.pressed:
		_touches[e.index] = _px(e.position)
		_fling = null
		if _touches.size() == 1:
			_eat_mouse = false
			_scrolling = false
			_scroll = null
			_acc = Vector2.ZERO
			_vel = Vector2.ZERO
			_start_px = _touches[e.index]
			_last_ms = Time.get_ticks_msec()
			_claimed = _claimed_by(1)
		elif _touches.size() == 2 and _claimed_by(2):
			# The battlefield zooms itself; stop any page scroll the first finger began.
			_claimed = true
			_scrolling = false
		elif _touches.size() == 2 and ui_owns_pinch():
			var pts: Array = _touches.values()
			_pinching = true
			_scrolling = false
			_pinch_d0 = maxf(pts[0].distance_to(pts[1]), 1.0)
			_pinch_s0 = Settings.effective_ui_scale()
			_cancel_press()
			get_viewport().set_input_as_handled()
		return
	_touches.erase(e.index)
	if _claimed:
		if _touches.is_empty():
			_claimed = false
		return
	if _pinching:
		get_viewport().set_input_as_handled()
		if _touches.size() < 2:
			_pinching = false
			Settings.apply_ui_scale()
			Settings.save_settings()
		return
	if _scrolling:
		get_viewport().set_input_as_handled()
		if _touches.is_empty():
			_scrolling = false
			if Time.get_ticks_msec() - _last_ms < 80 and _vel.length() > 120.0:
				_fling = _scroll


func _on_drag(e: InputEventScreenDrag) -> void:
	if not _touches.has(e.index):
		return
	_touches[e.index] = _px(e.position)
	if _claimed:
		return
	if _pinching:
		get_viewport().set_input_as_handled()
		var pts: Array = _touches.values()
		if pts.size() < 2:
			return
		var s := clampf(_pinch_s0 * pts[0].distance_to(pts[1]) / _pinch_d0, MIN_SCALE, MAX_SCALE)
		Settings.ui_scale = snappedf(s, 0.01)
		# Relaying out every menu each frame is heavy on a phone: a few times a second is plenty.
		var now := Time.get_ticks_msec()
		if now - _applied_ms > 90:
			_applied_ms = now
			Settings.apply_ui_scale()
		return
	if _touches.size() != 1:
		return
	if not _scrolling:
		if _touches[e.index].distance_to(_start_px) < SLOP:
			return
		_scroll = _scroller_under(get_viewport().gui_get_hovered_control(), _touches[e.index] - _start_px)
		if _scroll == null:
			return
		_scrolling = true
		_cancel_press()
	get_viewport().set_input_as_handled()
	if not is_instance_valid(_scroll):
		_scrolling = false
		return
	_acc -= e.relative
	var step := Vector2(int(_acc.x), int(_acc.y))
	_acc -= step
	if _scroll.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
		_scroll.scroll_horizontal += int(step.x)
	if _scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
		_scroll.scroll_vertical += int(step.y)
	var now := Time.get_ticks_msec()
	var dt := clampf((now - _last_ms) / 1000.0, 0.004, 0.1)
	_vel = _vel.lerp(-e.relative / dt, 0.4)
	_last_ms = now


func _process(delta: float) -> void:
	if _fling == null:
		return
	if not is_instance_valid(_fling) or not _fling.is_visible_in_tree() or _vel.length() < 30.0:
		_fling = null
		return
	_acc += _vel * delta
	var step := Vector2(int(_acc.x), int(_acc.y))
	_acc -= step
	_fling.scroll_horizontal += int(step.x)
	_fling.scroll_vertical += int(step.y)
	_vel *= pow(0.03, delta)


## The nearest scrollable container above `c` that can move along the drag,
## or failing that any scrollable one. Sliders keep their own drags.
func _scroller_under(c: Control, dir: Vector2) -> ScrollContainer:
	var vertical := absf(dir.y) >= absf(dir.x)
	var fallback: ScrollContainer = null
	var n: Node = c
	while n != null:
		if n is Slider or n is ScrollBar:
			return null
		if n is ScrollContainer and (n as Control).is_visible_in_tree():
			var sc := n as ScrollContainer
			var can_v := sc.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED and _room(sc.get_v_scroll_bar()) > 0.5
			var can_h := sc.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED and _room(sc.get_h_scroll_bar()) > 0.5
			if (vertical and can_v) or (not vertical and can_h):
				return sc
			if fallback == null and (can_v or can_h):
				fallback = sc
		n = n.get_parent()
	return fallback


func _room(bar: ScrollBar) -> float:
	return bar.max_value - bar.page - bar.min_value


## Lets go of whatever the finger pressed (button, text box) without firing it.
func _cancel_press() -> void:
	_eat_mouse = true
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit or f is TextEdit:
		f.release_focus()
	# A button fires on release if the finger is still "inside", and only a
	# motion updates that: move the pointer far away first, then let go there.
	var far := Vector2(-100000, -100000)
	var mv := InputEventMouseMotion.new()
	mv.button_mask = MOUSE_BUTTON_MASK_LEFT
	mv.position = far
	mv.global_position = far
	mv.set_meta(SYNTH, true)
	get_viewport().push_input(mv, true)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = false
	ev.position = far
	ev.global_position = far
	ev.set_meta(SYNTH, true)
	get_viewport().push_input(ev, true)
