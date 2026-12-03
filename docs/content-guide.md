# Content guide

All gameplay content is JSON in `data/`. No code changes are needed to add events, items, traits, or classes.
After editing, run `godot --headless --path . -s tools/validate_content.gd`. It catches typos, unknown ids, broken `next` links, and events that can trap the player.

| File | Contents |
|---|---|
| `data/rules.json` | Core numbers: abilities, standard array, XP table, proficiency, dice rules, start/fallback events, end reasons |
| `data/classes.json` | Playable classes |
| `data/items.json` | Items (passive bonuses and/or usable effects) |
| `data/traits.json` | Traits (passive bonuses gained and lost during a run) |
| `data/enemies.json` | Enemies for fights |
| `data/actions.json` | Combat actions (attacks, spells, heals) that classes list in `combat_actions` |
| `data/shops.json` | Shops: stock, prices, and what they buy |
| `data/statuses.json` | Status effects (Bleed, Stun, Rage...) |
| `data/races.json` | Playable races: stat bonuses, passives, bonus points |
| `data/companions.json` | Companions that can join the party |
| `data/journal.json` | Quest journal entries, shown when their flag is set |
| `data/events/*.json` | Events. Any number of files; each is a list of events. Split them by region or story arc. |

Text fields can use `{name}` and `{class}`. Event and outcome text is BBCode (`[b]bold[/b]`, `[color=#d9a441]gold[/color]`).

## Events

```json
{
  "id": "goblin_toll",
  "title": "The Toll Bridge",
  "text": "Three goblins block a rickety bridge...",
  "location": "river",
  "weight": 10,
  "once": false,
  "chain_only": false,
  "requires": { "min_level": 2 },
  "choices": [ ... ]
}
```

| Key | Meaning |
|---|---|
| `levels` | `[min]` or `[min, max]` player levels at which it can be drawn randomly. `next` chains ignore it. The validator warns if any level has fewer than `rules.min_events_per_level` random events. |
| `weight` | How likely the event is to be drawn, relative to other eligible events (default `rules.default_event_weight`). 0 = never drawn randomly. Each time an event has been seen its draw weight is multiplied by `rules.repeat_decay.per_view` (never below `floor`), and the last `rules.recent_event_memory` events can't come up at all. |
| `once` | Drawn at most once per run. |
| `chain_only` | Never drawn randomly; only reached through an outcome's `next` (or as `rules.start_event`). |
| `requires` | The event can't be drawn unless this passes. (Ignored when reached by `next`.) |
| `location` | One of `rules.locations` (forest_road, town, mine...). Picks the shared background (`assets/locations/<location>.png`) and the music track. The validator warns when it's missing. |
| `image` | Optional explicit illustration path. Without it the game tries `assets/events/<id>.png`, then the location image; with none, the art box is hidden. |
| `music` | Optional track id that overrides the location's track (`assets/music/<track>.ogg`). |

**Every event needs at least one choice without `requires`**, or the player could get stuck. The validator enforces this.

### Choices

A choice is either a plain outcome:

```json
{ "label": "Pay the toll", "requires": { "gold": 5 },
  "outcome": { "text": "They bite every coin.", "effects": { "gold": -5 } } }
```

or a d20 check with two branches:

```json
{ "label": "Swim for it",
  "check": { "stat": "STR", "dc": 13, "advantage_if": { "items": "rope" } },
  "success": { "text": "You make it.", "effects": { "xp": 20 } },
  "failure": { "text": "Dragged under.", "effects": { "hp": "-1d6" }, "next": "riverbank" } }
```

| Key | Meaning |
|---|---|
| `requires` | Choice is shown greyed out with a reason ("Requires 5 gold") until met. |
| `hide_if_locked` | Hide the choice entirely while locked (good for secret class options). |
| `check.stat` / `check.dc` | d20 + **ability score** (with `rules.check_uses_score`) + proficiency (if the class is proficient) + item/trait bonuses, vs DC (1–60). Every stat point is +5%. Rough DCs: 20–24 early, 25–30 mid, 30–36 late. |
| `check.advantage_if` / `disadvantage_if` | Requirement blocks that grant (dis)advantage on this check. |

The UI shows the stat, the DC, and the exact success chance (`[STR 13 · 55%]`), then the roll breakdown.
A natural 20 always succeeds and a natural 1 always fails (switchable in `rules.json`).

### Outcome branches (`outcome`, `success`, `failure`)

