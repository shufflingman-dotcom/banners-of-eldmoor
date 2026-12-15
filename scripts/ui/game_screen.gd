class_name GameScreen
extends Control
## In-game HUD: lord sidebar, province card, and all the menus.

var main
var map_view: MapView

var sidebar: Sidebar
var card: PanelContainer
var card_box: VBoxContainer
var mode_bar: PanelContainer
var mode_lbl: Label
var modal_layer: Control
var guide: TurnGuide
var guide_btn: Button
var victory_bar: VictoryBar
var home_marker: HomeMarker  # "Your castle" arrow over the capital, Home button when it's off screen
var zoom_box: VBoxContainer

var selected := -1
var move_mode := false
var _march_from_guide := false  # picking a target on the map for the turn guide's March step
var _target_layer: Control  # a tappable "Attack" / "March" button on each land the army can reach
var _target_btns := {}  # province id -> Button
var _dirty := true
var _over_shown := false
var _replaying := false  # the rival lords' turns are playing on the map


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if MapFrame.available():
		var frame := MapFrame.new()
		add_child(frame)
	_build_sidebar()
	var frame_node := get_child(0) as MapFrame
	if frame_node:
		var fit := func(): frame_node.set_left_inset(sidebar.position.x + sidebar.size.x * sidebar.scale.x if sidebar.is_visible_in_tree() else -INF)
		sidebar.resized.connect(fit)
		sidebar.item_rect_changed.connect(fit)
		sidebar.visibility_changed.connect(fit)
		fit.call_deferred()
	_build_card()
	_target_layer = Control.new()
	_target_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_target_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_target_layer)
	home_marker = HomeMarker.new()
	home_marker.gs = self
	add_child(home_marker)
	_build_mode_bar()
	_build_victory_bar()
	_build_peek_bar()
	_build_zoom_buttons()
	var hero_marks := HeroOverlay.new()
	hero_marks.view = map_view
	map_view.add_child(hero_marks)
	var siege_marks := SiegeOverlay.new()
	siege_marks.view = map_view
	map_view.add_child(siege_marks)
	_build_guide()
	if not Tutorial.is_done() and Game.human_count() == 1 and not Settings.guided_turns:
		_start_tutorial()
	modal_layer = Control.new()
	modal_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(modal_layer)
	map_view.province_tapped.connect(_on_tap)
	Game.state_changed.connect(func(): _dirty = true)
	_begin_human_turn(true)


func _process(_d: float) -> void:
	_update_cover()
	_place_dialogs()
	if _dirty:
		_dirty = false
		_refresh()
	if not _target_btns.is_empty():
		_place_target_buttons()
	if victory_bar.visible:
		_place_victory_bar()


# ------------------------------------------------------------ map cover

## HUD parts hidden while a full-screen page covers the map -> their visibility before.
var _hidden_hud := {}
var _covered := false
var _hud_off := false
var _clear_color := Color.BLACK


## True while something fills the whole screen (turn guide, battle, film, results),
## so nothing under it can be seen.
func map_covered() -> bool:
	if guide and guide.visible:
		return true
	if modal_layer == null:
		return false
	for c in modal_layer.get_children():
		if c is BattleScreen or c is Cutscene:
			return true
		if c is EndScreen:
			if c.covers_map():
				return true
		elif c.has_meta("covers_map") and c.visible:
			return true
	return false


## True once the game is over: the HUD stays away even while the final map shows.
func _game_ended() -> bool:
	return modal_layer != null and modal_layer.get_children().any(func(c): return c is EndScreen)


## Stops drawing the map (and the HUD on it) under full-screen pages. On iPhone the
## map was about half the frame time while the turn guide was up.
func _update_cover() -> void:
	var now := map_covered()
	if now != _covered:
		_covered = now
		map_view.visible = not now
		# Pause the whole map (village building, marker polling, art streaming) as well.
		map_view.process_mode = Node.PROCESS_MODE_DISABLED if now else Node.PROCESS_MODE_INHERIT
		# The notch and home-bar edges outside the page: dark wood, not the sea colour.
		if now:
			_clear_color = RenderingServer.get_default_clear_color()
			RenderingServer.set_default_clear_color(Color(0.07, 0.05, 0.03))
		else:
			RenderingServer.set_default_clear_color(_clear_color)
	var hide_hud := now or _game_ended()
	if hide_hud == _hud_off:
		return
	_hud_off = hide_hud
	if hide_hud:
		_hidden_hud.clear()
		for c in get_children():
			if c == guide or c == modal_layer or c == tutorial or c == _peek_bar or not (c is CanvasItem):
				continue
			_hidden_hud[c] = c.visible
			c.visible = false
	else:
		for c in _hidden_hud:
			if is_instance_valid(c):
				c.visible = _hidden_hud[c]
		_hidden_hud.clear()
		_dirty = true


func _exit_tree() -> void:
	if _covered:
		RenderingServer.set_default_clear_color(_clear_color)


# ------------------------------------------------------------ dialogs vs HUD

## Keeps open dialogs clear of the HUD. A centred dialog used to sit over the
## sidebar's right edge and cut its numbers in half, and the tutorial box showed
## through the dimmed backdrop. Now each dialog centres in the space right of the
## sidebar when it fits there; when it can't (phones), the sidebar fades out
## instead of being half covered. The tutorial hides while any dialog is up.
func _place_dialogs() -> void:
	if modal_layer == null:
		return
	var open := false
	var fade_sidebar := false
	var side := sidebar.get_global_rect().end.x - modal_layer.get_global_rect().position.x if sidebar.visible else 0.0
	for back in modal_layer.get_children():
		if not (back is Control) or not back.visible:
			continue
		open = true
		var center := back.get_child(0) as CenterContainer if back.get_child_count() > 0 else null
		if center == null or center.get_child_count() == 0:
			continue  # battle, film, replay...: full-screen pages hide the HUD themselves
		var want: float = (center.get_child(0) as Control).get_combined_minimum_size().x + 16.0
		var inset := side if side > 0.0 and want <= back.size.x - side else 0.0
		if not is_equal_approx(center.offset_left, inset):
			center.offset_left = inset
		if inset == 0.0 and side > 0.0:
			fade_sidebar = true
	var a := 0.0 if fade_sidebar else 1.0
	if sidebar.modulate.a != a:
		sidebar.modulate.a = a
	if is_instance_valid(tutorial):
		var show := not open and not guide.visible
		if tutorial.visible != show:
			tutorial.visible = show


# ------------------------------------------------------------ layout

func _build_sidebar() -> void:
	sidebar = Sidebar.new()
	add_child(sidebar)
	sidebar.castle_pressed.connect(_go_capital)
	sidebar.heroes_pressed.connect(_show_heroes)
	sidebar.realm_pressed.connect(_show_realm)
	sidebar.menu_pressed.connect(_show_menu)
	sidebar.end_turn_pressed.connect(_request_end_turn)


func _build_card() -> void:
	card = PanelContainer.new()
	card.anchor_left = 1.0
	card.anchor_right = 1.0
	card.anchor_top = 1.0
	card.anchor_bottom = 1.0
	card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card.offset_right = -10
	card.offset_bottom = -10
	card.custom_minimum_size = Vector2(380, 0)
	add_child(card)
	card_box = VBoxContainer.new()
	card.add_child(card_box)
	card.visible = false


func _build_zoom_buttons() -> void:
	var box := VBoxContainer.new()
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.offset_left = 252
	box.offset_bottom = -12
	add_child(box)
	zoom_box = box
	box.add_child(UIKit.button("+", func(): map_view.zoom_step(1.6), 60, 60))
	box.add_child(UIKit.button("-", func(): map_view.zoom_step(1.0 / 1.6), 60, 60))


## The full-screen Hire > Build > March guide, plus the map button that reopens it.
func _build_guide() -> void:
	guide_btn = UIKit.button("Turn Menu", func(): open_guide(0), 150, 56)
	guide_btn.tooltip_text = "Build your army, manage resources, build defences, attack"
	guide_btn.anchor_left = 1.0
	guide_btn.anchor_right = 1.0
	guide_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	guide_btn.offset_right = -10
	guide_btn.offset_top = 10
	add_child(guide_btn)
	guide = TurnGuide.new()
	guide.gs = self
	guide.visible = false
	add_child(guide)


