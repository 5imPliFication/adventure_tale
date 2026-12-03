class_name ContentValidator
extends RefCounted
## Checks a GameDB for broken content: typos in keys, unknown ids, dangling "next" links,
## events that can trap the player, and story flags that are never set.
## Errors break the game; warnings are probably mistakes.

const EVENT_KEYS: Array[String] = ["id", "title", "text", "image", "location", "music", "tags", "weight", "once", "chain_only", "levels", "requires", "choices", "notes", "_source"]
const CHOICE_KEYS: Array[String] = ["label", "requires", "hide_if_locked", "check", "success", "failure", "outcome", "notes"]
const CHECK_KEYS: Array[String] = ["stat", "dc", "advantage_if", "disadvantage_if"]
const BRANCH_KEYS: Array[String] = ["text", "effects", "next", "combat", "shop"]
const COMBAT_KEYS: Array[String] = ["enemies", "victory", "flee", "flee_dc", "parley", "parley_dc"]
const TRAIT_NUMBERS: Array[String] = ["atk", "def", "magic", "max_hp", "max_mana", "roll_bonus"]
const BONUS_KEYS: Array[String] = ["check_bonus", "advantage", "disadvantage"]

var errors: Array[String] = []
var warnings: Array[String] = []

var _db: GameDB
var _stats: Array[String] = []
var _flags_set: Dictionary = {}
var _flags_needed: Dictionary = {}  # flag -> where it was required
var _next_targets: Dictionary = {}


static func run(db: GameDB) -> ContentValidator:
	var v := ContentValidator.new()
	v._db = db
	v.errors.append_array(db.load_errors)
	v._stats = db.abilities()
	v._check_rules()
	for id: String in db.class_order:
		v._check_class(id, db.class_def(id))
	for id: String in db.items:
		v._check_bonus_source("item %s" % id, db.item_def(id))
		if db.item_def(id).has("use"):
			v._check_effects("item %s › use" % id, db.item_def(id)["use"])
	for id: String in db.traits:
		v._check_bonus_source("trait %s" % id, db.trait_def(id))
		for key: String in TRAIT_NUMBERS:
			var value: Variant = db.trait_def(id).get(key, 0)
			if not (value is float or value is int):
				v.errors.append("trait %s: '%s' must be a number" % [id, key])
	for id: String in db.items:
		v._check_gear("item %s" % id, db.item_def(id))
	for id: String in db.enemies:
		v._check_enemy(id, db.enemy_def(id))
	for id: String in db.actions:
		v._check_action(id, db.action_def(id))
	for id: String in db.shops:
		v._check_shop(id, db.shop_def(id))
	for id: String in db.statuses:
		v._check_status(id, db.status_def(id))
	for id: String in db.races:
		v._check_passives("race %s" % id, db.race_def(id).get("passives", {}))
		var stats: Variant = db.race_def(id).get("stats", {})
		if stats is Dictionary:
			for stat: String in stats:
				v._expect_stat("race %s › stats" % id, stat)
		for t: String in Requirements.as_strings(db.race_def(id).get("traits", [])):
			v._expect_id("race %s › traits" % id, "trait", t, db.traits)
	for id: String in db.companions:
		var cdef := db.companion_def(id)
		for key: String in ["hp", "atk", "def"]:
			if not (cdef.get(key) is float or cdef.get(key) is int):
				v.errors.append("companion %s: '%s' must be a number" % [id, key])
		v._check_passives("companion %s" % id, cdef.get("passives", {}))
	for id: String in db.journal:
		var j := db.journal[id] as Dictionary
		if str(j.get("title", "")).is_empty() or str(j.get("flag", "")).is_empty():
			v.errors.append("journal %s: needs 'title' and 'flag'" % id)
	for id: String in db.items:
		v._check_passives("item %s" % id, db.item_def(id).get("passives", {}))
	for id: String in db.traits:
		v._check_passives("trait %s" % id, db.trait_def(id).get("passives", {}))
	var diffs: Variant = db.rule("difficulties", {})
	if not diffs is Dictionary or not diffs.has("normal"):
		v.errors.append("rules: 'difficulties' must include 'normal'")
	for id: String in db.event_ids:
		v._check_event(id, db.event_def(id))
	v._check_links()
	v._check_level_coverage()
	return v


