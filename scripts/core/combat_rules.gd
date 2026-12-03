class_name CombatRules
extends RefCounted
## ATK/DEF combat with passives and status effects. Pure functions over (RunState, GameDB, Dice).
## All tuning lives in rules.combat; see docs/content-guide.md for the full rules.
##
## Weapon ATK = weapon "power" + Σ floor(stat × weapon "scaling") + Σ floor(stat × attack_scaling)
##              + level × atk_per_level + flat "atk" from gear and traits.
## Spell ATK  = action "power" + Σ floor(stat × action "scaling") + attack_scaling + level bonus
##              + "magic" from gear and traits.
## DEF        = base_defense + Σ floor(stat × defense_scaling) + "def" from gear and traits.
##
## A round:
##   1. Player acts. Attacks throw a d20: ATK and DEF × roll_multipliers[roll] this round; 20 wins.
##      Each hit: dodge? → crit? → damage = ATK²/(ATK+DEF) × crit × (1 − resist[element]) → on-hit
##      statuses (resisted by status_resist / immunity) → the target may counter.
##   2. Companion strikes (if any).
##   3. Each living enemy acts (stunned ones skip; some use specials). Same hit pipeline vs the player
##      (or sometimes the companion).
##   4. End of round: damage over time / regen ticks, statuses count down, boss phases trigger.
## From round overtime.start_round, both sides' ATK and DEF grow by overtime.per_round each round.

const ACTION_KINDS: Array[String] = ["attack", "auto", "heal", "buff"]


static func _rule(db: GameDB, key: String, default: Variant) -> Variant:
	return db.rule("combat", {}).get(key, default)


# --- Character numbers ----------------------------------------------------------

## Σ floor(score × factor) for a {"STR": 1.0, ...} scaling map.
static func scaled(c: Character, scaling: Variant) -> int:
	var total := 0
	if scaling is Dictionary:
		for stat: String in scaling:
			total += floori(c.ability(stat) * float(scaling[stat]))
	return total


## The main-hand weapon's item definition, or the rules' unarmed strike.
static func weapon_def(c: Character, db: GameDB) -> Dictionary:
	var id := c.equipped("main_hand")
	if not id.is_empty() and db.item_def(id).has("power"):
		return db.item_def(id)
	return _rule(db, "unarmed", {"name": "Fists", "power": 5, "scaling": {"STR": 0.5}})


static func weapon_name(c: Character, db: GameDB) -> String:
	return str(weapon_def(c, db).get("name", "Fists"))


## Flat bonus from equipped items plus traits.
static func _equipped_sum(c: Character, db: GameDB, key: String) -> int:
	var total := c.trait_sum(key, db)
	for id: String in c.equipped_items():
		total += int(db.item_def(id).get(key, 0))
	return total


static func _aggression(c: Character, db: GameDB) -> int:
	return scaled(c, _rule(db, "attack_scaling", {}))


static func _level_bonus(c: Character, db: GameDB) -> int:
	return c.level * int(_rule(db, "atk_per_level", 2))


static func attack_power(c: Character, db: GameDB) -> int:
	var w := weapon_def(c, db)
	return int(w.get("power", 0)) + scaled(c, w.get("scaling", {})) + _aggression(c, db) + _level_bonus(c, db) + _equipped_sum(c, db, "atk")


static func spell_power(c: Character, action: Dictionary, db: GameDB) -> int:
	return int(action.get("power", 0)) + scaled(c, action.get("scaling", {})) + _aggression(c, db) + _level_bonus(c, db) + _equipped_sum(c, db, "magic")


static func defense(c: Character, db: GameDB) -> int:
	return int(_rule(db, "base_defense", 0)) + scaled(c, _rule(db, "defense_scaling", {})) + _equipped_sum(c, db, "def")


