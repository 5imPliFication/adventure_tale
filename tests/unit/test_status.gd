extends TestCase
## Passives, statuses, elements, counters, overtime, phases, companions, difficulty, races, levels.
## Chances are forced to 0 or 1 through the fixture so results are deterministic.


func _fight(enemies: Array, class_id: String = "fighter", db: GameDB = null) -> RunController:
	var rc := RunController.new(db if db != null else make_db())
	rc.start_new(class_id, "T", 1)
	rc.run.pending_combat = {"enemies": enemies, "victory": {"text": "Won."}, "flee": {"text": "Ran."}}
	rc.run.phase = RunState.PHASE_OUTCOME
	rc.advance()
	return rc


func _roll(rc: RunController, value: int) -> void:
	for s: int in range(1, 20000):
		if Dice.new(s).die(20) == value:
			rc.dice = Dice.new(s)
			return


# --- passives -----------------------------------------------------------------

func test_passives_merge_from_every_source() -> void:
	var db := make_db()
	db.items["knife"]["passives"] = {"crit": 0.1, "on_hit": [{"status": "bleed", "level": 1, "chance": 1.0}]}
	db.traits["tough"]["passives"] = {"resist": {"fire": 0.2}}
	db.rules["stat_passives"] = {"DEX": {"dodge": 0.01}}
	var c := Character.create(db, "rogue", "R", "elf")  # elf: DEX 15 + 2 = 17
	c.add_item("knife")
	c.equip("knife", db)
	c.add_trait("tough")
	var p := Passives.for_player(c, {}, db)
	check_near(float(p["dodge"]), 0.05 + 0.07, 0.0001, "race 5% + DEX 7 points above 10 x 1%")
	check_near(float(p["crit"]), 0.1, 0.0001, "knife crit")
	check_near(float(p["resist"]["fire"]), 0.2, 0.0001, "trait resist")
	check_eq(p["on_hit"].size(), 1, "knife on-hit")
	check(Passives.summary(p).contains("Dodge 12%"), "summary: %s" % Passives.summary(p))


func test_caps() -> void:
	var db := make_db()
	db.rules["passive_caps"] = {"dodge": 0.5}
	db.races["elf"]["passives"] = {"dodge": 3.0}
	var c := Character.create(db, "rogue", "R", "elf")
	check_near(float(Passives.for_player(c, {}, db)["dodge"]), 0.5, 0.0001, "capped")


# --- statuses -----------------------------------------------------------------

func test_status_levels_and_refresh() -> void:
	var db := make_db()
	var s := {}
	check_eq(CombatRules.add_status(s, "bleed", 1, db), 1, "applied")
	s["bleed"]["turns"] = 1
	check_eq(CombatRules.add_status(s, "bleed", 2, db), 2, "stronger level wins")
	check_eq(s["bleed"]["turns"], 3, "duration refreshed")
	check_eq(CombatRules.add_status(s, "bleed", 1, db), 2, "weaker doesn't downgrade")
	check_eq(CombatRules.add_status(s, "bleed", 9, db), 3, "capped at max_level")
	check_eq(db.status_name("bleed", 2), "Bleed II", "roman numerals")
	check_eq(CombatRules.add_status(s, "nope", 1, db), 0, "unknown status")


func test_damage_over_time_and_expiry() -> void:
	var rc := _fight(["rat"])
	var rat: Dictionary = rc.run.combat.enemies[0]
	CombatRules.add_status(rat["statuses"], "bleed", 2, rc.db)  # 10% x 2 of 30 = 6 per round
	var lines := CombatRules.end_of_round(rc.run, rc.db, rc.dice)
	check_eq(rat["hp"], 24, "bled 6")
	check(lines[0].contains("Bleed II"), "logged: %s" % str(lines))
	CombatRules.end_of_round(rc.run, rc.db, rc.dice)
	CombatRules.end_of_round(rc.run, rc.db, rc.dice)
	check(not rat["statuses"].has("bleed"), "expired after 3 rounds")


func test_regen() -> void:
	var rc := _fight(["rat"])
	rc.run.character.hp = 50
	CombatRules.add_status(rc.run.combat.player_statuses, "regen", 1, rc.db)
	CombatRules.end_of_round(rc.run, rc.db, rc.dice)
	check_eq(rc.run.character.hp, 62, "10% of 120")


