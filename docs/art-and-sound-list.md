# Art & Sound List

Everything the game currently shows or does that could use art or audio, generated from `data/`. Paths are suggestions under `res://assets/`.

**How it hooks in: just drop files in.** The game looks for files by name and uses them as soon as they exist. Missing files are skipped silently, so you can add art and sound one piece at a time. You don't need to touch any code or data.

- Images: `.png` (or `.webp` / `.jpg`). Sounds: `.ogg` (or `.wav` / `.mp3`). Godot imports new files when the editor is open; run the game from the editor (or run `godot --headless --path . --import` once) after adding files.
- Quick reference: where each kind of file goes.

| Folder | File name | Shown |
|---|---|---|
| `assets/locations/` | `<location id>.png` (12, see section 1) | Event art box, for every event in that location |
| `assets/events/` | `<event id>.png` | Event art box, overrides the location image for that one event |
| `assets/enemies/` | `<enemy id>.png` | Above the enemy's card in combat (greyed out when defeated) |
| `assets/items/` | `<item id>.png` | Inventory bag, equipped slots, shop rows |
| `assets/slots/` | `main_hand`, `off_hand`, `torso`, `legs`, `accessory_1`, `accessory_2`, `trinket` `.png` | Empty equipment slot silhouettes |
| `assets/statuses/` | `<status id>.png` | Next to status names in combat |
| `assets/portraits/` | `<class id>.png`, or `<class id>_<race id>.png` for combined art | Start screen and the Character tab |
| `assets/races/` | `<race id>.png` | Start screen, next to the class portrait (skipped when a combined portrait exists) |
| `assets/companions/` | `<companion id>.png` | Character tab, above the companion's stats |
| `assets/shops/` | `<shop id>.png` | Top of the shop screen |
| `assets/ui/` | `logo.png`, `background.png` | Start screen title, and behind everything |
| `assets/sfx/` | `<cue>.ogg`, or `<cue>_1.ogg`, `<cue>_2.ogg`... for random variations | See section 8 for every cue name |
| `assets/music/` | `<track>.ogg` (looped automatically) | See section 9 for every track name |

- An event can still point at any file with `"image": "res://..."`, and can pick a different track with `"music": "<track>"`.
- Not hooked up yet: d20 face animation, panel frames, button skins, bar textures, legendary trait icons and the cursor. These need a theme pass. Tell me when the first ones are ready and I'll wire them in.

**Priority legend:** ★★★ seen constantly · ★★ seen often · ★ rare or late-game

## Summary

| Category | Count |
|---|---|
| Event illustrations | 81 events (12 shared location images cover them all, see below) |
| Enemy portraits | 26 |
| Item icons | 66 |
| Status effect icons | 14 |
| Class portraits | 4 |
| Race portraits | 5 |
| Companion portraits | 4 |
| Legendary trait icons | 9 |
| Shop keeper / storefront | 7 |
| UI art | ~12 pieces |
| Sound effects | ~45 |
| Music tracks | ~10 |

## 1. Event illustrations

**Size:** 1200 × 300 px (4:1). Keep the subject centred, because the sides crop on narrow windows. **Path:** `assets/locations/<location>.png` for shared images, `assets/events/<event_id>.png` for unique ones. Each event's location is its `"location"` key in `data/events/*.json`.

### Shared location images (do these first)

Many events take place in the same kind of location. One image per location covers most events, and you can add unique art later.

