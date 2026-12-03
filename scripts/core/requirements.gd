class_name Requirements
extends RefCounted
## Evaluates `requires` blocks from content. Every key must pass (AND); use "any" for OR.
## See docs/content-guide.md for the full list of keys.

const KEYS: Array[String] = [
	"class", "min_level", "max_level", "stats", "gold",
	"items", "no_items", "traits", "no_traits", "flags", "no_flags",
	"turn_min", "turn_max", "skill_points", "companion", "any",
]


static func is_met(req: Dictionary, run: RunState, db: GameDB) -> bool:
	return failure_reason(req, run, db).is_empty()


## Empty string if met; otherwise a short player-facing reason ("Requires 10 gold").
## Flag and turn reasons stay vague on purpose so they don't spoil the story.
static func failure_reason(req: Dictionary, run: RunState, db: GameDB) -> String:
	var c := run.character
	for key: String in req:
		var value: Variant = req[key]
		match key:
			"class":
				var ids := as_strings(value)
				if not ids.has(c.class_id):
					var names: PackedStringArray = []
					for id: String in ids:
						names.append(db.class_display_name(id))
					return "Requires %s" % " or ".join(names)
			"min_level":
				if c.level < int(value):
					return "Requires level %d" % int(value)
			"max_level":
				if c.level > int(value):
					return "Only for the inexperienced"
			"stats":
				for stat: String in value:
					if c.ability(stat) < int(value[stat]):
						return "Requires %s %d" % [stat, int(value[stat])]
			"gold":
				if c.gold < int(value):
					return "Requires %d gold" % int(value)
			"items":
				for id: String in as_strings(value):
					if not c.has_item(id):
						return "Requires %s" % db.item_name(id)
			"no_items":
				for id: String in as_strings(value):
					if c.has_item(id):
						return "Not while carrying %s" % db.item_name(id)
			"traits":
				for id: String in as_strings(value):
					if not c.has_trait(id):
						return "Requires %s" % db.trait_name(id)
			"no_traits":
				for id: String in as_strings(value):
					if c.has_trait(id):
						return "Not while %s" % db.trait_name(id)
			"flags":
				for flag: String in as_strings(value):
					if not run.has_flag(flag):
						return "Locked"
			"no_flags":
				for flag: String in as_strings(value):
					if run.has_flag(flag):
						return "Locked"
			"companion":
				# "any" = someone is with you, "none" = alone, or a specific companion id.
				var want := str(value)
				var have := str(run.companion.get("id", ""))
				if want == "none" and not have.is_empty():
					return "Not while traveling with a companion"
				if want == "any" and have.is_empty():
					return "Requires a companion"
				if want != "none" and want != "any" and have != want:
					return "Requires %s" % db.companion_def(want).get("name", want)
			"skill_points":
				if c.skill_points < int(value):
					return "Requires %d skill points" % int(value)
			"turn_min":
				if run.turn < int(value):
					return "Not yet"
			"turn_max":
				if run.turn > int(value):
					return "Too late"
			"any":
				var first_reason := ""
				for sub: Variant in value:
					var reason := failure_reason(sub, run, db)
					if reason.is_empty():
						first_reason = ""
						break
					if first_reason.is_empty():
						first_reason = reason
				if not first_reason.is_empty():
					return first_reason
			_:
				return "Unknown requirement '%s'" % key
	return ""


## Content may give a single id or a list of ids.
static func as_strings(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if value is Array:
		for v: Variant in value:
			out.append(str(v))
	elif value != null:
		out.append(str(value))
	return out
