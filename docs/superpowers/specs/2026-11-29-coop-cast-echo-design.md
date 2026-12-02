# Co-op cast echo — design

Status: approved by the owner (m01069: "Dedicated cast message").
Parent spec: `2026-11-28-spell-animations-design.md`, whose open question this answers.
Scope: a guest must see the visuals and the caster performance of **every** cast in
the run — its own body's and the host's body's. Only visuals.

## What this is

The host already resolves every cast for every member (`resolve_cast_for` runs on
the host for both bodies). The guest never runs ability ticks, so it has no idea
what was cast, where it aimed, or how big it was.

The host now sends one reliable `cast` message per resolved cast. The guest replays
the same recipe and the same body performance from the numbers in the message.

## What this is not

- **Not a simulation.** The guest never calls `resolve_cast_for`, never deals damage,
  never rolls crits, never touches `Ability._cooldown`, never places a rune, zone,
  barrier, aura or blessing. The echo path is a sibling of `_play_cast`, not of
  `resolve_cast_for`.
- **Not predicted.** The host decides whether a cast happens at all (cooldown, target
  in range, pause). A predicted guest-side effect would sometimes show a spell the
  host refused, so the guest waits for the message. Cost: one one-way latency
  (LAN imperceptible; ~40 ms over the internet is visible but honest).
- **Not a state channel.** Nothing in the echo is snapshotted, reconciled or
  replayed on reconnect; it is fire-and-forget for this frame's eye.

## Message

`CoopProtocol.cast_message(seq, member, ability, origin, aim, target, radius,
reach, duration, delay, element, tick) -> Dictionary`

```gdscript
{
  "kind": "cast",
  "tick": float,          # host run clock, for ordering only
  "seq": int,             # monotonic per host session; dedup and replay guard
  "member": int,          # party id (1 host, 2 guest)
  "ability": String,      # spell id, e.g. "mana_lance"
  "origin": Vector3,      # where the body stood
  "aim": Vector3,         # planar facing, target - origin (not normalized; consumers normalize)
  "target": Vector3,      # the point the effect is staged at (may equal origin)
  "radius": float,        # resolved area, already up-ranked
  "reach": float,         # resolved range, already up-ranked
  "duration": float,      # resolved effect duration (0 when none)
  "delay": float,         # telegraph delay (meteor; 0 otherwise)
  "element": String       # imbue element at cast time, "" for none
}
```

`origin`/`aim`/`target` are sent as x/y/z numbers, not engine objects, so the
message decodes without touching the party. Roughly 130 bytes.

`KIND_CAST := "cast"` joins `KIND_STATE/INPUT/OFFERS/PICK/FORCED/BUILD/SUMMARY/HELLO`
and the `kind_of` whitelist. It travels on the reliable channel (`transport.send`),
the same one builds and picks use: a lost echo is a missing spell, which is worse
than a few bytes of retransmit.

## Send site

`Main._play_cast(...)` is the single place that plays a cast (called once by
`resolve_cast_for` after the emitter arm). It gains a sibling call, in that order:

1. validate member/ability/body as today, build the ctx as today;
2. `_play_recipe(id, caster, ctx)` — everything visual, unchanged;
3. `_echo_cast(member, id, ctx)` — host only, no-op when `coop_host == null` or its
   transport is null, or when the run is finished.

`_echo_cast` increments `Main.cast_seq`, builds the message and sends it. It echoes
both members, because the host plays both bodies.

## Replay site

`CoopGuest.on_cast(main, msg)`:

1. `seq <= last_cast_seq` → drop (reconnect replays, duplicate delivery).
2. `member` must resolve through `party.member(id)`; unknown member → drop.
3. every number must pass `CoopProtocol.is_number`, and be clamped: radius 0..60,
   reach 0..60, duration 0..30, delay 0..10; element ≤ 24 chars.
4. `ability` must exist in `SpellRecipes` (`has(id)`); unknown id → drop, never a
   generic weapon slash.
5. `main._replay_cast(member, id, origin, aim, target, radius, reach, duration,
   delay, element)`:
   - `_finished`, null body → drop;
   - own `ctx` with `base_tint` from `SpellRecipes.CLASS_TINTS[member.class_id]`;
   - `_play_recipe(id, caster, ctx)` — the same function the host uses, so a guest
     gets the same beats and the same body performance on the remote body.

Because `_play_recipe` calls `caster.cast_at(ctx.aim, id)`, the remote body performs
the cast on the guest's screen too — the performance travels with the effect.

Halo (`zeal`, `swiftness`): each body's rig owns its own fade clock.
`set_halo(color, seconds)` starts it, `pose(delta)` counts it down and hides the
mesh, and a cast passes the blessing's duration (`-1` = no expiry, `0` = hide now).
The old `Main.halo_time` local clock is gone: it only ever faded the local hero, so
a remote body's halo (the host's view of the guest, and every halo on a guest
screen) used to stay lit forever. The message already carries `duration`, which the
guest passes as `halo_seconds`.

## Pause and teardown

`_tick_numbers` already freezes `spell_fx` while `clock.paused`; a cast that arrives
during a pause is played when the clock resumes alongside every other effect.
`start_run` resets `cast_seq` at `main.gd:501`, beside `_finished = false` (and above
`spell_zones.clear()` at `:510`); a restart in this game is a scene reload, so a fresh
`Main` numbers its first cast 1 again, and the guest's `last_cast_seq` must be reset
in the same place or it will drop the new run's casts forever.

## Failure behaviour

- Old host, new guest: no cast messages arrive; the guest simply sees no effects —
  the current behaviour, no error, no version check.
- New host, old guest: an unknown kind is ignored by the existing whitelist.
- Host missing member data: the guest drops the echo rather than drawing on a null body.
- Guest in a paused/torn-down run: dropped (`_finished` / null `spell_fx`).

## Tests

1. `CoopProtocol.cast_message` round-trips through `encode`/`decode`, `kind_of` is
   `"cast"`, and a NaN coordinate makes `is_number` reject the field (protocol test).
2. Host echo: a `Main` with a stub transport receives exactly one message per
   `_play_cast`, and none when the transport is null.
3. Guest replay: `on_cast` draws beats on the member's body and leaves `health`,
   `Ability._cooldown` and the party untouched; a duplicate `seq` draws nothing the
   second time.
4. Guest replay of Blink does not move the local body (the host's `blink_to` is the
   only mover) and still draws its arrival burst.
5. Unknown ability id and a malformed member id are dropped without effect.

## Out of scope

Guest-side prediction; touch, camera shake and hitstop; replaying a cast into a
journal for late joiners. A late joiner starts with no history, which is correct for
one-shot effects.
