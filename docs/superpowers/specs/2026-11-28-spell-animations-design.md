# Spell animations — design (2026-11-28)

## Intent

Every one of the 19 planned spells currently borrows the same visual vocabulary: a
projectile bolt, a gold ground ring, a green dome, a gold shell. Clerics' blessings show
nothing at all, the mace has no arc, and every caster plays the same 0.34 s arm wave
whatever they cast.

The owner wants **spell effects and caster performance for every planned spell**, and the
same treatment for **weapon and physical abilities**. In his words: "do both spell effects
and caster performance. and do the same for weapon and physical ability animations."

The owner also chose approach **3 — motion grammar plus recipes** from the three offered
(per-emitter polish, bespoke per spell, shared motion rigs with a recipe table).

## The assumption stated out loud

Six of the ten wizard spells have **no behaviour**. `Main.resolve_cast_for`
(`game/scenes/main.gd:904`) handles only `weapon`, `blessing`, `barrier`, `aura`,
`placed_rune` and `nova`; `line`, `pull_zone`, `mobility`, `orbit`, `slow_field` and
`delayed_strike` all fall through to the Arcane Bolt projectile path. Mana Lance fires a
bolt, Gravity Well and Time Warp fire a bolt worth 0 damage, Blink fires instead of moving,
and Arcane Orbit fires one bolt every 8 s.