func test_on_hit_immunity_and_resist() -> void:
	var db := make_db()
	db.items["sword"]["passives"] = {"on_hit": [{"status": "bleed", "level": 1, "chance": 1.0}]}
	var rc := _fight(["rat", "golem"], "fighter", db)
	_roll(rc, 10)
	rc.combat_act("strike", 1)  # golem: immune to bleed
	check(not rc.run.combat.enemies[1]["statuses"].has("bleed"), "immune")
	check(rc.run.combat.round_log.any(func(l: String) -> bool: return l.contains("immune to Bleed")), "logged immunity")
	db.enemies["rat"]["passives"] = {"status_resist": 1.0}
	var rc2 := _fight(["rat"], "fighter", db)
	rc2.run.combat.enemies[0]["hp"] = 1000
	_roll(rc2, 10)
	rc2.combat_act("strike", 0)
	check(not rc2.run.combat.enemies[0]["statuses"].has("bleed"), "resisted")


func test_stun_skips_turns() -> void:
	var rc := _fight(["rat"])
	var rat: Dictionary = rc.run.combat.enemies[0]
	rat["hp"] = 1000
	CombatRules.add_status(rat["statuses"], "stun", 1, rc.db)
	var hp := rc.run.character.hp
	_roll(rc, 10)
	rc.combat_act("strike", 0)
	check_eq(rc.run.character.hp, hp, "stunned rat didn't attack")
	CombatRules.add_status(rc.run.combat.player_statuses, "stun", 1, rc.db)
	var rat_hp: int = rat["hp"]
	check(rc.combat_act("strike", 0), "acting while stunned is accepted")
	check_eq(rat["hp"], rat_hp, "but you lose the turn")
	check(rc.run.combat.round_log[0].contains("stunned"), "logged")


func test_status_atk_def_multipliers() -> void:
	var db := make_db()
	var s := {}
	CombatRules.add_status(s, "rage", 2, db)
	check_near(CombatRules.status_mult(s, "atk_pct", db), 2.0, 0.0001, "rage II: +50% x 2")
	check_near(CombatRules.status_mult(s, "def_pct", db), 1.0, 0.0001, "no DEF change")


# --- elements, crit, dodge, counter -----------------------------------------------

func test_resistance_and_weakness() -> void:
	var db := make_db()
	var rc := _fight(["golem"], "fighter", db)
	_roll(rc, 10)
	rc.combat_act("strike", 0)  # ATK 37 vs DEF 0 = 37, x0.5 physical resist
	check_eq(rc.run.combat.enemies[0]["max_hp"] - rc.run.combat.enemies[0]["hp"], 19, "halved")
	db.items["sword"]["passives"] = {"element": "lightning"}
	var rc2 := _fight(["golem"], "fighter", db)
	_roll(rc2, 10)
	rc2.combat_act("strike", 0)
	check_eq(rc2.run.combat.enemies[0]["max_hp"] - rc2.run.combat.enemies[0]["hp"], 56, "x1.5 lightning weakness")
	check(rc2.run.combat.round_log.any(func(l: String) -> bool: return l.contains("weak to lightning")), "logged")
	var golem_view: Array = rc2.combat_view()["actions"][0]["ranges"]
	check(golem_view[0].y > 60, "UI damage range includes the weakness: %s" % str(golem_view[0]))


func test_crit_and_dodge() -> void:
	var db := make_db()
	db.items["sword"]["passives"] = {"crit": 1.0}
	var rc := _fight(["golem"], "fighter", db)
	_roll(rc, 10)
	rc.combat_act("strike", 0)
	check_eq(rc.run.combat.enemies[0]["max_hp"] - rc.run.combat.enemies[0]["hp"], 28, "37 x1.5 crit = 56, x0.5 resist")
	db.enemies["rat"]["passives"] = {"dodge": 1.0}
	var rc2 := _fight(["rat"], "fighter", db)
	_roll(rc2, 10)
	rc2.combat_act("strike", 0)
	check_eq(rc2.run.combat.enemies[0]["hp"], 30, "dodged everything")


func test_counter() -> void:
	var db := make_db()
	db.rules["combat"]["counter"] = {"chance_per_level": 1.0, "base_power": 1.0, "power_per_level": 0.0}
	db.items["sword"]["passives"] = {"counter": 1}
	var rc := _fight(["golem"], "fighter", db)
	_roll(rc, 10)
	rc.combat_act("strike", 0)
	check(rc.run.combat.round_log.any(func(l: String) -> bool: return l.begins_with("You counter Golem")), "you counter: %s" % str(rc.run.combat.round_log))


