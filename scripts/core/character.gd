class_name Character
extends RefCounted
## The adventurer: ability scores, HP, level, gold, inventory, traits.
## Rules that need content (hit dice, XP table, item bonuses) take the GameDB as an argument.

var display_name: String = ""
var class_id: String = ""
var race_id: String = ""
var level: int = 1
var xp: int = 0
var hp: int = 1
var max_hp: int = 1
## Mana fuels skills and spells. Its size comes from the Mind stat (rules.mana).
var mana: int = 0
var max_mana: int = 0
## Earned on level-up (rules.leveling.points_per_level). Spend on +1 ability each, or bank them.
var skill_points: int = 0
var gold: int = 0
## Ability id ("STR") -> score.
var abilities: Dictionary = {}
## The bag: item id -> count. Equipped items are NOT in the bag; they live in `equipment`.
var items: Dictionary = {}
## Equipment slot -> item id. Empty slots are absent.
var equipment: Dictionary = {}
var traits: Array[String] = []

## The seven equipment slots, in display order.
const SLOTS: Array[String] = ["main_hand", "off_hand", "torso", "legs", "accessory_1", "accessory_2", "trinket"]
const SLOT_NAMES := {
	"main_hand": "Main hand", "off_hand": "Off hand", "torso": "Torso", "legs": "Legs",
	"accessory_1": "Accessory", "accessory_2": "Accessory", "trinket": "Trinket",
}
## An item's "slot" type -> the slots it may go in (first free one is used).
const SLOT_TYPES := {
	"hand": ["main_hand", "off_hand"],
	"two_hands": ["main_hand"],
	"torso": ["torso"],
	"legs": ["legs"],
	"accessory": ["accessory_1", "accessory_2"],
	"trinket": ["trinket"],
}


## `p_race_id` "" (or unknown) means no race: no racial stats, points, or passives.
static func create(db: GameDB, p_class_id: String, p_name: String, p_race_id: String = "") -> Character:
	var def := db.class_def(p_class_id)
	if def.is_empty():
		push_error("Character.create: unknown class '%s'" % p_class_id)
		return null
	var c := Character.new()
	c.display_name = p_name.strip_edges() if not p_name.strip_edges().is_empty() else str(db.rule("default_name", "Adventurer"))
	c.class_id = p_class_id
	for stat: String in db.abilities():
		c.abilities[stat] = 10
	# The standard array is assigned in the class's priority order (best score to first stat).
	var scores: Array = db.rule("standard_array", [])
	var priority: Array = def.get("stat_priority", [])
	for i: int in mini(scores.size(), priority.size()):
		c.abilities[str(priority[i])] = int(scores[i])
	c.race_id = p_race_id if not db.race_def(p_race_id).is_empty() else ""
	var race := db.race_def(c.race_id)
	var bonuses: Variant = race.get("stats", {})
	if bonuses is Dictionary:
		for stat: String in bonuses:
			c.abilities[stat] = c.ability(stat) + int(bonuses[stat])
	c.skill_points = int(db.rule("leveling", {}).get("starting_points", 0)) + int(race.get("bonus_points", 0))
	c.gold = int(def.get("starting_gold", 0))
	for id: Variant in def.get("starting_items", []):
		c.add_item(str(id))
	for id: Variant in def.get("starting_items", []):
		if c.bag_count(str(id)) > 0 and c.can_equip(str(id), db):
			c.equip(str(id), db)
	for id: Variant in def.get("starting_traits", []):
		c.add_trait(str(id))
	for id: Variant in race.get("traits", []):
		c.add_trait(str(id))
	c.max_hp = c.compute_max_hp(db)
	c.hp = c.max_hp
	c.max_mana = c.compute_max_mana(db)
	c.mana = c.max_mana
	return c


# --- Abilities & checks ---------------------------------------------------

func ability(stat: String) -> int:
	return int(abilities.get(stat, 10))


func set_ability(stat: String, value: int) -> void:
	abilities[stat] = value


func modifier(stat: String) -> int:
	return floori((ability(stat) - 10) / 2.0)


func proficiency_bonus(db: GameDB) -> int:
	var table: Array = db.rule("proficiency_by_level", [2])
	if table.is_empty():
		return 0
	return int(table[clampi(level - 1, 0, table.size() - 1)])


func is_proficient(stat: String, db: GameDB) -> bool:
	return db.class_def(class_id).get("proficiencies", []).has(stat)


## Total bonus added to a d20 check with `stat`: modifier + proficiency + item/trait bonuses.
## With rules.check_uses_score, checks add the full ability score (every skill point = +5%);
## otherwise the classic (score - 10) / 2 modifier.
func check_bonus(stat: String, db: GameDB) -> int:
	var total := ability(stat) if bool(db.rule("check_uses_score", false)) else modifier(stat)
	if is_proficient(stat, db):
		total += proficiency_bonus(db)
	for def: Dictionary in _bonus_sources(db):
		total += int(def.get("check_bonus", {}).get(stat, 0))
	return total


