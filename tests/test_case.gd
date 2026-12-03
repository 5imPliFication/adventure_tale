class_name TestCase
extends RefCounted
## Minimal test base. Methods named test_* are run by tests/run_tests.gd.
## A fresh instance is created for every test method.

var failures: Array[String] = []


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func check_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	if typeof(actual) != typeof(expected) and not (_is_number(actual) and _is_number(expected)):
		failures.append("%s: expected %s (%s), got %s (%s)" % [message, expected, type_string(typeof(expected)), actual, type_string(typeof(actual))])
	elif actual != expected:
		failures.append("%s: expected %s, got %s" % [message, expected, actual])


func check_near(actual: float, expected: float, tolerance: float, message: String = "") -> void:
	if absf(actual - expected) > tolerance:
		failures.append("%s: expected %s ± %s, got %s" % [message, expected, tolerance, actual])


func _is_number(v: Variant) -> bool:
	return v is int or v is float


## A tiny, fully controlled content set for unit tests (independent of res://data).
static func make_db() -> GameDB:
	var db := GameDB.new()
	db.rules = {
		"abilities": ["STR", "DEX", "END", "INT", "WIS", "CHA", "FAI", "MND"],
		"ability_names": {"STR": "Strength"},
		"hp_stat": "END",
		"leveling": {"points_per_level": 5},
		"charisma": {"stat": "CHA", "per_point": 0.02, "max_discount": 0.3, "max_penalty": 0.2},
		"parley_dc": 14,
		"difficulties": {"normal": {}, "hard": {"enemy_hp": 2.0, "enemy_atk": 1.5, "gold": 0.5, "xp": 1.0}},
		"enemy_scaling": {"hp_per_level": 0.5, "atk_per_level": 0.1, "def_per_level": 0.1},
		"hp_scale": 10,
		"mana": {"stat": "MND", "base": 10, "per_point": 2, "per_level": 5, "regen_per_turn": 3},
		"ability_min": 1,
		"ability_max": 20,
		"standard_array": [15, 14, 13, 12, 11, 10, 9, 8],
		"xp_thresholds": [0, 100, 250],
		"proficiency_by_level": [2, 2, 3],
		"natural_20_auto_success": true,
		"natural_1_auto_fail": true,
		"default_event_weight": 10,
		"recent_event_memory": 1,
		"start_event": "start",
		"fallback_event": "fallback",
		"end_reasons": {"died": "Died", "retired": "Retired"},
		"flee_dc": 12,
		"combat": {"base_defense": 5, "defense_scaling": {"END": 0.5}, "atk_per_level": 2, "min_damage": 1,
			"perfect_roll": 20, "fumble_roll": 1,
			"roll_multipliers": [0.5, 0.6, 0.68, 0.75, 0.8, 0.85, 0.9, 0.94, 0.97, 1.0, 1.03, 1.06, 1.1, 1.14, 1.18, 1.23, 1.28, 1.34, 1.42, 1.5],
			"unarmed": {"name": "Fists", "power": 5, "scaling": {"STR": 0.5}}},
		"defeat_text": "Defeated.",
	}
	db.classes = {
		"fighter": {"id": "fighter", "name": "Fighter", "hit_die": 10,
			"stat_priority": ["STR", "END", "DEX", "WIS", "CHA", "FAI", "MND", "INT"],
			"proficiencies": ["STR", "END"], "starting_gold": 10,
			"starting_items": ["sword"], "starting_traits": ["tough"],
			"combat_actions": ["strike", "second_wind", "guard"]},
		"rogue": {"id": "rogue", "name": "Rogue", "hit_die": 8,
			"stat_priority": ["DEX", "INT", "CHA", "END", "WIS", "MND", "STR", "FAI"],
			"proficiencies": ["DEX"], "starting_gold": 0,
			"combat_actions": ["strike", "bolt", "missile", "blast", "hide"]},
	}
	db.class_order.assign(["fighter", "rogue"])
	db.items = {
		"sword": {"id": "sword", "name": "Sword", "value": 10, "tags": ["weapon"], "slot": "hand", "power": 20,
			"scaling": {"STR": 1.0}, "requires": {"STR": 12}, "check_bonus": {"STR": 1}},
		"knife": {"id": "knife", "name": "Knife", "value": 4, "tags": ["weapon"], "slot": "hand", "power": 10,
			"scaling": {"DEX": 1.0}, "requires": {"DEX": 9}},
		"axe": {"id": "axe", "name": "Axe", "value": 30, "tags": ["weapon"], "slot": "two_hands", "power": 30,
			"scaling": {"STR": 1.0}, "requires": {"STR": 14}},
		"claymore": {"id": "claymore", "name": "Claymore", "value": 60, "tags": ["weapon"], "slot": "two_hands", "power": 40,
			"scaling": {"STR": 1.2}, "requires": {"STR": 18}},
		"shield": {"id": "shield", "name": "Shield", "value": 10, "tags": ["armor"], "slot": "hand", "def": 8},
		"armor": {"id": "armor", "name": "Armor", "value": 40, "tags": ["armor"], "slot": "torso", "def": 10},
		"ring": {"id": "ring", "name": "Ring", "value": 60, "tags": ["jewelry"], "slot": "accessory", "def": 2, "advantage": ["WIS"]},
		"orb": {"id": "orb", "name": "Orb", "value": 20, "tags": ["magic"], "slot": "trinket", "magic": 6},
		"ether": {"id": "ether", "name": "Ether", "value": 12, "tags": ["potion"], "consumable": true, "use": {"mana": 20}},
		"charm": {"id": "charm", "name": "Charm", "value": 5, "tags": ["junk"], "advantage": ["CHA"]},
		"pelt": {"id": "pelt", "name": "Pelt", "value": 7, "tags": ["pelt"]},
		"potion": {"id": "potion", "name": "Potion", "value": 10, "tags": ["potion"], "consumable": true, "use": {"hp": 50}},
		"cursed": {"id": "cursed", "name": "Cursed Idol", "value": 1, "tags": ["junk"], "use": {"hp": -999}},
	}
	db.traits = {
		"tough": {"id": "tough", "name": "Tough", "check_bonus": {"END": 1}},
		"limp": {"id": "limp", "name": "Limp", "disadvantage": ["DEX"]},
		"mighty": {"id": "mighty", "name": "Mighty", "atk": 10, "def": 5, "max_hp": 50, "max_mana": 7},
		"lucky": {"id": "lucky", "name": "Lucky", "roll_bonus": 1},
	}
	db.enemies = {
		"golem": {"id": "golem", "name": "Golem", "hp": "1000", "atk": 10, "def": 0,
			"passives": {"resist": {"physical": 0.5, "lightning": -0.5}, "immune": ["bleed"]},
			"phases": [{"hp_below": 0.5, "text": "The golem rages!", "applies": [{"status": "rage", "level": 2}]}]},
		"rat": {"id": "rat", "name": "Rat", "hp": "30", "atk": 10, "def": 0, "xp": 10, "gold": 2, "parley": true,
			"loot": [{"item": "potion", "chance": 1.0}]},
		"ogre": {"id": "ogre", "name": "Ogre", "hp": "5000", "atk": 1000, "def": 500},
	}
	db.actions = {
		"strike": {"id": "strike", "name": "Attack", "kind": "attack", "stat": "weapon"},
		"second_wind": {"id": "second_wind", "name": "Second Wind", "kind": "heal", "heal": "40", "scaling": {"END": 1.0},
			"mana_cost": 10, "uses_per_combat": 1},
		"bolt": {"id": "bolt", "name": "Bolt", "kind": "attack", "power": 10, "scaling": {"INT": 1.0}, "mana_cost": 5},
		"missile": {"id": "missile", "name": "Missile", "kind": "auto", "power": 30, "mana_cost": 8, "uses_per_combat": 1},
		"guard": {"id": "guard", "name": "Guard", "kind": "buff", "mana_cost": 0, "applies": [{"status": "fortify", "level": 2, "target": "self"}]},
		"hide": {"id": "hide", "name": "Hide", "kind": "buff", "applies": [{"status": "stealth", "level": 1, "target": "self"}]},
		"blast": {"id": "blast", "name": "Blast", "kind": "attack", "area": true, "power": 10, "scaling": {"INT": 1.0}, "mana_cost": 30},
	}
	db.statuses = {
		"bleed": {"id": "bleed", "name": "Bleed", "kind": "debuff", "duration": 3, "dot_pct": 0.1, "max_level": 3},
		"stun": {"id": "stun", "name": "Stun", "kind": "debuff", "duration": 1, "skip_turn": true, "max_level": 1},
		"rage": {"id": "rage", "name": "Rage", "kind": "buff", "duration": 3, "atk_pct": 0.5, "max_level": 3},
		"fortify": {"id": "fortify", "name": "Fortify", "kind": "buff", "duration": 3, "def_pct": 0.5, "max_level": 3},
		"regen": {"id": "regen", "name": "Regen", "kind": "buff", "duration": 3, "heal_pct": 0.1, "max_level": 3},
		"stealth": {"id": "stealth", "name": "Stealth", "kind": "buff", "duration": 2, "consume_on_attack": true,
			"guaranteed_crit": true, "max_level": 1},
	}
	db.races = {
		"elf": {"id": "elf", "name": "Elf", "stats": {"DEX": 2, "END": -1}, "bonus_points": 1, "passives": {"dodge": 0.05}},
	}
	db.race_order.assign(["elf"])
	db.companions = {
		"dog": {"id": "dog", "name": "Dog", "hp": 50, "atk": 20, "def": 0},
	}
	db.shops = {
		"store": {"id": "store", "name": "Store", "buy_multiplier": 1.0, "sell_multiplier": 0.5, "buys": ["all"],
			"stock": ["potion", {"item": "armor", "count": 1}]},
		"furrier": {"id": "furrier", "name": "Furrier", "buy_multiplier": 1.5, "sell_multiplier": 1.0, "buys": ["pelt"],
			"stock": ["potion"]},
	}
	db.events = {
		"start": {"id": "start", "title": "Start", "text": "Hello {name} the {class}.", "chain_only": true,
			"choices": [{"label": "Go", "outcome": {"text": "Off you go.", "effects": {"xp": 10}}}]},
		"fallback": {"id": "fallback", "title": "Fallback", "text": "Nothing.", "weight": 1,
			"choices": [{"label": "Wait", "outcome": {"text": "..."}}]},
		"trap": {"id": "trap", "title": "Trap", "text": "A trap.",
			"choices": [
				{"label": "Dodge", "check": {"stat": "DEX", "dc": 12},
					"success": {"text": "Dodged.", "effects": {"xp": 20}},
					"failure": {"text": "Ouch.", "effects": {"hp": -3}, "next": "aftermath"}},
				{"label": "Pay", "requires": {"gold": 50}, "outcome": {"text": "Paid."}},
				{"label": "Secret", "requires": {"class": "rogue"}, "hide_if_locked": true, "outcome": {"text": "Sneaky."}},
				{"label": "Retire", "outcome": {"text": "Bye.", "effects": {"end_run": "retired"}}},
				{"label": "Fight rats", "outcome": {"text": "Rats!", "combat": {"enemies": ["rat", "rat"],
					"victory": {"text": "Won.", "effects": {"set_flags": ["won"]}, "next": "aftermath"},
					"flee": {"text": "Ran.", "next": "aftermath"}}}},
				{"label": "Fight ogre", "outcome": {"text": "Uh oh.", "combat": {"enemies": ["ogre"],
					"victory": {"text": "How?"}}}},
				{"label": "Shop", "outcome": {"text": "A store!", "shop": "store", "next": "aftermath"}},
			]},
		"aftermath": {"id": "aftermath", "title": "Aftermath", "text": "Hurting.", "chain_only": true,
			"choices": [{"label": "Limp on", "outcome": {"text": "Onward."}}]},
		"locked": {"id": "locked", "title": "Locked", "text": "Needs a flag.", "requires": {"flags": "key"},
			"choices": [{"label": "Ok", "outcome": {"text": "Ok."}}]},
		"single": {"id": "single", "title": "Once", "text": "Only once.", "once": true,
			"choices": [{"label": "Ok", "outcome": {"text": "Ok."}}]},
	}
	db.event_ids.assign(db.events.keys())
	db.event_ids.sort()
	return db


static func make_run(db: GameDB, class_id: String = "fighter") -> RunState:
	var run := RunState.new()
	run.character = Character.create(db, class_id, "Tess")
	return run
