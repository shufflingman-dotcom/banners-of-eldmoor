class_name BattleField
extends Control
## Animated battlefield. Both armies stand on the province's terrain as crowds
## of little soldiers; each round arrows fly, the front lines charge and clash,
## and the fallen drop where they stood. The numbers still come from Battle;
## this only shows them.
##
## Built to stay fast with armies of thousands on phones: each figure stands
## for `per_fig` men (at most CAP figures a side), and every unit block is a
## single MultiMesh draw call. The terrain is painted once.

const CAP := 400
const SCALE := 2.0
const GAP := 64.0  # distance from the centre line to each front rank
const ROUND_TIME := 1.7
const NEUTRAL := Color(0.52, 0.47, 0.40)

var battle: Battle
var per_fig := 1
var colors := [NEUTRAL, NEUTRAL]
var blocks: Array = []
var busy := false

var _bg: Control
var _wall: Control
var _fx: Control
var _t := 0.0  # time into the current round
var _speed := 1.0
var _clock := 0.0
var _arrows: Array = []
var _dust: Array = []
var _deaths: Array = []  # [time, block, index, ranged]
var _outcome := ""  # "", "attacker", "defender"
var _pending_outcome := ""
var _fleeing := -1  # side running away
var _out_t := 0.0
var _depth := [0.0, 0.0]
var _wall_x := 0.0  # x of the defenders' wall, 0 when there is none
var _rng := RandomNumberGenerator.new()


func _init(b: Battle) -> void:
	battle = b
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(400, 220)
	_rng.seed = b.province_id * 7919 + b.round_no
	if b.attacker_lord >= 0:
		colors[0] = Game.lords[b.attacker_lord]["color"]
	if b.defender_lord >= 0:
		colors[1] = Game.lords[b.defender_lord]["color"]
	var most := maxi(Battle.total(b.att_start), Battle.total(b.def_start))
	per_fig = _nice(ceili(float(most) / CAP))
	var castle: int = Game.provinces[b.province_id]["castle"]
	if castle > 0:
		_wall_x = GAP - 6.0


func _ready() -> void:
	_bg = Control.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.draw.connect(_draw_ground.bind(_bg))
	add_child(_bg)
	_wall = Control.new()
	_wall.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wall.draw.connect(_draw_wall.bind(_wall))
	add_child(_wall)
	_build(0, battle.att, battle.att_faction)
	_build(1, battle.def, battle.def_faction)
	_fx = Control.new()
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.draw.connect(_draw_fx.bind(_fx))
	add_child(_fx)
	resized.connect(_layout)
	_layout()


## Rounds a men-per-figure ratio up to a friendly number for the legend.
static func _nice(n: int) -> int:
	for v in [1, 2, 3, 4, 5, 10, 15, 20, 25, 50, 75, 100, 150, 200, 250, 500, 1000]:
		if n <= v:
			return v
	return n


static func _figs(men: int, per: int) -> int:
	return 0 if men <= 0 else ceili(float(men) / per)


func _role_rank(role: String) -> int:
	match role:
		"pike":
			return 0
		"melee":
			return 1
		"elite":
			return 2
		"ranged":
			return 4
	return 3


func _build(side: int, army: Dictionary, fid: String) -> void:
	var ids: Array = army.keys().filter(func(k): return army[k] > 0)
	ids.sort_custom(func(a, b): return _role_rank(Data.unit_any(a)["role"]) < _role_rank(Data.unit_any(b)["role"]))
	for uid in ids:
		var n := _figs(army[uid], per_fig)
		var role: String = Data.unit_any(uid)["role"]
		var tex := BattleSprites.texture(uid, fid if uid == "militia" else "", colors[side])
		var w := tex.get_width() * SCALE
		var h := tex.get_height() * SCALE
		var mesh := ArrayMesh.new()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-w / 2, -h), Vector2(w / 2, -h), Vector2(w / 2, 0), Vector2(-w / 2, 0)])
		arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_2D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = n
		var mmi := MultiMeshInstance2D.new()
		mmi.multimesh = mm
		mmi.texture = tex
		mmi.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var bl := {
			"side": side, "uid": uid, "role": role, "mmi": mmi, "n": n, "alive": n,
			"home": PackedVector2Array(), "col": PackedInt32Array(), "phase": PackedFloat32Array(),
			"dead": PackedFloat32Array(), "spot": PackedVector2Array(), "tilt": PackedFloat32Array(),
		}
		for i in n:
			bl["phase"].append(_rng.randf() * TAU)
			bl["dead"].append(-1.0)
			bl["spot"].append(Vector2.ZERO)
			bl["tilt"].append(1.0 if _rng.randf() < 0.5 else -1.0)
		blocks.append(bl)