## Opens the turn guide at a step index or key ("scouts", "hire", "build", "march", "end").
func open_guide(at = 0) -> void:
	_cancel_move()
	guide.open(at)
	map_view.input_enabled = false
	_dirty = true


func close_guide() -> void:
	guide.visible = false
	map_view.input_enabled = true
	_dirty = true


func _build_mode_bar() -> void:
	mode_bar = PanelContainer.new()
	mode_bar.anchor_left = 0.5
	mode_bar.anchor_right = 0.5
	mode_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	mode_bar.offset_top = 10
	add_child(mode_bar)
	var h := HBoxContainer.new()
	mode_bar.add_child(h)
	h.add_child(UIKit.back_button(_back_from_move))
	mode_lbl = UIKit.label("Tap ⚔ Attack to fight for a land, or ➜ to march", 20)
	mode_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mode_lbl.custom_minimum_size = Vector2(260, 0)
	mode_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(mode_lbl)
	mode_bar.visible = false


## The race-to-the-throne bar, centred over the map between the sidebar and the
## Turn Guide button. Hidden in the campaign (the sidebar shows the chapter's goal).
func _build_victory_bar() -> void:
	victory_bar = VictoryBar.new()
	victory_bar.pressed.connect(_show_realm)
	add_child(victory_bar)


func _place_victory_bar() -> void:
	var left := 0.0
	if sidebar.visible:
		left = sidebar.position.x + sidebar.size.x * sidebar.scale.x
	var right := size.x
	if guide_btn.visible:
		right = guide_btn.position.x
	var room := right - left - 16.0
	var w := clampf(room, victory_bar.custom_minimum_size.x, 460.0)
	victory_bar.size = Vector2(w, victory_bar.custom_minimum_size.y)
	victory_bar.position = Vector2(round(left + (right - left - w) * 0.5), 10).max(Vector2(4, 4))


# ------------------------------------------------------------ show me on the map

## While a message's "Show me" has the map up: what to put back afterwards.
var _peek := {}
var _peek_bar: PanelContainer
var _peek_lbl: Label


func _build_peek_bar() -> void:
	_peek_bar = PanelContainer.new()
	_peek_bar.anchor_left = 0.5
	_peek_bar.anchor_right = 0.5
	_peek_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_peek_bar.offset_top = 10
	add_child(_peek_bar)
	var h := HBoxContainer.new()
	_peek_bar.add_child(h)
	var b := UIKit.button("‹ Back to the message", end_show_on_map, 0, 48)
	b.name = "BackButton"
	h.add_child(b)
	_peek_lbl = UIKit.label("", 20, UIKit.ACCENT)
	h.add_child(_peek_lbl)
	_peek_bar.visible = false


## A message's "Show me": sets the open dialogs (and the turn guide) aside, shows
## the land on the map with its card, and a bar to go back to them. Before, it only
## moved the camera under the dialog, so on a phone or over the guide nothing happened.
func show_on_map(prov: int) -> void:
	if _peek.is_empty():
		var hidden := []
		for c in modal_layer.get_children():
			if c is CanvasItem and c.visible:
				c.visible = false
				hidden.append(c)
		_peek = {"dialogs": hidden, "guide": guide.visible, "selected": selected, "input": map_view.input_enabled}
		guide.visible = false
	_cancel_move()
	selected = prov
	_peek_lbl.text = Game.provinces[prov]["name"]
	_peek_bar.visible = true
	map_view.input_enabled = true
	map_view.focus_on(prov)
	_dirty = true


func end_show_on_map() -> void:
	if _peek.is_empty():
		return
	for c in _peek["dialogs"]:
		if is_instance_valid(c):
			c.visible = true
	guide.visible = _peek["guide"]
	selected = _peek["selected"]
	map_view.input_enabled = _peek["input"]
	_peek.clear()
	_peek_bar.visible = false
	_dirty = true


# ------------------------------------------------------------ refresh

func _me() -> Dictionary:
	return Game.lords[Game.current]


func _refresh() -> void:
	var l := _me()
	sidebar.show_lord(l)
	map_view.selected = selected
	map_view.targets = _move_targets() if move_mode else []
	map_view.refresh()
	_build_target_buttons()
	_fill_card()
	guide_btn.visible = not guide.visible and not _replaying and _peek.is_empty()
	victory_bar.visible = Game.open_rules() and not guide.visible and not _replaying and not move_mode and _peek.is_empty()
	if victory_bar.visible:
		victory_bar.refresh(Game.current)
	sidebar.visible = not guide.visible and _peek.is_empty()  # covered anyway; keeps it out of touch hit-tests
	if guide.visible:
		guide.refresh()
	if _hud_off:
		for c in _hidden_hud:
			if is_instance_valid(c):
				c.visible = false  # still under a full-screen page (see _update_cover)


func _fill_card() -> void:
	for c in card_box.get_children():
		c.queue_free()
	if selected < 0 or move_mode:
		card.visible = false  # while choosing a target the glowing lands must stay visible
		return
	card.visible = true
	var p: Dictionary = Game.provinces[selected]
	var mine: bool = p["owner"] == Game.current
	var head := HBoxContainer.new()
	card_box.add_child(head)
	var oc: Color = Game.lords[p["owner"]]["color"] if p["owner"] >= 0 else Color(0.55, 0.5, 0.45)
	var em: String = Data.faction(Game.lords[p["owner"]]["faction"])["emblem"] if p["owner"] >= 0 else "none"
	head.add_child(Banner.new(oc, em, 36))
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	head.add_child(hv)
	hv.add_child(UIKit.label(p["name"], 24, UIKit.ACCENT))
	hv.add_child(UIKit.label(Game.owner_name(p["owner"]), 15, UIKit.WOOD))
	var x := Control.new()
	x.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(x)
	head.add_child(UIKit.button("X", _deselect, 48, 44))
	card_box.add_child(UIKit.label("%s · %s people · %s" % [Data.TERRAIN[p["terrain"]]["name"], UIKit.num(p["pop"]), "No castle" if p["castle"] == 0 else Data.CASTLES[p["castle"]]["name"]], 16))
	if mine:
		card_box.add_child(UIKit.label("Food %d · Wood %d · Stone %d · Iron %d" % [p["food"], p["wood"], p["stone"], p["iron"]], 16))
	elif p["owner"] >= 0 and Diplomacy.at_peace(Game.current, p["owner"]):
		card_box.add_child(UIKit.label(Diplomacy.status_text(Game.current, p["owner"]) + " with you", 15, UIKit.WOOD))
	DiplomacyUI.fill_card(self, p, card_box)
	if p["owner"] >= 0 and p["owner"] == Game.showdown:
		card_box.add_child(_note("⚔ Near victory: every other lord has banded together against %s." % ("you" if p["owner"] == Game.current else Game.lords[p["owner"]]["name"]), 15, UIKit.ACCENT))
	if Game.shaken(p["owner"]) > 0:
		card_box.add_child(_note(_shaken_text(p["owner"]), 15, UIKit.ACCENT))
	var hero := Heroes.at(p["id"])
	if hero >= 0:
		var hl := UIKit.label("★ " + Heroes.display_name(Game.heroes[hero]), 16, UIKit.ACCENT)
		hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hl.custom_minimum_size = Vector2(340, 0)
		card_box.add_child(hl)
		var sk := Heroes.skills_text(Game.heroes[hero])
		if sk != "":
			var sl := UIKit.label("Skills: " + sk, 14, UIKit.WOOD)
			sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sl.custom_minimum_size = Vector2(340, 0)
			card_box.add_child(sl)
	var army: Dictionary = p["army"]
	if not mine and map_view.is_fogged(p["id"]):
		card_box.add_child(UIKit.label("Hidden in the mist: you can't see its soldiers.", 16, UIKit.WOOD))
	elif Battle.total(army) == 0:
		card_box.add_child(UIKit.label("No soldiers here." if p["owner"] >= 0 else "Unguarded.", 16, UIKit.WOOD))
	else:
		var flow := HFlowContainer.new()
		flow.custom_minimum_size = Vector2(340, 0)
		flow.add_theme_constant_override("h_separation", 10)
		for k in army:
			var cell := HBoxContainer.new()
			cell.add_theme_constant_override("separation", 4)
			var pic := UnitPortrait.new("", k, 34)
			pic.tooltip_text = Data.unit_any(k)["name"]
			cell.add_child(pic)
			cell.add_child(UIKit.label(str(army[k]), 18))
			flow.add_child(cell)
		card_box.add_child(flow)
		if mine and p["moved"]:
			var ml := UIKit.label(_moved_text(p), 14, UIKit.WOOD)
			ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ml.custom_minimum_size = Vector2(340, 0)
			card_box.add_child(ml)
	if mine and _peek.is_empty():
		var row := HBoxContainer.new()
		card_box.add_child(row)
		row.add_child(UIKit.button("Sell", _show_sell, 70))
		row.add_child(UIKit.button("Army", _show_hire, 80))
		row.add_child(UIKit.button("Defences", _show_build, 100))
		var mv := UIKit.button("Attack", _start_move, 90)
		mv.disabled = p["moved"] or Battle.total(army) == 0 or Siege.is_besieged(p)
		row.add_child(mv)
	elif not mine and _peek.is_empty() and not _replaying:
		_fill_attack(p)


