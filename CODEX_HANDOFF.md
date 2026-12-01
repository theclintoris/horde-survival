# Horde Survival — handoff (dfc77d8)

Present-tense status for anyone picking this up cold. Design history lives in `HANDOFF.md`;
this file is "where the work is right now and what to do next".

A fresh, self-contained orientation written 2026-12-01 lives at
`docs/superpowers/handoffs/2026-12-01-handoff.md`; where the two disagree, that one is newer.

## Since this milestone
- **Guards stop and throw from where they stand**: a guard whose throw clock is ready
  plants for a 0.55 s wind-up as soon as it is within 6.0 m of the player, wherever that
  is — it does not wait to reach its ring, because a kiting player slides the ring away.
  The clock runs in every walking phase (`CLOSE`, `HOLD`, `RECOVER`), not only in `HOLD`;
  the first rock is owed 1.0 s of walking after the guard spawns, a released rock starts a
  3.0 s cadence, and a refused throw retries in 0.5 s. The plant commits: leaving range
  does not cancel it, only the club inside its reach does, and after the throw the guard
  walks again. `Phase.DART` is retired — the guard holds, plants and throws, while the
  club still wins inside its own reach (`game/combat/enemy.gd` `_ring_velocity`,
  `_release_throw`).
  The boulder (`game/combat/boulder.gd`) is the horde's only ranged attack: a faceted
  `LowPolyMesh` rock built in code, 6 live at once, 11 m/s at 18 m/s², 12 damage — exactly the
  guard's club. It is spawned under the target's parent (`Main`), **never under the spawner**:
  `game/combat/spawner.gd:105` counts `get_child_count()` as the living population, so a rock
  parented there would count as a body. Design: `docs/superpowers/specs/2026-11-28-boulder-thrower-design.md`.
- **Elements leave a mark**: every hit bursts in its element colour, a Lightning chain draws a jagged
  bolt to each body it jumps to, and a body carrying a status wears a ring at its feet
  (`game/visuals/element_fx.gd`, `game/combat/enemy.gd` `_show_status_ring`). Weapon swings and novas
  now carry the caster's imbue too, so Lightning actually chains off a mace (`game/scenes/main.gd`
  `_imbue_of`).
- **The mace swings**: a weapon or nova cast starts the body's attack pose, so the hero is not
  standing still while the horde dies around him.
- **The field holds 240 bodies**: `Spawner.alive_cap` defaults to `DEFAULT_CAP` (240); `NO_CAP` (-1)
  drops the ceiling so the room is the bare ramp itself (10 at 0:00, doubling up to 2560) and 0
  still means "no spawning". The spawner hands each body its own
  bearing around the player, so guards form a ring instead of queueing in one lane and throw
  from it; hounds ignore
  the ring and hunt, crouching for 0.35 s while still closing, then committing to a 12.0 m/s
  telegraphed lunge (`game/combat/enemy.gd` `_charge_velocity`). The bearing is drawn only on the
  player-relative spawn path (`game/combat/spawner.gd:127-135`, the `set_slot(_spawned)` call inside
  `if player_relative_radius > 0.0`); the arena path — no radius — never calls `set_slot` or
  `configure` at all, so it keeps the scene defaults and its old random stream. That path is
  test-only, but a literal arena replay therefore does not exercise the bearing code.
  A benchmark of the real arena measured 1350 / 878 / 325 / 188 / 33.5 fps at 60 / 120 / 240 / 300
  / 400 bodies on the RTX 4070 (measured with plain raiders, which all chase), so 240 leaves
  roughly five times the headroom the 60 Hz floor needs.
- **A co-op guest sees its own build**: the host mirrors the guest member's rows over a reliable
  `build` frame on every landed card and on join, so the guest's spell bar, levels and imbue
  finally move on its own screen (`game/net/coop_guest.gd` `on_build`, `game/scenes/main.gd`
  `_send_member_build` / `_load_member_build`).
