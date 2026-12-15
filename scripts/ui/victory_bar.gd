class_name VictoryBar
extends Button
## The race to the throne, always on the map: how many lands you hold and how many
## your strongest rival holds, against the lands needed to win (Game.win_target()).
## A notch marks where the final showdown starts. Only land counts are shown, the same
## as the Realm page, so the mist over unexplored lands gives nothing else away.
## Tapping it opens the Realm page.

const ROW_H := 15.0
const PAD := 8.0
const NAME_W := 104.0
const GOAL_W := 58.0

var lord := -1  # whose bar this is (the lord whose turn it is)
var _you := 0
var _rival := -1
var _rival_n := 0
var _t := 0.0
var _font: Font


func _ready() -> void:
	custom_minimum_size = Vector2(340, 50)
	focus_mode = Control.FOCUS_NONE
	for s in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(s, StyleBoxEmpty.new())
	_font = UIKit.ui_font()
	tooltip_text = "The race to the throne. Tap for the Realm."


func _process(delta: float) -> void:
	if Game.showdown >= 0:
		_t += delta
		queue_redraw()


## Takes the latest land counts (called whenever the game state changes).
func refresh(lord_id: int) -> void:
	lord = lord_id
	_you = Game.province_count(lord_id)
	_rival = Game.strongest_rival(lord_id)
	_rival_n = Game.province_count(_rival) if _rival >= 0 else 0
	queue_redraw()


func _draw() -> void:
	if lord < 0 or lord >= Game.lords.size():
		return
	var w := size.x
	var h := size.y
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(UIKit.PARCHMENT, 0.94)
	bg.border_color = UIKit.WOOD
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(8)
	bg.shadow_color = Color(0, 0, 0, 0.35)
	bg.shadow_size = 3
	var hot := Game.showdown >= 0 and (Game.showdown == lord or Game.showdown == _rival)
	if hot:
		# The final showdown: the frame glows red.
		bg.border_color = UIKit.ACCENT.lerp(Color(1, 0.35, 0.2), 0.5 + 0.5 * sin(_t * 4.0))
		bg.set_border_width_all(3)
	draw_style_box(bg, Rect2(Vector2.ZERO, size))
	var target := Game.win_target()
	var track_x := PAD + NAME_W
	var track_w := w - track_x - GOAL_W - PAD
	var top := (h - ROW_H * 2 - 4) * 0.5
	_row(top, "You", _you, Game.lords[lord]["color"], target, track_x, track_w, Game.showdown == lord)
	if _rival >= 0:
		var rname: String = Game.lords[_rival]["name"]
		if rname.length() > 8:
			rname = rname.substr(0, 7) + "."
		_row(top + ROW_H + 4, rname, _rival_n, Game.lords[_rival]["color"], target, track_x, track_w, Game.showdown == _rival)
	# The goal at the end of the track.
	var goal := "♛ %d" % target if Game.victory != "conquest" else "♛ All"
	var gx := w - GOAL_W - PAD + 6
	draw_string(_font, Vector2(gx, h * 0.5 - 2), goal, HORIZONTAL_ALIGNMENT_LEFT, GOAL_W, 17, UIKit.ACCENT)
	draw_string(_font, Vector2(gx, h * 0.5 + 14), "to win", HORIZONTAL_ALIGNMENT_LEFT, GOAL_W, 12, UIKit.WOOD)


func _row(y: float, who: String, n: int, col: Color, target: int, x: float, tw: float, leader: bool) -> void:
	var ink := UIKit.ACCENT if leader else UIKit.INK
	var tag := ("⚔ " if leader else "") + who
	draw_string(_font, Vector2(PAD, y + ROW_H - 2), tag, HORIZONTAL_ALIGNMENT_LEFT, NAME_W - 34, 14, ink)
	draw_string(_font, Vector2(PAD + NAME_W - 34, y + ROW_H - 2), str(n), HORIZONTAL_ALIGNMENT_RIGHT, 28, 15, ink)
	var track := Rect2(x, y + 2, tw, ROW_H - 4)
	draw_rect(track, Color(UIKit.WOOD, 0.22))
	var frac := clampf(float(n) / maxf(1.0, target), 0.0, 1.0)
	if frac > 0.0:
		draw_rect(Rect2(track.position, Vector2(tw * frac, track.size.y)), col.darkened(0.1))
		draw_rect(Rect2(track.position, Vector2(tw * frac, 2)), col.lightened(0.35))
	draw_rect(track, Color(UIKit.WOOD, 0.8), false, 1.0)
	# Where the final showdown begins.
	if Game.victory != "conquest" or Game.showdown_at() < target:
		var sx := x + tw * clampf(float(Game.showdown_at()) / target, 0.0, 1.0)
		draw_line(Vector2(sx, track.position.y - 2), Vector2(sx, track.end.y + 2), UIKit.ACCENT, 2.0)
