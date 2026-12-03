class_name RunController
extends RefCounted
## Drives one adventurer's run: present event -> resolve choice -> show outcome -> advance.
## An outcome may request a fight: advance() then enters the combat phase, and the fight ends in an
## outcome of its own (victory / fled / defeat).
## Pure logic: no nodes, no autoloads, so tests and the simulator can drive it headless.
## The Game autoload owns one of these and forwards its signals to the EventBus.

signal event_presented(view: Dictionary)
signal outcome_resolved(outcome: Dictionary)
signal character_changed
signal run_ended(summary: Dictionary)
signal combat_updated(view: Dictionary)
signal shop_updated(view: Dictionary)

## Feedback cue ids the controller reports in outcome["cues"] and combat_view()["cues"]. The Audio
## autoload plays res://assets/sfx/<id>.ogg for each (missing files are skipped). Keep this list and
## docs/art-and-sound-list.md in sync.
const CUES: Array[String] = [
	"check_success", "check_failure", "dice_roll", "perfect_20", "fumble",
	"hit", "crit", "miss", "spell_fire", "spell_frost", "spell_lightning", "spell_holy", "spell_arcane",
	"spell_poison", "spell_true", "heal", "buff", "debuff", "player_hurt", "enemy_death", "boss_phase",
	"overtime", "use_item", "victory", "defeat", "flee", "parley_success",
	"level_up", "trait_gained", "companion_joins", "quest_added", "quest_completed", "item_found", "coins_gain",
]

var db: GameDB
var run: RunState
var dice: Dice


func _init(p_db: GameDB) -> void:
	db = p_db


## Sets up a new run on its first event. Call present() afterward to show it.
## `seed_value` 0 means random. Returns false if the class is unknown.
func start_new(class_id: String, display_name: String, seed_value: int = 0, race_id: String = "", difficulty: String = "normal") -> bool:
	var c := Character.create(db, class_id, display_name, race_id)
	if c == null:
		return false
	dice = Dice.new(seed_value)
	run = RunState.new()
	run.character = c
	run.difficulty = difficulty if db.rule("difficulties", {}).has(difficulty) else "normal"
	var first := str(db.rule("start_event", ""))
	if not db.events.has(first):
		first = EventDirector.pick_next(run, db, dice)
	_enter_event(first)
	return true


## Resumes a loaded run. Call present() afterward to show it. Repairs references to events that
## no longer exist (content changed since the save). Returns false if the run can't continue.
func resume(state: RunState) -> bool:
	if state == null or state.is_over() or db.class_def(state.character.class_id).is_empty():
		return false
	run = state
	dice = Dice.new()
	dice.restore(run.rng_seed, run.rng_state)
	if not run.pending_next.is_empty() and not db.events.has(run.pending_next):
		run.pending_next = ""
	if not _enemies_exist(run.pending_combat.get("enemies", [])):
		run.pending_combat = {}
	if run.combat != null and not _enemies_exist(run.combat.enemies.map(func(e: Dictionary) -> String: return e["id"])):
		run.combat = null
		if run.phase == RunState.PHASE_COMBAT:
			run.phase = RunState.PHASE_EVENT
	if not run.pending_shop.is_empty() and db.shop_def(run.pending_shop).is_empty():
		run.pending_shop = ""
	if run.phase == RunState.PHASE_SHOP and db.shop_def(str(run.shop.get("id", ""))).is_empty():
		run.shop = {}
		run.phase = RunState.PHASE_EVENT
	if not db.events.has(run.current_event_id):
		run.current_event_id = str(db.rule("fallback_event", ""))
		run.phase = RunState.PHASE_EVENT
		run.combat = null
	_sync_rng()
	return true


## Emits the current screen (event, plus outcome if one is showing).
func present() -> void:
	character_changed.emit()
	event_presented.emit(current_view())
	if run.phase == RunState.PHASE_OUTCOME:
		outcome_resolved.emit(run.last_outcome)
	elif run.phase == RunState.PHASE_COMBAT:
		combat_updated.emit(combat_view())
	elif run.phase == RunState.PHASE_SHOP:
		shop_updated.emit(shop_view())


func is_active() -> bool:
	return run != null and not run.is_over()


func current_event() -> Dictionary:
	return db.event_def(run.current_event_id) if run != null else {}


## Everything the UI needs to draw the current event.
func current_view() -> Dictionary:
	var ev := current_event()
	return {
		"id": run.current_event_id,
		"title": format_text(str(ev.get("title", ""))),
		"text": format_text(str(ev.get("text", ""))),
		"image": str(ev.get("image", "")),
		"location": str(ev.get("location", "")),
		"music": event_music(ev),
		"choices": choice_views(),
	}