## Places every figure. Coordinates are x = pixels from the centre line
## (negative = attacker side), y = 0..1 of the field height.
func _layout() -> void:
	if size.y <= 0:
		return
	var h := size.y
	var half := size.x / 2.0
	var dy := 10.0
	var band := 0.70  # main line uses the middle of the field
	var rows := maxi(1, int(h * band / dy))
	var wing_rows := maxi(1, int(h * 0.11 / dy))
	for side in 2:
		var mine := blocks.filter(func(b): return b["side"] == side)
		# Work out how deep the army is so it fits on its half of the field.
		var cols := 0
		var gaps := 0.0
		for bl in mine:
			if bl["role"] == "cavalry":
				continue
			cols += ceili(float(bl["n"]) / rows)
			gaps += 22.0 if bl["role"] == "ranged" else 10.0
		var room := half - GAP - 50.0 - gaps
		var dx := clampf(room / maxf(1, cols), 4.0, 16.0)
		var x := GAP + (24.0 if side == 1 and _wall_x > 0 else 0.0)
		var cav_x := x
		for bl in mine:
			var n: int = bl["n"]
			var home := PackedVector2Array()
			var col := PackedInt32Array()
			home.resize(n)
			col.resize(n)
			if bl["role"] == "cavalry":
				# Split between the two wings, a little ahead of the line.
				var per_col := wing_rows * 2
				for i in n:
					var c := i / per_col
					var r := i % per_col
					var top := r % 2 == 0
					var rr := r / 2
					var yy := (48.0 / h if top else 0.86) + rr * dy / h
					home[i] = Vector2(-(cav_x - 10 + c * 13.0) if side == 0 else (cav_x - 10 + c * 13.0), yy)
					col[i] = c
			else:
				if bl["role"] == "ranged":
					x += 12.0
				var used := mini(rows, n)
				var depth := ceili(float(n) / rows)
				var y0 := 0.5 - used * dy / h / 2.0
				for i in n:
					var c := i % depth
					var r := i / depth
					var xx := x + c * dx + (dx * 0.5 if r % 2 else 0.0)
					home[i] = Vector2(-xx if side == 0 else xx, y0 + r * dy / h)
					col[i] = c
				x += depth * dx + 10.0
			# Small jitter so blocks look like people, not a grid.
			for i in n:
				home[i] += Vector2(_rng.randf_range(-1.2, 1.2), _rng.randf_range(-0.8, 0.8) / h)
			bl["home"] = home
			bl["col"] = col
		_depth[side] = x
	# Back-to-front draw order: wings at the top first, so lower figures overlap.
	for bl in blocks:
		if bl["mmi"].get_parent():
			remove_child(bl["mmi"])
	# Attackers, then the wall they are storming, then the defenders behind it.
	for side in 2:
		var order := blocks.filter(func(b): return b["side"] == side)
		order.sort_custom(func(a, b): return _block_y(a) < _block_y(b))
		for bl in order:
			add_child(bl["mmi"])
		if side == 0:
			move_child(_wall, -1)
	if _fx:
		move_child(_fx, -1)
	_bg.queue_redraw()
	_wall.queue_redraw()
	_place(0.0)


func _block_y(bl: Dictionary) -> float:
	if bl["role"] != "cavalry":
		return 0.5
	return 0.45  # wings straddle the line; draw them under the main body


func _to_screen(p: Vector2) -> Vector2:
	return Vector2(size.x / 2.0 + p.x, p.y * size.y)


