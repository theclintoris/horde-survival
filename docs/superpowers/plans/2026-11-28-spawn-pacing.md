# Spawn pacing implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: use the subagent-driven-development skill to
> implement this plan task-by-task. Steps use `- [ ]` checkboxes.

**Goal:** Replace the flat 4-bodies-per-second feed and the 240 ceiling with a
room that starts at ten and doubles every second minute, fills over ~20 s, and
scales with player count. Wire the run clock so the room and the elite roll
actually see the minute.

**Architecture:** Two pure functions on `Spawner` (`ramp_room`, `room_now`) plus
one rate function (`fill_rate`) carry the pacing; `tick` spends a fractional
fill credit so a 0.5/s trickle really is 0.5/s instead of rounding up every
call. `main.gd` assigns `spawner.minute` from the run clock, which also revives
the long-dormant elite roll.

**Tech Stack:** Godot 4.7.2 stable, GDScript, headless GUT-free suite.

**Spec:** `docs/superpowers/specs/2026-11-28-spawn-pacing-design.md`

## Global Constraints

- No new `class_name`, scene or shader.
- Never call `add_child` in a `TestCase`.
- Write files with `[System.IO.File]::WriteAllText` + `UTF8Encoding($false)`.
- Explicit `git add <paths>` only; never `git add -A`.
- Gate on the printed `failed` count (0), never an exact total — a concurrent
  session adds tests in this tree.
- **`game/scenes/main.gd` is dirty from the concurrent session.** Task 2 waits
  until it is clean. Task 1 must not touch, stage or revert it.
- Do not touch `game/ui/*`, `game/classes/class_kit.gd`, `game/tests/test_spell_*.gd`,
  `game/tests/test_icon_set.gd`, `game/tests/test_line_cast.gd`, `game/run/*`,
  `game/ability/*`, `game/visuals/*`, `tools/`, or `.superpowers/sdd/CURRENT`.

## Review Focus

1. **Fractions do not round up into walls.** A 0.5/s trickle must not become
   4/s through `ceil` per tick. Credit must survive intervals and must not bank
   while the room is full (or a full field would burst when the room opens).
2. **The switch semantics survive.** `alive_cap = 0` silences the horde,
   `NO_CAP` (-1) removes the ceiling, `240` is a real ceiling clamped by the ramp.
3. **The ramp is the table.** Room 10 for minutes 0–2:59, 20 for 3–4:59, 40 for
   5–6:59, 80, 160, then the 240 ceiling from 11:00; co-op multiplies the room,
   never the feed rate.
4. **Kill-driven refill still wins.** A high kill rate must outrun the trickle
   and refill a fighting player's field.
5. **No dead clock.** After Task 2, `Spawner.minute` must be assigned from
   `clock.time` every frame, and the elite roll must read it.

### Task 1: The ramp and the fractional fill

**Files:**
- Modify: `game/combat/spawner.gd`
- Modify: `game/tests/test_spawner.gd`

**Interfaces:**
- New consts: `ALIVE_AT_MINUTE_ONE := 10`, `RAMP_HOLD_MINUTES := 2.0`,
  `FILL_SECONDS := 20.0`. Delete `IDLE_RATE`.
- New field: `_fill_credit := 0.0`.
- `func ramp_room(minute_now: float, players := 1) -> int` — pure:
  `steps = int(floor(maxf(0.0, minute_now - 1.0) / RAMP_HOLD_MINUTES))`,
  `room = ALIVE_AT_MINUTE_ONE << steps` (cap `steps` at 8 so a wild minute
  cannot overflow), `return room * maxi(1, players)`.
- `func room_now(players := 1) -> int` — `0` when `alive_cap == 0`; the ramp
  alone when `alive_cap < 0` (NO_CAP); otherwise `mini(alive_cap, ramp_room(minute, players))`.
- `func fill_rate(kill_rate: float, players := 1) -> float` — `0.0` when
  `alive_cap == 0`, else
  `maxf(float(room_now(players)) / FILL_SECONDS, KILL_WEIGHT * kill_rate)`.
  **Corrected after Task 1:** the first implementation divided the *unclamped*
  `ramp_room`, so from minute 11 the trickle was 128 bodies/s instead of the
  ceiling room's 12/s — the ramp overshoots the 240 ceiling, and only the room
  is clamped. Divide `room_now` so a room always opens over ~20 s.
  No `crowd` multiplier: co-op multiplies the room, and kill_rate already
  aggregates every player.
- `spawn_count` is deleted; `should_spawn(kill_rate, alive, delta, players := 1)`
  becomes `room := room_now(players)`; false when room <= 0; else
  `alive < room and fill_rate(kill_rate, players) > 0.0`.

