# Hunger Games App: Project Context

A living summary of what this app is, how it's built, and the design decisions behind it. Update it whenever a feature lands or a rule changes; the "Decision log" at the bottom is where new decisions go.

## What it is

A choose-your-own-adventure Hunger Games game for iPhone (SwiftUI, iOS 17+). The player is reaped as a tribute, optionally plays through the Capitol prelude (mentor, training, interview), then survives the arena turn by turn on a tile map until they win or die. Permadeath: one auto-saved run at a time.

- Repo: https://github.com/ejwood003/Hunger_Games_App (branch `main`)
- Bundle id: `com.ejwood003.HungerGamesApp`
- App icon and title emblem: gold Capitol emblem (`Assets.xcassets/AppIcon`, `CapitolEmblem`)

## Building and testing

- Swift 6, Command Line Tools only (no Xcode on the dev machine). `Package.swift` builds the engine and UI as `HungerGamesCore` (everything under `Hunger Games App/` except `MyApp.swift` and the asset catalog) plus the `Tests/EngineTests` target.
- `swift build` compiles everything, UI included.
- `./scripts/test.sh` runs the Swift Testing suite (it adds the CLT framework paths). The full run takes about 5 minutes because of the balance simulations.
- The Xcode project uses a synchronized folder, so new files are picked up automatically.
- Old saves from before a `GameState` change fail to decode; `GameSession.resume()` deletes them.
- UI snapshots: a temporary test can render views with `ImageRenderer` to PNG. `ScrollView` contents and `.task`/`.onAppear` animations don't render, so render panels directly.

## Architecture

- `Engine/Models`: Codable value types. `GameState` is the whole run. `Phase` drives what the UI shows (`prelude`, `bloodbath`, `exploring`, `event`, `encounter`, `combat`, `cornucopia`, `night`, `finale`, `gameOver`).
- `Engine/GameEngine.swift`: `perform(_:on:)` applies a `PlayerAction` and then `settle` (death, victory, endgame, nightfall). `options(for:)` lists the `ChoiceOption`s for the current phase; the UI and the test bots both use it.
- `Engine/Systems/*`: one `GameEngine` extension per system:
  - `NewGame`: rosters, ages, mentor options, Cornucopia stock, Beast chests
  - `PreludeSystem`: reaping through launch, including the Training Center
  - `BloodbathSystem`
  - `TurnSystem`: move, search, drink, rest, and tile resolution
  - `CombatSystem`: including mercy
  - `CornucopiaSystem`
  - `BeastSystem`: 75th only
  - `PoisonSystem`: 50th only
  - `CraftingSystem`
  - `NightSystem`: including sponsors and mentor perks
  - `TributeSimulator`: off-screen tributes, traps, the Beast's victims
  - `AftermathSystem`: finishes the Games after the player dies
  - Also `EventSystem`, `HazardSystem`, `PursuitSystem`, `AllianceSystem`, `EndgameSystem`, `InventorySystem`, `Checks`
- `SeededRNG` makes every run reproducible from its seed.
- `Content/*.json` is loaded by `ContentLoader` into `GameContent`. It covers arenas, events, items, mutts, builds, names, mentors and the canon rosters (`tributes_50/74/75.json`).
- `GameSession` (`@Observable`) wraps the engine for the UI and auto-saves after every action.
- `UI/`:
  - `TitleView` and `SetupFlowView` (start mode, arena, district, identity, build, difficulty)
  - `GameView`, containing the header, `StoryPage` and `PhasePanel`
  - `ExploreControls` (minimap, direction pad, action chips)
  - `PreludePanels` (Training Center, score card, sponsor meter, launch tube)
  - `CraftingMeter`, `RosterSheet`, `PhasePanels` (combat, night, ending with aftermath), `SidebarView`

## Arenas

| Arena | Picker name | Size | Signature |
|---|---|---|---|
| 74th | The Forest | Large | Lake, wheat field, fire, tracker jackers, wolf mutts |
| 50th | Poison Paradise | Medium | Second Quarter Quell, 48 tributes, everything is poison, volcano, force-field trick |
| 75th | The Clock | Medium (11×11 circle) | Third Quarter Quell, victors only, hourly wedge hazards, the Beast |
| Generated | Mysterious Arena | Large | Random map, mutts and gimmicks from a seed (the "Non-canon" tag stays) |

