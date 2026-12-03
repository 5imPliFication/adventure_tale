class_name Dice
extends RefCounted
## Seedable dice roller. Every random decision in a run goes through one Dice,
## so a run is reproducible from its seed + state (and reloading can't reroll).

enum Mode { NORMAL, ADVANTAGE, DISADVANTAGE }

const MAX_DICE_COUNT := 100
const MAX_DICE_SIDES := 1000

static var _expr_regex: RegEx

var _rng := RandomNumberGenerator.new()


func _init(seed_value: int = 0) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value


func get_seed() -> int:
	return _rng.seed


func get_state() -> int:
	return _rng.state


## Restores an exact RNG position. Seed must be set before state.
func restore(seed_value: int, state_value: int) -> void:
	_rng.seed = seed_value
	_rng.state = state_value


func die(sides: int) -> int:
	return _rng.randi_range(1, maxi(sides, 1))


## Returns a random index into `weights`, proportional to each weight. -1 if all weights are <= 0.
func pick_weighted(weights: Array[int]) -> int:
	var total := 0
	for w: int in weights:
		total += maxi(w, 0)
	if total <= 0:
		return -1
	var roll := _rng.randi_range(1, total)
	for i: int in weights.size():
		roll -= maxi(weights[i], 0)
		if roll <= 0:
			return i
	return weights.size() - 1


## Rolls an expression such as "2d6+1", "-1d4", "d20", "2d4*10+20", or "5". Returns 0 for invalid input.
## "*K" multiplies the dice (not the modifier): "2d4*10+20" = (2d4 × 10) + 20.
func roll_expr(expr: String) -> int:
	var p := parse_expr(expr)
	if p.is_empty():
		push_error("Dice: invalid expression '%s'" % expr)
		return 0
	var dice_total := 0
	for i: int in p["count"]:
		dice_total += die(p["sides"])
	return (dice_total * int(p["multiplier"]) + int(p["modifier"])) * int(p["sign"])


## Rolls damage. A critical hit rolls the dice twice (modifiers are added once), as in 5e.
## Never returns less than 0.
func roll_damage(expr: String, critical: bool) -> int:
	var p := parse_expr(expr)
	if p.is_empty():
		push_error("Dice: invalid damage '%s'" % expr)
		return 0
	var dice_total := 0
	var count: int = p["count"] * (2 if critical else 1)
	for i: int in count:
		dice_total += die(p["sides"])
	return maxi((dice_total * int(p["multiplier"]) + int(p["modifier"])) * int(p["sign"]), 0)


## True with probability `p` (0..1).
func chance(p: float) -> bool:
	return _rng.randf() < p


## Rolls a d20 check. `bonus` is everything added to the die; `dc` is the target.
func check(bonus: int, dc: int, mode: Mode, nat20_succeeds: bool, nat1_fails: bool) -> Dictionary:
	var rolls: Array[int] = [die(20)]
	if mode != Mode.NORMAL:
		rolls.append(die(20))
	var natural := rolls[0]
	if mode == Mode.ADVANTAGE:
		natural = maxi(rolls[0], rolls[1])
	elif mode == Mode.DISADVANTAGE:
		natural = mini(rolls[0], rolls[1])
	var total := natural + bonus
	return {
		"rolls": rolls,
		"natural": natural,
		"bonus": bonus,
		"total": total,
		"dc": dc,
		"mode": mode,
		"success": _is_success(natural, bonus, dc, nat20_succeeds, nat1_fails),
	}


## Exact probability (0..1) that `check` succeeds with these inputs.
static func check_chance(bonus: int, dc: int, mode: Mode, nat20_succeeds: bool, nat1_fails: bool) -> float:
	var wins := 0
	for natural: int in range(1, 21):
		if _is_success(natural, bonus, dc, nat20_succeeds, nat1_fails):
			wins += 1
	var p := wins / 20.0
	match mode:
		Mode.ADVANTAGE:
			return 1.0 - (1.0 - p) * (1.0 - p)
		Mode.DISADVANTAGE:
			return p * p
	return p


## Advantage and disadvantage cancel out, as in 5e.
static func combine_mode(has_advantage: bool, has_disadvantage: bool) -> Mode:
	if has_advantage == has_disadvantage:
		return Mode.NORMAL
	return Mode.ADVANTAGE if has_advantage else Mode.DISADVANTAGE


## Parses a dice expression into {sign, count, sides, multiplier, modifier}. Empty dictionary if invalid.
static func parse_expr(expr: String) -> Dictionary:
	var s := expr.strip_edges().replace(" ", "").to_lower()
	if s.is_valid_int():
		return {"sign": 1, "count": 0, "sides": 0, "multiplier": 1, "modifier": s.to_int()}
	if _expr_regex == null:
		_expr_regex = RegEx.create_from_string("^([+-])?(\\d*)d(\\d+)(?:\\*(\\d+))?(?:([+-])(\\d+))?$")
	var m := _expr_regex.search(s)
	if m == null:
		return {}
	var count := 1 if m.get_string(2).is_empty() else m.get_string(2).to_int()
	var sides := m.get_string(3).to_int()
	if count < 1 or count > MAX_DICE_COUNT or sides < 1 or sides > MAX_DICE_SIDES:
		return {}
	var multiplier := 1 if m.get_string(4).is_empty() else m.get_string(4).to_int()
	if multiplier < 1 or multiplier > MAX_DICE_SIDES:
		return {}
	var modifier := 0
	if not m.get_string(6).is_empty():
		modifier = m.get_string(6).to_int()
		if m.get_string(5) == "-":
			modifier = -modifier
	return {"sign": -1 if m.get_string(1) == "-" else 1, "count": count, "sides": sides, "multiplier": multiplier, "modifier": modifier}


## Lowest and highest possible results of an expression, as Vector2i(min, max).
static func expr_range(expr: String) -> Vector2i:
	var p := parse_expr(expr)
	if p.is_empty():
		return Vector2i.ZERO
	var low: int = (int(p["count"]) * int(p["multiplier"]) + int(p["modifier"])) * int(p["sign"])
	var high: int = (int(p["count"]) * int(p["sides"]) * int(p["multiplier"]) + int(p["modifier"])) * int(p["sign"])
	return Vector2i(mini(low, high), maxi(low, high))


static func _is_success(natural: int, bonus: int, dc: int, nat20_succeeds: bool, nat1_fails: bool) -> bool:
	if natural == 20 and nat20_succeeds:
		return true
	if natural == 1 and nat1_fails:
		return false
	return natural + bonus >= dc
