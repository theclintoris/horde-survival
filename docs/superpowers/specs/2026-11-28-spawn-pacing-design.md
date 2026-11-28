# Spawn pacing — design

**Date:** 2026-11-28
**Status:** implemented

## Intent

The field is fed 4 bodies a second no matter what minute it is, so it hits the
240 ceiling about a minute into the run and stays there: a wall of bodies that
follows you instead of a fight that escalates. Early minutes should be quiet and
readable, and the crowd should grow in steps the player can feel.

## Goals

- A small early game: ten bodies in the first minute, not two hundred.
- Steps, not a slope: the room doubles every second minute until the 240 ceiling.
- A doubling step adds half the new room, at a twentieth of the new room per
  second, so a mid-run step fills in ~10 s (20 bodies at 2/s at 5:00). The first
  room of ten trickles at 0.5/s and fills in 20 s. The last step (11:00) is the
  exception: the ramp wants 320 but the field clamps at 240, so it adds the last
  80 bodies at 12/s — about **6.7 s**, not 10.
- Co-op: the room scales with the number of players.
- Fix the dormant minute: `Spawner.minute` is never assigned, so
  `elite_share()` always reads 0 and elites have never spawned. This board wires
  the run clock into the spawner.

## Non-goals

- No new archetypes, no changes to body strength, HP ramp, drop rates or XP.
- No wave banners, no run-length change, no boss logic change.
- No change to the retirement of stragglers or the 240 physics ceiling.

## The ramp

`ramp_room(minute) = 10 << floor(max(0, minute - 1) / 2)`, **deliberately
unclamped** — 320 at 11:00, and 2560 at 30:00 where `RAMP_MAX_STEPS` (8) stops
the shift before it can overflow the int. Only `room_now` clamps it to the hard
ceiling (240). In other words: 10, then the room doubles at 3:00, 5:00, 7:00,
9:00, and the field is full at 11:00.

| Run time | Room per player | Two players |
|---|---|---|
| 0:00–2:59 | 10 | 20 |
| 3:00–4:59 | 20 | 40 |
| 5:00–6:59 | 40 | 80 |
| 7:00–8:59 | 80 | 160 |
| 9:00–10:59 | 160 | 240 (ceiling) |
| 11:00+ | 240 (ceiling) | 240 (ceiling) |

The hard ceiling stays 240 for the whole field even in co-op: `alive_cap` is
still the physics/pacing ceiling the tests and the benchmark reason about, and
the per-minute room is only ever the smaller of the two.

`alive_cap` keeps its existing meaning and switch behaviour: `0` means "no
spawning" (tests), anything else is the ceiling the ramp is clamped by.
`NO_CAP` (-1) drops the ceiling entirely, so `room_now` returns the bare ramp
itself — 10 at minute 0, doubling up to 2560 at `RAMP_MAX_STEPS` (8) — rather
than clamping it to 240.

## The fill

The feed rate becomes the larger of:

- `room / FILL_SECONDS` — the trickle that opens a new room over 20 s, and
- `KILL_WEIGHT * kill_rate` — the refill that keeps a fighting player supplied.

So the first minute trickles 0.5 bodies a second until the room of ten is full,
and a player who is killing fast refills faster than the trickle. The trickle
divides the **clamped** room, so the 11:00 step feeds 240/20 = 12 bodies a
second and covers its last 80 bodies in ~6.7 s rather than the ramp's nominal
10 s. `IDLE_RATE`
(4.0) is deleted; it was the wall. Kill-driven refill also scales naturally with
co-op because `kill_rate()` aggregates every player's kills, which is why the
`crowd` multiplier is removed from the rate and kept only on the room.

## Wiring the clock

The run loop in `game/scenes/main.gd` calls `spawner.tick(...)`. Just before it, set
`spawner.minute = clock.time / 60.0`. That single line makes both the ramp and
the elite roll (minute 6) live. `RunClock.time` already pauses with the game, so
paused time does not advance the ramp.

## Numbers

| Const | Value | Was |
|---|---|---|
| Room at minute 1 | 10 per player | 240 flat |
| Room doubling | every 2 minutes | — |
| Hard ceiling | 240 | 240 |
| Fill window | 20 s | instant (4/s) |
| `IDLE_RATE` | deleted | 4.0 |
| `KILL_WEIGHT` | 1.2 | 1.2 |

## Tests

- the ramp table above, as the pure `ramp_room(minute_now, players)` and the
  clamped `room_now(players)`;
- `alive_cap` 0 and `NO_CAP` still behave exactly as they do today;
- the first minute feeds slower than a body per second, and a full room feeds
  nothing;
- the kill-driven refill still outruns the trickle when `kill_rate` is high;
- `main` assigns the minute: a slice-flow test ticks the arena at 3:05 and past
  6:00 and reads the spawner's minute back, so deleting the assignment fails the
  suite.

## Open question for the human

The doubling is `10 << floor((minute - 1) / 2)`, i.e. the room **holds for two
minutes and then doubles** — 10, 10, 20, 20, 40, 40... The alternative read of
"double every second minute" is 10 at 1:00, 20 at 3:00, 40 at 5:00 — the same
thing. If you meant the room to double *every* minute from 10, say so: that
reaches 240 by minute 6.
