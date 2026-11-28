# Hound charge implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: use the subagent-driven-development skill to
> implement this plan task-by-task. Steps use `- [ ]` checkboxes.

**Goal:** Rebuild the bramble hound as a charger: faster than the player, with a
telegraphed committed lunge that hits hard, overshoots and skids. Guards keep the
surround ring; skeletons and bosses are untouched.

**Architecture:** The charge is a third steering mode inside `game/combat/enemy.gd`,
selected per archetype by `_charges`, exactly like `_surrounds` selects the ring.
`steer_velocity` stays the pure decision seam the tests drive; the one hit the
lunge can land goes through an explicit `_land_charge` called from `_pursue`, so
no test needs a tree, a physics step or a rig.

**Tech Stack:** Godot 4.7.2 stable, GDScript, headless GUT-free suite.

**Spec:** `docs/superpowers/specs/2026-11-28-hound-charge-design.md` (also read
`docs/superpowers/specs/2026-11-28-enemy-behaviours-design.md`, whose hound row
this task supersedes).

## Global Constraints

- No new `class_name`; no new scene, shader or mesh. Reuse the existing strike
  marker and `rig.pose`.
- Never call `add_child` inside a `TestCase`; build bodies with
  `Main.ENEMY_SCENE.instantiate()`, `configure()` and `track()`.
- Tests are the contract: the suite must print `TESTS <n> passed 0 failed` and
  quit 0. A `SCRIPT ERROR` fails the run even when the count is green.
- Write files with `[System.IO.File]::WriteAllText` and `UTF8Encoding($false)`
  (no BOM); `Add-Content -Encoding utf8NoBOM` is unsupported on this machine.
- Stage explicit paths only. A concurrent session keeps committing spell/icon
  work in this tree; never `git add -A`.
- Gate on `0 failed`, never on an exact total: the concurrent session adds tests
  between runs (757 at plan time).
- Do not touch `game/ui/*`, `game/classes/class_kit.gd`, `game/tests/test_spell_*.gd`,
  `game/tests/test_icon_set.gd`, `game/tests/test_line_cast.gd`, `tools/`, or
  `.superpowers/sdd/CURRENT`.

## Review Focus

1. **One hit per lunge.** A lunge that reaches must deal damage exactly once and
   move to SKID. Calling `_land_charge` twice in a row must deal no second hit.
2. **The bite outranks the charge.** Inside strike reach the body stands and
   bites; a player who steps into a wind-up must cancel it, not be lunged at
   from zero distance. No path may leave a body stuck in WINDUP after a bite.
3. **Direction is locked at commit.** Once the lunge starts, moving the target
   must not turn the charge.
4. **Migration completeness.** No test may still assert that a hound holds a
   ring; the raider and boss branches must be structurally unchanged.
5. **No charge without a live target.** A body with `target == null` or an
   overlapping target must not wind up, lunge, or produce NaN.

### Task 1: Hand the ring suite to the guard

The hound is about to stop being a surrounder, so every ring test has to own a
guard before the behaviour changes. Pure test migration: production code is not
touched in this task and the suite must stay green.

**Files:**
- Modify: `game/tests/test_enemy_modes.gd`

**Interfaces:**
- Consumes: `Enemy.Archetype.BRIAR_GUARD`, `Enemy.configure`, `Enemy.set_slot`,
  `Enemy.steer_velocity`, `Enemy._phase`, `Enemy._standoff`, `Enemy._slot_point`.
- Produces: a suite that pins the ring on guards only.

- [ ] **Step 1: Convert the ring tests to guards.** In
      `game/tests/test_enemy_modes.gd`, replace the hound body in each of these
      tests with `Enemy.Archetype.BRIAR_GUARD` and rename the function
      (`hound` → `guard`): `test_a_hound_waits_on_its_ring_while_the_cooldown_runs`,
      `test_a_hound_darts_once_its_cooldown_is_ready`,
      `test_a_hound_falls_back_outward_after_a_swing`,
      `test_a_hound_falls_back_at_the_slower_speed_it_is_given`,
      `test_a_hound_in_reach_strikes_instead_of_falling_back`,
      `test_a_hound_backs_out_even_when_it_is_still_in_reach`,
      `test_a_hound_mid_dart_keeps_chasing_a_fleeing_target`,
      `test_the_ring_moves_with_the_target`,
      `test_a_hound_holds_still_on_its_ring_while_it_stalks`,
      `test_the_ring_puts_a_body_on_its_bearing_in_both_axes`,
      `test_a_finished_swing_sends_a_hound_back_out_to_its_ring`,
      `test_a_retreating_hound_turns_to_walk_away`.
      Keep every assertion identical except the body kind. The guard's standoff
      is 5.0 m and its retreat scale 0.70 — no assertion depends on those values
      except the existing walk-speed test, which already builds a guard.
