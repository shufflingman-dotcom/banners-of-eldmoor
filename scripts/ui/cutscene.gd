class_name Cutscene
extends ColorRect
## A full-screen video (Ogg Theora, built by tools/video/build_video.sh) that
## plays once over everything. Tap, click or press a key to skip it.

signal finished

const DARK_ELVES_VICTORY := "res://assets/video/dark_elves_victory.ogv"
## One victory film per race, played when that race attacks an army and wins.
const VICTORY_FILMS := {
	"men": "res://assets/video/men_victory.ogv",
	"elves": "res://assets/video/elves_victory.ogv",
	"darkelves": DARK_ELVES_VICTORY,
	"goblins": "res://assets/video/goblins_victory.ogv",
	"barbarians": "res://assets/video/barbarians_victory.ogv",
}
## Ollie's other films (sources in art_src/video).
const CASTLE_FILM := "res://assets/video/castle_captured.ogv"  # the player takes a castle
const DEFEAT_FILM := "res://assets/video/defeat.ogv"  # the player loses an attack, or the game
const CAMPAIGN_INTRO := "res://assets/video/campaign_intro.ogv"  # before "The Broken Crown" chapter I

var path := ""
var _player: VideoStreamPlayer
var _skip_lbl: Label
var _age := 0.0
var _done := false
var _last_pos := -1.0
var _still := 0.0


func _init(video_path: String) -> void:
	path = video_path


## True when this video was shipped with the game (so callers can skip quietly if not).
static func available(video_path: String) -> bool:
	return ResourceLoader.exists(video_path)


## The film to play after this battle: the attacking race's victory film when
## the attacker beat a real army, else "" (also "" when the film isn't shipped).
static func victory_film(b: Battle) -> String:
	if not b.finished or b.winner != "attacker" or b.attacker_lord < 0:
		return ""
	if Battle.total(b.def_start) <= 0:
		return ""
	var path: String = VICTORY_FILMS.get(Game.lords[b.attacker_lord]["faction"], "")
	return path if path != "" and available(path) else ""


## The film to play when this battle ends: a human who takes a castle sees the
## castle film, a human whose attack fails (not a retreat) sees the defeat film,
## otherwise the winning attacker's victory film (see victory_film). "" for none.
static func battle_film(b: Battle) -> String:
	if not b.finished or b.attacker_lord < 0:
		return ""
	var human := not Game.is_ai(b.attacker_lord)
	if human and b.winner == "attacker" and b.castle_level > 0 and available(CASTLE_FILM):
		return CASTLE_FILM
	if human and b.winner == "defender" and not b.retreated and available(DEFEAT_FILM):
		return DEFEAT_FILM
	return victory_film(b)


## Plays `video_path` over `parent`, then calls `then` (at once if the film isn't shipped).
static func play(parent: Node, video_path: String, then: Callable) -> Cutscene:
	if not available(video_path):
		then.call()
		return null
	var c := Cutscene.new(video_path)
	c.finished.connect(then)
	parent.add_child(c)
	return c


## Dark Elves attacked an army and won the field.
static func dark_elves_won(b: Battle) -> bool:
	return victory_film(b) == DARK_ELVES_VICTORY


func _ready() -> void:
	color = Color.BLACK
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var stream = load(path) if available(path) else null
	if stream == null:
		_finish.call_deferred()
		return
	var box := AspectRatioContainer.new()
	box.ratio = 16.0 / 9.0
	box.stretch_mode = AspectRatioContainer.STRETCH_FIT
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_player = VideoStreamPlayer.new()
	_player.stream = stream
	_player.expand = true
	_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_player.bus = "Master"
	box.add_child(_player)
	_player.finished.connect(_finish)
	_skip_lbl = UIKit.label("Tap to skip", 18, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_RIGHT)
	_skip_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip_lbl.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_skip_lbl.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_skip_lbl.offset_right = -16
	_skip_lbl.offset_bottom = -10
	add_child(_skip_lbl)
	Sound.duck_music(6.0)
	_player.play()


func _process(delta: float) -> void:
	_age += delta
	if _skip_lbl:
		_skip_lbl.modulate.a = clampf(1.0 - (_age - 2.5), 0.0, 1.0)
	if _player == null or _done:
		return
	# Some browsers never send "finished" (or cannot decode the video at all):
	# end at the last frame, or once the picture has stopped moving for a second.
	var pos := _player.stream_position
	var length := _player.get_stream_length()
	if length > 0.0 and pos >= length - 0.12:
		_finish()
		return
	if not is_equal_approx(pos, _last_pos):
		_last_pos = pos
		_still = 0.0
	else:
		_still += delta
	if (_age > 1.5 and not _player.is_playing()) or (_age > 2.5 and _still > 1.5) or _age > 30.0:
		_finish()


func _gui_input(event: InputEvent) -> void:
	if _age < 0.25:
		return  # the tap that won the battle must not also skip the film
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		accept_event()
		_finish()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	if _player:
		_player.stop()
	finished.emit()
	queue_free()
