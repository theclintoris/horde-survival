# Boulder thrower — BRIAR_GUARD

## Intent

The stone construct (`BRIAR_GUARD`, family "construct") is the horde's only ranged
threat: it stands at its ring bearing and throws a big boulder at the player. The
dart-in is gone; the ring is kept.

The user's words: "the stone enemy ... should stand at range and throw a big
boulder at the player", and on close range: keep the ring, throw from the ring.

## Goals

- A guard that holds its 5 m bearing lobs a visible boulder at the player.
- The boulder is dodgeable by moving: it aims where the player stood, and takes
  about a second from decision to impact.
- Every other archetype is untouched: skeletons still chase, hounds still charge,
  raiders and bosses still walk in and swing.
- Nothing in the player's bolt path, the spell zones, or the spawner mix changes.
- Headless-testable, O(1) per guard per frame, no tree-wide scans.

## Non-goals

- No obstacle or line-of-sight checks: a boulder flies over the crowd.
- No target leading or aim prediction: standing still is punished, moving is not.
- No boulder-versus-enemy or boulder-versus-boulder collisions.
- No splash damage, no area impact, no ground marker.
- No new archetype, no spawn-mix change, no audio.
- No change to elite or boss rules; a boss is never a guard.

## Numbers (start points, tuned in playtest)

| Thing | Value |
| --- | --- |
| Guard standoff (ring) | 5.0 m — unchanged |
| First throw after reaching the ring | 1.0 s |
| Throw cadence | 3.0 s |
| Wind-up (planted, facing locked at release) | 0.55 s |
| Boulder speed | 11.0 m/s |
| Boulder gravity | 18.0 m/s² |
| Release height | 1.2 m |
| Boulder radius (hit sweep) | 0.36 m |
| Damage on hit | 12.0 — exactly its club |
| Boulders alive at once, whole field | 6 |
| Retry after a refused throw | 0.5 s |

Time to impact from 5 m is about 0.5 s, so the total warning is roughly one
second: the wind-up, then the rock in the air. A player strafing at 5 m/s covers
2.5 m in that time against a 0.74 m hit width.

Thirty guards can be alive at the 240 cap. The in-flight budget is what stops
them carpeting the field: six rocks in the air at once, and a guard whose throw
is refused waits half a second instead of banking it.

## Shape

`game/combat/boulder.gd` — `class_name Boulder extends Node3D`, its own scene.
`throw_at(origin, target, damage)` sets the ballistic velocity; a ShapeCast3D
with `collision_mask = 1` (the player layer) sweeps each physics frame and only
accepts `as Wizard`, calling `take_damage(damage)` so shields and Sanctuary
scaling apply. It lands on the ground or its lifetime and frees itself.
`Boulder.in_flight` is a static counter with `can_throw()`/release, so the budget
is global and testable.

`game/combat/enemy.gd` — the guard gains `_throws = true` and loses `_darts`;
`Phase.THROW` is added (the hound keeps `WINDUP`/`LUNGE`/`SKID` for its charge).
The guard's cycle becomes `CLOSE -> HOLD -> THROW -> HOLD`:

- `CLOSE`: walk to the slot, as now.
- `HOLD`: stand, watch, count `_throw_cd` down; if the player is inside strike
  reach, the existing club swing still happens — the melee is the last resort.
- `THROW`: velocity ZERO, `_facing` points at the player and **stops tracking at
  release**; spawn one boulder at release; `_throw_cd = 3.0`; back to `HOLD`.

Starting a club swing cancels a wind-up. A guard whose throw is refused by the
budget stays in `HOLD` for 0.5 s.

The boulder's visual is a `LowPolyMesh` faceted rock in the construct's stone
palette, about 0.72 m across, tumbling in flight — built in `_ready`, no assets.

## Tests

Headless, in `game/tests/test_boulder.gd` plus additions to
`game/tests/test_enemy_modes.gd`:

- a holding guard enters THROW when its cooldown expires, and not before;
- the wind-up locks its direction at release, so a moving player is not re-aimed;
- release spawns exactly one boulder and no more while the phase lasts;
- the seventh simultaneous boulder is refused and the guard retries later;
- a boulder sweeps a Wizard for 12.0 and ignores an Enemy it passes through;
- the club still lands inside strike reach, and a swing cancels a wind-up;
- raiders, skeletons and hounds never enter THROW.

## Files

- `game/combat/boulder.gd` (new), `game/combat/boulder.tscn` (new)
- `game/combat/enemy.gd`
- `game/tests/test_boulder.gd` (new), `game/tests/test_enemy_modes.gd`
- `CODEX_HANDOFF.md`

## Open judgement calls

- 12 damage every 3 s per guard may be too punishing when thirty guards ring the
  player; the dials are damage, cadence and the six-rock budget.
- Throwing from 5 m is a short lob, not a long artillery shot. If it reads as
  melee range with a rock, the ring radius (5.0) is the dial — but that changes
  the surround every unit shares.