func is_ok() -> bool:
	return errors.is_empty()


func report() -> String:
	var lines: PackedStringArray = []
	for e: String in errors:
		lines.append("ERROR   " + e)
	for w: String in warnings:
		lines.append("WARNING " + w)
	return "\n".join(lines)


# --- rules & definitions --------------------------------------------------

func _check_rules() -> void:
	if _stats.is_empty():
		errors.append("rules: 'abilities' must list at least one ability")
	var standard: Array = _db.rule("standard_array", [])
	if standard.size() != _stats.size():
		errors.append("rules: 'standard_array' needs one score per ability (%d)" % _stats.size())
	var xp: Array = _db.rule("xp_thresholds", [])
	if xp.is_empty() or int(xp[0]) != 0:
		errors.append("rules: 'xp_thresholds' must start at 0")
	for i: int in range(1, xp.size()):
		if int(xp[i]) <= int(xp[i - 1]):
			errors.append("rules: 'xp_thresholds' must be strictly increasing")
			break
	if (_db.rule("proficiency_by_level", []) as Array).size() != xp.size():
		errors.append("rules: 'proficiency_by_level' needs one entry per level (%d)" % xp.size())
	if not _db.rule("end_reasons", {}) is Dictionary or not _db.rule("end_reasons", {}).has("died"):
		errors.append("rules: 'end_reasons' must include 'died'")
	for key: String in ["start_event", "fallback_event"]:
		if not _db.events.has(str(_db.rule(key, ""))):
			errors.append("rules: '%s' must name an existing event" % key)
	if not (_db.rule("flee_dc") is float or _db.rule("flee_dc") is int):
		errors.append("rules: 'flee_dc' must be a number")
	var combat: Variant = _db.rule("combat")
	if not combat is Dictionary:
		errors.append("rules: 'combat' must be an object")
	else:
		for key: String in ["base_defense", "atk_per_level", "perfect_roll", "fumble_roll", "min_damage"]:
			if not (combat.get(key) is float or combat.get(key) is int):
				errors.append("rules › combat: '%s' must be a number" % key)
		var table: Variant = combat.get("roll_multipliers")
		if not table is Array or table.size() != 20:
			errors.append("rules › combat: 'roll_multipliers' needs exactly 20 numbers (one per d20 face)")
		else:
			for i: int in range(1, 20):
				if float(table[i]) < float(table[i - 1]):
					errors.append("rules › combat: 'roll_multipliers' must never go down as the roll goes up (face %d)" % (i + 1))
					break
		_check_scaling("rules › combat › defense_scaling", combat.get("defense_scaling", {}))
		_check_scaling("rules › combat › attack_scaling", combat.get("attack_scaling", {}))
		var unarmed: Variant = combat.get("unarmed")
		if not unarmed is Dictionary or not unarmed.has("power"):
			errors.append("rules › combat: 'unarmed' must be an object with 'name', 'power', 'scaling'")
		else:
			_check_scaling("rules › combat › unarmed", unarmed.get("scaling", {}))
	var mana: Variant = _db.rule("mana")
	if not mana is Dictionary:
		errors.append("rules: 'mana' must be an object")
	else:
		_expect_stat("rules › mana › stat", str(mana.get("stat", "")))
		for key: String in ["base", "per_point", "per_level", "regen_per_turn"]:
			if not (mana.get(key) is float or mana.get(key) is int):
				errors.append("rules › mana: '%s' must be a number" % key)
	_expect_stat("rules › hp_stat", str(_db.rule("hp_stat", "")))
	if int(_db.rule("leveling", {}).get("points_per_level", -1)) < 0:
		errors.append("rules › leveling: 'points_per_level' must be 0 or more")
	var cha: Variant = _db.rule("charisma", {})
	if cha is Dictionary and not cha.is_empty():
		_expect_stat("rules › charisma › stat", str(cha.get("stat", "")))
	if int(_db.rule("hp_scale", 0)) < 1:
		errors.append("rules: 'hp_scale' must be at least 1")
	var fallback := _db.event_def(str(_db.rule("fallback_event", "")))
	if not fallback.is_empty():
		if fallback.has("requires"):
			errors.append("rules: the fallback event must not have 'requires' (it's the last resort)")
		if bool(fallback.get("once", false)):
			errors.append("rules: the fallback event must not be 'once'")


