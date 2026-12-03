class_name EventDirector
extends RefCounted
## Decides which event comes next.
## Order: forced "next" from the last outcome -> weighted pick from eligible events -> fallback event.


static func pick_next(run: RunState, db: GameDB, dice: Dice) -> String:
	if not run.pending_next.is_empty():
		var forced := run.pending_next
		run.pending_next = ""
		if db.events.has(forced):
			return forced
		push_error("EventDirector: 'next' points to unknown event '%s'" % forced)

	var candidates := eligible_events(run, db)
	if candidates.is_empty():
		return str(db.rule("fallback_event", ""))
	var weights: Array[int] = []
	for id: String in candidates:
		weights.append(draw_weight(id, run, db))
	return candidates[dice.pick_weighted(weights)]


## Events that could be drawn right now (excludes chain-only, used-up, recent, and locked events).
static func eligible_events(run: RunState, db: GameDB) -> Array[String]:
	var out: Array[String] = []
	for id: String in db.event_ids:
		var ev := db.event_def(id)
		if bool(ev.get("chain_only", false)):
			continue
		if bool(ev.get("once", false)) and run.times_seen(id) > 0:
			continue
		if run.recent.has(id):
			continue
		if event_weight(ev, db) <= 0:
			continue
		if not in_level_range(ev, run.character.level):
			continue
		if not Requirements.is_met(ev.get("requires", {}), run, db):
			continue
		out.append(id)
	return out


## Content "levels": [min, max] (either end optional) keeps events to the right part of a run.
## Applies to random draws only; "next" chains ignore it.
static func in_level_range(def: Dictionary, level: int) -> bool:
	var span: Variant = def.get("levels")
	if not span is Array or span.is_empty():
		return true
	if level < int(span[0]):
		return false
	return span.size() < 2 or level <= int(span[1])


## Weight for the random draw: the event's weight, scaled down each time it's been seen
## (rules.repeat_decay: ×per_view per sighting, never below floor), so long runs keep rotating
## through the pool instead of replaying the same few events. Scaled by 100 to stay an integer.
static func draw_weight(id: String, run: RunState, db: GameDB) -> int:
	var decay: Dictionary = db.rule("repeat_decay", {})
	var factor := pow(float(decay.get("per_view", 1.0)), run.times_seen(id))
	factor = maxf(factor, float(decay.get("floor", 0.0)))
	return maxi(roundi(event_weight(db.event_def(id), db) * 100 * factor), 1)


static func event_weight(ev: Dictionary, db: GameDB) -> int:
	return int(ev.get("weight", db.rule("default_event_weight", 10)))
