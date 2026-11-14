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
Tier 3 of Archer and Cannon is a choice between two branches (data: `branches` in `data/towers.json`; the tower panel shows both with price and a one-line description; each branch has its own model and projectile):

| Branch | Cost | What it does |
|---|---|---|
| Archer → Marksman | 140 | range 17, 74 damage, 35 % armour pierce, one shot per 1.3 s (open deck with a turning arbalest) |
| Archer → Arrow Volley | 130 | range 12, 14 damage to three targets at once every 0.5 s (three archer balconies) |
| Cannon → Mortar | 230 | range 18, 170 damage in a 5.5 m blast every 3.4 s, shells lobbed high (squat mortar) |
| Cannon → Fire Bomb | 210 | range 12, 80 damage in 3.8 m, then burns for 22/s over 4 s; fire ignores armour, does not stop regeneration (bronze barrel, braziers) |

Rules stay generic: `multishot` (targets per volley) and `burn_dps`/`burn_duration` work for any tower that lists them. Tests: both branches build, cost and refund correctly, a save from before branches loads unchanged (branches exist only inside a battle), the bot wins a level with each branch in play, and no single tower type with either branch beats the best mixed defence.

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

Planned bosses: The Cinder Colossus (Ashen Lands, proposal below), The Ancient Dragon (flying, Frostpeak), The Corrupted Guardian (Cursed Realm).

### Proposal: The Cinder Colossus (Ashen Lands boss, not implemented)

The Ashen Lands end on the Warlord, which players already beat in Greenvale 6. A boss of their own would give
the region a finale and a reason to build Frost Towers, which armour-heavy waves otherwise push out.

- **Who:** a slow giant of cooled basalt with lava showing through cracks; it climbs out of the lava at the
  start of the last wave. It looks like the region (crust and glow from `lava.gdshader`), and is generated
  locally with TripoSR like the other enemies (3k faces, 750 at low detail). Its name in Turkish is Kül Devi.
- **Numbers (starting point for the balance report):** 5200 HP, armour 55 %, magic resist 0, speed 1.1,
  bounty 300. As with the Warlord, the level ends if it reaches the gate.
- **Quench (the counter):** each frost hit cools the crust, lowering its armour by 10 points for 3 s, down
  to a floor of 15 %. Frost Nova sets the floor at once for 4 s; frost still slows it, as it does other bosses.
  This puts frost in front of the ballistas and gives players a reason to use it in the Ashen Lands.
- **Molten core (the threat):** at 66 % and 33 % HP it sheds two Cinder Spawn, small, fast fire creatures
  (resist 50 %, immune to burning, 1 life). Each split also puts out a heat aura for 6 s: towers within
  5 m fire 25 % slower. This works like the Goblin Archer's suppression, so it reuses an existing rule.
- **Fire does nothing:** burning from the Fire Bomb branch and Meteor damage are reduced by 80 % against it,
  but Meteor still kills the spawn. This changes how a tier-3 choice plays out, not just numbers.
- **Where:** either replace the Warlord in Ashen 3, or add Ashen 4 "Heart of the Mountain" as the region
  finale and keep Ashen 3 as it is. The owner decides; adding Ashen 4 means one more level to balance and screenshot.
- **Balance targets (as for every level):** winnable without abilities. A build without frost still wins
  at one star, so frost helps but is not forced. Arcane-only and the best single type lose. Three stars
  need quenching or saved abilities.
- **Work if approved:** data-driven flags in `enemies.json` (`quench`, `split`, `heat_aura`, `fire_resist`)
  checked by `DataLoader.validate`; a sim rule and test for each; the model, low-detail mesh and enemy card;
  a boss intro hint; and new achievements ("Quenched": defeat it while it is quenched). Sound needs a
  decision too, since the current effects were generated with a paid service.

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