| Location image (file) | Used by |
|---|---|
| **Forest road (day)**<br>`locations/forest_road.png` | `quiet_road`, `road_begins`, `stuck_cart`, `wandering_minstrel`, `lost_child`, `goblin_toll`, `goblin_fight`, `bandit_ambush`, `rival_adventurer`, `noble_carriage`, `pilgrim_acolyte`, `dice_stranger` |
| **Deep forest / glade**<br>`locations/deep_forest.png` | `herb_meadow`, `moonlit_glade`, `fairy_ring`, `mossy_hut`, `spider_woods`, `stray_wolf`, `wounded_ranger`, `wayside_shrine`, `fallen_knight` |
| **Night camp**<br>`locations/night_camp.png` | `wolf_pack`, `mercenary_camp` |
| **River / bridge**<br>`locations/river.png` | `river_crossing`, `troll_bridge`, `border_guards` |
| **Town (Millbrook)**<br>`locations/town.png` | `town_millbrook`, `roadside_inn`, `highland_inn`, `caravan`, `traveling_merchant`, `hunter_lodge` |
| **Ruins**<br>`locations/ruins.png` | `bandit_hideout`, `treasure_chest`, `suspicious_chest`, `old_well`, `statue_garden`, `hidden_ruins`, `pit_trap` |
| **Mine / cave**<br>`locations/mine.png` | `goblin_mine`, `abandoned_mine`, `mine_rumor`, `mine_entrance`, `mine_tunnels`, `mine_crawlers`, `mine_chest`, `mine_alarm`, `mine_alarm_quiet`, `mine_boss`, `mine_reward` |
| **Crypt / graveyard**<br>`locations/crypt.png` | `crypt_entrance`, `crypt_riddle`, `ghoul_graveyard` |
| **All-Knower dungeon**<br>`locations/trial_dungeon.png` | `trial_gate`, `trial_spring`, `trial_golem`, `trial_rest`, `trial_warden`, `allknower_chamber` |
| **Flooded temple / coast**<br>`locations/flooded_temple.png` | `temple_rumor`, `flooded_temple`, `temple_halls`, `temple_shrine`, `temple_deeps`, `temple_priestess`, `shipwreck` |
| **Wild highlands**<br>`locations/highlands.png` | `orc_warband`, `wyvern_nest`, `veterans_duel`, `wandering_sage`, `settle_down` |
| **Ashen lands / citadel**<br>`locations/ashen_lands.png` | `citadel_signal`, `citadel_return`, `citadel_gate`, `citadel_halls`, `citadel_rest`, `citadel_roost`, `ash_storm`, `ancient_battlefield`, `dragon_tracks`, `elite_ambush` |

### Unique scene art (worth a custom image)

| ★ | Event | Title | Levels | Scene |
|---|---|---|---|---|
| ★ | `crypt_riddle` | The Speaking Skull | chain | In the central chamber, a skull on a pedestal turns toward you. "Answer, and take the treasure. Fail, and join me." |
| ★★ | `hidden_ruins` | The Hidden Stair | 8+ | Behind a curtain of ivy you find a stair cut into the hillside, spiraling down into the dark. Above the doorway, an eye is carved into the s… |
| ★★ | `trial_warden` | The Warden | chain | The final chamber. An armored giant rises from a throne of bones, an eye carved into its helm. It does not speak. It raises its blade. |
| ★★ | `allknower_chamber` | The All-Knower | chain | A figure of a thousand eyes floats in a sphere of light. Every eye turns toward you. "Ask, and I shall teach. My lessons are not free: seven… |
| ★★ | `mine_boss` | The Cave Troll | chain | A cave troll squats among the cages, gnawing a pick handle. The miners whimper. It stands, and it keeps standing, up and up. |
| ★★ | `temple_priestess` | The Tide Priestess | chain | On a throne of coral sits a woman robed in kelp and pearl. "The sea takes all, little {class}. Even you." |
| ★★ | `citadel_roost` | The Drake's Roost | chain | At the top of the keep, on a hoard of melted gold, the Cinder Drake lifts its head. Its eyes are furnaces. |
| ★★★ | `road_begins` | The Road Begins | chain | {name} the {class} stands at the edge of the village with everything they own on their back. The road splits: one way into the old forest, t… |
| ★★ | `settle_down` | A Place to Stay | 5+ | A quiet village needs a new guard captain. The pay is fair and the beds are soft. They'd like it to be you. |
| ★★★ | `town_millbrook` | Millbrook | 1+ | The market town of Millbrook bustles around its well. Merchants shout, a temple bell rings, and a notice board flutters by the gate. |
| ★★ | `mossy_hut` | The Mossy Emporium | 3+ | Deep in the forest stands a hut grown from a living tree. A painted sign reads: MAGICKS, CURIOS, NO REFUNDS. |
| ★ | `fairy_ring` | Fairy Ring | 2–12 | A perfect ring of red mushrooms. Tiny lights dance above it, and faint music plays. |

<details><summary>Full event list (all 81)</summary>

