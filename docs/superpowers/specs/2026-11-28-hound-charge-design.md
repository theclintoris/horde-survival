# Hound charge — design

**Date:** 2026-11-28
**Status:** implemented (2026-11-28); revised (2026-11-29) — the crouch now runs
the target down and the lunge is 12.0 m/s (see "Revision: the run-up"). The
revision moved two numbers in the table below and corrected four claims in the
prose that never matched the shipped code.
**Amends:** 2026-11-28-enemy-behaviours-design.md (the hound stops being a
surrounder)

## Intent

The hound is supposed to be the fast, punishing threat. In play it is the
easiest body on the field: at 4.05 m/s it is slower than the player (5.0), so
it can only ever land a bite on a player who stands still, and its ring/stalk/
dart cycle makes it hover at 4 m until you stop.

Make it hunt: faster than you in a straight line, and able to commit to a
telegraphed charge that hits hard, misses wide, and leaves it skidding.

## Goals

- A hound that is not stuck behind a ring: it closes on a moving player.
- A readable charge: crouch and ground marker for 0.35 s, then a committed
  lunge in the direction it was facing when the wind-up ended.
- A charge that can be dodged by stepping aside, and that overshoots when it
  misses, so a clean dodge ends with the hound past you and turning around (the
  punish window). A landed lunge stops at the strike reach instead of running
  through you.
- Guards keep the ring. Skeletons keep the mindless chase. Three behaviours,
  three shapes.
- Still O(1) per body, still headless-testable, still no pathfinding.

## Non-goals

- No new archetypes, no recolours, no new shader or mesh.
- No hitbox or collision-damage model: the charge lands through the existing
  `strike_reaches` check, exactly like a bite.
- No changes to raider, guard or boss numbers.
- No aggro/pack coordination: each hound charges on its own clock.

## Numbers

| | Old | New |
|---|---|---|
| Hound hunt speed | 4.05 | **5.4** (player 5.0) |
| Charge range (trigger) | — | **5.5 m** |
| Charge wind-up | — | **0.35 s**, still closing at hunt speed |
| Lunge speed / time | — | **12.0 m/s for 0.6 s** (≈7.2 m of reach) |
| Charge damage | — | **1.5x** a bite (8.25) |
| Skid after lunge | — | **0.5 s**, no steering (a dead stop) |
| Cooldown after charge | — | **1.2 s** before the next wind-up |

A straight-line runner is now caught. The trigger is 5.5 m, and the 0.35 s crouch
closes 5.4 against 5.0, which is 0.14 m of relative gain: continuous arithmetic
puts the gap at ~5.36 m on commit. The tick order measures 5.44 m instead,
because the crouch begins on the frame the hound stops hunting and that frame
does not move it while the target runs 0.083 m. The lunge then closes
12 - 5 = 7 m/s for 0.6 s, 4.2 m, leaving 1.24 m uncapped — inside the 1.48 m hit
bubble (0.68 strike offset + 0.42 strike radius + 0.38 body radius), so the pass
would end inside the body. It ends earlier: the hit lands at 1.4767 m, 0.567 s
into the lunge, and that is what the `_pursue` simulation test measures.

A landed lunge stops at the strike reach, ~1.4-1.5 m from the target's centre,
rather than running through it: `_land_charge` sends the body straight to SKID.
It only overshoots — ends up past you and has to turn — when it misses. The
trigger is inside the 7 m the camera shows clearly, so the crouch is visible
before the hit arrives.

## The cycle

`CLOSE → WIND-UP → LUNGE → SKID → CLOSE`

- **CLOSE** — chase the target at 5.4 m/s. If it is inside strike reach and
  the bite is off cooldown, the existing bite path wins: nobody gets to run
  past you while you stand in its face.
- **WIND-UP** — keep chasing the target at the hunt speed (so the crouch is a
  telegraph, not a pause), keep tracking it with `_facing`, show the existing
  strike marker and a crouched `motion` pose, count 0.35 s down. The heading is
  still unlocked for the whole crouch: it is the dodge window.
- **LUNGE** — lock the direction at the end of the wind-up and sprint along it
  for 0.6 s. Each step, if the target is inside `strike_reaches(offset, locked)`,
  deal `1.5 * _damage` once and go straight to SKID.
- **SKID** — no steering, **velocity returns ZERO from its first frame**, then
  CLOSE after 0.5 s. The body does not glide to a stop; it dead-stops and stands
  there for the full 0.5 s. Expect that to read as a brief stun in playtest (it
  is the punish window, but it may look like the hound has crashed).

If the lunge ends without a hit (you stepped aside), it skids anyway and has to
turn — that is the reward for reading the crouch.

`_facing` follows the locked charge direction during the lunge so the strike
marker and `strike_reaches` disagree with the body's aim on purpose: the hit is
tested against where the charge was aimed, not where you are now.

## What changes in code