func _check_class(id: String, def: Dictionary) -> void:
	var where := "class %s" % id
	if str(def.get("name", "")).is_empty():
		errors.append("%s: missing 'name'" % where)
	if int(def.get("hit_die", 0)) < 1:
		errors.append("%s: 'hit_die' must be a positive number" % where)
	var priority := Requirements.as_strings(def.get("stat_priority", []))
	var sorted_priority := priority.duplicate()
	sorted_priority.sort()
	var sorted_stats := _stats.duplicate()
	sorted_stats.sort()
	if sorted_priority != sorted_stats:
		errors.append("%s: 'stat_priority' must list every ability exactly once" % where)
	for stat: String in Requirements.as_strings(def.get("proficiencies", [])):
		_expect_stat(where + " › proficiencies", stat)
	for item: String in Requirements.as_strings(def.get("starting_items", [])):
		_expect_id(where + " › starting_items", "item", item, _db.items)
	for t: String in Requirements.as_strings(def.get("starting_traits", [])):
		_expect_id(where + " › starting_traits", "trait", t, _db.traits)
	var actions := Requirements.as_strings(def.get("combat_actions", []))
	var has_basic_attack := false
	for a: String in actions:
		_expect_id(where + " › combat_actions", "action", a, _db.actions)
		var adef := _db.action_def(a)
		if not adef.is_empty() and str(adef.get("kind", "")) != "heal" and int(adef.get("uses_per_combat", 0)) <= 0 \
				and int(adef.get("mana_cost", 0)) <= 0:
			has_basic_attack = true
	if not has_basic_attack:
		errors.append("%s: 'combat_actions' needs at least one free, unlimited attack, or fights can't be finished" % where)
	# Every piece of starting gear must be usable by the class's own stats.
	var c := Character.create(_db, id, "Validator")
	for item: String in Requirements.as_strings(def.get("starting_items", [])):
		var gap := c.requirement_gap(item, _db)
		if c.can_equip(item, _db) and not gap.is_empty():
			errors.append("%s › starting_items: %s can't be equipped (%s)" % [where, item, gap])


func _check_bonus_source(where: String, def: Dictionary) -> void:
	if str(def.get("name", "")).is_empty():
		errors.append("%s: missing 'name'" % where)
	var bonus: Variant = def.get("check_bonus", {})
	if bonus is Dictionary:
		for stat: String in bonus:
			_expect_stat(where + " › check_bonus", stat)
	else:
		errors.append("%s: 'check_bonus' must be an object like {\"DEX\": 1}" % where)
	for key: String in ["advantage", "disadvantage"]:
		for stat: String in Requirements.as_strings(def.get(key, [])):
			_expect_stat("%s › %s" % [where, key], stat)


# --- events -----------------------------------------------------------------

