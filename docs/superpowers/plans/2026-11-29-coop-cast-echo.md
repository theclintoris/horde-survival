# Co-op cast echo — implementation plan

Spec: `docs/superpowers/specs/2026-11-29-coop-cast-echo-design.md`
Baseline: HEAD `da6616e`, clean-tree suite `TESTS 834 passed 0 failed`.
Engine: `D:\GameDev\bin\godot.cmd`. Suite: `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`.

Rules that keep biting:

- The repo is shared with other sessions. Commit explicit paths only. Never
  `git add -A`, `checkout`, `reset` or `stash`.
- A new `class_name` needs one `--import` before the suite sees it.
- Tests extend `RefCounted` (`TestCase`); never `add_child` in a test; use
  `TestCase.track`.
- Do not round-trip UTF-8 through PowerShell 5.1.
- A test that cannot fail is worse than none; prove each new test by mutation.

## Task 1 — the message and the host's echo

Commit message: `feat: echo every resolved cast to the guests`

**`game/net/coop_protocol.gd`**

- `const KIND_CAST := "cast"` beside the other kinds.
- `kind_of(msg)` returns it.
- New:

```gdscript
static func cast_message(seq: int, member: int, ability: String, origin: Vector3,
        aim: Vector3, target: Vector3, radius: float, reach: float,
        duration: float, delay: float, element: String, tick: float) -> Dictionary
```

  Writes `kind`, `tick`, `seq`, `member`, `ability`, `origin`/`aim`/`target` as
  `Vector3`s (Snapshot already encodes them elsewhere in this file), the four
  floats and the element string.

- New `static func cast_row(msg: Dictionary) -> Dictionary`: returns `{}` unless
  every field is well typed — `seq`/`member` ints, `ability`/`element` strings
  (element ≤ 24 chars), the three vectors, and `radius|reach|duration|delay`
  passing `is_number`. Clamps radius and reach to `0.0..60.0`, duration `0.0..30.0`,
  delay `0.0..10.0`, and returns the normalized fields plus the clamped numbers.
  The guest calls only this; no other validation lives in the guest.

**`game/scenes/main.gd`**

- `var cast_seq := 0` near the run state.
- In `start_run`, reset `cast_seq = 0` beside `_finished = false` (`main.gd:501`),
  above `spell_zones.clear()` (`:510`). There is no `spell_fx.clear()` there, and a
  restart is a scene reload, so a fresh `Main` starts at 1.
- In `_play_cast`, immediately after `spell_fx.play(...)` **inside** the
  `if is_instance_valid(spell_fx):` block, and **before**
  `if not HALO_TINTS.has(id): return`, call `_echo_cast(member, id, ctx)`. After the
  halo block would echo only zeal and swiftness.
- New:

```gdscript
## Tells the guests what this machine just staged. Visual only: the guest replays
## the recipe and never resolves it.
func _echo_cast(member: PartyMember, id: String, ctx: Dictionary) -> void:
```

  Returns when `coop_host == null or coop_host.transport == null`, when `member`
  is null, or when `_finished`. Otherwise `cast_seq += 1`, then
  `coop_host.transport.send(0, CoopProtocol.encode(CoopProtocol.cast_message(...)))`
  with `origin`, `target`, `aim` from the ctx and the four numbers from
  `ctx["radius"]`, `ctx["reach"]`, `ctx["duration"]`, `ctx["delay"]`.

**Tests — `game/tests/test_cast_echo.gd`**

1. `cast_message` → `encode` → `decode` → `cast_row` gives back the same member,
   ability, vectors (within 1e-4), numbers and element; `kind_of` is `"cast"`.
2. A message with `origin.x = NAN` → `decode` ok but `cast_row` returns `{}`
   (mutate the encoded dictionary directly, not the vector).
3. Host echo count: `Main.new()`, `start_run("wizard")`, `coop_host = CoopHost.new()`,
   `coop_host.transport = _StubTransport.new()`, then `_play_cast(member1,
   ability0, kit_row, Vector3.ZERO, Vector3(0,0,-5), Vector3(0,0,-5))` and assert
   exactly one message whose `cast_row.member == 1` and `ability == "arcane_bolt"`.
   A second `_play_cast` gives `seq` 2 > 1 (monotonic).
4. No transport → zero messages, and `_play_cast` still draws (assert
   `spell_fx.active_effects() > 0`, read before the effects expire on the same frame).
5. A finished run (`main._finished = true`) sends nothing.

`_StubTransport` is a `class` inside the test file extending `Transport`, with
`var sent: Array = []` and `func send(peer: int, bytes: PackedByteArray) -> void:
sent.append(bytes)`.

Verify: suite green; the four existing coop tests unchanged.

## Task 2 — the guest's replay

Commit message: `feat: replay the host's casts on the guest`

**`game/scenes/main.gd`**

- Split `_play_cast` (see `main.gd:1111-1156`) into two:

```gdscript
func _play_cast(member, who, row, origin, target, at) -> void   # validates, builds ctx
func _play_recipe(id: String, caster: Wizard, ctx: Dictionary, halo_seconds := -1.0) -> void
```

  `_play_recipe` holds, unchanged: `caster.cast_at(ctx["aim"], id)`,
  `spell_fx.set_context(ctx)`, `spell_fx.play(SpellRecipes.build(id, ctx) if
  SpellRecipes.has(id) else SpellRecipes.build_weapon(ctx), SpellRecipes.tint_for(ctx))`
  and the `HALO_TINTS` branch — but the timer needs the row and the ability, which
  only `_play_cast` has, so `_play_cast` computes `halo_seconds` (the existing
  `row.get("duration")` / `who.effect_duration()` rule at `main.gd:1151-1156`) and
  passes it. `_play_recipe` sets `caster.rig.set_halo(tint)` whenever
  `HALO_TINTS.has(id)`, applies `halo_time = halo_seconds` only when
  `caster == player and halo_seconds >= 0.0`, and keeps the same "remote casters
  get the light, never the clock" comment. A guest replay passes no
  `halo_seconds`, so it lights the remote body and touches no clock.