- **The horde escalates instead of flooding**: the room is 10 bodies per player for 0:00–2:59,
  then doubles every two minutes (20, 40, 80, 160) and the field is clamped at the 240 ceiling from
  11:00. The ramp itself is deliberately unclamped — `ramp_room` reads 320 at 11:00 and 2560 at
  30:00 (`RAMP_MAX_STEPS` 8) — and only `room_now` clamps to 240.
  Co-op doubles the room and the trickle follows it: the feed is `room / 20`, so there is no
  separate roster multiplier (the kill-driven term is not multiplied either). A doubling step
  adds room/2 bodies at room/20 a second, so a mid-run step fills in ~10 s; the 11:00 step is
  the exception, because the clamped room is 240 and the step only adds the last 80 bodies, at
  12/s — about 6.7 s, not 10. `Spawner.fill_rate` divides
  the *clamped* `room_now`, so the late ramp cannot trickle 128/s; a fighting player's kill rate
  still outruns the trickle. `Spawner.minute` was never assigned before this, so the elite roll
  read zero forever; wiring the run clock into it means elites begin spawning at 6:00 for the
  first time.
- **The horde scales with the party**: the room is multiplied by the living roster, so two
  players walk a double wave, bounded by the 240-body ceiling.
- **Level-ups are spell aspects now**: each spell authors the aspects it can grow (strength,
  speed, reach, multicast, plus shield/duration/reduction signatures); ranks raise the spell's
  derived level and every number it casts.
- **A level-up shows four cards** — two spell aspects and two stats — with a **25%** roll for a
  new spell (Learn, or Replace keeping 80% of the leaving ranks); at four spells a **Lock in
  spells** button freezes the deck. A branch review then made the two silent aspects bite:
  Sanctuary's reduction and a blessing's duration reach the live run (`game/scenes/main.gd:1036`,
  `:863-870`), and the Reach card previews the field its emitter actually reads.
- The game boots to a **title screen** (`game/scenes/title.tscn`): Play solo, Co-op, Options,
  Quit. Options hold window mode, music/sound volume, damage numbers and reset progress
  (`game/core/settings.gd`, autoload `Settings`, saved to `user://settings.json`).
- **Co-op over a forwarded port** is implemented (host-authoritative 20 Hz snapshots, party of
  two, revives, three deaths each). The owner ran the two-window test and it passed —
  `PLAYTEST.md` records it.
- **A friend can join over the internet without installing anything**: the lobby's address field
  takes `name.playit.gg:12345`, a bare IPv4 or a code (`game/ui/lobby.gd` `parse_destination`),
  and `EnetTransport.join` resolves names. Only the host sets up a tunnel (playit.gg, free);
  the steps are in `docs/INTERNET_PLAY.md`. This provider sits behind CGNAT (two `100.6x` hops),
  so a router port forward cannot work here at all.
- **Sound is synthesised in the repo**: `tools/audio/build_audio.py` writes 29 WAV cues and a
  2:24 looping ambient bed; `game/audio/audio.gd` (autoload `Audio`) plays them on the Music
  and SFX buses. Esc in a run asks before leaving and lands back on the title.
- The HUD shows the equipped spells with a re-arm meter, and floats damage numbers for hits
  dealt and taken (local player only).

## Run it
- Godot **4.7.2** standard build at `D:\GameDev\bin\godot.cmd`.
- Suite: `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`
  → **`TESTS 874 passed 0 failed`**, and the process exits 0 with no leak warnings. Three
  log lines is normal. Nodes a test builds by hand go through `TestCase.track(...)` so the
  runner can free them (`game/tests/test_case.gd` `cleanup`), and the audio director skips
  playback under the headless Dummy driver, which never releases a started stream.
- Boot probe: `... --script res://tests/boot_check.gd` → `BOOT OK title=... solo=true coop=true
  options=true quit=true` then `BOOT OK run hero_select=true player=true ability=true
  spawner=true hud=true gems=true`.
- Play: `D:\GameDev\bin\godot.cmd --path game`, or the exported build.
- Export: `godot.cmd --headless --path game --export-release "Windows Desktop" <ABSOLUTE path>`.
  The preset's relative `export_path` resolves from `game/`, so a relative path fails with
  "Prepare Template: The given export path doesn't exist." Always pass an absolute path.
  Copy the result to `C:\Users\Clintoris\Desktop\Horde Survival.exe` (the game must be closed
  or Windows holds a file lock).

## Where the work is
Branch **`main`**, HEAD **`dfc77d8`**. It contains a playable
single-player run: choose any of the ten classes on the title screen (wizard, cleric, paladin,
knight, rogue, assassin, ranger, sorcerer, necromancer, warlock - the eight new kits are a
first pass and nineteen of their rows wait on systems that do not exist yet), fight a horde in a looping
meadow, collect XP gems, draft cards, hunt scrolls, meet minibosses at 5:00 and 10:00 and the
boss at 15:00, bank gold, and (path exists) buy meta upgrades.

