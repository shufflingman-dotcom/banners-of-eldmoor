class_name Data
## Static game data: factions, units, terrain, castles, prices.
## Everything balance-related lives here so it can be tuned in one place.

## Army scale: population, harvests, treasuries and armies are all this many
## times the v0.1 numbers, so armies run to the thousands. Battle results and
## race balance don't change with it (losses are proportional).
const SCALE := 10

const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]
const AUTUMN := 2
const WINTER := 3
## Autumn harvest fair: this share of the season's taxes comes in again as extra gold.
const HARVEST_GOLD := 0.25
const RESOURCES := ["food", "wood", "stone", "iron"]
const SELL_PRICE := {"food": 2, "wood": 2, "stone": 3, "iron": 4}
## Merchants sell building materials for gold, at 2.5x what they pay for them, so making
## your own is always cheaper but a land without forests or quarries can still build.
const BUY_PRICE := {"wood": 5, "stone": 7, "iron": 10}

const LORD_COLORS := [
	Color(0.80, 0.15, 0.15), Color(0.15, 0.35, 0.85), Color(0.95, 0.75, 0.10),
	Color(0.55, 0.20, 0.70), Color(0.95, 0.50, 0.10), Color(0.90, 0.90, 0.90),
]

# Unit roles drive the rock-paper-scissors in battle:
#   pike beats cavalry, cavalry beats ranged, ranged shoots before melee.
const ROLE_NAMES := {"melee": "Infantry", "ranged": "Ranged", "pike": "Spears", "cavalry": "Cavalry", "elite": "Elite"}

# Shared neutral defenders.
const MILITIA := {"id": "militia", "name": "Militia", "role": "melee", "atk": 1.5, "def": 1.5, "rng": 0.0, "hp": 1.0, "gold": 0, "iron": 0, "food": 0.5}