## True if any item or trait grants advantage (or disadvantage, with `key` = "disadvantage") on `stat`.
func has_check_source(stat: String, key: String, db: GameDB) -> bool:
	for def: Dictionary in _bonus_sources(db):
		if def.get(key, []).has(stat):
			return true
	return false


## Equipped items, plus carried items that can't be equipped (lockpicks work from the bag;
## a ring only works when worn). Each item kind counts once.
func _bonus_sources(db: GameDB) -> Array[Dictionary]:
	var ids := {}
	for id: String in items:
		if not db.item_def(id).has("slot"):
			ids[id] = true
	for slot: String in equipment:
		ids[equipment[slot]] = true
	var out: Array[Dictionary] = []
	for id: String in ids:
		out.append(db.item_def(id))
	for id: String in traits:
		out.append(db.trait_def(id))
	return out


# --- HP & levels ----------------------------------------------------------

## Level 1: full hit die + hp_stat modifier + rules.level_one_hp_bonus. Each later level: average
## hit die + modifier (at least 1). The total is multiplied by rules.hp_scale.
func compute_max_hp(db: GameDB) -> int:
	var hit_die := int(db.class_def(class_id).get("hit_die", 8))
	var mod := modifier(str(db.rule("hp_stat", "END")))
	var total := maxi(hit_die + mod, 1) + int(db.rule("level_one_hp_bonus", 0))
	for i: int in range(1, level):
		total += maxi(floori(hit_die / 2.0) + 1 + mod, 1)
	return total * int(db.rule("hp_scale", 1)) + trait_sum("max_hp", db)


## rules.mana: base + stat score × per_point + level × per_level.
func compute_max_mana(db: GameDB) -> int:
	var m: Dictionary = db.rule("mana", {})
	return maxi(int(m.get("base", 0)) + floori(ability(str(m.get("stat", "MND"))) * float(m.get("per_point", 0)))
		+ level * int(m.get("per_level", 0)) + trait_sum("max_mana", db), 0)


## Sum of a numeric key over all traits (e.g. "max_hp", "atk", "roll_bonus").
func trait_sum(key: String, db: GameDB) -> int:
	var total := 0
	for id: String in traits:
		total += int(db.trait_def(id).get(key, 0))
	return total


## Spends one skill point for +1 to `stat`. Returns "" on success, or why it can't.
func spend_point(stat: String, db: GameDB) -> String:
	if skill_points <= 0:
		return "No skill points"
	if not db.abilities().has(stat):
		return "Unknown ability"
	if ability(stat) >= int(db.rule("ability_max", 20)):
		return "Already at maximum"
	set_ability(stat, ability(stat) + 1)
	skill_points -= 1
	refresh_max_hp(db)
	return ""


## Recomputes max HP and mana after a level or stat change. Gains also refill; losses only cap.
func refresh_max_hp(db: GameDB) -> void:
	var new_max := compute_max_hp(db)
	if new_max > max_hp:
		hp += new_max - max_hp
	max_hp = new_max
	hp = clampi(hp, 0, max_hp)
	var new_mana := compute_max_mana(db)
	if new_mana > max_mana:
		mana += new_mana - max_mana
	max_mana = new_mana
	mana = clampi(mana, 0, max_mana)


func level_for_xp(db: GameDB) -> int:
	var thresholds: Array = db.rule("xp_thresholds", [0])
	var result := 1
	for i: int in thresholds.size():
		if xp >= int(thresholds[i]):
			result = i + 1
	return result


## Adds XP (may be negative; XP never goes below 0 and levels are never lost). Returns levels gained.
func add_xp(amount: int, db: GameDB) -> int:
	xp = maxi(xp + amount, 0)
	var new_level := maxi(level_for_xp(db), level)
	var gained := new_level - level
	if gained > 0:
		level = new_level
		skill_points += gained * int(db.rule("leveling", {}).get("points_per_level", 0))
		refresh_max_hp(db)
	return gained


func is_dead() -> bool:
	return hp <= 0


# --- Inventory & equipment ---------------------------------------------

## Carried anywhere: in the bag or equipped.
func has_item(id: String) -> bool:
	return item_count(id) > 0


## Bag + equipped.
func item_count(id: String) -> int:
	var n := bag_count(id)
	for slot: String in equipment:
		if equipment[slot] == id:
			n += 1
	return n


func bag_count(id: String) -> int:
	return int(items.get(id, 0))


func add_item(id: String, count: int = 1) -> void:
	if count > 0:
		items[id] = bag_count(id) + count


## Removes from the bag first, then from equipped slots. Returns how many were removed.
func remove_item(id: String, count: int = 1) -> int:
	var removed := _take_from_bag(id, count)
	for slot: String in SLOTS:
		if removed >= count:
			break
		if equipped(slot) == id:
			equipment.erase(slot)
			removed += 1
	return removed


