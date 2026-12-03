extends SceneTree
## Plays many runs with random choices against res://data, checking invariants and reporting balance.
##   godot --headless --path . -s tools/simulate.gd -- [runs=2000] [seed=1]
## Exit code 1 if any invariant breaks.

const MAX_TURNS := 600
const POTION_HP_FRACTION := 0.4

var _violations: Array[String] = []
## Fight statistics per enemy group, e.g. "goblin+goblin" -> {fights, won, fled, died, rounds, hp_lost}.
var _fights: Dictionary = {}
## "class @ event" -> deaths there.
var _deaths: Dictionary = {}
var _levels: Dictionary = {}
var _companions := 0
var _legendary := {"runs_with_gift": 0, "gifts": 0, "trial_passed": 0, "runs": 0}
const FLEE_CHANCE := 0.0
const MAX_ROUNDS := 100


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var runs := int(args[0]) if args.size() > 0 else 2000
	var base_seed := int(args[1]) if args.size() > 1 else 1
	var db := GameDB.load_from_dir("res://data")
	var v := ContentValidator.run(db)
	if not v.is_ok():
		print(v.report())
		quit(1)
		return

	var by_class := {}
	var event_counts := {}
	var choice_counts := {}
	for i: int in runs:
		var class_id: String = db.class_order[i % db.class_order.size()]
		var result := _play(db, class_id, base_seed + i, event_counts, choice_counts)
		var stats: Dictionary = by_class.get_or_add(class_id, {"runs": 0, "turns": 0, "levels": 0, "reasons": {}})
		stats["runs"] += 1
		stats["turns"] += result["turns"]
		stats["levels"] += result["level"]
		stats["reasons"][result["reason"]] = int(stats["reasons"].get(result["reason"], 0)) + 1

	print("=== %d runs, seeds %d..%d ===" % [runs, base_seed, base_seed + runs - 1])
	for class_id: String in by_class:
		var s: Dictionary = by_class[class_id]
		print("%-8s avg turns %5.1f  avg level %.2f  endings %s" % [class_id, float(s["turns"]) / s["runs"], float(s["levels"]) / s["runs"], s["reasons"]])
	print("\nEvent frequency (presented):")
	var ids: Array = event_counts.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return event_counts[a] > event_counts[b])
	for id: String in ids:
		print("  %-20s %d" % [id, event_counts[id]])
	var never: PackedStringArray = []
	for id: String in db.event_ids:
		if not event_counts.has(id):
			never.append(id)
	if not never.is_empty():
		print("\nNever presented: %s" % ", ".join(never))
	var unused_choices: PackedStringArray = []
	for id: String in db.event_ids:
		for i: int in (db.event_def(id).get("choices", []) as Array).size():
			if event_counts.has(id) and not choice_counts.has("%s#%d" % [id, i]):
				unused_choices.append("%s#%d" % [id, i + 1])
	if not unused_choices.is_empty():
		print("Choices never taken: %s" % ", ".join(unused_choices))

	if not _fights.is_empty():
		print("\nFights (best-damage play, %d%% flee attempts):" % roundi(FLEE_CHANCE * 100))
		for group: String in _fights:
			var f: Dictionary = _fights[group]
			var n := float(f["fights"])
			print("  %-16s %5d fights  won %3d%%  fled %3d%%  died %3d%%  avg %.1f rounds  avg HP lost %.1f" % [group, f["fights"],
				roundi(100 * f["won"] / n), roundi(100 * f["fled"] / n), roundi(100 * f["died"] / n), f["rounds"] / n, f["hp_lost"] / n])
	var death_keys: Array = _deaths.keys()
	death_keys.sort_custom(func(a: String, b: String) -> bool: return _deaths[a] > _deaths[b])
	print("\nMost common places to die:")
	for key: String in death_keys.slice(0, 10):
		print("  %-36s %d" % [key, _deaths[key]])
	print("\nLevels reached (all runs): %s" % str(_levels))
	print("Companions: %d runs recruited one" % _companions)
	print("\nAll-Knower: trial passed in %d runs, %d legendary gifts given (%d runs got at least one) of %d runs" % [
		_legendary["trial_passed"], _legendary["gifts"], _legendary["runs_with_gift"], _legendary["runs"]])
	print("\nShops: %d visits, %d items sold for %d gold, %d bought" % [_shop_stats["visits"], _shop_stats["sold"], _shop_stats["gold_from_sales"], _shop_stats["bought"]])
	if _violations.is_empty():
		print("\nInvariants: OK")
	else:
		print("\nInvariant violations (%d):" % _violations.size())
		for line: String in _violations.slice(0, 30):
			print("  " + line)
	quit(0 if _violations.is_empty() else 1)