const FACTIONS := {
	"men": {
		"name": "Men of the West",
		"blurb": "Balanced soldiers and the best stone castles.",
		"emblem": "cross",
		"castle_bonus": 0.25, "ranged_bonus": 0.0, "melee_bonus": 0.0, "forest_bonus": 0.0, "hill_bonus": 0.0,
		"growth": 1.15, "tax": 1.25,
		"units": [
			{"id": "swordsmen", "name": "Swordsmen", "role": "melee", "atk": 3.0, "def": 3.0, "rng": 0.0, "hp": 2.3, "gold": 4, "iron": 0, "food": 1.0},
			{"id": "archers", "name": "Archers", "role": "ranged", "atk": 1.0, "def": 1.0, "rng": 3.0, "hp": 1.5, "gold": 3, "iron": 0, "food": 1.0},
			{"id": "crossbowmen", "name": "Crossbowmen", "role": "ranged", "atk": 1.5, "def": 2.0, "rng": 3.5, "hp": 1.5, "gold": 5, "iron": 1, "food": 1.0},
			{"id": "pikemen", "name": "Pikemen", "role": "pike", "atk": 2.0, "def": 4.5, "rng": 0.0, "hp": 2.0, "gold": 3, "iron": 0, "food": 1.0},
			{"id": "knights", "name": "Knights", "role": "cavalry", "atk": 6.0, "def": 5.0, "rng": 0.0, "hp": 4.0, "gold": 11, "iron": 2, "food": 2.0},
		],
	},
	"elves": {
		"name": "High Elves",
		"blurb": "Deadly bowmen who fight best in forests. Few but costly.",
		"emblem": "leaf",
		"castle_bonus": 0.0, "ranged_bonus": 0.3, "melee_bonus": 0.0, "forest_bonus": 0.25, "hill_bonus": 0.0,
		"growth": 0.95, "tax": 1.25,
		"units": [
			{"id": "bladedancers", "name": "Bladedancers", "role": "melee", "atk": 4.0, "def": 3.0, "rng": 0.0, "hp": 2.0, "gold": 5, "iron": 0, "food": 1.0},
			{"id": "longbows", "name": "Longbows", "role": "ranged", "atk": 1.5, "def": 1.5, "rng": 3.5, "hp": 1.5, "gold": 4, "iron": 0, "food": 1.0},
			{"id": "starshot", "name": "Starshot Archers", "role": "ranged", "atk": 2.0, "def": 2.0, "rng": 5.0, "hp": 2.0, "gold": 9, "iron": 1, "food": 1.0},
			{"id": "spearwardens", "name": "Spearwardens", "role": "pike", "atk": 2.5, "def": 4.0, "rng": 0.0, "hp": 2.0, "gold": 5, "iron": 0, "food": 1.0},
			{"id": "stagriders", "name": "Stag Riders", "role": "cavalry", "atk": 5.0, "def": 4.0, "rng": 1.0, "hp": 3.5, "gold": 12, "iron": 1, "food": 2.0},
		],
	},
	"darkelves": {
		"name": "Dark Elves",
		"blurb": "Vicious raiders with poisoned bolts and nightmare cavalry.",
		"emblem": "crescent",
		"castle_bonus": 0.0, "ranged_bonus": 0.15, "melee_bonus": 0.15, "forest_bonus": 0.0, "hill_bonus": 0.0,
		"growth": 1.0, "tax": 1.3,
		"units": [
			{"id": "shadeblades", "name": "Shadeblades", "role": "melee", "atk": 4.0, "def": 2.5, "rng": 0.0, "hp": 2.0, "gold": 4, "iron": 0, "food": 1.0},
			{"id": "hexbolts", "name": "Hexbolt Crossbows", "role": "ranged", "atk": 1.5, "def": 2.0, "rng": 4.0, "hp": 1.5, "gold": 6, "iron": 1, "food": 1.0},
			{"id": "halberds", "name": "Barbed Halberds", "role": "pike", "atk": 3.0, "def": 3.5, "rng": 0.0, "hp": 2.0, "gold": 5, "iron": 1, "food": 1.0},
			{"id": "nightriders", "name": "Nightmare Riders", "role": "cavalry", "atk": 6.5, "def": 4.0, "rng": 0.0, "hp": 3.5, "gold": 13, "iron": 1, "food": 2.0},
			{"id": "witchguard", "name": "Witch Guard", "role": "elite", "atk": 7.0, "def": 5.0, "rng": 2.0, "hp": 4.0, "gold": 16, "iron": 2, "food": 1.5},
		],
	},
	"goblins": {
		"name": "Goblin Hordes",
		"blurb": "Cheap, weak and endless. They breed fast and love the hills.",
		"emblem": "skull",
		"castle_bonus": -0.1, "ranged_bonus": 0.0, "melee_bonus": 0.0, "forest_bonus": 0.0, "hill_bonus": 0.25,
		"growth": 1.25, "tax": 0.75,
		"units": [
			{"id": "stabbers", "name": "Stabbers", "role": "melee", "atk": 1.8, "def": 1.5, "rng": 0.0, "hp": 1.0, "gold": 1, "iron": 0, "food": 0.5},
			{"id": "shortbows", "name": "Shortbows", "role": "ranged", "atk": 1.0, "def": 1.0, "rng": 1.5, "hp": 1.0, "gold": 1, "iron": 0, "food": 0.5},
			{"id": "spikegang", "name": "Spike Gang", "role": "pike", "atk": 1.5, "def": 2.5, "rng": 0.0, "hp": 1.2, "gold": 2, "iron": 0, "food": 0.5},
			{"id": "wolfriders", "name": "Wolf Riders", "role": "cavalry", "atk": 4.0, "def": 2.0, "rng": 0.0, "hp": 2.5, "gold": 5, "iron": 0, "food": 1.5},
			{"id": "cavetrolls", "name": "Cave Trolls", "role": "elite", "atk": 10.0, "def": 6.0, "rng": 0.0, "hp": 9.0, "gold": 28, "iron": 0, "food": 4.0},
		],
	},
	"barbarians": {
		"name": "Barbarian Clans",
		"blurb": "Fearsome axe warriors and raiders. Poor at building walls.",
		"emblem": "axe",
		"castle_bonus": -0.15, "ranged_bonus": 0.0, "melee_bonus": 0.15, "forest_bonus": 0.0, "hill_bonus": 0.1,
		"growth": 1.05, "tax": 0.9,
		"units": [
			{"id": "axemen", "name": "Axemen", "role": "melee", "atk": 4.0, "def": 2.0, "rng": 0.0, "hp": 2.0, "gold": 3, "iron": 0, "food": 1.0},
			{"id": "throwers", "name": "Javelin Throwers", "role": "ranged", "atk": 2.0, "def": 1.5, "rng": 2.0, "hp": 1.5, "gold": 3, "iron": 0, "food": 1.0},
			{"id": "spearclan", "name": "Spear Clan", "role": "pike", "atk": 2.5, "def": 3.0, "rng": 0.0, "hp": 2.0, "gold": 3, "iron": 0, "food": 1.0},
			{"id": "raiders", "name": "Horse Raiders", "role": "cavalry", "atk": 5.0, "def": 3.0, "rng": 0.0, "hp": 3.0, "gold": 8, "iron": 1, "food": 2.0},
			{"id": "berserkers", "name": "Berserkers", "role": "elite", "atk": 8.0, "def": 2.5, "rng": 0.0, "hp": 3.0, "gold": 10, "iron": 1, "food": 1.5},
		],
	},
}

