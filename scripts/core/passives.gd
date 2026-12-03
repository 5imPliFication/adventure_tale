class_name Passives
extends RefCounted
## Always-on combat properties, merged from every source a combatant has.
##
## A "passives" block in content (items, races, traits, enemies, statuses) may contain:
##   crit: 0.05            chance to crit (x crit_mult damage)
##   crit_mult: 0.25       added to the base crit multiplier (rules.combat.crit_mult)
##   dodge: 0.05           chance to dodge an incoming attack
##   counter: 1            counter level: chance and power to strike back when hit
##   status_resist: 0.1    chance to shrug off a debuff
##   resist: {"physical": 0.1, "lightning": -0.5}   damage reduction per element (negative = weakness)
##   immune: ["bleed"]     statuses that can never land
##   on_hit: [{"status": "bleed", "level": 1, "chance": 0.25}]   applied to whoever you hit
##   element: "lightning"  damage element (the main-hand weapon's sets your attack element)
##
## Numbers add up across sources; statuses multiply theirs by their level.

const ELEMENTS: Array[String] = ["physical", "fire", "frost", "lightning", "holy", "arcane", "poison", "true"]
const NUMBER_KEYS: Array[String] = ["crit", "crit_mult", "dodge", "counter", "status_resist"]
const KEYS: Array[String] = ["crit", "crit_mult", "dodge", "counter", "status_resist", "resist", "immune", "on_hit", "element"]


static func empty() -> Dictionary:
	return {"crit": 0.0, "crit_mult": 0.0, "dodge": 0.0, "counter": 0.0, "status_resist": 0.0,
		"resist": {}, "immune": {}, "on_hit": [], "element": ""}


## Adds one content "passives" block into `into`, scaled by `level` (for statuses).
static func merge(into: Dictionary, block: Variant, level: int = 1) -> void:
	if not block is Dictionary:
		return
	for key: String in NUMBER_KEYS:
		if block.has(key):
			into[key] = float(into[key]) + float(block[key]) * level
	var resist: Variant = block.get("resist", {})
	if resist is Dictionary:
		for el: String in resist:
			into["resist"][el] = float(into["resist"].get(el, 0.0)) + float(resist[el]) * level
	for id: String in Requirements.as_strings(block.get("immune", [])):
		into["immune"][id] = true
	var hits: Variant = block.get("on_hit", [])
	if hits is Array:
		for h: Variant in hits:
			if h is Dictionary:
				into["on_hit"].append(h)
	if block.has("element"):
		into["element"] = str(block["element"])


## The player's passives: race + equipped gear + traits + stats + active statuses.
static func for_player(c: Character, statuses: Dictionary, db: GameDB) -> Dictionary:
	var p := empty()
	merge(p, db.race_def(c.race_id).get("passives", {}))
	for slot: String in Character.SLOTS:
		var id := c.equipped(slot)
		if id.is_empty():
			continue
		var item := db.item_def(id)
		var block: Variant = item.get("passives", {})
		# Only the main-hand weapon decides your attack element.
		if block is Dictionary and block.has("element") and slot != "main_hand":
			block = block.duplicate()
			block.erase("element")
		merge(p, block)
	for id: String in c.traits:
		merge(p, db.trait_def(id).get("passives", {}))
	var per_point: Dictionary = db.rule("stat_passives", {})
	for stat: String in per_point:
		var above := maxi(c.ability(stat) - 10, 0)
		if above > 0:
			merge(p, per_point[stat], above)
	_merge_statuses(p, statuses, db)
	return finalize(p, db)


static func for_enemy(enemy: Dictionary, db: GameDB) -> Dictionary:
	var p := empty()
	var def := db.enemy_def(str(enemy.get("id", "")))
	merge(p, def.get("passives", {}))
	if def.has("element"):
		p["element"] = str(def["element"])
	_merge_statuses(p, enemy.get("statuses", {}), db)
	return finalize(p, db)


static func _merge_statuses(p: Dictionary, statuses: Variant, db: GameDB) -> void:
	if not statuses is Dictionary:
		return
	for id: String in statuses:
		merge(p, db.status_def(id).get("passives", {}), int(statuses[id].get("level", 1)))


static func finalize(p: Dictionary, db: GameDB) -> Dictionary:
	var caps: Dictionary = db.rule("passive_caps", {})
	for key: String in caps:
		if p.has(key) and (p[key] is float or p[key] is int):
			p[key] = minf(float(p[key]), float(caps[key]))
	if str(p["element"]).is_empty():
		p["element"] = "physical"
	return p


## Damage multiplier for `element` against these passives: 1 - resist (never below 0).
static func damage_taken_mult(p: Dictionary, element: String) -> float:
	if element == "true":
		return 1.0
	return maxf(1.0 - float(p["resist"].get(element, 0.0)), 0.0)


## Short human-readable summary, e.g. "Crit 8% · Dodge 5% · Counter I · Resist physical 10%".
static func summary(p: Dictionary) -> String:
	var parts: PackedStringArray = []
	if float(p["crit"]) > 0.0:
		parts.append("Crit %d%%" % roundi(float(p["crit"]) * 100))
	if float(p["dodge"]) > 0.0:
		parts.append("Dodge %d%%" % roundi(float(p["dodge"]) * 100))
	if int(p["counter"]) > 0:
		parts.append("Counter %s" % roman(int(p["counter"])))
	if float(p["status_resist"]) > 0.0:
		parts.append("Status resist %d%%" % roundi(float(p["status_resist"]) * 100))
	for el: String in p["resist"]:
		var r := float(p["resist"][el])
		if absf(r) >= 0.005:
			parts.append("%s %s %d%%" % ["Resist" if r > 0 else "Weak to", el, roundi(absf(r) * 100)])
	for id: String in p["immune"]:
		parts.append("Immune to %s" % id)
	for h: Dictionary in p["on_hit"]:
		parts.append("%d%% %s %s on hit" % [roundi(float(h.get("chance", 1.0)) * 100), h.get("status", "?"), roman(int(h.get("level", 1)))])
	if str(p["element"]) != "physical":
		parts.append("%s damage" % str(p["element"]).capitalize())
	return " · ".join(parts)


static func roman(n: int) -> String:
	return ["", "I", "II", "III", "IV", "V"][clampi(n, 0, 5)] if n <= 5 else str(n)