| File | Event | Title | Levels |
|---|---|---|---|
| companions | `mercenary_camp` | The Sellsword's Fire | 3–15 |
| companions | `wounded_ranger` | A Wounded Ranger | 2–10 |
| companions | `stray_wolf` | A Grey Wolf | 1–10 |
| companions | `pilgrim_acolyte` | A Pilgrim Acolyte | 2–14 |
| crypt | `crypt_entrance` | The Hill Crypt | 2–10 |
| crypt | `crypt_riddle` | The Speaking Skull | chain |
| dungeon | `hidden_ruins` | The Hidden Stair | 8+ |
| dungeon | `trial_gate` | The Voice Below | chain |
| dungeon | `trial_spring` | The Silver Spring | chain |
| dungeon | `trial_golem` | The Stone Guardian | chain |
| dungeon | `trial_rest` | A Moment's Breath | chain |
| dungeon | `trial_warden` | The Warden | chain |
| dungeon | `allknower_chamber` | The All-Knower | chain |
| frontier | `orc_warband` | Orc Warband | 6–14 |
| frontier | `troll_bridge` | Troll Bridge | 7–15 |
| frontier | `ghoul_graveyard` | The Restless Graveyard | 8–16 |
| frontier | `wyvern_nest` | Wyvern Nest | 9–17 |
| frontier | `statue_garden` | The Statue Garden | 8–16 |
| frontier | `shipwreck` | The Shipwreck | 6–14 |
| frontier | `caravan` | A Merchant Caravan | 5+ |
| frontier | `wandering_sage` | The Wandering Sage | 5–20 |
| frontier | `ash_storm` | Ash Storm | 13–20 |
| frontier | `ancient_battlefield` | The Ancient Battlefield | 12–20 |
| frontier | `elite_ambush` | Hired Killers | 12–20 |
| frontier | `dragon_tracks` | Scorched Earth | 14–20 |
| frontier | `highland_inn` | The Highland Inn | 8+ |
| frontier | `veterans_duel` | A Veteran's Challenge | 6–18 |
| quests | `mine_rumor` | Missing Miners | 2–6 |
| quests | `mine_entrance` | The Deepvein Mine | chain |
| quests | `mine_tunnels` | Glittering Tunnels | chain |
| quests | `mine_crawlers` | The Nest | chain |
| quests | `mine_chest` | The Foreman's Strongbox | chain |
| quests | `mine_alarm` | The Alarm | chain |
| quests | `mine_alarm_quiet` | Footsteps | chain |
| quests | `mine_boss` | The Cave Troll | chain |
| quests | `mine_reward` | Back to the Light | chain |
| quests | `temple_rumor` | The Risen Temple | 7–12 |
| quests | `flooded_temple` | The Flooded Temple | 7–14 |
| quests | `temple_halls` | Drowned Halls | chain |
| quests | `temple_shrine` | The Tide Shrine | chain |
| quests | `temple_deeps` | The Deeps | chain |
| quests | `temple_priestess` | The Tide Priestess | chain |
| quests | `citadel_signal` | Smoke on the Horizon | 13–20 |
| quests | `citadel_return` | The Ashen Citadel | 13–20 |
| quests | `citadel_gate` | The Burning Gate | chain |
| quests | `citadel_halls` | Halls of Cinder | chain |
| quests | `citadel_rest` | The Cool Cistern | chain |
| quests | `citadel_roost` | The Drake's Roost | chain |
| road | `road_begins` | The Road Begins | chain |
| road | `quiet_road` | A Quiet Stretch | any |
| road | `goblin_toll` | The Toll Bridge | 1–6 |
| road | `goblin_fight` | Goblins Attack | chain |
| road | `pit_trap` | Loose Earth | 1–8 |
| road | `river_crossing` | Swollen River | 1–10 |
| road | `traveling_merchant` | A Traveling Merchant | 1+ |
| road | `roadside_inn` | The Crooked Lantern | 1+ |
| road | `wayside_shrine` | Wayside Shrine | 1–10 |
| road | `wolf_pack` | Eyes in the Dark | 1–8 |
| road | `lost_child` | A Crying Child | 1–8 |
| road | `settle_down` | A Place to Stay | 5+ |
| road | `bandit_ambush` | Ambush! | any |
| towns | `town_millbrook` | Millbrook | 1+ |
| towns | `bandit_hideout` | Grin's Hideout | 3–12 |
| towns | `dice_stranger` | A Game of Bones | 1+ |
| towns | `noble_carriage` | A Noble's Carriage | 2–14 |
| towns | `border_guards` | Border Guards | 2–12 |
| towns | `rival_adventurer` | A Rival Appears | 2–10 |
| wilds | `mossy_hut` | The Mossy Emporium | 3+ |
| wilds | `goblin_mine` | The Goblin Mine | 2–9 |
| wilds | `abandoned_mine` | Abandoned Mine | 1–6 |
| wilds | `herb_meadow` | Herb Meadow | 1–10 |
| wilds | `moonlit_glade` | Moonlit Glade | 2–16 |
| wilds | `fairy_ring` | Fairy Ring | 2–12 |
| wilds | `fallen_knight` | The Fallen Knight | 3–12 |
| wilds | `treasure_chest` | A Chest in the Ruins | 1–10 |
| wilds | `suspicious_chest` | A Suspicious Chest | 3–14 |
| wilds | `spider_woods` | Webbed Woods | 2–9 |
| wilds | `hunter_lodge` | Hunter's Lodge | 1+ |
| wilds | `wandering_minstrel` | The Wandering Minstrel | 1+ |
| wilds | `stuck_cart` | A Stuck Cart | 1–10 |
| wilds | `old_well` | The Old Well | 1–12 |

