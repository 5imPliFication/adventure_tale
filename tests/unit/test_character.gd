extends TestCase


func test_create_assigns_standard_array_by_priority() -> void:
	var c := Character.create(make_db(), "fighter", "Tess")
	check_eq(c.ability("STR"), 15, "STR first")
	check_eq(c.ability("END"), 14, "END second")
	check_eq(c.ability("MND"), 9, "MND seventh")
	check_eq(c.ability("INT"), 8, "INT last")
	check_eq(c.display_name, "Tess", "name")
	check_eq(c.gold, 10, "starting gold")
	check(c.has_item("sword"), "starting item")
	check(c.has_trait("tough"), "starting trait")


func test_create_rejects_unknown_class_and_blank_name() -> void:
	var db := make_db()
	check(Character.create(db, "nope", "x") == null, "unknown class")
	check_eq(Character.create(db, "rogue", "   ").display_name, "Adventurer", "blank name falls back")


func test_modifiers_round_down() -> void:
	var c := Character.new()
	var expected := {1: -5, 8: -1, 9: -1, 10: 0, 11: 0, 12: 1, 15: 2, 20: 5}
	for score: int in expected:
		c.set_ability("STR", score)
		check_eq(c.modifier("STR"), expected[score], "score %d" % score)


func test_max_hp() -> void:
	var db := make_db()
	var c := Character.create(db, "fighter", "Tess")  # d10, END 14 (+2), hp_scale 10
	check_eq(c.max_hp, 120, "level 1: (10 + 2) x 10")
	check_eq(c.hp, 120, "starts full")
	c.level = 3
	check_eq(c.compute_max_hp(db), (12 + 2 * (6 + 2)) * 10, "levels 2-3 add avg 6 + END")


func test_max_hp_never_below_one_per_level() -> void:
	var db := make_db()
	var c := Character.create(db, "rogue", "R")
	c.set_ability("END", 1)  # -5
	c.level = 3
	# Level 1: d8 - 5 = 3. Levels 2-3: avg 5 - 5 = 0, floored to 1 each. Then x10.
	check_eq(c.compute_max_hp(db), 50, "1 HP per level minimum (before scaling)")


func test_check_bonus_stacks_sources() -> void:
	var db := make_db()
	var c := Character.create(db, "fighter", "Tess")
	# STR 15 (+2) + proficiency 2 + sword 1
	check_eq(c.check_bonus("STR", db), 5, "STR")
	c.add_item("sword")  # a second sword doesn't stack
	check_eq(c.check_bonus("STR", db), 5, "duplicate item doesn't stack")
	# END 14 (+2) + proficiency 2 + tough trait 1
	check_eq(c.check_bonus("END", db), 5, "END")
	# INT 8 (-1), not proficient
	check_eq(c.check_bonus("INT", db), -1, "INT")


func test_advantage_sources() -> void:
	var db := make_db()
	var c := Character.create(db, "fighter", "Tess")
	check(not c.has_check_source("CHA", "advantage", db), "no charm yet")
	c.add_item("charm")
	check(c.has_check_source("CHA", "advantage", db), "charm grants advantage")
	c.add_trait("limp")
	check(c.has_check_source("DEX", "disadvantage", db), "limp grants disadvantage")


func test_add_xp_levels_up_and_heals_the_gain() -> void:
	var db := make_db()
	var c := Character.create(db, "fighter", "Tess")
	c.hp = 5
	check_eq(c.add_xp(99, db), 0, "not yet")
	check_eq(c.add_xp(200, db), 2, "two levels at once")
	check_eq(c.level, 3, "level 3")
	check_eq(c.max_hp, 280, "max hp grew")
	check_eq(c.hp, 5 + 160, "gained max hp is also healed")
	check_eq(c.max_mana, 10 + 18 + 15, "mana: base + MND 9 x 2 + level 3 x 5")
	check_eq(c.proficiency_bonus(db), 3, "proficiency from table")


func test_xp_loss_never_delevels() -> void:
	var db := make_db()
	var c := Character.create(db, "fighter", "Tess")
	c.add_xp(150, db)
	c.add_xp(-1000, db)
	check_eq(c.xp, 0, "xp floors at 0")
	check_eq(c.level, 2, "level kept")


func test_level_capped_by_table() -> void:
	var db := make_db()
	var c := Character.create(db, "fighter", "Tess")
	c.add_xp(99999, db)
	check_eq(c.level, 3, "max level = table size")


func test_inventory() -> void:
	var c := Character.new()
	c.add_item("rope", 2)
	check_eq(c.item_count("rope"), 2, "added")
	check_eq(c.remove_item("rope", 5), 2, "removes only what exists")
	check(not c.items.has("rope"), "empty stacks are erased")
	check_eq(c.remove_item("rope"), 0, "remove missing")
	c.add_item("rope", 0)
	check(not c.has_item("rope"), "adding 0 does nothing")


func test_traits_are_unique() -> void:
	var c := Character.new()
	check(c.add_trait("a"), "first add")
	check(not c.add_trait("a"), "second add refused")
	check_eq(c.traits.size(), 1, "one copy")
	check(c.remove_trait("a"), "removed")
	check(not c.remove_trait("a"), "already gone")


func test_round_trip_through_json() -> void:
	var db := make_db()
	var c := Character.create(db, "fighter", "Tess")
	c.add_xp(120, db)
	c.hp = 3
	c.add_item("charm")
	var json := JSON.stringify(c.to_dict())
	var back := Character.from_dict(JSON.parse_string(json))
	check(back != null, "parsed")
	check_eq(back.to_dict(), c.to_dict(), "identical after JSON")
	check(back.level is int and back.abilities["STR"] is int and back.items["charm"] is int, "numbers are ints again")


func test_from_dict_rejects_malformed() -> void:
	check(Character.from_dict({}) == null, "empty")
	check(Character.from_dict({"class_id": "x", "abilities": [], "items": {}, "traits": []}) == null, "bad abilities")


func test_from_dict_clamps_values() -> void:
	var c := Character.from_dict({"class_id": "x", "abilities": {}, "items": {}, "traits": [], "hp": 50, "max_hp": 10, "gold": -5, "level": 0})
	check_eq(c.hp, 10, "hp clamped to max")
	check_eq(c.gold, 0, "gold not negative")
	check_eq(c.level, 1, "level at least 1")