| Key | Meaning |
|---|---|
| `text` | What happened. |
| `effects` | See below. |
| `next` | Event id that comes next (for multi-step encounters). |
| `combat` | Start a fight after this outcome; see [Combat](#combat). Can't be combined with `next`. |
| `shop` | Open a shop after this outcome; see [Shops](#shops). |

## Requirements

All keys must pass. Wherever a list of ids is expected, a single string also works.

| Key | Example | Passes when |
|---|---|---|
| `class` | `"rogue"` or `["rogue", "wizard"]` | Character is one of these classes |
| `min_level` / `max_level` | `3` | Level in range |
| `stats` | `{ "STR": 13 }` | Each ability score is at least this |
| `gold` | `10` | Has at least this much gold |
| `items` / `no_items` | `"rope"` | Has all / none of these items |
| `traits` / `no_traits` | `"blessed"` | Has all / none of these traits |
| `flags` / `no_flags` | `"heard_crypt_rumor"` | Story flags are set / not set |
| `turn_min` / `turn_max` | `20` | Turn count in range |
| `any` | `[{ "class": "rogue" }, { "items": "lockpicks" }]` | At least one sub-block passes (OR) |

## Effects

Applied in this order, whatever order the JSON uses: `stats`, `xp`, `full_heal`, `hp`, `gold`, items, traits, flags, `end_run`.

| Key | Example | Effect |
|---|---|---|
| `hp` | `-30`, `"-1d6*10"`, `"2d4*10+20"` | Heal or damage (clamped to 0–max). 0 HP ends the run. HP is scaled ×`hp_scale`, so write amounts to match. |
| `mana` | `10`, `"2d6+10"` | Restore or drain mana. |
| `gold` | `5`, `"-1d6"` | Never goes below 0. |
| `xp` | `20` | May level up (raises max HP and heals the gain). |
| `full_heal` | `true` | HP and mana to max (a proper rest). |
| `stats` | `{ "STR": 1 }` | Change ability scores (clamped to `ability_min`–`ability_max`). |
| `add_items` / `remove_items` | `["rope"]` | Inventory. |
| `add_traits` / `remove_traits` | `["blessed"]` | Traits. |
| `set_flags` / `clear_flags` | `["met_the_witch"]` | Story flags for later `requires`. |
| `end_run` | `"retired"` | Ends the run after this outcome. Must be a key in `rules.end_reasons`. |

Dice expressions are `NdM`, `NdM+K`, `NdM-K`, `NdM*X+K` (the dice are multiplied by X before K is added, so `2d4*10+20` = 40–100), with an optional leading `-` that negates the whole roll. The UI shows them as ranges.

## Combat

Any outcome branch can start a fight. The player reads the outcome text, presses Continue, and the fight begins:

```json
"outcome": {
  "text": "You draw steel.",
  "combat": {
    "enemies": ["goblin", "goblin"],
    "victory": { "text": "The last goblin drops.", "effects": { "xp": 10 }, "next": "goblin_camp" },
    "flee": { "text": "You run for it." },
    "flee_dc": 12
  }
}
```

| Key | Meaning |
|---|---|
| `enemies` | Enemy ids. Duplicates are numbered ("Goblin 1", "Goblin 2"). |
| `victory` | Required. Applied after the enemies' XP, gold, and loot rewards. |
| `flee` | Optional. Without it, the player can't run. |
| `flee_dc` | DEX check to escape (default `rules.flee_dc`). |
| `parley` / `parley_dc` | Outcome and DC for talking enemies down (see [Charisma](#charisma)). |

Losing (0 HP) ends the run with `rules.defeat_text`. Victory and flee branches can't start another fight directly; use `next` to an event that does.

### Stats

Characters have eight abilities, in four roles:

| Role | Stats | What they do |
|---|---|---|
| Aggressive | STR, DEX, INT, FAI | Every point adds to all attacks (`combat.attack_scaling`). Weapons and spells also scale with their own stat. |
| Defensive | END, WIS | DEF (`combat.defense_scaling`). END also sets max HP (`hp_stat`). |
| Social | CHA | Shop prices (`rules.charisma`), parley in fights, and CHA-gated quick options in events. |
| Resource | MND | Mana pool. |

All eight can also be used in event checks. Their tooltips come from `rules.ability_descriptions`.

### Leveling and skill points

Each level-up grants `leveling.points_per_level` (5) skill points, on a 15-level XP table. The player spends a point on +1 to any stat (capped at `ability_max`, 30) with the + buttons on the Character tab, outside fights, or saves them.
- Effects: `"skill_points": n` (negative spends them).
- Requirements: `"skill_points": n` (minimum).
- `"random_trait": [trait ids]` gives one random trait from the list that the player doesn't already have.

**The All-Knower** (`data/events/dungeon.json`): `hidden_ruins` is a rare event from level 3. The first visit runs a trial: `trial_gate` (two Shadow Wraiths), `trial_spring`, `trial_golem` (Stone Golem), `trial_rest`, then `trial_warden` (the Warden). Victory sets `allknower_passed`, and later visits go straight to `allknower_chamber`. There, 7 skill points buy one random legendary trait, repeatable while you have points. Fleeing any trial fight fails the test for that visit.

**Traits** can carry numbers as well as check bonuses: `atk`, `def`, `magic`, `max_hp`, `max_mana`, and `roll_bonus` (added to combat d20 rolls, so with +1 a 19 becomes a perfect 20). `"legendary": true` marks the All-Knower's gifts.

**Enemies scale with the player's level** (`rules.enemy_scaling`: HP, ATK, and DEF per level above 1), so ordinary fights stay relevant as stats grow.

### Charisma

- **Prices:** `charisma.per_point` (2%) per CHA point above 10 makes buying cheaper and selling better, up to `max_discount`. Below 10 it costs more, up to `max_penalty`.
- **Parley:** enemies with `"parley": true` can be talked down in a fight with a CHA check against the fight's `parley_dc` (default `rules.parley_dc`). It's only offered if *every* enemy still standing will talk. Success applies the fight's optional `parley` branch (or `rules.parley_text`), with no kill rewards. Failure costs the turn.
- **Quick options:** use `"requires": { "stats": { "CHA": 14 } }` on a choice for an instant, no-roll resolution.

**HP** = (hit die + END modifier + `level_one_hp_bonus`, plus the average hit die + modifier for each later level) × `hp_scale`. Event damage should be written to that scale, e.g. `"-1d6*10"`.

**Mana** = `mana.base` + MND score × `mana.per_point` + level × `mana.per_level`. It regenerates by `mana.regen_per_turn` after every event choice, and fully when an effect has `"full_heal": true` (inns, temples). Effects and items can use `"mana": amount`.

### How a round works (ATK / DEF)

- **Weapon ATK** = the main-hand weapon's `power` + Σ floor(stat × weapon `scaling`) + Σ floor(stat × `combat.attack_scaling`) + level × `combat.atk_per_level` + flat `atk` from gear and traits. Unarmed uses `combat.unarmed`.
- **Spell ATK** = the action's `power` + Σ floor(stat × action `scaling`) + the same `attack_scaling` + level bonus + `magic` from gear and traits.
- **DEF** = `combat.base_defense` + Σ floor(stat × `combat.defense_scaling`) + `def` from gear and traits.
- **Damage** = ATK² ÷ (ATK + DEF), at least `combat.min_damage`. Equal ATK and DEF deal half of ATK; heavy armor shrinks hits but never stops them.

Every attack throws a d20, and **both your ATK and DEF are multiplied** by `combat.roll_multipliers[roll]` for that round (20 entries, one per face). The defaults:

| Roll | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16 | 17 | 18 | 19 | 20 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| × | 0.5 | 0.6 | 0.68 | 0.75 | 0.8 | 0.85 | 0.9 | 0.94 | 0.97 | 1 | 1.03 | 1.06 | 1.1 | 1.14 | 1.18 | 1.23 | 1.28 | 1.34 | 1.42 | win |

- **1** halves your stats for the round.
- **20** (`perfect_roll`) wins the fight on the spot, with full rewards.
- The enemies' turn uses your multiplied DEF.
- Healing, items, and fleeing throw no die (×1).

### Enemies (`data/enemies.json`)

```json
{ "id": "goblin", "name": "Goblin", "description": "...", "hp": "2d10+25", "atk": 34, "def": 8,
  "attack_name": "stabs", "xp": 15, "gold": "1d4",
  "loot": [{ "item": "goblin_trinket", "chance": 0.4 }] }
```

HP is rolled when the fight starts and must always be at least 1. Loot is the main way to earn money: sell it at shops.

### Actions (`data/actions.json`)

| `kind` | Keys | Notes |
|---|---|---|
| `attack` | `"stat": "weapon"` (+ optional `power` bonus), **or** `power` + `scaling` for a spell | Spells use the spell ATK formula. |
| `auto` | `power`, `scaling` | Ignores enemy DEF; the roll still multiplies it. |
| `heal` | `heal` (dice), optional `scaling` (added to the heal) | No die thrown. Can't be used at full HP. |

All kinds take `mana_cost`, `uses_per_combat` (0 or missing = unlimited), `area` (`true` = hits every enemy), and `description`. Every class needs at least one free, unlimited attack.

### Statuses (`data/statuses.json`)

```json
{ "id": "bleed", "name": "Bleed", "kind": "debuff", "duration": 3, "max_level": 3,
  "description": "Loses 4% of max HP per level each round.", "dot_pct": 0.04 }
```

| Key | Effect (× level) |
|---|---|
| `dot_pct` / `heal_pct` | Lose or regain this fraction of max HP each round. |
| `atk_pct` / `def_pct` | Multiply ATK or DEF, e.g. `-0.15` = −15% per level. |
| `skip_turn` | Stunned: loses the next action. |
| `consume_on_attack`, `guaranteed_crit` | Stealth-style: the next attack crits, then the status ends. |
| `passives` | Any passive block (dodge, counter, status_resist...), multiplied by level. |

Re-applying a status keeps the higher level and the longer duration. Debuffs are blocked by `immune` and resisted with a `status_resist` chance. The UI shows levels as Bleed II, Bleed III.

### Passives

`"passives"` can appear on items (counted while equipped; only the **main-hand** weapon sets your element), races, traits, enemies, companions, and statuses:

| Key | Meaning |
|---|---|
| `crit` / `crit_mult` | Crit chance; extra crit multiplier on top of `combat.crit_mult` (1.5). |
| `dodge` | Chance to avoid an incoming attack completely. |
| `counter` | Counter level: `combat.counter.chance_per_level` × level to strike back when hit, at `base_power + power_per_level × level` of ATK. |
| `status_resist` | Chance to shrug off each debuff. |
| `resist` | `{element: fraction}`. Positive cuts damage, negative is a weakness, 1.0 is immune. |
| `immune` | Status ids that never land. |
| `on_hit` | `[{status, level, chance}]` applied to whatever you hit. |
| `element` | Damage element: physical, fire, frost, lightning, holy, arcane, poison, or true (ignores resistances). |

Stats add passives per point above 10 (`rules.stat_passives`: DEX gives crit and dodge, WIS gives status resist). `rules.passive_caps` caps the totals.

**Actions** can add `element` and `applies: [{status, level, chance, target: "enemy"|"self"}]`. `kind: "buff"` actions only apply statuses to yourself (no die).

**Enemies** can add `element`, `passives`, `specials: [{name, chance, atk_mult, applies}]` (a stronger attack used by chance), and `phases: [{hp_below: 0.5, text, applies}]` (once each, when HP drops below that fraction; boss enrage, regeneration, and so on). Tag them in `tags` (undead, construct, aquatic...) for your own reference. The engine uses `passives`, not tags.

### Overtime

From `combat.overtime.start_round`, both sides' ATK and DEF are multiplied by `1 + per_round × (rounds since it started + 1)`, so long fights end quickly.

### Companions (`data/companions.json`)

```json
{ "id": "sellsword", "name": "Garrick", "description": "...", "hp": 120, "atk": 34, "def": 22, "passives": { "counter": 1 } }
```

- **Joining and leaving:** effects `"add_companion": "sellsword"` (replaces any current companion) and `"remove_companion": true`. Requirement `"companion": "any" | "none" | "<id>"`.
- **Stats:** scale with the player's level (`companion_scaling.per_level`).
- **In fights:** after your action, the companion hits the weakest enemy with no die. Enemies sometimes target them instead (`companion_target_chance`).
- **Recovery:** if knocked out, they come round at 25% HP after the fight. They heal `companion_regen_pct` per turn, and fully on `full_heal`.

### Races (`data/races.json`)

`stats` (bonuses), `bonus_points` (extra starting skill points), `passives`, `traits`. Every character also starts with `leveling.starting_points`.

### Difficulty

`rules.difficulties.<id>`: `enemy_hp`, `enemy_atk`, `gold`, and `xp` multipliers. It's chosen on the start screen and saved with the run.

### Journal (`data/journal.json`)

`{ "id", "title", "text", "flag", "done_flag" }`. An entry appears when `flag` is set and shows as completed when `done_flag` is set.

### Questline "staircases"

Chain events with `chain_only` and `next`. Each step can be a check, a fight (with `victory.next`), a rest stop, or a shop. Use flags so the player can come back to an unfinished quest (see `data/events/quests.json`: the Deepvein Mine, the Flooded Temple, the Ashen Citadel). Give the questline's entry event `levels`, and put a rest stop before the boss.

## Equipment

There are seven slots: **Main hand, Off hand, Torso, Legs, Accessory ×2, Trinket**. An item's `slot` decides where it goes:

| `slot` | Goes in |
|---|---|
| `hand` | The free hand (main first). Weapons, shields, wands. |
| `two_hands` | Main hand, and it frees the off hand. Bows, claymores, staves. |
| `torso`, `legs`, `trinket` | That slot. |
| `accessory` | Either accessory slot. |

```json
{ "id": "claymore", "name": "Claymore", "value": 70, "tags": ["weapon"], "slot": "two_hands",
  "power": 38, "scaling": { "STR": 1.4 }, "requires": { "STR": 16 } }
```

- **Weapons** have `power` (base ATK) and `scaling` (stat → multiplier on the stat score). Only the main-hand weapon attacks; an off-hand weapon adds nothing, but shields add `def`.
- **`requires`** sets the minimum stats to equip. The Equip button shows "Need STR 16" until you have it. The validator checks that each class meets the requirements of its own starting gear.
- Conventions: daggers, rapiers, and bows scale with DEX; swords, axes, claymores, and maces with STR; holy weapons (tag `holy`) with FAI.
- `atk`, `def`, and `magic` count only while equipped. So do `check_bonus`, `advantage`, and `disadvantage` on equippable items; on non-equippable items (lockpicks) they work from the bag.
- Starting items with a slot are equipped automatically. Equipment can't be changed mid-fight.

## Shops

An outcome with `"shop": "<shop id>"` opens that shop after Continue. Leaving the shop goes to the outcome's `next`, if it has one, or else a random event. A shop can't be combined with `combat` in the same outcome.

```json
{ "id": "goblin_miners", "name": "Goblin Miners' Trade", "greeting": "\"Shinies!\"",
  "buy_multiplier": 0.8, "sell_multiplier": 0.8, "buys": ["ore", "gem", "junk"],
  "stock": ["goblin_brew", { "item": "chain_greaves", "count": 1 }] }
```

| Key | Meaning |
|---|---|
| `stock` | Item ids (unlimited), or `{ "item", "count" }` for limited stock per visit. |
| `buy_multiplier` | Price the player pays = item `value` × this, rounded up. |
| `sell_multiplier` | Price the shop pays = item `value` × this, rounded down. |
| `buys` | Item `tags` the shop accepts (`["all"]` = anything). Specialist shops pay more for their tags. |
| `music` | Optional track id (default `rules.music.shop`). |

Only bag items can be sold; equipped gear has to be unequipped first. Every item should have a `value` and `tags`.

## Items and traits

```json
{ "id": "lockpicks", "name": "Lockpicks", "description": "...", "value": 8, "tags": ["tool"],
  "check_bonus": { "DEX": 1 }, "advantage": [], "disadvantage": [] }
{ "id": "healing_potion", "name": "Healing Potion", "value": 10, "tags": ["potion"], "consumable": true, "use": { "hp": "2d4+2" } }
```

`check_bonus`, `advantage`, and `disadvantage` apply to every check with that stat (each item kind counts once). See [Equipment](#equipment) for when they're active.
`icon` (optional) is a `res://` path to the item's icon; without it the game looks for `assets/items/<id>.png`, then `assets/<id>.png`.
Items with `use` get a "Use" button in the Inventory tab, and in fights, where using one takes your turn. `use` takes the same keys as `effects`. `consumable` defaults to true.
Traits take the same bonus keys as items.

## Classes

```json
{ "id": "fighter", "name": "Fighter", "description": "...", "hit_die": 10,
  "stat_priority": ["STR", "CON", "DEX", "WIS", "CHA", "INT"],
  "proficiencies": ["STR", "CON"],
  "starting_gold": 10, "starting_items": ["short_sword"], "starting_traits": ["battle_hardened"] }
```

`rules.standard_array` is assigned in `stat_priority` order. HP is the full hit die + CON at level 1, then the average hit die + CON for each later level (at least 1 per level).

## Checking balance

`godot --headless --path . -s tools/simulate.gd -- 2000` plays 2000 runs: event choices are random, while fights and shops use sensible play (heal below half HP, otherwise the best expected damage on the weakest enemy; sell loot, keep 3 potions, equip upgrades). It reports:
- per class: average run length, average level, and how runs end
- per enemy group: win and death rates, average rounds, and HP lost
- the most common places to die, and shop activity
- how often each event appears, and events and choices that never come up
- any broken invariant

## Art and sound hooks

Art and audio are found by file name; see `docs/art-and-sound-list.md` for the full list of folders, ids and cue names. Data only chooses *which* track plays:

- `rules.locations`: `{ "<location id>": { "name", "music" } }`. Every event's `location` must be listed here.
- `rules.music`: track ids for `title`, `event` (default), `shop`, `combat`, `boss` (any enemy tagged `boss`), and `end`.
- Sound cues come from code (`RunController.CUES` for game moments, `Audio.UI_CUES` for UI), not data.