func test_overtime() -> void:
	var db := make_db()
	db.rules["combat"]["overtime"] = {"start_round": 3, "per_round": 0.5}
	var rc := _fight(["golem"], "fighter", db)
	check_near(CombatRules.overtime_mult(rc.run.combat, db), 1.0, 0.0001, "round 1")
	rc.run.combat.round_number = 3
	check_near(CombatRules.overtime_mult(rc.run.combat, db), 1.5, 0.0001, "round 3")
	rc.run.combat.round_number = 5
	check_near(CombatRules.overtime_mult(rc.run.combat, db), 2.5, 0.0001, "round 5")
	check_near(float(rc.combat_view()["overtime"]), 2.5, 0.0001, "shown in the view")


func test_boss_phase() -> void:
	var rc := _fight(["golem"])
	var golem: Dictionary = rc.run.combat.enemies[0]
	var lines: Array[String] = []
	CombatRules._damage_enemy(golem, 600, rc.db, rc.dice, lines)
	check(golem["statuses"].has("rage"), "phase applied rage")
	check(lines.has("The golem rages!"), "phase text")
	CombatRules._damage_enemy(golem, 10, rc.db, rc.dice, lines)
	check_eq(lines.count("The golem rages!"), 1, "only once")


func test_enemy_special() -> void:
	var db := make_db()
	db.enemies["rat"]["specials"] = [{"name": "Gnaw", "chance": 1.0, "atk_mult": 2.0, "applies": [{"status": "bleed", "level": 1, "chance": 1.0}]}]
	var rc := _fight(["rat"], "fighter", db)
	rc.run.combat.enemies[0]["hp"] = 1000
	_roll(rc, 10)
	rc.combat_act("strike", 0)
	check(rc.run.combat.round_log.any(func(l: String) -> bool: return l.begins_with("Rat's Gnaw hits you")), "special used")
	check(rc.run.combat.player_statuses.has("bleed") or rc.run.character.hp < rc.run.character.max_hp, "special applied bleed")


func test_buff_and_stealth() -> void:
	var rc := _fight(["golem"])
	check(rc.combat_act("guard", -1), "buff needs no target")
	check(rc.run.combat.player_statuses.has("fortify"), "fortify on self")
	var rogue := _fight(["golem"], "rogue")
	rogue.combat_act("hide", -1)
	check(rogue.run.combat.player_statuses.has("stealth"), "stealth on")
	_roll(rogue, 10)
	rogue.combat_act("strike", 0)
	check(not rogue.run.combat.player_statuses.has("stealth"), "spent on attack")
	check(rogue.run.combat.round_log.any(func(l: String) -> bool: return l.contains("CRIT")), "guaranteed crit")


# --- companions ------------------------------------------------------------------

func test_companion_joins_fights_and_recovers() -> void:
	var db := make_db()
	db.rules["companion_target_chance"] = 1.0  # every enemy swings at the dog
	var rc := RunController.new(db)
	rc.start_new("fighter", "T", 1)
	check(Requirements.is_met({"companion": "none"}, rc.run, db), "alone")
	EffectApplier.apply({"add_companion": "dog"}, rc.run, db, rc.dice)
	check_eq(rc.run.companion["id"], "dog", "joined")
	check(Requirements.is_met({"companion": "any"}, rc.run, db) and Requirements.is_met({"companion": "dog"}, rc.run, db), "requirements")
	rc.run.pending_combat = {"enemies": ["golem"], "victory": {"text": "."}}
	rc.run.phase = RunState.PHASE_OUTCOME
	rc.advance()
	rc.run.combat.enemies[0]["atk"] = 1000
	_roll(rc, 10)
	rc.combat_act("strike", 0)
	check(rc.run.combat.round_log.any(func(l: String) -> bool: return l.begins_with("Dog hits Golem")), "dog attacked")
	check_eq(rc.run.companion["hp"], 0, "dog knocked out")
	check_eq(rc.run.character.hp, rc.run.character.max_hp, "the dog took the hit for you")
	rc.run.combat.enemies[0]["hp"] = 0
	rc._end_combat("victory")
	check(rc.run.companion["hp"] > 0, "comes round after the fight")
	EffectApplier.apply({"remove_companion": true}, rc.run, db, rc.dice)
	check(rc.run.companion.is_empty(), "left")