</details>

## 2. Enemy portraits

**Size:** 256 × 256 px, bust or full body on a transparent or dark background. They'd sit on the enemy cards in combat. **Path:** `assets/enemies/<id>.png`

| ★ | Enemy | Look | Element / notes |
|---|---|---|---|
| ★★★ | Goblin (`goblin`) | Small, mean, and armed with a rusty knife. |  |
| ★★★ | Wolf (`wolf`) | Lean, grey, and very hungry. |  |
| ★★★ | Giant Spider (`giant_spider`) | Eight legs, too many eyes. |  |
| ★★★ | Bandit (`bandit`) | A desperate cutthroat with a notched blade. |  |
| ★★ | Skeleton (`skeleton`) | Old bones held together by older magic. | resists physical, weak holy |
| ★★ | Mimic (`mimic`) | The chest has teeth. | resists physical |
| ★★ | Bandit Leader (`bandit_leader`) | Scarred, smiling, and wearing someone else's armor. | **boss** |
| ★★ | Shadow Wraith (`shadow_wraith`) | A tatter of darkness with burning eyes. | resists physical, weak holy, resists frost |
| ★★ | Stone Golem (`stone_golem`) | A walking wall of carved granite. | resists physical, weak arcane, weak lightning, resists fire |
| ★ | The Warden (`the_warden`) | An armored giant with an eye carved into its helm. The All-Knower's last guardian. | **boss** |
| ★★ | Brannoc the Bold (`rival`) | A rival adventurer with more confidence than sense. |  |
| ★★ | Mine Crawler (`mine_crawler`) | A pale, many-legged thing from the deep tunnels. |  |
| ★★ | Goblin Foreman (`goblin_foreman`) | A goblin in a dented helmet, shouting orders. |  |
| ★★ | Cave Troll (`cave_troll`) | A hulking troll whose wounds close as you watch. | **boss**, weak fire |
| ★★ | Orc Raider (`orc_raider`) | A tusked raider with a jagged cleaver. |  |
| ★★ | River Troll (`troll`) | Huge, stupid, and very hard to kill. | **boss**, weak fire |
| ★★ | Ghoul (`ghoul`) | Grave-hungry. Its claws numb the flesh. | weak holy, resists physical |
| ★★ | Wyvern (`wyvern`) | A winged drake with a venomous tail. | weak frost |
| ★★ | Living Statue (`living_statue`) | A sentinel of carved marble. | resists physical, weak arcane, weak lightning |
| ★★ | Drowned Cultist (`drowned_cultist`) | Waterlogged, eyes glowing sea-green. | weak lightning, resists fire, resists frost |
| ★★ | Deep Eel (`deep_eel`) | Long as a boat, with a mouth full of needles. | weak lightning, resists fire |
| ★ | The Tide Priestess (`tide_priestess`) | Robed in kelp and pearl, she commands the drowned. | **boss**, weak lightning, resists fire, resists frost |
| ★ | Ash Knight (`ash_knight`) | Armor full of embers where a man should be. | resists fire, resists physical, weak frost, weak holy |
| ★ | Cinder Imp (`cinder_imp`) | A cackling coal with wings. | fire, resists fire, weak frost |
| ★ | Elite Mercenary (`elite_mercenary`) | Expensive, disciplined, and paid to kill you. |  |
| ★ | The Cinder Drake (`cinder_drake`) | A dragon of smoke and slag, nesting in the citadel's heart. | **boss**, fire, resists fire, weak frost, resists physical |

## 3. Item icons

**Size:** 64 × 64 px (draw at 128 for crispness). Transparent background. **Path:** `assets/items/<id>.png`