func _play(db: GameDB, class_id: String, seed_value: int, event_counts: Dictionary, choice_counts: Dictionary) -> Dictionary:
	var rc := RunController.new(db)
	var race: String = db.race_order[seed_value % db.race_order.size()] if not db.race_order.is_empty() else ""
	rc.start_new(class_id, "Sim", seed_value, race)
	var picker := RandomNumberGenerator.new()
	picker.seed = seed_value * 7919
	# Half the runs save 7 skill points for the All-Knower; the rest spend everything at once.
	var banker := seed_value % 2 == 0
	var where := "seed %d" % seed_value
	while rc.is_active() and rc.run.turn < MAX_TURNS:
		if rc.in_combat():
			_fight(rc, picker, where)
			if rc.is_active():
				rc.advance()
			continue
		if rc.in_shop():
			_shop(rc, where)
			continue
		var id := rc.run.current_event_id
		event_counts[id] = int(event_counts.get(id, 0)) + 1
		var c := rc.run.character
		if c.hp < c.max_hp * POTION_HP_FRACTION and c.has_item("healing_potion"):
			rc.use_item("healing_potion")
			if not rc.is_active():
				break
		var enabled: Array[int] = []
		var choices: Array = db.event_def(id).get("choices", [])
		for view: Dictionary in rc.choice_views():
			if view["enabled"] and not _retires(choices[view["index"]]):
				enabled.append(view["index"])
		if enabled.is_empty():
			for view: Dictionary in rc.choice_views():
				if view["enabled"]:
					enabled.append(view["index"])
		if enabled.is_empty():
			_violations.append("%s: stuck on '%s' with no enabled choice" % [where, id])
			break
		var pick := enabled[picker.randi_range(0, enabled.size() - 1)]
		choice_counts["%s#%d" % [id, pick]] = true
		if rc.choose(pick).is_empty():
			_violations.append("%s: enabled choice %d on '%s' was refused" % [where, pick, id])
			break
		_check_invariants(rc, "%s turn %d (%s)" % [where, rc.run.turn, id])
		_equip_upgrades(rc)
		_spend_points(rc, banker)
		rc.advance()
		if rc.is_active() and not db.events.has(rc.run.current_event_id):
			_violations.append("%s: moved to unknown event '%s'" % [where, rc.run.current_event_id])
			break
	var reason := rc.run.end_reason if rc.run.is_over() else "turn cap"
	_legendary["runs"] += 1
	var lvl_bucket := "%d-%d" % [floori((rc.run.character.level - 1) / 5.0) * 5 + 1, floori((rc.run.character.level - 1) / 5.0) * 5 + 5]
	_levels[lvl_bucket] = int(_levels.get(lvl_bucket, 0)) + 1
	if not rc.run.companion.is_empty() or rc.run.seen.has("mercenary_camp") and rc.run.companion.size() > 0:
		_companions += 1
	if rc.run.has_flag("allknower_passed"):
		_legendary["trial_passed"] += 1
	var gifts := 0
	for t: String in rc.run.character.traits:
		if bool(db.trait_def(t).get("legendary", false)):
			gifts += 1
	_legendary["gifts"] += gifts
	if gifts > 0:
		_legendary["runs_with_gift"] += 1
	if reason == "died":
		var key := "%s @ %s" % [class_id, rc.run.current_event_id]
		_deaths[key] = int(_deaths.get(key, 0)) + 1
	return {"turns": rc.run.turn, "level": rc.run.character.level, "reason": reason}


