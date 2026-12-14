class_name UnitPortrait
extends Control
## Bust of a soldier. If a painted portrait exists at res://assets/units/<unit_id>.jpg/.png it is used
## (see assets/units/README.txt); otherwise a placeholder is drawn in code from a small look table.

const RACE := {
	"men": {"skin": Color(0.93, 0.76, 0.62), "ears": "round", "armour": Color(0.62, 0.64, 0.68), "cloth": Color(0.55, 0.12, 0.12), "bg": Color(0.42, 0.36, 0.28)},
	"elves": {"skin": Color(0.96, 0.86, 0.74), "ears": "long", "armour": Color(0.84, 0.78, 0.52), "cloth": Color(0.18, 0.42, 0.26), "bg": Color(0.24, 0.36, 0.30)},
	"darkelves": {"skin": Color(0.62, 0.58, 0.72), "ears": "long", "armour": Color(0.22, 0.20, 0.27), "cloth": Color(0.42, 0.10, 0.36), "bg": Color(0.20, 0.15, 0.26)},
	"goblins": {"skin": Color(0.46, 0.62, 0.28), "ears": "huge", "armour": Color(0.45, 0.38, 0.30), "cloth": Color(0.50, 0.34, 0.16), "bg": Color(0.30, 0.28, 0.18)},
	"barbarians": {"skin": Color(0.82, 0.62, 0.46), "ears": "round", "armour": Color(0.45, 0.32, 0.20), "cloth": Color(0.30, 0.38, 0.52), "bg": Color(0.36, 0.30, 0.26)},
	"": {"skin": Color(0.88, 0.72, 0.58), "ears": "round", "armour": Color(0.50, 0.44, 0.36), "cloth": Color(0.42, 0.38, 0.30), "bg": Color(0.35, 0.33, 0.30)},
}

# helm, weapon, mount, extras
const LOOK := {
	"militia": ["cap", "club", "", ""],
	"swordsmen": ["kettle", "sword", "", ""],
	"archers": ["hood", "bow", "", ""],
	"crossbowmen": ["kettle", "crossbow", "", ""],
	"pikemen": ["sallet", "pike", "", ""],
	"knights": ["greathelm", "lance", "horse", "plume"],
	"bladedancers": ["none", "twinblade", "", "hair"],
	"longbows": ["hood", "bow", "", ""],
	"starshot": ["leafhelm", "bow", "", "glow"],
	"spearwardens": ["leafhelm", "pike", "", ""],
	"stagriders": ["leafhelm", "spear", "stag", ""],
	"shadeblades": ["hood", "sword", "", "mask"],
	"hexbolts": ["spiked", "crossbow", "", ""],
	"halberds": ["spiked", "halberd", "", ""],
	"nightriders": ["spiked", "spear", "nightmare", ""],
	"witchguard": ["crown", "staff", "", "glow"],
	"stabbers": ["none", "knife", "", "grin"],
	"shortbows": ["cap", "bow", "", "grin"],
	"spikegang": ["spiked", "pike", "", "grin"],
	"wolfriders": ["cap", "spear", "wolf", "grin"],
	"cavetrolls": ["none", "club", "", "troll"],
	"axemen": ["horned", "axe", "", "beard"],
	"throwers": ["none", "javelin", "", "beard"],
	"spearclan": ["cap", "pike", "", "beard"],
	"raiders": ["horned", "axe", "horse", "beard"],
	"berserkers": ["none", "greataxe", "", "beard"],
}

var faction := ""
var unit_id := "militia"


func _init(fid := "", uid := "militia", sz := 64) -> void:
	faction = fid
	unit_id = uid
	custom_minimum_size = Vector2(sz, sz)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_portrait(self, Rect2(Vector2.ZERO, size), faction, unit_id)


static func faction_of(uid: String) -> String:
	for fid in Data.FACTIONS:
		for u in Data.FACTIONS[fid]["units"]:
			if u["id"] == uid:
				return fid
	return ""


static var _tex_cache := {}