### Weapons (23)

| Item | Description |
|---|---|
| Dagger (`dagger`) | Quick and light. Scales with DEX. |
| Short Sword (`short_sword`) | A balanced blade for quick hands. |
| Elven Rapier (`elven_rapier`) | Impossibly light and wickedly fast. |
| Shortbow (`shortbow`) | A hunter's bow. Scales with DEX. |
| Longbow (`longbow`) | Tall yew bow that hits like a hammer at range. |
| Rusty Sword (`rusty_sword`) | Pitted, but it still has an edge. |
| Goblin Pick (`goblin_pick`) | A mining pick that doubles as a weapon. |
| Mace (`mace`) | A flanged iron head on a stout haft. |
| Longsword (`longsword`) | A knight's blade. |
| Battle Axe (`battle_axe`) | A heavy, bearded axe for one strong arm. |
| Greataxe (`greataxe`) | A huge, two-handed axe. |
| Claymore (`claymore`) | A massive two-handed sword. Only the strongest can swing it. |
| Blessed Mace (`blessed_mace`) · holy | A temple mace etched with prayers. Scales with Faith. |
| Sunblade (`sunblade`) · holy | A sword that glows with holy light. |
| Quarterstaff (`quarterstaff`) | Six feet of seasoned oak. Channels a little magic. |
| Oak Wand (`oak_wand`) | A wand of living oak. Off-hand focus for spells. |
| Venom Dagger (`venom_dagger`) | A dagger with a hollow, poison-filled blade. |
| Frost Brand (`frost_brand`) · frost | A sword rimed with ice that never melts. |
| Thunder Hammer (`thunder_hammer`) · lightning | Every blow rings like a storm. |
| Stormcaller Spear (`stormcaller_spear`) · lightning | Taken from the Tide Priestess. Sea creatures dread its crackle. |
| Ember Staff (`ember_staff`) · fire | A staff crowned with a coal that never cools. |
| Storm Staff (`storm_staff`) · lightning | Lightning crawls along its length. |
| Dragonbone Bow (`dragonbone_bow`) · fire | Strung with drake sinew. Arrows fly true and burn. |

### Armor & shields (11)

| Item | Description |
|---|---|
| Shield (`shield`) | Wood and iron. |
| Leather Armor (`leather_armor`) | Boiled leather. |
| Chain Shirt (`chain_shirt`) | Riveted rings under your tunic. Blocks 10–15% of physical damage, but hampers spellcasting. |
| Breastplate (`breastplate`) | Polished steel. Heavy, and worth it. Blocks 10–15% of physical damage, but hampers spellcasting. |
| Mage Robes (`mage_robes`) | Embroidered with faint warding runes. |
| Priest's Vestments (`priest_vestments`) | White and gold, stitched with prayers. |
| Leather Leggings (`leather_leggings`) | Sturdy riding leathers. |
| Chain Greaves (`chain_greaves`) | Mail for the legs. |
| Plate Armor (`plate_armor`) | Full plate. Shrugs off blades, smothers magic. |
| Dragonscale Mail (`dragonscale_mail`) | Scales from the Cinder Drake. Light, and nearly fireproof. |
| Tower Shield (`tower_shield`) | A wall you can carry. |

### Accessories & trinkets (12)

| Item | Description |
|---|---|
| Silver Charm (`silver_charm`) | Strangers seem to trust whoever wears it. Advantage on CHA checks. |
| Ring of Protection (`ring_of_protection`) | A plain band that hums faintly. |
| Ring of Might (`ring_of_might`) | Your grip tightens when you wear it. |
| Prayer Beads (`prayer_beads`) | Worn smooth by a thousand prayers. |
| Copper Ring (`copper_ring`) | Cheap, but it catches the light. |
| Holy Symbol (`holy_symbol`) | A worn sun-disc on a leather cord. +1 FAI checks. |
| Spellbook (`spellbook`) | Dense notes in a cramped hand. +1 INT checks. |
| Fairy Bell (`fairy_bell`) | A tiny silver bell that rings by itself. Advantage on WIS checks. |
| Lucky Rabbit's Foot (`lucky_foot`) | It didn't work out for the rabbit. +1 DEX checks. |
| Ring of Storms (`ring_of_storms`) | Crackles when you make a fist. |
| Amulet of Warding (`amulet_of_warding`) | Wards off curses and venoms. |
| Berserker's Torc (`berserker_torc`) | A heavy iron neck-ring. Hits harder, crits harder. |

