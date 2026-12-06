# Dungeon Swipe
 
**Pitch:** a 2048-style merge board where every merge is an attack. Swipe to merge swords, shields and potions while an enemy above the board counts down to its next hit. Short roguelite floors, with heroes and gear as the meta.
 
## Core loop (3–4 minute floor)
- **Board:** 4×4 to start, 5×5 later. Each swipe moves every tile, as in 2048, and a new tile spawns after each swipe.
- **Tile types:**
  - **Sword:** a merge hits the enemy, and damage scales with the merged tile's level
  - **Shield:** a merge adds armor that absorbs the next hit
  - **Potion:** a merge heals
  - **Mana:** a merge charges the hero skill
  - **Junk / skull:** dropped by the enemy, it clogs the board and can't merge until it's cleared nearby
- **Enemy:** sits above the board with an attack countdown, for example "attacks in 3 swipes." Every swipe counts, so efficient merges matter more than big ones.
- **Enemy mechanics:** curse tiles (they swap your swords into junk), locks, poison (you lose HP every swipe until you merge a potion), and armored bosses that only take damage from tier-3 or higher swords.
- **Floor structure:** 5–7 rooms on a branching path in the style of Slay the Spire: fight, elite, chest, shop, campfire, then a boss.
- **Relics:** each run you pick up modifiers, for example "tier-4 sword merges chain lightning to every junk tile" or "shields overflow into damage." Relic combinations are where the depth comes from.
- **Fail state:** HP hits zero or the board locks up. You get a revive offer for gems or a rewarded ad.
 
## The hook to protect
Each merge has to *feel* like a hit. When a sword merges, the tile flies up into the enemy with hit-stop, screen shake and a damage number. If the merge and the attack look like two separate events, the whole concept collapses into "2048 with a health bar."
 
## Onboarding (the main design risk)
- **Levels 1–3:** sword tiles only, against an enemy that doesn't attack. The player learns that merging means hitting.
- **Level 4:** the enemy countdown appears, along with shields.
- **Level 6:** potions.
- **Level 8:** the first relic choice.
- **Day 2 and later:** the branching floor map.
 
## Meta layers
1. **Heroes:** each class changes the tile set, so it plays differently.
   - **Knight:** swords and shields, a tanky starter
   - **Mage:** fire and ice runes replace swords; fire does damage over time, ice delays the enemy countdown
   - **Rogue:** daggers that crit on merge chains, plus poison
   - **Cleric:** potions that overheal into shields
2. **Gear:** permanent stat items from chests, with rarity tiers and merge upgrades.
3. **Talent tree:** account-level unlocks bought with soft currency.
4. **Tower:** endless floors with a leaderboard.
5. **Relic codex:** a collection book. Discovered relics are added to the run pool.
 
## Economy
- **Gold:** earned in runs, spent on gear upgrades and talents.
- **Gems:** spent on revives, chests, hero unlocks and undo charges.
- **Keys:** gate entry to floors. This is the pacing gate, with 5 keys regenerating 1 every 20 minutes.
- **Gear shards:** used to upgrade gear and earned from duplicates.
- **Undo charges:** a 2048-specific lever. Undoing one swipe is both a relief valve against RNG frustration and a natural place to spend.
 
## Monetization (target mix of about 60% IAP and 40% ads)
- **IAP:** gear chests (odds displayed, with pity), hero unlocks, a season pass, a starter pack, and undo or revive bundles.
- **Ads:** rewarded for revives, double loot, a relic reroll, extra keys and one free undo per floor.
- **Comparable games:** Archero proved roguelite RPG plus hybrid-casual monetization works at scale. Puzzle Quest proved puzzle-driven combat retains well.
 
## LiveOps
- **Daily seeded run:** the same board seed and relic pool for everyone, with a leaderboard. It's cheap to make and highly competitive.
- **Weekly:** a dungeon with modifiers, such as "all potions are poison."
- **Monthly:** a new hero plus a relic set.
- **Events:** boss rush, and guild damage races (later).
 
## Tech
- **Client:** Unity 2D. Lowest technical risk of the three concepts.
- **RNG:** seeded and deterministic. This is essential for daily runs and for server-side replay validation of leaderboard scores.
- **Backend:** light. Leaderboards, economy, gacha and remote config.
- **Tuning:** a bot solver that simulates thousands of runs per relic combination to find broken builds and walls that are too hard.
- **Art:** the cheapest art scope of the three. Tile icons, enemy sprites and VFX are all 2D, so an AI sprite pipeline fits well. Spend the money on hit-feel VFX and sound instead.
 
## Roadmap (rough)
 
| Phase | Scope | Team | Time |
|---|---|---|---|
| Prototype | One fight, 4 tile types, 5 enemies, 10 relics | 2 devs, 1 artist | 3–4 weeks |
| CPI test | "Merge = hit" creatives | +UA contractor | 2 weeks |
| Soft launch | Floors, 3 heroes, gear, talents, IAP | ~6 people | +3–4 months |
| LiveOps | Daily seed, tower, events | same | +2 months |
| Global | Monthly hero cadence | 7–9 people | month 7–9 |
 
## Kill gates (rough targets)
- **Prototype:** testers ask for "one more floor" without being prompted. If they describe it as "2048 but harder," the hook hasn't landed.
- **CPI test:** creatives that show the merge-into-hit moment have to beat a plain 2048 baseline.
- **Soft launch:** D1 at least 40%, D7 at least 15%, D30 at least 6% (roguelites tend to retain well), at least 3 floors per DAU, payer conversion at least 2.5%.
 
## Honest risks
1. **Readability.** The merge-to-combat link is easy to explain and hard to make *feel* right. This is a game-feel bet, not a systems bet.
2. **RNG frustration.** 2048 spawns are random, and losing to a bad spawn feels unfair. Mitigate with a next-spawn preview, undo charges and pity spawns. Don't monetize frustration you created on purpose; players notice.
3. **Muddy UA positioning.** It sits between puzzle and RPG, and creatives that try to sell both often sell neither. Pick one angle per creative set: puzzle players see "satisfying merge"; RPG players see "build a broken relic combo."
4. **Balance load.** Relic combinations break easily. Without the solver you'll spend each LiveOps cycle hotfixing.
5. **Thin moat.** The mechanic is easy to clone once it works. Your defense is the hero and relic content and the daily-seed community.
 
## Compared with the others
- **vs Hex Heist:** lower revenue ceiling, much cheaper to build, and no PvP backend.
- **vs Kaiju Keeper:** better retention profile (roguelite rather than growth runner), weaker creatives, and none of the kids-and-gacha regulatory exposure.
- **Overall:** the cheapest art and tech of the three, with the highest game-feel risk.
 
## Recommendation
Prototype a single fight: Knight, 4 tile types, one enemy with a countdown. If the third sword merge in a row doesn't feel like a combo, iterate on VFX and timing before you build anything else.
 