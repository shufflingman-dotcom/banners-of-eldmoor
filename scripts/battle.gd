class_name Battle
extends RefCounted
## Auto-resolved battle, stepped one round at a time so the UI can show it.

var attacker_lord: int
var defender_lord: int  # -1 = neutral
var province_id: int
var from_id: int
var att: Dictionary  # unit_id -> int
var def: Dictionary
var att_start: Dictionary
var def_start: Dictionary
var castle_mult := 1.0
var castle_level := 0  # the castle on the contested province (0 = none)
var retreated := false  # the attacker sounded the retreat
var terrain := "plains"
var round_no := 0
var max_rounds := 16
var finished := false
var winner := ""  # "attacker" / "defender"
var log_lines: Array[String] = []
var att_faction := ""
var def_faction := ""
var att_hero := -1  # index into Game.heroes, see heroes.gd
var def_hero := -1
var routed := {}  # defenders who fled the field at the end (for the battle view)
var kind := ""  # "" = a normal attack, "assault" = a siege camp storms, "relief" = breaking a siege (see siege.gd)


func _init(a_lord: int, d_lord: int, prov: int, src: int, a_army: Dictionary, d_army: Dictionary, castle_level: int, terr: String) -> void:
	attacker_lord = a_lord
	defender_lord = d_lord
	province_id = prov
	from_id = src
	att = a_army.duplicate()
	def = d_army.duplicate()
	att_start = att.duplicate()
	def_start = def.duplicate()
	terrain = terr
	self.castle_level = castle_level
	att_faction = Game.lords[a_lord]["faction"] if a_lord >= 0 else ""
	def_faction = Game.lords[d_lord]["faction"] if d_lord >= 0 else ""
	var cb := 0.0
	if d_lord >= 0:
		cb = Data.faction(def_faction)["castle_bonus"]
	castle_mult = Data.CASTLES[castle_level]["def"] + (cb if castle_level > 0 else 0.0)
	castle_mult *= 1.0 + Data.TERRAIN[terr]["def"]
	if d_lord >= 0 and Game.shaken(d_lord) > 0:
		castle_mult *= Game.SHAKEN_DEF  # their capital has fallen (see Game._capital_fell)


func set_heroes(a_hero: int, d_hero: int) -> void:
	att_hero = a_hero
	def_hero = d_hero
	if castle_level > 0 and Heroes.wall_mult(a_hero) < 1.0:
		var land: float = 1.0 + Data.TERRAIN[terrain]["def"]
		var walls: float = castle_mult / land
		castle_mult = (1.0 + (walls - 1.0) * Heroes.wall_mult(a_hero)) * land


static func total(army: Dictionary) -> int:
	var t := 0
	for k in army:
		t += int(army[k])
	return t


static func strength(army: Dictionary) -> float:
	var s := 0.0
	for k in army:
		var u := Data.unit_any(k)
		s += army[k] * (u["atk"] + u["def"] + u["rng"]) * u["hp"] * 0.5
	return s


func _bonus(fid: String, role: String) -> float:
	if fid == "":
		return 1.0
	var f := Data.faction(fid)
	var b := 1.0
	if role == "ranged":
		b += f["ranged_bonus"]
	else:
		b += f["melee_bonus"]
	if terrain == "forest":
		b += f["forest_bonus"]
	if terrain == "hills" or terrain == "mountains":
		b += f["hill_bonus"]
	return b


## Damage `src` deals to `dst`. Returns dict unit_id -> kills.
func _volley(src: Dictionary, src_fid: String, dst: Dictionary, ranged_only: bool, dst_toughness: float) -> Dictionary:
	var dst_total := total(dst)
	var kills := {}
	if dst_total <= 0:
		return kills
	# Count enemy role mix for matchup bonuses.
	var cav_share := 0.0
	var rng_share := 0.0
	for k in dst:
		var r: String = Data.unit_any(k)["role"]
		if r == "cavalry":
			cav_share += dst[k]
		elif r == "ranged":
			rng_share += dst[k]
	cav_share /= dst_total
	rng_share /= dst_total
	var attacking := is_same(src, att)
	var hero := att_hero if attacking else def_hero
	var dmg := 0.0
	for k in src:
		var n: int = src[k]
		if n <= 0:
			continue
		var u := Data.unit_any(k)
		var power := 0.0
		if ranged_only:
			power = u["rng"] * _bonus(src_fid, "ranged") * Heroes.battle_mult(hero, u["role"], true, attacking)
		else:
			power = u["atk"] * _bonus(src_fid, u["role"]) * Heroes.battle_mult(hero, u["role"], false, attacking)
			if u["role"] == "pike":
				power *= 1.0 + cav_share * 1.5
			elif u["role"] == "cavalry":
				power *= 1.0 + rng_share * 0.8
		dmg += n * power
	dmg *= 0.05 * randf_range(0.8, 1.2)
	# Spread damage over enemy stacks in proportion to their size.
	for k in dst:
		var n: int = dst[k]
		if n <= 0:
			continue
		var u := Data.unit_any(k)
		var share := dmg * float(n) / dst_total
		var toughness: float = u["hp"] * (0.6 + u["def"] * 0.2) * dst_toughness
		var dead := share / toughness
		var whole := int(dead)
		if randf() < dead - whole:
			whole += 1
		kills[k] = mini(n, whole)
	return kills


func _apply(army: Dictionary, kills: Dictionary) -> void:
	for k in kills:
		army[k] = maxi(0, army[k] - kills[k])


## Fights one round. Returns false once the battle is over.
func step() -> bool:
	if finished:
		return false
	round_no += 1
	# Ranged volley: both sides shoot simultaneously.
	var def_tough := castle_mult * Heroes.defence_mult(def_hero)
	var k1 := _volley(att, att_faction, def, true, def_tough)
	var k2 := _volley(def, def_faction, att, true, 1.0)
	_apply(def, k1)
	_apply(att, k2)
	# Melee clash.
	var m1 := _volley(att, att_faction, def, false, def_tough)
	var m2 := _volley(def, def_faction, att, false, 1.0)
	_apply(def, m1)
	_apply(att, m2)
	var a_loss := _sum(k2) + _sum(m2)
	var d_loss := _sum(k1) + _sum(m1)
	log_lines.append("Round %d: attackers lose %d, defenders lose %d" % [round_no, a_loss, d_loss])
	_check_end()
	return not finished


func _sum(d: Dictionary) -> int:
	var s := 0
	for k in d:
		s += d[k]
	return s


func _check_end() -> void:
	var at := total(att)
	var dt := total(def)
	if dt <= 0 and at > 0:
		_finish("attacker")
	elif at <= 0:
		_finish("defender")
	elif round_no >= max_rounds:
		_finish("defender")  # siege broken off
	elif at < total(att_start) * 0.3 and Game.is_ai(attacker_lord):
		_finish("defender")  # AI attacker loses heart
	elif dt < total(def_start) * 0.15 and dt < at * 0.25:
		routed = def.duplicate()
		def.clear()
		_finish("attacker")  # defenders rout


func retreat() -> void:
	# Attacker pulls back, losing a tenth of the survivors in the rout.
	for k in att:
		att[k] = int(att[k] * 0.9)
	retreated = true
	_finish("defender")


func _finish(w: String) -> void:
	finished = true
	winner = w


func resolve_all() -> void:
	while step():
		pass
