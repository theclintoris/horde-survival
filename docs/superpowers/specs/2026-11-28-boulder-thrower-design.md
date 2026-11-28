# Boulder thrower — BRIAR_GUARD

Status: implemented (2026-11-29). `game/combat/boulder.gd` ships the rock and
`game/combat/enemy.gd` the guard's `THROW` phase; the API notes below record what was built.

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
| Stop range (distance to the player) | 6.0 m — inside it the guard plants and throws |
| Throw clock | runs while the guard walks, so the first throw does not wait for a standstill |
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
2.5 m in that time against a contact band 0.74 m wide (the rock's 0.36 m radius
plus the player's 0.38 m), so a strafe clears the band in about 0.15 s and the
whole 1.48 m diameter in about 0.30 s - well inside the 0.39 s the rock spends in
the air.

Thirty guards can be alive at the 240 cap. The in-flight budget is what stops
them carpeting the field: six rocks in the air at once, and a guard whose throw
is refused waits half a second instead of banking it.

## Shape

`game/combat/boulder.gd` — `class_name Boulder extends Node3D`, built in code (no scene).
`launch(origin, target, hit_damage) -> bool` sets the ballistic velocity and spends one
of the six live slots; it returns false when the budget is spent or the rock is already
travelling. A `ShapeCast3D` with `collision_mask = 1` (the player layer) sweeps each
physics frame and only accepts `as Wizard`, calling `take_damage(damage)` so shields and
Sanctuary scaling apply. It lands on the ground or its lifetime and frees itself.
`MAX_LIVE = 6` is enforced by a static `_live` counter with `can_launch()` and, for tests
only, `reset_budget()`.

`game/combat/enemy.gd` — the guard gains `_throws = true` and loses `_stalk`/`Phase.DART`;
`Phase.THROW` is added (the hound keeps `WINDUP`/`LUNGE`/`SKID` for its charge).
The guard's cycle becomes `CLOSE -> THROW -> HOLD -> CLOSE`, with `HOLD -> THROW`
when it is already on its ring:

- `CLOSE`: walk to the slot, as now.
- The throw clock (`_throw_cd_left`) runs in every walking phase, not only in `HOLD`.
  This is the fix for the first cut: a guard that could not stand still (a kiting
  player keeps sliding its slot away) never reached `HOLD` and so never threw at all.
- `STOP`: a guard whose clock is ready and whose distance to the player is within the
  **6.0 m stop range** plants where it stands — it does not need to reach its slot.
  The plant is committed: it throws after the 0.55 s wind-up even if the player leaves
  range, and only the club (a player inside strike reach) cancels it.
- `HOLD`: stand on the ring, watch, and keep counting the clock down. If the player is
  inside strike reach, the existing club swing still happens — melee is the last resort.
- `THROW`: velocity ZERO; after the 0.55 s wind-up, release one boulder aimed at where
  the player stands, set `_throw_cd_left = 3.0` and go back to walking.

The clock drains while the guard walks, so it is never banked: a guard whose
clock has run out and whose slot slid away keeps closing and plants on the first
frame it is inside 6 m, wherever it stands. Moving away from a guard that is
already inside range does not save the player — the plant is committed — but
outrunning the guard leaves it walking with a ready clock, so the first moment
it gets close it throws. That is deliberate pressure and worth a playtest; the
dials are the stop range and the cadence. Distance is measured as plain ground
distance, so a player inside 6 m but behind the guard still gets a throw: the
0.55 s wind-up is spent turning to face them.

Chill and time-warp slow the club (`_contact_cooldown` and `_advance_swing` are ticked by
`attack_rate`) but not the throw: `_throw_cd_left` and `_throw_left` are ticked by the raw
`step`, so a chilled or warped guard throws at full cadence.

Starting a club swing cancels a wind-up. A guard whose throw is refused by the budget
stays in `HOLD` for 0.5 s. The rock is parented to the target's parent (the player's
`Main`), never the spawner, whose `get_child_count()` is the living population. A target
with no parent falls back to the guard's own parent only when that is not a `Spawner`;
with no legal host the throw is refused and retried after 0.5 s.

The boulder's visual is a `LowPolyMesh` faceted rock in the construct's stone
palette, about 0.72 m across, tumbling in flight — built in `_ready`, no assets.

## Tests

Headless, in `game/tests/test_boulder.gd` plus additions to
`game/tests/test_enemy_modes.gd`:

- `test_boulder.gd`: a rock hits a `Wizard` it sweeps and ignores an `Enemy` in its path;
  it tumbles without turning its sweep actor; it frees itself on landing and gives its
  budget back; six rocks fly at once and the seventh is refused; it does not follow a
  target that steps aside.
- `test_enemy_modes.gd`: a holding guard plants in THROW once its clock expires, not
  before; a released rock starts the 3.0 s cadence; the wind-up and cadence are pinned to
  0.55 s / 3.0 s; a real 60 Hz throw releases its rock at the end of the wind-up and the
  second rock waits out the whole cadence; a guard too far out keeps walking with a ready
  clock, while one inside the 6 m stop range plants where it stands; the clock drains
  while it walks; a planted guard throws even when the player runs; it walks again after
  the throw; a slower kite still gets a rock; a refused throw retries in 0.5 s; the rock
  is parented under the player's parent, never the spawner; the club cancels a wind-up
  and still lands; raiders, hounds and bosses never throw.

## Files

- `game/combat/boulder.gd` (new, built in code — no `.tscn`)
- `game/combat/enemy.gd`
- `game/tests/test_boulder.gd` (new), `game/tests/test_enemy_modes.gd`
- `CODEX_HANDOFF.md`

## Open judgement calls

- 12 damage every 3 s per guard may be too punishing when thirty guards ring the
  player; the dials are damage, cadence and the six-rock budget.
- Throwing from 5 m is a short lob, not a long artillery shot. If it reads as
  melee range with a rock, the ring radius (5.0) is the dial — but that changes
  the surround every unit shares.

## Known gap

- Co-op replication sends only the spawner's children (see `game/net/coop_host.gd`),
  and the rock lives under `Main`, so a guest never sees a boulder arrive though
  the hit is authoritative on the host. Replication of the throw is out of this
  slice's scope and belongs with the projectile replication work.