- New:

```gdscript
func _replay_cast(member: PartyMember, id: String, origin: Vector3, aim: Vector3,
        target: Vector3, radius: float, reach: float, duration: float,
        delay: float, element: String) -> void
```

  Drops on `_finished`, null member, null `_body_of(member)`, null `spell_fx`, or
  `not SpellRecipes.has(id)`. Builds the ctx (same keys as `_play_cast`, with
  `base_tint` from `SpellRecipes.CLASS_TINTS.get(member.class_id, ...)`), then
  `_play_recipe(id, caster, ctx)`. It must not touch `Abilities`, `health`,
  `blessing`, `runes`, `auras` or `spell_zones`.

- `_on_coop_message` (`main.gd:313`) gains:

```gdscript
CoopProtocol.KIND_CAST:
    if remote and guest != null:
        guest.on_cast(self, msg)
```

- `start_run` resets the echo counters (Task 1's `cast_seq`, plus the guest's
  `last_cast_seq` via `guest.reset_casts()` when a guest is attached).

**`game/net/coop_guest.gd`**

- `var last_cast_seq := -1`
- `func reset_casts() -> void: last_cast_seq = -1`
- `func on_cast(main: Main, msg: Dictionary) -> void`:

```gdscript
var row := CoopProtocol.cast_row(msg)
if row.is_empty(): return
if int(row["seq"]) <= last_cast_seq: return
last_cast_seq = int(row["seq"])
var member := main.party.member(int(row["member"])) if main.party != null else null
if member == null: return
main._replay_cast(member, str(row["ability"]), row["origin"], row["aim"],
    row["target"], float(row["radius"]), float(row["reach"]),
    float(row["duration"]), float(row["delay"]), str(row["element"]))
```

**Tests — `game/tests/test_cast_replay.gd`**

1. Replay draws: `Main.new()`, `start_run("wizard")`, `guest = CoopGuest.new()`
   (attach not needed for this call), craft a `cast_message` for member 1 /
   `arcane_blast` at 4 m; call `main._replay_cast(...)`; assert
   `spell_fx.active_effects() > 0`.
2. Visual only: record `player.health`, `abilities[0].cast_cadence()`/`_cooldown`
   and `build.ability_rows().size()` before and after; assert unchanged, and that
   no `PlacedRune`/zone appeared (`runes.is_empty()`, `spell_zones.count() == 0`).
3. Duplicate seq: call `guest.on_cast(main, msg)` twice; the first draws, the
   second leaves the effect count unchanged (read the count immediately after each
   call, same frame).
4. Blink does not move the local body: `_replay_cast(member 1, "blink", origin,
   aim, target, ...)` leaves `player.position` unchanged while effects play.
5. Malformed input: unknown ability `"not_a_spell"`, member id 99, and a NAN
   radius each produce no effect and no error (assert `active_effects() == 0`).

Verify: suite green; existing coop tests unchanged; no `push_error` in the log
except the known `test_roster_models` line.

## Task 3 — every body's halo fades on its own clock

Review finding: `set_halo` only toggles a mesh, and the only timer was
`Main.halo_time`, which fades `player` alone. So a halo on a remote body never hid
(pre-existing on the host for member 2) and every replayed halo on a guest never
hid (new). Commit message: `fix: let every body's halo fade on its own clock`.

- `game/visuals/actor_visual.gd`: `var _halo_left := -1.0`;
  `set_halo(color: Color, seconds := -1.0)` sets `_halo_left = seconds` and
  `_halo.visible = seconds != 0.0`; in `pose`, inside the existing
  `if _halo.visible` block, decrement when `_halo_left >= 0.0` and hide at 0.
  Remove the `on: bool` parameter (one caller, `main.gd:841`, is deleted).
- `game/scenes/main.gd`: delete `halo_time` (`:110`), its tick block (`:838-841`),
  and the `if caster != player: return` + `halo_time = halo_seconds` tail in
  `_play_recipe`. It ends `caster.rig.set_halo(tint, halo_seconds)`.
- `Main._replay_cast` passes the wire `duration` as `halo_seconds`, so a guest's own
  zeal/swiftness halo is timed like the host's.
- `Main._replay_cast` returns `bool` (true when it played); `CoopGuest.on_cast`
  advances `last_cast_seq` only on true, so a dropped row cannot eat a seq.
- `game/tests/test_cast_effects.gd:52` changes `main.halo_time <= 0.0` to
  `not main.player.rig.halo_visible()` (the field is gone).
- New tests: rig clock (0.5 s → visible at 4 ticks, hidden at 6; `0.0` hides now);
  guest replay of `zeal` for member 2 leaves a halo that fades after `duration`;
  host `_play_cast` for member 2 leaves a halo that fades; an unknown id at seq 3
  followed by a valid id at seq 3 still plays; the wire test now sets `remote` and
  `guest` before `start_run` so its local body is member 2.

## Final

Run the suite; if the shared tree is dirty with another session's work, verify in a
throwaway worktree at the committed HEAD and report that figure. Report the test
count with the delta from 834, the commit, and the remaining honest gap: a guest
still gets no effect while paused mid-cast and a late joiner gets no history.