## One entry per visible choice. `index` is the choice's position in the event data,
## which is what choose() expects (hidden choices leave gaps).
func choice_views() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var choices: Array = current_event().get("choices", [])
	for i: int in choices.size():
		var choice: Dictionary = choices[i]
		var reason := Requirements.failure_reason(choice.get("requires", {}), run, db)
		if not reason.is_empty() and bool(choice.get("hide_if_locked", false)):
			continue
		var view := {
			"index": i,
			"label": format_text(str(choice.get("label", "..."))),
			"enabled": reason.is_empty(),
			"reason": reason,
			"check": {},
		}
		if choice.has("check"):
			view["check"] = check_preview(choice["check"])
		out.append(view)
	return out


## Bonus, mode, and exact success chance for a check, without rolling.
func check_preview(check: Dictionary) -> Dictionary:
	var stat := str(check.get("stat", ""))
	var dc := int(check.get("dc", 10))
	var bonus := run.character.check_bonus(stat, db)
	var mode := _check_mode(check)
	return {
		"stat": stat,
		"stat_name": db.ability_name(stat),
		"dc": dc,
		"bonus": bonus,
		"mode": mode,
		"chance": Dice.check_chance(bonus, dc, mode, _nat20(), _nat1()),
	}


## Resolves the choice at `index`. Returns the outcome, or {} if the choice isn't allowed right now.
func choose(index: int) -> Dictionary:
	if not is_active() or run.phase != RunState.PHASE_EVENT:
		return {}
	var ev := current_event()
	var choices: Array = ev.get("choices", [])
	if index < 0 or index >= choices.size():
		return {}
	var choice: Dictionary = choices[index]
	if not Requirements.is_met(choice.get("requires", {}), run, db):
		return {}

	var before := _progress_snapshot()
	var roll := {}
	var branch: Dictionary
	if choice.has("check"):
		var check: Dictionary = choice["check"]
		var stat := str(check.get("stat", ""))
		roll = dice.check(run.character.check_bonus(stat, db), int(check.get("dc", 10)), _check_mode(check), _nat20(), _nat1())
		roll["stat"] = stat
		roll["stat_name"] = db.ability_name(stat)
		branch = choice.get("success" if roll["success"] else "failure", {})
	else:
		branch = choice.get("outcome", {})

	var lines := EffectApplier.apply(branch.get("effects", {}), run, db, dice)
	run.turn += 1
	_regen_mana()
	run.pending_next = str(branch.get("next", ""))
	var fight: Variant = branch.get("combat", {})
	run.pending_combat = fight.duplicate(true) if fight is Dictionary else {}
	run.pending_shop = str(branch.get("shop", ""))
	var outcome := {
		"event_id": run.current_event_id,
		"choice_index": index,
		"label": format_text(str(choice.get("label", ""))),
		"text": format_text(str(branch.get("text", ""))),
		"roll": roll,
		"log": lines,
		"cues": _roll_cues(roll) + _progress_cues(before),
	}
	run.last_outcome = outcome
	run.phase = RunState.PHASE_OUTCOME
	_sync_rng()
	character_changed.emit()
	outcome_resolved.emit(outcome)
	_check_end()
	return outcome


## Moves from the outcome screen to the requested fight, or else to the next event.
func advance() -> void:
	if not is_active() or run.phase != RunState.PHASE_OUTCOME:
		return
	if not run.pending_combat.is_empty():
		run.combat = CombatRules.start(run.pending_combat, db, dice, run.character.level, difficulty_def())
		sync_companion()
		run.pending_combat = {}
		run.phase = RunState.PHASE_COMBAT
		_sync_rng()
		combat_updated.emit(combat_view())
		return
	if not run.pending_shop.is_empty():
		_open_shop(run.pending_shop)
		return
	_enter_event(EventDirector.pick_next(run, db, dice))
	event_presented.emit(current_view())


# --- Shops ------------------------------------------------------------------------

func in_shop() -> bool:
	return is_active() and run.phase == RunState.PHASE_SHOP


func _open_shop(id: String) -> void:
	run.pending_shop = ""
	var stock := {}
	for entry: Variant in db.shop_def(id).get("stock", []):
		var item := str(entry["item"]) if entry is Dictionary else str(entry)
		var count := int(entry.get("count", -1)) if entry is Dictionary else -1
		# Stock entries can carry "levels" too: better goods appear as the player grows.
		if entry is Dictionary and not EventDirector.in_level_range(entry, run.character.level):
			continue
		stock[item] = count
	run.shop = {"id": id, "stock": stock}
	run.phase = RunState.PHASE_SHOP
	_sync_rng()
	shop_updated.emit(shop_view())