## The painted portrait for a unit, or null if none has been added yet.
static func painted(uid: String) -> Texture2D:
	if not _tex_cache.has(uid):
		_tex_cache[uid] = null
		for ext in ["jpg", "png", "webp"]:
			var path := "res://assets/units/%s.%s" % [uid, ext]
			if ResourceLoader.exists(path):
				_tex_cache[uid] = load(path)
				break
	return _tex_cache[uid]


static func draw_portrait(ci: CanvasItem, r: Rect2, fid: String, uid: String) -> void:
	var tex := painted(uid)
	if tex:
		# Centre-crop to a square so any aspect ratio still fills the slot.
		var tw := float(tex.get_width())
		var th := float(tex.get_height())
		var side := minf(tw, th)
		var src := Rect2((tw - side) / 2.0, (th - side) / 2.0, side, side)
		ci.draw_texture_rect_region(tex, r, src)
		ci.draw_rect(r, Color(0.13, 0.09, 0.08), false, maxf(1.0, r.size.x / 40.0))
		return
	if fid == "" and uid != "militia":
		fid = faction_of(uid)
	var race: Dictionary = RACE.get(fid, RACE[""])
	var look: Array = LOOK.get(uid, LOOK["militia"])
	var s := r.size.x / 64.0
	var o := r.position
	var P := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
	var ink := Color(0.12, 0.08, 0.05)
	# Frame and background.
	ci.draw_rect(r, race["bg"].darkened(0.35))
	ci.draw_circle(P.call(32, 30), 30 * s, race["bg"])
	ci.draw_circle(P.call(26, 22), 16 * s, race["bg"].lightened(0.12))
	if look[3] == "glow":
		ci.draw_circle(P.call(32, 26), 22 * s, Color(0.7, 0.9, 1.0, 0.18))
	var troll: bool = look[3] == "troll"
	var skin: Color = Color(0.55, 0.58, 0.50) if troll else race["skin"]
	var armour: Color = race["armour"]
	var cloth: Color = race["cloth"]
	# Mount behind the rider.
	match look[2]:
		"horse", "nightmare":
			var hc := Color(0.40, 0.26, 0.16) if look[2] == "horse" else Color(0.12, 0.10, 0.14)
			_poly(ci, [P.call(4, 64), P.call(6, 38), P.call(12, 24), P.call(20, 20), P.call(24, 30), P.call(22, 64)], hc)
			_poly(ci, [P.call(12, 24), P.call(4, 30), P.call(2, 26), P.call(10, 18)], hc.darkened(0.2))
			ci.draw_circle(P.call(12, 26), 1.4 * s, Color(1, 0.3, 0.2) if look[2] == "nightmare" else ink)
			if fid == "men":
				_poly(ci, [P.call(6, 40), P.call(14, 26), P.call(22, 30), P.call(20, 64), P.call(8, 64)], cloth)
		"stag":
			var sc := Color(0.62, 0.46, 0.28)
			_poly(ci, [P.call(4, 64), P.call(6, 40), P.call(12, 28), P.call(20, 26), P.call(22, 64)], sc)
			for k in [-1, 1]:
				ci.draw_polyline(PackedVector2Array([P.call(14, 26), P.call(12 + k * 4, 14), P.call(10 + k * 7, 8)]), Color(0.9, 0.85, 0.7), 1.6 * s)
				ci.draw_line(P.call(12 + k * 4, 14), P.call(16 + k * 6, 12), Color(0.9, 0.85, 0.7), 1.4 * s)
		"wolf":
			var wc := Color(0.38, 0.36, 0.36)
			_poly(ci, [P.call(2, 64), P.call(4, 44), P.call(10, 34), P.call(20, 36), P.call(22, 64)], wc)
			_poly(ci, [P.call(10, 34), P.call(2, 40), P.call(4, 34), P.call(9, 30)], wc.darkened(0.2))
			_poly(ci, [P.call(12, 34), P.call(14, 26), P.call(17, 34)], wc)
			ci.draw_circle(P.call(8, 35), 1.2 * s, Color(1, 0.8, 0.2))
	# Body / shoulders.
	var bw := 26.0 if troll else 20.0
	_poly(ci, [P.call(32 - bw, 64), P.call(32 - bw + 4, 46), P.call(32, 41), P.call(32 + bw - 4, 46), P.call(32 + bw, 64)], cloth)
	_poly(ci, [P.call(32 - bw + 6, 64), P.call(32 - bw + 7, 48), P.call(32, 44), P.call(32 + bw - 7, 48), P.call(32 + bw - 6, 64)], armour)
	ci.draw_line(P.call(32, 44), P.call(32, 64), armour.darkened(0.3), 1.2 * s)
	# Head.
	var hy := 30.0
	var hr := 12.0 if troll else 9.5
	_ears(ci, P, race["ears"], skin, hy, s)
	ci.draw_circle(P.call(32, hy), hr * s, skin)
	ci.draw_circle(P.call(34, hy + 2), hr * 0.85 * s, skin.darkened(0.08))
	ci.draw_circle(P.call(30, hy - 1), hr * 0.8 * s, skin)
	# Face.
	var eye := Color(1, 0.85, 0.2) if fid == "goblins" or troll else (Color(0.85, 0.2, 0.3) if fid == "darkelves" else ink)
	ci.draw_circle(P.call(28.5, hy), 1.3 * s, eye)
	ci.draw_circle(P.call(35.5, hy), 1.3 * s, eye)
	ci.draw_line(P.call(26, hy - 3), P.call(30.5, hy - 2.2), ink, 1.0 * s)
	ci.draw_line(P.call(33.5, hy - 2.2), P.call(38, hy - 3), ink, 1.0 * s)
	match look[3]:
		"grin":
			ci.draw_line(P.call(27, hy + 5), P.call(37, hy + 5), ink, 1.2 * s)
			for k in 3:
				_poly(ci, [P.call(28 + k * 3, hy + 5), P.call(29.5 + k * 3, hy + 7.5), P.call(31 + k * 3, hy + 5)], Color(0.95, 0.92, 0.8))
		"troll":
			ci.draw_line(P.call(27, hy + 6), P.call(37, hy + 6), ink, 1.4 * s)
			_poly(ci, [P.call(28, hy + 6), P.call(29, hy + 2), P.call(30, hy + 6)], Color(0.95, 0.92, 0.8))
			_poly(ci, [P.call(34, hy + 6), P.call(35, hy + 2), P.call(36, hy + 6)], Color(0.95, 0.92, 0.8))
		"beard":
			_poly(ci, [P.call(24, hy + 2), P.call(40, hy + 2), P.call(38, hy + 12), P.call(32, hy + 16), P.call(26, hy + 12)], Color(0.55, 0.30, 0.12))
		"mask":
			ci.draw_rect(Rect2(P.call(24, hy + 2), Vector2(16, 6) * s), Color(0.1, 0.08, 0.12))
		_:
			ci.draw_line(P.call(30, hy + 5), P.call(34, hy + 5), skin.darkened(0.35), 1.0 * s)
	if look[3] == "hair":
		_poly(ci, [P.call(22, hy - 4), P.call(32, hy - 12), P.call(42, hy - 4), P.call(44, hy + 14), P.call(40, hy + 4), P.call(24, hy + 4), P.call(20, hy + 14)], Color(0.95, 0.88, 0.6))
	_helm(ci, P, look[0], armour, cloth, hy, hr, s)
	if look[3] == "plume":
		_poly(ci, [P.call(32, hy - 12), P.call(40, hy - 22), P.call(44, hy - 18), P.call(36, hy - 10)], cloth.lightened(0.2))
	_weapon(ci, P, look[1], s)
	ci.draw_rect(r, Color(0.85, 0.7, 0.35), false, maxf(1.5, 2.0 * s))