## Human-readable parts of ATK or DEF, e.g. ["Longsword 22", "STR 15 → +15", "Aggression +9", "Level +2"].
static func breakdown(c: Character, db: GameDB, which: String) -> Array[String]:
	var out: Array[String] = []
	var scaling: Variant
	if which == "atk":
		var w := weapon_def(c, db)
		out.append("%s %d" % [w.get("name", "Fists"), int(w.get("power", 0))])
		scaling = w.get("scaling", {})
	else:
		var base := int(_rule(db, "base_defense", 0))
		if base != 0:
			out.append("Base %d" % base)
		scaling = _rule(db, "defense_scaling", {})
	if scaling is Dictionary:
		for stat: String in scaling:
			out.append("%s %d → +%d" % [stat, c.ability(stat), floori(c.ability(stat) * float(scaling[stat]))])
	if which == "atk":
		if _aggression(c, db) != 0:
			out.append("Aggression +%d" % _aggression(c, db))
		out.append("Level +%d" % _level_bonus(c, db))
	for id: String in c.equipped_items():
		var v := int(db.item_def(id).get(which, 0))
		if v != 0:
			out.append("%s %+d" % [db.item_name(id), v])
	for id: String in c.traits:
		var v := int(db.trait_def(id).get(which, 0))
		if v != 0:
			out.append("%s %+d" % [db.trait_name(id), v])
	return out


## How a d20 roll scales ATK and DEF this round.
static func roll_multiplier(roll: int, db: GameDB) -> float:
	var table: Array = _rule(db, "roll_multipliers", [])
	if table.size() < 20:
		return 1.0
	return float(table[clampi(roll, 1, 20) - 1])


static func apply_multiplier(value: int, mult: float) -> int:
	return roundi(value * mult)


static func damage(atk: int, def: int, db: GameDB) -> int:
	var minimum := int(_rule(db, "min_damage", 1))
	if atk <= 0:
		return minimum
	return maxi(roundi(float(atk * atk) / float(atk + maxi(def, 0))), minimum)


## Both sides' ATK and DEF multiplier this round (1.0 until overtime starts).
static func overtime_mult(state: CombatState, db: GameDB) -> float:
	var ot: Dictionary = _rule(db, "overtime", {})
	var start_round := int(ot.get("start_round", 0))
	if start_round <= 0 or state.round_number < start_round:
		return 1.0
	return 1.0 + float(ot.get("per_round", 0.0)) * (state.round_number - start_round + 1)


# --- Statuses -------------------------------------------------------------------

## Applies (or strengthens/refreshes) a status in a {id: {level, turns}} map. Returns the new level,
## or 0 if it couldn't apply. Re-applying keeps the higher level and the longer duration.
static func add_status(statuses: Dictionary, id: String, level: int, db: GameDB) -> int:
	var def := db.status_def(id)
	if def.is_empty():
		return 0
	var cap := int(def.get("max_level", 3))
	var current: Dictionary = statuses.get(id, {"level": 0, "turns": 0})
	var new_level := clampi(maxi(int(current["level"]), level), 1, cap)
	statuses[id] = {"level": new_level, "turns": maxi(int(current["turns"]), int(def.get("duration", 2)))}
	return new_level


## ATK or DEF multiplier from statuses ("atk_pct" / "def_pct" per level, e.g. rage, weaken, sunder).
static func status_mult(statuses: Dictionary, key: String, db: GameDB) -> float:
	var mult := 1.0
	for id: String in statuses:
		mult *= maxf(1.0 + float(db.status_def(id).get(key, 0.0)) * int(statuses[id]["level"]), 0.1)
	return mult


static func is_stunned(statuses: Dictionary, db: GameDB) -> bool:
	for id: String in statuses:
		if bool(db.status_def(id).get("skip_turn", false)):
			return true
	return false


## Tries to land each {status, level, chance} on a target. Debuffs can be resisted or immune.
static func _apply_list(list: Array, target_statuses: Dictionary, target_passives: Dictionary, target_name: String,
		dice: Dice, db: GameDB, lines: Array[String]) -> void:
	for entry: Variant in list:
		if not entry is Dictionary:
			continue
		var id := str(entry.get("status", ""))
		var level := int(entry.get("level", 1))
		if not dice.chance(float(entry.get("chance", 1.0))):
			continue
		var def := db.status_def(id)
		if def.is_empty():
			continue
		var is_debuff := str(def.get("kind", "debuff")) == "debuff"
		if is_debuff and target_passives["immune"].has(id):
			lines.append("%s %s immune to %s." % [target_name.capitalize(), "are" if target_name == "you" else "is", def.get("name", id)])
			continue
		if is_debuff and dice.chance(float(target_passives["status_resist"])):
			lines.append("%s resist%s %s." % [target_name.capitalize(), "" if target_name in ["you", "You"] else "s", db.status_name(id, level)])
			continue
		var landed := add_status(target_statuses, id, level, db)
		if landed > 0:
			var you := target_name in ["you", "You"]
			lines.append("%s %s %s." % [target_name.capitalize(), ("gain" if you else "gains") if not is_debuff else ("suffer" if you else "suffers"),
				db.status_name(id, landed)])