## Charisma haggling: rules.charisma.per_point per CHA point above 10 (negative below), clamped.
## Positive = cheaper buying and better selling.
func charisma_discount() -> float:
	var ch: Dictionary = db.rule("charisma", {})
	var d := (run.character.ability(str(ch.get("stat", "CHA"))) - 10) * float(ch.get("per_point", 0.0))
	return clampf(d, -float(ch.get("max_penalty", 0.0)), float(ch.get("max_discount", 0.0)))


func buy_price(item_id: String) -> int:
	var shop := db.shop_def(str(run.shop.get("id", "")))
	var base := float(db.item_def(item_id).get("value", 0)) * float(shop.get("buy_multiplier", 1.0))
	return maxi(ceili(base * (1.0 - charisma_discount())), 1)


## 0 means the current shop won't buy it.
func sell_price(item_id: String) -> int:
	var shop := db.shop_def(str(run.shop.get("id", "")))
	if not shop_accepts(shop, db.item_def(item_id)):
		return 0
	return floori(float(db.item_def(item_id).get("value", 0)) * float(shop.get("sell_multiplier", 0.5)) * (1.0 + charisma_discount()))


static func shop_accepts(shop: Dictionary, item: Dictionary) -> bool:
	var buys := Requirements.as_strings(shop.get("buys", ["all"]))
	if buys.has("all"):
		return true
	for tag: String in Requirements.as_strings(item.get("tags", [])):
		if buys.has(tag):
			return true
	return false


func shop_view() -> Dictionary:
	var shop := db.shop_def(str(run.shop["id"]))
	var c := run.character
	var buy: Array[Dictionary] = []
	for item: String in run.shop["stock"]:
		var left := int(run.shop["stock"][item])
		var price := buy_price(item)
		var reason := ""
		if left == 0:
			reason = "Sold out"
		elif c.gold < price:
			reason = "Not enough gold"
		var def := db.item_def(item)
		buy.append({"item": item, "name": db.item_name(item), "description": str(def.get("description", "")),
			"price": price, "left": left, "enabled": reason.is_empty(), "reason": reason, "stats": item_stat_text(item)})
	var sell: Array[Dictionary] = []
	var ids: Array = c.items.keys()
	ids.sort()
	for item: String in ids:
		var price := sell_price(item)
		sell.append({"item": item, "name": db.item_name(item), "count": c.bag_count(item), "price": price,
			"enabled": price > 0, "reason": "" if price > 0 else "Not interested",
			"description": str(db.item_def(item).get("description", "")), "stats": item_stat_text(item)})
	return {
		"id": run.shop["id"],
		"name": str(shop.get("name", run.shop["id"])),
		"greeting": format_text(str(shop.get("greeting", ""))),
		"gold": c.gold,
		"discount": charisma_discount(),
		"buy": buy,
		"sell": sell,
		"music": str(shop.get("music", (db.rule("music", {}) as Dictionary).get("shop", ""))),
	}


func shop_buy(item_id: String) -> bool:
	if not in_shop() or not run.shop["stock"].has(item_id):
		return false
	var left := int(run.shop["stock"][item_id])
	var price := buy_price(item_id)
	if left == 0 or run.character.gold < price:
		return false
	run.character.gold -= price
	run.character.add_item(item_id)
	if left > 0:
		run.shop["stock"][item_id] = left - 1
	character_changed.emit()
	shop_updated.emit(shop_view())
	return true


## Sells one from the bag (equipped items must be unequipped first).
func shop_sell(item_id: String) -> bool:
	if not in_shop() or run.character.bag_count(item_id) <= 0:
		return false
	var price := sell_price(item_id)
	if price <= 0:
		return false
	run.character.remove_item(item_id)
	run.character.gold += price
	character_changed.emit()
	shop_updated.emit(shop_view())
	return true


## Leaves the shop for the next event (the shop outcome's "next", if it had one).
func leave_shop() -> void:
	if not in_shop():
		return
	run.shop = {}
	_enter_event(EventDirector.pick_next(run, db, dice))
	event_presented.emit(current_view())


