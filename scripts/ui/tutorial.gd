class_name Tutorial
extends PanelContainer
## A short guided first turn. Shown automatically in a player's first game,
## and again from Menu > Show Tutorial. Each step waits for the player to do
## the thing it describes (or press Next), so it teaches by doing.

const SETTINGS_PATH := "user://settings.cfg"

var gs  # GameScreen
var step := 0
var title_lbl: Label
var body_lbl: Label
var next_btn: Button
var help_btn: Button
var progress_lbl: Label
var _start := {}
var _pulse := 0.0

## Each step: title, text, and the check that completes it ("" = Next button).
var steps := [
	{"title": "Welcome, my lord", "check": "",
		"text": "Eldmoor is split into provinces. Your lands have a shining gold edge, and the gold arrow marks your castle. Drag to move the map, pinch or scroll to zoom."},
	{"title": "Your castle", "check": "select_capital",
		"text": "Tap your capital (or press My Castle) to open its province card."},
	{"title": "The province card", "check": "",
		"text": "The card shows who lives here, the food and goods stored, and the soldiers stationed. Sell turns spare goods into gold, Army raises troops, Defences adds walls."},
	{"title": "Getting richer", "check": "", "help": "gold",
		"text": "Each season every land you hold pays taxes (more people, more gold) and makes goods from its ground: plains grow food, forests cut wood, hills and mountains dig stone and iron. More lands, more of everything."},
	{"title": "Building", "check": "", "help": "build",
		"text": "Press Defences on one of your lands. A castle costs gold plus wood, stone and iron stored in that land (merchants sell what you lack). It makes defenders fight harder, raises taxes and gives room for more people."},
	{"title": "Raise an army", "check": "hired",
		"text": "Press Army and recruit some troops. Spears beat cavalry, cavalry rides down archers, and archers shoot before the melee."},
	{"title": "March to war", "check": "marched",
		"text": "Tap a land next to yours and press Attack (or tap your own land, press Attack, then tap a glowing neighbour). Grey lands belong to free folk with only a few militia, so they are easy first conquests."},
	{"title": "Feed your realm", "check": "",
		"text": "Every soldier eats. Harvests are rich in autumn and poor in winter, and an empty granary makes troops desert. Sell only what you can spare."},
	{"title": "End your turn", "check": "turn_ended",
		"text": "Each turn is one season. Press End Turn when you're done; the other lords then take theirs."},
	{"title": "Conquer Eldmoor", "check": "",
		"text": "Rule two thirds of the realm or destroy every rival to win. Realm shows how the lords compare. Good luck!"},
]


static func is_done() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return false
	return cfg.get_value("tutorial", "done", false)


static func set_done(done: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("tutorial", "done", done)
	cfg.save(SETTINGS_PATH)


func _ready() -> void:
	# Bottom-left, beside the sidebar and zoom buttons, clear of the province card.
	anchor_top = 1.0
	anchor_bottom = 1.0
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = 324  # right of the zoom buttons
	offset_bottom = -10
	custom_minimum_size = Vector2(400, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	title_lbl = UIKit.label("", 22, UIKit.ACCENT)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_lbl)
	progress_lbl = UIKit.label("", 14, UIKit.WOOD)
	head.add_child(progress_lbl)
	body_lbl = UIKit.label("", 17)
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.custom_minimum_size = Vector2(380, 0)
	v.add_child(body_lbl)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(row)
	help_btn = UIKit.button("? How it works", func(): HelpBook.open(gs.modal_layer, steps[step].get("help", "lands")), 0, 48)
	row.add_child(help_btn)
	row.add_child(UIKit.button("Skip tutorial", _finish, 0, 48))
	next_btn = UIKit.button("Next", _advance, 110, 48)
	row.add_child(next_btn)
	_show_step()


func _process(delta: float) -> void:
	if step >= steps.size():
		return
	var check: String = steps[step]["check"]
	if check != "" and _check(check):
		_advance()
		return
	# Gentle glow so the player notices the panel while it waits on them.
	_pulse += delta
	modulate = Color(1, 1, 1, 0.9 + 0.1 * sin(_pulse * 3.0))


func _snapshot() -> void:
	var me: int = Game.current
	_start = {
		"men": Game.lord_men(me),
		"provs": Game.province_count(me),
		"turn": Game.year * 4 + Game.season,
		"lord": me,
	}


func _check(c: String) -> bool:
	var me: int = _start.get("lord", Game.current)
	match c:
		"select_capital":
			return gs.selected == Game.lords[me]["capital"]
		"hired":
			return Game.lord_men(me) > _start["men"]
		"marched":
			if Game.province_count(me) != _start["provs"]:
				return true
			for p in Game.lord_provinces(me):
				if p["moved"]:
					return true
			return false
		"turn_ended":
			return Game.year * 4 + Game.season != _start["turn"] or Game.current != me
	return false


func _show_step() -> void:
	var s: Dictionary = steps[step]
	title_lbl.text = s["title"]
	body_lbl.text = s["text"]
	progress_lbl.text = "%d/%d" % [step + 1, steps.size()]
	next_btn.visible = s["check"] == ""
	next_btn.text = "Finish" if step == steps.size() - 1 else "Next"
	_snapshot()
	if s["check"] == "select_capital" and gs:
		gs.map_view.focus_on(Game.lords[Game.current]["capital"])


func _advance() -> void:
	step += 1
	if step >= steps.size():
		_finish()
		return
	_show_step()


func _finish() -> void:
	set_done(true)
	queue_free()
