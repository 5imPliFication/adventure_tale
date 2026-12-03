extends TestCase
## Fixture fighter: STR 15, END 14, MND 9, level 1, Sword (power 20, STR ×1.0) equipped.
##   ATK = 20 + 15 + level 2 = 37.  DEF = 5 + END 14 × 0.5 = 12.  HP 120.  Mana 10 + 18 + 5 = 33.
## Rats: 30 HP, ATK 10, DEF 0.  Damage = ATK² / (ATK + DEF).

const FIGHT_RATS := 4
const FIGHT_OGRE := 5


func _controller(class_id: String = "fighter", seed_value: int = 1) -> RunController:
	var rc := RunController.new(make_db())
	rc.start_new(class_id, "Tess", seed_value)
	rc.run.current_event_id = "trap"
	rc.run.phase = RunState.PHASE_EVENT
	return rc


func _start_fight(rc: RunController, choice: int) -> void:
	rc.choose(choice)
	rc.advance()


## A seed whose first d20 is `roll`, so a test can force the next attack roll.
static func _seed_for(roll: int) -> int:
	for s: int in range(1, 20000):
		if Dice.new(s).die(20) == roll:
			return s
	return -1


func _force_roll(rc: RunController, roll: int) -> void:
	rc.dice = Dice.new(_seed_for(roll))


# --- numbers --------------------------------------------------------------------

func test_attack_and_defense() -> void:
	var db := make_db()
	var c := Character.create(db, "fighter", "T")
	check_eq(CombatRules.attack_power(c, db), 37, "sword 20 + STR 15 + level 2")
	check_eq(CombatRules.defense(c, db), 12, "5 + END 14 x 0.5")
	check_eq(CombatRules.breakdown(c, db, "atk"), ["Sword 20", "STR 15 → +15", "Level +2"] as Array[String], "atk breakdown")
	c.add_item("armor")
	c.equip("armor", db)
	check_eq(CombatRules.defense(c, db), 22, "armor adds DEF")
	c.add_xp(100, db)
	check_eq(CombatRules.attack_power(c, db), 39, "level adds 2 ATK")


func test_unarmed_and_dex_weapons() -> void:
	var db := make_db()
	var rogue := Character.create(db, "rogue", "R")  # DEX 15, STR 9, no gear
	check_eq(CombatRules.weapon_name(rogue, db), "Fists", "unarmed")
	check_eq(CombatRules.attack_power(rogue, db), 11, "5 + STR 9 x 0.5 + 2")
	rogue.add_item("knife")
	rogue.equip("knife", db)
	check_eq(CombatRules.attack_power(rogue, db), 27, "knife 10 + DEX 15 + 2")


func test_spell_power_uses_magic_gear() -> void:
	var db := make_db()
	var rogue := Character.create(db, "rogue", "R")  # INT 14
	check_eq(CombatRules.describe_action("bolt", rogue, CombatState.new(), db)["atk"], 26, "10 + INT 14 + 2")
	rogue.add_item("orb")
	rogue.equip("orb", db)
	check_eq(CombatRules.describe_action("bolt", rogue, CombatState.new(), db)["atk"], 32, "+ orb magic 6")


func test_roll_multiplier_table() -> void:
	var db := make_db()
	var expected := {1: 0.5, 5: 0.8, 10: 1.0, 11: 1.03, 15: 1.18, 19: 1.42}
	for roll: int in expected:
		check_near(CombatRules.roll_multiplier(roll, db), expected[roll], 0.0001, "roll %d" % roll)


func test_damage_formula() -> void:
	var db := make_db()
	check_eq(CombatRules.damage(37, 0, db), 37, "no DEF: full ATK")
	check_eq(CombatRules.damage(20, 20, db), 10, "equal: half")
	check_eq(CombatRules.damage(10, 12, db), 5, "100 / 22")
	check_eq(CombatRules.damage(0, 5, db), 1, "never below min_damage")
	var c := Character.create(db, "fighter", "T")
	var strike := CombatRules.describe_action("strike", c, CombatState.new(), db)
	check_eq(strike["name"], "Sword", "weapon name")
	check_eq(CombatRules.damage_range(strike, 0, db), Vector2i(19, 53), "ATK 37 x 0.5 .. x 1.42")
	check_eq(CombatRules.damage_range(strike, 500, db), Vector2i(1, 5), "heavy armor shrinks hits")


