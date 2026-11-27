# Horde Survival Codex handoff

Updated 2026-11-27 (Pacific/Auckland)

## Current milestone

**The fifteen-minute run.** Work is on branch `milestone/fifteen-minute-run`, cut from `ab661e4`; the plan is [`docs/superpowers/plans/2026-11-26-fifteen-minute-run.md`](docs/superpowers/plans/2026-11-26-fifteen-minute-run.md) and the design is [`docs/superpowers/specs/2026-11-26-fifteen-minute-run-design.md`](docs/superpowers/specs/2026-11-26-fifteen-minute-run-design.md).

Twenty-four of its twenty-six tasks are done (through Task 24b) and the suite is **`TESTS 265 passed 0 failed`** at commit `b3d2031`. The owner has since played it and fed back five notes; the two real ones were a draft bug (`Main._draw_offers` never passed the ability pool, so only the starting spell could ever appear) and ground clipping (packed capsules resolving overlap downwards with no floor), both fixed, plus XP gems, a real Pickup Range stat, the shop door and meta levels actually seeding a run. What is live in the code today — all unit-tested: the scroll stack (`RunModifiers` + the 18-scroll catalogue, 23 kinds), the modifier seams in `DamageModel.hit`/`crit_multiplier` and `Ability.apply_modifiers`/`area()`/`cadence()`, `MeleeArc` + `CombatWiring.resolve_weapon` (the cleric's swing), `Blessing`, `Aura`, `Healing`, elite enemies (promotion, element resistance, status refusal), the fifteen-minute `Timeline` with `due_events` and `RUN_END = 900`, `Reliquary` (20 s hold), `ScrollPool` (tier/element/taken filters), `RunProfile` (HP, speed, gold, bulwark), `RunHooks` (blink, last stand, echo), the miniboss and boss definitions (`game/run/boss_defs.json`, `Boss`), the four-slot `BuildState` with replacement arithmetic and finalise, the hero-pool ability draft with replacement cards, `DraftActions` (reroll/banish/lock/finalise), the cleric's nine-row kit, `ClassRegistry` + `classes.json` (wizard 90 HP / cleric 110 HP with three innates each), the hero-select screen and class-aware `Main.start_run`, `MetaProgress` (payouts, 1.5^level costs, `user://` persistence) and the twenty-row `Shop` (sixteen live, four locked).

The **playable** game is still the phase-1 solo slice body: one hero chosen at the select screen, an 84-metre grassy meadow, auto-casting Arcane Bolt, eight draftable imbues, level-up cards and up to 60 outlined enemies from three archetypes. Because Task 7 retired `SLICE_END`, the run clock now counts to 15:00 but nothing stops the player earlier — the run currently has no end until the boss work in Tasks 12 and 20.

**What is wired now:** `ClassKit` turns a class-kit row into an `AbilityDef`; `Main.resolve_cast` dispatches on the emitter kind, so the cleric's mace swings through `CombatWiring.resolve_weapon` and never spawns a projectile, and a blessing applies for its duration; `apply_scroll` stacks a scroll into `RunModifiers`; the timeline events are loaded and dispatched; `_finish` banks gold through `MetaProgress` into an assignable profile path (tests use `user://test_meta_*.json`, so the player's real gold is never touched).

**What the arena does now:** the timeline's seven events all have bodies - a scroll offer at 3/6/9/12:00 appears as a three-button picker over the paused game and the pick stacks into the run; a miniboss at 5:00 and 10:00 and the boss at 15:00 are summoned onto the spawn ring with their own health multipliers; the boss bar shows its name and health; killing the final boss wins the run, and the clock no longer wins at 15:00 by itself. The horde stops spawning while the boss is alive (spec 6.4). `Game/classes/wizard.json` gives the wizard its ten abilities, and `RunModifiers.merge` means a live blessing reaches the cast.