func _check_event(id: String, ev: Dictionary) -> void:
	var where := "event %s (%s)" % [id, ev.get("_source", "?")]
	_unknown_keys(where, ev, EVENT_KEYS)
	if str(ev.get("title", "")).is_empty():
		errors.append("%s: missing 'title'" % where)
	if str(ev.get("text", "")).is_empty():
		errors.append("%s: missing 'text'" % where)
	if ev.has("weight") and not ev["weight"] is float and not ev["weight"] is int:
		errors.append("%s: 'weight' must be a number" % where)
	if ev.has("requires"):
		_check_requires(where + " › requires", ev["requires"])
	var locations: Dictionary = _db.rule("locations", {})
	if not ev.has("location"):
		warnings.append("%s: no 'location' (it picks the shared background and music)" % where)
	elif not locations.has(str(ev["location"])):
		errors.append("%s: unknown location '%s' (add it to rules.locations)" % [where, ev["location"]])
	_check_levels(where, ev)
	if ev.has("levels") and bool(ev.get("chain_only", false)):
		warnings.append("%s: 'levels' does nothing on a chain_only event" % where)
	var choices: Variant = ev.get("choices")
	if not choices is Array or choices.is_empty():
		errors.append("%s: needs at least one choice" % where)
		return
	var has_open_choice := false
	for i: int in choices.size():
		if not choices[i] is Dictionary:
			errors.append("%s › choice %d: must be an object" % [where, i + 1])
			continue
		var choice: Dictionary = choices[i]
		_check_choice("%s › choice %d" % [where, i + 1], choice)
		if not choice.has("requires"):
			has_open_choice = true
	if not has_open_choice:
		errors.append("%s: every choice has 'requires', so the player can get stuck; leave one choice open" % where)


func _check_choice(where: String, choice: Dictionary) -> void:
	_unknown_keys(where, choice, CHOICE_KEYS)
	if str(choice.get("label", "")).is_empty():
		errors.append("%s: missing 'label'" % where)
	if choice.has("requires"):
		_check_requires(where + " › requires", choice["requires"])
	if choice.has("check"):
		if choice.has("outcome"):
			errors.append("%s: has both 'check' and 'outcome'; checked choices use 'success'/'failure'" % where)
		_check_check(where + " › check", choice["check"])
		for key: String in ["success", "failure"]:
			if not choice.get(key) is Dictionary:
				errors.append("%s: a checked choice needs a '%s' object" % [where, key])
			else:
				_check_branch("%s › %s" % [where, key], choice[key])
	else:
		if choice.has("success") or choice.has("failure"):
			errors.append("%s: has 'success'/'failure' but no 'check'" % where)
		if not choice.get("outcome") is Dictionary:
			errors.append("%s: needs an 'outcome' object (or a 'check' with success/failure)" % where)
		else:
			_check_branch(where + " › outcome", choice["outcome"])


func _check_check(where: String, check: Variant) -> void:
	if not check is Dictionary:
		errors.append("%s: must be an object" % where)
		return
	_unknown_keys(where, check, CHECK_KEYS)
	_expect_stat(where, str(check.get("stat", "")))
	var dc: Variant = check.get("dc")
	if not (dc is float or dc is int) or int(dc) < 1 or int(dc) > 60:
		errors.append("%s: 'dc' must be a number from 1 to 60" % where)
	for key: String in ["advantage_if", "disadvantage_if"]:
		if check.has(key):
			_check_requires("%s › %s" % [where, key], check[key])


func _check_branch(where: String, branch: Dictionary) -> void:
	_unknown_keys(where, branch, BRANCH_KEYS)
	if str(branch.get("text", "")).is_empty():
		warnings.append("%s: no 'text'; the player sees only numbers" % where)
	if branch.has("effects"):
		_check_effects(where + " › effects", branch["effects"])
	if branch.has("shop"):
		_expect_id(where + " › shop", "shop", str(branch["shop"]), _db.shops)
		if branch.has("combat"):
			errors.append("%s: can't open a shop and start a fight in the same outcome" % where)
	if branch.has("combat"):
		if branch.has("next"):
			errors.append("%s: has both 'combat' and 'next'; put 'next' inside combat.victory / combat.flee" % where)
		_check_combat(where + " › combat", branch["combat"])
	if branch.has("next"):
		var target := str(branch["next"])
		if not _db.events.has(target):
			errors.append("%s: 'next' points to unknown event '%s'" % [where, target])
		_next_targets[target] = true