## How far a figure has moved forward at the current point of the round.
func _advance(bl: Dictionary, i: int) -> float:
	if bl["role"] == "ranged" or _t <= 0.0:
		return 0.0
	var side: int = bl["side"]
	var reach := GAP - 6.0  # front ranks meet at the centre line
	if _wall_x > 0:
		# Attackers storm up to the wall; defenders step up behind it.
		reach = GAP + _wall_x - 18.0 if side == 0 else 24.0 - 14.0
	if bl["role"] == "cavalry" and _wall_x <= 0:
		reach += 14.0
	var k := 0.0
	var t := _t
	if t < 0.35:
		k = 0.0
	elif t < 0.8:
		k = smoothstep(0.35, 0.8, t)
	elif t < 1.35:
		k = 1.0
	else:
		k = 1.0 - smoothstep(1.35, ROUND_TIME, t) * 0.75
	# Rear ranks follow a little less far, so the block compresses on impact.
	return reach * k * (1.0 - minf(0.5, bl["col"][i] * 0.03))


func _process(delta: float) -> void:
	_clock += delta
	if busy:
		_t += delta * _speed
		_spawn_effects()
		if _t >= ROUND_TIME:
			_t = 0.0
			busy = false
			_settle()
	if _pending_outcome != "" and not busy and _outcome == "":
		_apply_outcome(_pending_outcome)
	if _outcome != "":
		_out_t += delta
	_tick_effects(delta * (_speed if busy else 1.0))
	_place(delta)
	_fx.queue_redraw()


func _place(_delta: float) -> void:
	if size.y <= 0:
		return
	var fighting := busy and _t > 0.75 and _t < 1.4
	var marching := busy and _t > 0.3 and _t < 0.85
	for bl in blocks:
		var mm: MultiMesh = bl["mmi"].multimesh
		var side: int = bl["side"]
		var dir := 1.0 if side == 0 else -1.0
		var home: PackedVector2Array = bl["home"]
		for i in bl["n"]:
			var dead: float = bl["dead"][i]
			if dead >= 0.0:
				var age := _clock - dead
				var k := clampf(age / 0.25, 0.0, 1.0)
				var p := _to_screen(bl["spot"][i])
				var rot: float = bl["tilt"][i] * PI * 0.5 * k
				var sc := lerpf(1.0, 0.8, k)
				mm.set_instance_transform_2d(i, Transform2D(rot, Vector2(dir * sc, sc), 0.0, p + Vector2(0, 2 * k)))
				var shade := lerpf(1.0, 0.5, k)
				mm.set_instance_color(i, Color(shade, shade * 0.88, shade * 0.85, lerpf(1.0, 0.55, k)))
				continue
			var ph: float = bl["phase"][i]
			var p := _to_screen(home[i])
			var face := dir
			p.x += _advance(bl, i) * dir
			var bob := 0.0
			if marching:
				bob = absf(sin(_clock * 11.0 + ph)) * 2.0
			if fighting and bl["col"][i] < 3 and bl["role"] != "ranged":
				p.x += sin(_clock * 16.0 + ph) * 2.5 * dir
				bob = absf(sin(_clock * 9.0 + ph)) * 1.5
			if _outcome != "":
				if side == _fleeing:
					var run := _out_t * (90.0 + 30.0 * sin(ph)) - absf(sin(ph)) * 10.0
					p.x -= maxf(0.0, run) * dir
					bob = absf(sin(_clock * 13.0 + ph)) * 2.5
					face = -dir
				else:
					bob = absf(sin(_clock * 6.0 + ph)) * 4.0 * clampf(_out_t, 0.0, 1.0)
			else:
				bob += sin(_clock * 2.0 + ph) * 0.4
			p.y -= bob
			mm.set_instance_transform_2d(i, Transform2D(0.0, Vector2(face, 1), 0.0, p))
			mm.set_instance_color(i, Color.WHITE)