static func status_list(statuses: Dictionary, db: GameDB) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in statuses:
		var def := db.status_def(id)
		out.append({"id": id, "name": db.status_name(id, int(statuses[id]["level"])), "turns": int(statuses[id]["turns"]),
			"kind": str(def.get("kind", "debuff")), "description": str(def.get("description", ""))})
	return out


# --- Actions ----------------------------------------------------------------------

## Everything the UI and resolver need about an action for this character.
static func describe_action(action_id: String, c: Character, state: CombatState, db: GameDB) -> Dictionary:
	var a := db.action_def(action_id)
	var kind := str(a.get("kind", "attack"))
	var name := str(a.get("name", action_id))
	var atk := 0
	if kind == "attack" and str(a.get("stat", "")) == "weapon":
		atk = attack_power(c, db) + int(a.get("power", 0))
		name = weapon_name(c, db) if name == "Attack" else "%s (%s)" % [name, weapon_name(c, db)]
	elif kind == "attack" or kind == "auto":
		atk = spell_power(c, a, db)
	var limit := int(a.get("uses_per_combat", 0))
	return {
		"id": action_id,
		"name": name,
		"kind": kind,
		"atk": atk,
		"element": str(a.get("element", "")),
		"heal": str(a.get("heal", "")),
		"heal_bonus": scaled(c, a.get("scaling", {})) if kind == "heal" else 0,
		"mana_cost": int(a.get("mana_cost", 0)),
		"area": bool(a.get("area", false)),
		"applies": a.get("applies", []),
		"uses_left": -1 if limit <= 0 else maxi(limit - (state.times_used(action_id) if state != null else 0), 0),
		"description": str(a.get("description", "")),
	}


## Damage (Vector2i(min, max)) against an enemy over every roll except a perfect 20,
## including the element's resistance (crits not included).
static func damage_range(desc: Dictionary, enemy_def: int, db: GameDB, resist_mult: float = 1.0) -> Vector2i:
	var lo := roll_multiplier(1, db)
	var hi := roll_multiplier(19, db)
	match str(desc["kind"]):
		"attack":
			return Vector2i(roundi(damage(apply_multiplier(desc["atk"], lo), enemy_def, db) * resist_mult),
				roundi(damage(apply_multiplier(desc["atk"], hi), enemy_def, db) * resist_mult))
		"auto":
			return Vector2i(roundi(apply_multiplier(desc["atk"], lo) * resist_mult), roundi(apply_multiplier(desc["atk"], hi) * resist_mult))
	return Vector2i.ZERO


## Why an action can't be used right now, or "" if it can.
static func action_block_reason(action_id: String, target: int, c: Character, state: CombatState, db: GameDB) -> String:
	if not db.class_def(c.class_id).get("combat_actions", []).has(action_id) or db.action_def(action_id).is_empty():
		return "Unknown action"
	var desc := describe_action(action_id, c, state, db)
	if desc["uses_left"] == 0:
		return "Used up"
	if c.mana < int(desc["mana_cost"]):
		return "Not enough mana"
	if desc["kind"] in ["attack", "auto"] and not state.living().has(target):
		return "No target"
	if desc["kind"] == "heal" and c.hp >= c.max_hp:
		return "Already at full health"
	return ""


# --- Starting a fight -----------------------------------------------------------

