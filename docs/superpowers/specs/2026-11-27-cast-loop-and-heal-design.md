# Cast loop and the healer's kit

Design, 2026-11-27. Owner decided the heal trigger (m00163) and the sustain rules (`HANDOFF.md:2201`).
Everything else here is the builder's call; the calls made after the reviewer pass are listed at the end.

## Intent

The cleric is the healer class. Today he is a mace holder: only slot 0 is ever instantiated as a casting
`Ability`, `Ability.tick` refuses to fire without an enemy in range, `AbilityDef` drops every heal field on
the way out of JSON, and no system owns an aura, barrier or placed rune. A solo cleric has one thing that
works — the mace — and no sustain at all.

This design makes every equipped ability cast, and makes the cleric's healing work under the sustain rules
the owner already decided.

## What exists today (verified)

- `game/scenes/main.gd:186-189` — one `Ability`, built from `build.abilities[0]`. Slots 1-3 are drafted,
  levelled, never ticked. Same for every class.
- `game/classes/class_kit.gd:34-43` — `_def_from_row` projects id, name, emitter, base, cooldown, radius,
  arc. `base_heal`, `duration`, `shield`, `reduction`, `cleanse`, `instant`, `range` never reach runtime.
- `game/ability/ability.gd:22-28` — a cast requires `_nearest(enemies)` to return a live enemy.
- `game/scenes/main.gd:210-229` — `resolve_cast` knows `weapon` and `blessing`; everything else becomes a
  projectile.
- `game/ability/healing.gd` — `Healing.amount`/`cleanses` exist, called only by tests; `CLEANSED` says
  `"chill"` while enemies call the status `"chilled"`.
- `heal_mult` is already a known modifier kind (`game/run/run_modifiers.gd:19`).
- `Wizard` has no shield, no regen, no statuses; the class row's `regen` is read nowhere.
- `game/ui/hud.gd:40` prints the literal `"Arcane Bolt %d"`.
- `game/classes/cleric.json` — nine rows. Absolution (`nova`, radius 7, `cleanse`) has neither `base` nor
  `base_heal`, so under any projection it does nothing.

## Goals

1. Every equipped ability ticks on its own cooldown, for every class. The wizard's slots 2-4 start working as
   a side effect, which `HANDOFF.md:1830` already promises.
2. A heal fires with no enemy present when the HP missing is at least the heal it would actually land
   (owner, m00163). Never overheals, never fires at full HP.
3. Solo sustain matches `HANDOFF.md:2201`: targeted heals hit the cleric at 50% alone, zone heals (aura,
   rune) land in full, regen is the floor.
4. The cleric's inert rows operate: Mend, Warding Light, Hymn of Renewal, Sanctuary, Consecration, Absolution.
5. Levelling a heal grows `heal_mult` on the same 8%/level curve as damage, so the late-game crossover is
   reachable (`HANDOFF.md:2220`: `heal_mult` from ability levels, heal cards, scrolls).
6. The suite proves each of the above and stays green.

## Non-goals

- Party targeting beyond the seam (slice has one body; co-op unwired).
- Enemies applying debuffs to the player. Absolution's cleanse gets a real, tested path, but nothing fills
  it this slice — that is its own feature.
