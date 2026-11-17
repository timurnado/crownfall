# TOWERWARD: game design

Numbers quoted here are a snapshot; the source of truth is `data/*.json`.

## Positioning

Reference points (from genre knowledge, not a paid market study): Kingdom Rush series (fixed build slots, 4 tower families, hero + abilities, stars), Bloons TD 6 (deep upgrades, long retention), Realm Defense, Infinitode, Element TD 2, Arknights (heavier, gacha). What players of the classic branch reward: readable maps, towers with distinct jobs, short sessions (8–12 min), three-star replay. What they punish: energy timers, pay-to-win power-ups, forced ads.

Towerward's angle: the classic fixed-slot formula, played on a battlefield that looks like a real landscape seen from a high strategy camera rather than a cartoon diorama. No heroes, no gacha, no energy.

## Core loop

Select level → inspect map (routes, slots, next-wave preview) → build → start wave → kill for gold → upgrade/sell/retarget → survive final wave → stars → unlock.

Rules that keep it simple: towers only on build slots (routes can never be blocked), one currency in battle (gold), lives instead of base HP, three abilities on cooldown.

## Damage model

| Type | Reduced by | Notes |
|---|---|---|
| Physical | armor (0–1), absorbed first by shield | Ballista has armor pierce |
| Magic | magic resist | Ignores shields |
| Poison | nothing | Damage over time; stops regeneration; ground only |

## Towers (3 tiers each)

| Tower | Role | Hits air | Counter to | Weak against |
|---|---|---|---|---|
| Archer | cheap, fast single target | yes | Goblin Runner, Harpy | Siege Brute, shields |
| Ballista | slow heavy bolt, 60–80 % armor pierce, shorter reach | yes | Siege Brute, Stone Troll, Warlord | swarms |
| Cannon | splash | no | grouped ground units | Harpy, single big targets |
| Frost | area slow 35–55 % | yes | everything fast; multiplies other towers | Cursed Beast (immune), low damage |
| Arcane | magic hitscan beam | yes | Orc Guard shields, armored units | Cursed Beast, Dark Shaman |
| Venom | poison cloud | no | Stone Troll (regen), high-HP ground | Harpy, fast runners |

Targeting modes per tower: first, last, strongest, closest. Support towers (frost, venom) automatically prefer enemies not yet affected.
Tier 3 of every tower is a choice between two branches (Archer and Cannon first; Ballista, Frost, Arcane and Venom since 2026-11-15) (data: `branches` in `data/towers.json`; the tower panel shows both with price and a one-line description; each branch has its own model and projectile):

| Branch | Cost | What it does |
|---|---|---|
| Archer → Marksman | 140 | range 17, 74 damage, 35 % armour pierce, one shot per 1.3 s (open deck with a turning arbalest) |
| Archer → Arrow Volley | 130 | range 12, 14 damage to three targets at once every 0.5 s (three archer balconies) |
| Cannon → Mortar | 230 | range 18, 170 damage in a 5.5 m blast every 3.4 s, shells lobbed high (squat mortar) |
| Cannon → Fire Bomb | 210 | range 12, 80 damage in 3.8 m, then burns for 22/s over 4 s; fire ignores armour, does not stop regeneration (bronze barrel, braziers) |
| Ballista → Siege Ballista | 230 | range 16, 260 damage, full armour pierce, one bolt per 3.6 s (heavy triple-limb bow) |
| Ballista → Repeater | 200 | range 13, 72 damage to two targets every 1.5 s, 60 % pierce (bolt magazine) |
| Frost → Deep Freeze | 170 | 70 % slow for 3.5 s in a 2.2 m splash: holds a few enemies almost still (tall ice crown) |
| Frost → Blizzard | 190 | 45 % slow for 2.6 s in a 4.6 m splash: slows whole packs a little (ring of ice shards) |
| Arcane → Prism Spire | 240 | 56 damage to three targets every 1.3 s (orbiting orbs) |
| Arcane → Sunlance | 260 | range 15, 250 damage to one target every 2.3 s (golden spire) |
| Venom → Plague Cauldron | 190 | poison 36/s for 7 s in a 4.2 m splash (vent stacks) |
| Venom → Acid Spitter | 200 | poison 82/s for 4 s in a 1.6 m splash (copper tanks) |