func _check_combat(where: String, spec: Variant) -> void:
	if not spec is Dictionary:
		errors.append("%s: must be an object" % where)
		return
	_unknown_keys(where, spec, COMBAT_KEYS)
	var enemies := Requirements.as_strings(spec.get("enemies", []))
	if enemies.is_empty():
		errors.append("%s: 'enemies' must list at least one enemy id" % where)
	for id: String in enemies:
		_expect_id(where + " › enemies", "enemy", id, _db.enemies)
	if not spec.get("victory") is Dictionary:
		errors.append("%s: needs a 'victory' object" % where)
	for key: String in ["victory", "flee", "parley"]:
		if spec.get(key) is Dictionary:
			if spec[key].has("combat"):
				errors.append("%s › %s: can't start another fight directly; use 'next' to an event" % [where, key])
			_check_branch("%s › %s" % [where, key], spec[key])
		elif spec.has(key):
			errors.append("%s › %s: must be an object" % [where, key])
	if spec.has("flee_dc") and not (spec["flee_dc"] is float or spec["flee_dc"] is int):
		errors.append("%s › flee_dc: must be a number" % where)


# --- combat definitions -------------------------------------------------------

func _check_gear(where: String, def: Dictionary) -> void:
	if def.has("weapon") or def.has("ac_bonus") or def.has("stats"):
		errors.append("%s: 'weapon'/'ac_bonus'/'stats' are from an old combat system; use 'power', 'scaling', 'requires'" % where)
	if def.has("power"):
		if not str(def.get("slot", "")) in ["hand", "two_hands"]:
			errors.append("%s: weapons ('power') must use slot 'hand' or 'two_hands'" % where)
		if not def.get("scaling") is Dictionary or def["scaling"].is_empty():
			errors.append("%s: weapons need 'scaling', e.g. {\"DEX\": 1.0}" % where)
	if def.has("scaling"):
		_check_scaling(where + " › scaling", def["scaling"])
	var req: Variant = def.get("requires", {})
	if not req is Dictionary:
		errors.append("%s › requires: must be an object like {\"STR\": 14}" % where)
	else:
		for stat: String in req:
			_expect_stat(where + " › requires", stat)
	if def.has("slot") and not Character.SLOT_TYPES.has(str(def["slot"])):
		errors.append("%s › slot: must be one of %s" % [where, ", ".join(PackedStringArray(Character.SLOT_TYPES.keys()))])
	for key: String in ["power", "atk", "def", "magic", "value"]:
		if def.has(key) and not (def[key] is float or def[key] is int):
			errors.append("%s › %s: must be a number" % [where, key])
	if not def.has("value"):
		warnings.append("%s: no 'value', so it can't be bought or sold" % where)
	if (def.has("atk") or def.has("def") or def.has("magic")) and not def.has("slot"):
		errors.append("%s: has atk/def/magic but no 'slot', so it can never be equipped" % where)


func _check_enemy(id: String, def: Dictionary) -> void:
	var where := "enemy %s" % id
	if str(def.get("name", "")).is_empty():
		errors.append("%s: missing 'name'" % where)
	var hp := str(def.get("hp", ""))
	if Dice.parse_expr(hp).is_empty() or Dice.expr_range(hp).x < 1:
		errors.append("%s: 'hp' must be dice or a number that's always at least 1" % where)
	for key: String in ["atk", "def"]:
		if not (def.get(key) is float or def.get(key) is int):
			errors.append("%s: '%s' must be a number" % [where, key])
	_check_passives(where, def.get("passives", {}))
	if def.has("element") and not Passives.ELEMENTS.has(str(def["element"])):
		errors.append("%s: unknown element '%s'" % [where, def["element"]])
	for special: Variant in def.get("specials", []):
		if not special is Dictionary or str(special.get("name", "")).is_empty():
			errors.append("%s › specials: each needs a 'name'" % where)
			continue
		_check_applies("%s › special %s" % [where, special["name"]], special.get("applies", []))
	for phase: Variant in def.get("phases", []):
		if not phase is Dictionary or not (phase.get("hp_below") is float or phase.get("hp_below") is int):
			errors.append("%s › phases: each needs 'hp_below' (0–1)" % where)
			continue
		_check_applies("%s › phase" % where, phase.get("applies", []))
	for key: String in ["xp", "gold"]:
		if def.has(key) and not EffectApplier.is_valid_amount(def[key]):
			errors.append("%s: '%s' must be a whole number or dice" % [where, key])
	var loot: Variant = def.get("loot", [])
	if not loot is Array:
		errors.append("%s: 'loot' must be a list" % where)
		return
	for drop: Variant in loot:
		if not drop is Dictionary:
			errors.append("%s › loot: entries must be objects like {\"item\": \"rope\", \"chance\": 0.5}" % where)
			continue
		_expect_id(where + " › loot", "item", str(drop.get("item", "")), _db.items)
		var p := float(drop.get("chance", -1))
		if p < 0.0 or p > 1.0:
			errors.append("%s › loot: 'chance' must be between 0 and 1" % where)