**The 75th clock** (`clockHour` is measured clockwise from north; `activeClockHours` = `[hour, hour+1]` with `hour = 6 + turn*2`):

| Hour | Hazard |
|---|---|
| 12 | Lightning |
| 1 | Blood rain |
| 2 | Fog |
| 3 | Monkeys |
| 4 | Jabberjays |
| 5 | Thorns |
| 6 | **The Beast** |
| 7 | Heat |
| 8 | Lizards |
| 9 | Quicksand |
| 10 | Wave |
| 11 | Insects |

The whirlpool was removed. Wiring the lightning tree still breaks the arena.

## Game flow

1. **Setup.** In the 50th you choose which of the two canon tributes of your district and gender you replace; you keep your own name. Home → setup uses a fade.
2. **Prelude** (reaping start mode only):
   - **Reaping.**
   - **Mentor choice** on the train: pick one of two, each with a perk.
     - Canon pairings come from `mentors.json`. District 12 gets only Haymitch, except in the 50th (Mags/Wiress).
     - Mysterious Arena draws two from the district pool; District 12 is Haymitch only.
     - Starting straight at the Games gives no mentor perk; sponsor notes are signed by the first mentor option.
   - **Lessons or solo.** "Learn about alliances and sponsorships" is a 3-step tutorial with the district partner (trust up, small favor). "Go at it alone" gives the map reveal.
   - **Training, 3 days.** First choose "Follow your mentor's suggestions" (Survival → Crafting → Weapons; the day's station glows and the rest are locked) or "Go it your own way" (any unused station).
     - The Training Center is a walkable 5×5 gym with a minimap and the arena's direction pad.
     - Arena buttons stay grey ("Learn at X") until their station is worked.
     - Survival teaches Drink (+1 Survival).
     - Crafting runs the meter demo (+1 Craftsmanship) and teaches Craft.
     - Weapons: pick a weapon, its tier goes up one, then a combat bout against a harmless Training Dummy that demonstrates mercy.
     - The other stations give +1 to a stat.
   - **Showcase plan, private session, training score card** (counts up).
   - **Interview, then the sponsor meter** animates the change.
   - **Launch:** "Launch into the arena", the tube rises, then the countdown.
3. **Bloodbath.** A 10-second countdown sits in the center of the story area while you pick a plan.
4. **Arena days.** Six turns per day, then night (sleep, watch, craft, or forage; no forage in the 50th). A sudden-death endgame follows the day cap.
5. **Ending.**
   - Victory kinds: last standing, berries, force field, arena break, and **President of Panem** (slay the Beast).
   - On death the engine fast-forwards the rest of the Games: the ending shows the victor, the later deaths in order, and the roster.

## Feature rules and tuning knobs

- **Story text:** one page per day, night included. New lines fade in 0.6 s apart and a tap reveals the rest. The History button (book icon) shows everything. Log cap: 2000 lines.
- **Roster:** tap "N remain". Grouped by district; red X for the dead; tap a tribute for cause and day of death, or for district and age.
- **Ages:** canon ages from the JSON (an int or `[lo, hi]`). Unknown ages are random 12–18. The player is 12–18, or 20–45 in the 75th.
- **Mercy:** when you drop a tribute (or the dummy) to 0 HP, the fight pauses on "Show mercy" or "End it".
  - Mercy: they flee with 1 HP, flagged `spared`, +25 trust, −3 sponsor favor.
  - End it: a normal kill.
  - Mutts give no choice.
- **Enter the Cornucopia** (on the center tile):
  - The finite `cornucopiaStock` is built at game start (food and water ×3, medicine ×2, everything else ×1). The bloodbath strips about 40%; passers-by take more.
  - Entering costs a turn and taking items is free. Each item taken adds 15% to the chance someone walks in.
  - Two non-ally Careers guard the horn while ≥ 9 tributes live; dead guards are replaced. You can sneak in (Stealth 12; failure starts a fight in which they strike first) or fight the guards. If you're in the Career pack, they let you in.
- **The Beast** (75th):
  - Lives in the 6 o'clock wedge and attacks anyone there when hour 6 is active, which falls at the end of the day's last turn. There is no fleeing.
  - Warning at hours 4–5 in the wedge ("Something enormous is breathing in the trees."); from wedges 5 or 7, a Perception 10 check catches it.
  - Kills AI tributes in its wedge (80% each time it wakes). Its health carries between fights.
  - Only the **Beast-Slayer** hurts it (×2.5 damage). The Beast-Slayer is the single "Old Sword" in the Cornucopia stock, revealed when taken; bloodbath looting and AI tributes never take it.
  - **Beast Armor:** 4 pieces in chests on random jungle tiles. Search the exact tile and pass Perception 13; you can retry. Understanding the clock gives a compass hint to the nearest chest. Armor is worn as soon as it's carried: +1 protection each, plus `beastWard` (3/4/3/3) against the Beast.
  - Measured win odds with the sword and 0–4 pieces: **12% / 20% / 45% / 76% / 97%** (target 10/30/50/75/95). Tune in `items.json` (`beastWard`) and `mutts.json` (`the_beast`: 150 HP, 24 dmg).
- **Poison Paradise** (50th):
  - Every drink is a Survival check (difficulty 8) unless you carry iodine.
  - Moving into meadow or forest has a 10% chance (at most once a day) of poison flowers, with an Agility 8 check to avoid them.
  - Failing either check uses a charcoal tablet automatically, or kills you.
  - Every pack includes water, bread and charcoal; the stock adds 4 charcoal; sponsors send charcoal first if you have none.
  - Constants live in `PoisonSystem.swift`.
- **Crafting:**
  - Night crafting is open to everyone.
  - Daytime Craft needs Craftsmanship ≥ 6 and takes one turn:
    - snare (rope or wire): food two turns later
    - tribute trap (uses up rope or wire): 55% kill, otherwise a wound, on the next rival who walks onto the tile
    - spear (needs a blade)
  - Meter mini-game: the needle sinks and taps push it up. Hold it in the band for 3 s within 6 s. Band width is `0.12 + 0.03 × Craftsmanship`.
- **Mentor perks** (`mentors.json`):
  - +1 to a stat
  - +sponsor favor
  - weapon tier up
  - medicine-first gifts
  - more frequent gifts (threshold 20 instead of 30, chance favor/100 instead of favor/130)

## Balance snapshot (200 sensible-bot games per arena)

| Arena | Wins | Notes |
|---|---|---|
| 74th | 44/200 | |
| 50th | 40/200 | Poison deaths ~20 |
| 75th | 29/200 | The Beast causes many deaths because bots ignore its warnings |
| Generated | 56/200 | |

## Conventions

- Engine code is pure Swift with no UI imports. All rules go through `perform`, and anything random uses `state.rng`.
- Comments only state constraints the code can't show. Doc comments (`///`) describe what a type or function is for.
- New content belongs in JSON where possible. `ContentTests` validates the references.
- Tests use Swift Testing. `TestSupport.playSensibly` and `playRandomly` are the balance bots; update `sensibleAction` when you add a phase or a must-answer choice.
- Git pushes to github.com can be flaky; retry a few times and confirm with `git ls-remote origin main`.

## Decision log

- **2026-12:**
  - Gold icon and emblem.
  - Bundle id `com.ejwood003.HungerGamesApp`.
  - The `Feedback.swift` deprecation warnings (iOS 27) are harmless for now.
- **2026-12, the big expansion** (designed through a /grill-me session):
  - Renames: "Mysterious Arena" and "Poison Paradise".
  - 75th rebuilt as an 11×11 circle with the new clock and the Beast.
  - Poison Paradise mechanics; Enter the Cornucopia; mercy; daytime crafting with the meter.
  - Paged, fading story log with History; roster sheet; post-death aftermath.
  - Full prelude rework: mentors with perks, the alliance tutorial, the walkable Training Center, score card, sponsor meter, launch tube.
  - Full canon rosters: all 48 for the 50th, named 74th tributes, and the District 5/6/9/10 victors in the 75th.