### Potions & tools (7)

| Item | Description |
|---|---|
| Rope (`rope`) | Fifty feet of hemp rope. |
| Lockpicks (`lockpicks`) | A roll of thin steel picks. +1 DEX checks. |
| Healing Potion (`healing_potion`) | Red, bitter, and very welcome. |
| Greater Healing Potion (`greater_healing_potion`) | Glows faintly. |
| Goblin Mushroom Brew (`goblin_brew`) | Smells awful. Works anyway. |
| Mana Draught (`mana_draught`) | Blue, fizzy, and faintly humming. |
| Antidote (`antidote`) | Bitter herbs in vinegar. Restores 30 HP. |

### Loot (sell) (13)

| Item | Description |
|---|---|
| Wolf Pelt (`wolf_pelt`) | Thick grey fur. Tanners pay well. |
| Spider Silk (`spider_silk`) | Strong as wire, light as air. |
| Wild Herbs (`herbs`) | Medicinal leaves and roots. |
| Moonpetal (`moonpetal`) | A flower that only opens at night. Prized by alchemists. |
| Copper Ore (`copper_ore`) | A lump of green-streaked rock. |
| Silver Ore (`silver_ore`) | Glittering veins in grey stone. |
| Gemstone (`gemstone`) | A rough red stone, uncut. |
| Old Coin (`old_coin`) | Stamped with a king nobody remembers. |
| Goblin Trinket (`goblin_trinket`) | Bones and beads on a string. Goblins love these. |
| Bone Relic (`bone_relic`) | A saint's knucklebone in a silver case. Temples pay well. |
| Troll Tooth (`troll_tooth`) | Alchemists pay well for it. |
| Black Pearl (`pearl`) | From the flooded temple's deeps. |
| Drake Scale (`drake_scale`) | Still warm. |

## 4. Status effect icons

**Size:** 32 × 32 px (draw at 64). They'd appear next to names in combat. Buffs could use a green frame and debuffs a red one. **Path:** `assets/statuses/<id>.png`

| Status | Type | Effect |
|---|---|---|
| Bleed (`bleed`) | debuff | Loses 4% of max HP per level each round. |
| Poison (`poison`) | debuff | Loses 3% of max HP per level each round. |
| Burn (`burn`) | debuff | Loses 6% of max HP per level each round. |
| Shock (`shock`) | debuff | Stunned: loses the next action. |
| Stun (`stun`) | debuff | Stunned: loses the next action. |
| Chill (`chill`) | debuff | ATK −10% and dodge −5% per level. |
| Weaken (`weaken`) | debuff | ATK −15% per level. |
| Sunder (`sunder`) | debuff | DEF −15% per level. |
| Rage (`rage`) | buff | ATK +15% per level. |
| Fortify (`fortify`) | buff | DEF +20% per level. |
| Bless (`bless`) | buff | ATK and DEF +10% per level, +10% status resist per level. |
| Regeneration (`regen`) | buff | Recovers 5% of max HP per level each round. |
| Stealth (`stealth`) | buff | Next attack is a guaranteed crit; +30% dodge until you attack. |
| Riposte (`riposte`) | buff | Counter +1 level per level. |

**Element icons (8)**, for damage types, at the same size: physical, fire, frost, lightning, holy, arcane, poison, true.

## 5. Characters

**Size:** 384 × 512 px portrait. Used on the start screen and the Character tab. **Paths:** classes `assets/portraits/<class>.png` (`fighter`, `rogue`, `wizard`, `cleric`), optional combined `assets/portraits/<class>_<race>.png`, races `assets/races/<race>.png` (`human`, `elf`, `dwarf`, `orc`, `halfling`), companions `assets/companions/<id>.png`, shopkeepers `assets/shops/<shop id>.png`.

### Classes (★★★)

| Class | Description |
|---|---|
| Fighter | Hard to kill and harder to argue with. Best with Strength and Endurance; skills cost mana. |
| Rogue | Quick hands, quicker tongue. Daggers and bows scale with Dexterity. |
| Wizard | Fragile but deadly. Spells scale with Intelligence and burn Mind-powered mana. |
| Cleric | A servant of the old gods. Holy weapons and prayers scale with Faith. |

### Races (★★★)

