extends TestCase
## Feedback cues (sound hooks) and music selection reported by RunController.

const FIGHT_RATS := 4
const FIGHT_OGRE := 5


func _controller(seed_value: int = 1) -> RunController:
	var rc := RunController.new(make_db())
	rc.start_new("fighter", "Tess", seed_value)
	rc.run.current_event_id = "trap"
	rc.run.phase = RunState.PHASE_EVENT
	return rc


static func _seed_for(roll: int) -> int:
	for s: int in range(1, 20000):
		if Dice.new(s).die(20) == roll:
			return s
	return -1


func test_cue_ids_are_known() -> void:
	# Every cue the controller can emit must be in CUES (the Audio docs are built from that list).
	for cue: String in ["check_success", "check_failure", "victory", "level_up", "player_hurt", "overtime"]:
		check(cue in RunController.CUES, "%s listed" % cue)


func test_check_outcome_cues() -> void:
	var rc := _controller()
	var outcome := rc.choose(0)  # DEX check
	var cues: Array = outcome["cues"]
	check(cues.has("dice_roll"), "a check throws the die")
	check(cues.has("check_success") != cues.has("check_failure"), "exactly one verdict")
	if cues.has("check_failure"):
		check(cues.has("player_hurt"), "failure costs HP")
	else:
		check(cues.has("level_up") or not cues.has("player_hurt"), "success is painless")


func test_plain_choice_has_no_dice_cue() -> void:
	var rc := _controller()
	rc.run.character.gold = 100
	var outcome := rc.choose(1)  # Pay
	check(not (outcome["cues"] as Array).has("dice_roll"), "no die thrown")


func test_combat_round_cues() -> void:
	var rc := _controller()
	rc.choose(FIGHT_RATS)
	rc.advance()
	var seen: Array = []
	rc.combat_updated.connect(func(view: Dictionary) -> void: seen.append_array(view["cues"]))
	rc.dice = Dice.new(_seed_for(10))
	rc.combat_act("strike", 0)
	if rc.in_combat():
		check(seen.has("dice_roll"), "attack throws the die")
		check(seen.has("hit") or seen.has("miss"), "physical hit or miss")
		check(rc.run.combat.cues.is_empty(), "cues are cleared after they're reported")
		check(rc.combat_view()["cues"].is_empty(), "a redraw doesn't replay them")


func test_perfect_roll_victory_cues() -> void:
	var rc := _controller()
	rc.choose(FIGHT_OGRE)
	rc.advance()
	rc.dice = Dice.new(_seed_for(20))
	rc.combat_act("strike", 0)
	var cues: Array = rc.run.last_outcome["cues"]
	check(cues.has("perfect_20"), "perfect 20 cue")
	check(cues.has("victory"), "victory cue")
	check(cues.has("enemy_death"), "the ogre falls")
	check_eq(cues.count("victory"), 1, "no duplicates")


func test_heal_cue() -> void:
	var rc := _controller()
	rc.choose(FIGHT_RATS)
	rc.advance()
	rc.run.character.hp = 20
	var seen: Array = []
	rc.combat_updated.connect(func(view: Dictionary) -> void: seen.append_array(view["cues"]))
	rc.combat_act("second_wind", -1)
	check(seen.has("heal"), "heal cue")
	check(not seen.has("dice_roll"), "heals don't throw the die")


func test_music_selection() -> void:
	var db := make_db()
	db.rules["music"] = {"event": "road", "combat": "battle", "boss": "boss", "shop": "town"}
	db.rules["locations"] = {"mine": {"name": "Mine", "music": "dungeon"}}
	var rc := RunController.new(db)
	check_eq(rc.event_music({"location": "mine"}), "dungeon", "location track")
	check_eq(rc.event_music({"location": "mine", "music": "mystic"}), "mystic", "event override")
	check_eq(rc.event_music({}), "road", "default track")
	rc.start_new("fighter", "Tess", 1)
	rc.run.current_event_id = "trap"
	rc.run.phase = RunState.PHASE_EVENT
	rc.choose(FIGHT_RATS)
	rc.advance()
	check_eq(rc.combat_view()["music"], "battle", "ordinary fight")
	db.enemies["rat"]["tags"] = ["boss"]
	check_eq(rc.combat_view()["music"], "boss", "boss fight")