## Short stat summary for an item, e.g. "PWR 22 · STR ×1.0 · Req STR 12 · one hand" or "DEF +14".
## `with_slot` / `with_requirements` = false trim it for the equipped list (it's already worn).
func item_stat_text(item_id: String, with_slot: bool = true, with_requirements: bool = true) -> String:
	var def := db.item_def(item_id)
	var parts: PackedStringArray = []
	if def.has("power"):
		parts.append("PWR %d" % int(def["power"]))
	var scaling: Variant = def.get("scaling", {})
	if scaling is Dictionary:
		for stat: String in scaling:
			parts.append("%s ×%s" % [stat, String.num(float(scaling[stat]), 1)])
	for key: String in ["atk", "def", "magic"]:
		if int(def.get(key, 0)) != 0:
			parts.append("%s %+d" % [key.to_upper(), int(def[key])])
	var req: Variant = def.get("requires", {}) if with_requirements else {}
	if req is Dictionary:
		for stat: String in req:
			parts.append("Req %s %d" % [stat, int(req[stat])])
	var slot := str(def.get("slot", ""))
	if with_slot and not slot.is_empty():
		parts.append({"hand": "one hand", "two_hands": "two hands"}.get(slot, slot))
	if def.has("use"):
		parts.append(_effects_text(def["use"]))
	return " · ".join(parts)


# --- Skill points -----------------------------------------------------------------

## Spends a skill point on +1 `stat`. Allowed any time except mid-fight.
func spend_point(stat: String) -> bool:
	if not can_change_equipment() or not run.character.spend_point(stat, db).is_empty():
		return false
	_after_inventory_change()
	return true


# --- Equipment --------------------------------------------------------------------

## Equipment can be changed any time except mid-fight.
func can_change_equipment() -> bool:
	return is_active() and run.phase != RunState.PHASE_COMBAT


func equip(item_id: String) -> bool:
	if not can_change_equipment() or not run.character.equip(item_id, db).is_empty():
		return false
	_after_inventory_change()
	return true


func unequip(slot: String) -> bool:
	if not can_change_equipment() or not run.character.unequip(slot):
		return false
	_after_inventory_change()
	return true


func _after_inventory_change() -> void:
	character_changed.emit()
	if run.phase == RunState.PHASE_EVENT:
		event_presented.emit(current_view())  # item requirements may have changed
	elif run.phase == RunState.PHASE_SHOP:
		shop_updated.emit(shop_view())


# --- Combat -------------------------------------------------------------------

func in_combat() -> bool:
	return is_active() and run.phase == RunState.PHASE_COMBAT


## Everything the UI needs to draw the fight. Each action carries a hit chance per enemy.
func combat_view() -> Dictionary:
	var state := run.combat
	var c := run.character
	var enemies: Array[Dictionary] = []
	for i: int in state.enemies.size():
		var e: Dictionary = state.enemies[i]
		var def := db.enemy_def(e["id"])
		var ep := Passives.for_enemy(e, db)
		enemies.append({"index": i, "id": e["id"], "name": e["name"], "hp": e["hp"], "max_hp": e["max_hp"],
			"atk": int(e["atk"]), "def": int(e["def"]), "alive": int(e["hp"]) > 0,
			"description": str(def.get("description", "")), "passives": Passives.summary(ep),
			"statuses": CombatRules.status_list(e["statuses"], db), "_p": ep})
	var my_p := Passives.for_player(c, state.player_statuses, db)
	var actions: Array[Dictionary] = []
	var any_target: int = state.living()[0] if not state.living().is_empty() else -1
	for id: Variant in db.class_def(c.class_id).get("combat_actions", []):
		var desc := CombatRules.describe_action(str(id), c, state, db)
		# Damage range against each enemy, over every roll except a perfect 20.
		var ranges: Array[Vector2i] = []
		var element: String = desc["element"] if not str(desc["element"]).is_empty() else str(my_p["element"])
		desc["element"] = element
		for e: Dictionary in enemies:
			ranges.append(CombatRules.damage_range(desc, e["def"], db, Passives.damage_taken_mult(e["_p"], element)))
		var reason := CombatRules.action_block_reason(desc["id"], any_target, c, state, db)
		desc["enabled"] = reason.is_empty()
		desc["reason"] = reason
		desc["ranges"] = ranges
		actions.append(desc)
	for e: Dictionary in enemies:
		e.erase("_p")
	var parley := {"allowed": CombatRules.can_parley(state, db), "dc": state.parley_dc, "chance": 0.0}
	if parley["allowed"]:
		var cha_mode := Dice.combine_mode(c.has_check_source("CHA", "advantage", db), c.has_check_source("CHA", "disadvantage", db))
		parley["chance"] = Dice.check_chance(c.check_bonus("CHA", db), state.parley_dc, cha_mode, _nat20(), _nat1())
	var flee := {"allowed": state.can_flee(), "dc": state.flee_dc, "chance": 0.0}
	if state.can_flee():
		flee["chance"] = Dice.check_chance(c.check_bonus("DEX", db), state.flee_dc, CombatRules.flee_mode(c, db), _nat20(), _nat1())
	return {
		"round": state.round_number,
		"enemies": enemies,
		"actions": actions,
		"flee": flee,
		"parley": parley,
		"log": state.round_log.duplicate(),
		"items": _usable_items(),
		"player_atk": CombatRules.attack_power(c, db),
		"player_def": CombatRules.defense(c, db),
		"mana": c.mana,
		"max_mana": c.max_mana,
		"roll_hint": roll_hint(),
		"overtime": CombatRules.overtime_mult(state, db),
		"stunned": CombatRules.is_stunned(state.player_statuses, db),
		"player_statuses": CombatRules.status_list(state.player_statuses, db),
		"player_passives": Passives.summary(my_p),
		"companion": companion_view(),
		"cues": state.cues.duplicate(),
		"music": combat_music(),
	}


