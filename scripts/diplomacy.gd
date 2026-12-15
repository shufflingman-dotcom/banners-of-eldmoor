class_name Diplomacy
extends RefCounted
## Truces, alliances, tribute and broken oaths between lords.
##
## Everything lives in Game.diplo (saved with the game):
##   pacts  "a:b" (a < b) -> {kind: "truce"/"alliance", until: season index, since}
##   trust  "a>b"         -> how much lord a trusts lord b (-100 .. 100, 0 = unknown)
##   shame  "a"           -> season index until which lord a is an oathbreaker
##   offers [{from, to, kind, gold, made}]  proposals waiting for a human lord
##   asked  "a>b"         -> season index a last asked b (so nobody nags every turn)
##
## Rules: lords with a pact never attack each other (the AI obeys; a human may break
## their word, which ends the pact, makes every lord trust them less and brands them an
## oathbreaker for two years). A truce lasts two years. An alliance lasts until broken,
## and allies are keener to attack whoever attacks their friends.

const TRUCE_SEASONS := 8
const SHAME_SEASONS := 8
const ASK_COOLDOWN := 4
const KINDS := {"truce": "Truce", "alliance": "Alliance"}
## Willingness to make peace with a human, by difficulty (easy rivals are friendlier).
const DIFF_MOOD := [20.0, 0.0, -15.0]


static func now() -> int:
	return Game.year * 4 + Game.season


static func _d() -> Dictionary:
	var d: Dictionary = Game.diplo
	for k in ["pacts", "trust", "shame", "asked"]:
		if not d.has(k) or typeof(d[k]) != TYPE_DICTIONARY:
			d[k] = {}
	if not d.has("offers") or typeof(d["offers"]) != TYPE_ARRAY:
		d["offers"] = []
	return d


static func _pk(a: int, b: int) -> String:
	return "%d:%d" % [mini(a, b), maxi(a, b)]


static func _tk(a: int, b: int) -> String:
	return "%d>%d" % [a, b]


static func _valid(a: int, b: int) -> bool:
	return a >= 0 and b >= 0 and a != b and a < Game.lords.size() and b < Game.lords.size()


# ------------------------------------------------------------ queries

## The pact between two lords ({} when they are at war).
static func pact(a: int, b: int) -> Dictionary:
	if not _valid(a, b):
		return {}
	var p: Dictionary = _d()["pacts"].get(_pk(a, b), {})
	if p.is_empty():
		return {}
	if p["kind"] == "truce" and int(p["until"]) <= now():
		return {}
	return p


static func at_peace(a: int, b: int) -> bool:
	return not pact(a, b).is_empty()


static func allied(a: int, b: int) -> bool:
	return pact(a, b).get("kind", "") == "alliance"


## May lord `a` attack lands held by `b` without breaking its word? (-1 = free folk.)
static func can_attack(a: int, b: int) -> bool:
	return b < 0 or a == b or not at_peace(a, b)


## Seasons left on a truce (0 when none, -1 for an alliance).
static func seasons_left(a: int, b: int) -> int:
	var p := pact(a, b)
	if p.is_empty():
		return 0
	if p["kind"] == "alliance":
		return -1
	return int(p["until"]) - now()


static func trust(a: int, b: int) -> float:
	return float(_d()["trust"].get(_tk(a, b), 0.0))


static func add_trust(a: int, b: int, n: float) -> void:
	if not _valid(a, b):
		return
	_d()["trust"][_tk(a, b)] = clampf(trust(a, b) + n, -100.0, 100.0)


static func is_oathbreaker(a: int) -> bool:
	return int(_d()["shame"].get(str(a), -1)) > now()


## A word for how lord `a` feels about lord `b`.
static func mood_word(a: int, b: int) -> String:
	var t := trust(a, b)
	if allied(a, b):
		return "Loyal ally"
	if t >= 40:
		return "Friendly"
	if t >= 10:
		return "Warm"
	if t > -15:
		return "Wary"
	if t > -50:
		return "Hostile"
	return "Hates you"


static func status_text(a: int, b: int) -> String:
	var p := pact(a, b)
	if p.is_empty():
		return "At war"
	if p["kind"] == "alliance":
		return "Allies"
	var n := seasons_left(a, b)
	return "Truce, %d season%s left" % [n, "" if n == 1 else "s"]


## Lands and soldiers together, for weighing who is strong.
static func power(lord_id: int) -> float:
	return Game.province_count(lord_id) * 10.0 + Game.lord_men(lord_id) / float(25 * Data.SCALE)


static func borders(a: int, b: int) -> bool:
	for p in Game.provinces:
		if p["owner"] != a:
			continue
		for n in p["neighbors"]:
			if Game.provinces[n]["owner"] == b:
				return true
	return false


