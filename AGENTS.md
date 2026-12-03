# AGENTS.md

A text-driven fantasy adventure game in Godot 4.7, inspired by Life in Adventure (short written events, choices, and a life that ends in death or retirement) and D&D 5e rules (six abilities, d20 + modifier vs DC, proficiency, advantage/disadvantage). It's a 2D game, currently UI-only with placeholder art.

## Layout

- The Godot project is at the repo root (`res://` = this folder).
- `scripts/core/` holds the pure rules layer: `RefCounted` classes with **no nodes and no autoloads**, so tests and tools can drive them headless.
  - `Dice`: seedable RNG, dice expressions, d20 checks, exact success chances.
  - `GameDB`: content loaded from `data/`. `ContentValidator` checks it.
  - `Character`, `RunState`, `MetaState`: state, each with `to_dict()`/`from_dict()`.
  - `Requirements`, `EffectApplier`: interpret the `requires` / `effects` blocks in content.
  - `EventDirector`: picks the next event (forced `next` → weighted eligible pool → fallback).
  - `RunController`: the run loop (present → choose → outcome → advance), fights, use item, end. It emits signals.
  - `CombatRules` + `CombatState`: ATK/DEF combat. A d20 picks a multiplier from `rules.combat.roll_multipliers` applied to ATK and DEF; 20 = instant win. Damage = ATK²/(ATK+DEF). Also enemy turns, area attacks, mana costs, rewards, and fight state.
  - `Character` also owns equipment: 7 slots (`Character.SLOTS`). `items` is the bag only; equipped items live in `equipment`.
  - `JsonIO`: atomic JSON writes with `.bak` fallback.
- `autoload/` is the thin engine glue: `EventBus` (signals), `Config` (paths, save version), `Settings` (display + volumes, owns the Music/SFX buses), `GameData` (loads and validates `GameDB`), `SaveManager`, `Game` (owns the `RunController` and `MetaState`, forwards signals to EventBus, autosaves), and `Audio` (plays cues and music from EventBus; never called by core).
- Art/audio hooks are by file name: `Assets.texture(folder, id)` (`ui/assets.gd`) and `Audio` look under `res://assets/` and return nothing when a file is missing. Game-moment sound cues are derived in `RunController` (`CUES`, `_progress_cues`, `_action_cues`, `_round_cues`) and travel in `outcome["cues"]` / `combat_view()["cues"]`; `CombatState.cues` is transient and not saved. When adding a cue, update `CUES` and `docs/art-and-sound-list.md`.
- `ui/` and `scenes/` hold the panels (`StartPanel`, `StatsPanel`, `EventPanel` with `CombatPanel` and `ShopPanel` inside it, `EndPanel`; `StatsPanel` has Character and Inventory tabs) and `main.tscn`. UI listens to `EventBus` and calls `Game`. It never touches saves or RunState directly.
- `data/` holds all content. See `docs/content-guide.md` for the schema.

## Rules