## Journal entries whose flag (or done flag) is set: [{title, text, done}], open quests first.
func journal_entries() -> Array[Dictionary]:
	var open: Array[Dictionary] = []
	var done: Array[Dictionary] = []
	for id: String in db.journal:
		var j: Dictionary = db.journal[id]
		var is_done := not str(j.get("done_flag", "")).is_empty() and run.has_flag(str(j["done_flag"]))
		if is_done:
			done.append({"title": str(j["title"]), "text": str(j.get("text", "")), "done": true})
		elif run.has_flag(str(j["flag"])):
			open.append({"title": str(j["title"]), "text": str(j.get("text", "")), "done": false})
	open.append_array(done)
	return open


## {} or {name, hp, max_hp, atk, def, description} for the UI.
func companion_view() -> Dictionary:
	if run.companion.is_empty():
		return {}
	var def := db.companion_def(run.companion["id"])
	return {"id": str(run.companion["id"]), "name": str(def.get("name", "Companion")), "hp": int(run.companion["hp"]), "max_hp": int(run.companion["max_hp"]),
		"atk": int(run.companion["atk"]), "def": int(run.companion["def"]), "description": str(def.get("description", ""))}


## e.g. "... 1 ×0.50 · 5 ×0.80 · 10 ×1.00 · 11 ×1.03 · 15 ×1.18 · 19 ×1.42 · 20 = instant victory"
func roll_hint() -> String:
	var parts: PackedStringArray = []
	for roll: int in [1, 5, 10, 11, 15, 19]:
		parts.append("%d ×%.2f" % [roll, CombatRules.roll_multiplier(roll, db)])
	return "Each attack throws a d20 that multiplies your ATK and DEF this round:  %s · 20 = instant victory" % " · ".join(parts)


## Takes a combat action against enemy `target` (ignored for heals). Returns false if not allowed.
func combat_act(action_id: String, target: int) -> bool:
	if not in_combat():
		return false
	if CombatRules.is_stunned(run.combat.player_statuses, db):
		var stunned: Array[String] = ["You're stunned and lose your turn!"]
		_finish_round(stunned, 1.0, [] as Array[String], _combat_snapshot())
		return true
	if CombatRules.action_block_reason(action_id, target, run.character, run.combat, db) != "":
		return false
	var before := _combat_snapshot()
	var result := CombatRules.player_action(action_id, target, run, db, dice)
	_finish_round(result["lines"], result["def_mult"], _action_cues(result), before)
	return true


## Attempts to flee. Returns false if this fight can't be fled.
func combat_flee() -> bool:
	if not in_combat() or not run.combat.can_flee():
		return false
	var before := _combat_snapshot()
	var result := CombatRules.try_flee(run, db, dice)
	if result["success"]:
		run.combat.round_log = result["lines"]
		_end_combat("fled")
	else:
		_finish_round(result["lines"], 1.0, ["check_failure"] as Array[String], before)
	return true


## Tries to talk the enemies down (CHA). Returns false if they won't talk.
func combat_parley() -> bool:
	if not in_combat() or not CombatRules.can_parley(run.combat, db):
		return false
	var before := _combat_snapshot()
	var result := CombatRules.try_parley(run, db, dice)
	if result["success"]:
		run.combat.round_log = result["lines"]
		_end_combat("parley")
	else:
		_finish_round(result["lines"], 1.0, ["check_failure"] as Array[String], before)
	return true