func _fight(rc: RunController, picker: RandomNumberGenerator, where: String) -> void:
	var group := "+".join(PackedStringArray(rc.run.combat.enemies.map(func(e: Dictionary) -> String: return e["id"])))
	var stats: Dictionary = _fights.get_or_add(group, {"fights": 0, "won": 0, "fled": 0, "died": 0, "rounds": 0, "hp_lost": 0})
	stats["fights"] += 1
	var start_hp := rc.run.character.hp
	var rounds := 0
	while rc.in_combat() and rounds < MAX_ROUNDS:
		rounds += 1
		var c := rc.run.character
		var view := rc.combat_view()
		if c.hp < c.max_hp * POTION_HP_FRACTION and c.has_item("healing_potion"):
			if rc.use_item("healing_potion").is_empty():
				_violations.append("%s: potion refused in combat" % where)
				return
			continue
		if view["parley"]["allowed"] and float(view["parley"]["chance"]) >= 0.6 and picker.randf() < 0.5:
			rc.combat_parley()
			continue
		if view["flee"]["allowed"] and picker.randf() < FLEE_CHANCE:
			rc.combat_flee()
			continue
		# Sensible play: heal when below half, else the best expected damage on the weakest enemy.
		var living := rc.run.combat.living()
		var target := living[0]
		for i: int in living:
			if rc.run.combat.enemies[i]["hp"] < rc.run.combat.enemies[target]["hp"]:
				target = i
		var best_id := ""
		var best_value := -1.0
		for a: Dictionary in view["actions"]:
			if not a["enabled"]:
				continue
			var value := 0.0
			if a["kind"] == "heal":
				value = 100.0 if c.hp * 2 < c.max_hp else -1.0
			elif a["kind"] == "buff":
				value = 1000.0 if rounds == 1 and picker.randf() < 0.5 else -1.0  # sometimes open with a buff
			else:
				var r: Vector2i = a["ranges"][target]
				value = (r.x + r.y) / 2.0 * (living.size() if a["area"] else 1)
			if value > best_value:
				best_value = value
				best_id = a["id"]
		if best_id.is_empty():
			_violations.append("%s: no usable combat action (round %d)" % [where, rounds])
			return
		if not rc.combat_act(best_id, target):
			_violations.append("%s: enabled combat action refused" % where)
			return
		_check_invariants(rc, "%s combat round %d" % [where, rounds])
	if rc.in_combat():
		_violations.append("%s: fight vs %s lasted over %d rounds" % [where, group, MAX_ROUNDS])
		rc.run.phase = RunState.PHASE_ENDED
		return
	stats["rounds"] += rounds
	stats["hp_lost"] += maxi(start_hp - rc.run.character.hp, 0)
	match str(rc.run.last_outcome.get("label", "")):
		"Victory!":
			stats["won"] += 1
		"You escaped", "Talked down":
			stats["fled"] += 1
		_:
			stats["died"] += 1


## The simulator never retires on purpose, so it explores the whole level range.
func _retires(choice: Dictionary) -> bool:
	for branch: String in ["outcome", "success", "failure"]:
		if choice.get(branch, {}).get("effects", {}).has("end_run"):
			return true
	return false


## Spends skill points on the class's main stat and END/WIS (keeping 7 banked if `banker`).
func _spend_points(rc: RunController, banker: bool) -> void:
	var c := rc.run.character
	var priority: Array = rc.db.class_def(c.class_id).get("stat_priority", ["STR"])
	var cycle: Array[String] = [str(priority[0]), str(priority[0]), "END", str(priority[0]), "WIS"]
	var reserve := 7 if banker else 0
	var i := 0
	while c.skill_points > reserve and i < 50:
		var stat := cycle[i % cycle.size()]
		if not rc.spend_point(stat):
			if not rc.spend_point("END"):
				break
		i += 1


## Sensible shopping: equip upgrades, sell everything else that sells, keep up to 3 potions.
var _shop_stats := {"visits": 0, "sold": 0, "bought": 0, "gold_from_sales": 0}