# --- rolls ------------------------------------------------------------------------

func test_roll_scales_atk_and_def() -> void:
	var rc := _controller()
	_start_fight(rc, FIGHT_RATS)
	_force_roll(rc, 14)  # x1.14: ATK 37 -> 42, DEF 12 -> 14
	check(rc.combat_act("strike", 0), "attack")
	check_eq(rc.run.combat.enemies[0]["hp"], 0, "42 damage kills a 30 HP rat")
	check_eq(rc.run.character.hp, 116, "other rat: 100 / (10 + 14) = 4")
	check(rc.run.combat.round_log[0].begins_with("You roll 14 (×1.14"), "log: %s" % rc.run.combat.round_log[0])


func test_roll_of_one_halves_stats() -> void:
	var rc := _controller()
	_start_fight(rc, FIGHT_RATS)
	_force_roll(rc, 1)  # x0.5: ATK 37 -> 19, DEF 12 -> 6
	rc.combat_act("strike", 0)
	check_eq(rc.run.combat.enemies[0]["hp"], 11, "19 damage")
	check_eq(rc.run.character.hp, 108, "two rats x 100 / 16 = 6 each")
	check(rc.run.combat.round_log[0].contains("FUMBLE"), "log says fumble")


func test_perfect_roll_wins_instantly() -> void:
	var rc := _controller()
	_start_fight(rc, FIGHT_OGRE)
	_force_roll(rc, 20)
	rc.combat_act("strike", 0)
	check(not rc.in_combat(), "fight over")
	check_eq(rc.run.last_outcome["label"], "Victory!", "even a 5000 HP ogre falls")
	check(rc.run.last_outcome["combat_log"][0].contains("PERFECT"), "log says so")


func test_heal_costs_mana_and_doesnt_roll() -> void:
	var rc := _controller()
	_start_fight(rc, FIGHT_RATS)
	rc.run.character.hp = 20
	_force_roll(rc, 20)  # would win instantly if a die were thrown
	check(rc.combat_act("second_wind", -1), "heal")
	check(rc.in_combat(), "no die thrown")
	check_eq(rc.run.character.mana, 23, "cost 10 mana")
	check_eq(rc.run.character.hp, 20 + 40 + 14 - 10, "healed 40 + END 14, then two rats hit for 5")


func test_not_enough_mana() -> void:
	var rc := _controller("rogue")
	_start_fight(rc, FIGHT_RATS)
	rc.run.character.mana = 4
	check(not rc.combat_act("bolt", 0), "bolt costs 5")
	var bolt: Dictionary = rc.combat_view()["actions"].filter(func(a: Dictionary) -> bool: return a["id"] == "bolt")[0]
	check_eq(bolt["reason"], "Not enough mana", "view explains")
	check(rc.combat_act("strike", 0), "free attacks still work")


func test_area_attack_hits_everyone() -> void:
	var rc := _controller("rogue")
	_start_fight(rc, FIGHT_RATS)
	_force_roll(rc, 10)
	check(rc.combat_act("blast", 0), "blast")
	check_eq(rc.run.combat.enemies[0]["hp"], 4, "rat 1 took 26")
	check_eq(rc.run.combat.enemies[1]["hp"], 4, "rat 2 took 26 too")


