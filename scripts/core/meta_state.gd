class_name MetaState
extends RefCounted
## Progress that outlives a single adventurer: run counts and the Hall of Heroes.
## Unlocks are a plain id -> true map for now; nothing reads them yet.

var runs_started: int = 0
var runs_finished: int = 0
## Newest first. Each entry is a RunController.summary().
var hall_of_heroes: Array[Dictionary] = []
var unlocks: Dictionary = {}


func record_run(summary: Dictionary, max_entries: int) -> void:
	runs_finished += 1
	hall_of_heroes.push_front(summary.duplicate(true))
	while hall_of_heroes.size() > maxi(max_entries, 0):
		hall_of_heroes.pop_back()


func to_dict() -> Dictionary:
	return {
		"runs_started": runs_started,
		"runs_finished": runs_finished,
		"hall_of_heroes": hall_of_heroes.duplicate(true),
		"unlocks": unlocks.keys(),
	}


## Never fails: malformed parts fall back to defaults so a bad meta file can't block play.
static func from_dict(d: Dictionary) -> MetaState:
	var m := MetaState.new()
	m.runs_started = maxi(int(d.get("runs_started", 0)), 0)
	m.runs_finished = maxi(int(d.get("runs_finished", 0)), 0)
	var hall: Variant = d.get("hall_of_heroes", [])
	if hall is Array:
		for entry: Variant in hall:
			if entry is Dictionary:
				m.hall_of_heroes.append(entry)
	var unlock_list: Variant = d.get("unlocks", [])
	if unlock_list is Array:
		for id: Variant in unlock_list:
			m.unlocks[str(id)] = true
	return m