# ------------------------------------------------------------ tap a land to attack it

## Which of your armies is picked to attack each land from its card (target id -> source id).
var _attack_from := {}


## Your armies that could attack `p` right now: lands of yours next to it with
## soldiers that have not marched and are not shut in by a siege. Strongest first.
func attackers_of(p: Dictionary) -> Array:
	var out := []
	for n in p["neighbors"]:
		var q: Dictionary = Game.provinces[n]
		if q["owner"] == Game.current and not q["moved"] and Battle.total(q["army"]) > 0 and not Siege.is_besieged(q):
			out.append(q)
	out.sort_custom(func(a, b): return Battle.total(a["army"]) > Battle.total(b["army"]))
	return out


## The bottom of an enemy or unclaimed land's card: a big Attack button with the
## army that will go (the strongest one next door; "Other army" swaps it), or, when
## no army can reach it, why not in plain words and what to do instead.
func _fill_attack(p: Dictionary) -> void:
	var s := Siege.of(p)
	if not s.is_empty() and int(s["lord"]) == Game.current:
		return  # your own siege camp: its card already has Storm / Lift siege
	var srcs := attackers_of(p)
	if srcs.is_empty():
		card_box.add_child(_note(_why_no_attack(p), 15, UIKit.ACCENT))
		var way := _way_toward(p)
		if way.size() == 2 and way[1] != p["id"]:
			var step: Dictionary = Game.provinces[way[1]]
			var sb := UIKit.button("Show me: %s" % step["name"], func():
				_on_tap(step["id"])
				map_view.focus_on(step["id"]), 0, 48)
			sb.name = "AttackWayButton"
			card_box.add_child(sb)
		return
	var pick: int = _attack_from.get(p["id"], srcs[0]["id"])
	var src: Dictionary = srcs[0]
	for q in srcs:
		if q["id"] == pick:
			src = q
	var verb := "Attack"
	if Siege.can_besiege(Game.current, p):
		verb = "Attack or besiege"
	var b := UIKit.button("⚔ %s %s" % [verb, p["name"]], func(): _show_move_dialog(p["id"], src["id"]), 0, 56)
	b.name = "TapAttackButton"
	b.add_theme_font_size_override("font_size", 20)
	UIKit.hostile(b)
	card_box.add_child(b)
	var row := HBoxContainer.new()
	card_box.add_child(row)
	var from := _note("From %s with %s men" % [src["name"], UIKit.num(Battle.total(src["army"]))], 15, UIKit.WOOD, 200)
	from.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(from)
	if srcs.size() > 1:
		var i := srcs.find(src)
		var nxt: Dictionary = srcs[(i + 1) % srcs.size()]
		var ob := UIKit.small_button("Other army ›", func():
			_attack_from[p["id"]] = nxt["id"]
			_dirty = true)
		ob.name = "OtherArmyButton"
		row.add_child(ob)


## Why none of your armies can attack `p` this season.
func _why_no_attack(p: Dictionary) -> String:
	var mine_next: Array = p["neighbors"].filter(func(n): return Game.provinces[n]["owner"] == Game.current)
	if mine_next.is_empty():
		var way := _way_toward(p)
		if way.is_empty():
			return "Too far: none of your lands border %s, and there is no way there over land." % p["name"]
		var first: String = Game.provinces[way[1]]["name"]
		if way[0] > 2:
			return "Too far: none of your lands border %s. It lies %d lands from your realm, so conquer your way there, starting with %s." % [p["name"], way[0], first]
		return "Too far: none of your lands border %s. Take %s first (it lies in between), then attack from there." % [p["name"], first]
	var empty := []
	var marched := []
	var besieged := []
	for n in mine_next:
		var q: Dictionary = Game.provinces[n]
		if Siege.is_besieged(q):
			besieged.append(q["name"])
		elif Battle.total(q["army"]) == 0:
			empty.append(q["name"])
		else:
			marched.append(q["name"])
	var bits := []
	if not marched.is_empty():
		bits.append("the army in %s has already marched this season" % _names(marched))
	if not empty.is_empty():
		bits.append("%s %s no soldiers (hire some there)" % [_names(empty), "has" if empty.size() == 1 else "have"])
	if not besieged.is_empty():
		bits.append("%s %s under siege" % [_names(besieged), "is" if besieged.size() == 1 else "are"])
	return "No army can attack %s this season: %s." % [p["name"], "; ".join(bits)]


func _names(a: Array) -> String:
	if a.size() <= 1:
		return "".join(a)
	return ", ".join(a.slice(0, a.size() - 1)) + " and " + a[-1]


## The shortest way over land from your realm to `p`: [lands from your nearest
## land, the first land to take]. Empty if nothing of yours connects to it.
func _way_toward(p: Dictionary) -> Array:
	var prev := {p["id"]: -1}
	var queue := [p["id"]]
	while not queue.is_empty():
		var cur: int = queue.pop_front()
		for n in Game.provinces[cur]["neighbors"]:
			if prev.has(n):
				continue
			prev[n] = cur
			if Game.provinces[n]["owner"] == Game.current:
				# Walk back towards `p`: the land right after yours is the first to take.
				var steps := 1
				var c := cur
				while prev[c] != -1:
					steps += 1
					c = prev[c]
				return [steps, cur]
			queue.append(n)
	return []


func _moved_text(p: Dictionary) -> String:
	if p.get("snowbound", false):
		return "❄ These troops marched through the winter snow. They are snowbound and cannot march next season."
	if p.get("snow_rest", false):
		return "❄ Snowbound: these troops are still digging out of the winter snow. They can march again next season."
	return "These troops have marched this season."


# ------------------------------------------------------------ map interaction

## While choosing where to march, every reachable land gets a big labelled button
## on the map ("⚔ Attack Keloburn" / "➜ Valmark"), so targets are obvious and
## easy to hit with a thumb, even where the map's glow can't be drawn.
func _build_target_buttons() -> void:
	var want: Array = _move_targets() if move_mode else []
	if want.size() == _target_btns.size() and want.all(func(t): return _target_btns.has(t)):
		return
	for b in _target_btns.values():
		b.queue_free()
	_target_btns.clear()
	for t in want:
		var p: Dictionary = Game.provinces[t]
		var hostile: bool = p["owner"] != Game.current
		var b := UIKit.button(("⚔ Attack %s" if hostile else "➜ %s") % p["name"], func(): _on_tap(t), 0, 50)
		b.add_theme_font_size_override("font_size", 17)
		if hostile:
			UIKit.hostile(b)
		b.tooltip_text = "%s · %s" % [p["name"], Game.owner_name(p["owner"])]
		_target_layer.add_child(b)
		_target_btns[t] = b
	_place_target_buttons()


func _place_target_buttons() -> void:
	var off := get_global_rect().position
	for t in _target_btns:
		var b: Button = _target_btns[t]
		var at := map_view.world_to_screen(Game.provinces[t]["center"]) - off
		# Keep every button fully on screen and out of the phone's notch, corners and home bar
		# (this control is already inside the safe area), even while the camera is still gliding.
		var p := at - b.size * 0.5
		p = p.clamp(Vector2(4, 4), (size - b.size - Vector2(4, 4)).max(Vector2(4, 4)))
		b.position = p.round()

func _on_tap(id: int) -> void:
	if move_mode:
		if id in _move_targets():
			_show_move_dialog(id)
		elif id == selected:
			_back_from_move()
		return
	if id != selected:
		Sound.play("select", 0.05)
	selected = id
	_dirty = true
	# Your own castle: show what the realm makes (its card stays open behind).
	if id == _me()["capital"] and Game.provinces[id]["owner"] == Game.current and _peek.is_empty():
		show_income()