## Enemies scale with the player's level (rules.enemy_scaling) and the run's difficulty.
static func start(spec: Dictionary, db: GameDB, dice: Dice, player_level: int = 1, difficulty: Dictionary = {}) -> CombatState:
	var scaling: Dictionary = db.rule("enemy_scaling", {})
	var steps := maxi(player_level - 1, 0)
	var hp_mult := (1.0 + steps * float(scaling.get("hp_per_level", 0.0))) * float(difficulty.get("enemy_hp", 1.0))
	var atk_mult := (1.0 + steps * float(scaling.get("atk_per_level", 0.0))) * float(difficulty.get("enemy_atk", 1.0))
	var def_mult := 1.0 + steps * float(scaling.get("def_per_level", 0.0))
	var s := CombatState.new()
	var ids := Requirements.as_strings(spec.get("enemies", []))
	var totals := {}
	for id: String in ids:
		totals[id] = int(totals.get(id, 0)) + 1
	var seen := {}
	for id: String in ids:
		var def := db.enemy_def(id)
		var hp := maxi(roundi(dice.roll_expr(str(def.get("hp", "1"))) * hp_mult), 1)
		var name := str(def.get("name", id))
		if int(totals[id]) > 1:
			seen[id] = int(seen.get(id, 0)) + 1
			name = "%s %d" % [name, seen[id]]
		s.enemies.append({"id": id, "name": name, "hp": hp, "max_hp": hp,
			"atk": roundi(int(def.get("atk", 1)) * atk_mult), "def": roundi(int(def.get("def", 0)) * def_mult),
			"statuses": {}, "phases_done": []})
	var victory: Variant = spec.get("victory", {})
	s.victory = victory.duplicate(true) if victory is Dictionary else {}
	var flee: Variant = spec.get("flee", {})
	s.flee = flee.duplicate(true) if flee is Dictionary else {}
	s.flee_dc = int(spec.get("flee_dc", db.rule("flee_dc", 12)))
	var parley: Variant = spec.get("parley", {})
	s.parley = parley.duplicate(true) if parley is Dictionary else {}
	s.parley_dc = int(spec.get("parley_dc", db.rule("parley_dc", 14)))
	return s


# --- The hit pipeline ----------------------------------------------------------------

## One attack from attacker to defender. Returns {dodged, crit, amount}; logs and applies on-hit
## statuses. `ignore_def` is for auto-hit spells. The caller subtracts `amount` from the defender.
static func _resolve_hit(att_name: String, atk: int, att_p: Dictionary, element: String, extra_on_hit: Array,
		def_name: String, def_value: int, def_p: Dictionary, def_statuses: Dictionary,
		dice: Dice, db: GameDB, lines: Array[String], ignore_def: bool = false, force_crit: bool = false) -> Dictionary:
	if dice.chance(float(def_p["dodge"])):
		lines.append("%s dodge%s %s!" % [def_name.capitalize(), "" if def_name == "you" else "s", att_name])
		return {"dodged": true, "crit": false, "amount": 0}
	var crit := force_crit or dice.chance(float(att_p["crit"]))
	var raw := atk if ignore_def else damage(atk, def_value, db)
	if crit:
		raw = roundi(raw * (float(_rule(db, "crit_mult", 1.5)) + float(att_p["crit_mult"])))
	var mult := Passives.damage_taken_mult(def_p, element)
	var amount := roundi(raw * mult)
	if raw > 0 and mult > 0.0:
		amount = maxi(amount, int(_rule(db, "min_damage", 1)))
	var notes: PackedStringArray = []
	if crit:
		notes.append("CRIT")
	var you := def_name == "you"
	if mult == 0.0:
		notes.append("%s immune to %s" % ["you're" if you else "it's", element])
	elif mult < 0.995:
		notes.append("%s %s" % ["you resist" if you else "resisted:", element])
	elif mult > 1.005:
		notes.append("%s weak to %s!" % ["you're" if you else "it's", element])
	var element_word := "" if element == "physical" else " %s" % element
	lines.append("%s hits %s for %d%s damage%s." % [att_name, def_name, amount, element_word,
		" (%s)" % ", ".join(notes) if not notes.is_empty() else ""])
	var on_hit: Array = att_p["on_hit"].duplicate()
	on_hit.append_array(extra_on_hit)
	_apply_list(on_hit, def_statuses, def_p, def_name, dice, db, lines)
	return {"dodged": false, "crit": crit, "amount": amount}


## Counter-attack chance and power by counter level (rules.combat.counter).
static func _counter(level: int, db: GameDB) -> Dictionary:
	var c: Dictionary = _rule(db, "counter", {})
	return {"chance": minf(float(c.get("chance_per_level", 0.15)) * level, 0.9),
		"power": float(c.get("base_power", 0.4)) + float(c.get("power_per_level", 0.2)) * level}