static func _poly(ci: CanvasItem, pts: Array, c: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array(pts), c)


static func _ears(ci: CanvasItem, P: Callable, kind: String, skin: Color, hy: float, s: float) -> void:
	match kind:
		"long":
			_poly(ci, [P.call(23, hy - 1), P.call(14, hy - 9), P.call(24, hy + 3)], skin.darkened(0.06))
			_poly(ci, [P.call(41, hy - 1), P.call(50, hy - 9), P.call(40, hy + 3)], skin.darkened(0.06))
		"huge":
			_poly(ci, [P.call(24, hy - 2), P.call(8, hy - 6), P.call(13, hy + 1), P.call(24, hy + 4)], skin.darkened(0.08))
			_poly(ci, [P.call(40, hy - 2), P.call(56, hy - 6), P.call(51, hy + 1), P.call(40, hy + 4)], skin.darkened(0.08))
		_:
			ci.draw_circle(P.call(22.5, hy + 1), 2.5 * s, skin.darkened(0.08))
			ci.draw_circle(P.call(41.5, hy + 1), 2.5 * s, skin.darkened(0.08))


static func _helm(ci: CanvasItem, P: Callable, kind: String, armour: Color, cloth: Color, hy: float, hr: float, s: float) -> void:
	var metal := armour.lightened(0.15)
	var shade := armour.darkened(0.25)
	match kind:
		"kettle":
			_poly(ci, [P.call(19, hy - 3), P.call(45, hy - 3), P.call(41, hy - 6), P.call(38, hy - 13), P.call(26, hy - 13), P.call(23, hy - 6)], metal)
			ci.draw_line(P.call(19, hy - 3), P.call(45, hy - 3), shade, 1.5 * s)
		"sallet":
			_poly(ci, [P.call(22, hy - 2), P.call(24, hy - 11), P.call(32, hy - 14), P.call(40, hy - 11), P.call(44, hy + 2), P.call(40, hy - 2)], metal)
		"greathelm":
			ci.draw_rect(Rect2(P.call(22, hy - 13), Vector2(20, 22) * s), metal)
			ci.draw_rect(Rect2(P.call(36, hy - 13), Vector2(6, 22) * s), shade)
			ci.draw_line(P.call(24, hy - 1), P.call(40, hy - 1), Color(0.1, 0.1, 0.1), 2.0 * s)
			ci.draw_line(P.call(32, hy + 1), P.call(32, hy + 8), Color(0.1, 0.1, 0.1), 1.2 * s)
		"hood":
			_poly(ci, [P.call(20, hy + 10), P.call(20, hy - 4), P.call(26, hy - 13), P.call(34, hy - 15), P.call(42, hy - 8), P.call(44, hy + 10), P.call(40, hy + 2), P.call(40, hy - 6), P.call(32, hy - 10), P.call(24, hy - 5), P.call(24, hy + 4)], cloth.darkened(0.15))
		"leafhelm":
			_poly(ci, [P.call(22, hy - 2), P.call(24, hy - 10), P.call(32, hy - 20), P.call(40, hy - 10), P.call(42, hy - 2), P.call(32, hy - 7)], Color(0.86, 0.74, 0.36))
			ci.draw_line(P.call(32, hy - 20), P.call(32, hy - 7), Color(0.6, 0.48, 0.2), 1.0 * s)
		"spiked":
			_poly(ci, [P.call(21, hy - 2), P.call(24, hy - 11), P.call(32, hy - 14), P.call(40, hy - 11), P.call(43, hy - 2)], metal)
			for x in [24, 32, 40]:
				_poly(ci, [P.call(x - 2.5, hy - 10), P.call(x, hy - 20 + absf(x - 32) * 0.4), P.call(x + 2.5, hy - 10)], shade)
		"horned":
			_poly(ci, [P.call(21, hy - 2), P.call(24, hy - 11), P.call(32, hy - 14), P.call(40, hy - 11), P.call(43, hy - 2)], metal)
			_poly(ci, [P.call(23, hy - 8), P.call(12, hy - 14), P.call(10, hy - 24), P.call(16, hy - 15), P.call(25, hy - 11)], Color(0.92, 0.88, 0.74))
			_poly(ci, [P.call(41, hy - 8), P.call(52, hy - 14), P.call(54, hy - 24), P.call(48, hy - 15), P.call(39, hy - 11)], Color(0.92, 0.88, 0.74))
		"cap":
			_poly(ci, [P.call(22, hy - 4), P.call(26, hy - 12), P.call(38, hy - 12), P.call(42, hy - 4)], cloth.darkened(0.1))
		"crown":
			_poly(ci, [P.call(23, hy - 7), P.call(23, hy - 15), P.call(27, hy - 11), P.call(32, hy - 18), P.call(37, hy - 11), P.call(41, hy - 15), P.call(41, hy - 7)], Color(0.55, 0.15, 0.5))
			ci.draw_circle(P.call(32, hy - 10), 1.6 * s, Color(0.6, 0.95, 1.0))