- `Enemy.configure` — hound row gets `_charges = true`, `_surrounds = false`,
  new speed, and the charge numbers. Guard row untouched.
- `Enemy.Phase` — three new states: `WINDUP`, `LUNGE`, `SKID`.
- `steer_velocity` — a `_charges` branch before the ring branch: runs the
  cycle above and returns the lunge velocity while charging. Damage is dealt in
  `_pursue` (one explicit call, next to the existing bite start) so the decision
  function stays free of side effects other than its own timers.
- Nothing in the raider, boss, spawner or `strike_reaches` paths changes.

## Tests migrate, they do not get deleted

The ring is now owned by guards only, so the ring tests that used to build a
hound now build a guard (the CLOSE/HOLD/DART tests,
`test_a_guard_backs_out_even_when_it_is_still_in_reach`,
`test_a_finished_swing_sends_a_guard_back_out_to_its_ring`,
`test_a_retreating_guard_turns_to_walk_away`). The hound suite is these nineteen
tests:

- `test_a_hound_closes_at_charger_speed_out_of_charge_range` — at 9 m it hunts
  at 5.4 m/s;
- `test_a_hound_winds_up_inside_charge_range` — at 5.0 m it enters WINDUP with
  0.35 s on the clock and **keeps closing at 5.4 m/s straight at the target**,
  with the heading still unlocked;
- `test_a_fleeing_target_is_run_down_and_lunged_once` — drives the real
  `_pursue` (in the tree, so `move_and_slide` has a physics space) against a
  target running directly away at 5.0 m/s: the crouch closes to 5.44 m, the
  lunge lands exactly one hit near its end inside the 1.48 m bubble and ends in
  SKID. On the old numbers this test measured a 7.33 m gap at commit, no hit at
  all, and 3.73 m left at the lunge's end;
- `test_a_sidestep_off_the_locked_line_beats_the_lunge` — stand still through
  the crouch, then step perpendicular at 5.0 m/s once the lunge commits: no hit
  that pass, and it still ends in SKID;
- `test_the_charge_starts_at_five_and_a_half_metres_but_not_five_point_five_one`
  — 5.5 m crouches, 5.51 m keeps hunting;
- `test_a_wind_up_ends_in_a_lunge_along_the_locked_heading` — the crouch expires
  into a 12.0 m/s run along the heading it held at commit;
- `test_a_lunge_does_not_turn_when_the_target_moves` — the target moves to
  (6, 0, -1) mid-lunge and the heading does not turn;
- `test_a_lunge_beside_a_target_in_bite_reach_keeps_the_lunge` — a target at
  (1.0, 0, 0.2) sits inside bite reach off the committed line during LUNGE: the
  lunge keeps its velocity and its clock keeps falling, so the body cannot
  freeze mid-pass;
- `test_a_lunge_in_reach_hits_once_and_skids` — at 0.7 m the pass lands one 8.25
  hit and enters SKID;
- `test_a_missed_lunge_skids_without_damage` — with the target 6 m off the line
  the pass still skids and deals nothing;
- `test_a_skidding_hound_cannot_begin_a_bite` — with the target at 0.7 m during
  SKID no bite starts and `_skid_left` keeps falling to CLOSE at 0.5 s;
- `test_the_charge_waits_out_the_bite_cooldown` — a bite cooldown blocks the
  crouch;
- `test_the_charge_cooldown_is_armed_at_commit_and_holds_off_the_next_wind_up` —
  the commit frame arms 1.2 s; 1.1 s later 0.1 s is left and there is no crouch;
  five frames past the end of the skid it is still chasing, and six frames
  later — 1.283 s after the commit — the next crouch is up. The test asserts
  the first crouch frame after 1.2 s, not the instant the clock expires;
- `test_a_landed_charge_arms_the_bite_cooldown` — a landed charge sets the 0.64 s
  bite cooldown;
- `test_the_lunge_lands_one_hit_through_pursue` — one `_pursue` frame during
  LUNGE lands exactly one hit, stops the body and enters SKID on the locked
  heading;
- `test_a_target_in_bite_reach_cancels_the_wind_up_and_bites` — a target that
  walks into 0.76 m during WINDUP cancels the crouch and the hound bites for
  5.5 instead;
- `test_the_hound_charge_numbers_are_the_spec_numbers` — pins every number in
  the table above (8.25 is pinned as a literal in the landed-lunge test), and
  that a hound no longer owns a place on the ring
  (`_surrounds == false`);
- `test_a_boss_hound_chases_and_never_winds_up` — a hound reconfigured with
  `make_boss` keeps the direct chase at 5.4 m/s, at 5.0 m and for 30 frames, and
  never enters WINDUP;
- `test_a_hound_promoted_mid_skid_starts_clean_and_bites` — a hound promoted by
  `make_boss` while in SKID drops the stale phase, the charge clocks, the locked
  heading and the in-flight swing, then chases and bites again.

## Open questions for the human