func _check_action(id: String, def: Dictionary) -> void:
	var where := "action %s" % id
	if str(def.get("name", "")).is_empty():
		errors.append("%s: missing 'name'" % where)
	var kind := str(def.get("kind", ""))
	if not CombatRules.ACTION_KINDS.has(kind):
		errors.append("%s: 'kind' must be one of %s" % [where, ", ".join(CombatRules.ACTION_KINDS)])
	var is_weapon := str(def.get("stat", "")) == "weapon"
	if def.has("stat") and not is_weapon:
		errors.append("%s: 'stat' may only be \"weapon\"; spells use 'power' + 'scaling'" % where)
	if kind == "attack" and not is_weapon or kind == "auto":
		if not def.has("power") and not def.has("scaling"):
			errors.append("%s: spells need 'power' and/or 'scaling'" % where)
	if def.has("power") and not (def["power"] is float or def["power"] is int):
		errors.append("%s: 'power' must be a number" % where)
	if def.has("scaling"):
		_check_scaling(where + " › scaling", def["scaling"])
	if kind == "heal" and Dice.parse_expr(str(def.get("heal", ""))).is_empty():
		errors.append("%s: needs a 'heal' dice expression" % where)
	if int(def.get("mana_cost", 0)) < 0:
		errors.append("%s: 'mana_cost' can't be negative" % where)
	if def.has("element") and not Passives.ELEMENTS.has(str(def["element"])):
		errors.append("%s: unknown element '%s'" % [where, def["element"]])
	_check_applies(where, def.get("applies", []))
	if int(def.get("uses_per_combat", 0)) < 0:
		errors.append("%s: 'uses_per_combat' can't be negative (0 = unlimited)" % where)


func _check_status(id: String, def: Dictionary) -> void:
	var where := "status %s" % id
	if str(def.get("name", "")).is_empty():
		errors.append("%s: missing 'name'" % where)
	if not str(def.get("kind", "")) in ["buff", "debuff"]:
		errors.append("%s: 'kind' must be \"buff\" or \"debuff\"" % where)
	if int(def.get("duration", 0)) < 1:
		errors.append("%s: 'duration' must be at least 1 round" % where)
	if int(def.get("max_level", 1)) < 1:
		errors.append("%s: 'max_level' must be at least 1" % where)
	_check_passives(where, def.get("passives", {}))


func _check_passives(where: String, p: Variant) -> void:
	if not p is Dictionary:
		errors.append("%s › passives: must be an object" % where)
		return
	for key: String in p:
		if not Passives.KEYS.has(key):
			errors.append("%s › passives: unknown key '%s' (valid: %s)" % [where, key, ", ".join(Passives.KEYS)])
	for key: String in Passives.NUMBER_KEYS:
		if p.has(key) and not (p[key] is float or p[key] is int):
			errors.append("%s › passives › %s: must be a number" % [where, key])
	var resist: Variant = p.get("resist", {})
	if resist is Dictionary:
		for el: String in resist:
			if not Passives.ELEMENTS.has(el):
				errors.append("%s › passives › resist: unknown element '%s'" % [where, el])
	for s: String in Requirements.as_strings(p.get("immune", [])):
		_expect_id(where + " › passives › immune", "status", s, _db.statuses)
	if p.has("element") and not Passives.ELEMENTS.has(str(p["element"])):
		errors.append("%s › passives: unknown element '%s'" % [where, p["element"]])
	_check_applies(where + " › passives › on_hit", p.get("on_hit", []))


