extends TestCase
## Skill points, the All-Knower's random traits, trait bonuses, enemy scaling, parley, and CHA prices.


func _rc(class_id: String = "fighter") -> RunController:
	var rc := RunController.new(make_db())
	rc.start_new(class_id, "T", 1)
	rc.run.current_event_id = "trap"
	rc.run.phase = RunState.PHASE_EVENT
	return rc


# --- skill points -------------------------------------------------------------------

func test_level_up_grants_points() -> void:
	var db := make_db()
	var c := Character.create(db, "fighter", "T")
	check_eq(c.skill_points, 0, "start with none")
	c.add_xp(250, db)  # level 3
	check_eq(c.skill_points, 10, "5 per level gained")


func test_spend_point() -> void:
	var db := make_db()
	var c := Character.create(db, "fighter", "T")
	check_eq(c.spend_point("STR", db), "No skill points", "need points")
	c.skill_points = 2
	var hp := c.max_hp
	check_eq(c.spend_point("END", db), "", "spent")
	check_eq(c.ability("END"), 15, "+1 END")
	check_eq(c.skill_points, 1, "one left")
	c.spend_point("END", db)
	check_eq(c.max_hp, hp + 10, "END 16 raises the modifier: +1 x hp_scale")
	c.skill_points = 1
	c.set_ability("STR", 20)
	check_eq(c.spend_point("STR", db), "Already at maximum", "capped at ability_max")
	check_eq(c.spend_point("LUCK", db), "Unknown ability", "bad stat")


func test_controller_spending_blocked_mid_fight() -> void:
	var rc := _rc()
	rc.run.character.skill_points = 3
	check(rc.spend_point("STR"), "outside a fight")
	rc.choose(4)
	rc.advance()
	check(not rc.spend_point("STR"), "not mid-fight")
	check_eq(rc.run.character.skill_points, 2, "only one spent")


func test_skill_points_round_trip() -> void:
	var db := make_db()
	var c := Character.create(db, "fighter", "T")
	c.skill_points = 9
	check_eq(Character.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))).skill_points, 9, "saved")


# --- All-Knower gifts -----------------------------------------------------------------

func test_skill_point_effects_and_requirement() -> void:
	var db := make_db()
	var run := make_run(db)
	check(not Requirements.is_met({"skill_points": 7}, run, db), "need 7")
	check_eq(Requirements.failure_reason({"skill_points": 7}, run, db), "Requires 7 skill points", "reason")
	EffectApplier.apply({"skill_points": 8}, run, db, Dice.new(1))
	check(Requirements.is_met({"skill_points": 7}, run, db), "now enough")
	var lines := EffectApplier.apply({"skill_points": -7, "random_trait": ["mighty", "lucky"]}, run, db, Dice.new(1))
	check_eq(run.character.skill_points, 1, "paid 7")
	check(run.character.has_trait("mighty") or run.character.has_trait("lucky"), "got one of the pool")
	check(lines[0].begins_with("New trait:"), "logged: %s" % str(lines))


func test_random_trait_never_repeats() -> void:
	var db := make_db()
	var run := make_run(db)
	EffectApplier.apply({"random_trait": ["mighty", "lucky"]}, run, db, Dice.new(1))
	EffectApplier.apply({"random_trait": ["mighty", "lucky"]}, run, db, Dice.new(2))
	check(run.character.has_trait("mighty") and run.character.has_trait("lucky"), "second gift is the other one")
	var lines := EffectApplier.apply({"random_trait": ["mighty", "lucky"]}, run, db, Dice.new(3))
	check_eq(lines, ["There is nothing left to learn here."] as Array[String], "pool exhausted")