# --- Player turn ------------------------------------------------------------------

## Resolves one player action. Caller must check action_block_reason() first.
## Returns {lines, def_mult (DEF multiplier for the enemies' turn), perfect, roll (0 if no die),
## kind, element, crit, missed, hits}. The extra fields feed sound and feedback cues.
static func player_action(action_id: String, target: int, run: RunState, db: GameDB, dice: Dice) -> Dictionary:
	var c := run.character
	var state := run.combat
	var desc := describe_action(action_id, c, state, db)
	state.uses[action_id] = state.times_used(action_id) + 1
	c.mana -= int(desc["mana_cost"])
	var lines: Array[String] = []
	var result := {"lines": lines, "def_mult": 1.0, "perfect": false, "roll": 0, "kind": str(desc["kind"]),
		"element": "", "crit": false, "missed": false, "hits": 0}
	var cost_note := " (−%d mana)" % desc["mana_cost"] if int(desc["mana_cost"]) > 0 else ""
	var my_p := Passives.for_player(c, state.player_statuses, db)
	var self_applies: Array = []
	var enemy_applies: Array = []
	for entry: Variant in desc["applies"]:
		if entry is Dictionary:
			if str(entry.get("target", "enemy")) == "self":
				self_applies.append(entry)
			else:
				enemy_applies.append(entry)

	if desc["kind"] == "heal" or desc["kind"] == "buff":
		if desc["kind"] == "heal":
			var before := c.hp
			c.hp = mini(c.hp + maxi(dice.roll_expr(desc["heal"]) + int(desc["heal_bonus"]), 1), c.max_hp)
			lines.append("%s%s: you recover %d HP." % [desc["name"], cost_note, c.hp - before])
		else:
			lines.append("%s%s." % [desc["name"], cost_note])
		_apply_list(self_applies, state.player_statuses, my_p, "you", dice, db, lines)
		return result

	# Some traits nudge the die up (a natural 19 + 1 counts as a perfect 20).
	var roll := mini(dice.die(20) + c.trait_sum("roll_bonus", db), 20)
	result["roll"] = roll
	if roll >= int(_rule(db, "perfect_roll", 20)):
		result["perfect"] = true
		lines.append("You roll a PERFECT 20! %s ends the fight in one stroke.%s" % [desc["name"], cost_note])
		for e: Dictionary in state.enemies:
			e["hp"] = 0
		return result

	var mult := roll_multiplier(roll, db)
	var ot := overtime_mult(state, db)
	result["def_mult"] = mult
	var my_def := defense(c, db)
	var atk := roundi(desc["atk"] * mult * ot * status_mult(state.player_statuses, "atk_pct", db))
	var roll_note := ""
	if roll <= int(_rule(db, "fumble_roll", 1)):
		roll_note = ", FUMBLE: stats halved"
	elif roll >= 18:
		roll_note = ", great roll"
	lines.append("You roll %d (×%.2f%s): ATK %d → %d, DEF %d → %d.%s" % [roll, mult, roll_note, desc["atk"], atk,
		my_def, apply_multiplier(my_def, mult), cost_note])
	_apply_list(self_applies, state.player_statuses, my_p, "you", dice, db, lines)

	var element: String = desc["element"] if not str(desc["element"]).is_empty() else str(my_p["element"])
	result["element"] = element
	var force_crit := _consume_stealth(state.player_statuses, db)
	var targets: Array[int] = [target]
	if desc["area"]:
		targets = state.living()
	for t: int in targets:
		var enemy: Dictionary = state.enemies[t]
		var enemy_p := Passives.for_enemy(enemy, db)
		var enemy_def := roundi(int(enemy["def"]) * ot * status_mult(enemy["statuses"], "def_pct", db))
		var hit := _resolve_hit(desc["name"], atk, my_p, element, enemy_applies, enemy["name"], enemy_def, enemy_p,
			enemy["statuses"], dice, db, lines, desc["kind"] == "auto", force_crit)
		if hit["dodged"]:
			result["missed"] = true
			continue
		result["crit"] = result["crit"] or hit["crit"]
		result["hits"] = int(result["hits"]) + 1
		_damage_enemy(enemy, int(hit["amount"]), db, dice, lines)
		# The target may strike back.
		if int(enemy["hp"]) > 0 and int(enemy_p["counter"]) > 0:
			var ct := _counter(int(enemy_p["counter"]), db)
			if dice.chance(float(ct["chance"])):
				var e_atk := roundi(int(enemy["atk"]) * ot * float(ct["power"]))
				var amount := roundi(damage(e_atk, my_def, db) * Passives.damage_taken_mult(my_p, str(enemy_p["element"])))
				c.hp = maxi(c.hp - amount, 0)
				lines.append("%s counters for %d damage!" % [enemy["name"], amount])
				if c.is_dead():
					break
	return result