Rules stay generic: `multishot` (targets per volley) and `burn_dps`/`burn_duration` work for any tower that lists them. Tests (`tests/test_branches.gd`, all six towers): both branches build, cost and refund correctly, each new branch does what its text says, a save from before branches loads unchanged (branches exist only inside a battle), the bot wins a level with each branch in play, and no single tower type with either branch beats the best mixed defence.

## Enemies

| Enemy | Trait | Intended answer |
|---|---|---|
| Goblin Runner | fast, fragile, comes in packs | Archer, Cannon |
| Orc Guard | armor 35 % + shield (physical only) | Arcane |
| Stone Troll | huge HP, regenerates | Venom, Ballista |
| Harpy | flies a separate, shorter route | Archer, Ballista, Arcane, Frost |
| Dark Shaman | heals nearby enemies | focus with Ballista ("strongest"), Meteor |
| Siege Brute | armor 70 %, costs 3 lives | Ballista, Venom, Arcane |
| Goblin Archer | suppresses the nearest tower's fire rate | kill early; placement depth |
| Cursed Beast | 75 % magic resist, immune to slow | physical damage |
| The Warlord (boss) | 3200 HP, rallies escorts (+35 % speed), ends the level if he gets through | everything, saved abilities |
| The Cinder Colossus (Ashen boss) | 5200 HP, armour 70 %, fire does 80 % less, sheds Cinder Spawn and slows nearby towers at 66 % / 33 % | Frost to quench its armour, then Ballista and Cannon; Frost Nova |
| Cinder Spawn (from the Colossus) | fast, armour and magic resist 50 %, never burns | Archer, Arcane, Meteor |
| The Ancient Dragon (Frostpeak boss) | 4800 HP, flies a wavy line to the gate, frost breath silences a tower, lands once at 50 % | Air towers along its line, spread out; Meteor and ground towers while it is down |

Planned boss: The Corrupted Guardian (Cursed Realm). The Cinder Colossus (Ashen Lands) and the Ancient Dragon (Frostpeak) are in, see below.

### The Cinder Colossus (Kül Devi), Ashen Lands boss

Leads the last wave of Ashen 3 in place of the Warlord (who stays the Greenvale boss). A slow giant of cooled
basalt with lava showing through cracks; it climbs out of the lava beside the north bridge (wave group
`start`: it spawns 66 m along the road, just past the bridge) and stands rising for 2.5 s before it walks.

- **Numbers:** 5200 HP, armour 70 %, magic resist 0, speed 1.1, slow resist 50 %, bounty 300, leak 20 (the
  level ends if it reaches the gate).
- **Quench (the counter):** each hit that slows (Frost Tower) lowers its armour by 15 points for 4 s, down to
  15 %; Frost Nova holds it at 15 % for 4 s at once (and freezes it 1 s, as other bosses). It turns grey and
  its lava dims while quenched.
