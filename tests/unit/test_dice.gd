extends TestCase


func test_parse_valid_expressions() -> void:
	check_eq(Dice.parse_expr("2d6+1"), {"sign": 1, "count": 2, "sides": 6, "multiplier": 1, "modifier": 1}, "2d6+1")
	check_eq(Dice.parse_expr("-1d4"), {"sign": -1, "count": 1, "sides": 4, "multiplier": 1, "modifier": 0}, "-1d4")
	check_eq(Dice.parse_expr("d20"), {"sign": 1, "count": 1, "sides": 20, "multiplier": 1, "modifier": 0}, "d20")
	check_eq(Dice.parse_expr(" 3D8 - 2 "), {"sign": 1, "count": 3, "sides": 8, "multiplier": 1, "modifier": -2}, "spaces/caps")
	check_eq(Dice.parse_expr("-7"), {"sign": 1, "count": 0, "sides": 0, "multiplier": 1, "modifier": -7}, "plain int")
	check_eq(Dice.parse_expr("2d4*10+20"), {"sign": 1, "count": 2, "sides": 4, "multiplier": 10, "modifier": 20}, "multiplier")


func test_parse_rejects_garbage() -> void:
	for bad: String in ["", "abc", "2d", "d", "0d6", "2d0", "1d6+", "1d6*", "1d6*0", "999d6", "1.5d6", "1d6x2"]:
		check(Dice.parse_expr(bad).is_empty(), "should reject '%s'" % bad)


func test_expr_range() -> void:
	check_eq(Dice.expr_range("2d6+1"), Vector2i(3, 13), "2d6+1")
	check_eq(Dice.expr_range("-1d4"), Vector2i(-4, -1), "-1d4")
	check_eq(Dice.expr_range("5"), Vector2i(5, 5), "5")
	check_eq(Dice.expr_range("2d4*10+20"), Vector2i(40, 100), "(2..8) x 10 + 20")
	check_eq(Dice.expr_range("-1d6*10"), Vector2i(-60, -10), "negative multiplied")


func test_rolls_stay_in_range() -> void:
	var dice := Dice.new(42)
	for i: int in 2000:
		var r := dice.roll_expr("2d6+1")
		check(r >= 3 and r <= 13, "2d6+1 rolled %d" % r)
		var n := dice.roll_expr("-1d4")
		check(n >= -4 and n <= -1, "-1d4 rolled %d" % n)


func test_same_seed_same_rolls() -> void:
	var a := Dice.new(1234)
	var b := Dice.new(1234)
	for i: int in 50:
		check_eq(a.die(20), b.die(20), "roll %d" % i)


func test_restore_resumes_exact_sequence() -> void:
	var a := Dice.new(99)
	a.die(20)
	a.die(20)
	var b := Dice.new()
	b.restore(a.get_seed(), a.get_state())
	for i: int in 20:
		check_eq(b.die(20), a.die(20), "after restore, roll %d" % i)


func test_restore_survives_string_round_trip() -> void:
	# Saves store RNG values as strings because JSON floats lose 64-bit precision.
	var a := Dice.new(-8070450532247928832)
	a.die(6)
	var b := Dice.new()
	b.restore(str(a.get_seed()).to_int(), str(a.get_state()).to_int())
	check_eq(b.die(1000), a.die(1000), "string round trip")


func test_check_chance_exact_values() -> void:
	# Needs 11+ on d20: 10/20.
	check_near(Dice.check_chance(0, 11, Dice.Mode.NORMAL, false, false), 0.5, 0.0001, "flat 50%")
	check_near(Dice.check_chance(0, 11, Dice.Mode.ADVANTAGE, false, false), 0.75, 0.0001, "advantage")
	check_near(Dice.check_chance(0, 11, Dice.Mode.DISADVANTAGE, false, false), 0.25, 0.0001, "disadvantage")
	# Impossible DC, but natural 20 still succeeds.
	check_near(Dice.check_chance(0, 30, Dice.Mode.NORMAL, true, true), 0.05, 0.0001, "nat 20 only")
	check_near(Dice.check_chance(0, 30, Dice.Mode.NORMAL, false, true), 0.0, 0.0001, "no nat 20 rule")
	# Trivial DC, but natural 1 still fails.
	check_near(Dice.check_chance(10, 2, Dice.Mode.NORMAL, true, true), 0.95, 0.0001, "nat 1 fails")


func test_check_matches_predicted_chance() -> void:
	var dice := Dice.new(7)
	var wins := 0
	var trials := 20000
	for i: int in trials:
		if dice.check(3, 14, Dice.Mode.ADVANTAGE, true, true)["success"]:
			wins += 1
	var expected := Dice.check_chance(3, 14, Dice.Mode.ADVANTAGE, true, true)
	check_near(float(wins) / trials, expected, 0.02, "empirical vs exact")


func test_check_result_shape() -> void:
	var r := Dice.new(5).check(2, 10, Dice.Mode.DISADVANTAGE, true, true)
	check_eq(r["rolls"].size(), 2, "two dice for disadvantage")
	check_eq(r["natural"], mini(r["rolls"][0], r["rolls"][1]), "keeps lower die")
	check_eq(r["total"], r["natural"] + 2, "total includes bonus")


func test_combine_mode() -> void:
	check_eq(Dice.combine_mode(true, true), Dice.Mode.NORMAL, "cancel")
	check_eq(Dice.combine_mode(false, false), Dice.Mode.NORMAL, "neither")
	check_eq(Dice.combine_mode(true, false), Dice.Mode.ADVANTAGE, "adv")
	check_eq(Dice.combine_mode(false, true), Dice.Mode.DISADVANTAGE, "dis")


func test_pick_weighted() -> void:
	var dice := Dice.new(3)
	var weights: Array[int] = [0, 5, 0]
	for i: int in 50:
		check_eq(dice.pick_weighted(weights), 1, "only index 1 has weight")
	var none: Array[int] = [0, 0]
	check_eq(dice.pick_weighted(none), -1, "all zero")
	var empty: Array[int] = []
	check_eq(dice.pick_weighted(empty), -1, "empty")