func _deselect() -> void:
	selected = -1
	_cancel_move()
	_dirty = true


func _move_targets() -> Array:
	if selected < 0:
		return []
	return Game.provinces[selected]["neighbors"]


func _start_move() -> void:
	move_mode = true
	mode_bar.visible = true
	card.visible = false
	_dirty = true


func _cancel_move() -> void:
	move_mode = false
	mode_bar.visible = false
	_dirty = true


## The March step of the turn guide sends you here: the map, zoomed so the
## army and every land it can reach are in view, glowing to be tapped.
func pick_target_on_map(src: int) -> void:
	close_guide()
	selected = src
	_march_from_guide = true
	map_view.frame_provinces(src, Game.provinces[src]["neighbors"])
	_start_move()


## Back out of choosing a target: to the turn guide if it sent us, else the map.
func _back_from_move() -> void:
	_cancel_move()
	if _march_from_guide:
		_march_from_guide = false
		open_guide("march")


## After an army marched or fought for the guide, carry on with the March step.
func _resume_guide_march() -> void:
	if _march_from_guide:
		_march_from_guide = false
		if Game.winner == -1:
			open_guide("march")


func _go_capital(wealth := true) -> void:
	var cap: int = _me()["capital"]
	selected = cap
	map_view.focus_on(cap)
	_dirty = true
	if wealth:
		show_income()


## The realm's wealth: what each land makes a season, and what taking more would add.
func show_income() -> void:
	for c in modal_layer.get_children():
		if c.has_meta("income_screen"):
			return
	map_view.input_enabled = false
	IncomeScreen.open(self)


# ------------------------------------------------------------ dialogs

## A dialog over the map. Its Back button closes it (or runs on_back(backdrop)).
func _modal(title: String, width := 560, on_back := Callable(), with_back := true) -> Array:
	map_view.input_enabled = false
	var m := UIKit.modal(modal_layer, title, Vector2(width, 0), on_back if on_back.is_valid() else _close, with_back)
	return m


func _close(back: Control) -> void:
	back.queue_free()
	map_view.input_enabled = not guide.visible
	_dirty = true


