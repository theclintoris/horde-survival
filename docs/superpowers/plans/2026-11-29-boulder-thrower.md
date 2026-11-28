# Boulder thrower — implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `BRIAR_GUARD` stops darting into melee and throws a visible, dodgeable boulder at the player from its 5 m ring bearing.

**Architecture:** A self-building `Boulder` node (`game/combat/boulder.gd`) owns the ballistic flight, the player-layer sweep and a global in-flight budget. `Enemy` gains a `Phase.THROW` state: the guard plants, winds up 0.55 s, releases a boulder aimed at the player's position on that frame (no homing), then waits 3.0 s. The dart is retired (`Phase.DART`, `_stalk`, `_stalk_left` deleted); the guard keeps the ring, the club and the retreat.

**Tech Stack:** Godot 4.7.2, GDScript, headless test suite (`D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`). Spec: [../specs/2026-11-28-boulder-thrower-design.md](../specs/2026-11-28-boulder-thrower-design.md).

## Global Constraints

- Windows PowerShell 5.1: write files with `[System.IO.File]::WriteAllText($path, $text, (New-Object System.Text.UTF8Encoding($false)))` and end every file with a newline.
- Run the suite unpiped and read `$LASTEXITCODE` (a pipe corrupts it). A `SCRIPT ERROR` fails the run. Never `add_child` inside a `TestCase` method body that the runner did not expect — tests are plain `RefCounted` objects.
- Another agent session commits in this same tree. Stage only the explicit paths this task names; never `git add -A`, never touch `game/scenes/main.gd`, `game/ability/*`, `game/classes/class_kit.gd`, `game/ui/*`, `game/tests/test_spell_*.gd`, `game/tests/test_icon_set.gd`, `tools/`, or `.superpowers/sdd/CURRENT`.
- Every new `class_name` needs one `--import` run before the suite sees it.
- Test counts are a contract only in `CODEX_HANDOFF.md`, and the count there must be the measured total.
- Suite baseline at plan time: **815 passed, 0 failed**. Expected after Task 1: 821. After Task 2: 827.

## Review Focus

Classes of input a task's own tests must cover, or the reviewer will:

1. **A target that vanishes mid-flight or mid-wind-up** — a freed target must not crash the sweep or the release (null-check `target` and `is_instance_valid`).
2. **A body standing on the launch line** — the rock must ignore enemies entirely and only damage Wizards.
3. **The budget exhausted by concurrent guards** — the seventh simultaneous rock is refused, and the guard that was refused waits 0.5 s rather than throwing immediately.
4. **A player who closes during the wind-up** — the club swing must cancel the throw, and neither clock may freeze.
5. **A guard promoted to boss mid-wind-up** — `make_boss` must clear the throw state so no orphan rock or frozen phase survives the promotion.

---

### Task 1: The boulder actor

**Files:**
- Create: `game/combat/boulder.gd`
- Create: `game/tests/test_boulder.gd`
- Modify: `game/tests/test_case.gd` only if a helper is genuinely needed (prefer not)

**Interfaces:**
- Consumes: `Wizard` (`game/player/wizard.gd`: `take_damage(amount: float)` at :97, `BODY_RADIUS` 0.38 at :10), `Main` for the integration tests (`Main.new()` + `start_run()` pattern from `game/tests/test_hit_geometry.gd:3-10`), `LowPolyMesh.bake() -> ArrayMesh` (`game/visuals/low_poly_mesh.gd:65`).
- Produces: `class_name Boulder extends Node3D`; `static func can_launch() -> bool`; `static func reset_budget() -> void`; `func launch(origin: Vector3, target: Vector3, hit_damage: float) -> bool` (false when the budget is full); `const MAX_LIVE := 6`, `const GRAVITY := 18.0`, `const SPEED := 11.0`, `const RADIUS := 0.36`.

- [ ] **Step 1: Write the failing test first** — create `game/tests/test_boulder.gd` with these tests (helpers: `_main()` copied from `test_hit_geometry.gd:3-10` with `alive_cap = 0`, `_frames(n)`, and `_rock(origin, target, damage)` that instantiates `Boulder.new()`, adds it under `main`, and calls `launch`):

  - `test_a_boulder_hits_a_wizard_it_sweeps`: player at `Vector3(0,0,0)`, rock launched from `Vector3(0,1.2,5)` at the player for 12.0; after 45 frames `main.player.health == 88.0`.
  - `test_a_boulder_ignores_an_enemy_in_its_path`: an enemy (raider, health 100) at `Vector3(0,0,2.5)` between the launch point and the player; after the flight the enemy still has 100.0 and the player took the hit.
  - `test_a_landed_boulder_frees_itself`: launch at the ground 3 m away; after 60 frames `is_instance_valid(rock) == false`.
  - `test_six_rocks_can_fly_at_once_and_the_seventh_is_refused`: `Boulder.reset_budget()`; six `launch` calls returning true; the seventh returns false and `Boulder.can_launch()` is false.
  - `test_a_landed_rock_gives_its_budget_back`: one rock, let it land, then `Boulder.can_launch()` is true again.
  - `test_a_rock_does_not_follow_a_target_that_steps_aside`: launch at the player, then move the player 3 m sideways; the player takes no damage and the health stays 100.0.