func test_companion_scales_with_level_and_saves() -> void:
	var db := make_db()
	db.rules["companion_scaling"] = {"per_level": 0.5}
	var rc := RunController.new(db)
	rc.start_new("fighter", "T", 1)
	EffectApplier.apply({"add_companion": "dog"}, rc.run, db, rc.dice)
	rc.run.character.add_xp(100, db)
	rc.sync_companion()
	check_eq(rc.run.companion["atk"], 30, "20 x 1.5 at level 2")
	var back := RunState.from_dict(JSON.parse_string(JSON.stringify(rc.to_save_data())))
	check_eq(back.companion["id"], "dog", "saved")


# --- difficulty, races, checks, levels ------------------------------------------------

func test_difficulty() -> void:
	var db := make_db()
	var rc := RunController.new(db)
	rc.start_new("fighter", "T", 1, "", "hard")
	check_eq(rc.run.difficulty, "hard", "set")
	rc.run.pending_combat = {"enemies": ["rat"], "victory": {"text": "."}}
	rc.run.phase = RunState.PHASE_OUTCOME
	rc.advance()
	check_eq(rc.run.combat.enemies[0]["max_hp"], 60, "x2 HP")
	check_eq(rc.run.combat.enemies[0]["atk"], 15, "x1.5 ATK")
	var bad := RunController.new(db)
	bad.start_new("fighter", "T", 1, "", "impossible")
	check_eq(bad.run.difficulty, "normal", "unknown falls back")


func test_race() -> void:
	var db := make_db()
	var c := Character.create(db, "fighter", "T", "elf")
	check_eq(c.race_id, "elf", "race")
	check_eq(c.ability("DEX"), 15, "13 + 2")
	check_eq(c.ability("END"), 13, "14 - 1")
	check_eq(c.skill_points, 1, "race bonus points")
	check_eq(Character.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))).race_id, "elf", "saved")


func test_score_based_checks() -> void:
	var db := make_db()
	var c := Character.create(db, "fighter", "T")
	check_eq(c.check_bonus("STR", db), 5, "modifier mode: +2 + prof 2 + sword 1")
	db.rules["check_uses_score"] = true
	check_eq(c.check_bonus("STR", db), 18, "score mode: 15 + 2 + 1")
	c.skill_points = 1
	c.spend_point("STR", db)
	check_eq(c.check_bonus("STR", db), 19, "every point counts")


func test_event_levels() -> void:
	var db := make_db()
	db.events["single"]["levels"] = [3, 5]
	var run := make_run(db)
	check(not EventDirector.eligible_events(run, db).has("single"), "too low")
	run.character.level = 4
	check(EventDirector.eligible_events(run, db).has("single"), "in range")
	run.character.level = 6
	check(not EventDirector.eligible_events(run, db).has("single"), "too high")
	check(EventDirector.in_level_range({"levels": [5]}, 20), "open-ended max")


func test_shop_stock_by_level() -> void:
	var db := make_db()
	db.shops["store"]["stock"] = ["potion", {"item": "armor", "levels": [3]}]
	var rc := RunController.new(db)
	rc.start_new("fighter", "T", 1)
	rc.run.pending_shop = "store"
	rc.run.phase = RunState.PHASE_OUTCOME
	rc.advance()
	check(not rc.run.shop["stock"].has("armor"), "not at level 1")
	rc.leave_shop()
	rc.run.character.level = 3
	rc.run.pending_shop = "store"
	rc.run.phase = RunState.PHASE_OUTCOME
	rc.advance()
	check(rc.run.shop["stock"].has("armor"), "at level 3")


func test_validator_new_rules() -> void:
	var db := make_db()
	db.items["sword"]["passives"] = {"crits": 0.1, "on_hit": [{"status": "plague", "chance": 2.0}], "element": "wind"}
	db.events["single"]["levels"] = [3, 2]
	db.rules["min_events_per_level"] = 50
	var v := ContentValidator.run(db)
	var errors := "\n".join(PackedStringArray(v.errors))
	check(errors.contains("unknown key 'crits'"), "bad passive key")
	check(errors.contains("unknown status 'plague'"), "bad status")
	check(errors.contains("'chance' must be 0–1"), "bad chance")
	check(errors.contains("unknown element 'wind'"), "bad element")
	check(errors.contains("min is above max"), "bad levels")
	check("\n".join(PackedStringArray(v.warnings)).contains("random events can appear"), "coverage warning")