- [ ] **Step 1: Write the new tests red.** Rewrite `game/tests/test_spawner.gd`
      around the new API. Keep the file's style (a fresh `Spawner.new()`, freed
      by hand). Required tests:
      1. `test_the_first_minute_rooms_ten_and_trickles_slowly` — `ramp_room(0.0, 1) == 10`,
         `ramp_room(2.9, 1) == 10`, `fill_rate(0.0, 1)` is `0.5`.
      2. `test_the_ramp_holds_then_doubles` — the table: minutes 3.0, 5.0, 7.0,
         9.0 give rooms 20, 40, 80, 160; `ramp_room(11.0, 1) == 320`;
         `room_now(1)` at minute 11 is 240 (the ceiling clamps the room).
      3. `test_a_crowd_doubles_the_room_not_the_feed` — `ramp_room(0.0, 2) == 20`,
         `room_now(2) == 20`, and `fill_rate(10.0, 2)` is `12.0` (the kill weight,
         not 24).
      4. `test_kill_pressure_outruns_the_trickle` — `fill_rate(10.0, 1) == 12.0`
         at minute 0, and `fill_rate(0.0, 1)` stays 0.5.
      5. `test_the_switches_still_work` — `alive_cap = 0` gives `room_now() == 0`,
         `fill_rate(...) == 0.0`, `should_spawn(...) == false`; `NO_CAP` gives
         `room_now() == ramp_room(...)` and `should_spawn(0.0, 300, 1.0) == true`.
      6. `test_the_field_holds_the_ceiling_at_a_late_minute` — minute 30:
         `room_now(1) == 240`, `should_spawn(0.0, 240, 1.0) == false`,
         `should_spawn(0.0, 239, 1.0) == true`, and `Spawner.DEFAULT_CAP == 240`.
      7. `test_the_minute_drives_the_elite_roll` — `minute = 3.0` gives
         `_elite_chance() == 0.0`; `minute = 7.0` gives `ELITE_SHARE`.
      8. `test_a_trickle_fills_the_room_and_stops` — with a real `enemy_scene`
         and a target, drive `tick(0.25, 0.0, false, 1.0, target)` 400 times at
         minute 0; the spawner ends with exactly 10 children and then stops
         growing. This is the anti-`ceil` test: 4/s would reach 10 in 2.5 s.
      9. Adapt `test_meadow_spawns_near_the_player_at_the_edge`,
         `test_a_spawned_batch_is_handed_spread_bearings` and the pause/interval
         coverage from the current file: set `minute = 20.0` (or 30.0) and a
         kill rate of 10 where a batch of several bodies is needed, and keep
         their assertions about the annulus, archetypes, hp multiplier, target
         assignment, death relay and interval gating.
- [ ] **Step 2: See it fail.** The new API does not exist yet, so the suite
      fails to compile the spawner tests (a parse error is a legitimate red for
      brand-new functions; say so in the report). No other suite file may break.
- [ ] **Step 3: Implement the API.** Add the consts, `_fill_credit`, and the
      three functions above; delete `IDLE_RATE` and `spawn_count`.
- [ ] **Step 4: Implement the fractional fill in `tick`.** Keep the existing
      `_interval_left` gate, the pause/scene/target guards, the straggler
      retirement and the event/child bookkeeping. Replace only the count
      computation: `_fill_credit += fill_rate(kill_rate, players) * SPAWN_INTERVAL`;
      `var credit_count := int(floor(_fill_credit))`; `count = mini(credit_count, MAX_PER_CALL)`;
      `count = mini(count, room_now(players) - alive)`; if `count <= 0`, clamp
      the credit (`_fill_credit = minf(_fill_credit, 1.0)`) and return 0;
      otherwise `_fill_credit -= float(count)` and spawn.
- [ ] **Step 5: Suite green.** Gate: 0 failed, no `SCRIPT ERROR`.
- [ ] **Step 6: Commit.** `feat: pace the horde by the minute with a trickle fill`

### Task 2: Wire the run clock (blocked until main.gd is clean)

**Files:**
- Modify: `game/scenes/main.gd` (one line)
- Modify: `docs/superpowers/specs/2026-11-28-spawn-pacing-design.md` (status)
- Modify: `CODEX_HANDOFF.md` (pacing paragraph; note that elites never spawned
  before this fix)

- [ ] **Step 1: Confirm main.gd is clean.** `git status --porcelain game/scenes/main.gd`
      must print nothing. If it is still dirty from the concurrent session,
      stop and report — do not stash, checkout or revert it.
- [ ] **Step 2: Wire the minute.** Immediately before the `spawner.tick(...)`
      call in the run loop, add `spawner.minute = clock.time / 60.0` with a
      one-line comment saying the ramp and the elite roll both read it.
- [ ] **Step 3: Suite green** (0 failed).
- [ ] **Step 4: Update the docs.** Pacing design status → implemented; handoff
      gains the ramp table summary and records that `Spawner.minute` was dead
      until now, so elites start spawning at minute 6 for the first time.
- [ ] **Step 5: Commit.** `feat: feed the spawner the run clock`

## Verification

- `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`
  prints `TESTS <n> passed 0 failed`, exit 0, no `SCRIPT ERROR`.
- `git show --name-only` on each commit names only that task's paths.
- Deleting the `_fill_credit = minf(_fill_credit, 1.0)` clamp, raising
  `ALIVE_AT_MINUTE_ONE`, or dropping the `room_now` ceiling must each fail a test.
