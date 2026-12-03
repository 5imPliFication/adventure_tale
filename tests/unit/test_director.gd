extends TestCase


func test_eligible_excludes_chain_only_locked_once_and_recent() -> void:
	var db := make_db()
	var run := make_run(db)
	var ids := EventDirector.eligible_events(run, db)
	check(not ids.has("start") and not ids.has("aftermath"), "chain_only excluded")
	check(not ids.has("locked"), "requirement not met")
	check(ids.has("trap") and ids.has("single") and ids.has("fallback"), "normal events included")
	run.set_flag("key")
	check(EventDirector.eligible_events(run, db).has("locked"), "unlocked by flag")
	run.mark_presented("single", 0)
	check(not EventDirector.eligible_events(run, db).has("single"), "once events used up")
	run.mark_presented("trap", 1)
	check(not EventDirector.eligible_events(run, db).has("trap"), "recent events skipped")


func test_forced_next_wins_and_is_consumed() -> void:
	var db := make_db()
	var run := make_run(db)
	run.pending_next = "aftermath"
	check_eq(EventDirector.pick_next(run, db, Dice.new(1)), "aftermath", "forced")
	check_eq(run.pending_next, "", "consumed")


func test_unknown_next_falls_through_to_pool() -> void:
	var db := make_db()
	var run := make_run(db)
	run.pending_next = "does_not_exist"
	var picked := EventDirector.pick_next(run, db, Dice.new(1))
	check(db.events.has(picked), "picked a real event (%s)" % picked)


func test_fallback_when_pool_empty() -> void:
	var db := make_db()
	var run := make_run(db)
	for id: String in db.event_ids:
		db.events[id]["requires"] = {"flags": "never"}
	check_eq(EventDirector.pick_next(run, db, Dice.new(1)), "fallback", "fallback")


func test_weights_drive_selection() -> void:
	var db := make_db()
	var run := make_run(db)
	db.events["trap"]["weight"] = 0  # weight 0 = never drawn
	var dice := Dice.new(11)
	var counts := {}
	for i: int in 3000:
		var id := EventDirector.pick_next(run, db, dice)
		counts[id] = int(counts.get(id, 0)) + 1
	check(not counts.has("trap"), "weight 0 never picked")
	# single (10) vs fallback (1): about 10:1.
	var ratio := float(counts.get("single", 0)) / maxf(float(counts.get("fallback", 0)), 1.0)
	check(ratio > 7.0 and ratio < 14.0, "weighted ~10:1, got %.1f" % ratio)


func test_same_seed_same_sequence() -> void:
	var db := make_db()
	var a := Dice.new(5)
	var b := Dice.new(5)
	for i: int in 30:
		check_eq(EventDirector.pick_next(make_run(db), db, a), EventDirector.pick_next(make_run(db), db, b), "pick %d" % i)


func test_seen_events_are_drawn_less() -> void:
	var db := make_db()
	db.rules["repeat_decay"] = {"per_view": 0.5, "floor": 0.25}
	var run := make_run(db)
	check_eq(EventDirector.draw_weight("single", run, db), 1000, "unseen: full weight ×100")
	run.seen["single"] = 1
	check_eq(EventDirector.draw_weight("single", run, db), 500, "seen once: halved")
	run.seen["single"] = 5
	check_eq(EventDirector.draw_weight("single", run, db), 250, "never below the floor")
	db.rules.erase("repeat_decay")
	check_eq(EventDirector.draw_weight("single", run, db), 1000, "no rule, no decay")