func _shop(rc: RunController, where: String) -> void:
	_shop_stats["visits"] += 1
	_equip_upgrades(rc)
	for entry: Dictionary in rc.shop_view()["sell"]:
		if not entry["enabled"] or rc.db.item_def(entry["item"]).has("use"):
			continue
		for i: int in entry["count"]:
			var gold := rc.run.character.gold
			if not rc.shop_sell(entry["item"]):
				_violations.append("%s: enabled sale of %s refused" % [where, entry["item"]])
				break
			_shop_stats["sold"] += 1
			_shop_stats["gold_from_sales"] += rc.run.character.gold - gold
	for entry: Dictionary in rc.shop_view()["buy"]:
		var def := rc.db.item_def(entry["item"])
		var wanted := def.has("use") and rc.run.character.item_count(entry["item"]) < 3
		if def.has("slot") and _gear_score(rc, entry["item"]) > _slot_score(rc, entry["item"]):
			wanted = true
		if wanted and entry["enabled"]:
			if rc.shop_buy(entry["item"]):
				_shop_stats["bought"] += 1
	_equip_upgrades(rc)
	_check_invariants(rc, "%s shop" % where)
	rc.leave_shop()


## Rough value of a piece of gear for this character; -1 if they can't wield it.
func _gear_score(rc: RunController, id: String) -> int:
	var d := rc.db.item_def(id)
	if not rc.run.character.requirement_gap(id, rc.db).is_empty():
		return -1
	return int(d.get("power", 0)) + CombatRules.scaled(rc.run.character, d.get("scaling", {})) \
		+ int(d.get("atk", 0)) + int(d.get("def", 0)) + int(d.get("magic", 0))


## Score of the weakest item currently in the slots this item could use.
func _slot_score(rc: RunController, id: String) -> int:
	var worst := 999
	for slot: String in Character.SLOT_TYPES.get(str(rc.db.item_def(id).get("slot", "")), []):
		var current := rc.run.character.equipped(slot)
		worst = mini(worst, 0 if current.is_empty() else _gear_score(rc, current))
	return worst


func _equip_upgrades(rc: RunController) -> void:
	for id: String in rc.run.character.items.keys():
		if rc.run.character.can_equip(id, rc.db) and _gear_score(rc, id) > _slot_score(rc, id):
			rc.equip(id)


func _check_invariants(rc: RunController, where: String) -> void:
	var c := rc.run.character
	if c.hp < 0 or c.hp > c.max_hp:
		_violations.append("%s: hp %d outside 0..%d" % [where, c.hp, c.max_hp])
	if c.gold < 0:
		_violations.append("%s: gold %d" % [where, c.gold])
	if c.max_hp != c.compute_max_hp(rc.db):
		_violations.append("%s: max_hp %d but should be %d" % [where, c.max_hp, c.compute_max_hp(rc.db)])
	for stat: String in c.abilities:
		var score := c.ability(stat)
		if score < int(rc.db.rule("ability_min", 1)) or score > int(rc.db.rule("ability_max", 20)):
			_violations.append("%s: %s = %d out of range" % [where, stat, score])
	if c.level < c.level_for_xp(rc.db):
		_violations.append("%s: level %d behind xp %d" % [where, c.level, c.xp])
	for slot: String in c.equipment:
		if not Character.SLOTS.has(slot) or not rc.db.items.has(c.equipment[slot]):
			_violations.append("%s: bad equipment %s=%s" % [where, slot, c.equipment[slot]])
	if Character.is_two_handed(c.equipped("main_hand"), rc.db) and not c.equipped("off_hand").is_empty():
		_violations.append("%s: off hand used while two-handing" % where)
	if c.skill_points < 0:
		_violations.append("%s: negative skill points" % where)
	if c.max_hp != c.compute_max_hp(rc.db) or c.max_mana != c.compute_max_mana(rc.db):
		_violations.append("%s: max hp/mana out of date" % where)
	if c.is_dead() and not rc.run.is_over():
		_violations.append("%s: dead but run still active" % where)