- Charge at 1.5x bite damage, or the same as a bite? (1.5x is the proposal.)
- Hound at 5.4 m/s — fast enough to feel hunted, slow enough to outrun in a
  straight line for a while? The alternative is 5.6.

Both were settled by the approving human: 1.5x stays, and 5.4 is the number.

## Implementation notes

Shipped in `game/combat/enemy.gd` (`_charge_velocity`, `_land_charge`,
`_enter_skid`) against the tests in `game/tests/test_enemy_modes.gd`. Every
number in the table above shipped unchanged: 5.4 / 5.5 m / 0.35 s / 12.0 m/s
for 0.6 s / 1.5x / 0.5 s / 1.2 s. Decisions made while building:

- `configure()` clears all twelve charge fields for every row before the
  `match`, so only the hound row turns a charge on and a reconfigured body
  cannot inherit one.
- The "bite wins inside reach" early-out is skipped during LUNGE and SKID.
  Those two states must run their clocks to the end; otherwise a target that
  stepped off the line but stayed in bite reach would freeze the lunge (or the
  skid) forever. In `_charge_velocity` the guard keeps the lunge velocity (or
  the skid's zero) instead of returning early, and in `_pursue` the bite start
  itself is refused while `_phase == Phase.SKID`, because the skid's zero
  velocity is exactly the shape the bite start looks for. A skid ends in CLOSE
  after its full 0.5 s and can bite again from the next frame.
- The commit frame already returns the lunge velocity: the sprint starts on the
  frame the crouch ends, so the wind-up is exactly 0.35 s, not 0.35 s plus a
  frame. `_charge_velocity` therefore returns `_charge_dir * _charge_speed`
  from inside the WINDUP branch on the frame it expires.
- `_facing` is re-locked to `_charge_dir` each lunge frame in `_pursue`, so the
  strike marker and rig point down the committed line while the hit test uses
  that same line.
- `make_boss` resets the transient state: `_phase` to CLOSE, `_attack_elapsed`
  to -1.0, the charge clock, cooldown, skid clock and locked heading to zero,
  plus the 0.64 s bite cooldown to zero and `_facing` back to `Vector3.BACK`. A
  boss never runs the charge branch, and the SKID guard refuses to bite, so a
  hound promoted mid-skid would otherwise sit in SKID forever with the skid
  clock never ticked — no charge to finish and no bite to escape it. The two
  late additions are the same class of bug: a promoted body could wait up to
  0.64 s before its first bite, and would start the fight looking the wrong way.

## Revision: the run-up (2026-11-29)

The first ship had the crouch stand still. That made the cycle net an even
5.0 m/s against a player holding run, so the lunge never closed the last
~3.65 m and the hit bubble (1.48 m) was never reached — the hound lost to a
straight line, which is the one thing it exists to punish. The owner's fix:

- **The crouch now closes at the hunt speed.** `_charge_velocity` returns
  `to_target * speed` during WINDUP instead of `Vector3.ZERO`, so the same
  `speed_scale` and chill that slow a hunt also slow the run-up. The strike
  marker remains the telegraph; the run-up means the crouch plays a walking
  stride rather than a planted pose, so the marker does more of that work than
  it used to. The heading still locks on the commit frame, so the sidestep is
  still a real dodge.
- **The lunge is 12.0 m/s for 0.6 s** (was 11.0), which closes 4.2 m on a
  5.0 m/s runner — enough to leave 1.24 m uncapped at the end, inside the
  bubble, though the reach ends the pass at 1.4767 m before that.

Four measured caveats, recorded so the prose stops overclaiming:

1. **A landed lunge stops at the strike reach.** `_land_charge` sends the body
   to SKID on the hit, so it stops ~1.4-1.5 m from the target's centre. The old
   "overshoots by about a metre when the player holds still" claim was false:
   the overshoot only happens on a miss.
2. **The skid is a dead stop, not a glide.** SKID returns `Vector3.ZERO` from
   its first frame and holds for 0.5 s. "Velocity bleeds to zero over 0.5 s" was
   never true. In playtest this may read as a stun; that is the intended punish
   window, but it is worth watching with fresh eyes.
3. **A landed lunge travels about 4 m of its reach.** Starting from the 5.5 m
   trigger the hound covers ~4.2 m before the hit ends the pass (the measured
   hit in the simulation test lands at 1.48 m, i.e. right at the bubble's edge
   and ~0.57 s into the 0.6 s lunge). The 7.2 m figure is the reach if nothing
   is hit.
4. **The lunge is not slowed by `speed_scale`, chill, or time-warp zones.**
   `_charge_dir * _charge_speed` ignores `effective_speed()` on purpose: the
   lunge is a committed physical leap, and the crouch is where zone-slowing
   bites. This is a deliberate commitment, not an oversight, and it needs the
   spell-zone owner's blessing — a hound that ignores a slow field mid-lunge is
   a balance statement about those zones, not just about the hound.
