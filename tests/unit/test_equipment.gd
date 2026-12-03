extends TestCase


func _fighter() -> Character:
	return Character.create(make_db(), "fighter", "T")


func _give(c: Character, ids: Array[String]) -> void:
	for id: String in ids:
		c.add_item(id)


func test_starting_gear_is_equipped() -> void:
	var c := _fighter()
	check_eq(c.equipped("main_hand"), "sword", "sword in hand")
	check_eq(c.bag_count("sword"), 0, "not also in the bag")
	check(c.has_item("sword"), "but you still 'have' it")


func test_hands() -> void:
	var db := make_db()
	var c := _fighter()
	_give(c, ["shield", "knife", "axe"])
	check_eq(c.equip("shield", db), "", "shield")
	check_eq(c.equipped("off_hand"), "shield", "goes to the free hand")
	check_eq(c.equip("knife", db), "", "knife")
	check_eq(c.equipped("main_hand"), "knife", "both hands full: replaces the main hand")
	check_eq(c.bag_count("sword"), 1, "sword back in the bag")
	check_eq(c.equip("axe", db), "", "axe")
	check_eq(c.equipped("main_hand"), "axe", "two-hander in main hand")
	check_eq(c.equipped("off_hand"), "", "off hand freed")
	check(c.bag_count("shield") == 1 and c.bag_count("knife") == 1, "both returned to the bag")
	check_eq(c.equip("shield", db), "", "shield again")
	check_eq(c.equipped("main_hand"), "shield", "two-hander removed, shield takes the main hand")
	check_eq(c.bag_count("axe"), 1, "axe back in the bag")


func test_accessories_and_slots() -> void:
	var db := make_db()
	var c := _fighter()
	_give(c, ["ring", "ring", "ring", "armor", "orb"])
	c.equip("ring", db)
	c.equip("ring", db)
	check(c.equipped("accessory_1") == "ring" and c.equipped("accessory_2") == "ring", "two ring slots")
	check_eq(c.equip("ring", db), "", "third ring")
	check_eq(c.bag_count("ring"), 1, "one ring swapped back out")
	c.equip("armor", db)
	c.equip("orb", db)
	check(c.equipped("torso") == "armor" and c.equipped("trinket") == "orb", "torso + trinket")
	check_eq(c.equipped_items().size(), 5, "sword, armor, 2 rings, orb")


func test_stat_requirements() -> void:
	var db := make_db()
	var c := _fighter()  # STR 15
	_give(c, ["claymore", "axe"])
	check_eq(c.requirement_gap("claymore", db), "Requires STR 18", "too weak")
	check_eq(c.equip("claymore", db), "Requires STR 18", "equip refused")
	check_eq(c.bag_count("claymore"), 1, "stays in the bag")
	check_eq(c.equip("axe", db), "", "STR 14 axe is fine")
	c.set_ability("STR", 18)
	check_eq(c.equip("claymore", db), "", "strong enough now")
	var rogue := Character.create(db, "rogue", "R")  # STR 9
	rogue.add_item("sword")
	check_eq(rogue.equip("sword", db), "Requires STR 12", "rogue can't swing the sword")


func test_equip_errors() -> void:
	var db := make_db()
	var c := _fighter()
	check_eq(c.equip("armor", db), "Not in your bag", "must own it")
	c.add_item("potion")
	check_eq(c.equip("potion", db), "Can't be equipped", "no slot")
	check(not c.unequip("legs"), "empty slot")


func test_bonuses_only_when_equipped() -> void:
	var db := make_db()
	var c := _fighter()
	c.add_item("ring")
	check(not c.has_check_source("WIS", "advantage", db), "ring in the bag does nothing")
	c.equip("ring", db)
	check(c.has_check_source("WIS", "advantage", db), "worn ring works")
	c.add_item("charm")
	check(c.has_check_source("CHA", "advantage", db), "non-equippable items work from the bag")
	c.unequip("main_hand")
	check_eq(c.check_bonus("STR", db), 4, "sword's STR bonus gone when unequipped (2 + prof 2)")


func test_counts_and_removal() -> void:
	var c := _fighter()
	c.add_item("sword")
	check_eq(c.item_count("sword"), 2, "bag + equipped")
	check_eq(c.remove_item("sword"), 1, "removed")
	check_eq(c.equipped("main_hand"), "sword", "bag copy removed first")
	check_eq(c.remove_item("sword"), 1, "then the equipped one")
	check_eq(c.equipped("main_hand"), "", "slot emptied")


func test_atk_def_follow_equipment() -> void:
	var db := make_db()
	var c := _fighter()
	_give(c, ["armor", "shield", "ring", "axe"])
	c.equip("armor", db)
	c.equip("shield", db)
	c.equip("ring", db)
	check_eq(CombatRules.defense(c, db), 12 + 10 + 8 + 2, "base + armor + shield + ring")
	c.equip("axe", db)
	check_eq(CombatRules.attack_power(c, db), 30 + 15 + 2, "axe")
	check_eq(CombatRules.defense(c, db), 12 + 10 + 2, "shield came off for the axe")


func test_round_trip() -> void:
	var db := make_db()
	var c := _fighter()
	c.add_item("ring")
	c.equip("ring", db)
	var back := Character.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	check_eq(back.to_dict(), c.to_dict(), "equipment survives save/load")


func test_controller_blocks_equipment_changes_mid_fight() -> void:
	var rc := RunController.new(make_db())
	rc.start_new("fighter", "T", 1)
	rc.run.character.add_item("armor")
	check(rc.equip("armor"), "equip outside combat")
	check(rc.unequip("torso"), "unequip outside combat")
	rc.run.current_event_id = "trap"
	rc.choose(4)
	rc.advance()
	check(rc.in_combat(), "fighting")
	check(not rc.equip("armor"), "no equipping mid-fight")
	check(not rc.unequip("main_hand"), "no unequipping mid-fight")


func test_validator_catches_bad_gear() -> void:
	var db := make_db()
	db.items["armor"]["slot"] = "head"
	db.items["charm"]["atk"] = 3
	var errors := "\n".join(PackedStringArray(ContentValidator.run(db).errors))
	check(errors.contains("item armor › slot: must be one of"), "bad slot")
	check(errors.contains("item charm: has atk/def/magic but no 'slot'"), "stats without slot")
