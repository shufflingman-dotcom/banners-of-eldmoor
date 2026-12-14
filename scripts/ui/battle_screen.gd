class_name BattleScreen
extends ColorRect
## Shows a battle on an animated battlefield, with each army's troop counts
## underneath. Battle does the maths; BattleField acts out each round.

signal done(b: Battle)

var battle: Battle
var field: BattleField
var rows := {}  # unit_id -> [att_label, def_label]
var att_total: Label
var def_total: Label
var round_lbl: Label
var log_lbl: Label
var fight_btn: Button
var auto_btn: Button
var skip_btn: Button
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
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(margin)
	var panel := PanelContainer.new()
	margin.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	var prov: Dictionary = Game.provinces[battle.province_id]
	# Header: attacker, title and round, defender.
	var head := HBoxContainer.new()
	v.add_child(head)
	head.add_child(_side_header(battle.attacker_lord, "Attacker"))
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 0)
	head.add_child(mid)
	mid.add_child(UIKit.label("Battle for %s" % prov["name"], 28, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	var castle_txt := "" if prov["castle"] == 0 else "  ·  Defenders behind a %s (x%.1f)" % [Data.CASTLES[prov["castle"]]["name"], battle.castle_mult]
	mid.add_child(UIKit.label("%s terrain%s" % [Data.TERRAIN[battle.terrain]["name"], castle_txt], 15, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER))
	round_lbl = UIKit.label("", 22, UIKit.INK, HORIZONTAL_ALIGNMENT_CENTER)
	mid.add_child(round_lbl)
	head.add_child(_side_header(battle.defender_lord, "Defender"))
	# The battlefield itself.
	field = BattleField.new(battle)
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(field)
	# Troop counts: attacker on the left, defender on the right.
	var info := HBoxContainer.new()
	v.add_child(info)
	var att_box := _army_box(battle.att_start, 0)
	info.add_child(att_box[0])
	att_total = att_box[1]
	var centre := VBoxContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.add_theme_constant_override("separation", 2)
	info.add_child(centre)
	centre.add_child(UIKit.label("Each figure = %d %s" % [field.per_fig, "man" if field.per_fig == 1 else "men"], 15, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER))
	log_lbl = UIKit.label("", 16, UIKit.INK, HORIZONTAL_ALIGNMENT_CENTER)
	log_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	centre.add_child(log_lbl)
	var def_box := _army_box(battle.def_start, 1)
	info.add_child(def_box[0])
	def_total = def_box[1]
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(btns)
	fight_btn = UIKit.button("Fight a Round", _fight_round, 200, 50)
	auto_btn = UIKit.button("Fight to the End", _start_auto, 220, 50)
	skip_btn = UIKit.button("Skip to the End", _skip, 220, 50)
	retreat_btn = UIKit.button("Retreat", _retreat, 160, 50)
	close_btn = UIKit.button("Continue", _close, 200, 50)
	for b in [fight_btn, auto_btn, skip_btn, retreat_btn, close_btn]:
		btns.add_child(b)
	_update()


## One side's troops as small portrait chips, plus its running total.
func _army_box(army: Dictionary, side: int) -> Array:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(380, 0)
	box.add_theme_constant_override("separation", 2)
	var total := UIKit.label("", 20, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_LEFT if side == 0 else HORIZONTAL_ALIGNMENT_RIGHT)
	box.add_child(total)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("v_separation", 2)
	if side == 1:
		grid.size_flags_horizontal = Control.SIZE_SHRINK_END
	box.add_child(grid)
	for k in army:
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 4)
		chip.custom_minimum_size = Vector2(120, 0)
		chip.tooltip_text = Data.unit_any(k)["name"]
		chip.add_child(UnitPortrait.new("", k, 30))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", -4)
		col.add_child(UIKit.label(Data.unit_any(k)["name"], 11, UIKit.WOOD))
		var n := UIKit.label("", 17, UIKit.INK)
		col.add_child(n)
		chip.add_child(col)
		grid.add_child(chip)
		if not rows.has(k):
			rows[k] = [null, null]
		rows[k][side] = n
	return [box, total]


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
	if _auto and not battle.finished and not field.busy:
		_timer -= delta
		if _timer <= 0:
			_timer = 0.15
			_fight_round(1.6)


func _fight_round(speed := 1.0) -> void:
	if battle.finished or field.busy:
		return
	var before_att := battle.att.duplicate()
	var before_def := battle.def.duplicate()
	battle.step()
	field.play_round(before_att, before_def, speed)
	Sound.play("clash", 0.08)
	_update()


func _start_auto() -> void:
	_auto = true
	_update()


func _skip() -> void:
	battle.resolve_all()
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
		if rows[k][0]:
			rows[k][0].text = UIKit.num(battle.att.get(k, 0))
		if rows[k][1]:
			rows[k][1].text = UIKit.num(battle.def.get(k, 0))
	att_total.text = "%s / %s men" % [UIKit.num(Battle.total(battle.att)), UIKit.num(Battle.total(battle.att_start))]
	def_total.text = "%s / %s men" % [UIKit.num(Battle.total(battle.def)), UIKit.num(Battle.total(battle.def_start))]
	round_lbl.text = "Round %d" % battle.round_no if battle.round_no > 0 else "Armies draw up"
	if not battle.log_lines.is_empty() and not battle.finished:
		log_lbl.text = battle.log_lines[-1]
	var human_attacker := not Game.is_ai(battle.attacker_lord)
	fight_btn.visible = not battle.finished and not _auto
	auto_btn.visible = not battle.finished and not _auto
	skip_btn.visible = not battle.finished and _auto
	retreat_btn.visible = not battle.finished and human_attacker
	close_btn.visible = battle.finished
	if battle.finished:
		_auto = false
		field.set_outcome(battle.winner)
		var won := battle.winner == "attacker"
		if not _announced:
			_announced = true
			Sound.play("victory" if won == human_attacker else "defeat")
			Sound.duck_music(4.0)
		round_lbl.text = "VICTORY!" if won == human_attacker else "DEFEAT"
		log_lbl.text = "%s win the field after %d rounds." % ["The attackers" if won else "The defenders", battle.round_no]