- **Molten core (the threat):** at 66 % and 33 % health it sheds two Cinder Spawn (90 HP, armour 50 %, magic
  resist 50 %, speed 4.0, never burn, 1 life) just behind it, and for 6 s towers within 5 m of it fire 25 %
  slower (the Goblin Archer's suppression rule, moving with it). Burning and poison can cross a threshold too.
- **Fire does little:** burning (Fire Bomb) and Meteor deal 80 % less to it; Meteor still kills the spawn.
- **Rules are data:** `quench`, `split` (with `aura`), `fire_resist`, `burn_immune`, `emerge`, `minion` in
  `enemies.json`, `fire` on Meteor in `abilities.json`, all checked by `DataLoader.validate`; any enemy can use
  them. Rule tests and balance targets: `tests/test_colossus.gd`.

Changed from the proposal: armour 70 % instead of 55 % and quench 15 points for 4 s instead of 10 for 3 s.
At 55 % the ballista's armour pierce (80 % at tier 3) left almost nothing for quenching to remove, so frost
made no measurable difference. Spawn numbers were not in the proposal.

Balance (`tools/boss_report.gd`, bot plans on Ashen 3; percent = how far along its road the boss got before
it fell, it starts at 50 %):

| Plan | With abilities | Without |
|---|---|---|
| auto mix (2 frost) | won, 20 lives, 78 % | won, 9 lives, 79 % |
| armour mix | won, 20, 74 % | won, 14, 76 % |
| swarm mix (3 frost) | won, 20, 75 % | won, 18, 75 % |
| auto mix without frost | won, 14, 85 % | won, 4, 86 % |
| auto mix, quench rule switched off | won, 20, 81 % | won, 9, 81 % |
| any single tower type | lost before the boss wave | lost |

So: winnable without abilities, a build without frost still wins (at one star), frost lets the boss fall
earlier, and the boss is all or nothing: in every plan it either dies or ends the level. The margin for the
no-frost build is narrow: at 6000 HP it already loses without abilities, while the frost builds hold to about
8500 HP. The tougher the boss, the more quenching counts: at 7000 HP the auto mix kills it at 85 % of its road
with the quench rule and at 94 % without. Three stars are decided by the earlier waves, not by the boss: the swarm mix reaches
them without abilities. Needs human playtests.

Models: generated with TripoSR from the owner's concepts `art/concepts/enemies/cinder_colossus.png` (upright,
three-quarter front) and `cinder_spawn.png` (a four-legged lava hound drawn side-on, turned to face forward in
game, walks with the four-legged gait). Colossus 3000 triangles (750 low), spawn 1500 (375 low). The lava is
marked to glow by `tools/gen3d/mark_glow.py` (orange vertex colours get vertex alpha 0.85), so it pulses and turns
dull and grey when quenched, as with the earlier code-built stand-ins. Screenshots 32–37.

### The Ancient Dragon (Antik Ejderha), Frostpeak boss

Leads the last wave of Frostpeak 3 (on the air route, in place of the Warlord). Rules in `data/enemies.json`,
all in `SimWorld`, tested in `tests/test_dragon.gd`:
- **Flight** (`flight {amplitude 9, wavelength 34}`): flies its straight air route (on open fields the spawn's
  air line), swinging from side to side in a sine wave that tapers to nothing at both ends. Road, river and maze
  mean nothing to it; only Archer, Ballista, Frost and Arcane can hit it in the air.
- **Frost breath** (`breath {first 4 s, interval 7 s, range 13 m, duration 3.5 s}`): ices over the nearest tower
  in range that is not iced yet; that tower does not shoot until it thaws. Nothing in range: it looks again a
  second later. Clustering every air tower in one spot loses a tower at a time; spreading them along its line
  loses little.
- **Landing** (`landing {at 0.5, duration 5 s, damage_taken 1.25}`): once, below half health, it comes down on the
  nearest road (on open fields the nearest cell without a tower or rock), does not move or breathe for 5 s, takes
  25 % more damage and every tower can hit it: the moment for Meteor, Cannon and Venom. Then it climbs back to its line.
- 4800 HP, speed 1.5, armour 30 %, magic resist 25 %, slows 60 % weaker, leak 20 (it ends the battle at the gate).

Balance (`tools/boss_report.gd -- frostpeak_03 4200,4800,5500`): at 4800 every plan wins, the dragon falls at
73–98 % of its route (auto mix 73 % with abilities, no-frost mix 98 % without); at 5500 the auto mix needs its
abilities and the armour, swarm and no-frost mixes lose. Without the landing rule the same auto build lets it fly
further (tested). Needs human playtests.

Presentation: a long dive in from high behind its line with a ring of frost and snow; slow wing beats, banking into
its swings, cruising above the harpies; a stream of icy mist to the tower it breathes on and a cage of ice
crystals on that tower until it thaws (shards burst off); snow blown up when it lands and while it waits on the
ground, a "The dragon has landed" toast and a camera shake; in death it shatters in the air into ice shards and
snow with a cold flash. The model is a code-built stand-in (`UnitModels._dragon`, 1200 triangles, vertex
colours, wings flapped by `unit.gdshader`) until a concept exists (`art/concepts/enemies/ancient_dragon.png`).
`tools/dragon_scene.tscn` shoots each moment and checks it happens.

## Abilities

Meteor Strike (area magic damage, 50 s), Frost Nova (freeze 3 s, bosses 1 s, 70 s), Healing Barrier (absorbs the next 5 lives of leaks for 20 s, 90 s). The level is winnable without them (tested); they exist to rescue mistakes and to reach three stars.