## Enemies respond to the player's action, then the fight ends or a new round begins.
## `def_mult` is this round's dice multiplier on the player's DEF (1.0 when no die was thrown).
## `cues` are the player action's own cues; `before` is a _combat_snapshot() from before the action.
func _finish_round(lines: Array[String], def_mult: float = 1.0, cues: Array[String] = [], before: Dictionary = {}) -> void:
	var state := run.combat
	if before.is_empty():
		before = _combat_snapshot()
	if not state.is_won() and not run.character.is_dead():
		lines.append_array(CombatRules.companion_turn(run, db, dice))
	if not state.is_won() and not run.character.is_dead():
		lines.append_array(CombatRules.enemies_turn(run, db, dice, def_mult))
	if not state.is_won() and not run.character.is_dead():
		lines.append_array(CombatRules.end_of_round(run, db, dice))
	state.round_log = lines
	cues.append_array(_round_cues(before))
	if state.is_won():
		_end_combat("victory", cues)
	elif run.character.is_dead():
		_end_combat("defeat", cues)
	else:
		state.round_number += 1
		if CombatRules.overtime_mult(state, db) > 1.0 and not before["overtime"]:
			cues.append("overtime")
		state.cues = _dedupe(cues)
		_sync_rng()
		character_changed.emit()
		combat_updated.emit(combat_view())
		state.cues = []


func _end_combat(result: String, cues: Array[String] = []) -> void:
	var state := run.combat
	var progress := _progress_snapshot()
	var log_lines: Array[String] = []
	var branch: Dictionary = {}
	match result:
		"victory":
			log_lines.append_array(EffectApplier.apply(CombatRules.rewards(state, db, dice, difficulty_def()), run, db, dice))
			branch = state.victory
		"fled":
			branch = state.flee
		"parley":
			branch = state.parley if not state.parley.is_empty() else {"text": str(db.rule("parley_text", "They let you go."))}
		_:
			branch = {"text": str(db.rule("defeat_text", "You fall."))}
	log_lines.append_array(EffectApplier.apply(branch.get("effects", {}), run, db, dice))
	run.pending_next = str(branch.get("next", ""))
	var labels := {"victory": "Victory!", "fled": "You escaped", "parley": "Talked down", "defeat": "Defeated"}
	var outcome := {
		"event_id": run.current_event_id,
		"choice_index": -1,
		"label": labels[result],
		"text": format_text(str(branch.get("text", ""))),
		"roll": {},
		"combat_log": state.round_log.duplicate(),
		"log": log_lines,
		"cues": [] as Array[String],
	}
	run.combat = null
	# A knocked-out companion comes round after the fight at a quarter of their HP.
	if not run.companion.is_empty() and int(run.companion["hp"]) <= 0:
		run.companion["hp"] = maxi(floori(int(run.companion["max_hp"]) / 4.0), 1)
		log_lines.append("%s comes round, battered." % db.companion_def(run.companion["id"]).get("name", "Your companion"))
	var result_cue := {"victory": "victory", "fled": "flee", "parley": "parley_success", "defeat": "defeat"}
	cues.append(result_cue[result])
	cues.append_array(_progress_cues(progress))
	outcome["cues"] = _dedupe(cues)
	run.last_outcome = outcome
	run.phase = RunState.PHASE_OUTCOME
	_sync_rng()
	character_changed.emit()
	outcome_resolved.emit(outcome)
	_check_end()


func _usable_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ids: Array = run.character.items.keys()
	ids.sort()
	for id: String in ids:
		var def := db.item_def(id)
		if def.has("use"):
			out.append({"item": id, "name": db.item_name(id), "count": run.character.bag_count(id),
				"description": str(def.get("description", "")), "stats": _effects_text(def["use"])})
	return out


## A dice amount as a readable range: "2d4*10+20" -> "40–100", "5" -> "5". `bonus` is added to both
## ends; `signed` prefixes "+" for gains.
static func amount_text(value: Variant, bonus: int = 0, signed: bool = false) -> String:
	var r := Dice.expr_range(str(value)) if value is String else Vector2i(int(value), int(value))
	r += Vector2i(bonus, bonus)
	var sign := "+" if signed and r.x >= 0 else ""
	if r.x == r.y:
		return "%s%d" % [sign, r.x]
	return "%s%d–%d" % [sign, r.x, r.y]


## Very short summary of an effects block for buttons, e.g. "HP +2d4+2".
func _effects_text(effects: Dictionary) -> String:
	var parts: PackedStringArray = []
	for key: String in ["hp", "mana"]:
		if effects.has(key):
			parts.append("%s %s" % ["HP" if key == "hp" else "MP", amount_text(effects[key], 0, true)])
	if bool(effects.get("full_heal", false)):
		parts.append("full heal")
	return ", ".join(parts) if not parts.is_empty() else "use"


func _enemies_exist(ids: Array) -> bool:
	for id: Variant in ids:
		if db.enemy_def(str(id)).is_empty():
			return false
	return true