## Stealth-like statuses ("consume_on_attack") guarantee a crit and are spent.
static func _consume_stealth(statuses: Dictionary, db: GameDB) -> bool:
	var crit := false
	for id: String in statuses.keys():
		var def := db.status_def(id)
		if bool(def.get("consume_on_attack", false)):
			crit = crit or bool(def.get("guaranteed_crit", false))
			statuses.erase(id)
	return crit


static func _damage_enemy(enemy: Dictionary, amount: int, db: GameDB, dice: Dice, lines: Array[String]) -> void:
	if int(enemy["hp"]) <= 0:
		return
	enemy["hp"] = maxi(int(enemy["hp"]) - amount, 0)
	if int(enemy["hp"]) == 0:
		lines.append("%s falls." % enemy["name"])
		return
	# Boss phases: once per phase, when HP drops below a fraction, the enemy changes.
	var phases: Variant = db.enemy_def(enemy["id"]).get("phases", [])
	if not phases is Array:
		return
	for i: int in phases.size():
		var phase: Dictionary = phases[i]
		if enemy["phases_done"].has(i) or float(enemy["hp"]) > float(phase.get("hp_below", 0.0)) * int(enemy["max_hp"]):
			continue
		enemy["phases_done"].append(i)
		lines.append(str(phase.get("text", "%s changes!" % enemy["name"])))
		var p := Passives.for_enemy(enemy, db)
		p["status_resist"] = 0.0  # its own phase effects always land
		_apply_list(phase.get("applies", []), enemy["statuses"], p, enemy["name"], dice, db, lines)


## DEX check vs the fight's flee DC. Returns {success, lines}.
static func try_flee(run: RunState, db: GameDB, dice: Dice) -> Dictionary:
	var c := run.character
	var roll := dice.check(c.check_bonus("DEX", db), run.combat.flee_dc, flee_mode(c, db),
		bool(db.rule("natural_20_auto_success", true)), bool(db.rule("natural_1_auto_fail", true)))
	var line := "You try to flee: %d vs DC %d, %s." % [roll["total"], run.combat.flee_dc, "you get away" if roll["success"] else "you can't break away"]
	return {"success": roll["success"], "lines": [line] as Array[String]}


## Talking intelligent enemies down: a CHA check vs the fight's parley DC. Returns {success, lines}.
static func try_parley(run: RunState, db: GameDB, dice: Dice) -> Dictionary:
	var c := run.character
	var mode := Dice.combine_mode(c.has_check_source("CHA", "advantage", db), c.has_check_source("CHA", "disadvantage", db))
	var roll := dice.check(c.check_bonus("CHA", db), run.combat.parley_dc, mode,
		bool(db.rule("natural_20_auto_success", true)), bool(db.rule("natural_1_auto_fail", true)))
	var line := "You try to talk them down: %d vs DC %d, %s." % [roll["total"], run.combat.parley_dc,
		"they lower their weapons" if roll["success"] else "they aren't listening"]
	return {"success": roll["success"], "lines": [line] as Array[String]}


## Parley is possible only if every enemy still standing is willing to talk ("parley": true).
static func can_parley(state: CombatState, db: GameDB) -> bool:
	if state.living().is_empty():
		return false
	for i: int in state.living():
		if not bool(db.enemy_def(state.enemies[i]["id"]).get("parley", false)):
			return false
	return true


