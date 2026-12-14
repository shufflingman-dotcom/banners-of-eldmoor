class_name BattleScreen
extends ColorRect
## Shows a battle round by round: both armies' troop counts side by side.

signal done(b: Battle)

var battle: Battle
var rows := {}  # unit_id -> [att_label, def_label]
var att_total: Label
var def_total: Label
var round_lbl: Label
var log_lbl: Label
var fight_btn: Button
var auto_btn: Button
var retreat_btn: Button
var close_btn: Button
var _auto := false
var _timer := 0.0
var _announced := false


func _init(b: Battle) -> void:
	battle = b


func _ready() -> void:
	color = Color(0, 0, 0, 0.55)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	panel.add_child(v)
	var prov: Dictionary = Game.provinces[battle.province_id]
	v.add_child(UIKit.label("Battle for %s" % prov["name"], 30, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	var castle_txt := "" if prov["castle"] == 0 else "  ·  Defenders behind a %s (x%.1f)" % [Data.CASTLES[prov["castle"]]["name"], battle.castle_mult]
	v.add_child(UIKit.label("%s terrain%s" % [Data.TERRAIN[battle.terrain]["name"], castle_txt], 16, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER))
	# Header with banners.
	var head := HBoxContainer.new()
	v.add_child(head)
	head.add_child(_side_header(battle.attacker_lord, "Attacker"))
	round_lbl = UIKit.label("", 22, UIKit.INK, HORIZONTAL_ALIGNMENT_CENTER)
	round_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(round_lbl)
	head.add_child(_side_header(battle.defender_lord, "Defender"))
	# Troop table.
	var grid := GridContainer.new()
	grid.columns = 3
	v.add_child(grid)
	var ids: Array = battle.att_start.keys()
	for k in battle.def_start.keys():
		if not k in ids:
			ids.append(k)
	for k in ids:
		var a := UIKit.label("", 22, UIKit.INK, HORIZONTAL_ALIGNMENT_RIGHT)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var n := HBoxContainer.new()
		n.custom_minimum_size = Vector2(260, 0)
		n.add_child(UnitPortrait.new("", k, 34))
		n.add_child(UIKit.label(Data.unit_any(k)["name"], 20, UIKit.WOOD))
		var d := UIKit.label("", 22, UIKit.INK, HORIZONTAL_ALIGNMENT_LEFT)
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(a)
		grid.add_child(n)
		grid.add_child(d)
		rows[k] = [a, d]
	att_total = UIKit.label("", 24, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT)
	att_total.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	def_total = UIKit.label("", 24, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_LEFT)
	def_total.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(att_total)
	grid.add_child(UIKit.label("Men engaged", 20, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	grid.add_child(def_total)
	log_lbl = UIKit.label("", 16, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(log_lbl)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(btns)
	fight_btn = UIKit.button("Fight a Round", _fight_round, 200)
	auto_btn = UIKit.button("Fight to the End", func(): _auto = true, 220)
	retreat_btn = UIKit.button("Retreat", _retreat, 160)
	close_btn = UIKit.button("Continue", _close, 200)
	btns.add_child(fight_btn)
	btns.add_child(auto_btn)
	btns.add_child(retreat_btn)
	btns.add_child(close_btn)
	_update()


func _side_header(lord_id: int, role: String) -> Control:
	var h := VBoxContainer.new()
	h.custom_minimum_size = Vector2(230, 0)
	var c: Color = Game.lords[lord_id]["color"] if lord_id >= 0 else Color(0.5, 0.45, 0.4)
	var em: String = Data.faction(Game.lords[lord_id]["faction"])["emblem"] if lord_id >= 0 else "none"
	var b := Banner.new(c, em, 44)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	h.add_child(b)
	h.add_child(UIKit.label(Game.owner_name(lord_id), 16, UIKit.INK, HORIZONTAL_ALIGNMENT_CENTER))
	h.add_child(UIKit.label(role, 14, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER))
	var hero := battle.att_hero if role == "Attacker" else battle.def_hero
	if hero >= 0:
		var hl := UIKit.label("Led by " + Heroes.display_name(Game.heroes[hero]), 14, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
		hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.add_child(hl)
	return h


func _process(delta: float) -> void:
	if _auto and not battle.finished:
		_timer -= delta
		if _timer <= 0:
			_timer = 0.45
			_fight_round()


func _fight_round() -> void:
	battle.step()
	Sound.play("clash", 0.08)
	_update()


func _close() -> void:
	done.emit(battle)
	queue_free()


func _retreat() -> void:
	battle.retreat()
	log_lbl.text = "You sound the retreat."
	_update()


func _update() -> void:
	for k in rows:
		rows[k][0].text = UIKit.num(battle.att.get(k, 0)) if battle.att_start.has(k) else "-"
		rows[k][1].text = UIKit.num(battle.def.get(k, 0)) if battle.def_start.has(k) else "-"
	att_total.text = "%s / %s" % [UIKit.num(Battle.total(battle.att)), UIKit.num(Battle.total(battle.att_start))]
	def_total.text = "%s / %s" % [UIKit.num(Battle.total(battle.def)), UIKit.num(Battle.total(battle.def_start))]
	round_lbl.text = "Round %d" % battle.round_no if battle.round_no > 0 else "Armies draw up"
	if not battle.log_lines.is_empty() and not battle.finished:
		log_lbl.text = battle.log_lines[-1]
	var human_attacker := not Game.is_ai(battle.attacker_lord)
	fight_btn.visible = not battle.finished
	auto_btn.visible = not battle.finished
	retreat_btn.visible = not battle.finished and human_attacker
	close_btn.visible = battle.finished
	if battle.finished:
		_auto = false
		var won := battle.winner == "attacker"
		if not _announced:
			_announced = true
			Sound.play("victory" if won == human_attacker else "defeat")
			Sound.duck_music(4.0)
		round_lbl.text = "VICTORY!" if won == human_attacker else "DEFEAT"
		log_lbl.text = "%s win the field after %d rounds." % ["The attackers" if won else "The defenders", battle.round_no]
