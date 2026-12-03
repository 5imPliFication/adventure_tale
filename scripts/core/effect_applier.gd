class_name EffectApplier
extends RefCounted
## Applies `effects` blocks from content to a run, and returns player-facing log lines.
## Amounts ("hp", "gold", "xp") can be integers or dice expressions like "-1d6".

const KEYS: Array[String] = [
	"stats", "xp", "full_heal", "hp", "mana", "gold",
	"add_items", "remove_items", "add_traits", "remove_traits", "random_trait", "skill_points",
	"add_companion", "remove_companion",
	"set_flags", "clear_flags", "end_run",
]
const AMOUNT_KEYS: Array[String] = ["hp", "mana", "gold", "xp"]


## Effects are applied in a fixed order (the KEYS order) regardless of how the JSON is written:
## stat and XP changes first (both can raise max HP), so HP changes are clamped against the
## final max; end_run last.
static func apply(effects: Dictionary, run: RunState, db: GameDB, dice: Dice) -> Array[String]:
	var lines: Array[String] = []
	var c := run.character

	if effects.has("stats"):
		var lo := int(db.rule("ability_min", 1))
		var hi := int(db.rule("ability_max", 20))
		var stats: Dictionary = effects["stats"]
		for stat: String in stats:
			var before := c.ability(stat)
			c.set_ability(stat, clampi(before + int(stats[stat]), lo, hi))
			var change := c.ability(stat) - before
			if change != 0:
				lines.append("%+d %s" % [change, db.ability_name(stat)])
		c.refresh_max_hp(db)

	if effects.has("xp"):
		var amount := resolve_amount(effects["xp"], dice)
		var levels := c.add_xp(amount, db)
		if amount != 0:
			lines.append("%+d XP" % amount)
		if levels > 0:
			var points := levels * int(db.rule("leveling", {}).get("points_per_level", 0))
			lines.append("Level up! You are now level %d. +%d skill points to spend." % [c.level, points])

	if bool(effects.get("full_heal", false)):
		if c.hp < c.max_hp or c.mana < c.max_mana:
			c.hp = c.max_hp
			c.mana = c.max_mana
			lines.append("Fully rested (HP and mana)")
		if not run.companion.is_empty():
			run.companion["hp"] = int(run.companion["max_hp"])

	if effects.has("hp"):
		var before_hp := c.hp
		c.hp = clampi(c.hp + resolve_amount(effects["hp"], dice), 0, c.max_hp)
		if c.hp != before_hp:
			lines.append("%+d HP" % (c.hp - before_hp))

	if effects.has("mana"):
		var before_mana := c.mana
		c.mana = clampi(c.mana + resolve_amount(effects["mana"], dice), 0, c.max_mana)
		if c.mana != before_mana:
			lines.append("%+d mana" % (c.mana - before_mana))

	if effects.has("gold"):
		var before_gold := c.gold
		c.gold = maxi(c.gold + resolve_amount(effects["gold"], dice), 0)
		if c.gold != before_gold:
			lines.append("%+d gold" % (c.gold - before_gold))

	for id: String in Requirements.as_strings(effects.get("add_items")):
		c.add_item(id)
		lines.append("Gained: %s" % db.item_name(id))
	for id: String in Requirements.as_strings(effects.get("remove_items")):
		if c.remove_item(id) > 0:
			lines.append("Lost: %s" % db.item_name(id))
	for id: String in Requirements.as_strings(effects.get("add_traits")):
		if c.add_trait(id):
			lines.append("New trait: %s" % db.trait_name(id))
	for id: String in Requirements.as_strings(effects.get("remove_traits")):
		if c.remove_trait(id):
			lines.append("Lost trait: %s" % db.trait_name(id))
	if effects.has("random_trait"):
		# One trait, picked at random from the listed pool among those not already owned.
		var pool: Array[String] = []
		for id: String in Requirements.as_strings(effects["random_trait"]):
			if not c.has_trait(id):
				pool.append(id)
		if pool.is_empty():
			lines.append("There is nothing left to learn here.")
		else:
			var weights: Array[int] = []
			weights.resize(pool.size())
			weights.fill(1)
			var picked := pool[dice.pick_weighted(weights)]
			c.add_trait(picked)
			lines.append("New trait: %s — %s" % [db.trait_name(picked), db.trait_def(picked).get("description", "")])
	if effects.has("add_traits") or effects.has("remove_traits") or effects.has("random_trait"):
		c.refresh_max_hp(db)  # traits can carry max_hp / max_mana
	if effects.has("skill_points"):
		var before_points := c.skill_points
		c.skill_points = maxi(c.skill_points + int(effects["skill_points"]), 0)
		if c.skill_points != before_points:
			lines.append("%+d skill points" % (c.skill_points - before_points))
	for flag: String in Requirements.as_strings(effects.get("set_flags")):
		run.set_flag(flag)
	for flag: String in Requirements.as_strings(effects.get("clear_flags")):
		run.clear_flag(flag)

	if bool(effects.get("remove_companion", false)) and not run.companion.is_empty():
		lines.append("%s leaves your party." % db.companion_def(run.companion["id"]).get("name", "Your companion"))
		run.companion = {}
	if effects.has("add_companion"):
		var id := str(effects["add_companion"])
		var stats := CombatRules.companion_stats(id, c.level, db)
		if not run.companion.is_empty():
			lines.append("%s parts ways with you." % db.companion_def(run.companion["id"]).get("name", "Your companion"))
		run.companion = {"id": id, "hp": stats["max_hp"], "max_hp": stats["max_hp"], "atk": stats["atk"], "def": stats["def"]}
		lines.append("%s joins your party!" % db.companion_def(id).get("name", id))

	if effects.has("end_run"):
		run.pending_end = str(effects["end_run"])
	return lines


static func resolve_amount(value: Variant, dice: Dice) -> int:
	if value is int or value is float:
		return int(value)
	if value is String:
		return dice.roll_expr(value)
	return 0


static func is_valid_amount(value: Variant) -> bool:
	if value is int:
		return true
	if value is float:
		return value == floorf(value)
	if value is String:
		return not Dice.parse_expr(value).is_empty()
	return false