func _show_sell() -> void:
	var p: Dictionary = Game.provinces[selected]
	var m := _modal("Sell Food & Raw Materials — %s" % p["name"], 640)
	var v: VBoxContainer = m[1]
	var need := int(ceil(Game.food_upkeep(p["army"]) + p["pop"] * 0.03))
	v.add_child(UIKit.label("Your people and soldiers here eat about %d food a season." % need, 16, UIKit.WOOD))
	v.add_child(_wrap_to(UIKit.label("Goods are made by each land every season. Selling turns what you can spare into gold for your treasury.", 15, UIKit.WOOD), 580))
	var counters := {}
	var total_lbl := UIKit.label("", 22, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	var upd := func():
		var g := 0
		for r in counters:
			g += counters[r].value * Data.SELL_PRICE[r]
		total_lbl.text = "Sale value: %d gold" % g
	for r in Data.RESOURCES:
		var row := HBoxContainer.new()
		var rname := UIKit.label("%s (%d)  %dg each" % [r.capitalize(), p[r], Data.SELL_PRICE[r]], 18)
		rname.custom_minimum_size = Vector2(200, 0)
		row.add_child(rname)
		var c := Counter.new(p[r])
		c.changed.connect(func(_v): upd.call())
		counters[r] = c
		row.add_child(c)
		v.add_child(row)
	v.add_child(total_lbl)
	upd.call()
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(btns)
	btns.add_child(UIKit.button("Cancel", func(): _close(m[0]), 160))
	btns.add_child(HelpBook.button(modal_layer, "goods", "? Help"))
	btns.add_child(UIKit.button("Sell", func():
		var sold := 0
		for r in counters:
			sold += Game.sell(p, r, counters[r].value)
		if sold > 0:
			Sound.play("coins")
		_close(m[0]), 160))


func _show_hire() -> void:
	var p: Dictionary = Game.provinces[selected]
	var m := _modal("Hire Troops — %s" % p["name"], 720)
	fill_hire(m[1], p, func(): _close(m[0]), func(): _close(m[0]))


## Builds the hire controls for province `p` into `v`. `done` runs after a
## hire; `cancel` (if valid) adds a Cancel button. Shared by the Hire dialog
## and the turn guide.
func fill_hire(v: VBoxContainer, p: Dictionary, done: Callable, cancel := Callable()) -> void:
	var lord := _me()
	var fid: String = lord["faction"]
	var info := UIKit.label("", 18, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(info)
	var counters := {}
	var cost_lbl := UIKit.label("", 22, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	var hire_btn := UIKit.button("Hire", func(): pass, 160)
	var upd := func():
		var g := 0
		var iron := 0
		var men := 0
		for uid in counters:
			var c := Game.hire_cost(fid, uid, counters[uid].value)
			g += c["gold"]
			iron += c["iron"]
			men += counters[uid].value
		cost_lbl.text = "Cost: %s gold, %s iron, %s men" % [UIKit.num(g), UIKit.num(iron), UIKit.num(men)]
		hire_btn.disabled = men == 0 or g > lord["gold"] or iron > p["iron"] or men > Game.max_recruits(p)
	info.text = "Treasury %s gold · Iron here %s · Men willing to serve %s" % [UIKit.num(lord["gold"]), UIKit.num(p["iron"]), UIKit.num(Game.max_recruits(p))]
	# Phones: the counter goes under the unit's name instead of beside it.
	var narrow := get_viewport_rect().size.x < 1100.0
	for u in Data.faction(fid)["units"]:
		var row := HBoxContainer.new()
		var line: BoxContainer = row
		if narrow:
			line = VBoxContainer.new()
			line.add_theme_constant_override("separation", 2)
			line.add_child(row)
		row.add_child(UnitPortrait.new(fid, u["id"], 44 if narrow else 52))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.custom_minimum_size = Vector2(180 if narrow else 250, 0)
		# Expand so every row's counter lines up, however long the stat line is.
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(UIKit.label("%s  (have %d)" % [u["name"], p["army"].get(u["id"], 0)], 18))
		var iron_txt := "" if u["iron"] == 0 else " + %d iron" % u["iron"]
		col.add_child(_wrap(UIKit.label("%s · %dg%s · Atk %s Def %s%s" % [Data.ROLE_NAMES[u["role"]], u["gold"], iron_txt, u["atk"], u["def"], "" if u["rng"] == 0 else " Rng %s" % u["rng"]], 13, UIKit.WOOD)))
		row.add_child(col)
		var afford := mini(Game.max_recruits(p), int(lord["gold"] / u["gold"]))
		if u["iron"] > 0:
			afford = mini(afford, int(p["iron"] / u["iron"]))
		var c := Counter.new(afford)
		c.changed.connect(func(_v): upd.call())
		counters[u["id"]] = c
		if narrow:
			c.size_flags_horizontal = Control.SIZE_SHRINK_END
			line.add_child(c)
		else:
			row.add_child(c)
		v.add_child(line)
	v.add_child(cost_lbl)
	upd.call()
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(btns)
	if cancel.is_valid():
		btns.add_child(UIKit.button("Cancel", cancel, 160))
	hire_btn.pressed.connect(func():
		Sound.play("hire")
		for uid in counters:
			if counters[uid].value > 0:
				Game.hire(p, uid, counters[uid].value)
		done.call())
	btns.add_child(hire_btn)
	if cancel.is_valid():  # the guide's Hire step has its own help button
		btns.add_child(HelpBook.button(modal_layer, "army", "? Help"))


func _wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## A wrapped note at a set width (labels that wrap need one inside dialogs).
func _note(text: String, size: int, color: Color, width := 340) -> Label:
	var l := _wrap(UIKit.label(text, size, color))
	l.custom_minimum_size = Vector2(width, 0)
	return l


func _shaken_text(lord_id: int) -> String:
	var n := Game.shaken(lord_id)
	var who := "Your realm is" if lord_id == Game.current else "This realm is"
	return "%s shaken by the fall of its capital: defenders fight at three-quarters strength for %d more %s." % [who, n, "turn" if n == 1 else "turns"]


func _show_build() -> void:
	var p: Dictionary = Game.provinces[selected]
	var m := _modal("Fortify %s" % p["name"])
	fill_build(m[1], p, func(): _close(m[0]))
	m[1].add_child(UIKit.button("Close", func(): _close(m[0])))


## Builds the castle-upgrade controls for `p` into `v`; `done` runs after building.
## Says in plain words what a castle does, what it costs, what is still missing and
## where that comes from (HelpBook "build" has the whole story).
func fill_build(v: VBoxContainer, p: Dictionary, done: Callable) -> void:
	var cur: Dictionary = Data.CASTLES[p["castle"]]
	var wrap_w := 520.0
	v.add_child(UIKit.label("Defences here: %s" % ("none yet" if p["castle"] == 0 else cur["name"]), 20))
	if p["castle"] >= Data.CASTLES.size() - 1:
		v.add_child(UIKit.label("This is already the mightiest fortress in the land.", 18, UIKit.WOOD))
		v.add_child(HelpBook.button(modal_layer, "build"))
		return
	var nx: Dictionary = Data.CASTLES[p["castle"] + 1]
	v.add_child(UIKit.label("Build a %s" % nx["name"], 24, UIKit.ACCENT))
	v.add_child(_wrap_to(UIKit.label("Its soldiers defend x%.2f harder, its taxes rise %d%% and it has room for %s more people." % [nx["def"], int(round((nx["tax"] - 1.0) * 100)), UIKit.num(60 * Data.SCALE)], 16, UIKit.WOOD), wrap_w))
	# What it costs, and what you have: gold from the treasury, materials from this land's stores.
	var grid := GridContainer.new()
	grid.columns = 3
	v.add_child(grid)
	var missing := []
	for r in ["gold", "wood", "stone", "iron"]:
		var need: int = nx[r]
		if need <= 0:
			continue
		var have: int = _me()["gold"] if r == "gold" else p[r]
		var ok := have >= need
		grid.add_child(UIKit.label(("✓ " if ok else "✗ ") + r.capitalize(), 17, UIKit.INK if ok else UIKit.ACCENT))
		grid.add_child(UIKit.label("needs %s" % UIKit.num(need), 17))
		grid.add_child(UIKit.label("you have %s%s" % [UIKit.num(have), "" if r == "gold" else " here"], 17, UIKit.WOOD))
		if not ok:
			missing.append([r, need - have])
	for mm in missing:
		v.add_child(_wrap_to(UIKit.label("• %s more %s: %s." % [UIKit.num(mm[1]), mm[0], _where_from(mm[0], p)], 15, UIKit.WOOD), wrap_w))
	# Missing wood, stone or iron can be bought from merchants with gold.
	var short := Game.build_shortfall(p)
	var buy_cost := Game.shortfall_cost(p)
	var buying := not Game.can_build(p) and not short.is_empty()
	if buying:
		var bits := []
		for r in short:
			bits.append("%s %s" % [UIKit.num(short[r]), r])
		var total: int = nx["gold"] + buy_cost
		var txt := "Or buy the missing %s from merchants for %s gold (castle and materials together: %s gold)." % [" and ".join(bits), UIKit.num(buy_cost), UIKit.num(total)]
		if not Game.can_build_buying(p):
			txt += " You have %s." % UIKit.num(_me()["gold"])
		v.add_child(_wrap_to(UIKit.label(txt, 16, UIKit.INK), wrap_w))
	var row := HBoxContainer.new()
	v.add_child(row)
	var b: Button
	if buying:
		b = UIKit.button("Buy & Build (%s gold)" % UIKit.num(nx["gold"] + buy_cost), func():
			if Game.build_buying(p):
				Sound.play("coins")
				Sound.play("build")
			done.call(), 200)
		b.name = "BuyBuild"
		b.disabled = not Game.can_build_buying(p)
	else:
		b = UIKit.button("Build", func():
			if Game.build(p):
				Sound.play("build")
			done.call(), 200)
		b.disabled = not Game.can_build(p)
	row.add_child(b)
	row.add_child(HelpBook.button(modal_layer, "build"))


## Plain words on where more of a resource comes from, for the land `p`.
func _where_from(r: String, p: Dictionary) -> String:
	if r == "gold":
		return "your lands pay %s in taxes each season, and Sell turns spare goods into gold" % UIKit.num(HelpBook.taxes_per_season(Game.current))
	var makes := int(Data.TERRAIN[p["terrain"]][r] * p["pop"] / 100.0)
	var src: String = {"wood": "forests", "stone": "hills and mountains", "iron": "mountains and hills"}[r]
	var land: String = Data.TERRAIN[p["terrain"]]["name"].to_lower()
	if makes <= 0:
		return "this %s land makes none (%s do), so buy it below for %d gold each" % [land, src, Data.BUY_PRICE[r]]
	var turns := ceili(float(maxi(0, Data.CASTLES[p["castle"] + 1][r] - p[r])) / makes)
	if turns <= 6:
		return "this land makes about %s a season, so about %d %s" % [UIKit.num(makes), turns, "season" if turns == 1 else "seasons"]
	return "this %s land makes only about %s a season (%s make far more), or buy it below for %d gold each" % [land, UIKit.num(makes), src, Data.BUY_PRICE[r]]


func _wrap_to(l: Label, w: float) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = minf(w, get_viewport_rect().size.x - 120.0)
	return l


func _show_move_dialog(target: int, from := -1) -> void:
	if from < 0:
		from = selected
	var src: Dictionary = Game.provinces[from]
	var dst: Dictionary = Game.provinces[target]
	var hostile: bool = dst["owner"] != Game.current
	var relief: bool = not hostile and Siege.is_besieged(dst)
	var besiege: bool = hostile and Siege.can_besiege(Game.current, dst)
	var breaks_word: bool = hostile and dst["owner"] >= 0 and Diplomacy.at_peace(Game.current, dst["owner"])
	var title := "Attack %s" if hostile else ("Break the siege of %s" if relief else "March to %s")
	var m := _modal(title % dst["name"], 680)
	var v: VBoxContainer = m[1]
	if hostile:
		var dm := Battle.total(dst["army"])
		v.add_child(UIKit.label("Your army marches from %s." % src["name"], 16, UIKit.INK))
		v.add_child(UIKit.label("Held by %s with about %d defenders%s." % [Game.owner_name(dst["owner"]), dm if dm > 0 else int(dst["pop"] / 8.0), "" if dst["castle"] == 0 else " behind a " + Data.CASTLES[dst["castle"]]["name"]], 16, UIKit.WOOD))
		for note in DiplomacyUI.attack_notes(Game.current, dst):
			var nl := UIKit.label(note, 15, UIKit.ACCENT)
			nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			nl.custom_minimum_size = Vector2(560 if get_viewport_rect().size.x < 1100.0 else 640, 0)
			v.add_child(nl)
		if Game.shaken(dst["owner"]) > 0:
			v.add_child(_note(_shaken_text(dst["owner"]), 15, UIKit.ACCENT, 600))
	elif relief:
		var rl := UIKit.label(Siege.describe(dst) + " Your army will fight the camp in the open, with no walls on either side.", 15, UIKit.ACCENT)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rl.custom_minimum_size = Vector2(560 if get_viewport_rect().size.x < 1100.0 else 640, 0)
		v.add_child(rl)
	if Game.is_winter():
		var wl := UIKit.label("❄ Winter: troops who march now are snowbound and cannot march again next season (unless a Pathfinder hero leads them).", 15, UIKit.ACCENT)
		wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		wl.custom_minimum_size = Vector2(520, 0)
		v.add_child(wl)
	var counters := {}
	var hero_go := [0]
	# The big button comes first, so nobody has to scroll to find it: every soldier
	# is already picked, and the counters below are only for sending fewer.
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(btns)
	btns.add_child(UIKit.button("Cancel", func(): _close(m[0]), 160))
	var go := func(siege: bool):
		var troops := {}
		for k in counters:
			if counters[k].value > 0:
				troops[k] = counters[k].value
		if troops.is_empty():
			return
		_close(m[0])
		_cancel_move()
		Sound.play("march")
		if breaks_word:
			Diplomacy.betray(Game.current, dst["owner"])
		if siege:
			Siege.start(Game.current, src, dst, troops)
			src["moved"] = true
			selected = target
			_dirty = true
			_resume_guide_march()
			return
		var b := Game.move_army(src, dst, troops, hero_go[0])
		if b != null:
			_run_battle(b)
		else:
			selected = target
			_dirty = true
			_resume_guide_march()
	var attack_txt := "Attack!"
	if besiege:
		attack_txt = "Storm the walls!"
	elif relief:
		attack_txt = "Attack the camp!"
	elif not hostile:
		attack_txt = "March"
	if breaks_word:
		attack_txt = "Break my word: " + attack_txt
	btns.add_child(UIKit.button(attack_txt, func(): go.call(false), 160))
	if besiege:
		var n := Siege.turns_needed(dst)
		btns.add_child(UIKit.button("Lay siege (%d season%s)" % [n, "" if n == 1 else "s"], func(): go.call(true), 160))
	for k in src["army"]:
		var row := HBoxContainer.new()
		row.add_child(UnitPortrait.new("", k, 40))
		var l := UIKit.label(Data.unit_any(k)["name"], 18)
		l.custom_minimum_size = Vector2(150 if get_viewport_rect().size.x < 1100.0 else 220, 0)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(l)
		var c := Counter.new(src["army"][k], src["army"][k])
		counters[k] = c
		row.add_child(c)
		v.add_child(row)
	var hero := Heroes.at(src["id"])
	if hero >= 0 and not (not hostile and Heroes.at(dst["id"]) != -1):
		hero_go[0] = 1
		var hn: String = Heroes.def(Game.heroes[hero]["key"])["name"]
		var hb := UIKit.button("", func(): pass, 0, 48)
		var upd_h := func(): hb.text = ("★ %s leads this army" if hero_go[0] == 1 else "%s stays behind") % hn
		hb.pressed.connect(func():
			hero_go[0] = 1 - hero_go[0]
			upd_h.call())
		upd_h.call()
		v.add_child(hb)


func _run_battle(b: Battle) -> void:
	map_view.input_enabled = false
	var bs := BattleScreen.new(b)
	modal_layer.add_child(bs)
	bs.done.connect(func(bt):
		map_view.input_enabled = not guide.visible
		Game.conclude_battle(bt)
		selected = bt.province_id
		_dirty = true
		Game.chronicle.clear()
		_check_game_over()
		if Game.winner == -1:
			_show_announcements()
		_resume_guide_march()
		_show_hero_picks())


func _show_heroes() -> void:
	var lord := _me()
	var m := _modal("Heroes of %s" % lord["house"], 700)
	var v: VBoxContainer = m[1]
	var mine := Heroes.of_lord(lord["id"])
	var back := Heroes.recovering(lord["id"])
	if back > 0:
		var sd: Dictionary = Heroes.def(Game.heroes[Heroes.signature_of(lord["id"])]["key"])
		v.add_child(UIKit.label("%s is recovering from wounds and returns to your capital in %d season%s." % [sd["name"], back, "" if back == 1 else "s"], 17, UIKit.ACCENT))
	elif mine.is_empty():
		v.add_child(UIKit.label("No heroes ride under your banner.", 18, UIKit.WOOD))
	for idx in mine:
		var h: Dictionary = Game.heroes[idx]
		var d := Heroes.def(h["key"])
		var row := HBoxContainer.new()
		v.add_child(row)
		var pic := Heroes.art(h["key"])
		if pic != null:
			var tr := TextureRect.new()
			tr.texture = pic
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.custom_minimum_size = Vector2(72, 72)
			row.add_child(tr)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		col.add_child(UIKit.label("%s, %s" % [d["name"], d["title"]], 19))
		var to_next := Heroes.xp_to_next(h)
		var next_txt := "top level" if to_next < 0 else "%d renown to level %d" % [to_next, h["level"] + 1]
		col.add_child(UIKit.label("Level %d · %s" % [h["level"], next_txt], 16, UIKit.ACCENT))
		var info := UIKit.label("%s: %s · at %s" % [Heroes.trait_info(h["key"])["name"], Heroes.trait_info(h["key"])["desc"], Game.provinces[h["prov"]]["name"]], 13, UIKit.WOOD)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.custom_minimum_size = Vector2(520, 0)
		col.add_child(info)
		for sid in h.get("skills", []):
			var si := Heroes.skill_info(sid)
			var sl := UIKit.label("✦ %s: %s" % [si["name"], si["desc"]], 13, UIKit.INK)
			sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sl.custom_minimum_size = Vector2(520, 0)
			col.add_child(sl)
		if not h.get("picks", []).is_empty():
			row.add_child(UIKit.button("Learn skill", func():
				_close(m[0])
				_show_hero_picks(), 130, 48))
		row.add_child(UIKit.button("Find", func():
			_close(m[0])
			selected = h["prov"]
			map_view.focus_on(h["prov"])
			_dirty = true, 90, 48))
	var how := UIKit.label("Every hero gives their army +5% per level. Battles earn renown (most for beating a rival lord's army), and each new level teaches a skill. A fallen hero is gone for good, so keep your veterans alive." if not Game.campaign.is_empty() else "Every army is led by its race's own hero. Their level adds +5%% per level to the troops they lead, battles earn renown (most for beating a rival lord's army), and each new level teaches a skill. If they fall, they are only wounded and return to your capital %d seasons later." % Heroes.SIGNATURE_RETURN, 14, UIKit.WOOD)
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.custom_minimum_size = Vector2(560, 0)
	v.add_child(how)
	var avail := Heroes.available_for(lord["id"])
	if mine.size() < int(Heroes.data()["max_per_lord"]) and not avail.is_empty():
		v.add_child(UIKit.label("Summon a hero to your capital for %d gold:" % Heroes.hire_cost(lord["id"]), 18, UIKit.ACCENT))
		for d in avail:
			var row := HBoxContainer.new()
			v.add_child(row)
			var l := UIKit.label("%s, %s · %s" % [d["name"], d["title"], Heroes.data()["traits"][d["trait"]]["desc"]], 14)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.custom_minimum_size = Vector2(500, 0)
			row.add_child(l)
			var b := UIKit.button("Summon", func():
				Heroes.hire(lord["id"], d["key"])
				Sound.play("hire")
				_close(m[0])
				_show_heroes(), 110, 48)
			b.disabled = not Heroes.can_hire(lord["id"])
			row.add_child(b)
		if Heroes.at(lord["capital"]) != -1:
			v.add_child(UIKit.label("A hero is already at your capital. March them out to make room.", 14, UIKit.WOOD))
	v.add_child(UIKit.button("Close", func(): _close(m[0])))


## Asks the player to pick a skill for each hero who levelled up, one dialog each.
func _show_hero_picks() -> void:
	if Game.winner != -1 or Game.is_ai(Game.current):
		return
	var waiting := Heroes.pending_picks(Game.current)
	if waiting.is_empty():
		return
	var idx: int = waiting[0]
	var h: Dictionary = Game.heroes[idx]
	var d := Heroes.def(h["key"])
	var m := _modal("%s reached level %d!" % [d["name"], h["level"]], 620, Callable(), false)
	var v: VBoxContainer = m[1]
	var sub := UIKit.label("Choose a skill to learn. It stays with them for as long as they live.", 16, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size = Vector2(520, 0)
	v.add_child(sub)
	for sid in h["picks"][0]:
		var si := Heroes.skill_info(sid)
		var b := UIKit.button("%s\n%s" % [si["name"], si["desc"]], func():
			Heroes.choose_skill(idx, sid)
			Sound.play("hire")
			_close(m[0])
			_show_hero_picks(), 0, 76)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.x = 520
		v.add_child(b)


## Shows random events waiting for the current human lord, one modal each.
func _show_pending_events() -> void:
	var mine := Game.pending_events.filter(func(e): return e["lord"] == Game.current)
	Game.pending_events = Game.pending_events.filter(func(e): return e["lord"] != Game.current)
	for pe in mine:
		var e := Events.by_id(pe["id"])
		# Back on a choice means the option that costs nothing ("Refuse", "Send them away").
		var free_choice := -1
		if e.has("choices"):
			for ci in e["choices"].size():
				if Events.cost_of(e["choices"][ci]) == 0:
					free_choice = ci
		var on_back := Callable()
		if free_choice >= 0:
			on_back = func(bk):
				var res := Events.choose(e, Game.current, pe["prov"], free_choice)
				if res != "":
					Game.chronicle.append(e["title"] + ": " + res)
				_close(bk)
		var m := _modal(e["title"], 560, on_back, not e.has("choices") or free_choice >= 0)
		var v: VBoxContainer = m[1]
		var t := UIKit.label(Events.describe(e, pe["prov"]), 18)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size = Vector2(520, 0)
		v.add_child(t)
		if pe["prov"] >= 0:
			v.add_child(UIKit.button("Show me", func(): show_on_map(pe["prov"]), 0, 48))
		if e.has("choices"):
			for i in e["choices"].size():
				var c: Dictionary = e["choices"][i]
				var b := UIKit.button(c["label"].replace("{gold}", UIKit.num(Events.cost_of(c))), func():
					var res := Events.choose(e, Game.current, pe["prov"], i)
					if Events.cost_of(c) > 0:
						Sound.play("coins")
					if res != "":
						Game.chronicle.append(e["title"] + ": " + res)
					_close(m[0]))
				b.disabled = _me()["gold"] < Events.cost_of(c)
				v.add_child(b)
		else:
			if pe.get("result", "") != "":
				var r := UIKit.label(pe["result"], 16, UIKit.ACCENT if e.get("good", false) else UIKit.WOOD)
				r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				r.custom_minimum_size = Vector2(520, 0)
				v.add_child(r)
			v.add_child(UIKit.button("So be it", func(): _close(m[0])))


func _show_realm() -> void:
	var m := _modal("The Realm of Eldmoor", 640)
	var v: VBoxContainer = m[1]
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(top)
	var scouts := UIKit.button("Scouts' Report", func(): ScoutsReport.open(self), 0, 52)
	scouts.name = "ScoutsButton"
	top.add_child(scouts)
	top.add_child(UIKit.button("Diplomacy: truces, alliances, tribute", func():
		_close(m[0])
		DiplomacyUI.open(self), 0, 52))
	var grid := GridContainer.new()
	grid.columns = 5
	v.add_child(grid)
	for h in ["", "Lord", "Provinces", "Men", "Gold"]:
		grid.add_child(UIKit.label(h, 16, UIKit.WOOD))
	for l in Game.lords:
		grid.add_child(Banner.new(l["color"], Data.faction(l["faction"])["emblem"], 28))
		var pact_tag := ""
		if l["alive"] and l["id"] != Game.current and Diplomacy.at_peace(Game.current, l["id"]):
			pact_tag = " (ally)" if Diplomacy.allied(Game.current, l["id"]) else " (truce)"
		grid.add_child(UIKit.label("%s of %s%s%s" % [l["name"], l["house"], "" if l["alive"] else " (fallen)", pact_tag], 18))
		grid.add_child(UIKit.label(str(Game.province_count(l["id"])), 18))
		# Rivals' armies are the scouts' rounded guess, as on the Scouts' Report.
		var men := Game.lord_men(l["id"])
		var guess := Scouts.shown(Game.current, l["id"], "men", men)
		grid.add_child(UIKit.label(("" if Scouts.exact(Game.current, l["id"]) else "~") + UIKit.num(guess), 18))
		grid.add_child(UIKit.label(str(l["gold"]) if not l["ai"] or l["id"] == Game.current else "?", 18))
	v.add_child(UIKit.label("Difficulty: " + Data.DIFFICULTY[clampi(Game.difficulty, 0, 2)], 15, UIKit.WOOD))
	var free := Game.province_count(-1)
	var goal := ""
	if not Game.open_rules():
		goal = "Goal: " + Campaign.objective_text()
	elif Game.victory == "conquest":
		goal = "%s: destroy every rival lord to claim the throne." % Game.VICTORY_NAMES[Game.victory]
	else:
		goal = "%s: rule %d of %d provinces to claim the throne, or destroy every rival." % [Game.VICTORY_NAMES[Game.victory], Game.win_target(), Game.provinces.size()]
	v.add_child(_note("%d provinces are still held by free folk. %s" % [free, goal], 16, UIKit.WOOD, 580))
	if Game.open_rules():
		var sd := "When a lord holds %d provinces, every other lord bands together against them in a final showdown." % Game.showdown_at()
		if Game.showdown >= 0:
			sd = "Final showdown: every lord has banded together against %s." % Game.owner_name(Game.showdown)
		v.add_child(_note(sd + " Taking a lord's capital plunders a third of their gold and shakes their realm for %d turns." % Game.SHAKEN_TURNS, 15, UIKit.WOOD, 580))
	v.add_child(_wrap_to(UIKit.label("Your lands pay about %s gold in taxes each season. More people, castles and lands mean more gold." % UIKit.num(HelpBook.taxes_per_season(Game.current)), 16, UIKit.INK), 600))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	row.add_child(UIKit.button("How it works", func(): HelpBook.open(modal_layer, "gold"), 0, 52))
	row.add_child(UIKit.button("Close", func(): _close(m[0]), 160, 52))


func _show_menu() -> void:
	var m := _modal("Menu", 400)
	var v: VBoxContainer = m[1]
	var status := UIKit.label("", 16, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(UIKit.button("Save Game", func(): status.text = "Game saved." if Game.save_game() else "Could not save."))
	v.add_child(UIKit.button("Load Game", func():
		if Game.load_game():
			_close(m[0])
			selected = -1
			_begin_human_turn(true)))
	v.add_child(UIKit.button("Settings", func(): SettingsMenu.open(modal_layer)))
	v.add_child(UIKit.button("How to Play", func():
		_close(m[0])
		HelpBook.open(modal_layer, "lands")))
	v.add_child(UIKit.button("Show My Lands", func():
		_close(m[0])
		close_guide()
		play_intro()))
	v.add_child(UIKit.button("Show Tutorial", func():
		_close(m[0])
		close_guide()
		_start_tutorial()))
	v.add_child(UIKit.button("Quit to Title", func(): main.show_title()))
	v.add_child(UIKit.button("Back to Game", func(): _close(m[0])))
	v.add_child(status)
	v.add_child(UIKit.label(BuildInfo.text(), 13, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER))


# ------------------------------------------------------------ tutorial

var tutorial: Tutorial


func _start_tutorial() -> void:
	if is_instance_valid(tutorial):
		tutorial.queue_free()
	tutorial = Tutorial.new()
	tutorial.gs = self
	add_child(tutorial)
	if modal_layer:
		move_child(modal_layer, -1)  # dialogs stay above the tutorial


# ------------------------------------------------------------ keyboard

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if not _peek.is_empty():
		if event.is_action_pressed("open_menu"):
			end_show_on_map()
			get_viewport().set_input_as_handled()
		return
	var busy := modal_layer.get_children().any(func(c): return not (c is Confetti))
	if event.is_action_pressed("open_menu"):
		if busy:
			return  # dialogs close with their own buttons
		if move_mode:
			_cancel_move()
		elif selected >= 0:
			_deselect()
		else:
			_show_menu()
	elif busy:
		return
	elif event.is_action_pressed("end_turn"):
		_request_end_turn()
	elif event.is_action_pressed("go_capital"):
		_go_capital()
	elif event.is_action_pressed("realm"):
		_show_realm()
	elif InputMap.has_action("scouts") and event.is_action_pressed("scouts"):
		ScoutsReport.open(self)
	else:
		return
	get_viewport().set_input_as_handled()


# ------------------------------------------------------------ turns

## End turn, asking first if the player turned that on in Settings.
func _request_end_turn() -> void:
	if not Settings.confirm_end_turn:
		_end_turn()
		return
	var m := _modal("End your turn?", 420)
	var v: VBoxContainer = m[1]
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(UIKit.button("Keep playing", func(): _close(m[0]), 170))
	row.add_child(UIKit.button("End turn", func():
		_close(m[0])
		_end_turn(), 170))
	v.add_child(row)


func _end_turn() -> void:
	if _replaying:
		return
	_cancel_move()
	selected = -1
	var watch := Settings.watch_enemy_turns
	Game.record_ai_turns = watch
	var next := Game.end_turn()
	Game.record_ai_turns = false
	var recs := Game.replay.duplicate()
	Game.replay.clear()
	if watch and recs.any(func(r): return r["kind"] != "start"):
		# Watch the other lords move before our turn begins (Skip jumps to the end).
		_replaying = true
		close_guide()
		map_view.input_enabled = false
		var tr := TurnReplay.new(map_view, recs, Game.map_frame())
		modal_layer.add_child(tr)
		tr.finished.connect(func():
			_replaying = false
			map_view.input_enabled = true
			_after_rivals(next))
		return
	_after_rivals(next)


func _after_rivals(next: int) -> void:
	if next < 0:
		_check_game_over()
		return
	_begin_human_turn(false)


func _begin_human_turn(first: bool) -> void:
	_dirty = true
	if Game.winner != -1:
		_check_game_over()
		return
	Scouts.note_turn(Game.current)  # for the Scouts' Report's "since last turn" arrows
	# A new lord's first turn: show them their castle and lands before anything else.
	if IntroReveal.wanted(_me()):
		close_guide()
		play_intro(func(): _open_turn(first))
		return
	map_view.focus_on(_me()["capital"])
	_open_turn(first)


## Shows the start-of-game fly-over to the current lord's castle; then runs `then`.
func play_intro(then := Callable()) -> void:
	_deselect()
	var intro := IntroReveal.new()
	intro.gs = self
	if then.is_valid():
		intro.finished.connect(then)
	modal_layer.add_child(intro)


## The rest of the start of a turn: the guide, events and the news.
func _open_turn(first: bool) -> void:
	if Settings.guided_turns:
		open_guide(0)  # dialogs (news, events) sit on top until dismissed
	else:
		close_guide()
	Sound.play("turn")
	var news := Game.chronicle.duplicate()
	Game.chronicle.clear()
	_show_pending_events()
	DiplomacyUI.show_breaches(self)
	DiplomacyUI.show_offers(self)
	if Game.human_count() > 1 or not news.is_empty() or first:
		var l := _me()
		var m := _modal("", 560)
		var v: VBoxContainer = m[1]
		var b := Banner.new(l["color"], Data.faction(l["faction"])["emblem"], 64)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(b)
		v.add_child(UIKit.label("%s, Lord %s of %s" % [Game.season_name(), l["name"], l["house"]], 22, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(UIKit.label("Your treasury holds %s gold." % UIKit.num(l["gold"]), 18, UIKit.INK, HORIZONTAL_ALIGNMENT_CENTER))
		if not Game.campaign.is_empty():
			var gl := UIKit.label("Goal: " + Campaign.objective_text(), 16, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
			gl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			gl.custom_minimum_size = Vector2(500, 0)
			v.add_child(gl)
		if news.is_empty():
			v.add_child(UIKit.label("All is quiet in the realm.", 16, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER))
		else:
			v.add_child(UIKit.label("News from the realm:", 18))
			for line in news.slice(maxi(0, news.size() - 8)):
				var nl := UIKit.label("• " + line, 16, UIKit.WOOD)
				nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				nl.custom_minimum_size = Vector2(500, 0)
				v.add_child(nl)
		v.add_child(UIKit.button("To Arms!", func(): _close(m[0])))
	_show_hero_picks()
	_show_announcements()


## Full cards for the big moments: a final showdown begins or ends, a capital falls.
## Only shown to a human lord; computer-only news stays in the chronicle.
func _show_announcements() -> void:
	var me := Game.current
	for a in Game.take_announcements():
		var title := ""
		var text := ""
		var who: int = -1
		match a["kind"]:
			"showdown":
				who = a["lord"]
				title = "The Final Showdown"
				var n := Game.province_count(who)
				var goal := "destroy every rival" if Game.victory == "conquest" else "rule %d provinces" % Game.win_target()
				if who == me:
					text = "You hold %d provinces and the throne is almost yours. Every other lord has banded together against you! They stop fighting each other and march on you. Hold on and %s to win." % [n, goal]
				else:
					text = "%s holds %d provinces and is close to victory! Every other lord, you included, has banded together against them. Your allies leave you alone while they fight them. Strike before they %s." % [Game.owner_name(who), n, goal]
			"showdown_over":
				who = a["lord"]
				title = "The Alliance Breaks"
				text = "%s pushed back to %d provinces. The alliance is over, and every lord fights for their own crown again." % ["You have been" if who == me else Game.owner_name(who) + " has been", Game.province_count(who)]
			"capital":
				var taker: int = a["taker"]
				var loser: int = a["loser"]
				var prov: String = Game.provinces[a["prov"]]["name"]
				var seat: String = Game.provinces[a["seat"]]["name"] if a["seat"] >= 0 else ""
				var gold := UIKit.num(a["loot"])
				title = "A Capital Falls"
				if taker == me:
					who = loser
					text = "You took %s, the capital of %s, and carried off %s gold from their treasury! Their whole realm is shaken: for their next %d turns their soldiers defend at three-quarters strength. Strike now!" % [prov, Game.owner_name(loser), gold, Game.SHAKEN_TURNS]
				elif loser == me:
					who = taker
					text = "Your capital %s has fallen to %s, who carried off %s gold. Your court flees to %s. Your realm is shaken: for your next %d turns your soldiers defend at three-quarters strength. Hold the line!" % [prov, Game.owner_name(taker), gold, seat, Game.SHAKEN_TURNS]
				else:
					who = taker
					text = "%s took %s, the capital of %s. Their realm is shaken for %d turns: their soldiers defend at three-quarters strength." % [Game.owner_name(taker), prov, Game.owner_name(loser), Game.SHAKEN_TURNS]
		if title == "":
			continue
		var m := _modal(title, 560)
		var v: VBoxContainer = m[1]
		if who >= 0:
			var l: Dictionary = Game.lords[who]
			var b := Banner.new(l["color"], Data.faction(l["faction"])["emblem"], 64)
			b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			v.add_child(b)
		var t := UIKit.label(text, 18)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size = Vector2(500, 0)
		v.add_child(t)
		var btn := "Onward!"
		if a["kind"] == "showdown" and a["lord"] != me:
			btn = "Show me"
		v.add_child(UIKit.button(btn, func():
			_close(m[0])
			if a["kind"] == "showdown" and a["lord"] != me:
				map_view.focus_on(Game.lords[a["lord"]]["capital"]), 0, 56))
		Sound.play("clash" if a["kind"] != "showdown_over" else "turn")


func _check_game_over() -> void:
	if Game.winner == -1 or _over_shown:
		return
	_over_shown = true
	close_guide()
	# A beaten player sees the defeat film first, then the end screen.
	var human_won := Game.winner == 0 if not Game.campaign.is_empty() else (Game.winner >= 0 and not Game.is_ai(Game.winner))
	if not human_won and Cutscene.available(Cutscene.DEFEAT_FILM):
		map_view.input_enabled = false
		Cutscene.play(modal_layer, Cutscene.DEFEAT_FILM, _show_game_over)
		return
	_show_game_over()


func _show_game_over() -> void:
	if not Game.campaign.is_empty():
		_campaign_over()
		return
	_show_end_screen()


## The full-screen Victory / Defeat results with the player's record (EndScreen).
func _show_end_screen() -> void:
	map_view.input_enabled = false
	_cancel_move()
	selected = -1
	Game.note_lands()  # the final point on the lands chart
	var won := EndScreen.player_won()
	Sound.play("victory" if won else "defeat")
	Sound.duck_music(5.0)
	var es := EndScreen.new()
	es.gs = self
	modal_layer.add_child(es)
	if won:
		Confetti.burst(modal_layer, 1.5)
	_dirty = true


func _campaign_over() -> void:
	var ch := Campaign.chapter(int(Game.campaign["chapter"]))
	var won := Game.winner == 0
	Sound.play("victory" if won else "defeat")
	if won:
		Confetti.burst(modal_layer, 1.5)
	var m := _modal(ch["title"], 640, Callable(), false)
	var v: VBoxContainer = m[1]
	var l: Dictionary = Game.lords[0]
	var b := Banner.new(l["color"], Data.faction(l["faction"])["emblem"], 72)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(b)
	v.add_child(UIKit.label("Victory!" if won else "Defeat", 32, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	var t := UIKit.label(ch["outro"] if won else ch["defeat"], 17)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(600, 0)
	v.add_child(t)
	var i := int(Game.campaign["chapter"])
	if won:
		Campaign.complete()
		if ch.has("reward_hero"):
			v.add_child(UIKit.label("%s will join you in the next chapter." % Heroes.def(ch["reward_hero"])["name"], 16, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER))
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(btns)
	if not won:
		btns.add_child(UIKit.button("Try Again", func():
			Campaign.start(i)
			main.start_game(), 180))
	btns.add_child(UIKit.button("Campaign", func(): main.show_campaign(), 180))
	Game.campaign = {}