## Economy

Start gold per level (300 on Greenvale 1), kill rewards, wave-clear bonus 20 + 4 × wave, sell refund 70 %. Stars by lives kept: 1 for any win, 2 at ≥ 50 %, 3 at ≥ 90 %.

## Waves

10–20 per level, authored as groups (enemy, count, interval, delay, route). Each wave introduces or combines at most one new idea; the HUD shows the composition of the next wave, and the air route is drawn on the ground before a wave with flyers.

Level design helper: build slots are picked where they cover the most road within tower range (see `tools/balance_report.gd` and `BalanceBot.auto_plan`).

Greenvale 2 "Millbrook Ford": one long winding road crossing an east-west river, 16 slots, 12 waves. Greenvale 3 "Thornwood Pass": roads from west (over the river) and east merge before a castle in the north, 18 slots, 14 waves.
Greenvale 4 "Hollowmere Bend": one long serpentine road that crosses a river just before the castle, 18 slots, 14 waves; introduces the Arcane tower against shielded orcs and shamans.
Greenvale 5 "Briarwatch Fork": west and east roads (the east one over a bridge) merge into a long run to the castle, 18 slots, 15 waves; introduces the Venom tower.
Greenvale 6 "Crownfield Gate": north, west and east roads merge into one bridge before the castle, 18 slots, 16 waves; every tower, the hardest Greenvale level (needs abilities).
Slots for 4–6 come from `tools/design_slots.py` (best road coverage, clear of road, river and castle).