const FACTION_ORDER := ["men", "elves", "darkelves", "goblins", "barbarians"]

# Production per 100 population per turn.
const TERRAIN := {
	"plains": {"name": "Plains", "food": 10, "wood": 1, "stone": 0, "iron": 0, "militia": 1.0, "def": 0.0},
	"forest": {"name": "Forest", "food": 4, "wood": 7, "stone": 0, "iron": 0, "militia": 1.0, "def": 0.1},
	"hills": {"name": "Hills", "food": 4, "wood": 1, "stone": 4, "iron": 2, "militia": 1.2, "def": 0.15},
	"mountains": {"name": "Mountains", "food": 1, "wood": 0, "stone": 6, "iron": 4, "militia": 1.4, "def": 0.3},
	"marsh": {"name": "Marsh", "food": 5, "wood": 3, "stone": 0, "iron": 1, "militia": 0.8, "def": 0.2},
}

# Castle levels. "def" multiplies defender toughness.
const CASTLES := [
	{"name": "None", "gold": 0, "wood": 0, "stone": 0, "iron": 0, "def": 1.0, "tax": 1.0},
	{"name": "Palisade", "gold": 60 * SCALE, "wood": 30 * SCALE, "stone": 0, "iron": 0, "def": 1.35, "tax": 1.1},
	{"name": "Keep", "gold": 150 * SCALE, "wood": 20 * SCALE, "stone": 40 * SCALE, "iron": 0, "def": 1.75, "tax": 1.25},
	{"name": "Citadel", "gold": 300 * SCALE, "wood": 30 * SCALE, "stone": 100 * SCALE, "iron": 20 * SCALE, "def": 2.3, "tax": 1.4},
]

const DIFFICULTY := ["Easy", "Normal", "Hard"]
const AI_GOLD_BONUS := [0.8, 1.0, 1.35]
const AI_ATTACK_RATIO := [1.9, 1.5, 1.25]
## The player's starting gold and the rivals' starting armies, by difficulty.
const PLAYER_START_GOLD := [1.5, 1.0, 1.0]
const AI_START_ARMY := [0.8, 1.0, 1.25]
const DIFFICULTY_INFO := [
	"Easy: rivals earn less gold, start with smaller armies, attack only when sure of winning and gladly make peace. You start with extra gold.",
	"Normal: a fair fight. Rivals play as well as you do and make peace when it suits them.",
	"Hard: rivals earn a third more gold, start with bigger armies, take more risks, gang up on you and drive hard bargains.",
]

const DEFAULT_LORD_NAMES := ["Aldric", "Maewen", "Grusk", "Thyra", "Vorn", "Isolde"]
const DEFAULT_HOUSES := ["Oakhold", "Silverglade", "Ashcrag", "Ironmere", "Duskfen", "Highmoor"]


static func faction(fid: String) -> Dictionary:
	return FACTIONS[fid]


static func unit(fid: String, uid: String) -> Dictionary:
	if uid == "militia":
		return MILITIA
	for u in FACTIONS[fid]["units"]:
		if u["id"] == uid:
			return u
	return MILITIA


static func unit_any(uid: String) -> Dictionary:
	if uid == "militia":
		return MILITIA
	for fid in FACTIONS:
		for u in FACTIONS[fid]["units"]:
			if u["id"] == uid:
				return u
	return MILITIA
