# Hound charge — design

**Date:** 2026-11-28
**Status:** implemented (2026-11-28); no number moved from the table below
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
- A charge that can be dodged by stepping aside, and that overshoots, so the
  hound ends up past you and has to turn around (the punish window).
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
| Charge wind-up | — | **0.35 s**, standing still |
| Lunge speed / time | — | **11.0 m/s for 0.6 s** (≈6.6 m) |
| Charge damage | — | **1.5x** a bite (8.25) |
| Skid after lunge | — | **0.5 s**, no steering |
| Cooldown after charge | — | **1.2 s** before the next wind-up |

At 11 m/s the lunge covers 6.6 m, so a 5.5 m trigger overshoots by about a
metre when the player holds still — the hound does not park itself in your
lap, it runs past and must come back. The trigger is inside the 7 m the camera
shows clearly, so the crouch is visible before the hit arrives.

## The cycle

`CLOSE → WIND-UP → LUNGE → SKID → CLOSE`

- **CLOSE** — chase the target at 5.4 m/s. If it is inside strike reach and
  the bite is off cooldown, the existing bite path wins: nobody gets to run
  past you while you stand in its face.
- **WIND-UP** — stop dead, keep tracking the target with `_facing`, show the
  existing strike marker and a crouched `motion` pose, count 0.35 s down.
- **LUNGE** — lock the direction at the end of the wind-up and sprint along it
  for 0.6 s. Each step, if the target is inside `strike_reaches(offset, locked)`,
  deal `1.5 * _damage` once and go straight to SKID.
- **SKID** — no steering, velocity bleeds to zero over 0.5 s, then CLOSE.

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

The ring is now owned by guards only, so every ring test that currently builds
a hound becomes a guard test (`test_a_hound_backs_out...`,
`test_a_finished_swing_sends_a_hound_back_out...`,
`test_a_retreating_hound_turns_to_walk_away`, the CLOSE/HOLD/DART tests). New
hound tests:

- a hound inside reach bites instead of charging;
- a hound at 5.5 m winds up and stands still during the wind-up;
- a wind-up ends in a lunge along the direction it was facing at commit, even
  if the target moved behind it;
- a lunge that reaches deals one hit and skids;
- a lunge that never reaches skids anyway and does not deal damage;
- a skidding hound does not close, and closes again when the skid ends;
- the charge is blocked while the bite cooldown runs.

## Open questions for the human

- Charge at 1.5x bite damage, or the same as a bite? (1.5x is the proposal.)
- Hound at 5.4 m/s — fast enough to feel hunted, slow enough to outrun in a
  straight line for a while? The alternative is 5.6.

Both were settled by the approving human: 1.5x stays, and 5.4 is the number.

## Implementation notes

Shipped in `game/combat/enemy.gd` (`_charge_velocity`, `_land_charge`,
`_enter_skid`) against the tests in `game/tests/test_enemy_modes.gd`. Every
number in the table above shipped unchanged: 5.4 / 5.5 m / 0.35 s / 11.0 m/s
for 0.6 s / 1.5x / 0.5 s / 1.2 s. Decisions made while building:

- `configure()` clears all twelve charge fields for every row before the
  `match`, so only the hound row turns a charge on and a reconfigured body
  cannot inherit one.
- The "bite wins inside reach" early-out is skipped during LUNGE and SKID.
  Those two states must run their clocks to the end; otherwise a target that
  stepped off the line but stayed in bite reach would freeze the lunge (or the
  skid) forever.
- The commit frame already returns the lunge velocity: the sprint starts on the
  frame the crouch ends, so the wind-up is exactly 0.35 s, not 0.35 s plus a
  frame. `_charge_velocity` therefore returns `_charge_dir * _charge_speed`
  from inside the WINDUP branch on the frame it expires.
- `_facing` is re-locked to `_charge_dir` each lunge frame in `_pursue`, so the
  strike marker and rig point down the committed line while the hit test uses
  that same line.