- Emitters this class does not use: `line`, `pull_zone`, `orbit`, `slow_field`, `mobility`, `delayed_strike`.
- The tenth cleric ability (Rally's replacement) — still open.
- Rebalancing. The JSON is the spec; the only number this design adds is Absolution's damage.

## Anti-goals

- A hidden heal multiplier. `heal_mult` is one visible number in the same stack the player drafts from.
- Buttons. Abilities auto-cast; agency is movement (`HANDOFF.md:364`, `:1830`).

## Approaches considered

**A. One `Ability` per equipped slot (chosen).** `Main` keeps an array, rebuilt when the build changes; each
ability emits `cast_fired` and `resolve_cast` is bound to the ability that fired instead of reading one
shared `kit_row`. Matches "all four slots auto-cast", gives the wizard three working abilities, and gives
per-ability levels and imbues a home. Cost: the cast path and the HUD change, and each slot costs a tick.

**B. One instance, definition swapped per tick by urgency.** Cheaper, but three slots stay dead and a heal
competes with the mace for one cooldown — the opposite of the sustain doc. Rejected: it is thrown away as
soon as slot 2 must fire.

**C. Healing as an on-damage hook, no loop.** Mend fires from `take_damage` when ready. One file, but auras,
barriers and runes stay impossible, and the wizard's slots stay dead. Rejected as a local maximum.

## Design

### 1. `AbilityDef` carries the kit

Add `base_heal`, `duration`, `shield`, `reduction`, `cleanse: Array[String]`, `instant`, and project them in
`ClassKit._def_from_row`. Defaults zero/empty so existing rows and tests are unchanged.

**Missing `base`** projects to `0.0`, not to `AbilityDef.base_1`'s 18.0, whenever the row has no `base` key.
A heal row must not deal an accidental 18-damage nova. Consequence: Absolution needs a `base` in
`cleric.json` (see §10), and any other row without `base` stops dealing phantom damage.

**Weapon reach**: `_nearest` uses `range_m`, which no row sets; today the mace targets an enemy 14 m away
and the 2.6 m arc whiffs. `_def_from_row` sets `range_m = area` for `weapon` rows, so the swing only commits
when something is in the arc. Non-weapon rows keep the 14 m default.

### 2. `Main.abilities`

- `var abilities: Array[Ability] = []`, one per `build.abilities` slot; `ability` remains an alias to
  `abilities[0]` so the existing tests, `_unhandled_key_input`, `_draw_offers` and `_sync_build_stats` keep
  their meaning.
- `_sync_abilities()`: reuse instances where the id matches, create/destroy otherwise, set `definition` from
  `ClassKit.definition_for(class_id, id)`, set `level` from `build`, connect `cast_fired` to
  `resolve_cast(index)`. Called from `start_run` and from `_sync_build_stats` (which runs after every card).
- `_sync_build_stats()` applies the build-derived stats (`character_dps`, `damage_bonus`, `crit_chance`,
  `crit_damage`, `cast_speed_multiplier`) to **every** ability, not just slot 0. Without this the wizard's
  new slots cast with zero damage, which would make "slots start working" true only mechanically.
- `tick`: for each ability set `origin`, `apply_modifiers(effective_mods())`, then
  `ability.tick(delta, enemies, context)`.
- `resolve_cast` takes the index and reads that ability's own row. `kit_row` stays as the test seam: when a
  test sets it, it overrides the row for slot 0.

### 3. Trigger — `CastRules`

New `game/ability/cast_rules.gd`, pure and testable:

```
static func wants(def: AbilityDef, cooldown_ready: bool, context: Dictionary) -> bool
```

`context`: `enemy_in_range: bool`, `missing_hp: float`, `landing_heal: float`. Precedence, first match wins:

1. `not cooldown_ready` → `false`.
2. `def.emitter in ["aura", "barrier", "placed_rune"]` → `true`. Persistent effects fire on cooldown; enemy
   presence and HP are irrelevant (this is what keeps Hymn and Consecration independent of the heal trigger).
3. `def.base_heal > 0` → `missing_hp > 0.0 and missing_hp >= landing_heal`, where `landing_heal` is the
   amount `HealMath` says would actually land. Using the landing amount (not the raw base) is what makes
   "never overheal" true for a solo 50% heal.
4. otherwise → `enemy_in_range`.

`Ability.tick(delta, enemies, context := {})`: an empty context reproduces today's behaviour exactly, so the
existing `Ability` tests keep passing. The ability emits `cast_fired` with `target = origin` for a self-cast;
`Main` owns what a cast does, `Ability` owns only whether it is time.

**Persistent cadence**: for a row with `cadence <= 0` and `duration > 0` (Hymn), the ability re-arms after
`duration`, not after 0 — otherwise it emits sixty casts a second. `_cooldown = maxf(cadence(def), def.duration)`.

### 4. `HealMath` — one place that decides the amount

`game/ability/heal_math.gd`:

```
static func mult(class_affinity: float, level: int, mods: RunModifiers) -> float
    # affinity * (1.0 + 0.08 * (level - 1)) * mods.mult("heal_mult")
static func landing(def: AbilityDef, heal_mult: float, missing_hp: float, zone: bool, allies: int) -> float
    # base_heal * heal_mult * factor, clamped to missing_hp
    # factor: zone -> 1.0; allies == 0 -> 0.5 (solo); allies > 0 -> 0.0 (skips self, heals allies)
```

`zone` is true for `aura` and `placed_rune` (standing in your own ground heals you in full — the decided
exception), false for a targeted heal (`nova`). `HealMath.landing` is used by both the trigger and the
resolution, so the two can never disagree. At level 15 with affinity 1.2 the multiplier is 2.544, inside the
2.2-2.6 crossover band in `CODEX_HANDOFF.md:53`.

### 5. Emitter owners in `Main`

- `nova` — damage every enemy within `area() * area_mult` of the origin (reuse `MeleeArc.hits` at 360°); if
  `base_heal > 0`, heal the caster by `HealMath.landing(..., zone = false)`; if `cleanse` is non-empty, strip
  those statuses from the player. Absolution's 20 s cooldown is the only cleanse path.
- `aura` — `Main` keeps one record per id: `{id, radius, time_left, interval, heal, reduction}`. A re-cast
  refreshes `time_left` and never stacks. Each pulse goes through `Aura`; the owner is healed in full while
  inside, and `reduction` applies to incoming damage only while inside. Sanctuary and Hymn both key here.
- `barrier` — `player.shield = maxf(player.shield, shield)` plus a `time_left`; `Main` ticks both down. It
  does not stack into infinity; a second cast refreshes the timer and keeps the larger value.
- `placed_rune` — `PlacedRune` node at the cast position with `radius`, `duration`, `base`, `base_heal`;
  pulses on `Aura`'s interval: damage enemies inside, heal the owner in full inside (zone rule).

Visuals: reuse the low-poly primitives (ring for the rune, dome for the aura, shell tint for the barrier).
Visual work is last and must not gate tests.

### 6. `Wizard`: shield, regen, statuses

- `var shield := 0.0`; `take_damage` subtracts from shield before health; `heal(amount)` clamps to max.
- `var statuses: Array[String] = []` with `apply_status(id)` and `clear_statuses(keep: Array)`; `Healing`
  strips from it. Nothing applies a status to the player yet — the path is real and tested by injection, and
  a producer is a separate feature.
- Regen is ticked by `Main`, not by `Wizard`, so the number has one source:
  `regen = class_row.regen + meta.bonus("Regen")`. No division: `MetaProgress.BONUS["Regen"]` is already in
  HP/s (0.5 per level). Flagged for playtest — at ten levels that is +5 HP/s, which will likely want a
  rescale of the meta stat, not of this formula.
- Cleric's class `regen` is a placeholder (0.3) that the healing pass may raise, per `HANDOFF.md:2211`.
- Aura `reduction` and shield both apply before health.

### 7. `heal_mult`

`HealMath.mult` above. `class_affinity` is the cleric's innate `heal_upgrade_mult` from `classes.json`
(1.20); for classes without it, 1.0. The same value feeds healing, the HUD and the sustain math.

### 8. HUD

Replace the hardcoded `"Arcane Bolt %d"` with the equipped list — `"Mend 3 · Warding Light 1 · Mace 2"` —
with imbues appended where they exist. No new nodes.

### 9. `cleric.json` data fixes

- Absolution gains `"base": 30.0` — it is the "damaging half of Absolution" (`HANDOFF.md:2226`) and without a
  `base` it can never fire. 30 at radius 7 on a 20 s cooldown is a starting number, not a tuned one.
- Absolution's `cleanse` becomes `["burn", "poison", "chilled"]`, matching the status ids enemies actually
  use; `Healing.CLEANSED` changes with it (and `test_healing` follows).

### 10. Tests

- `test_cast_rules.gd` — heal fires at exactly `missing == landing`; not below; not at 0 missing; fires with
  no enemy; barrier/aura fire with no enemy and at full HP; a projectile still needs one; Hymn re-arms after
  its duration, not every frame.
- `test_cast_slots.gd` — a two-ability build ticks both; a card pick grows the array; replacing slot 0
  rebuilds without duplicate connections; every ability receives the build's damage stats.
- `test_heal_solo.gd` — Mend heals the cleric for 50% alone; full inside Hymn's aura; never above max; the
  level curve raises `heal_mult`; a heal scroll raises it too; Absolution cleanses an injected status.
- `test_auras.gd` — Hymn pulses on its interval and heals only inside; a re-cast refreshes and does not
  stack; Sanctuary reduces incoming damage only inside; both expire.
- `test_barrier.gd` — Warding Light's shield soaks before health, expires, refreshes without stacking.
- `test_rune_wiring.gd` — Consecration damages enemies and heals the owner inside, then expires.
- `test_regen.gd` — cleric regenerates at the class rate; wizard at zero; regen stops at the cap and during
  the card screen.
- The existing 267 stay green; `test_run_wiring.gd`'s `kit_row` seam keeps its meaning.

## Order of work

1. `AbilityDef` fields, `CastRules`, `HealMath`, `Ability.tick(context)` — pure, fully tested.
2. `Main.abilities` + `_sync_abilities` + `resolve_cast(index)`; wizard slots start firing.
3. Heal path: Mend, solo 50%, aura/zone rule, `heal_mult` level curve.
4. Regen + shield + statuses on `Wizard`.
5. Barrier, aura, rune owners.
6. HUD list; visuals.
7. Whole suite, then the seeded probe by hand for a feel check.

## Left to the builder

- Nova's damage helper (reuse `MeleeArc` or a sibling).
- `PlacedRune` as a node (preferred: it needs a position and a visual).
- Aura/rune pulse interval: 1.0 s from `Aura`'s default until playtesting says otherwise.
- Whether slot 0's `kit_row` override survives once the suite drives real kits.

## Risks

- `resolve_cast` is the wizard's whole damage path; the existing wiring tests must be green before the cleric
  work starts.
- Four abilities means four nearest-enemy scans per frame; fine at current enemy counts.
- Mend fires the moment damage lands, so a cleric taking chip damage heals on cooldown rather than saving it.
  That is the owner's rule, and it is what makes the late-game crossover measurable.
- Adding `player.shield` and `reduction` creates three damage-soak layers (armour, reduction, shield). The
  order above is the builder's call and must be pinned by `test_barrier`.

## Calls made after the reviewer pass

1. **Level scaling**: `base_heal` stays raw; levels multiply `heal_mult` on the same 8%/level curve as
   `DamageModel.ability_base`. Keeps one visible heal multiplier, and lands at 2.544 at level 15.
2. **Trigger uses the landing amount**, not the clamped `Healing.amount` — the reviewer's catch: at 0 missing
   the old expression was `0 >= 0` and Mend fired at full HP.
3. **Persistent emitters win precedence** over the heal branch, so Hymn and Consecration fire on cooldown.
4. **The solo factor lives in `HealMath.landing`**, used by both trigger and resolution.
5. **Missing `base` projects to 0**; Absolution gets a real `base` in data.
6. **Auras key by id and refresh, never stack**; `cadence <= 0` re-arms after `duration`.
7. **Player statuses get a container and no producer**; cleanse is real and tested, its trigger is a later
   feature. "chill" is corrected to "chilled".
8. **Meta Regen is added directly** (it is already HP/s); its magnitude is flagged for playtest.
9. **Every ability receives the build's damage stats** from `_sync_build_stats`.
