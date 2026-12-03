class_name CombatState
extends RefCounted
## A fight in progress. Lives on RunState while the run is in the "combat" phase, and is saved with it.

## Each enemy: {id, name, hp, max_hp, atk, def, statuses, phases_done} (atk/def already scaled).
## Defeated enemies stay in the list with hp 0.
var enemies: Array[Dictionary] = []
var round_number: int = 1
## The player's timed statuses this fight: {status id: {level, turns}}.
var player_statuses: Dictionary = {}
## Action id -> times used this fight (for uses_per_combat).
var uses: Dictionary = {}
## Log lines from the most recent round, shown to the player.
var round_log: Array[String] = []
## Sound/feedback cue ids from the most recent round (see RunController.CUES). Not saved.
var cues: Array[String] = []
## Outcome branches from content, applied when the fight ends.
var victory: Dictionary = {}
var flee: Dictionary = {}
var flee_dc: int = 12
## Outcome if the player talks the enemies down (optional; a default text is used if empty).
var parley: Dictionary = {}
var parley_dc: int = 14


func can_flee() -> bool:
	return not flee.is_empty()


func living() -> Array[int]:
	var out: Array[int] = []
	for i: int in enemies.size():
		if int(enemies[i]["hp"]) > 0:
			out.append(i)
	return out


func is_won() -> bool:
	return living().is_empty()


func times_used(action_id: String) -> int:
	return int(uses.get(action_id, 0))


func to_dict() -> Dictionary:
	return {
		"enemies": enemies.duplicate(true),
		"round": round_number,
		"player_statuses": player_statuses.duplicate(true),
		"uses": uses.duplicate(),
		"log": round_log.duplicate(),
		"victory": victory.duplicate(true),
		"flee": flee.duplicate(true),
		"flee_dc": flee_dc,
		"parley": parley.duplicate(true),
		"parley_dc": parley_dc,
	}


static func _statuses_from(data: Variant) -> Dictionary:
	var out := {}
	if data is Dictionary:
		for id: Variant in data:
			var s: Variant = data[id]
			if s is Dictionary:
				out[str(id)] = {"level": int(s.get("level", 1)), "turns": int(s.get("turns", 1))}
	return out


## Returns null if malformed.
static func from_dict(d: Dictionary) -> CombatState:
	if not d.get("enemies") is Array or (d["enemies"] as Array).is_empty():
		return null
	var s := CombatState.new()
	for e: Variant in d["enemies"]:
		if not e is Dictionary or not e.has("id"):
			return null
		s.enemies.append({
			"id": str(e["id"]),
			"name": str(e.get("name", e["id"])),
			"hp": maxi(int(e.get("hp", 0)), 0),
			"max_hp": maxi(int(e.get("max_hp", 1)), 1),
			"atk": maxi(int(e.get("atk", 1)), 0),
			"def": maxi(int(e.get("def", 0)), 0),
			"statuses": _statuses_from(e.get("statuses", {})),
			"phases_done": (e.get("phases_done", []) as Array).map(func(v: Variant) -> int: return int(v)) if e.get("phases_done") is Array else [],
		})
	s.round_number = maxi(int(d.get("round", 1)), 1)
	s.player_statuses = _statuses_from(d.get("player_statuses", {}))
	var used: Variant = d.get("uses", {})
	if used is Dictionary:
		for id: Variant in used:
			s.uses[str(id)] = int(used[id])
	for line: Variant in d.get("log", []):
		s.round_log.append(str(line))
	var v: Variant = d.get("victory", {})
	s.victory = v if v is Dictionary else {}
	var f: Variant = d.get("flee", {})
	s.flee = f if f is Dictionary else {}
	s.flee_dc = int(d.get("flee_dc", 12))
	var p: Variant = d.get("parley", {})
	s.parley = p if p is Dictionary else {}
	s.parley_dc = int(d.get("parley_dc", 14))
	return s
