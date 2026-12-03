extends TestCase

var _events: Array[Dictionary] = []
var _outcomes: Array[Dictionary] = []
var _ended: Array[Dictionary] = []


func _controller(seed_value: int = 1) -> RunController:
	var rc := RunController.new(make_db())
	rc.event_presented.connect(func(v: Dictionary) -> void: _events.append(v))
	rc.outcome_resolved.connect(func(o: Dictionary) -> void: _outcomes.append(o))
	rc.run_ended.connect(func(s: Dictionary) -> void: _ended.append(s))
	check(rc.start_new("fighter", "Tess", seed_value), "started")
	return rc


## Forces the run onto `event_id` as if it had just been presented.
func _goto(rc: RunController, event_id: String) -> void:
	rc.run.current_event_id = event_id
	rc.run.phase = RunState.PHASE_EVENT


func test_start_uses_start_event_and_formats_text() -> void:
	var rc := _controller()
	check_eq(rc.run.current_event_id, "start", "start event")
	check(_events.is_empty(), "start_new doesn't emit; present() does")
	rc.present()
	check_eq(_events.size(), 1, "presented")
	check_eq(_events[0]["text"], "Hello Tess the Fighter.", "placeholders replaced")


func test_start_rejects_unknown_class() -> void:
	check(not RunController.new(make_db()).start_new("bard", "x"), "unknown class")


func test_flow_event_outcome_advance() -> void:
	var rc := _controller()
	var outcome := rc.choose(0)
	check_eq(outcome["text"], "Off you go.", "outcome text")
	check_eq(outcome["log"], ["+10 XP"] as Array[String], "effects logged")
	check_eq(rc.run.phase, RunState.PHASE_OUTCOME, "outcome phase")
	check_eq(rc.run.turn, 1, "turn counted")
	check(rc.choose(0).is_empty(), "can't choose twice")
	rc.advance()
	check_eq(rc.run.phase, RunState.PHASE_EVENT, "next event")
	check(rc.run.current_event_id != "start", "moved on")
	check_eq(_events.size(), 1, "advance emitted the new event")


func test_choice_views_hide_and_lock() -> void:
	var rc := _controller()
	_goto(rc, "trap")
	var views := rc.choice_views()
	var labels: Array = views.map(func(v: Dictionary) -> String: return v["label"])
	check(not labels.has("Secret"), "hidden locked choice not shown")
	check_eq(labels, ["Dodge", "Pay", "Retire", "Fight rats", "Fight ogre", "Shop"], "visible choices")
	check(not views[1]["enabled"], "Pay is locked")
	check_eq(views[1]["reason"], "Requires 50 gold", "reason")
	check_eq(views[2]["index"], 3, "index refers to data position, skipping hidden")
	check_eq(views[0]["check"]["dc"], 12, "check preview")
	check(views[0]["check"]["chance"] > 0.0, "chance computed")


func test_locked_and_invalid_choices_are_refused() -> void:
	var rc := _controller()
	_goto(rc, "trap")
	check(rc.choose(1).is_empty(), "locked")
	check(rc.choose(2).is_empty(), "hidden + locked")
	check(rc.choose(99).is_empty(), "out of range")
	check(rc.choose(-1).is_empty(), "negative")
	check_eq(rc.run.turn, 0, "nothing happened")


func test_check_failure_follows_next() -> void:
	# Find a seed whose first d20 fails DEX DC 12 for this fighter (+2 DEX).
	for seed_value: int in range(1, 200):
		var rc := _controller(seed_value)
		_goto(rc, "trap")
		var outcome := rc.choose(0)
		if not outcome["roll"]["success"]:
			check_eq(outcome["text"], "Ouch.", "failure branch")
			check_eq(rc.run.character.hp, rc.run.character.max_hp - 3, "damage applied")
			rc.advance()
			check_eq(rc.run.current_event_id, "aftermath", "followed next")
			return
	check(false, "no failing seed found")