Tower unlocks (each level's `towers` list, tested): Greenvale 1 Archer + Cannon, 2 + Frost, 3 + Ballista (and the first armoured Siege Brutes), 4 + Arcane, 5 + Venom, 6 all. Enemy rosters follow: Siege Brutes do not appear before the Ballista.

Balance rule (tested on every level by `test_mixed_defence_beats_every_single_type`, reported by `tools/balance_report.gd`): the best of three mixed plans must score higher than filling the same slots with any single tower type. Score = lives left with abilities + lives left without (a loss counts the fraction of waves survived).

Greenvale 1 "Riverwatch Crossing": two ground entrances (west road over the bridge, north road) that merge before the castle, one air route. 18 build slots, 10 waves, Warlord finale.

### Ashen Lands (region 2, opens when Greenvale 6 is won)

Volcanic biome (`WorldBuilder.BIOMES.ashen`): ash and basalt ground (Poly Haven CC0), a lava flow with
glowing cracks instead of the river (`lava.gdshader`, banks glow where they meet it), burnt bare trees,
embers rising off the lava, smoky orange light and thick fog; no birds, shrubs or grass. Every tower is
available; no new enemies. The waves lean on armour: Orc Guards, Siege Brutes and Stone Trolls carry at least
60 % of each level's enemy health (tested). Cursed Beasts (75 % magic resist) come every other wave from
wave 3, so an all-Arcane answer to armour fails (it loses every Ashen level in the balance report).

| Level | Layout | Slots | Waves | Start gold |
|---|---|---|---|---|
| Ashen 1 "Cinder Road" | west and north roads merge, then one bridge over the lava to the castle | 16 | 12 | 560 |
| Ashen 2 "The Molten Ford" | lava runs north-south; the west road crosses it and joins the east road | 17 | 16 | 470 |
| Ashen 3 "Warlord's Forge" | three roads (north and east over two bridges) merge; Warlord finale | 18 | 18 | 620 |

Slots from `tools/design_slots.py`, then pushed at least 11 m from the lava line where that keeps them off
the road; houses keep 13 m (`house_river_clear`). Balance report (lives left with / without abilities, best mix):
Ashen 1 20/19, Ashen 2 20/17, Ashen 3 20/18; the best single type scores 8.8, 1.1 and 1.0 against 39, 37 and 38.

## Progression and retention (Phase 3–4)

- World map with four regions (Greenvale, Ashen Lands, Frostpeak, Cursed Realm), ~30 levels, stars gate regions. Greenvale (6) and Ashen Lands (3) are playable; each region opens when the previous one's last level is won.
- Tower unlocks through the campaign: Archer and Cannon first, then one new tower per level through Greenvale (see Waves).
- Crown Shards (done for Greenvale): one shard per best star (18 in Greenvale), spent on three perks with three ranks each (cost 1/2/3, so 18 shards max everything): War Chest +10/25/40 start gold, Quick Casting −5/10/15 % ability cooldowns, Salvage +5/10/15 % sell refund. Refunds are free. Caps are validated in data (start gold ≤ 15 % of the leanest level, ≤ 20 % for the rest) and a test proves maxed perks alone lose every level. Later: shards from challenges.
- Achievements (done, local only, no platform service yet): eleven goals in `data/achievements.json`, a menu page (gold star and date when earned, lock and progress until then) and a short banner in battle when one is earned. First Victory; Not a Scratch (win without losing a life); By Stone and Steel (win without casting an ability); Meat Grinder (50 kills in one wave); Kingslayer (defeat the Warlord); Master Builder (build every tower type); Both Paths (all four tier-3 branches); Pride of Greenvale (three stars on all six levels); Through the Fire (win all Ashen levels); Legion's Bane (1,000 kills in total); Royal Treasury (hold 1,000 gold at once). None gives a reward: they point players at the depth (branches, no-ability runs, three stars) without changing balance. Lifetime counters (kills, tower types and branches built) live in the save next to the unlock dates.
- Daily challenge (one seeded modifier), weekly defense (endless on one map with a leaderboard later), cosmetic tower skins.
- No energy, no wait timers, no notification spam.

## Monetization (Phase 5)

- Rewarded ads only, player-initiated: +1 ability charge before a level, double shard payout after a win.
- One-time "Remove ads / supporter" purchase that grants the rewards without watching.
- Cosmetic skins and later optional premium level packs.
- Never: forced interstitials, paid power-ups that change difficulty, loot boxes.

Platform notes: Apple (StoreKit, App Tracking Transparency if an ad SDK tracks, privacy labels), Google Play (Play Billing, families/ads policies), Huawei AppGallery (HMS IAP + Ads Kit, no GMS on device, separate build flavour and separate products). Each store's SDK is only linked in its own build.
