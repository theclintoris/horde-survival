# Enemy behaviours — design (short)

Date: 2026-11-28, revised 2026-11-29. Status: implemented. The cap (240), the
guard's standoff ring (which now throws boulders — see
`2026-11-28-boulder-thrower-design.md`) and the hound's charge all shipped on
2026-11-28, and the hound's charge was revised on 2026-11-29 (see the hound-charge design's
"Revision: the run-up"). One gap, recorded so this spec is not read as complete:
the spawner draws a bearing only on the player-relative spawn path
(`game/combat/spawner.gd`'s `set_slot` call), so the arena path — which never
calls `configure` at all — keeps the old random stream and the default bearing
of 0. It is test-only, but it means a literal replay of the arena path does not
exercise the bearing code.

## Intent

The horde currently reads as one grinding blob because every body steers to the
same point — the player's centre. The owner wants skeletons to stay mindless
(straight chase) and the other units to *attempt to surround*: the fight should
read as many separate threats, not one mass. The owner also set the field
ceiling to **240** alive at a time.

## Goals

- `BONE_RAIDER` (skeleton) keeps exactly today's behaviour: walk straight at the
  nearest standing player, wind up, swing, repeat.
- `BRIAR_GUARD` takes up a bearing around its target, holds outside melee
  range, throws a boulder from that ring and still swings if the target walks
  into reach — so guards appear as distinct silhouettes at distinct distances
  and different angles. `BRAMBLE_HOUND` no longer rings: it hunts at 5.4 m/s and
  commits to a charge (see the hound-charge design).
- The field holds 240 bodies instead of 300.

## Non-goals

- No pathfinding or obstacle avoidance (the meadow is open ground).
- No new archetypes and no changes to damage numbers: the guard's boulder is its
  club's 12 (see the boulder thrower design).
- Bosses keep the direct chase (a promoted body is meant to be inescapable).
- Skeletons do not spread; their pile is the contrast the surrounders read
  against.

## Constraints

- Up to 240 bodies at 60 Hz: steering must stay O(1) per enemy with no
  neighbour queries.
- Deterministic enough to test headlessly; the suite counts one pass per
  `test_*` method and treats a `SCRIPT ERROR` as a failure.
- Behaviour only runs when the enemy has a valid `target`; bodies a test builds
  without one stay still, as they do today.

## Approaches considered

- **A — bearing slots at melee range.** Each surrounder walks to its bearing at
  strike distance. Cheapest (~30 lines), but every slot sits at melee range, so
  collision still packs the ring into a dense mass. Chosen against: it produces
  "surrounded pile", not "many threats".
- **B — standoff and throw.** Bearing plus a per-archetype standoff ring; the
  unit holds on the ring, throws a boulder from it, still swings inside reach,
  and recovers. Chosen: it is the only one of the three that puts units at
  visibly different distances.
- **C — separation steering.** Repulsion from nearby bodies spreads the crowd
  fluidly, but needs neighbour lookups over 240 bodies per frame and reads as a
  soft blob, not separate threats. Chosen against.

## Design (B)

### Split

`configure()` decides the mode:

| Archetype | Mode | Standoff | Throw | Retreat |
|---|---|---|---|---|
| `BONE_RAIDER` | chase (unchanged) | — | — | — |
| `BRAMBLE_HOUND` | hunt at 5.4 m/s, charge | — | — | — |
| `BRIAR_GUARD` | surround and throw | 5.0 m | 0.55 s wind-up / 3.0 s cadence | 0.70× speed |

`BRIAR_GUARD` is now the only surrounder: the hound owns a charge instead of a
place on the ring (see `2026-11-28-hound-charge-design.md`).

A boss (`is_boss`) always chases. Elites keep their archetype's mode.

### Bearing

The spawner hands each spawned enemy its spawn ordinal; the enemy derives a
bearing `fposmod(ordinal * 2.399963, TAU)` (the golden angle, so consecutive
spawns land far apart on the circle) plus a small random jitter. The bearing is
relative to whichever target the enemy currently pursues, so a co-op party swap
does not need to reassign it. A hand-built enemy (tests, arena mode) defaults to
bearing 0.

### Cycle

1. **Approach** — walk to `target + bearing × standoff`.
2. **Hold** — stand at the slot facing the target and count the throw clock down;
   when it is ready, plant for the 0.55 s wind-up and throw a boulder, then hold
   again for 3.0 s. The first throw comes 1.0 s after arriving.
3. **Recover** — after the swing's follow-through, walk back toward the slot at
   `retreat × speed` while `_contact_cooldown` runs, then hold again.

Two invariants keep it honest:

- **The player always wins the interaction.** If the target is in strike reach
  in any state, the unit strikes, and a club swing cancels a throw wind-up.
  Nobody ignores you while walking to a slot.
- **A unit never walks away while it is able to strike.** Retreat happens only
  in Recover, after a swing, while the strike cooldown runs; a body whose
  cooldown is ready steps in instead.

The attack timer, wind-up, follow-through, status handling and death are
untouched; only the movement decision before a strike changes. `_facing` always
points at the target, because the strike test and the wind-up marker are built
from it. The heading the rig is drawn with is separate: it follows the movement
direction while retreating and the target otherwise, so a withdrawing guard
faces where it is going and a holding one faces you.

### Cap

`Spawner.DEFAULT_CAP` becomes `240`. The existing benchmark already measured 240
bodies (325 fps on the owner's machine), so the headroom claim survives; the
comment and the `CODEX_HANDOFF.md` bullet move to 240.

## What is left to the builder

- Exact thresholds (`at-slot` tolerance, the distance that re-closes to the ring)
  and whether `_facing` should blend rather than snap.
- Whether the ring values above survive a playtest; they are starting numbers,
  stored as per-archetype vars so they can be tuned without re-deriving them.
- Test seams: the movement decision should be callable without
  `move_and_slide` (e.g. a `steer_velocity(step, speed) -> Vector3` split), so a
  headless test can assert a hound walks outward during Recover and a raider
  walks at the player.

## Tests to add

- A raider heads straight at the target; a hound at its slot does not close
  while its cooldown runs.
- A guard holds its ring still while its throw clock runs, then plants and throws.
- A hound whose cooldown is ready moves at the target, then recovers outward.
- Two bodies spawned consecutively get bearings that are far apart.
- A boss hound ignores the cycle and chases.
- `Spawner.DEFAULT_CAP` is 240 and the cap predicate uses it.

## Files

- `game/combat/enemy.gd` — mode, bearing, cycle, steering split.
- `game/combat/spawner.gd` — cap 240, spawn ordinal passed to the enemy.
- `game/tests/test_enemy_modes.gd` — new.
- `game/tests/test_spawner.gd` — cap assertions.
- `CODEX_HANDOFF.md` — the 300-body bullet becomes 240.