- Typed GDScript, Godot 4 syntax only. Godot treats "type inferred from Variant" as an error, so annotate `JSON.parse_string` results.
- No gameplay numbers in code: they go in `data/rules.json` or other content.
- New rules logic goes in `scripts/core/` with unit tests, not in autoloads or UI.
- All randomness in a run goes through the run's `Dice` (seed and state are saved, so reloading can't reroll).
- Content keys are whitelisted. When adding a requirement or effect key, update `Requirements.KEYS` or `EffectApplier.KEYS`, the validator, and `docs/content-guide.md`.
- Saves are versioned (`Config.SAVE_VERSION`, now 2). If you change the save layout, bump it and add a migration in `SaveManager._migrate`. Run saves older than `MIN_RUN_SAVE_VERSION` are discarded (v1 had the old 6-stat character); meta saves are kept.
- JSON numbers load as floats: cast with `int()` when reading content or saves.
- Don't assign a ternary or an untyped array to an `Array[T]` variable (`var a: Array[int] = x if c else [y]`). It's a runtime SCRIPT ERROR that a test can't see by itself; `tests/run.sh` and the simulator log catch it.
- Eight abilities: STR, DEX, END, INT, WIS, CHA, FAI, MND. Stat ids are data (`rules.abilities`, `hp_stat`, `mana.stat`, `combat.defense_scaling`); don't hard-code them in code.
- HP is scaled ×`rules.hp_scale` (10). Event `hp` effects are written at that scale (`"-1d6*10"`).
- Stat roles: STR/DEX/INT/FAI are aggressive (all add to ATK through `combat.attack_scaling`), END/WIS are defensive (DEF), CHA is social (prices, parley, quick options), and MND is mana.
- Level-ups give skill points (`Character.skill_points`); spending goes through `RunController.spend_point()`, which is blocked mid-fight. Enemy stats scale with player level when a fight starts, and are stored on the enemy instance (`CombatState.enemies[i].atk/def`), not read from the db.
- The All-Knower chain lives in `data/events/dungeon.json`; the `allknower_passed` flag skips the trial on later visits.
- Combat order per round: player action → companion → enemies → `end_of_round` (DoT/regen ticks, countdowns). Passives come from `Passives.for_player()`/`for_enemy()` (race + equipped gear + traits + stats + statuses). Player statuses live on `CombatState.player_statuses`, enemy statuses on each enemy dict.
- Events are level-gated with `"levels": [min, max]` (random draws only). The validator warns when a level has fewer than `rules.min_events_per_level` random events.
- Event checks add the full ability score (`rules.check_uses_score`); DCs are written at that scale (+10 vs the old modifier system).
- `Character.create(db, class, name, race)`: an empty or unknown race means no race (tests rely on this).
- Settings (fullscreen, UI scale, volume) are in the `Settings` autoload, saved to `user://settings.cfg`, separate from game saves.
- The simulator never retires and plays deep runs; `tests/run.sh` uses 200 runs (about 1.5 minutes). Use `tools/simulate.gd -- 500` for balance work (about 4 minutes).
- Art and sound are owned by the project owner. If a task needs an image, use a placeholder (purple/black checker); don't generate final art.

## Commands

- Run the game: `godot --path .`
- Editor: `godot -e --path .`
- **Everything (do this before calling work done):** `tests/run.sh`. It runs content validation, unit tests, a 1000-run simulation, and a UI smoke test, and fails on any failure or any `SCRIPT ERROR`.
- Individual steps (all `godot --headless --path . -s ...`):
  - `tools/validate_content.gd`: content errors and warnings
  - `tests/run_tests.gd`: unit tests (`tests/unit/test_*.gd`, methods `test_*`, base class `TestCase`)
  - `tools/simulate.gd -- <runs> <seed>`: random-play balance report and invariant checks
  - `tools/ui_smoke.gd`: clicks through the real main scene, including save/quit/continue
- Screenshots (needs a display): `godot --path . -s tools/screenshot.gd -- <dir>`
- After adding a new `class_name` script, run `godot --headless --path . --import` once so headless runs can resolve it.
- `ERROR:` lines in the unit test output are expected; tests deliberately exercise error paths. Only `FAIL` and `SCRIPT ERROR` matter.

## Gotchas

- Saves are at `user://saves/run.json` (the current adventurer) and `user://saves/meta.json` (Hall of Heroes). The test tools redirect `Config.run_save_path` and `Config.meta_save_path`, so they never touch the player's saves.
- `RunController.start_new()` and `resume()` don't emit anything; call `present()` afterward.
- Run phases: `event` → `outcome` → (`combat` → `outcome` | `shop`) → `event` …, or `ended`. A fight or shop starts on `advance()` after an outcome whose branch had `combat` or `shop`. A fight always ends in an outcome (Victory!, You escaped, or Defeated). A shop ends with `leave_shop()`.
- `has_item`/`item_count` include equipped items; `bag_count` doesn't. `remove_item` takes from the bag first. Shops only sell from the bag.
- Combat actions without a `stat` aren't weapon attacks. Only `kind: "attack"` defaults to `"weapon"`.
- Choice views skip hidden choices, so a view's `index` is the position in the event data, not its position in the list.
- When exporting, add `*.json` to the export preset's non-resource include filter, or `data/` won't be packed.