| Race | Description |
|---|---|
| Human | Adaptable and ambitious. +1 to every stat, 2 extra skill points, 5% status resist. |
| Elf | Graceful and keen-eyed. DEX +2, INT +1, END −1. +5% dodge, +3% crit, resists arcane 10%. |
| Dwarf | Stout as stone. END +2, STR +1, DEX −1. Resists physical 5% and fire 10%; immune to poison. |
| Orc | Fierce and relentless. STR +2, END +1, INT −1, CHA −1. Crits hit 25% harder; 10% chance to cause Bleed. |
| Halfling | Small, quick, and lucky. DEX +2, CHA +1, STR −1. +8% dodge, 10% status resist. |

*Optional:* class × race combinations (4 × 5 = 20 portraits) instead of separate class and race art.

### Companions (★★)

| Companion | Description |
|---|---|
| Garrick the Sellsword | A scarred veteran who fights for coin and stays for the company. Counters attacks. |
| Lira the Ranger | A sharp-eyed archer you rescued. Her arrows crit often. |
| Ash, the Grey Wolf | A wolf that decided you were pack. Its bites cause Bleed. |
| Brother Edrin | A wandering acolyte whose blows carry holy fire. |

### NPCs and shopkeepers (★★)

| Who | Where |
|---|---|
| Millbrook Market keeper | `millbrook_market`: Stalls of bread, steel, and gossip. "Fair prices, friend!" |
| Traveling Merchant keeper | `traveling_merchant`: "Potions! Rope! Trinkets! Everything a hero needs!" |
| The Mossy Emporium keeper | `mossy_emporium`: A hunched woman with moss in her hair peers at you. "Magic, dearie? Only buying magic, her |
| Goblin Miners' Trade keeper | `goblin_miners`: "Shinies! You got shinies? We pay good for ore and gems. Not good. But we pay." |
| Hunter's Lodge keeper | `hunter_lodge`: A grizzled hunter looks up from a half-skinned deer. "Pelts, herbs, silk. I'll take 'em. G |
| Temple of the Dawn keeper | `temple_relics`: A soft-spoken acolyte bows. "Relics and blessings, for those who walk in the light. We als |
| The Painted Caravan keeper | `caravan`: "Wares from six kingdoms, friend. Steel, silk, and stranger things." |
| The All-Knower | Thousand-eyed being in the hidden dungeon |
| Brannoc the Bold | Rival adventurer (also an enemy) |

## 6. Legendary trait icons (★)

**Size:** 64 × 64 px. Shown when the All-Knower grants one. **Path:** `assets/traits/<id>.png`

| Trait | Effect |
|---|---|
| Giant's Blood | Your muscles swell with ancient strength. ATK +10, STR checks +2. |
| Iron Skin | Blades skid off you like rain off stone. DEF +12. |
| Arcane Conduit | Magic flows through you unbidden. Magic +12, max mana +20. |
| Titan's Vigor | Your heart beats like a war drum. Max HP +80. |
| Fate-Touched | Luck bends toward you. Combat dice roll 1 higher (a 19 becomes a perfect 20). |
| Silver Tongue | Words come to you like old friends. Advantage and +2 on CHA checks. |
| Hawk Eye | Nothing escapes your notice. ATK +6, advantage on DEX checks. |
| Saint's Grace | A quiet light follows you. Magic +8, advantage on FAI checks. |
| Unbreakable | You simply refuse to fall. DEF +6, max HP +40. |

## 7. UI art

| ★ | Piece | Notes |
|---|---|---|
| ★★★ | Game logo / title | Replaces the "DnD Alike" text on the start screen. |
| ★★★ | d20 die face set (1–20) | Animate the combat roll; 20 and 1 deserve special frames. |
| ★★★ | Main background | Behind everything (currently flat dark grey). |
| ★★ | Panel / card frame (9-slice) | Sidebar, enemy cards, shop columns. |
| ★★ | Button set (normal / hover / pressed / disabled) | 9-slice. |
| ★★ | HP bar, mana bar, enemy HP bar | Fill and background textures. |
| ★★ | Tab headers | Character / Inventory / Journal. |
| ★★ | Equipment slot frames | 7 slots: main hand, off hand, torso, legs, accessory ×2, trinket. Empty-slot silhouettes are nice. |
| ★ | End screen / Hall of Heroes backdrop | Shown on death or retirement. |
| ★ | Help screen frame | F1 rules overlay. |
| ★ | Cursor | Optional. |
| ★ | App icon | Replaces `icon.svg` (128 × 128 and 256 × 256). |

## 8. Sound effects