- [ ] **Step 2: Run it to see it fail** — `& "D:\GameDev\bin\godot.cmd" --headless --path game --script res://tests/run_all.gd`; expect a parse error (`Could not find type "Boulder"`). That is the RED evidence; record it.

- [ ] **Step 3: Implement `game/combat/boulder.gd`** — self-building node, no `.tscn`:
  - Header doc comment explaining the budget (why six) and the spawner trap (why the parent is the target's parent).
  - `static var _live := 0`, `static func can_launch() -> bool: return _live < MAX_LIVE`, `static func reset_budget() -> void: _live = 0` (tests and draws only; say so in the comment).
  - `_ready()`: build the rock with `LowPolyMesh.new()`, an `oval` about 0.72 × 0.62 × 0.70 in a stone grey (`#8c8a86`) with two smaller darker facets (`#6f6d69`), `bake()` into a `MeshInstance3D`; add a `ShapeCast3D` with `SphereShape3D` radius `RADIUS`, `collision_mask = 1`, `max_results = 8`, enabled false.
  - `launch(origin, target, hit_damage) -> bool`: refuse when `not can_launch()`; `_live += 1`, `_counted = true`; place at `origin` (`global_position` when in tree, else `position`); flat distance `dist`, flight time `t = maxf(dist / SPEED, 0.35)`; `_velocity = Vector3(flat_dir.x * dist / t, (target.y - origin.y + 0.5 * GRAVITY * t * t) / t, flat_dir.z * dist / t)`; `_lifetime = t + 1.0`; `travelling = true`; return true.
  - `_physics_process(delta)`: if not travelling return; `_velocity.y -= GRAVITY * delta`; `motion = _velocity * delta`; sweep `target_position = motion` + `force_shapecast_update()`; for each collider `as Wizard` with `health > 0.0` call `take_damage(damage)` and `_land()`; else `position += motion`, `_lifetime -= delta`; land when `_velocity.y < 0.0 and global_position.y <= RADIUS` or `_lifetime <= 0.0`.
  - `_land()`: `travelling = false`; `queue_free()`.
  - `_exit_tree()`: if `_counted`, `_live -= 1` and clear the flag (a freed rock always returns its budget, even if the run was torn down).

- [ ] **Step 4: Run the suite** — expect `TESTS 821 passed 0 failed` and exit 0. If any boulder test measured the wrong number, fix the implementation, not the assertion, unless the assertion is arithmetically wrong (say which in the report).

- [ ] **Step 5: Commit** — `git add game/combat/boulder.gd game/tests/test_boulder.gd` then `git commit -m "feat: throw a boulder that only the player can feel"`.

---

### Task 2: The guard's throw cycle

**Files:**
- Modify: `game/combat/enemy.gd`
- Modify: `game/tests/test_enemy_modes.gd`
- Modify: `game/combat/boulder.gd` only if Task 1's interface needs a tweak (report it)
- Modify: `CODEX_HANDOFF.md`, `docs/superpowers/specs/2026-11-28-boulder-thrower-design.md`, `docs/superpowers/specs/2026-11-28-enemy-behaviours-design.md`

**Interfaces:**
- Consumes: `Boulder.can_launch()` and `Boulder.launch()` from Task 1; `Enemy._ring_velocity`, `_pursue`, `_update_pose`, `make_boss`, `configure` as they stand at HEAD.
- Produces: `Phase.THROW` (appended after `SKID`); fields `_throws`, `_throw_range`, `_throw_windup`, `_throw_cd`, `_throw_cd_left`, `_throw_left`, `_throw_ready`; `func _release_throw(offset: Vector3) -> bool`; `Phase.DART`, `_stalk`, `_stalk_left` deleted.

- [ ] **Step 1: Write the failing tests first** — in `game/tests/test_enemy_modes.gd`:
  - Migrate `test_a_guard_darts_once_it_is_ready` (`:107-116`) and `test_a_guard_holds_still_on_its_ring_while_it_stalks` (`:141-151`) to the throw: a guard at its ring with `_throw_cd_left = 0.0` enters `Phase.THROW` and holds still; with `_throw_cd_left = 0.5` it stays in `HOLD` and the clock runs down. Delete the `Phase.DART` fixture at `:109`.
  - Add: `test_a_guard_enters_the_throw_when_its_cooldown_expires` (5 m out, `_throw_cd_left = 0.001`, one `_steer` call → `_phase == Enemy.Phase.THROW`, velocity ZERO, `_throw_left` almost `_throw_windup`).
  - Add: `test_a_released_throw_starts_a_three_second_cooldown` (drive to `_throw_ready`, call `_release_throw`, assert `_throw_cd_left == 3.0` **only when the budget accepted**; on refusal assert 0.5).
  - Add: `test_a_club_swing_cancels_the_windup` (guard in THROW with the player inside `strike_reaches`; one `_pursue`-level step leaves THROW and starts the swing, and `_throw_left` does not freeze a swing).
  - Add: `test_a_guard_with_a_full_budget_waits_half_a_second` (build a `Main`, fill the budget with six travelling rocks, add the guard under `main` — not under the spawner — set its target to `main.player`, then call `_release_throw`: it returns false, `_throw_cd_left == 0.5`, and no seventh rock exists).
  - Add: `test_a_boulder_never_lands_under_the_spawner` (a guard parented under `main.spawner` with the player as target; `_release_throw` puts the rock under the player's parent, `Main`, never the spawner — the spawner counts every child as a living body).
  - Add: `test_raiders_hounds_and_bosses_never_throw` (`_throws == false` for raider, hound, and a guard or hound promoted with `make_boss`).
  - Run the suite; expect failures naming the missing `Phase.THROW` / `_throws` members. Record the RED evidence.

- [ ] **Step 2: Implement the cycle in `game/combat/enemy.gd`** (including the dart retirement this time):
  - `enum Phase { CLOSE, HOLD, RECOVER, WINDUP, LUNGE, SKID, THROW }` — delete `DART`; update every `Phase.DART` reference.
  - Delete `_stalk`, `_stalk_left`, and every assignment; `HOLD` no longer waits on a stalk clock.
  - Add the throw fields next to the charge fields, and reset all of them at the top of `configure` (the same "clear first, then match" pattern as the charge).
  - Guard row: `_throws = true`, `_throw_range = 9.0`, `_throw_windup = 0.55`, `_throw_cd = 3.0`, `_throw_cd_left = 1.0`.
  - `_ring_velocity` `HOLD`: tick `_throw_cd_left` down; keep the existing `to_slot.length() > ARRIVE_RADIUS * 2.0` re-close; then `elif _throws and _throw_cd_left == 0.0 and offset.length() <= _throw_range:` enter `THROW` with `_throw_left = _throw_windup`; return ZERO while `THROW` or `CLOSE`'s walk.
  - Add the `THROW` branch: `_throw_left -= step`; when it reaches 0 set `_throw_ready = true` and return to `HOLD`; always return ZERO (planted).
  - `_pursue`: **before** the bite-start gate, `if _phase == Phase.THROW and strike_reaches(offset, _facing): _phase = Phase.HOLD; _throw_left = 0.0` — this is what lets the club win inside reach without freezing a clock. **After** `var desired := steer_velocity(...)`, consume the flag: `if _throw_ready: _throw_ready = false; if not _release_throw(offset): _throw_cd_left = 0.5`.
  - `_release_throw(offset) -> bool`: return false unless `_throws and not is_boss and is_inside_tree()`; spawn `Boulder.new()` under `target.get_parent()` when that exists, else under `get_parent()` (the spawner counts its children as the field population — a rock must never land there); `launch(_place(self) + Vector3.UP * 1.2, _place(target), _damage)`; on success `_throw_cd_left = _throw_cd`; return the launch result.
  - `_update_pose`: during `THROW`, use the wind-up curve `0.5 * (1.0 - _throw_left / _throw_windup)` so the guard visibly gathers the rock.
  - `make_boss`: clear `_throw_left`, `_throw_ready` and set `_phase = Phase.CLOSE` (a promoted boss must never release an orphan rock).

- [ ] **Step 3: Docs** — update the boulder spec (boulder is built in code, not a scene; the guard's cycle is `CLOSE -> HOLD -> THROW -> HOLD`; the dart is gone), the enemy-behaviours spec (guards are no longer darting surrounders; they hold the ring and throw, and the dart state is retired), and `CODEX_HANDOFF.md` (archetype table, suite count, the "no rock under the spawner" rule).

- [ ] **Step 4: Run the suite** — expect `TESTS 827 passed 0 failed`, exit 0. Report the exact printed total (another session's tests move it; the gate is 0 failed).

- [ ] **Step 5: Commit** — `git add game/combat/enemy.gd game/tests/test_enemy_modes.gd CODEX_HANDOFF.md docs/superpowers/specs/2026-11-28-boulder-thrower-design.md docs/superpowers/specs/2026-11-28-enemy-behaviours-design.md` then `git commit -m "feat: stand the stone guard off and throw"`.

### Task 3: stop within range, throw, walk on

**Why.** The first cut gated the throw on `Phase.HOLD`, which a guard only enters within `ARRIVE_RADIUS * 2.0` (0.8 m) of a slot that follows the player. A kiting player slides that slot away faster than the guard's 2.25 m/s, so the guard stays in `CLOSE` forever; the clock only ticked in `HOLD`, so it never even started counting. Reproduced headless: 720 frames with the player walking at 5 m/s and the guard ended with zero rocks thrown and `_throw_cd_left` frozen at 1.00. In a standing-still test it took eight seconds to throw. Owners' rule: *stop moving once close enough, stand until the rock is thrown, then move again.*

**Files.** `game/combat/enemy.gd`, `game/tests/test_enemy_modes.gd`, `docs/superpowers/specs/2026-11-28-boulder-thrower-design.md`, `CODEX_HANDOFF.md`.

**Interfaces.**
- Consumes: the Task 2 throw fields, `_release_throw`, `_ring_velocity`, `_pursue`.
- Produces: `_throw_stop := 6.0` (metres, distance to the player); the clock ticking in every walking phase; the `STOP` trigger; `_throw_range` deleted.

- [ ] **Step 1: Write the failing tests first** — in `game/tests/test_enemy_modes.gd`:
  - Replace `test_a_guard_short_of_its_ring_keeps_walking_with_a_ready_clock` with `test_a_guard_too_far_to_throw_keeps_walking_with_a_ready_clock`: guard 8.5 m from the player, clock ready, still off its slot; assert `_phase == Enemy.Phase.CLOSE`, it walks at `move_speed()` and never plants.
  - Add `test_a_guard_stops_once_it_is_close_enough_to_throw`: guard in `CLOSE`, 5.5 m from the player, `_throw_cd_left = 0.0`; after one `_steer` it is in `THROW` with velocity ZERO.
  - Add `test_a_guard_with_a_running_clock_keeps_walking_inside_the_stop_range`: same geometry, `_throw_cd_left = 0.5`; it stays walking and the clock runs down.
  - Add `test_the_throw_clock_runs_while_the_guard_walks`: guard in `CLOSE` 12 m away with `_throw_cd_left = 1.0`; after 60 physics frames the clock is 0 and it is still walking (nothing to throw at yet).
  - Add `test_a_planted_guard_throws_even_when_the_player_runs`: drive it into `THROW`, then move the player 8 m away and run the wind-up out; exactly one `Boulder` exists (a plant commits).
  - Add `test_a_guard_walks_again_after_it_throws`: after the release, the next frames have it moving again (velocity length > 0) while `_throw_cd_left > 0`.
  - Add `test_a_guard_eventually_throws_at_a_slower_kite`: player walking away at 2.0 m/s, guard chasing; within 6 s one `Boulder` exists.
  - Run the suite; expect failures naming `_throw_stop` (or the old gating) and record the RED.

- [ ] **Step 2: Implement in `game/combat/enemy.gd`**
  - Delete `_throw_range` (field, configure reset, guard row). Add `_throw_stop := 0.0` to the field block and reset block, and set `_throw_stop = 6.0` in the guard row.
  - Move the `_throw_cd_left = maxf(0.0, _throw_cd_left - step)` tick out of the `HOLD` branch and into the top of `_ring_velocity` so it runs in `CLOSE`, `HOLD` and `RECOVER` (but not in `THROW`, where the wind-up clock runs).
  - After the tick, before the `match`: `if _throws and _throw_cd_left == 0.0 and offset.length() <= _throw_stop and (_phase == Phase.CLOSE or _phase == Phase.HOLD): _phase = Phase.THROW; _throw_left = _throw_windup; return Vector3.ZERO`. `_ring_velocity` needs the `offset` (not only the slot direction) — pass it in or recompute `_place(target) - _place(self)`.
  - The `HOLD` branch keeps the re-close/stand logic but no longer triggers the throw; the `THROW` branch keeps its wind-up and returns to `HOLD` (the guard then walks back toward its slot, which is "moving again").
  - Keep the committed plant: once in `THROW`, distance no longer matters; only the club (inside `strike_reaches`) cancels it.
  - `_update_pose` and `_release_throw` are unchanged.

- [ ] **Step 3: Docs** — the boulder spec already states the stop rule (numbers table and the `STOP` bullet); make sure the prose matches what the code does, and update `CODEX_HANDOFF.md` (guard bullet: stop at 6 m and throw from where it stands; suite count).

- [ ] **Step 4: Run the suite** — expect exit 0 with 0 failed; report the printed total.

- [ ] **Step 5: Commit** — `git add game/combat/enemy.gd game/tests/test_enemy_modes.gd CODEX_HANDOFF.md docs/superpowers/specs/2026-11-28-boulder-thrower-design.md` then `git commit -m "feat: stop the stone guard and throw from where it stands"`.