- [ ] **Step 2: Re-point the two comparison tests.** `test_a_boss_hound_ignores_the_ring`
      becomes `test_a_boss_guard_ignores_the_ring` (same body, `make_boss`
      unchanged). Replace `test_the_guard_holds_a_wider_ring_than_the_hound`
      with `test_the_guard_holds_a_ring_outside_melee_reach`: build one guard,
      assert `guard._standoff > 2.0` and `guard._surrounds`.
      `test_consecutive_bodies_get_far_apart_bearings` keeps its two bodies but
      switches them to guards (bearings come from `set_slot`, not archetype).
- [ ] **Step 3: Run the suite.** `D:\GameDev\bin\godot.cmd --headless --path game
      --script res://tests/run_all.gd`. Expect `TESTS 757 passed 0 failed`
      (or a larger total if the other session added tests) and exit 0. Any
      failure here is a migration mistake, not a behaviour problem.
- [ ] **Step 4: Commit.** `test: hand the ring suite to the guard`

### Task 2: The charge

**Files:**
- Modify: `game/combat/enemy.gd`
- Modify: `game/tests/test_enemy_modes.gd`
- Modify: `docs/superpowers/specs/2026-11-28-enemy-behaviours-design.md` (hound
  row: it no longer rings)
- Modify: `docs/superpowers/specs/2026-11-28-hound-charge-design.md` (status →
  implemented, note any deviation from the numbers)
- Modify: `CODEX_HANDOFF.md` (the bearing paragraph at lines 14-18 must say
  guards ring and hounds charge; the fps sentence at 16-18 gets the caveat
  "measured with plain raiders, which all chase")

**Interfaces:**
- `enum Phase` gains `WINDUP`, `LUNGE`, `SKID` after the existing four.
- New fields: `_charges := false`, `_charge_range := 0.0`, `_charge_windup := 0.0`,
  `_charge_time := 0.0`, `_charge_speed := 0.0`, `_charge_scale := 1.0`,
  `_skid_time := 0.0`, `_charge_cd := 0.0`, plus clocks `_charge_left := 0.0`,
  `_charge_cd_left := 0.0`, `_skid_left := 0.0`, `_charge_dir := Vector3.ZERO`.
- New methods (used by the tests, keep them side-effect-explicit):
  `_charge_velocity(offset: Vector3, step: float, speed: float) -> Vector3`,
  `_land_charge(offset: Vector3) -> bool`, `_enter_skid() -> void`.

- [ ] **Step 1: Write the red tests.** Append to `game/tests/test_enemy_modes.gd`.
      Add an inner damage recorder at the top so a body can be hit without a
      Wizard:

      ```gdscript
      class BiteCounter extends Node3D:
      	var hits := 0
      	var total := 0.0

      	func take_damage(amount: float, element: String = "") -> void:
      		hits += 1
      		total += amount
      ```

      Then the seven tests, each driving `steer_velocity` with a
      `1.0 / 60.0` step (add `_charge_steer(enemy)` next to `_steer` if it keeps
      them readable):

      1. `test_a_hound_closes_at_charger_speed_out_of_charge_range` — hound at
         `Vector3(0, 0, 9)`, target at zero, cooldowns zero: velocity is
         `to_target * move_speed`, length 5.4, phase stays `CLOSE`.
      2. `test_a_hound_winds_up_inside_charge_range` — hound at `Vector3(0, 0, 5)`,
         target at zero: `_steer` returns `ZERO`, `_phase == Phase.WINDUP`,
         `_charge_left` is `_charge_windup`.
      3. `test_a_wind_up_ends_in_a_lunge_along_the_locked_heading` — set
         `_phase = Phase.WINDUP`, `_charge_left = 0.005`; steer: phase `LUNGE`,
         velocity length `_charge_speed` (11.0), velocity dot target-ward ≈ 1.0.
      4. `test_a_lunge_does_not_turn_when_the_target_moves` — phase `LUNGE`,
         `_charge_dir = Vector3(0, 0, -1)`, target moved to `Vector3(6, 0, -1)`;
         steer: velocity still `Vector3(0, 0, -1) * _charge_speed`.
      5. `test_a_lunge_in_reach_hits_once_and_skids` — hound at `Vector3(0, 0, 0.7)`,
         `BiteCounter` at zero, phase `LUNGE`, `_charge_dir = Vector3(0, 0, -1)`,
         `_contact_cooldown = 0.0`. `_land_charge(offset)` returns true, the
         counter recorded one hit totalling `_damage * 1.5`, phase is `SKID`;
         a second `_land_charge` returns false and adds no hit.
      6. `test_a_missed_lunge_skids_without_damage` — same but the counter at
         `Vector3(6, 0, 0)` (far outside reach): `_land_charge` returns false,
         no hits, phase still `LUNGE`; then set `_charge_left = 0.0` and steer:
         phase `SKID` and a subsequent steer returns `ZERO`.
      7. `test_the_charge_waits_out_the_bite_cooldown` — hound at `Vector3(0, 0, 5)`,
         `_contact_cooldown = 0.3`: steer does not enter `WINDUP`; it returns
         the chase velocity at `move_speed`.