## [{"status", "level", "chance", "target"}] lists (on_hit, applies, phases, specials).
func _check_applies(where: String, list: Variant) -> void:
	if not list is Array:
		errors.append("%s: must be a list of {status, level, chance}" % where)
		return
	for entry: Variant in list:
		if not entry is Dictionary:
			errors.append("%s: entries must be objects" % where)
			continue
		_expect_id(where, "status", str(entry.get("status", "")), _db.statuses)
		var chance := float(entry.get("chance", 1.0))
		if chance < 0.0 or chance > 1.0:
			errors.append("%s: 'chance' must be 0–1" % where)
		if entry.has("target") and not str(entry["target"]) in ["self", "enemy"]:
			errors.append("%s: 'target' must be \"self\" or \"enemy\"" % where)


func _check_shop(id: String, def: Dictionary) -> void:
	var where := "shop %s" % id
	if str(def.get("name", "")).is_empty():
		errors.append("%s: missing 'name'" % where)
	for key: String in ["buy_multiplier", "sell_multiplier"]:
		if def.has(key) and not (def[key] is float or def[key] is int):
			errors.append("%s: '%s' must be a number" % [where, key])
	var stock: Variant = def.get("stock", [])
	if not stock is Array or stock.is_empty():
		errors.append("%s: 'stock' must list at least one item" % where)
	else:
		for entry: Variant in stock:
			var item := str(entry.get("item", "")) if entry is Dictionary else str(entry)
			_expect_id(where + " › stock", "item", item, _db.items)
			if entry is Dictionary:
				_check_levels("%s › stock %s" % [where, item], entry)
	var known_tags := {"all": true}
	for item_id: String in _db.items:
		for tag: String in Requirements.as_strings(_db.item_def(item_id).get("tags", [])):
			known_tags[tag] = true
	for tag: String in Requirements.as_strings(def.get("buys", ["all"])):
		if not known_tags.has(tag):
			warnings.append("%s › buys: no item has the tag '%s'" % [where, tag])


# --- requires / effects -----------------------------------------------------

func _check_requires(where: String, req: Variant) -> void:
	if not req is Dictionary:
		errors.append("%s: must be an object" % where)
		return
	for key: String in req:
		var value: Variant = req[key]
		if not Requirements.KEYS.has(key):
			errors.append("%s: unknown requirement '%s' (valid: %s)" % [where, key, ", ".join(Requirements.KEYS)])
			continue
		match key:
			"class":
				for id: String in Requirements.as_strings(value):
					_expect_id(where, "class", id, _db.classes)
			"stats":
				if not value is Dictionary:
					errors.append("%s › stats: must be an object like {\"STR\": 13}" % where)
				else:
					for stat: String in value:
						_expect_stat(where + " › stats", stat)
			"items", "no_items":
				for id: String in Requirements.as_strings(value):
					_expect_id(where, "item", id, _db.items)
			"traits", "no_traits":
				for id: String in Requirements.as_strings(value):
					_expect_id(where, "trait", id, _db.traits)
			"flags":
				for flag: String in Requirements.as_strings(value):
					_flags_needed[flag] = where
			"companion":
				if not str(value) in ["any", "none"]:
					_expect_id(where, "companion", str(value), _db.companions)
			"no_flags":
				pass
			"any":
				if not value is Array or value.is_empty():
					errors.append("%s › any: must be a non-empty list of requirement objects" % where)
				else:
					for i: int in value.size():
						_check_requires("%s › any[%d]" % [where, i], value[i])
			_:
				if not (value is float or value is int):
					errors.append("%s › %s: must be a number" % [where, key])