## The lord with the most land, if they hold over a third of the world (else -1).
static func leader() -> int:
	var best := -1
	var best_n := 0
	for l in Game.lords:
		if not l["alive"]:
			continue
		var n := Game.province_count(l["id"])
		if n > best_n:
			best_n = n
			best = l["id"]
	return best if best_n > int(Game.provinces.size() * 0.34) else -1


## How keen lord `to` is to accept `kind` from lord `from` with `gold` offered.
## 0 or more means yes. Shown to the player as a hint before they ask.
static func willingness(from: int, to: int, kind: String, gold := 0) -> float:
	if not _valid(from, to) or not Game.lords[to]["alive"]:
		return -999.0
	var s := trust(to, from)
	# A stronger asker is easier to say yes to; a weaker one has less to offer.
	var ratio := power(from) / maxf(1.0, power(to))
	s += clampf((ratio - 1.0) * 30.0, -30.0, 40.0)
	# Hard pressed by somebody else? Friends are welcome.
	for l in Game.lords:
		var o: int = l["id"]
		if o == from or o == to or not l["alive"] or at_peace(to, o):
			continue
		if power(o) > power(to) * 1.2 and borders(to, o):
			s += 15.0
			break
	if not borders(from, to):
		s += 5.0  # nothing to lose by it
	if is_oathbreaker(from):
		s -= 60.0
	if leader() == from:
		s -= 40.0  # nobody helps the lord who is winning
	if not Game.lords[from]["ai"]:
		s += DIFF_MOOD[clampi(Game.difficulty, 0, 2)]
	s += gold_value(to, gold)
	match kind:
		"truce":
			s -= 5.0
		"alliance":
			s -= 35.0
			if not at_peace(from, to):
				s -= 20.0  # make a truce first
	return s


## How much `gold` sways lord `to` (in willingness points).
static func gold_value(to: int, gold: int) -> float:
	if gold <= 0:
		return 0.0
	var scale := maxf(80.0 * Data.SCALE, Game.province_count(to) * 12.0 * Data.SCALE)
	return minf(60.0, 25.0 * gold / scale)


## The smallest gold gift (in steps) that would make `to` accept, or -1 if none will.
static func price(from: int, to: int, kind: String) -> int:
	if willingness(from, to, kind, 0) >= 0.0:
		return 0
	var step := 50 * Data.SCALE
	for i in range(1, 41):
		var g := i * step
		if willingness(from, to, kind, g) >= 0.0:
			return g
	return -1


static func tribute_size(from: int) -> int:
	return maxi(50 * Data.SCALE, int(Game.lords[from]["gold"] * 0.2 / (10 * Data.SCALE)) * 10 * Data.SCALE)


# ------------------------------------------------------------ actions

## Proposes a pact (with an optional gold sweetener). Returns true if accepted.
static func propose(from: int, to: int, kind: String, gold := 0) -> bool:
	if not _valid(from, to) or Game.lords[from]["gold"] < gold:
		return false
	_d()["asked"][_tk(from, to)] = now()
	if willingness(from, to, kind, gold) < 0.0:
		add_trust(to, from, -3.0)
		return false
	if gold > 0:
		Game.lords[from]["gold"] -= gold
		Game.lords[to]["gold"] += gold
	make_pact(from, to, kind)
	return true


static func make_pact(a: int, b: int, kind: String) -> void:
	if not _valid(a, b):
		return
	_d()["pacts"][_pk(a, b)] = {"kind": kind, "until": now() + TRUCE_SEASONS if kind == "truce" else 0, "since": now()}
	add_trust(a, b, 10.0)
	add_trust(b, a, 10.0)
	_drop_offers(a, b)
	_tell(a, b, "%s and %s agree to a %s." % [Game.owner_name(a), Game.owner_name(b), "two-year truce" if kind == "truce" else "lasting alliance"])


## A gift of gold: buys goodwill, nothing more. Returns the trust gained.
static func send_tribute(from: int, to: int, gold: int) -> float:
	if not _valid(from, to) or gold <= 0 or Game.lords[from]["gold"] < gold:
		return 0.0
	Game.lords[from]["gold"] -= gold
	Game.lords[to]["gold"] += gold
	var gain := gold_value(to, gold) * 0.8
	add_trust(to, from, gain)
	_tell(from, to, "%s sends %s gold in tribute to %s." % [Game.owner_name(from), UIKit.num(gold), Game.owner_name(to)])
	return gain