static func flee_mode(c: Character, db: GameDB) -> Dice.Mode:
	return Dice.combine_mode(c.has_check_source("DEX", "advantage", db), c.has_check_source("DEX", "disadvantage", db))


# --- Companion turn -------------------------------------------------------------

## A companion's stats at the player's level: base × (1 + per_level × (level − 1)) (rules.companion_scaling).
static func companion_stats(id: String, player_level: int, db: GameDB) -> Dictionary:
	var def := db.companion_def(id)
	var per := float(db.rule("companion_scaling", {}).get("per_level", 0.0))
	var mult := 1.0 + per * maxi(player_level - 1, 0)
	return {"max_hp": maxi(roundi(int(def.get("hp", 1)) * mult), 1), "atk": roundi(int(def.get("atk", 1)) * mult),
		"def": roundi(int(def.get("def", 0)) * mult)}

## The companion (if conscious) strikes the weakest living enemy. No die: companions are steady.
static func companion_turn(run: RunState, db: GameDB, dice: Dice) -> Array[String]:
	var lines: Array[String] = []
	var comp := run.companion
	if comp.is_empty() or int(comp["hp"]) <= 0 or run.combat.living().is_empty():
		return lines
	var state := run.combat
	var cdef := db.companion_def(comp["id"])
	var target: int = state.living()[0]
	for i: int in state.living():
		if int(state.enemies[i]["hp"]) < int(state.enemies[target]["hp"]):
			target = i
	var enemy: Dictionary = state.enemies[target]
	var cp := Passives.empty()
	Passives.merge(cp, cdef.get("passives", {}))
	cp = Passives.finalize(cp, db)
	var ot := overtime_mult(state, db)
	var enemy_def := roundi(int(enemy["def"]) * ot * status_mult(enemy["statuses"], "def_pct", db))
	var hit := _resolve_hit(str(cdef.get("name", "Companion")), roundi(int(comp["atk"]) * ot), cp, str(cp["element"]), [],
		enemy["name"], enemy_def, Passives.for_enemy(enemy, db), enemy["statuses"], dice, db, lines)
	if not hit["dodged"]:
		_damage_enemy(enemy, int(hit["amount"]), db, dice, lines)
	return lines


# --- Enemy turn -----------------------------------------------------------------

## Every living enemy acts once: stunned ones skip; some use a special. Each targets the player, or
## (rules.companion_target_chance) the companion. Player DEF is × this round's die multiplier.
static func enemies_turn(run: RunState, db: GameDB, dice: Dice, def_mult: float) -> Array[String]:
	var c := run.character
	var state := run.combat
	var ot := overtime_mult(state, db)
	var my_p := Passives.for_player(c, state.player_statuses, db)
	var my_def := roundi(defense(c, db) * def_mult * ot * status_mult(state.player_statuses, "def_pct", db))
	var lines: Array[String] = []
	for i: int in state.living():
		var enemy: Dictionary = state.enemies[i]
		if int(enemy["hp"]) <= 0:
			continue  # killed by a counter earlier this turn
		if is_stunned(enemy["statuses"], db):
			lines.append("%s is stunned and can't act." % enemy["name"])
			continue
		var edef := db.enemy_def(enemy["id"])
		var enemy_p := Passives.for_enemy(enemy, db)
		var atk := roundi(int(enemy["atk"]) * ot * status_mult(enemy["statuses"], "atk_pct", db))
		var attack_name := str(enemy["name"])
		var extra: Array = []
		for special: Variant in edef.get("specials", []):
			if special is Dictionary and dice.chance(float(special.get("chance", 0.0))):
				atk = roundi(atk * float(special.get("atk_mult", 1.0)))
				attack_name = "%s's %s" % [enemy["name"], special.get("name", "special attack")]
				extra = special.get("applies", [])
				break
		# Sometimes the companion takes the hit instead.
		var comp := run.companion
		if not comp.is_empty() and int(comp["hp"]) > 0 and dice.chance(float(db.rule("companion_target_chance", 0.0))):
			var cname := str(db.companion_def(comp["id"]).get("name", "Companion"))
			var amount := damage(atk, roundi(int(comp["def"]) * ot), db)
			comp["hp"] = maxi(int(comp["hp"]) - amount, 0)
			lines.append("%s hits %s for %d damage." % [attack_name, cname, amount])
			if int(comp["hp"]) == 0:
				lines.append("%s is knocked out!" % cname)
			continue
		var hit := _resolve_hit(attack_name, atk, enemy_p, str(enemy_p["element"]), extra, "you", my_def, my_p,
			state.player_statuses, dice, db, lines)
		if hit["dodged"]:
			continue
		c.hp = maxi(c.hp - int(hit["amount"]), 0)
		if c.is_dead():
			break
		# Counter: strike back at whoever hit you.
		if int(my_p["counter"]) > 0:
			var ct := _counter(int(my_p["counter"]), db)
			if dice.chance(float(ct["chance"])):
				var my_atk := roundi(attack_power(c, db) * ot * float(ct["power"]) * status_mult(state.player_statuses, "atk_pct", db))
				var enemy_def := roundi(int(enemy["def"]) * ot)
				var amount := roundi(damage(my_atk, enemy_def, db) * Passives.damage_taken_mult(enemy_p, str(my_p["element"])))
				lines.append("You counter %s for %d damage!" % [enemy["name"], amount])
				_damage_enemy(enemy, amount, db, dice, lines)
	return lines