You cannot make a good animation for a beam that is actually a bolt, so **this slice also
implements those six behaviours** (about 250 lines and six tests, section "The six
behaviours"). That is a scope addition beyond "animations" and it is the one thing in this
document you may want to cut. If you would rather ship animation onto inert spells, the
six recipes will be decoration until a later slice.

## What exists today

- Effects are all code-generated primitives and shaders: `ElementFx` (32 pooled bursts,
  48 pooled arcs, 0.28 s / 0.14 s), `BoltImpact` (0.20 s spark), the projectile's bolt and
  trail, `ActorVisual.make_ground_ring` (torus), the aura dome and the barrier shell.
  There is no AnimationPlayer, no skeleton, no particle system, and no imported mesh.
- One caster animation: `ActorVisual.pose(heading, speed, delta, attack)` builds a walk,
  an idle bob and a generic attack (`windup`, `strike`, `follow`) from a single float.
  Only `weapon`, `nova` and the default projectile path even call `Wizard.cast_at`; a
  blessing, barrier, aura or rune cast currently plays **no** caster motion at all.
- The camera sits **24 m back at 49°** (`game/player/camera_rig.gd`). At 1080p the hero is
  roughly 50 px tall, usually seen from behind. Hand detail is invisible; silhouette,
  body motion and the effect layer carry the read. The design keeps that honest rather
  than animating fingers nobody can see.
- One synthesised sound cue per spell already exists in `game/audio/`, played by
  `_cue(who.definition.id, 0.04)` at cast time. The visuals must not add audio.
- Tests: 636 passing. Test count is a contract; a test that cannot fail is worse than none.
- There is no screen shake and no hit-stop anywhere. This slice does not add them.

## Goals

- Every spell in `wizard.json` and `cleric.json` has a distinct effect **and** a distinct
  caster performance, sourced from one recipe table each.
- The mace gets a swing arc and a swing performance; the weapon emitter is generic enough
  that a future weapon row animates without new code.
- The six inert spells do what their rows say.
- A completeness test fails the build if a spell is added without a recipe or a
  performance.
- The frame budget holds at 300 bodies: pooled nodes only, no allocation during a run, no
  shadows, no depth write, no per-node `_process`.

## Non-goals

- No imported art, no rigged meshes, no skeleton, no `AnimationPlayer` resources, no
  `GPUParticles`.
- No screen shake, hit-stop, slow-motion or camera effects.
- No new audio, no new HUD elements, no damage-number changes.
- No balance pass. The behaviours use the numbers already in the class JSONs.
- No netcode change: effects are cosmetic and local; nothing new goes on the wire.

## Architecture

Five new modules, each with one job. No existing file is rewritten; three are extended.

| file | job |
|------|-----|
| `game/visuals/spell_fx.gd` (`SpellFx`) | node with pools of primitive meshes; plays a list of *beats* |
| `game/visuals/spell_recipes.gd` (`SpellRecipes`) | one pure static recipe per ability id: a list of beat dictionaries |
| `game/visuals/move_performance.gd` (`MovePerformance`) | one curve per performance archetype; pure static sampling |
| `game/visuals/zone_visual.gd` (`ZoneVisual`) | persistent ground field visual (gravity well, time warp, meteor telegraph, runes) |
| `game/run/spell_zones.gd` (`SpellZones`) | owns pull/slow/orbit/delayed-strike records and ticks them |
| `game/ability/line_cast.gd` (`LineCast`) | static segment hit test for Mana Lance |

Data flow for one cast:

```
Ability.tick -> cast_fired -> Main._on_ability_cast -> resolve_cast_for
  |- emitter branch (existing)                         <- gameplay
  |- _play_cast(member, who, row, origin, target, at)  <- one new call at the end
        |- SpellRecipes.build(id, ctx)      -> beat list
        |- SpellFx.play(beats)              -> pooled one-shots
        |- caster.cast_at(dir, id)          -> performance on every emitter
  |- SpellZones.add(...) for the four persistent behaviours
```

`SpellRecipes` is pure: no nodes, no tree. That makes the recipe table testable without
a scene, and it keeps the shapes and timing in one readable file instead of buried in
`main.gd`.

`Main` gains two fields (`spell_fx`, `spell_zones`), builds them next to `fx`
(`main.gd:528`), ticks them on the same clamped step as `_tick_auras`/`_tick_runes`
(`main.gd:1729`), and clears them on run teardown like `auras`/`runes`.

## The beat language

One beat is one primitive appearing, moving, growing and fading. The recipe is the list.
A beat is a Dictionary:

| key | meaning |
|-----|---------|
| `shape` | `ring`, `disc`, `dome`, `beam`, `orb`, `shard`, `streak`, `glyph`, `rock`, `ghost`, `slash` |
| `delay` | seconds after the cast starts |
| `life` | seconds it lives (fade in over ≤0.06 s, out over the last 40%) |
| `at` | a point name (`feet`, `muzzle`, `target`, `aim_end`, `body`, `overhead`) or a world Vector3 |
| `dir` | `aim` for beams/streaks (oriented), otherwise omitted |
| `size` | metres (radius for rings/discs/orbs, length for beams/streaks) |
| `grow` | final scale multiplier over `life` (default 1) |
| `rise` | metres travelled up over `life` |
| `spin` | degrees per second around Y |
| `alpha` | peak opacity (default 0.85) |
| `arc` | degrees of opening for `slash` |
| `tint` | `spell` (the spell's own colour), `element` (imbued colour), or a Color |

Motion modes are the four arithmetic cases above (`grow`, `rise`, `spin`, plus `delay`); a
beat never needs bespoke code. Anything that looks like it does — the meteor falling, the
blink afterimages, the gravity well's inward spiral — is a beat with `rise` negative or a
line of beats at computed points, and the recipe computes those points from `ctx`.

`SpellFx` pools one node per shape (ring 8, disc 6, dome 3, beam 4, orb 10, shard 12,
streak 8, glyph 4, rock 2, ghost 6, slash 4: 67 nodes total, all hidden). A beat takes a
free node from its shape's pool, is ticked in one loop, and is returned when its life
ends. Two caps protect the frame: at most **12 concurrent effects**, and when a shape's
pool is empty the beat is skipped rather than allocated. `active_effects()` and
`skipped_beats()` are exposed for tests and the probe.

Visual style, to match the world: unshaded, alpha-blended, no shadows, no depth write,
`MSAA 2x` (already on). One new shader `game/shaders/spell_glow.gdshader` with a per-instance
`glow_color` and a `soft_edge` uniform (discs and domes use it; rings and beams do not),
fading through `GeometryInstance3D.transparency` the way `BoltImpact` already does. Elements
tint: `_imbue_of(member)` wins when present, otherwise the spell's own colour — wizard
`Color(0.55, 0.47, 1.0)` arcane violet, cleric `Color(1.0, 0.86, 0.45)` light gold. The
existing per-element palette in `ElementFx.COLORS` is reused so an imbued Fire Time Warp is
the same red the bolts already use.

## Caster performance

`MovePerformance` holds ten archetypes. Each is a list of keys `(t, part, axis, degrees)`
plus a root offset, sampled with a smoothstep between keys:

| archetype | length | silhouette at the peak |
|-----------|--------|------------------------|
| `point` | 0.30 s | right arm straight forward, left arm out low, torso leans in 6° |
| `thrust` | 0.34 s | both arms forward, body 10° forward, 0.10 m step |
| `slam` | 0.42 s | both arms overhead then down, body dips 0.12 m at the hit |
| `raise` | 0.45 s | both arms up and out, head back, body straightens |
| `guard` | 0.40 s | forearms crossed in front, body crouches 0.08 m, lean back 8° |
| `plant` | 0.38 s | one arm down to the floor, body bows 20°, 0.10 m drop |
| `hold` | 0.50 s | arms out to the sides, body arches 10° back, slow sway |
| `step` | 0.22 s | quick 25° body twist, arms swept back, 0.05 m hop |
| `heavy` | 0.55 s | crouch and windup for 0.5, then release up and forward |
| `swing` | 0.28 s | right arm across the body, torso twists 20° |

The archetypes are written for the right arm and both arms; the wizard's staff lives in
the left hand and the cleric's mace in the right, so a `point` reads as a free hand while
the staff stays planted, and a `swing` reads as the mace. No mirroring table.

`ActorVisual.pose` gains an optional fifth argument: `pose(heading, speed, delta, attack,
move := "")`. When `move` is empty (every enemy, and any caller that has not been updated)
the current generic curve runs unchanged. When it is not empty, the walk and idle bob are
computed first, the generic attack curve is skipped, and the archetype delta is added with
a weight that ramps in over 0.05 s and out over the last 25%, so the pose always returns to
exactly the walk pose. At `t = 0` and `t = 1` a performance contributes nothing.

`Wizard.cast_at(direction, move := "")` stores the archetype's length in `_cast_length` and
the id in `_cast_move`; `move()` passes both to `pose`. `cast_at` keeps its old single-argument
behaviour (`move` defaults to the generic curve) so the ten existing callers and tests are
unaffected until they are updated deliberately.

Every emitter calls it. Today `blessing`, `barrier`, `aura` and `placed_rune` call nothing,
so their caster stands still; the design adds one `caster.cast_at(direction, id)` in
`_play_cast` for the emitters that do not already move the body, and passes the spell id
from the branches that do. The body turns to face the aim only when standing still, which
is exactly `Wizard.cast_at`'s existing rule.

Because the camera is behind, the archetypes favour lateral (`rotation.z`) motion over
forward (`rotation.x`) motion, which foreshortens badly at 49° pitch. Depth comes from body
lean and root offsets, which are visible from every angle. The precise degree signs will be
calibrated against the shot probe — the table above states the intent, the probe pins it.

## Persistent tells

One-shot beats cannot show a ward that lasts 8 s. There are exactly two persistent cases,
and each already has a home:

- **On the body** — aura dome (`set_aura`), barrier shell (`set_barrier`), the new
  **blessing halo** (`set_halo(color, spin)`), and the orbit motes (`set_orbit(radius,
  count, color)`). `ActorVisual` gets two small additions; both are one torus and N orbs
  parented to the rig, so they follow the body and cost nothing per frame.
- **On the ground** — `ZoneVisual` under `SpellZones` for Gravity Well (disc, inward
  motes, tightening ring), Time Warp (pale disc, eight sweeping tick marks), the Meteor
  telegraph (disc plus a ring whose `urgency` reuses `strike_marker.gdshader`), and
  repeated rune pulses. Existing `PlacedRune` visuals stay as they are.

The blessing halo is the one place this design adds a standing status tell: a 0.35 m torus
above the head, tinted per blessing (Zeal gold, Swiftness teal), spinning slowly. At 24 m
that is a readable "I am buffed" dot, which the game currently lacks entirely.

## The moves

Wizard (`game/classes/wizard.json`). "Beats" lists shapes in order; all times in seconds.

| id | behaviour | effect | performance |
|----|-----------|--------|-------------|
| `arcane_bolt` | projectile (exists) | orb at the muzzle growing 0.22→0.5 (0.16), one 1.6 m streak down the aim, cast ring at the feet 0.5→1.4 (0.26); impact stays `BoltImpact` | `point` |
| `arcane_blast` | nova (exists) | feet ring 0.6→4.5 (0.32), flat disc 0.35 alpha under it, six shards thrown outward rising 0.6, a second ring lifting 0.4→1.6 | `slam` |
| `mana_lance` | **line** | 1.2 m thick beam from the muzzle to `aim_end` (14 m), core bright and two thin echo streaks, four shards at the far end | `thrust` |
| `gravity_well` | **pull zone** | cast ring 0.5→5, then the zone disc; six orbs spiral from radius 5 inward to 0.3 over 1.2 s | `hold` |
| `blink` | **mobility** | flash orb at the origin, two `ghost` beats along the path, arrival ring 0.5→3 | `step` |
| `ward` | barrier (exists) | feet ring 0.4→2, six shards rising around the body 0→1.6, then the shell | `guard` |
| `sigil` | placed rune (exists) | glyph ring 0.5→3 spinning up over 0.4, four shards at the rim, ground ring persists on the rune | `plant` |
| `arcane_orbit` | **orbit** | cast flash, then four orbs on a 2.4 m ring following the body for 8 s | `hold` |
| `time_warp` | **slow field** | disc 0.7→5.5, eight tick marks radiating out, a ring contracting 5.5→4.5 over 0.6 | `hold` |
| `meteor` | **delayed strike** | telegraph disc and danger ring at the target for `delay`, a `rock` falling from 22 m to 0 over the last 0.45 s, then feet-scale ring 0.5→7, 12 shards, dome and eight streaks | `heavy` |

Cleric (`game/classes/cleric.json`).

| id | behaviour | effect | performance |
|----|-----------|--------|-------------|
| `mace` | weapon (exists) | `slash` arc ribbon at `arc_degrees` sweeping across the front over 0.12 s, two short streaks, no ring | `swing` |
| `mend` | nova heal (exists) | feet ring 0.5→3, soft disc, eight orbs rising 1.2 m, one ring at 1.6 m rising further | `raise` |
| `zeal` | blessing (exists) | overhead glyph ring spinning up, two orbs at the shoulders, then the gold halo | `raise` |
| `swiftness` | blessing (exists) | three streaks behind the body, feet ring 0.4→1.8, then the teal halo | `step` |
| `warding_light` | barrier (exists) | feet ring 0.5→4, dome brief, six shards outward, then the shell | `guard` |
| `hymn_of_renewal` | aura (exists) | cast ring 0.5→6, three rings rising on a loop while the dome stands | `raise` |
| `sanctuary` | aura (exists) | cast ring 0.6→6 gold, glyph ring at the rim, dome with a brighter floor ring | `hold` |
| `consecration` | placed rune (exists) | glyph ring 0.5→3.5, four shards, a ring pulse each rune tick | `plant` |
| `absolution` | nova (exists) | white-gold ring 0.6→7, 12 shards, dome rising 0→2 m, three rings at staggered heights | `slam` |

Every recipe starts with something at the feet, because the caster is the one point the
player is looking at when the cooldown fires (`_cue` already plays a per-spell sound at
that instant).

## The six behaviours

All six read their numbers from the existing class rows through `Ability`, so Reach,
Strength, Speed, Duration, Multicast and the signature aspects keep working.

**AbilityDef + ClassKit.** Five new exported fields, carried from the JSON rows that
already spell some of them: `line_width` (0.0), `pull` (0.0), `slow` (0.0), `delay` (0.0),
`distance` (0.0). The rows' `pull_strength`, `slow`, `delay` and `distance` and `radius`
for the lance map onto them; `ClassKit._def_from_row` gains the mapping. No JSON edit is
needed.

**line (Mana Lance).** `LineCast.hits(origin, aim, length, half_width, enemies)` — flat XZ
distance from the segment, true when `≤ half_width`, with `length = ability.cast_range()`
and `half_width = ability.cast_area() * 0.5` (the row's 1.2 m area reads as a 1.2 m wide
corridor). Hits resolve through `CombatWiring.resolve_hit`, each with `report_arc` for a
chain-style spark. Multicast: one beam per emission, each aimed at its own target.

**mobility (Blink).** Teleport the caster's body `distance` metres along `aim`, clamped by
`arena_limit` the way `Wizard.move` clamps motion, `snap_to_ground()`, then a nova at the
arrival point using the cast's own damage and `area` (3 m), through the existing `_nova`.
If there is no caster body (a hand-built ability in a test) the behaviour is a no-op, not a
crash. Multicast: the row's Blink signature is Charges; v1 spends one teleport and the
extra firings land extra arrival novas, which is honest and needs no charge state.

**pull zone (Gravity Well).** `SpellZones` record `{kind: "pull", center, radius,
time_left, pull, member}`, ticked every 0.1 s: each living enemy inside moves
`min(pull * 0.1, distance_to_center)` toward the centre, wrapped by `Torus.wrap_point`
only if the enemy's own movement already is. Pull 6 m/s in a 5 m radius for 3 s.

**slow field (Time Warp).** Record `{kind: "slow", ...}`; each tick sets
`enemy.speed_scale = minf(enemy.speed_scale, 1.0 - slow)` and refreshes a 0.2 s lease.
`Enemy` gains `speed_scale := 1.0` and its `_physics_process` multiplies `speed` by it;
`Main` resets the scale to 1.0 for every enemy on each zone tick, so leaving the field
returns the body to full speed on the next tick and dying zones cannot leave a body slowed
forever. A zone with `slow = 0.4` is a 40% slowdown, matching `chilled`'s vocabulary.

**orbit (Arcane Orbit).** Record `{kind: "orbit", follower: Wizard, radius, time_left,
damage, tick}`; every 0.5 s, one hit on everything inside `radius` of the follower's body,
through `resolve_area` so crit and element behave like any other hit. Four orbs on the ring
are on the body (`set_orbit`). Multicast repeats the pulse, as auras and runes already do.

**delayed strike (Meteor).** Record `{kind: "delayed", center, radius, time_left, delay,
damage, member}`; when `time_left` reaches zero, one nova at `center` with its own damage,
then the record dies. The telegraph is a `ZoneVisual`; the impact is beats. Multicast
places one strike per emission at each target point.

`SpellZones` is a `Node3D` added beside `fx`; a record owns its `ZoneVisual` child, and
`clear()` removes all of them on run teardown. Ticking is one loop over records plus one
loop over enemies per pull/slow zone; at 300 enemies and at most 3 zones that is ~900
distance tests per tick, which is cheaper than the spawner's own pass.

## Weapon and physical abilities

The weapon emitter already resolves through `MeleeArc.hits` using the row's `area` and
`arc_degrees`. The effect is the **slash ribbon**: an arc band mesh built once at unit
radius (inner 0.55, outer 1.0, 12 segments, `arc_degrees` opening), scaled to `area`, laid
flat at hip height, swept across the front and faded over 0.12 s, tinted by the element
when imbued and by steel gold otherwise. The performance is `swing`, and the caster turns
to the emission's aim exactly as it does today.

This is generic by construction: a future weapon row needs only `area`, `arc_degrees` and
`cadence` to get a swing. Rows with `cadence ≥ 1.8` (a heavy weapon) use `heavy` instead of
`swing`, so the archetype table already covers physical abilities that do not exist yet.

"Physical abilities" in the current roster are the mace and the melee arc; there is no
other non-spell move, so there is nothing else to animate today. The design makes the
weapon family the home for them.

## Budget and guardrails

- 67 pooled nodes, 12 effect cap, no allocation, no `_process` per node, no shadows, no
  depth write. The shot probe prints live effects and skipped beats so a pathological
  scenario is visible rather than silent.
- Effects live ≤ 1.6 s (the meteor telegraph is a zone, not a beat).
- Everything scales from the cast's real numbers (`cast_area`, `cast_range`,
  `effect_duration`), so a Reach stacking run sees the field it actually has. No visual
  clamp that lies about the hitbox.
- The camera reads the hero at 24 m; no beat is smaller than 0.4 m at its end, and the
  caster's tell is body-level. The probe is the test of that.

## Testing

New files, each with a mutation the test would catch:

| test | proves | mutant that fails it |
|------|--------|----------------------|
| `test_spell_recipes.gd` | every row in both JSONs has a recipe; every beat's shape/resolver/life is valid; no recipe is a single beat | delete a recipe for one id; typo a shape name |
| `test_spell_performances.gd` | every move id maps to an archetype; lengths positive; `sample(0)` and `sample(1)` are zero; mid-sample moves an arm > 15° | drop an id from the table; make a curve constant |
| `test_spell_fx.gd` | beats spawn and return to the pool; the 13th effect is refused; `active_effects()` reaches 0 after 2 s; element tint overrides the spell tint | never free beats; raise the cap |
| `test_line_cast.gd` | a body 0.5 m off the axis inside 14 m is hit; 0.9 m off (half-width 0.6) is not; behind the caster is not | drop the perpendicular test; use the wrong half-width |
| `test_blink_teleport.gd` | the caster moves `distance` along aim, snaps to ground, stays inside `arena_limit`, and the arrival nova damages a body there | swap the sign; skip the arena clamp; skip the nova |
| `test_pull_zone.gd` | an enemy 5 m away closes to under 1 m over 3 s; an enemy outside the radius does not move | forget the tick; pull only once |
| `test_slow_field.gd` | an enemy crossing the field covers ≤ 65% of the open-ground distance at `slow = 0.4`, and is back to full speed one tick after the field ends | never reset `speed_scale` |
| `test_orbit_zone.gd` | a body inside 2.4 m takes damage on the 0.5 s tick, one outside does not, and the zone follows the moving caster | tick once; fix the centre at cast |
| `test_delayed_strike.gd` | no damage at `delay − 0.1 s`, damage at `delay + 0.1 s`, only inside the radius | detonate at cast; detonate everywhere |

Existing tests must stay green untouched: 636 + the new ones, reported honestly in the run
log because the count is a contract.

`game/tests/shot_spells.gd` is the visual gate: it stages all 19 spells plus the mace on
the arena floor in a grid of casts (each fired with its real `Ability`, at a dummy body),
saves one screenshot per row to `builds/shots/spells/` through
`RenderingServer.frame_post_draw`, and prints `SPELLS ok=<n> skipped=<n>` so the review can
be a glance at files instead of a play session.

## Build order

1. Recipe table, `SpellFx`, shader, and the completeness tests — no `Main` changes yet, so
   a failed run is isolated from gameplay.
2. `MovePerformance`, the `pose` fifth argument, `Wizard.cast_at(dir, move)`; enemies and
   existing callers stay on the default path. Performance tests.
3. Hook `_play_cast` for every emitter in `resolve_cast_for`; add the persistent tells.
4. The six behaviours, one at a time, each with its test and its zone visual.
5. Weapon slash + `swing`, plus the heavy escalation.
6. Shot probe, a 2p pass (each player sees their own effects), and a 300-body benchmark
   comparing before/after.

Estimated ~1,700 lines including tests: recipes ~420, fx ~330, performance ~220, zones and
behaviours ~300, visuals/actors ~170, Main wiring ~80, tests ~350.

## Left to the builder

- Exact degree signs and root offsets for the ten archetypes, calibrated by the probe.
- Per-spell colour values beyond the two class tints (each recipe may name its own).
- Whether `spell_glow.gdshader` grows from `bolt.gdshader` or starts fresh (the bolt shader
  may already carry a usable alpha ramp).
- Whether the blessing halo also serves as the DoT/status tell later; out of scope here.
- The 2p verification: if a guest's cast resolves only on the host, the guest sees no
  effect. Confirm on two machines; if it is missing, play the recipe from the host's
  `resolve_cast_for` on both sides without a new message.