func _check_effects(where: String, effects: Variant) -> void:
	if not effects is Dictionary:
		errors.append("%s: must be an object" % where)
		return
	for key: String in effects:
		var value: Variant = effects[key]
		if not EffectApplier.KEYS.has(key):
			errors.append("%s: unknown effect '%s' (valid: %s)" % [where, key, ", ".join(EffectApplier.KEYS)])
			continue
		match key:
			"hp", "gold", "xp":
				if not EffectApplier.is_valid_amount(value):
					errors.append("%s › %s: must be a whole number or dice like \"-1d6\"" % [where, key])
			"stats":
				if not value is Dictionary:
					errors.append("%s › stats: must be an object like {\"STR\": 1}" % where)
				else:
					for stat: String in value:
						_expect_stat(where + " › stats", stat)
			"add_items", "remove_items":
				for id: String in Requirements.as_strings(value):
					_expect_id(where, "item", id, _db.items)
			"add_traits", "remove_traits":
				for id: String in Requirements.as_strings(value):
					_expect_id(where, "trait", id, _db.traits)
			"set_flags":
				for flag: String in Requirements.as_strings(value):
					_flags_set[flag] = true
			"random_trait":
				if Requirements.as_strings(value).is_empty():
					errors.append("%s › random_trait: list at least one trait id" % where)
				for id: String in Requirements.as_strings(value):
					_expect_id(where + " › random_trait", "trait", id, _db.traits)
			"skill_points":
				if not (value is float or value is int):
					errors.append("%s › skill_points: must be a number" % where)
			"add_companion":
				_expect_id(where, "companion", str(value), _db.companions)
			"end_run":
				if not _db.rule("end_reasons", {}).has(str(value)):
					errors.append("%s › end_run: '%s' is not in rules.end_reasons" % [where, value])


# --- cross-references -------------------------------------------------------

func _check_links() -> void:
	var start := str(_db.rule("start_event", ""))
	for id: String in _db.event_ids:
		if bool(_db.event_def(id).get("chain_only", false)) and not _next_targets.has(id) and id != start:
			warnings.append("event %s: 'chain_only' but no outcome leads to it (unreachable)" % id)
	for flag: String in _flags_needed:
		if not _flags_set.has(flag):
			warnings.append("%s: requires flag '%s', which nothing sets" % [_flags_needed[flag], flag])


func _check_levels(where: String, def: Dictionary) -> void:
	if not def.has("levels"):
		return
	var r: Variant = def["levels"]
	var cap := (_db.rule("xp_thresholds", [0]) as Array).size()
	if not r is Array or r.is_empty() or r.size() > 2:
		errors.append("%s › levels: must be [min] or [min, max]" % where)
		return
	for v: Variant in r:
		if not (v is float or v is int) or int(v) < 1 or int(v) > cap:
			errors.append("%s › levels: values must be levels 1–%d" % [where, cap])
			return
	if r.size() == 2 and int(r[0]) > int(r[1]):
		errors.append("%s › levels: min is above max" % where)


## Every level needs enough random events, or players at that level see the same few on repeat.
func _check_level_coverage() -> void:
	var cap := (_db.rule("xp_thresholds", [0]) as Array).size()
	var wanted := int(_db.rule("min_events_per_level", 0))
	for level: int in range(1, cap + 1):
		var n := 0
		for id: String in _db.event_ids:
			var ev := _db.event_def(id)
			if not bool(ev.get("chain_only", false)) and EventDirector.in_level_range(ev, level):
				n += 1
		if n < wanted:
			warnings.append("level %d: only %d random events can appear (want %d)" % [level, n, wanted])


func _check_scaling(where: String, scaling: Variant) -> void:
	if not scaling is Dictionary:
		errors.append("%s: must be an object like {\"STR\": 1.0}" % where)
		return
	for stat: String in scaling:
		_expect_stat(where, stat)
		if not (scaling[stat] is float or scaling[stat] is int):
			errors.append("%s › %s: must be a number" % [where, stat])


func _unknown_keys(where: String, data: Dictionary, allowed: Array[String]) -> void:
	for key: String in data:
		if not allowed.has(key):
			errors.append("%s: unknown key '%s'" % [where, key])


func _expect_stat(where: String, stat: String) -> void:
	if not _stats.has(stat):
		errors.append("%s: '%s' is not an ability (%s)" % [where, stat, ", ".join(_stats)])


func _expect_id(where: String, kind: String, id: String, table: Dictionary) -> void:
	if not table.has(id):
		errors.append("%s: unknown %s '%s'" % [where, kind, id])
