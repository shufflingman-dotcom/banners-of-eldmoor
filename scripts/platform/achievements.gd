extends Node
## Autoload "Achievements": what can be earned and when.
## Rules watch Game's signals; Platform records them (Steam or local) and this
## node shows a small banner when one is earned. The ids below must match the
## API names entered in Steamworks (see docs/STORE_PREP.md).

const LIST := [
	{"id": "FIRST_BLOOD", "name": "First Blood", "desc": "Win a battle you started."},
	{"id": "STONE_WALLS", "name": "Stone Walls", "desc": "Build or improve a castle."},
	{"id": "FORTRESS", "name": "Mightiest Keep", "desc": "Raise a castle to its greatest size."},
	{"id": "HOLD_THE_LINE", "name": "Hold the Line", "desc": "Beat back an attack on one of your provinces."},
	{"id": "KINGSLAYER", "name": "Kingslayer", "desc": "Destroy a rival lord."},
	{"id": "TEN_PROVINCES", "name": "Growing Realm", "desc": "Rule 10 provinces at once."},
	{"id": "FORTY_PROVINCES", "name": "Great Kingdom", "desc": "Rule 40 provinces at once."},
	{"id": "WAR_CHEST", "name": "War Chest", "desc": "Hold 20,000 gold in your treasury."},
	{"id": "GREAT_HOST", "name": "Great Host", "desc": "Command 10,000 soldiers across your realm."},
	{"id": "TEN_YEARS", "name": "Long Reign", "desc": "Survive to year 10."},
	{"id": "CROWNED", "name": "Crowned", "desc": "Win a game."},
	{"id": "CROWNED_HARD", "name": "Iron Crown", "desc": "Win a game on Hard."},
	{"id": "WIN_MEN", "name": "Banner of the West", "desc": "Win a game as the Men of the West."},
	{"id": "WIN_ELVES", "name": "Song of the Woods", "desc": "Win a game as the Elves."},
	{"id": "WIN_DARKELVES", "name": "Night Eternal", "desc": "Win a game as the Dark Elves."},
	{"id": "WIN_GOBLINS", "name": "Many Small Feet", "desc": "Win a game as the Goblins."},
	{"id": "WIN_BARBARIANS", "name": "Blood and Thunder", "desc": "Win a game as the Barbarians."},
]

var _toast_layer: CanvasLayer
var _queue: Array[String] = []
var _showing := false


func _ready() -> void:
	_toast_layer = CanvasLayer.new()
	_toast_layer.layer = 50
	add_child(_toast_layer)
	Game.battle_concluded.connect(_on_battle)
	Game.castle_built.connect(_on_castle)
	Game.state_changed.connect(_on_state)
	Platform.achievement_unlocked.connect(_on_unlocked)


static func info(id: String) -> Dictionary:
	for a in LIST:
		if a["id"] == id:
			return a
	return {"id": id, "name": id, "desc": ""}


func _human(lord_id: int) -> bool:
	return lord_id >= 0 and lord_id < Game.lords.size() and not Game.lords[lord_id]["ai"]


# ------------------------------------------------------------ rules

func _on_battle(b: Battle) -> void:
	if b.winner == "attacker" and _human(b.attacker_lord):
		Platform.unlock("FIRST_BLOOD")
		if b.defender_lord >= 0 and not Game.lords[b.defender_lord]["alive"]:
			Platform.unlock("KINGSLAYER")
	elif b.winner != "attacker" and _human(b.defender_lord):
		Platform.unlock("HOLD_THE_LINE")


func _on_castle(p: Dictionary) -> void:
	if not _human(p["owner"]):
		return
	Platform.unlock("STONE_WALLS")
	if p["castle"] >= Data.CASTLES.size() - 1:
		Platform.unlock("FORTRESS")


## Money and army sizes grow with Data.SCALE where that exists (big-army builds).
static func _scale() -> int:
	return int(load("res://scripts/data.gd").get_script_constant_map().get("SCALE", 1))


func _on_state() -> void:
	if not Game.in_game or Game.lords.is_empty():
		return
	var k := _scale()
	for l in Game.lords:
		if l["ai"] or not l["alive"]:
			continue
		var n := Game.province_count(l["id"])
		if n >= 10:
			Platform.unlock("TEN_PROVINCES")
		if n >= 40:
			Platform.unlock("FORTY_PROVINCES")
		if int(l["gold"]) >= 2000 * k:
			Platform.unlock("WAR_CHEST")
		if Game.lord_men(l["id"]) >= 1000 * k:
			Platform.unlock("GREAT_HOST")
		if Game.year >= 10:
			Platform.unlock("TEN_YEARS")
	if Game.winner >= 0 and _human(Game.winner):
		Platform.unlock("CROWNED")
		if Game.difficulty >= 2:
			Platform.unlock("CROWNED_HARD")
		var fid: String = Game.lords[Game.winner]["faction"]
		Platform.unlock("WIN_" + fid.to_upper())


# ------------------------------------------------------------ toast

func _on_unlocked(id: String) -> void:
	# Steam shows its own overlay pop-up; we show ours everywhere else.
	if Platform.steam_running:
		return
	_queue.append(id)
	if not _showing:
		_next_toast()


func _next_toast() -> void:
	if _queue.is_empty():
		_showing = false
		return
	_showing = true
	var a := info(_queue.pop_front())
	var panel := PanelContainer.new()
	panel.theme = UIKit.make_theme()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_child(UIKit.label("Achievement: " + a["name"], 20, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UIKit.label(a["desc"], 16, UIKit.WOOD, HORIZONTAL_ALIGNMENT_CENTER))
	panel.add_child(v)
	_toast_layer.add_child(panel)
	var top := 12.0
	var root := get_tree().root.get_node_or_null("Main")
	if root and root.get("ui_root"):
		top += root.ui_root.offset_top
	panel.offset_top = -120
	var tw := panel.create_tween()
	tw.tween_property(panel, "offset_top", top, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(3.0)
	tw.tween_property(panel, "modulate:a", 0.0, 0.5)
	tw.tween_callback(panel.queue_free)
	tw.tween_callback(_next_toast)
	Sound.play("select")