Tower unlocks (each level's `towers` list, tested; changed 2026-11-17 after the first phone playtest, where two towers at the start felt thin): every meadow offers Archer, Cannon, Frost and Ballista; Greenvale 1 adds Arcane, Greenvale 2 adds Venom, from Greenvale 3 on all six. Greenvale 1 brings the first Dark Shamans (waves 6, 8, 10) and Cursed Beasts (waves 7, 9, 10) so an all-Arcane answer fails, start gold 320 → 380 (best mix 27 vs Arcane/Prism only 25); Greenvale 3 has two more harpy groups (waves 10 and 13) so an all-Venom defence fails (best mix 11.6, best single type 3.4).

Balance rule (tested on every level by `test_mixed_defence_beats_every_single_type`, reported by `tools/balance_report.gd`): the best of three mixed plans must score higher than filling the same slots with any single tower type. Score = lives left with abilities + lives left without (a loss counts the fraction of waves survived).

### Open field (maze levels)

Some levels have no road: enemies cross a meadow to the castle gate by the shortest way they can find, and
the player builds anywhere on a grid of 3.5 m cells to make that way longer. Rules:

- Ground enemies follow a flow field that is recomputed whenever a tower is built or sold; walkers turn
  from where they stand. Flyers ignore the maze and fly straight to the gate.
- The path can never be closed: a tower is refused if it would leave any spawn, or any enemy on the meadow,
  without a way to the gate, and on a cell an enemy stands on. Rocks, shrubs, spawn and gate cells take nothing.
- Tower stats are the same as on road levels; balance is level data only (gold, waves).
- UI: tap any cell; the chosen tower shows as a ghost with its range ring, green with a preview of the new
  walk, or red with "You can't close the path completely". The grid shows only while building; the current
  walk is a thin line on the grass. First-play hint: "Line towers up to make the enemies' path longer".

| Level | Layout | Cells | Waves | Start gold | Towers |
|---|---|---|---|---|---|
| Greenvale M1 "Foxglove Meadow" (Yüksükotu Çayırı) | one spawn in the west forest clearing, gate east; 4 rocks, 3 shrubs | 20 × 14 | 8 | 300 | Archer, Cannon, Frost, Ballista |
| Greenvale M2 "Thistledown Commons" (Devedikeni Otlağı) | west and north spawns; 12 rocks and shrubs | 20 × 16 | 10 | 320 | Archer, Cannon, Frost, Ballista |

The meadows open Greenvale (before Greenvale 1) with four towers (Archer, Cannon, Frost, Ballista; until
2026-11-17 only Archer + Cannon). With four towers (2026-11-17): M1 best mix 38 vs Cannon only 28; M2 32 vs
Frost only 17; M3 got harpies in waves 6, 8 and 10 and start gold 330 → 380 (Cannon only had beaten every
mix, 30 vs 28; now best mix 21 vs Archer/Marksman only 20.6, the bot's maze wins without abilities with 2
lives); M4 24 vs Cannon only 20.8. Saves that already have stars on a later level keep it open.
The bot builds a greedy maze (`BalanceBot.maze_cells`: on-path cells that lengthen the walk most, weighted
with road cover). Balance report (`tools/maze_report.gd`): M1 walk 67 m → 102 m with the bot's maze, every
mix wins with and without abilities, best mix 38 vs Archer only 18.9, Cannon only 28; M2 walk 118 m → 223 m,
mixes win with abilities (15–16 lives), best mix 27 vs Archer 11.5, Cannon 14.8. Both are lost at wave 2
with no defence. Human players will build better mazes than the bot; tune after playtests.

Greenvale 1 "Riverwatch Crossing": two ground entrances (west road over the bridge, north road) that merge before the castle, one air route. 18 build slots, 10 waves, Warlord finale.

### Ashen Lands (region 2, opens when Greenvale 6 is won)

Volcanic biome (`WorldBuilder.BIOMES.ashen`): ash and basalt ground (Poly Haven CC0), a lava flow with
glowing cracks instead of the river (`lava.gdshader`, banks glow where they meet it), burnt bare trees,
embers rising off the lava, smoky orange light and thick fog; no birds, shrubs or grass. Every tower is
available; the only new enemy is the region's boss (below). The waves lean on armour: Orc Guards, Siege Brutes and Stone Trolls carry at least
60 % of each level's enemy health (tested). Cursed Beasts (75 % magic resist) come every other wave from
wave 3, so an all-Arcane answer to armour fails (it loses every Ashen level in the balance report).

| Level | Layout | Slots | Waves | Start gold |
|---|---|---|---|---|
| Ashen 1 "Cinder Road" | west and north roads merge, then one bridge over the lava to the castle | 16 | 12 | 480 |
| Ashen 2 "The Molten Ford" | lava runs north-south; the west road crosses it and joins the east road | 17 | 16 | 410 |
| Ashen 3 "Colossus Caldera" | three roads (north and east over two bridges) merge; Cinder Colossus finale | 18 | 18 | 620 |

Start gold lowered on 2026-11-15 (Ashen 1 560 → 480, Ashen 2 470 → 410): every mix won both without
abilities with 14–19 lives left, easier than Greenvale 6 before them; best mix now 37 and 29 of 40.
Greenvale 3's waves 10–13 were trimmed by about 15 % the same day (best mix 9.7 → 12.7: it was the hardest level).

Slots from `tools/design_slots.py`, then pushed at least 11 m from the lava line where that keeps them off
the road; houses keep 13 m (`house_river_clear`). Balance report (lives left with / without abilities, best mix):
Ashen 1 20/19, Ashen 2 20/17, Ashen 3 20/18; the best single type scores 8.8, 1.1 and 1.0 against 39, 37 and 38.

### Frostpeak (region 3, opens when Ashen 3 is won)

Snowy mountain biome (`WorldBuilder.BIOMES.frostpeak`): snow fields and a snowy forest floor (Poly Haven
CC0), snow-laden firs, grey rock, a frozen river (`water.gdshader` with `frozen`: still, pale, opaque, drifts
along the banks), snow falling over the battlefield (one GPU emitter), a pale cold sky; no birds, shrubs or
grass. Snow settles on everything that faces up (rocks, walls, roofs, tree crowns) through the `snow_cover`
shader global, set per biome. Every tower is available. The waves lean on what Frost cannot stop: slow-immune
Cursed Beasts, regenerating Stone Trolls and Harpy flights carry at least 30 % of each level's enemy health
(tested); the open field leans on dense goblin packs and Siege Brutes instead (flyers skip a maze).

| Level | Layout | Slots / cells | Waves | Start gold |
|---|---|---|---|---|
| Frostpeak 1 "Frozen Pass" (Donmuş Geçit) | north and east roads cross the frozen river on two bridges and merge | 16 | 12 | 600 |
| Frostpeak 2 "Snowbound Ruins" (Karla Örtülü Harabeler) | open field, two runs of a buried wall make an S; west and north spawns | 20 × 16 | 10 | 400 |
| Frostpeak 3 "Summit Gate" (Zirve Kapısı) | three roads (west over the bridge) merge; Ancient Dragon finale | 18 | 14 | 640 |

Generator: `tools/levels/make_frostpeak_levels.py` (pure Python; road slots chosen like `design_slots.py`,
11 m clear of the river). Balance (lives left with / without abilities, best mix): Frostpeak 1 20/20,
Frostpeak 3 20/18 (best single type 16 and 10 against 40 and 38); Frostpeak 2 (maze report) mixes 19/12,
best mix 31 vs Venom only 21, Archer only 20; walk 143 m open → ~366 m with the bot's maze.

## Progression and retention (Phase 3–4)

- World map with four regions (Greenvale, Ashen Lands, Frostpeak, Cursed Realm), ~30 levels, stars gate regions. Greenvale (6 + 4 open-field meadows), Ashen Lands (3) and Frostpeak (3) are playable; each region opens when the previous one's last level is won.
- Tower unlocks through the campaign: Archer and Cannon first, then one new tower per level through Greenvale (see Waves).
- Crown Shards (done for Greenvale): one shard per best star (18 in Greenvale), spent on three perks with three ranks each (cost 1/2/3, so 18 shards max everything): War Chest +10/25/40 start gold, Quick Casting −5/10/15 % ability cooldowns, Salvage +5/10/15 % sell refund. Refunds are free. Daily challenges pay extra shards (one a day), which only matter once a player has more shards than the 18 that max every perk. Caps are validated in data (start gold ≤ 15 % of the leanest level, ≤ 20 % for the rest) and a test proves maxed perks alone lose every level. Later: shards from challenges.
- Achievements (done, local only, no platform service yet): eleven goals in `data/achievements.json`, a menu page (gold star and date when earned, lock and progress until then) and a short banner in battle when one is earned. First Victory; Not a Scratch (win without losing a life); By Stone and Steel (win without casting an ability); Meat Grinder (50 kills in one wave); Kingslayer (defeat the Warlord); Master Builder (build every tower type); Both Paths (all twelve tier-3 branches); Pride of Greenvale (three stars on all six levels); Through the Fire (win all Ashen levels); Legion's Bane (1,000 kills in total); Royal Treasury (hold 1,000 gold at once). None gives a reward: they point players at the depth (branches, no-ability runs, three stars) without changing balance. Lifetime counters (kills, tower types and branches built) live in the save next to the unlock dates.
- Daily challenge (done, local): the device's date seeds one level the player has already won and one of six
  modifiers in `data/daily.json` (Forced March: enemies +12 % speed, +30 % start gold; Iron Hides: +18 % health,
  +20 % bounty, +10 % gold; Lean Purse: −30 % start gold, +10 % bounty; Last Stand: 5 lives, +25 % gold; No Magic:
  no abilities, +60 % gold; The Horde: +35 % enemies at −20 % health). A campaign-page button opens today's page
  (level, modifier, reward); winning pays one Crown Shard, once a day, and never touches the level's own stars.
  Every modifier is won by the bot on Greenvale 1 (tested). Same date, same challenge for everyone with the same
  won levels; no server, so changing the device clock can farm a shard a day: acceptable offline, revisit with a
  backend. Later: weekly defense (endless on one map with a leaderboard), cosmetic tower skins.
- No energy, no wait timers, no notification spam.

## Monetization (Phase 5)

- Rewarded ads only, player-initiated: +1 ability charge before a level, double shard payout after a win.
- One-time "Remove ads / supporter" purchase that grants the rewards without watching.
- Cosmetic skins and later optional premium level packs.
- Never: forced interstitials, paid power-ups that change difficulty, loot boxes.

Platform notes: Apple (StoreKit, App Tracking Transparency if an ad SDK tracks, privacy labels), Google Play (Play Billing, families/ads policies), Huawei AppGallery (HMS IAP + Ads Kit, no GMS on device, separate build flavour and separate products). Each store's SDK is only linked in its own build.