# --- End of round ----------------------------------------------------------------

## Damage over time ("dot_pct" × level × max HP), regeneration ("heal_pct"), and countdowns.
static func end_of_round(run: RunState, db: GameDB, dice: Dice) -> Array[String]:
	var lines: Array[String] = []
	var c := run.character
	var state := run.combat
	var hp_change := _tick(state.player_statuses, c.max_hp, "You", db, lines)
	c.hp = clampi(c.hp + hp_change, 0, c.max_hp)
	for i: int in state.living():
		var enemy: Dictionary = state.enemies[i]
		var change := _tick(enemy["statuses"], int(enemy["max_hp"]), enemy["name"], db, lines)
		if change < 0:
			_damage_enemy(enemy, -change, db, dice, lines)
		elif change > 0:
			enemy["hp"] = mini(int(enemy["hp"]) + change, int(enemy["max_hp"]))
	return lines


## Returns the HP change from one combatant's statuses this round, and counts them down.
static func _tick(statuses: Dictionary, max_hp: int, who: String, db: GameDB, lines: Array[String]) -> int:
	var change := 0
	for id: String in statuses.keys():
		var def := db.status_def(id)
		var level := int(statuses[id]["level"])
		var dot := float(def.get("dot_pct", 0.0)) * level
		if dot > 0.0:
			var amount := maxi(roundi(max_hp * dot), 1)
			change -= amount
			lines.append("%s %s %d damage from %s." % [who, "take" if who == "You" else "takes", amount, db.status_name(id, level)])
		var heal := float(def.get("heal_pct", 0.0)) * level
		if heal > 0.0:
			var amount := maxi(roundi(max_hp * heal), 1)
			change += amount
			lines.append("%s regenerate%s %d HP." % [who, "" if who == "You" else "s", amount])
		statuses[id]["turns"] = int(statuses[id]["turns"]) - 1
		if int(statuses[id]["turns"]) <= 0:
			statuses.erase(id)
	return change


# --- Rewards --------------------------------------------------------------------

## XP, gold, and loot from every defeated enemy, as an effects block for EffectApplier.
static func rewards(state: CombatState, db: GameDB, dice: Dice, difficulty: Dictionary = {}) -> Dictionary:
	var xp := 0
	var gold := 0
	var loot: Array[String] = []
	for enemy: Dictionary in state.enemies:
		var def := db.enemy_def(enemy["id"])
		xp += EffectApplier.resolve_amount(def.get("xp", 0), dice)
		gold += maxi(EffectApplier.resolve_amount(def.get("gold", 0), dice), 0)
		for drop: Variant in def.get("loot", []):
			if drop is Dictionary and dice.chance(float(drop.get("chance", 0.0))):
				loot.append(str(drop["item"]))
	xp = roundi(xp * float(difficulty.get("xp", 1.0)))
	gold = roundi(gold * float(difficulty.get("gold", 1.0)))
	var effects := {}
	if xp != 0:
		effects["xp"] = xp
	if gold != 0:
		effects["gold"] = gold
	if not loot.is_empty():
		effects["add_items"] = loot
	return effects