**Format:** `.ogg` (or `.wav` for very short UI clicks). **Path:** `assets/sfx/<cue>.ogg`. For frequent sounds, add variations as `<cue>_1.ogg`, `<cue>_2.ogg`… (up to 6) and the game picks one at random. A single file gets a slight random pitch shift so it doesn't sound robotic. Several cues from one moment play a beat apart, in the order listed below.

### UI ★★★

| Cue file | When |
|---|---|
| `click` | Any button press |
| `hover` | Mouse over an enabled button (keep it very quiet, or leave it out) |
| `tab` | Character / Inventory / Journal tab switch |
| `open_panel` / `close_panel` | Help or Settings overlay |
| `equip` / `unequip` | Inventory slots |
| `use_item` | Drinking a potion or using an item |
| `spend_point` | Pressing + on a stat |
| `buy` / `sell` | Shop (coins) |
| `error` | A shop purchase or sale that was refused |

### Dice and checks ★★★

| Cue file | When |
|---|---|
| `dice_roll` | Every d20: event checks and combat attacks (variations recommended) |
| `check_success` / `check_failure` | Event check result; also a failed flee or parley |
| `perfect_20` | Natural 20 in combat (instant win) |
| `fumble` | Natural 1 in combat (stats halved) |

### Combat ★★★

| Cue file | When |
|---|---|
| `hit` | Your physical attack lands (variations recommended) |
| `crit` | One of your hits was critical (plays after `hit`) |
| `miss` | Every target dodged your attack |
| `player_hurt` | You lost HP this round (or from an event) |
| `enemy_death` | At least one enemy fell this round |
| `victory` | Fight won |
| `defeat` | Fight lost |
| `flee` | Escaped |
| `parley_success` | Talked them down |
| `player_death` | The run ends in death (plays on the final screen) |
| `retire` | The run ends any other way |

### Elements and spells ★★

| Cue file | When |
|---|---|
| `spell_fire`, `spell_frost`, `spell_lightning`, `spell_holy`, `spell_arcane`, `spell_poison`, `spell_true` | Your attack of that element lands (replaces `hit`) |
| `heal` | Healing action, or HP restored by an event |
| `buff` | Buff action (Shield Wall, Bless, Vanish...) |
| `debuff` | A new debuff lands on you (bleed, burn, stun...) |

### Progress ★★

| Cue file | When |
|---|---|
| `level_up` | Level gained |
| `trait_gained` | New trait (the All-Knower, events) |
| `quest_added` / `quest_completed` | Journal entry added / finished |
| `companion_joins` | A companion joins |
| `item_found` | An item lands in your bag (loot, rewards) |
| `coins_gain` | Gold gained |

### Boss moments ★

| Cue file | When |
|---|---|
| `boss_phase` | A boss changes phase (enrage, regeneration...) |
| `overtime` | The fight enters overtime (round 6) |

## 9. Music

Loopable `.ogg`, 1–3 minutes each. **Path:** `assets/music/<track>.ogg`. Tracks cross-fade. Which track plays where is data: `rules.locations` (per location), `rules.music` (screens and fights), and an optional `"music"` key on any event or shop.

| ★ | Track file | Plays during |
|---|---|---|
| ★★★ | `title` | Start screen |
| ★★★ | `road` | Forest road, deep forest, night camp, river, ruins, highlands |
| ★★★ | `battle` | Ordinary fights |
| ★★ | `town` | Town events and every shop |
| ★★ | `boss` | Fights with an enemy tagged `boss` (Tide Priestess, Cinder Drake, cave troll, the Warden) |
| ★★ | `dungeon` | Mine, crypt, the All-Knower's trial |
| ★ | `temple` | Flooded temple / coast |
| ★ | `ashen` | Ashen lands and the citadel |
| ★ | `mystic` | The All-Knower's chamber, the fairy ring, the Mossy Emporium |
| ★ | `end` | Death or retirement screen |

## Suggested order

1. **Placeholder-free core look:** logo, background, panel frame, buttons, HP/mana bars.
2. **d20 dice art + dice sounds**, since the roll is the heart of combat.
3. **Class and race portraits**, plus the 4 most common enemies (goblin, wolf, bandit, giant spider).
4. **Location images** (12 shared backgrounds cover all 81 events).
5. **Combat SFX + battle music**, then item icons (start with the starting gear of each class), then status icons.
6. Bosses, legendary traits, the remaining items and enemies, and the late-game music.
