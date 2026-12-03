class_name RunState
extends RefCounted
## Everything about the current adventurer's life that must survive a save/load.

const PHASE_EVENT := "event"
const PHASE_OUTCOME := "outcome"
const PHASE_COMBAT := "combat"
const PHASE_SHOP := "shop"
const PHASE_ENDED := "ended"

var character: Character
## Story flags set by event effects. Flag -> true.
var flags: Dictionary = {}
## Event id -> times presented this run.
var seen: Dictionary = {}
## Most recent event ids, newest last; the director avoids repeating these.
var recent: Array[String] = []
## Number of choices resolved so far.
var turn: int = 0
var phase: String = PHASE_EVENT
var current_event_id: String = ""
## Event forced to come next by an outcome's "next".
var pending_next: String = ""
## End reason requested by an "end_run" effect; applied after the outcome resolves.
var pending_end: String = ""
## Fight requested by the last outcome; starts when the player continues.
var pending_combat: Dictionary = {}
## The fight in progress (phase "combat"), else null.
var combat: CombatState
## Shop requested by the last outcome; opens when the player continues.
var pending_shop: String = ""
## The open shop (phase "shop"): {id, stock: {item id: remaining, -1 = unlimited}}.
var shop: Dictionary = {}
## Party member, or {} for none: {id, hp, max_hp, atk, def} (stats refreshed from the player's level).
var companion: Dictionary = {}
## Difficulty id (rules.difficulties).
var difficulty: String = "normal"
var end_reason: String = ""
var last_outcome: Dictionary = {}
var rng_seed: int = 0
var rng_state: int = 0


func has_flag(flag: String) -> bool:
	return flags.has(flag)


func set_flag(flag: String) -> void:
	flags[flag] = true


func clear_flag(flag: String) -> void:
	flags.erase(flag)


func times_seen(event_id: String) -> int:
	return int(seen.get(event_id, 0))


func mark_presented(event_id: String, memory: int) -> void:
	seen[event_id] = times_seen(event_id) + 1
	recent.append(event_id)
	while recent.size() > maxi(memory, 0):
		recent.remove_at(0)


func is_over() -> bool:
	return phase == PHASE_ENDED


func to_dict() -> Dictionary:
	return {
		"character": character.to_dict(),
		"flags": flags.keys(),
		"seen": seen.duplicate(),
		"recent": recent.duplicate(),
		"turn": turn,
		"phase": phase,
		"current_event_id": current_event_id,
		"pending_next": pending_next,
		"pending_end": pending_end,
		"pending_combat": pending_combat.duplicate(true),
		"combat": combat.to_dict() if combat != null else {},
		"pending_shop": pending_shop,
		"companion": companion.duplicate(),
		"difficulty": difficulty,
		"shop": shop.duplicate(true),
		"end_reason": end_reason,
		"last_outcome": last_outcome.duplicate(true),
		# 64-bit RNG values don't survive JSON floats, so they're stored as strings.
		"rng_seed": str(rng_seed),
		"rng_state": str(rng_state),
	}


## Returns null if the data is malformed.
static func from_dict(d: Dictionary) -> RunState:
	if not d.get("character") is Dictionary or not d.get("flags") is Array or not d.get("seen") is Dictionary:
		return null
	var phase_value := str(d.get("phase", ""))
	if not phase_value in [PHASE_EVENT, PHASE_OUTCOME, PHASE_COMBAT, PHASE_SHOP, PHASE_ENDED]:
		return null
	var c := Character.from_dict(d["character"])
	if c == null:
		return null
	var r := RunState.new()
	r.character = c
	for flag: Variant in d["flags"]:
		r.set_flag(str(flag))
	for id: Variant in d["seen"]:
		r.seen[str(id)] = int(d["seen"][id])
	for id: Variant in d.get("recent", []):
		r.recent.append(str(id))
	r.turn = maxi(int(d.get("turn", 0)), 0)
	r.phase = phase_value
	r.current_event_id = str(d.get("current_event_id", ""))
	r.pending_next = str(d.get("pending_next", ""))
	r.pending_end = str(d.get("pending_end", ""))
	r.end_reason = str(d.get("end_reason", ""))
	var pending_combat: Variant = d.get("pending_combat", {})
	r.pending_combat = pending_combat if pending_combat is Dictionary else {}
	var combat_data: Variant = d.get("combat", {})
	if combat_data is Dictionary and not combat_data.is_empty():
		r.combat = CombatState.from_dict(combat_data)
	if r.phase == PHASE_COMBAT and r.combat == null:
		return null
	r.pending_shop = str(d.get("pending_shop", ""))
	var comp: Variant = d.get("companion", {})
	if comp is Dictionary and comp.has("id"):
		r.companion = {"id": str(comp["id"]), "hp": int(comp.get("hp", 1)), "max_hp": int(comp.get("max_hp", 1)),
			"atk": int(comp.get("atk", 1)), "def": int(comp.get("def", 0))}
	r.difficulty = str(d.get("difficulty", "normal"))
	var shop_data: Variant = d.get("shop", {})
	if shop_data is Dictionary and shop_data.get("stock") is Dictionary:
		var stock := {}
		for item: Variant in shop_data["stock"]:
			stock[str(item)] = int(shop_data["stock"][item])
		r.shop = {"id": str(shop_data.get("id", "")), "stock": stock}
	if r.phase == PHASE_SHOP and r.shop.is_empty():
		return null
	var outcome: Variant = d.get("last_outcome", {})
	r.last_outcome = outcome if outcome is Dictionary else {}
	r.rng_seed = str(d.get("rng_seed", "0")).to_int()
	r.rng_state = str(d.get("rng_state", "0")).to_int()
	return r