func test_death_ends_run() -> void:
	var rc := _controller()
	rc.run.character.hp = 1
	_goto(rc, "trap")
	for seed_value: int in range(1, 200):
		rc.dice = Dice.new(seed_value)
		rc.run.character.hp = 1
		rc.run.phase = RunState.PHASE_EVENT
		var outcome := rc.choose(0)
		if not outcome["roll"]["success"]:
			check(rc.run.is_over(), "run over")
			check_eq(rc.run.end_reason, "died", "reason")
			check_eq(_ended.size(), 1, "run_ended emitted once")
			check_eq(_ended[0]["epitaph"], "Died", "epitaph from rules")
			check_eq(rc.run.pending_next, "", "death cancels next")
			rc.advance()
			check(rc.run.is_over(), "advance does nothing after death")
			return
	check(false, "no failing seed found")


func test_end_run_effect() -> void:
	var rc := _controller()
	_goto(rc, "trap")
	rc.choose(3)
	check(rc.run.is_over(), "ended")
	check_eq(_ended[0]["reason"], "retired", "reason")
	check_eq(_outcomes.size(), 1, "outcome shown before the end")


func test_use_item() -> void:
	var rc := _controller()
	rc.run.character.add_item("potion")
	rc.run.character.hp = 2
	var lines := rc.use_item("potion")
	check_eq(lines, ["Used Potion", "+50 HP"] as Array[String], "log")
	check(not rc.run.character.has_item("potion"), "consumed")
	check(rc.use_item("potion").is_empty(), "none left")
	check(rc.use_item("sword").is_empty(), "sword has no use")


func test_harmful_item_can_end_run() -> void:
	var rc := _controller()
	rc.run.character.add_item("cursed")
	rc.use_item("cursed")
	check(rc.run.is_over(), "died from item")
	check_eq(_ended.size(), 1, "ended once")


func test_items_unusable_on_outcome_screen() -> void:
	var rc := _controller()
	rc.run.character.add_item("potion")
	rc.choose(0)
	check(rc.use_item("potion").is_empty(), "only during events")


func test_save_and_resume_continue_identically() -> void:
	var a := _controller(77)
	a.choose(0)
	a.advance()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(a.to_save_data()))
	var b := RunController.new(make_db())
	check(b.resume(RunState.from_dict(saved)), "resumed")
	# Both controllers must now produce exactly the same future.
	for i: int in 10:
		if a.run.is_over():
			break
		var oa := a.choose(0)
		var ob := b.choose(0)
		check_eq(ob["roll"], oa["roll"], "roll %d" % i)
		check_eq(b.run.character.hp, a.run.character.hp, "hp %d" % i)
		a.advance()
		b.advance()
		check_eq(b.run.current_event_id, a.run.current_event_id, "event %d" % i)


func test_resume_repairs_missing_event() -> void:
	var rc := _controller()
	var data := rc.to_save_data()
	data["current_event_id"] = "deleted_in_patch"
	data["pending_next"] = "also_deleted"
	var b := RunController.new(make_db())
	check(b.resume(RunState.from_dict(data)), "resumed")
	check_eq(b.run.current_event_id, "fallback", "moved to fallback")
	check_eq(b.run.pending_next, "", "dangling next cleared")


func test_resume_rejects_bad_state() -> void:
	var rc := RunController.new(make_db())
	check(not rc.resume(null), "null")
	var ended := _controller()
	ended.run.phase = RunState.PHASE_ENDED
	check(not rc.resume(ended.run), "ended runs can't resume")
	var bad_class := _controller()
	bad_class.run.character.class_id = "removed_class"
	check(not rc.resume(bad_class.run), "unknown class")


func test_present_replays_outcome_after_resume() -> void:
	var a := _controller()
	a.choose(0)
	var b := RunController.new(make_db())
	b.resume(RunState.from_dict(JSON.parse_string(JSON.stringify(a.to_save_data()))))
	var seen: Array[String] = []
	b.event_presented.connect(func(_v: Dictionary) -> void: seen.append("event"))
	b.outcome_resolved.connect(func(_o: Dictionary) -> void: seen.append("outcome"))
	b.present()
	check_eq(seen, ["event", "outcome"] as Array[String], "event then outcome")