## Animates one round. `before_att` / `before_def` are the armies before
## Battle.step(); the battle object already holds the survivors.
func play_round(before_att: Dictionary, before_def: Dictionary, speed := 1.0) -> void:
	_speed = speed
	_t = 0.0
	busy = true
	_deaths.clear()
	var ranged_share := [_ranged_share(before_def), _ranged_share(before_att)]
	for bl in blocks:
		var side: int = bl["side"]
		var now: Dictionary = battle.att if side == 0 else battle.def
		var target := _figs(int(now.get(bl["uid"], 0)), per_fig)
		var kill: int = bl["alive"] - target
		if kill <= 0:
			continue
		var by_arrow := int(round(kill * ranged_share[side]))
		# Arrows hit anywhere; in the melee the front ranks fall first.
		var alive_idx := []
		for i in bl["n"]:
			if bl["dead"][i] < 0.0:
				alive_idx.append(i)
		alive_idx.shuffle()
		var front := alive_idx.duplicate()
		front.sort_custom(func(a, b): return bl["col"][a] < bl["col"][b])
		var taken := {}
		for j in by_arrow:
			var i: int = alive_idx[j]
			taken[i] = true
			_deaths.append([_rng.randf_range(0.45, 0.62), bl, i])
		var left := kill - by_arrow
		for i in front:
			if left <= 0:
				break
			if taken.has(i):
				continue
			taken[i] = true
			left -= 1
			_deaths.append([_rng.randf_range(0.82, 1.4), bl, i])
		bl["alive"] = target


func _ranged_share(army: Dictionary) -> float:
	var r := 0.0
	var m := 0.0
	for k in army:
		var u := Data.unit_any(k)
		r += army[k] * u["rng"]
		m += army[k] * u["atk"]
	return 0.0 if r + m <= 0.0 else clampf(r / (r + m), 0.0, 0.8)


func _settle() -> void:
	for d in _deaths:
		_kill(d[1], d[2])
	_deaths.clear()


func _kill(bl: Dictionary, i: int) -> void:
	if bl["dead"][i] >= 0.0:
		return
	var p: Vector2 = bl["home"][i]
	var dir := 1.0 if bl["side"] == 0 else -1.0
	p.x += _advance(bl, i) * dir
	bl["spot"][i] = p
	bl["dead"][i] = _clock


## Ends the show: the loser flees, the winner cheers.
func set_outcome(winner: String) -> void:
	_pending_outcome = winner


func _apply_outcome(winner: String) -> void:
	_settle()
	busy = false
	_t = 0.0
	_outcome = winner
	_fleeing = 1 if winner == "attacker" else 0
	_out_t = 0.0
	# Catch up on any rounds that were skipped; the losers' survivors flee.
	for bl in blocks:
		var now: Dictionary = battle.att if bl["side"] == 0 else battle.def
		if bl["side"] == 1 and not battle.routed.is_empty():
			now = battle.routed  # these men run rather than die
		var target := _figs(int(now.get(bl["uid"], 0)), per_fig)
		var alive := []
		for i in bl["n"]:
			if bl["dead"][i] < 0.0:
				alive.append(i)
		alive.sort_custom(func(a, b): return bl["col"][a] < bl["col"][b])
		for j in maxi(0, alive.size() - target):
			_kill(bl, alive[j])
		bl["alive"] = target


func _spawn_effects() -> void:
	var t := _t
	# Volleys loose at the start of the round.
	if t < 0.25:
		for bl in blocks:
			if bl["role"] != "ranged":
				continue
			var chance := 0.12 * _speed
			for i in bl["n"]:
				if bl["dead"][i] >= 0.0 or _rng.randf() > chance or _arrows.size() > 140:
					continue
				var from := _to_screen(bl["home"][i]) + Vector2(0, -16)
				var to := _random_enemy(bl["side"])
				if to == Vector2.INF:
					continue
				_arrows.append({"a": from, "b": to, "t": 0.0, "dur": _rng.randf_range(0.3, 0.42)})
	# Deaths due by now.
	var still := []
	for d in _deaths:
		if d[0] <= t:
			_kill(d[1], d[2])
		else:
			still.append(d)
	_deaths = still
	# Dust and steel where the lines meet.
	if t > 0.75 and t < 1.4 and _dust.size() < 90:
		for side in 2:
			if _rng.randf() < 0.6:
				var x := _contact_x(side)
				var y := _rng.randf_range(0.2, 0.8) * size.y
				_dust.append({"p": Vector2(x, y), "t": 0.0, "spark": _rng.randf() < 0.35})