Built and wired this milestone:
- **Looping map** — `game/run/torus.gd` (360 m lap, 60 m cells) + `game/scenes/world_stream.gd`
  (5×5 cell window) + `game/scenes/meadow_kit.gd` (shape recipes). The floor is one 320 m
  plane that follows the player; its shader uses **world-space** coords, and the old
  radial arena vignette was deleted (`8c32a9a`) because it drew a circle in an endless field.
- **XP gems** — `game/run/gem_field.gd` (1 / 5 / 20 tiers, green/blue/purple, pull then contact)
  and `game/run/gem_view.gd` (one `MultiMeshInstance3D`). Pickup Range is a real shop stat.
- **Meta** — `game/progress/meta_progress.gd`: 17 purchasable rows, 3 co-op-locked, tier
  bases A 60 / B 90 / C 130, ratio 1.5, 10 levels each; saves to `user://meta.json`.
  `Main.start_run` seeds `build.stats` from `meta.bonus(stat)`.
- **Scrolls are found** — `game/run/scroll_pickup.gd` drops 28–40 m out, glows, is collected
  inside pickup radius, opens a three-choice offer; the HUD draws an edge arrow with metres.
  Catalogue is 19 rows (13 tier 1, 6 tier 2) in `game/run/run_modifiers.json`.
- **Bosses** — `game/run/boss_defs.json`, `game/run/boss.gd`, summoned from
  `game/run/timeline.json`; horde pauses while a boss lives; the boss owns the ending.
- **Classes** — ten rows in `game/classes/classes.json`, `class_openers.json`, ten kit files
  (cleric has 9 rows), `game/ui/hero_select.tscn` (two-column grid plus a detail panel).
- **Cleric body** — `ActorModels.cleric()` in `game/visuals/actor_models.gd`: mitre, stole,
  wide robe, mace; installed by `ActorVisual.set_model()` when the class is picked.

## What is NOT done (the actual next work)
1. **Tenth cleric ability** — Rally was cut for solo; the class still authors nine rows and
   nothing was chosen to replace it.
2. **A seeded end-to-end gate.** `game/tests/run_probe.gd` is still a manual diagnostic (it
   pumps `main.tick`, so it reports `kills=0`). The suite needs a short gate — about 60 s of
   run with physics frames, asserting kills > 0 and a scroll collected — plus the manual
   full-run tool kept separate.
3. **Damage over time is invisible.** Burn/poison ticks drain `Enemy.tick_statuses` directly and
   print no number; only direct hits float damage numbers.
4. **Aspect balance is untuned.** A focused single spell reaches roughly +124% by 15:00 while a
   spread build falls behind, and the displayed spell level now overstates the damage curve.
5. **Steam lobbies / relay** — the owner wants to release on Steam eventually; the datagram
   layer is provider-shaped so a `Lobby` swap should slot in, but nothing is built.
6. **Element depth** — bursts, chain bolts and status rings ship; per-element behaviour beyond
   that (soak spread, acid pools, death explosions growing) is still rules-only.

## Project rules that keep biting
- Test counts are a contract; the harness counts one pass per `test_*` method.
- A `SCRIPT ERROR` is a failed run even when the summary says passed (`run_all.gd` cannot see
  an error raised after the first assertion).
- A test that cannot fail is worse than none: prove it by mutation in a scratch copy.
- Every plan defect so far was found by an implementer that stopped and said BLOCKED. Fix the
  plan first, then re-dispatch.
- Do not round-trip UTF-8 through PowerShell 5.1 (`Get-Content`/`Set-Content`) or Python
  `write_text`: it rewrites line endings or mangles characters. Use `write_bytes` with `\n`.
- `git add` must include `game/` explicitly: the repo root also holds `docs/` and
  `.superpowers/`.
- Never `add_child` in a `TestCase` — tests extend `RefCounted`.
- New `class_name` needs one `--import` before the suite sees it; the import drops stray
  `.uid` files that must be deleted before committing.

## Maps of the code
- `game/scenes/main.gd` — the whole run: start, tick, casting, events, gold, shop entry.
- `game/progress/build_state.gd` — four slots, stats, imbues, replacement arithmetic.
- `game/cards/` — rarity, card text, deck, auto-pick.
- `game/combat/` — enemy, spawner, damage model, combat wiring, melee arc.
- `game/run/` — torus, world stream (in scenes), timeline, reliquary, scroll pool, pickups,
  hooks, modifiers, boss defs, gem field.
- `game/ui/` — hud, card screen, card view, hero select, shop, draft actions.