## Lord `a` breaks its pact with `b` (or attacks while at peace). The world remembers.
static func betray(a: int, b: int) -> void:
	var p := pact(a, b)
	if p.is_empty():
		return
	_d()["pacts"].erase(_pk(a, b))
	_d()["trust"][_tk(b, a)] = -100.0
	for l in Game.lords:
		if l["id"] != a and l["id"] != b:
			add_trust(l["id"], a, -35.0)
	_d()["shame"][str(a)] = now() + SHAME_SEASONS
	var what := "alliance" if p["kind"] == "alliance" else "truce"
	var line := "%s breaks the %s with %s! Every lord in Eldmoor will remember." % [Game.owner_name(a), what, Game.owner_name(b)]
	Game.chronicle.append(line)
	Game.message.emit(line)


## Ends a pact without shame (used when a coalition turns on the leader).
static func end_pact(a: int, b: int) -> void:
	if _valid(a, b):
		_d()["pacts"].erase(_pk(a, b))


## Called when `att` attacks lands of `def`: war sours trust, and breaks any pact.
static func note_attack(att: int, def: int) -> void:
	if not _valid(att, def):
		return
	if at_peace(att, def):
		betray(att, def)
	add_trust(def, att, -20.0)
	# Allies of the victim take it personally too.
	for l in Game.lords:
		if l["id"] != att and l["id"] != def and allied(l["id"], def):
			add_trust(l["id"], att, -10.0)


## Extra value for an AI attacking lands of `owner`: an enemy of its allies, or an oathbreaker.
static func target_bonus(lord_id: int, owner: int) -> float:
	if owner < 0 or not _valid(lord_id, owner):
		return 0.0
	var v := 0.0
	for l in Game.lords:
		if l["id"] != lord_id and allied(lord_id, l["id"]) and trust(l["id"], owner) <= -20.0:
			v += 40.0
			break
	if is_oathbreaker(owner):
		v += 30.0
	return v


## Final showdown: every other lord joins against `leader_id`. Old pacts with the leader end
## (without shame), and the rest become allies of one another.
static func form_coalition(leader_id: int) -> void:
	var others: Array = Game.lords.filter(func(l): return l["alive"] and l["id"] != leader_id).map(func(l): return l["id"])
	for a in others:
		end_pact(a, leader_id)
		add_trust(a, leader_id, -30.0)
	for i in others.size():
		for j in range(i + 1, others.size()):
			_d()["pacts"][_pk(others[i], others[j])] = {"kind": "alliance", "until": 0, "since": now()}
			add_trust(others[i], others[j], 15.0)
			add_trust(others[j], others[i], 15.0)
	var line := "The lords of Eldmoor unite against %s!" % Game.owner_name(leader_id)
	Game.chronicle.append(line)
	Game.message.emit(line)


static func _tell(a: int, b: int, line: String) -> void:
	if not Game.is_ai(a) or not Game.is_ai(b) or Game.lords.any(func(l): return not l["ai"] and borders(l["id"], a)):
		Game.chronicle.append(line)
	Game.message.emit(line)


# ------------------------------------------------------------ offers to human lords

static func offers_for(lord_id: int) -> Array:
	return _d()["offers"].filter(func(o): return int(o["to"]) == lord_id)


static func _drop_offers(a: int, b: int) -> void:
	_d()["offers"] = _d()["offers"].filter(func(o): return not ((int(o["from"]) == a and int(o["to"]) == b) or (int(o["from"]) == b and int(o["to"]) == a)))


## The human answers an offer. Returns a line for the news.
static func answer(offer: Dictionary, yes: bool) -> String:
	var from := int(offer["from"])
	var to := int(offer["to"])
	_d()["offers"].erase(offer)
	if not Game.lords[from]["alive"]:
		return ""
	var kind: String = offer["kind"]
	if kind == "demand":
		var gold := int(offer["gold"])
		if yes:
			if Game.lords[to]["gold"] < gold:
				add_trust(from, to, -15.0)
				return "You cannot pay. %s is insulted." % Game.owner_name(from)
			Game.lords[to]["gold"] -= gold
			Game.lords[from]["gold"] += gold
			make_pact(from, to, "truce")
			return "You pay %s gold. %s grants you a two-year truce." % [UIKit.num(gold), Game.owner_name(from)]
		add_trust(from, to, -15.0)
		return "You refuse to pay. %s will remember." % Game.owner_name(from)
	if yes:
		make_pact(from, to, kind)
		return "You accept. %s is now %s." % [Game.owner_name(from), "your ally" if kind == "alliance" else "at truce with you"]
	add_trust(from, to, -5.0)
	return "You turn down %s's offer." % Game.owner_name(from)