func _contact_x(side: int) -> float:
	var cx := size.x / 2.0
	if _wall_x > 0:
		return cx + _wall_x + _rng.randf_range(-10, 6)
	return cx + _rng.randf_range(-14, 14) + (-4 if side == 0 else 4)


func _random_enemy(side: int) -> Vector2:
	var enemy := blocks.filter(func(b): return b["side"] != side and b["alive"] > 0)
	if enemy.is_empty():
		return Vector2.INF
	var bl: Dictionary = enemy[_rng.randi() % enemy.size()]
	var i := _rng.randi() % int(bl["n"])
	var dir := 1.0 if bl["side"] == 0 else -1.0
	var p: Vector2 = bl["home"][i]
	p.x += _advance(bl, i) * dir
	return _to_screen(p) + Vector2(_rng.randf_range(-6, 6), -6)


func _tick_effects(dt: float) -> void:
	var keep := []
	for a in _arrows:
		a["t"] += dt
		if a["t"] < a["dur"]:
			keep.append(a)
	_arrows = keep
	keep = []
	for d in _dust:
		d["t"] += dt
		if d["t"] < 0.6:
			keep.append(d)
	_dust = keep


func _draw_fx(ci: Control) -> void:
	for a in _arrows:
		var k: float = a["t"] / a["dur"]
		var lift := -sin(k * PI) * 46.0
		var p: Vector2 = a["a"].lerp(a["b"], k) + Vector2(0, lift)
		var k2 := minf(1.0, k + 0.06)
		var q: Vector2 = a["a"].lerp(a["b"], k2) + Vector2(0, -sin(k2 * PI) * 46.0)
		var d := (q - p).normalized() * 7.0
		ci.draw_line(p - d, p, Color(0.2, 0.14, 0.08), 1.5)
		ci.draw_line(p, p + d * 0.3, Color(0.85, 0.85, 0.9), 1.5)
	for d in _dust:
		var k: float = d["t"] / 0.6
		if d["spark"]:
			var c := Color(1.0, 0.95, 0.7, 1.0 - k)
			var r := 3.0 + k * 6.0
			ci.draw_line(d["p"] + Vector2(-r, -r), d["p"] + Vector2(r, r), c, 1.2)
			ci.draw_line(d["p"] + Vector2(-r, r), d["p"] + Vector2(r, -r), c, 1.2)
		else:
			ci.draw_circle(d["p"] + Vector2(0, -k * 10.0), 4.0 + k * 9.0, Color(0.72, 0.64, 0.5, 0.45 * (1.0 - k)))
	# Each army's standard behind its lines.
	for side in 2:
		if _outcome != "" and side == _fleeing:
			continue
		var dir := -1.0 if side == 0 else 1.0
		var base := Vector2(size.x / 2.0 + dir * minf(_depth[side] + 18.0, size.x / 2.0 - 24.0), size.y * 0.5 + 14.0)
		var top := base + Vector2(0, -64)
		ci.draw_line(base, top, Color(0.32, 0.22, 0.12), 3.0)
		ci.draw_circle(top, 3.0, BattleSprites.GOLD)
		var pts := PackedVector2Array()
		var fl := -dir
		for j in 9:
			var u := j / 8.0
			pts.append(top + Vector2(fl * u * 34.0, 4.0 + sin(_clock * 5.0 - u * 4.0) * 3.0 * u))
		for j in range(8, -1, -1):
			var u := j / 8.0
			pts.append(top + Vector2(fl * u * 34.0, 24.0 + sin(_clock * 5.0 - u * 4.0) * 3.0 * u))
		ci.draw_colored_polygon(pts, colors[side])
		ci.draw_polyline(pts, colors[side].darkened(0.5), 1.0)


# ---------------------------------------------------------------- terrain