func _take_from_bag(id: String, count: int = 1) -> int:
	var removed := mini(bag_count(id), maxi(count, 0))
	if removed > 0:
		var left := bag_count(id) - removed
		if left > 0:
			items[id] = left
		else:
			items.erase(id)
	return removed


func equipped(slot: String) -> String:
	return str(equipment.get(slot, ""))


## Item ids in equipped slots (a two-handed weapon appears once).
func equipped_items() -> Array[String]:
	var out: Array[String] = []
	for slot: String in SLOTS:
		if not equipped(slot).is_empty():
			out.append(equipped(slot))
	return out


## True if the item has an equipment slot at all (requirements are checked separately).
func can_equip(id: String, db: GameDB) -> bool:
	return SLOT_TYPES.has(str(db.item_def(id).get("slot", "")))


## "" if this character meets the item's stat "requires", else e.g. "Requires STR 16".
func requirement_gap(id: String, db: GameDB) -> String:
	var req: Variant = db.item_def(id).get("requires", {})
	if req is Dictionary:
		for stat: String in req:
			if ability(stat) < int(req[stat]):
				return "Requires %s %d" % [stat, int(req[stat])]
	return ""


## Moves an item from the bag into a slot, returning whatever it displaces to the bag.
## Returns "" on success, or a reason it can't be equipped.
func equip(id: String, db: GameDB) -> String:
	if bag_count(id) <= 0:
		return "Not in your bag"
	var type := str(db.item_def(id).get("slot", ""))
	if not SLOT_TYPES.has(type):
		return "Can't be equipped"
	var gap := requirement_gap(id, db)
	if not gap.is_empty():
		return gap
	var target := ""
	if type == "two_hands":
		unequip("off_hand")
		target = "main_hand"
	else:
		# A one-handed item can't share your hands with a two-handed one.
		if type == "hand" and is_two_handed(equipped("main_hand"), db):
			unequip("main_hand")
		for slot: String in SLOT_TYPES[type]:
			if equipped(slot).is_empty():
				target = slot
				break
		if target.is_empty():
			target = SLOT_TYPES[type][0]
	unequip(target)
	_take_from_bag(id)
	equipment[target] = id
	return ""


## Moves the item in `slot` back to the bag. Returns false if the slot was empty.
func unequip(slot: String) -> bool:
	var id := equipped(slot)
	if id.is_empty():
		return false
	equipment.erase(slot)
	add_item(id)
	return true


static func is_two_handed(id: String, db: GameDB) -> bool:
	return not id.is_empty() and str(db.item_def(id).get("slot", "")) == "two_hands"


func has_trait(id: String) -> bool:
	return traits.has(id)


## Returns false if the trait was already present.
## Traits that change max HP/mana take effect at once (call refresh_max_hp with a db afterward;
## EffectApplier does).
func add_trait(id: String) -> bool:
	if traits.has(id):
		return false
	traits.append(id)
	return true


func remove_trait(id: String) -> bool:
	if not traits.has(id):
		return false
	traits.erase(id)
	return true


# --- Save data ----------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"name": display_name,
		"class_id": class_id,
		"race_id": race_id,
		"level": level,
		"xp": xp,
		"hp": hp,
		"max_hp": max_hp,
		"mana": mana,
		"max_mana": max_mana,
		"skill_points": skill_points,
		"gold": gold,
		"abilities": abilities.duplicate(),
		"items": items.duplicate(),
		"equipment": equipment.duplicate(),
		"traits": traits.duplicate(),
	}


## Returns null if the data is malformed. JSON numbers arrive as floats, so everything is cast.
static func from_dict(d: Dictionary) -> Character:
	if not d.get("class_id") is String or not d.get("abilities") is Dictionary \
			or not d.get("items") is Dictionary or not d.get("traits") is Array:
		return null
	var c := Character.new()
	c.display_name = str(d.get("name", ""))
	c.class_id = d["class_id"]
	c.race_id = str(d.get("race_id", ""))
	c.level = maxi(int(d.get("level", 1)), 1)
	c.xp = maxi(int(d.get("xp", 0)), 0)
	c.max_hp = maxi(int(d.get("max_hp", 1)), 1)
	c.hp = clampi(int(d.get("hp", c.max_hp)), 0, c.max_hp)
	c.max_mana = maxi(int(d.get("max_mana", 0)), 0)
	c.mana = clampi(int(d.get("mana", c.max_mana)), 0, c.max_mana)
	c.skill_points = maxi(int(d.get("skill_points", 0)), 0)
	c.gold = maxi(int(d.get("gold", 0)), 0)
	for stat: Variant in d["abilities"]:
		c.abilities[str(stat)] = int(d["abilities"][stat])
	for id: Variant in d["items"]:
		c.add_item(str(id), int(d["items"][id]))
	var gear: Variant = d.get("equipment", {})
	if gear is Dictionary:
		for slot: Variant in gear:
			if SLOTS.has(str(slot)):
				c.equipment[str(slot)] = str(gear[slot])
	for id: Variant in d["traits"]:
		c.add_trait(str(id))
	return c