func test_trait_bonuses() -> void:
	var db := make_db()
	var run := make_run(db)
	var c := run.character
	var atk := CombatRules.attack_power(c, db)
	var def := CombatRules.defense(c, db)
	var hp := c.max_hp
	var mana := c.max_mana
	EffectApplier.apply({"add_traits": ["mighty"]}, run, db, Dice.new(1))
	check_eq(CombatRules.attack_power(c, db), atk + 10, "trait ATK")
	check_eq(CombatRules.defense(c, db), def + 5, "trait DEF")
	check_eq(c.max_hp, hp + 50, "trait max HP")
	check_eq(c.hp, hp + 50, "and it heals the gain")
	check_eq(c.max_mana, mana + 7, "trait max mana")
	check(CombatRules.breakdown(c, db, "atk").has("Mighty +10"), "shown in the breakdown")


func test_roll_bonus_makes_19_perfect() -> void:
	var rc := _rc()
	rc.run.character.add_trait("lucky")
	rc.choose(5)  # ogre
	rc.advance()
	for s: int in range(1, 20000):
		if Dice.new(s).die(20) == 19:
			rc.dice = Dice.new(s)
			break
	rc.combat_act("strike", 0)
	check_eq(rc.run.last_outcome.get("label", ""), "Victory!", "19 + 1 = perfect 20 beats the ogre")


# --- stats ---------------------------------------------------------------------------

func test_attack_and_defense_scaling_stats() -> void:
	var db := make_db()
	db.rules["combat"]["attack_scaling"] = {"STR": 0.25, "DEX": 0.25, "INT": 0.25, "FAI": 0.25}
	db.rules["combat"]["defense_scaling"] = {"END": 0.6, "WIS": 0.4}
	var c := Character.create(db, "fighter", "T")  # STR 15, DEX 13, INT 8, FAI 10, END 14, WIS 12
	check_eq(CombatRules.attack_power(c, db), 37 + 3 + 3 + 2 + 2, "+ aggression from STR/DEX/INT/FAI")
	check_eq(CombatRules.defense(c, db), 5 + 8 + 4, "END x0.6 + WIS x0.4")
	c.skill_points = 1
	c.spend_point("WIS", db)
	check_eq(CombatRules.defense(c, db), 5 + 8 + 5, "WIS raises DEF")


func test_enemies_scale_with_level() -> void:
	var db := make_db()
	var lvl1 := CombatRules.start({"enemies": ["rat"]}, db, Dice.new(1), 1)
	var lvl3 := CombatRules.start({"enemies": ["rat"]}, db, Dice.new(1), 3)
	check_eq(lvl1.enemies[0]["max_hp"], 30, "base")
	check_eq(lvl3.enemies[0]["max_hp"], 60, "+50% per level x 2")
	check_eq(lvl3.enemies[0]["atk"], 12, "+10% x 2")


# --- charisma ------------------------------------------------------------------------

func test_parley() -> void:
	var rc := _rc()
	rc.run.character.set_ability("CHA", 30)
	rc.choose(4)  # rats, which will talk
	rc.advance()
	check(rc.combat_view()["parley"]["allowed"], "rats can be talked down")
	var guard := 0
	while rc.in_combat() and guard < 30:
		guard += 1
		check(rc.combat_parley(), "parley accepted")
	check_eq(rc.run.last_outcome["label"], "Talked down", "fight ended peacefully")
	check_eq(rc.run.character.xp, 0, "no kill rewards")
	var ogre := _rc()
	ogre.choose(5)
	ogre.advance()
	check(not ogre.combat_parley(), "ogres don't talk")


func test_charisma_prices() -> void:
	var rc := _rc()
	rc.choose(6)  # shop
	rc.advance()
	check_eq(rc.buy_price("potion"), 10, "CHA 11: 2% off 10 rounds back up to 10")
	rc.run.character.set_ability("CHA", 20)
	check_near(rc.charisma_discount(), 0.2, 0.0001, "2% per point")
	check_eq(rc.buy_price("potion"), 8, "20% off")
	rc.run.character.add_item("pelt")
	check_eq(rc.sell_price("pelt"), 4, "7 x 0.5 x 1.2")
	rc.run.character.set_ability("CHA", 30)
	check_near(rc.charisma_discount(), 0.3, 0.0001, "capped")
	rc.run.character.set_ability("CHA", 1)
	check_near(rc.charisma_discount(), -0.18, 0.0001, "low CHA pays more")
