extends Node
## Engine-side settings (paths, save format). Gameplay numbers live in res://data/rules.json.

const DATA_DIR := "res://data"
## Bump when the save layout changes, and add a migration step in SaveManager.
const SAVE_VERSION := 2
## Oldest run save that can still be loaded. v1 runs used the old 6-stat character.
const MIN_RUN_SAVE_VERSION := 2

## Vars (not consts) so test tools can redirect saves away from the player's real files.
var run_save_path := "user://saves/run.json"
var meta_save_path := "user://saves/meta.json"