**Build:** `builds/windows/HordeSurvival.exe` was recut on 27 Nov 2026 at 19:06 from `f95b911` (release, embedded pck, 109,456,128 bytes) and boot-checked (`BOOT OK hero_select=true shop=true player=true ability=true spawner=true hud=true gems=true`); a copy sits at `C:\Users\Clintoris\Desktop\Horde Survival.exe`. Export note: the preset's relative `export_path` resolves from `game/`, so pass an absolute path on the command line or the export fails with `Prepare Template: The given export path doesn't exist.`

**XP gems (new):** a kill drops a gem worth 1 (plain), 5 (elite) or 20 (miniboss/boss), coloured green, blue or purple, drawn as one `MultiMeshInstance3D` (`game/run/gem_view.gd`). Gems never expire; inside `pickup_radius()` (2.2 m base, plus the Pickup Range stat and any `pickup_radius_mult` scroll) they are pulled at 9 m/s and banked on contact. `Bounty` scales the payout at the end, not the gem.

**Meta now matters:** `start_run` seeds `build.stats` from `MetaProgress.bonus(stat)`, so a bought level is felt in the next run. The shop opens from the hero screen (`Shop` button), lists 17 live rows plus 3 co-op-locked ones, and saves the profile the moment a purchase is made.

**The meadow loops (new):** the world is a torus of `Torus.SPAN = 360` m — a 72 s lap at the wizard's 5 m/s. Scenery streams in 60 m cells (`WorldStream`, a 5×5 window) from a seed folded into one lap (`Torus.cell_seed`), so walking a full circle brings back the same meadow, and the ground plane follows the player on a world-space shader. Everything (player, enemies, gems, scrolls) wraps together, so the seam is invisible.

**Scrolls are found, not granted (new):** a timeline scroll event drops a hovering `ScrollPickup` 28–40 m out instead of opening the screen; walking inside `pickup_radius()` opens the three-choice screen and consumes it. A miniboss leaves a **tier-2** scroll where it fell. The HUD draws a gold arrow on the frame edge pointing at the nearest scroll while it is off screen (`Hud.edge_point`).

**Scroll polish:** the dropped scroll has a pulsing additive disc on the grass, and the edge arrow carries a whole-metre distance ("34 m") so a player knows whether it is worth the walk.

**What is still missing:** `game/tests/run_probe.gd` exists (a seeded headless bot that walks at scrolls and enemies, takes the first offer every time) but it is **not yet a passing gate**: it pumps `physics_frame` so projectiles land, which makes a 900 s run take minutes, and its first dry run (without the pump) reported `kills=0` because nothing that moves in `_physics_process` ever moved. Treat it as a diagnostic until it has an asserted contract and a runtime a CI could afford. `PLAYTEST.md` is also unwritten (Task 26).

Work in `D:\Deepseek Workspaces\horde survival` on `milestone/fifteen-minute-run`. The Codex task opened in a separate empty directory at `C:\Users\Clintoris\Documents\ChatGPT\Horde Survival`. The Git repo and the Godot project are on D:.

Use the [original handoff](HANDOFF.md) for the approved design history, tuning details and open design questions. The [approved design](docs/superpowers/specs/2026-11-16-horde-survival-design.md) §12 and the original handoff §8 record the owner's decision to ship the first playable solo and move live co-op to phase 2. The [original plan](docs/superpowers/plans/2026-11-16-vertical-slice.md) retains its earlier co-op wording and supplied the order and test contracts for Tasks 18–20; it is complete.

## Run and verify

Godot is `4.7.2.stable.official.ed1daf0bf` at `D:\GameDev\bin\godot.cmd`. Use the PowerShell commands below from the Git root. Run the import after a fresh checkout and after introducing a new `class_name`.

```powershell
godot --headless --path game --import
godot --headless --path game --script res://tests/run_all.gd
godot --headless --path game --script res://tests/boot_check.gd
godot --path game
```

Expected test output is `TESTS 226 passed 0 failed` and `BOOT OK player=true ability=true spawner=true hud=true`. Expect no Godot errors or warnings. The suite can show a green count if a test aborts after its first assertion, so check the full output. The boot probe loads the configured scene and waits for `scene_changed`.

Move with WASD, arrows or the left stick. Use the mouse or focus and confirm to choose a card. The 30-second timer picks a safe upgrade automatically. **F6** cycles eligible imbues in debug builds, including before Arcane Bolt level 10.

## Windows executable

Double-click `D:\Deepseek Workspaces\horde survival\builds\windows\HordeSurvival.exe`. This local Windows x64 release embeds its game data and excludes test scripts. The release uses the standard Godot 4.7.2 Windows export template. F6 is available when running a debug build from Godot.

The executable booted and exited cleanly in a standalone headless smoke check. The binary is gitignored. To recreate it from the repo root with the matching Godot export templates installed, run the following.

```powershell
New-Item -ItemType Directory -Path builds/windows -Force | Out-Null
godot --headless --path game --export-release "Windows Desktop"
```

## Changes saved on the branch

| Task | Implementation commit | Verification |
| --- | --- | --- |
| 18 | `9e269df` — Arcane Bolt, projectile visuals, damage, kill rate and imbue resolution | RED 82/1, GREEN 86/0 |
| 19 | `eaecf74` — XP drafts, tree pause, manual picks, auto-picks, queued drafts and all eight level-10 imbues | RED 86/2, GREEN 88/0 |
| 20 | `6909fbd` — default arena, movement, camera, HUD, stat application, run end, restart and boot probe | RED 88/2, GREEN 90/0 |

## Meadow and combat update

- [Main](game/scenes/main.gd) links casting, collision, XP and player upgrades. [Arcane Bolt](game/combat/projectile.gd) sweeps a 0.18 m sphere against enemy bodies each physics step. It stops on the first live enemy and applies the element chosen when it was launched. It can miss if the target leaves the path. Lightning's secondary bolts are visual tracers for the chain damage.
- [Enemy attacks](game/combat/enemy.gd) show a ground marker during wind-up, lock their facing, and check the indicated strike area against the wizard's body at impact. Each archetype has its own wind-up, reach and cooldown. The wizard can slide along enemy bodies while moving.
- [The meadow](game/scenes/meadow.gd) has a 42 m playable radius with a winding path, wind-swept grass, wildflowers, mossy rocks and a treeline. Decorations are collision-free scenery. [The spawner](game/combat/spawner.gd) keeps enemies 16–22 m from the wizard and on the meadow side of the treeline. The cap remains 60. At cap, enemies over 29 m away can free their places for fresh spawns without awarding XP. The orthographic camera follows the wizard from a 49-degree angle.
- [Actor models](game/visuals/actor_models.gd) use original low-poly meshes. The wizard carries a staff, with a pointed hat, robe and cloak. Bone Raiders are armed skeletons, Bramble Hounds are four-legged hunters, and Briar Guards are heavy stone opponents. [ActorVisual](game/visuals/actor_visual.gd) shares the pose code and model meshes. The wizard and enemies each have idle, locomotion and attack poses; movement speed drives the stride. The wizard remains the only implemented playable class.
- [Hit geometry regressions](game/tests/test_hit_geometry.gd) cover a bolt hitting the first body, a target leaving the flight path, a successful dodge during wind-up and a single hit on a player who stays in reach. The movement and spawn tests also exercise the animated stride and the wider arena's spawn boundary.

## Meadow verification

- The full suite passed with 95 tests and the default arena boot probe passed. The rebuilt standalone Windows release also started and exited cleanly.
- A seeded scripted run using normal movement, collisions, XP and drafts reached 5:00 with 100 HP, 170 kills and Arcane Bolt level 14. It drafted Poison at 2:42. The script steered to stay in casting range while kiting. Human difficulty and physical controller input remain unverified.
- In a four-second uncapped 1080p render sample on the RTX 4070, the meadow with 60 active enemies cleared the 60 FPS target. It averaged about 823 FPS with a 3.15 ms 95th-percentile frame time. The local QA scripts, render captures and logs are in the ignored `.superpowers/qa-meadow/` directory.

## Original slice details
- [Combat wiring](game/scenes/combat_wiring.gd) reads the [element table](game/ability/data/elements.json) through a cached `ImbueEffects` instance. Fire burns, Poison stacks damage over time, Ice slows movement and attacks, Lightning hits up to two neighbours within 6 m, Light boosts damage to undead, and Death executes below 10% remaining health. Water and Acid apply timed, tinted statuses. Interactions for Soaked and armour reduction for Corroded are deferred. The full design also contains Fire spread, Death drain and advanced recipes for later implementation.
- [The card deck](game/cards/card_deck.gd) derives the imbue pool from Arcane Bolt's `hit` event. At level 10 or above, an unimbued Bolt adds one randomly selected compatible imbue to each three-card draft. First imbue wins. The six offered generic stats affect movement, maximum health, cast speed, damage, crit chance and crit damage. Critical chance is a real per-cast roll and caps at 50%. Capped ability cards display their actual level gain.
- [The XP pool](game/progress/xp_pool.gd) retains the default `10 + 8 × (level − 1)` curve. The five-minute slice uses a `0.5` curve multiplier and still grants one XP per kill. The faster curve lets the short run reach imbue territory. The HUD uses the same scaled threshold. Each crossed XP threshold earns a separate draft, including multi-kill batches during a pause.
- [The HUD](game/ui/hud.tscn) shows elapsed time, health, XP, Arcane Bolt level and active imbue. Ending the run closes any outstanding draft and freezes the arena. The result screen can reload the current scene while paused.

## Original grey-box verification

- A fresh archive of `6909fbd` imported cleanly. The complete suite and default-scene boot probe passed.
- A scripted playthrough using the regular movement actions and XP progression reached **5:00** with **68 HP**, **139 kills**, a peak of **60 enemies** and **Arcane Bolt 13**. It drafted Poison at about **3:23**. It used a seeded card draw and scripted kiting.
- An uncapped five-second Vulkan Forward+ sample at **1920 × 1080** with **60 chasing enemies** on the RTX 4070 averaged **1,507.5 FPS** with **1.0 ms** 95th-percentile frame time. Health was raised only in this rendering probe to keep all 60 enemies present. The same probe exercised a real key event for movement, camera follow, all eight F6 imbues, keyboard focus and selection, the 5:00 result and keyboard restart.
- The rendered arena, draft and result screens were inspected. Local scripts, screenshots and logs are in `.superpowers/qa-2026-11-18/`, which is ignored by Git.
- The standalone two-process localhost ENet smoke passed. The host recorded one join and leave, the client printed one connection, and both exited 0 with empty error logs.
- Physical gamepad input and human balance playtesting remain open. The scripted run verifies the progression and end conditions for its seed.

## Issues resolved during integration

| ID | Fix |
| --- | --- |
| D41 | The plan called `ElementTable.effect` as a static method. The hit resolver now accesses the table instance through `ImbueEffects`. |
| D42 | The combat tests now distinguish Poison's values from Fire's and check Lightning's two-hit cap, visual targets and Death's strict threshold. |
| D43 | Multiple XP thresholds in one batch now queue one draft each. Every draft must resolve before simulation resumes. |
| D44 | The deck's Fire-only imbue was replaced with eligibility derived from the ability's event kinds. |
| D45 | Replaced the plan's automatic movement with actual player input, a follow camera and a visible arena. |
| D46 | Added a defeat result at zero health, a reusable restart path and reliable pause state on run end. |
| D47 | Added controller-focusable cards, visible hover details and a countdown. Checks exercise the real view, model and selection signal. |
| D48 | The original XP curve made level-10 imbues hard to reach in five minutes. The slice uses the half-scale curve while the generic pool retains its baseline. |
| D49 | Upgrade card faces now show the awarded level gain at the level-15 cap. |
| D50 | The run-ending latch dismisses an active draft and ignores any later pick callback. |

The [test log](docs/testing-results.csv) records the red and green runs. [Test results](docs/testing-results.md) and [the progress chart](docs/testing-progress.png) are generated from that CSV by [testing_report.py](tools/testing_report.py).

The untracked `game/tests/scratch_probe.gd` existed before this work. It is a local experiment outside the `test_*.gd` discovery pattern and was left out of the commits.

## Next milestone

Phase 2 is the live two-player flow. Start from a dedicated plan for host/join and player input, host-owned run state, snapshots, shared XP, draft lockstep, 30-second auto-pick and disconnect handling. The solo arena does not call the existing `RoomCode`, `Transport`/`EnetTransport`, `Snapshot`, `SessionModel` or `RunHost` foundations. The two-process smoke in [the game README](game/README.md) covers only the localhost transport handshake. Keep the current solo path usable as the integration proceeds.