static func _weapon(ci: CanvasItem, P: Callable, kind: String, s: float) -> void:
	var wood := Color(0.45, 0.30, 0.15)
	var steel := Color(0.85, 0.87, 0.9)
	match kind:
		"sword":
			ci.draw_line(P.call(50, 62), P.call(50, 22), steel, 3.0 * s)
			ci.draw_line(P.call(44, 50), P.call(56, 50), Color(0.7, 0.55, 0.2), 2.5 * s)
		"twinblade":
			ci.draw_line(P.call(46, 62), P.call(58, 24), steel, 2.0 * s)
			ci.draw_line(P.call(18, 62), P.call(6, 24), steel, 2.0 * s)
		"knife":
			ci.draw_line(P.call(50, 62), P.call(52, 40), steel, 2.5 * s)
		"bow":
			var pts := PackedVector2Array()
			for i in 13:
				var a := lerpf(-1.2, 1.2, i / 12.0)
				pts.append(P.call(46 + cos(a) * 10, 40 + sin(a) * 22))
			ci.draw_polyline(pts, wood, 2.5 * s)
			ci.draw_line(pts[0], pts[pts.size() - 1], Color(0.9, 0.9, 0.85), 0.8 * s)
		"crossbow":
			ci.draw_line(P.call(36, 54), P.call(58, 46), wood, 3.5 * s)
			ci.draw_polyline(PackedVector2Array([P.call(50, 38), P.call(56, 47), P.call(54, 56)]), steel, 2.0 * s)
		"pike", "spear":
			ci.draw_line(P.call(52, 64), P.call(52, 2), wood, 2.2 * s)
			_poly(ci, [P.call(49, 8), P.call(52, -2 + 2), P.call(55, 8)], steel)
		"halberd":
			ci.draw_line(P.call(52, 64), P.call(52, 2), wood, 2.2 * s)
			_poly(ci, [P.call(52, 10), P.call(61, 8), P.call(61, 20), P.call(52, 16)], steel)
		"lance":
			ci.draw_line(P.call(40, 64), P.call(60, 4), Color(0.9, 0.88, 0.8), 3.0 * s)
		"axe":
			ci.draw_line(P.call(50, 64), P.call(50, 26), wood, 2.5 * s)
			_poly(ci, [P.call(50, 28), P.call(60, 24), P.call(60, 38), P.call(50, 34)], steel)
		"greataxe":
			ci.draw_line(P.call(50, 64), P.call(50, 14), wood, 3.0 * s)
			_poly(ci, [P.call(50, 16), P.call(62, 10), P.call(62, 30), P.call(50, 24)], steel)
			_poly(ci, [P.call(50, 16), P.call(40, 10), P.call(40, 30), P.call(50, 24)], steel.darkened(0.15))
		"javelin":
			for k in 3:
				ci.draw_line(P.call(46 + k * 3, 64), P.call(50 + k * 4, 18), wood, 1.6 * s)
				_poly(ci, [P.call(48.5 + k * 4, 20), P.call(50 + k * 4, 14), P.call(51.5 + k * 4, 20)], steel)
		"club":
			ci.draw_line(P.call(50, 64), P.call(54, 24), wood, 4.0 * s)
			ci.draw_circle(P.call(54, 24), 6 * s, wood.darkened(0.15))
		"staff":
			ci.draw_line(P.call(52, 64), P.call(52, 8), Color(0.2, 0.15, 0.2), 2.5 * s)
			ci.draw_circle(P.call(52, 8), 4 * s, Color(0.5, 0.95, 1.0))
			ci.draw_circle(P.call(52, 8), 7 * s, Color(0.5, 0.95, 1.0, 0.25))
