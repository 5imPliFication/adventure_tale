extends Node
## Global signals. Systems and UI talk through these instead of holding references to each other.

## A run started or was resumed from a save.
signal run_started
signal event_presented(view: Dictionary)
signal outcome_resolved(outcome: Dictionary)
signal character_changed
signal run_ended(summary: Dictionary)
signal combat_updated(view: Dictionary)
signal shop_updated(view: Dictionary)
## Short messages for the player that aren't tied to a choice (e.g. using an item).
signal notice(lines: Array[String])
## Play a sound effect cue by id (see the Audio autoload). Fire-and-forget; no file means no sound.
signal sfx(cue: String)
## Switch music to a track id ("" fades out).
signal music(track: String)