func test_auto_ignores_def_and_invalid_actions() -> void:
	var rc := _controller("rogue")
	_start_fight(rc, FIGHT_RATS)
	check(not rc.combat_act("second_wind", 0), "not a rogue action")
	check(not rc.combat_act("nope", 0), "unknown action")
	check(not rc.combat_act("strike", 9), "bad target")
	_force_roll(rc, 10)
	check(rc.combat_act("missile", 0), "missile")
	check_eq(rc.run.combat.enemies[0]["hp"], 0, "32 damage kills rat 1")
	check(not rc.combat_act("strike", 0), "can't target the dead")
	check(not rc.combat_act("missile", 1), "missile used up")


# --- flow -------------------------------------------------------------------------

func test_combat_starts_after_the_outcome() -> void:
	var rc := _controller()
	rc.choose(FIGHT_RATS)
	check_eq(rc.run.phase, RunState.PHASE_OUTCOME, "outcome first")
	var views: Array[Dictionary] = []
	rc.combat_updated.connect(func(v: Dictionary) -> void: views.append(v))
	rc.advance()
	check(rc.in_combat(), "in combat")
	var names: Array = views[0]["enemies"].map(func(e: Dictionary) -> String: return e["name"])
	check_eq(names, ["Rat 1", "Rat 2"], "duplicates numbered")
	check_eq(views[0]["player_atk"], 37, "view has ATK")
	check_eq(views[0]["player_def"], 12, "view has DEF")
	check_eq(views[0]["max_mana"], 33, "view has mana")
	check(rc.choose(0).is_empty(), "can't make event choices mid-fight")


func test_victory_rewards_and_next() -> void:
	var rc := _controller()
	_start_fight(rc, FIGHT_RATS)
	var gold := rc.run.character.gold
	var guard := 0
	while rc.in_combat() and guard < 50:
		guard += 1
		check(rc.combat_act("strike", rc.run.combat.living()[0]), "strike accepted")
	check_eq(rc.run.last_outcome["label"], "Victory!", "won")
	check_eq(rc.run.character.xp, 20, "xp from both rats")
	check_eq(rc.run.character.gold, gold + 4, "gold from both rats")
	check_eq(rc.run.character.bag_count("potion"), 2, "guaranteed loot")
	check(rc.run.has_flag("won"), "victory effects applied")
	rc.advance()
	check_eq(rc.run.current_event_id, "aftermath", "victory next")


func test_defeat_ends_the_run() -> void:
	var rc := _controller()
	var ended: Array[Dictionary] = []
	rc.run_ended.connect(func(s: Dictionary) -> void: ended.append(s))
	_start_fight(rc, FIGHT_OGRE)
	_force_roll(rc, 10)
	rc.combat_act("strike", 0)
	check(rc.run.is_over(), "dead")
	check_eq(rc.run.last_outcome["label"], "Defeated", "defeat outcome")
	check_eq(ended.size(), 1, "ended once")


func test_flee() -> void:
	var ogre := _controller()
	_start_fight(ogre, FIGHT_OGRE)
	check(not ogre.combat_flee(), "no flee branch = can't flee")
	var rc := _controller()
	_start_fight(rc, FIGHT_RATS)
	var guard := 0
	while rc.in_combat() and guard < 50:
		guard += 1
		check(rc.combat_flee(), "flee accepted")
	check_eq(rc.run.last_outcome["label"], "You escaped", "escaped")
	check_eq(rc.run.character.xp, 0, "no rewards for fleeing")
	rc.advance()
	check_eq(rc.run.current_event_id, "aftermath", "flee next")


func test_limited_uses_and_heal_rules() -> void:
	var rc := _controller()
	_start_fight(rc, FIGHT_RATS)
	check(not rc.combat_act("second_wind", 0), "can't heal at full HP")
	rc.run.character.hp = 5
	check(rc.combat_act("second_wind", -1), "heal")
	rc.run.character.hp = 5
	check(not rc.combat_act("second_wind", -1), "used up (once per fight)")
	var wind: Dictionary = rc.combat_view()["actions"].filter(func(a: Dictionary) -> bool: return a["id"] == "second_wind")[0]
	check_eq(wind["reason"], "Used up", "view explains")