## Uses an item during an event or (costing the turn) in combat. Returns log lines; empty if it
## can't be used now.
func use_item(id: String) -> Array[String]:
	var def := db.item_def(id)
	var usable_phase := run != null and run.phase in [RunState.PHASE_EVENT, RunState.PHASE_COMBAT, RunState.PHASE_SHOP]
	if not is_active() or not usable_phase or not run.character.has_item(id) or not def.has("use"):
		return []
	if bool(def.get("consumable", true)):
		run.character.remove_item(id)
	var lines: Array[String] = ["Used %s" % db.item_name(id)]
	lines.append_array(EffectApplier.apply(def["use"], run, db, dice))
	if run.phase == RunState.PHASE_COMBAT:
		# Using an item takes your turn.
		_finish_round(lines, 1.0, ["use_item"] as Array[String])
		return lines
	if run.phase == RunState.PHASE_SHOP:
		_sync_rng()
		character_changed.emit()
		shop_updated.emit(shop_view())
		_check_end()
		return lines
	_sync_rng()
	character_changed.emit()
	event_presented.emit(current_view())  # choice availability may have changed
	_check_end()
	return lines


## Snapshot for saving. Always call this rather than run.to_dict() so the RNG position is current.
func to_save_data() -> Dictionary:
	_sync_rng()
	return run.to_dict()


## Replaces {name} and {class} in content text.
func format_text(text: String) -> String:
	var c := run.character
	return text.replace("{name}", c.display_name).replace("{class}", db.class_display_name(c.class_id))


func summary() -> Dictionary:
	var c := run.character
	var reasons: Dictionary = db.rule("end_reasons", {})
	return {
		"name": c.display_name,
		"class_id": c.class_id,
		"class_name": db.class_display_name(c.class_id),
		"level": c.level,
		"turns": run.turn,
		"gold": c.gold,
		"reason": run.end_reason,
		"epitaph": str(reasons.get(run.end_reason, run.end_reason)),
		"last_event": run.current_event_id,
	}


## Mana trickles back with every choice made (rules.mana.regen_per_turn).
func _regen_mana() -> void:
	var c := run.character
	c.mana = mini(c.mana + int(db.rule("mana", {}).get("regen_per_turn", 0)), c.max_mana)
	# A resting companion recovers too.
	if not run.companion.is_empty():
		var comp := run.companion
		comp["hp"] = mini(int(comp["hp"]) + maxi(roundi(int(comp["max_hp"]) * float(db.rule("companion_regen_pct", 0.0))), 1), int(comp["max_hp"]))
	sync_companion()


## The run's difficulty multipliers (rules.difficulties[run.difficulty]).
func difficulty_def() -> Dictionary:
	return db.rule("difficulties", {}).get(run.difficulty, {})


## Re-derives the companion's stats from its data and the player's level (keeps the HP fraction).
func sync_companion() -> void:
	if run.companion.is_empty():
		return
	var stats := CombatRules.companion_stats(str(run.companion["id"]), run.character.level, db)
	var old_max := maxi(int(run.companion.get("max_hp", 1)), 1)
	var frac := float(run.companion.get("hp", old_max)) / old_max
	run.companion["max_hp"] = stats["max_hp"]
	run.companion["atk"] = stats["atk"]
	run.companion["def"] = stats["def"]
	run.companion["hp"] = clampi(roundi(stats["max_hp"] * frac), 0, stats["max_hp"])


func _enter_event(id: String) -> void:
	run.current_event_id = id
	run.phase = RunState.PHASE_EVENT
	run.mark_presented(id, int(db.rule("recent_event_memory", 3)))
	_sync_rng()


func _check_end() -> void:
	if run.character.is_dead():
		_end("died")
	elif not run.pending_end.is_empty():
		_end(run.pending_end)


func _end(reason: String) -> void:
	run.end_reason = reason
	run.pending_end = ""
	run.pending_next = ""
	run.phase = RunState.PHASE_ENDED
	run_ended.emit(summary())


func _check_mode(check: Dictionary) -> Dice.Mode:
	var stat := str(check.get("stat", ""))
	var c := run.character
	var adv := c.has_check_source(stat, "advantage", db)
	var dis := c.has_check_source(stat, "disadvantage", db)
	if check.has("advantage_if") and Requirements.is_met(check["advantage_if"], run, db):
		adv = true
	if check.has("disadvantage_if") and Requirements.is_met(check["disadvantage_if"], run, db):
		dis = true
	return Dice.combine_mode(adv, dis)


func _nat20() -> bool:
	return bool(db.rule("natural_20_auto_success", true))