const GROUND := {
	"plains": [Color(0.47, 0.58, 0.29), Color(0.55, 0.64, 0.33)],
	"forest": [Color(0.32, 0.45, 0.24), Color(0.38, 0.50, 0.27)],
	"hills": [Color(0.52, 0.55, 0.32), Color(0.60, 0.60, 0.38)],
	"mountains": [Color(0.52, 0.50, 0.44), Color(0.60, 0.57, 0.50)],
	"marsh": [Color(0.38, 0.44, 0.30), Color(0.44, 0.48, 0.34)],
}


func _ellipse(ci: Control, c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for j in 20:
		var a := TAU * j / 20.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_colored_polygon(pts, col)


func _draw_ground(ci: Control) -> void:
	var w := size.x
	var h := size.y
	var rng := RandomNumberGenerator.new()
	rng.seed = battle.province_id * 31 + 5
	var terr := battle.terrain if GROUND.has(battle.terrain) else "plains"
	var g: Array = GROUND[terr]
	ci.draw_rect(Rect2(0, 0, w, h), g[0])
	# Soft patches of lighter and darker ground.
	for j in 40:
		var c := Vector2(rng.randf() * w, rng.randf() * h)
		var col: Color = g[1] if rng.randf() < 0.5 else g[0].darkened(0.08)
		col.a = 0.5
		_ellipse(ci, c, rng.randf_range(30, 110), rng.randf_range(10, 34), col)
	match terr:
		"hills":
			for j in 7:
				var c := Vector2(rng.randf() * w, rng.randf() * h)
				var rx := rng.randf_range(80, 200)
				_ellipse(ci, c + Vector2(6, 8), rx, rx * 0.35, Color(0.3, 0.32, 0.18, 0.35))
				_ellipse(ci, c, rx, rx * 0.35, g[1].lightened(0.06))
				_ellipse(ci, c - Vector2(rx * 0.2, rx * 0.08), rx * 0.6, rx * 0.18, g[1].lightened(0.14))
		"mountains":
			for j in 30:
				var c := Vector2(rng.randf() * w, rng.randf() * h)
				var s := rng.randf_range(4, 14)
				_ellipse(ci, c + Vector2(2, 3), s, s * 0.6, Color(0, 0, 0, 0.25))
				_ellipse(ci, c, s, s * 0.6, Color(0.62, 0.60, 0.56))
				_ellipse(ci, c - Vector2(s * 0.3, s * 0.2), s * 0.5, s * 0.3, Color(0.74, 0.72, 0.68))
		"marsh":
			for j in 16:
				var c := Vector2(rng.randf() * w, rng.randf() * h)
				var rx := rng.randf_range(20, 70)
				_ellipse(ci, c, rx, rx * 0.3, Color(0.28, 0.40, 0.42, 0.85))
				_ellipse(ci, c - Vector2(4, 2), rx * 0.6, rx * 0.12, Color(0.55, 0.68, 0.70, 0.5))
				for r in 6:
					var p := c + Vector2(rng.randf_range(-rx, rx), rng.randf_range(-rx * 0.35, rx * 0.35) - 2)
					ci.draw_line(p, p + Vector2(rng.randf_range(-2, 2), -9), Color(0.36, 0.42, 0.2), 1.5)
	# Grass tufts and wildflowers.
	for j in int(w * h / 900.0):
		var p := Vector2(rng.randf() * w, rng.randf() * h)
		var col: Color = g[0].darkened(0.25)
		ci.draw_line(p, p + Vector2(-2, -5), col, 1.0)
		ci.draw_line(p, p + Vector2(2, -5), col, 1.0)
		if terr == "plains" and rng.randf() < 0.15:
			ci.draw_circle(p + Vector2(0, -6), 1.5, [Color(0.95, 0.9, 0.4), Color(0.95, 0.95, 0.95), Color(0.85, 0.4, 0.5)][rng.randi() % 3])
	# Woods crowd the top and bottom edges of a forest field.
	if terr == "forest":
		for edge in [0.0, 1.0]:
			for j in int(w / 18.0):
				var x := rng.randf() * w
				var y: float = edge * h + (rng.randf_range(-10, 34) if edge == 0.0 else rng.randf_range(-34, 10))
				_tree(ci, Vector2(x, y), rng.randf_range(12, 20), rng)
		for j in 6:
			_tree(ci, Vector2(rng.randf() * w, rng.randf_range(0.15, 0.85) * h), rng.randf_range(10, 15), rng)
	if terr == "mountains":
		# Crags along the far edge.
		for j in int(w / 40.0) + 2:
			var x := j * 40.0 + rng.randf_range(-10, 10)
			var top := rng.randf_range(-10, 18)
			var pts := PackedVector2Array([Vector2(x - 40, 40), Vector2(x, top), Vector2(x + 40, 40)])
			ci.draw_colored_polygon(pts, Color(0.48, 0.46, 0.44))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(x - 8, top + 10), Vector2(x, top), Vector2(x + 7, top + 9)]), Color(0.93, 0.93, 0.95))
	# Darken the edges so the eye stays on the fight.
	for j in 8:
		var a := 0.05
		ci.draw_rect(Rect2(0, 0, w, 4 + j * 4), Color(0, 0, 0, a))
		ci.draw_rect(Rect2(0, h - 4 - j * 4, w, 4 + j * 4), Color(0, 0, 0, a))
	ci.draw_rect(Rect2(0, 0, w, h), UIKit.WOOD, false, 3.0)