- [ ] **Step 2: Run the suite and see red.** The seven new tests must fail for
      the right reason (the hound still chases: no `WINDUP`/`LUNGE` behaviour),
      and no existing test may break. If anything else breaks, the new tests are
      reaching too far.
- [ ] **Step 3: Implement the hound config.** In `configure`, under
      `Archetype.BRAMBLE_HOUND`: `_move_speed = 5.4`, `_surrounds = false`,
      `_charges = true`, `_charge_range = 5.5`, `_charge_windup = 0.35`,
      `_charge_time = 0.6`, `_charge_speed = 11.0`, `_charge_scale = 1.5`,
      `_skid_time = 0.5`, `_charge_cd = 1.2`. Leave the guard row untouched and
      reset every charge field to its default in the guard and raider rows, so
      `configure` stays the single source of truth.
- [ ] **Step 4: Implement the cycle.** Add `_charge_velocity` and dispatch to it
      from `steer_velocity` immediately after the zero-offset guard, before the
      `_surrounds` branch:

      ```gdscript
      if _charges and not is_boss:
      	return _charge_velocity(offset, step, speed)
      ```

      Inside `_charge_velocity`, in this order:
      - `_charge_cd_left = maxf(0.0, _charge_cd_left - step)`.
      - In reach and the bite is ready → `ZERO` (the bite path owns that).
      - `Phase.WINDUP`: `_charge_left -= step`; when it reaches zero, lock
        `_charge_dir = offset.normalized()`, set `_charge_left = _charge_time`,
        `_charge_cd_left = _charge_cd`, phase `LUNGE`; return `ZERO` while the
        wind-up still runs.
      - `Phase.LUNGE`: `_charge_left -= step`; when it expires call
        `_enter_skid()` and return `ZERO`; otherwise return
        `_charge_dir * _charge_speed`.
      - `Phase.SKID`: `_skid_left -= step`; when it expires return to
        `Phase.CLOSE`; always return `ZERO`.
      - `Phase.CLOSE`: if `_contact_cooldown == 0.0`, `_charge_cd_left == 0.0`
        and `offset.length() <= _charge_range`, enter `WINDUP` with
        `_charge_left = _charge_windup` and return `ZERO`; otherwise return
        `to_target * speed`.
- [ ] **Step 5: Implement the hit.** `_land_charge(offset) -> bool` returns
      false unless `_charges`, `_phase == Phase.LUNGE`,
      `_contact_cooldown == 0.0`, the target is valid and
      `strike_reaches(offset, _charge_dir)`. Otherwise it calls
      `target.take_damage(_damage * _charge_scale)` when the target has that
      method, sets `_contact_cooldown = _cooldown`, calls `_enter_skid()`, and
      returns true. `_enter_skid()` sets `_phase = Phase.SKID` and
      `_skid_left = _skid_time`.
- [ ] **Step 6: Wire it into `_pursue`.** After `_facing` is refreshed and
      before `steer_velocity`, call `_land_charge(offset)`. When the
      `desired == ZERO` bite start fires, cancel a pending wind-up first:
      `if _phase == Phase.WINDUP: _phase = Phase.CLOSE` (a player who walks into
      the crouch gets bitten, not lunged at from zero distance).
- [ ] **Step 7: Telegraph it.** In `_update_pose`, when
      `_charges and _phase == Phase.WINDUP`, feed `motion = 0.5 * (1.0 -
      _charge_left / _charge_windup)`. In `_update_strike_marker`, treat
      `_phase == Phase.WINDUP` as telegraphing and use the same progress as the
      urgency parameter. No new nodes, no new shader.
- [ ] **Step 8: Run the suite until green.** Expect `TESTS 764 passed 0 failed`
      plus whatever the other session added; gate on `0 failed`. Confirm no
      `SCRIPT ERROR` in the output.
- [ ] **Step 9: Update the docs.** In
      `docs/superpowers/specs/2026-11-28-enemy-behaviours-design.md`, change the
      hound row to "hunts at 5.4 m/s and charges" and note guards are the only
      surrounders. In `docs/superpowers/specs/2026-11-28-hound-charge-design.md`,
      set status to implemented and record any number that moved. In
      `CODEX_HANDOFF.md`, rewrite the bearing paragraph to match and add the
      raider-only caveat to the fps sentence.
- [ ] **Step 10: Commit.** `feat: hounds charge in a committed lunge`

## Verification

- `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`
  prints `TESTS <n> passed 0 failed`, exit 0, no `SCRIPT ERROR`.
- `git show --name-only` on each commit lists only the paths the task named.
- Task 1's commit changes no production file; Task 2's tests fail when
  `_land_charge`'s skid transition or the locked-direction line is removed.