func test_using_an_item_costs_the_turn() -> void:
	var rc := _controller()
	rc.run.character.add_item("potion")
	_start_fight(rc, FIGHT_RATS)
	check_eq(rc.combat_view()["items"].size(), 1, "potion offered in the fight")
	rc.run.character.hp = 20
	var lines := rc.use_item("potion")
	check_eq(lines[0], "Used Potion", "used")
	check_eq(rc.run.combat.round_number, 2, "round advanced")
	check_eq(rc.run.character.hp, 20 + 50 - 10, "healed 50, then two rats hit for 5")


func test_mana_regenerates_each_turn() -> void:
	var rc := RunController.new(make_db())
	rc.start_new("fighter", "T", 1)
	rc.run.character.mana = 0
	rc.choose(0)
	check_eq(rc.run.character.mana, 3, "regen_per_turn")


func test_save_and_resume_mid_fight() -> void:
	var a := _controller("fighter", 42)
	_start_fight(a, FIGHT_RATS)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(a.to_save_data()))
	var b := RunController.new(make_db())
	check(b.resume(RunState.from_dict(saved)), "resumed")
	check(b.in_combat(), "still fighting")
	check_eq(b.run.character.mana, a.run.character.mana, "mana saved")
	var guard := 0
	while a.in_combat() and guard < 50:
		guard += 1
		var t: int = a.run.combat.living()[0]
		a.combat_act("strike", t)
		b.combat_act("strike", t)
		check_eq(b.run.character.hp, a.run.character.hp, "same hp, round %d" % guard)
	check_eq(b.in_combat(), a.in_combat(), "both finished")


func test_resume_drops_fights_with_removed_enemies() -> void:
	var a := _controller()
	_start_fight(a, FIGHT_RATS)
	var db := make_db()
	db.enemies.erase("rat")
	var b := RunController.new(db)
	check(b.resume(RunState.from_dict(JSON.parse_string(JSON.stringify(a.to_save_data())))), "resumed")
	check(not b.in_combat(), "fight dropped")
	check_eq(b.run.phase, RunState.PHASE_EVENT, "back to the event")


func test_present_replays_combat() -> void:
	var rc := _controller()
	_start_fight(rc, FIGHT_RATS)
	var seen: Array[String] = []
	rc.event_presented.connect(func(_v: Dictionary) -> void: seen.append("event"))
	rc.combat_updated.connect(func(_v: Dictionary) -> void: seen.append("combat"))
	rc.present()
	check_eq(seen, ["event", "combat"] as Array[String], "event then combat")


# --- validation ------------------------------------------------------------------

func test_validator_combat_rules() -> void:
	var db := make_db()
	var rats: Dictionary = db.events["trap"]["choices"][FIGHT_RATS]["outcome"]
	rats["next"] = "aftermath"
	rats["combat"]["enemies"].append("dragon")
	db.events["trap"]["choices"][FIGHT_OGRE]["outcome"]["combat"].erase("victory")
	db.classes["rogue"]["combat_actions"] = ["missile"]
	db.enemies["rat"]["hp"] = "1d4-3"
	db.enemies["ogre"].erase("def")
	db.actions["bolt"]["kind"] = "zap"
	db.rules["combat"]["roll_multipliers"] = [1.0, 0.5]
	var errors := "\n".join(PackedStringArray(ContentValidator.run(db).errors))
	check(errors.contains("has both 'combat' and 'next'"), "combat + next")
	check(errors.contains("unknown enemy 'dragon'"), "unknown enemy")
	check(errors.contains("needs a 'victory' object"), "missing victory")
	check(errors.contains("needs at least one free, unlimited attack"), "no basic attack")
	check(errors.contains("'hp' must be dice or a number that's always at least 1"), "hp can hit 0")
	check(errors.contains("enemy ogre: 'def' must be a number"), "missing def")
	check(errors.contains("'kind' must be one of"), "bad kind")
	check(errors.contains("'roll_multipliers' needs exactly 20 numbers"), "bad roll table")