func _tree(ci: Control, p: Vector2, s: float, rng: RandomNumberGenerator) -> void:
	_ellipse(ci, p + Vector2(4, 3), s, s * 0.45, Color(0, 0, 0, 0.25))
	ci.draw_rect(Rect2(p.x - 2, p.y - s * 0.6, 4, s * 0.6), Color(0.32, 0.22, 0.12))
	var green := Color(0.16, 0.32, 0.16).lightened(rng.randf() * 0.15)
	ci.draw_circle(p + Vector2(0, -s), s * 0.8, green)
	ci.draw_circle(p + Vector2(-s * 0.25, -s * 1.15), s * 0.45, green.lightened(0.15))


func _draw_wall(ci: Control) -> void:
	if _wall_x <= 0:
		return
	var level: int = Game.provinces[battle.province_id]["castle"]
	var x := size.x / 2.0 + _wall_x
	var h := size.y
	if level == 1:
		# Palisade of sharpened stakes.
		var y := 6.0
		while y < h:
			ci.draw_rect(Rect2(x - 3, y - 12, 6, 16), Color(0.45, 0.30, 0.16))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(x - 3, y - 12), Vector2(x, y - 17), Vector2(x + 3, y - 12)]), Color(0.55, 0.40, 0.24))
			ci.draw_line(Vector2(x - 3, y - 12), Vector2(x - 3, y + 4), Color(0.25, 0.16, 0.08), 1.0)
			y += 7.0
		return
	var thick := 10.0 if level == 2 else 15.0
	var stone := Color(0.66, 0.63, 0.58)
	ci.draw_rect(Rect2(x - thick / 2 + 4, 0, thick, h), Color(0, 0, 0, 0.3))
	ci.draw_rect(Rect2(x - thick / 2, 0, thick, h), stone)
	var y := 0.0
	while y < h:
		ci.draw_line(Vector2(x - thick / 2, y), Vector2(x + thick / 2, y), stone.darkened(0.25), 1.0)
		ci.draw_rect(Rect2(x - thick / 2 - 3, y, 3, 5), stone.lightened(0.1))
		y += 9.0
	var towers := [0.12, 0.88] if level == 2 else [0.08, 0.36, 0.64, 0.92]
	for ty in towers:
		var c := Vector2(x, ty * h)
		var r := thick * 1.3
		ci.draw_circle(c + Vector2(3, 3), r, Color(0, 0, 0, 0.3))
		ci.draw_circle(c, r, stone.darkened(0.05))
		ci.draw_circle(c, r * 0.7, stone.lightened(0.08))
		ci.draw_arc(c, r, 0, TAU, 20, stone.darkened(0.35), 1.5)