func _nat1() -> bool:
	return bool(db.rule("natural_1_auto_fail", true))


func _sync_rng() -> void:
	run.rng_seed = dice.get_seed()
	run.rng_state = dice.get_state()


# --- Feedback cues ---------------------------------------------------------------
# Sound/feedback hints derived from state changes, so the rules code stays free of presentation.

## Music track id for an event: its own "music", else its location's, else rules.music.event.
func event_music(ev: Dictionary) -> String:
	if ev.has("music"):
		return str(ev["music"])
	var music: Dictionary = db.rule("music", {})
	var location: Dictionary = db.rule("locations", {}).get(str(ev.get("location", "")), {})
	return str(location.get("music", music.get("event", "")))


## Music track id for the current fight: rules.music.boss if any enemy is tagged "boss".
func combat_music() -> String:
	var music: Dictionary = db.rule("music", {})
	if run != null and run.combat != null:
		for e: Dictionary in run.combat.enemies:
			if "boss" in Requirements.as_strings(db.enemy_def(e["id"]).get("tags", [])):
				return str(music.get("boss", ""))
	return str(music.get("combat", ""))


func _progress_snapshot() -> Dictionary:
	var c := run.character
	var open := 0
	var done := 0
	for e: Dictionary in journal_entries():
		if e["done"]:
			done += 1
		else:
			open += 1
	var items := 0
	for id: String in c.items:
		items += int(c.items[id])
	return {"level": c.level, "gold": c.gold, "items": items, "traits": c.traits.size(), "hp": c.hp,
		"companion": str(run.companion.get("id", "")), "open": open, "done": done}


func _progress_cues(before: Dictionary) -> Array[String]:
	var now := _progress_snapshot()
	var cues: Array[String] = []
	if now["level"] > before["level"]:
		cues.append("level_up")
	if now["traits"] > before["traits"]:
		cues.append("trait_gained")
	if now["companion"] != before["companion"] and not str(now["companion"]).is_empty():
		cues.append("companion_joins")
	if now["done"] > before["done"]:
		cues.append("quest_completed")
	elif now["open"] > before["open"]:
		cues.append("quest_added")
	if now["items"] > before["items"]:
		cues.append("item_found")
	if now["gold"] > before["gold"]:
		cues.append("coins_gain")
	if now["hp"] < before["hp"]:
		cues.append("player_hurt")
	elif now["hp"] > before["hp"]:
		cues.append("heal")
	return cues


func _roll_cues(roll: Dictionary) -> Array[String]:
	var cues: Array[String] = []
	if not roll.is_empty():
		cues.append("dice_roll")
		cues.append("check_success" if roll["success"] else "check_failure")
	return cues


func _combat_snapshot() -> Dictionary:
	var state := run.combat
	var phases := 0
	for e: Dictionary in state.enemies:
		phases += (e["phases_done"] as Array).size()
	var debuffs := 0
	for id: String in state.player_statuses:
		if str(db.status_def(id).get("kind", "")) != "buff":
			debuffs += 1
	return {"hp": run.character.hp, "alive": state.living().size(), "phases": phases, "debuffs": debuffs,
		"overtime": CombatRules.overtime_mult(state, db) > 1.0}


## Cues for the player's own action (die, hit, element, heal, buff).
func _action_cues(result: Dictionary) -> Array[String]:
	var cues: Array[String] = []
	var roll := int(result.get("roll", 0))
	if roll > 0:
		cues.append("dice_roll")
		if result["perfect"]:
			cues.append("perfect_20")
			return cues
		if roll <= int(db.rule("combat", {}).get("fumble_roll", 1)):
			cues.append("fumble")
	match str(result.get("kind", "")):
		"heal":
			cues.append("heal")
		"buff":
			cues.append("buff")
		_:
			if int(result.get("hits", 0)) == 0:
				cues.append("miss")
			else:
				var element := str(result.get("element", ""))
				cues.append("hit" if element.is_empty() or element == "physical" else "spell_" + element)
				if result["crit"]:
					cues.append("crit")
	return cues


## Cues for what happened during the rest of the round (enemy turn, ticks).
func _round_cues(before: Dictionary) -> Array[String]:
	var now := _combat_snapshot()
	var cues: Array[String] = []
	if now["alive"] < before["alive"]:
		cues.append("enemy_death")
	if now["phases"] > before["phases"]:
		cues.append("boss_phase")
	if now["debuffs"] > before["debuffs"]:
		cues.append("debuff")
	if now["hp"] < before["hp"]:
		cues.append("player_hurt")
	return cues


static func _dedupe(cues: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for cue: String in cues:
		if not out.has(cue):
			out.append(cue)
	return out
