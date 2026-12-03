extends TestCase


func test_hp_clamps_and_logs_actual_change() -> void:
	var db := make_db()
	var run := make_run(db)  # 120/120 HP
	var lines := EffectApplier.apply({"hp": 5}, run, db, Dice.new(1))
	check_eq(run.character.hp, 120, "can't overheal")
	check(lines.is_empty(), "no log when nothing changed")
	lines = EffectApplier.apply({"hp": -200}, run, db, Dice.new(1))
	check_eq(run.character.hp, 0, "floors at 0")
	check_eq(lines, ["-120 HP"] as Array[String], "logs actual change")


func test_dice_amounts() -> void:
	var db := make_db()
	var run := make_run(db)
	EffectApplier.apply({"hp": "-1d4*10"}, run, db, Dice.new(1))
	check(run.character.hp in [80, 90, 100, 110], "1d4x10 damage, hp=%d" % run.character.hp)


func test_gold_never_negative() -> void:
	var db := make_db()
	var run := make_run(db)
	var lines := EffectApplier.apply({"gold": -50}, run, db, Dice.new(1))
	check_eq(run.character.gold, 0, "floored")
	check_eq(lines, ["-10 gold"] as Array[String], "logs actual loss")


func test_items_traits_flags() -> void:
	var db := make_db()
	var run := make_run(db)
	EffectApplier.apply({"add_items": ["charm"], "remove_items": "sword", "add_traits": "limp", "remove_traits": ["tough"], "set_flags": ["a", "b"], "clear_flags": "b"}, run, db, Dice.new(1))
	var c := run.character
	check(c.has_item("charm") and not c.has_item("sword"), "items")
	check(c.has_trait("limp") and not c.has_trait("tough"), "traits")
	check(run.has_flag("a") and not run.has_flag("b"), "flags")


func test_removing_missing_item_is_silent() -> void:
	var db := make_db()
	var run := make_run(db)
	check(EffectApplier.apply({"remove_items": "charm"}, run, db, Dice.new(1)).is_empty(), "nothing to log")


func test_stats_clamp_and_update_max_hp() -> void:
	var db := make_db()
	var run := make_run(db)  # END 14 -> 120 max hp
	EffectApplier.apply({"stats": {"END": 2}}, run, db, Dice.new(1))
	check_eq(run.character.ability("END"), 16, "END raised")
	check_eq(run.character.max_hp, 130, "max hp follows END")
	check_eq(run.character.hp, 130, "and the gain heals")
	EffectApplier.apply({"stats": {"MND": 3}}, run, db, Dice.new(1))
	check_eq(run.character.max_mana, 10 + 24 + 5, "max mana follows MND")
	EffectApplier.apply({"stats": {"STR": 50}}, run, db, Dice.new(1))
	check_eq(run.character.ability("STR"), 20, "capped at ability_max")


func test_xp_applies_before_hp() -> void:
	var db := make_db()
	var run := make_run(db)
	run.character.hp = 1
	# Level-up raises max HP first, so the heal isn't clamped to the old max.
	EffectApplier.apply({"hp": 1000, "xp": 100}, run, db, Dice.new(1))
	check_eq(run.character.level, 2, "leveled")
	check_eq(run.character.hp, run.character.max_hp, "healed to the new max")


func test_mana_effect() -> void:
	var db := make_db()
	var run := make_run(db)
	run.character.mana = 5
	check_eq(EffectApplier.apply({"mana": 10}, run, db, Dice.new(1)), ["+10 mana"] as Array[String], "logged")
	check_eq(run.character.mana, 15, "restored")
	EffectApplier.apply({"mana": -100}, run, db, Dice.new(1))
	check_eq(run.character.mana, 0, "floors at 0")
	EffectApplier.apply({"mana": 999}, run, db, Dice.new(1))
	check_eq(run.character.mana, run.character.max_mana, "caps at max")


func test_full_heal_and_end_run() -> void:
	var db := make_db()
	var run := make_run(db)
	run.character.hp = 1
	run.character.mana = 0
	EffectApplier.apply({"full_heal": true, "end_run": "retired"}, run, db, Dice.new(1))
	check_eq(run.character.hp, run.character.max_hp, "healed")
	check_eq(run.character.mana, run.character.max_mana, "resting restores mana too")
	check_eq(run.pending_end, "retired", "end requested")


func test_amount_validation() -> void:
	for good: Variant in [3, -2, 4.0, "1d6", "-2d4+1"]:
		check(EffectApplier.is_valid_amount(good), "valid: %s" % str(good))
	for bad: Variant in [1.5, "lots", null, [], {}]:
		check(not EffectApplier.is_valid_amount(bad), "invalid: %s" % str(bad))