static func offer_text(o: Dictionary) -> String:
	var who := Game.owner_name(int(o["from"]))
	match o["kind"]:
		"truce":
			return "%s sends an envoy: \"Let there be peace between us for two years.\" Neither of you may attack the other while it lasts." % who
		"alliance":
			return "%s sends an envoy: \"Stand with us as allies.\" Allies never attack each other and fight the same foes." % who
		"demand":
			return "%s's herald arrives: \"Pay %s gold and we will spare you for two years. Refuse, and face our armies.\"" % [who, UIKit.num(int(o["gold"]))]
	return who


# ------------------------------------------------------------ the AI's diplomacy

## Called once at the start of each AI lord's turn, before it fights.
static func ai_turn(lord_id: int) -> void:
	var me: Dictionary = Game.lords[lord_id]
	if not me["alive"]:
		return
	var my_power := power(lord_id)
	var lead := leader()
	for l in Game.lords:
		var o: int = l["id"]
		if o == lord_id or not l["alive"] or at_peace(lord_id, o) or not borders(lord_id, o):
			continue
		var last := int(_d()["asked"].get(_tk(lord_id, o), -99))
		if now() - last < ASK_COOLDOWN or randf() > 0.35:
			continue
		var their := power(o)
		var kind := ""
		var gold := 0
		if o == lead and lead != lord_id:
			continue  # nobody makes peace with the leader
		if their > my_power * 1.3:
			kind = "truce"  # the weak seek peace with the strong
		elif not l["ai"] and my_power > their * 1.8 and Game.difficulty > 0 and randf() < 0.5:
			kind = "demand"
			gold = maxi(60 * Data.SCALE, int(l["gold"] * 0.3 / (10 * Data.SCALE)) * 10 * Data.SCALE)
		elif lead >= 0 and lead != o and borders(lord_id, lead) and borders(o, lead):
			kind = "alliance" if at_peace(lord_id, o) else "truce"  # stand together against the leader
		elif trust(lord_id, o) >= 30:
			kind = "truce"
		if kind == "":
			continue
		_d()["asked"][_tk(lord_id, o)] = now()
		if not l["ai"]:
			if _d()["offers"].any(func(x): return int(x["from"]) == lord_id and int(x["to"]) == o):
				continue
			_d()["offers"].append({"from": lord_id, "to": o, "kind": kind, "gold": gold, "made": now()})
		elif kind != "demand" and willingness(lord_id, o, kind) >= 0.0:
			make_pact(lord_id, o, kind)
	# Allies who are both at peace with each other and still threatened deepen it.
	for l in Game.lords:
		var o: int = l["id"]
		if o == lord_id or not l["alive"] or not l["ai"]:
			continue
		var p := pact(lord_id, o)
		if p.get("kind", "") == "truce" and lead >= 0 and lead != o and lead != lord_id and randf() < 0.2 and willingness(lord_id, o, "alliance") >= 0.0:
			make_pact(lord_id, o, "alliance")


## Season bookkeeping: truces that end are announced; old grudges fade a little.
static func start_turn(lord_id: int) -> void:
	var d := _d()
	for k in d["pacts"].keys():
		var p: Dictionary = d["pacts"][k]
		if p["kind"] == "truce" and int(p["until"]) <= now():
			var ids: Array = k.split(":")
			var a := int(ids[0])
			var b := int(ids[1])
			if a == lord_id or b == lord_id:
				d["pacts"].erase(k)
				var line := "The truce between %s and %s has ended." % [Game.owner_name(a), Game.owner_name(b)]
				if not Game.is_ai(a) or not Game.is_ai(b):
					Game.chronicle.append(line)
	for k in d["trust"].keys():
		if k.begins_with("%d>" % lord_id):
			d["trust"][k] = move_toward(float(d["trust"][k]), 0.0, 1.0)
	# Offers to a human expire after a year, and dead lords' offers go.
	d["offers"] = d["offers"].filter(func(o): return now() - int(o["made"]) < 4 and Game.lords[int(o["from"])]["alive"])


## Loads a saved Game.diplo, making numbers numbers again.
static func from_save(d) -> Dictionary:
	if typeof(d) != TYPE_DICTIONARY:
		return {}
	Game.diplo = d
	var x := _d()
	for k in x["pacts"]:
		var p: Dictionary = x["pacts"][k]
		p["until"] = int(p.get("until", 0))
		p["since"] = int(p.get("since", 0))
	for k in x["shame"]:
		x["shame"][k] = int(x["shame"][k])
	for k in x["asked"]:
		x["asked"][k] = int(x["asked"][k])
	for k in x["trust"]:
		x["trust"][k] = float(x["trust"][k])
	for o in x["offers"]:
		for f in ["from", "to", "gold", "made"]:
			o[f] = int(o.get(f, 0))
	return x
