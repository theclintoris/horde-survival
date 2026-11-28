# The ten-class roster — design

Date: 2026-11-28. Status: approved by the owner 2026-11-28; the implementation
plan is being written. Owner chose approach A (roster now) on 2026-11-28: all
ten launch classes pickable and walking in the meadow for the current playtest
pass. Owner set the land order: this slice first, the spell-animations slice
second, and approved the warlock's slot-1 cantrip as `Shadow Bolt`.

## Intent

Ten classes are fully designed and only two exist. The owner is playtesting and
wants every class available at once — to judge silhouettes, walk cycles, stat
lines and ten-ability kits together — rather than meeting them one milestone at
a time. Locking and unlocking comes after balance settles, so nothing here is
gated.

"Pickable" means three things per class: a body, a class row in
`classes.json`, and a kit in its own JSON. This slice builds all three for the
eight missing classes, and extends hero select from two buttons to ten.

## Relationship to the spell-animations slice

`docs/superpowers/specs/2026-11-28-spell-animations-design.md` and its plan
(committed in 7ac9061) already specify the six behaviours this slice defers —
`line`, `pull_zone`, `mobility`, `orbit`, `slow_field`, `delayed_strike` — plus
a per-spell caster performance system (`MovePerformance`, ten archetypes, a fifth
`pose(..., move)` argument). It touches the same three files this slice touches:
`actor_visual.gd:pose`, `wizard.gd:cast_at`, `main.gd:resolve_cast_for`.

They compose, in this order:

- **This slice lands first.** It is art, data and one UI screen. It adds class
  *walk* profiles and a per-class fallback attack style to `pose()`, and changes
  nothing in `resolve_cast_for`.
- **The animation slice lands second** and supersedes the fallback: when
  `move` is non-empty the archetype performance replaces the class style for
  that cast. New classes keep the fallback until their spells have recipes.
- Neither plan should be executed in parallel; both rewrite the same tail of
  `pose()`.

The animation slice's completeness test iterates `wizard.json` and
`cleric.json` by name, so eight new kit files do not break it. It does mean the
new classes' spells have no recipe or performance when that slice lands — an
accepted gap, recorded in its own follow-up.

## What exists today (verified)

- `game/classes/classes.json` — two rows (wizard, cleric). Fields: `id`,
  `name`, `max_hp`, `armour`, `move_speed`, `cast_speed`, `class_damage`,
  `crit_chance`, `regen`, `innates`. Innate rows are
  `{id, slot, kind, effect, value, label}` with an optional `deferred: true`
  (cleric's `martyr_grip` is the precedent).
- `game/classes/class_openers.json` — `{"wizard": "arcane_bolt", "cleric":
  "mace"}`.
- `game/classes/wizard.json` (10 rows) and `cleric.json` (9 rows) — flat arrays
  of `{id, name, emitter, base|base_heal, cooldown, radius, arc_degrees,
  duration, shield, reduction, instant, cleanse, aspects, …}`.
- `game/classes/class_kit.gd` projects a row into an `AbilityDef` and reads a
  fixed key list (`_def_from_row`, 34-52); unknown keys are silently ignored, so
  a row may carry `slow`, `delay`, `pull_strength`, `distance` — the wizard
  already does. `range` is not projected at all.
- `Main.ability_pool` (`main.gd:520-523`) is `rows_for(class_id)` in file order,
  opener first; the co-op path rebuilds the same pool per member
  (`main.gd:2282-2285`).
- `Main._build_member` (`main.gd:542-575`) reads `class_damage`, `max_hp`, the
  `heal_upgrade_mult` innate and the opener; meta stats are written at
  `main.gd:563-567` (local member only, assignment over `meta.levels`); the body
  is chosen at `main.gd:571-572` by an if/else.
- Stats: `max_hp`, `class_damage` and `regen` are live. `move_speed`,
  `cast_speed` and `crit_chance` are read by nobody; `armour` has no consumer in
  combat. `_sync_build_stats_for` (`main.gd:2376-2391`) turns
  `build.stat_total()` into `speed_multiplier`, `cast_speed_multiplier` and
  `crit_chance`, and runs for every member (host sim included, `main.gd:610`).
- `game/visuals/actor_models.gd` — generated bodies for wizard, cleric, bone
  raider, bramble hound and briar guard, built from `LowPolyMesh` primitives
  with the weapon baked into an arm mesh so it swings with `pose()`.
- `game/visuals/actor_visual.gd` — `enum Model`, `_models` cache,
  `_ready()`'s `match model` (39-52) with no default arm and a hard
  `_models[model]` index at 56, six required parts, shared actor + outline
  shaders, and procedural `pose(heading, speed, delta, attack)`; no
  AnimationPlayer anywhere.
- `game/ui/hero_select.gd` — one toggle Button per row from `bind(rows)` in JSON
  order; `Rows` is a `VBoxContainer` (320 × 140) hard-cast in `bind()` (:14) and
  `_highlight()` (:49-50). `main.gd:180-190` binds it from
  `ClassRegistry.load_all("res://classes/classes.json")`.
- `game/tests/shot_model.gd` maps every target that is not `"wizard"` to
  `CLERIC` (:18), so no other body can be rendered today.
- Suite: 636 passing at HEAD 829fc59; `run_all.gd` auto-discovers `test_*.gd`,
  `TestCase` is `RefCounted`, and a test that asserts nothing fails the file.

## Goals

- Eight new bodies in the existing generated-primitive style, each readable at
  play distance and distinct from the other nine from behind.
- Procedural animation for all ten: the shared pose path gains per-class walk
  and a fallback attack style; no new rig, no AnimationPlayer.
- Eight new class rows with the stats and three innates already authored in
  `HANDOFF.md` (stats 970-981, innates 1010-1021), in roster order.
- Eight new kits, ten rows each, in `HANDOFF.md` order, with aspects only where
  `Aspects.expressible` says they work, and with every buff row using an effect
  the game can actually run.
- Class stats that the run honours: HP, damage and regen (already live), plus
  move speed, cast speed and crit chance seeded into each member's build.
- Hero select shows ten classes with a name, a stat line and the three innate
  labels; the selection flows into an unchanged `start_run`.
- `shot_model.gd` renders any class, and `all`, for eyeballing.

## Non-goals

- The six emitter behaviours (in flight in the animations slice) and the two
  summon emitters (`summon_persistent`, `raise_corpse`), which have no design
  yet.
- Innate behaviour. The wizard's and cleric's innates stay exactly as they are;
  the 24 new ones ship as data, marked deferred.
- Weapon swapping, per-class draft weighting, weapon allowlists, ability icons,
  coop "class already taken" greying, a 3D preview on the select screen.
- Cones. `_nova` is a full circle (`main.gd:1005`); `arc_degrees` is read only by
  the weapon path (`combat_wiring.gd:81-82`), so a row designed as a cone is a
  circle in this slice.
- Balance. Kit numbers are first-pass values on the existing scale.

## Approaches considered

1. **One new file per body** (`game/visuals/models/paladin.gd`, …). Told to the
   owner as the default. Rejected on reflection: eight more `class_name`s for
   eight static functions, eight import entries, and no seam `ActorModels` does
   not already provide — every builder shares the same palette constants and
   `_part`/`_side` helpers.
2. **One roster file beside the current one**
   (`game/visuals/actor_models_roster.gd`, `class_name ActorModelsRoster`).
   Keeps the eight builders out of a 251-line file that also holds enemies, and
   is one `class_name` to register. **Chosen.**
3. **Grow `actor_models.gd` to ~900 lines.** No new file at all, but it mixes
   enemies, two shipped classes and eight new ones in one unit; rejected.
4. **Animation as a per-model `match` block inside `pose()`.** Eight more
   branches beside the enemy ones; rejected in favour of a profile table.
5. **Author only the implemented-emitter rows, hide the rest from the pool.**
   Necromancer would offer five buttons and the select screen would lie about
   ten. Rejected: the wizard already ships fallback rows and the owner wants the
   full kit visible.
6. **Seed class stats through the meta profile or a run-modifier.** Would leak
   into the shop and into cards. Rejected: `build.stats` is the one place a run
   reads effective stats, and a class baseline belongs there.

## Design

### 1. The eight bodies

`game/visuals/actor_models_roster.gd` (`class_name ActorModelsRoster`) holds
`static func paladin() -> Dictionary` … `warlock()`, built exactly like the
cleric: `LowPolyMesh` primitives, flat vertex colours, the weapon baked into an
arm mesh, and the six required parts (`body`, `head`, `arm_left`, `arm_right`,
`leg_left`, `leg_right`). Extra decorative parts are allowed but static —
`pose()` drives only the six plus `tail`.

`ActorVisual.Model` gains eight values; `_ready()`'s `match` gains eight arms and
a `_:` default that pushes a hard error (an unmapped enum value must fail loudly,
not silently build the wizard); `_models[model]` must not be reachable with a
missing key. A new `static func model_for_class(class_id: String) -> Model` owns
the class→body mapping, and `main.gd:571-572` calls it instead of the if/else.

Silhouette briefs (the read at 20 m and from behind is the acceptance test):

| Class | The one thing you see | Weapon in the arm | Palette |
|---|---|---|---|
| Paladin | Broadest shoulders, plumed great helm, cream tabard | Warhammer, right, held two-handed | Cream, steel, gold trim |
| Knight | A tower-shield slab on the left arm, flat-top helm slit | Longsword, right | Steel, red crest, dark leather |
| Rogue | Hood, short cape, slim build, both hands low | Twin daggers, one per arm | Leather brown, moss green, scarf accent |
| Assassin | Two long scarf tails, no hood, masked face band | One curved dagger, right | Near-black violet, bone mask, ember accent |
| Ranger | Quiver on the back, deep hood, bow held across the body | Bow, left, vertical arc of segments | Forest green, ochre leather |
| Sorcerer | No hat and no staff — two orbs floating at shoulder height | None; orbs as extra parts | Indigo, magenta, gold circlet |
| Necromancer | Skull-topped staff, tattered hem, deep hood | Staff, left (as the wizard's) | Charcoal, bone, sickly green |
| Warlock | Two horns, clawed gauntlets, rune stone above the right hand | None; claws | Crimson, black, ember orange |

All ten read as the same world: same skin-tone family, same primitive
vocabulary, same black outline shell through the shared material path.

### 2. Animation — walk profiles, fallback attack styles

`actor_visual.gd` gains a `_profile(model) -> Dictionary` for the ten class
models only:

```
{"stride": float,       # leg cadence, replaces 3.7
 "arm_swing": float,    # idle walk arm swing
 "arm_lift": float,     # resting arm angle
 "lean": float,         # forward body lean while moving
 "attack": String,      # "cast" | "swing" | "overhead" | "thrust" | "stab" | "draw" | "incant"
 "weapon_arm": String}  # "left" | "right"
```

The enemy branches (hound, guard, raider; `actor_visual.gd:129-144`) stay byte
for byte and keep their multiplier chains. Only the shared wizard/cleric
else-branch (145-148) is replaced by `match profile["attack"]`:

- **cast** — today's staff-raise, including the `rotation.x *= 0.49` scaler that
  is really the caster's arm-swing damping; it stays inside this style so the
  wizard's walk is unchanged.
- **swing** — one-arm arc across the body, the mace hand.
- **overhead** — both arms up, down through the strike, body dips.
- **thrust** — the weapon arm punches straight forward, other arm braces.
- **stab** — quick alternating jabs.
- **draw** — bow arm out, string arm back, release at the strike.
- **incant** — both arms forward, palms out, tremble at the peak.

Two consequences stated plainly:

- The cleric's mace is baked into `arm_right` (`actor_models.gd:225-231`) but
  today's shared branch only moves `arm_left`, so giving him `swing` +
  `weapon_arm: "right"` **is a visible motion change** — a fix, not a
  preservation.
- Every style must write its own `rotation.z` each frame (the raider's pattern at
  :143) so an arm cannot stay twisted after a cast; the `strike` snap at
  `attack == 0.5` is inherited, and smoothing it is out of scope.

When the animations slice lands, a non-empty `move` selects an archetype and the
class style is skipped. Until then the class style is what every attack plays,
including the 80 new rows.

### 3. Class rows

`classes.json` grows to ten rows in roster order: wizard, cleric, paladin,
knight, rogue, assassin, ranger, sorcerer, necromancer, warlock. Values from
`HANDOFF.md:970-981` verbatim:

| Class | HP | Arm | Move | Dmg | Cast | Crit | Regen |
|---|---|---|---|---|---|---|---|
| Wizard | 90 | 0 | 100 | 105 | 105 | 5 | 0 |
| Cleric | 110 | 1 | 95 | 80 | 100 | 5 | 0.3 |
| Paladin | 125 | 3 | 95 | 95 | 95 | 5 | 0.2 |
| Knight | 140 | 4 | 90 | 115 | 90 | 5 | 0 |
| Rogue | 85 | 0 | 115 | 110 | 110 | 5 | 0 |
| Assassin | 85 | 0 | 110 | 120 | 100 | 10 | 0 |
| Ranger | 95 | 1 | 105 | 105 | 105 | 5 | 0 |
| Sorcerer | 95 | 0 | 100 | 95 | 115 | 5 | 0 |
| Necromancer | 105 | 1 | 95 | 90 | 95 | 5 | 0.2 |
| Warlock | 100 | 1 | 100 | 100 | 95 | 5 | 0.2 |

Each row carries its three innates in slot order (party, numeric, unique).
`deferred: true` goes on the 24 new innates only; the wizard's and cleric's stay
exactly as they are, so `test_class_registry.gd`'s "the wizard has nothing
deferred" assertion still holds and the shipped labels keep their meaning.

Party-innate `value` encodings differ (percent, multiplier, flat count) and
`ClassRegistry.innate_bonus()` only scales additive fractions correctly. The new
rows therefore carry an optional `"scales": false` on multiplier and flat party
innates (pickup ×1.3, rerolls +1, armour +2), so a future consumer does not
scale a flat by a level factor.

`armour` stays in the data and off the select screen: nothing in combat consumes
it, and it is the input the armour pass will need.

### 4. Making the class stats real

In `_build_member`, after the meta loop at `main.gd:563-567`, every member's
build is seeded with the class's deviation from the baseline (move and cast from
100, crit from 5), using `get` so a missing key is zero:

```
stats["Move Speed"] = stats.get("Move Speed", 0.0) + row.move_speed - 100
stats["Cast Speed"] = stats.get("Cast Speed", 0.0) + row.cast_speed - 100
stats["Critical Chance"] = stats.get("Critical Chance", 0.0) + row.crit_chance - 5
```

Three details that matter:

- **Seed after the meta loop.** Meta writes those same three keys by assignment
  for the local member (`main.gd:563-567` over `meta.levels`), so seeding before
  it would be clobbered.
- **Seed for every member, not just the local one.** The host simulates the
  guest's body, so a host-side guest build without the class delta would desync
  movement. Only the meta loop stays local.
- **The two shipped classes get their deltas too.** Wizard is +5 cast speed (every
  wizard cooldown shortens ~5% through `ability.gd:165-166`), cleric is −5 move
  (`speed_multiplier` 0.95) and +5 cast. That is the table being honoured, not a
  regression — and the test asserts the seeded totals, not "unchanged from
  today".

HP, damage and regen are already wired. Nothing is seeded for armour (no
consumer). The seed is per-run only; no profile or save format changes.

### 5. The eight kits

One JSON file per class, ten rows, opener first, in `HANDOFF.md` order (kits at
595-692 and 699-852). Emitters are authored as designed. Live emitters:
`weapon`, `projectile`, `nova`, `barrier`, `blessing`, `aura`, `placed_rune`.
Missing: `line`, `pull_zone`, `mobility`, `orbit`, `slow_field`,
`delayed_strike` (coming in the animations slice) and the two summon emitters.

First-pass numbers, on the existing scale:

| Shape | base | cooldown | other |
|---|---|---|---|
| weapon | 9-12 | 0.9-1.2 | `arc_degrees` 100-120, `radius` 2.4-2.8 |
| projectile | 16-20 | 1.1-1.4 | `radius` 2.2-2.8 |
| nova | 24-32 | 6-9 | `radius` 4-7, full circle |
| barrier | — | 14-16 | `shield` 35-45, `duration` 8, `radius` 3-4 |
| blessing | — | 12-14 | `duration` 6, live keys only |
| aura | — | 0 or 12-18 | `duration` 6-8, `radius` 6, heal or `reduction` |
| placed_rune | 5-10 | 12-14 | `duration` 8, `radius` 3-3.5 |
| line | 30-34 | 5-6 | `radius` 1.2 |
| delayed_strike | 50-60 | 12-15 | `delay` 1.2-1.5, `radius` 4 |
| orbit | 6-8 | 0 | `duration` 8, `radius` 2.4 |
| slow_field | — | 12-18 | `duration` 5, `radius` 5.5, `slow` 0.4 |
| mobility | 0-12 | 8-10 | `distance` 8, `radius` 3 |
| summon_persistent | — | 12-20 | `duration` 0 (permanent) |
| heal nova | `base_heal` 25-40 | 8-10 | `instant: true`, `radius` 3 |

`aspects` per row come from what the row can actually express
(`aspects.gd:60-95`): `strength` needs a damage or heal value, `speed` needs a
cooldown > 0, `reach` needs a radius (a `range`-only row passes `expressible`
but projects nothing, so the kit test rejects it), `shield`/`duration`/
`reduction` need those values, and `multicast` needs a damage-or-heal value on a
projectile/weapon/nova/aura/placed_rune row.

**Buff rows use live effects.** A blessing only reads four keys
(`main.gd:1414-1424`): `damage_bonus`, `cast_speed_bonus`, `speed_bonus`,
`dodge_bonus` — of which the first three are read by something (dodge has no
consumer). An aura only reads `reduction` and `base_heal`. So every new buff row
is authored against that surface, and a row whose designed effect has no live
form keeps its authored shape and carries an `"intent": "…"` string recording
the design. The rows where that happens, listed rather than hidden:

| Row | Designed | Ships as |
|---|---|---|
| Paladin Hand of the Fallen | a blessing that heals | nova heal 35 (a blessing cannot heal) |
| Paladin Vow of Vigour | party +max HP, +armour | barrier shield 35, 10 s |
| Paladin Martyr's Vow | shares incoming damage | aura reduction 0.15 |
| Knight Warcry | party +damage | blessing damage_bonus 0.25 |
| Knight Hold the Line | reflect damage | aura reduction 0.15 |
| Rogue Cutpurse | extra gold | blessing speed_bonus 0.20 |
| Rogue Evasion | dodge | blessing dodge_bonus 0.20 (no consumer yet) |
| Assassin Killer's Focus | +crit damage, execution | blessing damage_bonus 0.25 |
| Assassin Death's Ledger | +20% vs low HP | aura reduction 0.10 |
| Ranger Camouflage | stealth | blessing speed_bonus 0.25 |
| Ranger Hunting Grounds | marked prey | aura reduction 0.10 |
| Sorcerer Double Vision | casts twice | blessing cast_speed_bonus 0.30 |
| Sorcerer Mana Font | +cast speed to party | aura base_heal 3 (no cast-speed aura) |
| Necromancer Soul Burst | heals own summons | nova heal 30 |
| Warlock Mark of the Abyss | +damage inside | placed_rune base 8 |
| Warlock Pact Price | demons explode | passive innate, deferred |

**Rows that do nothing when pressed.** The fallback path is a bolt whose damage
comes from the row; a row with no `base` and no `base_heal` therefore fires a
0-damage bolt and burns the slot (`ability.gd:53`, `main.gd:953-954`) — these
are inert, not weak. Nineteen of the eighty new rows are in that class: rogue
Dash, Shadowstep, Smoke Bomb; assassin Ghost Step, Shadow Twin; ranger Barbed
Net, Backstep; necromancer's five summons and Grasping Hands; warlock's five
summons and Hellgate. (The wizard already has two of its own: Gravity Well and
Time Warp.) The six behaviour rows among these light up when the animations slice
lands; the summon rows wait for a design.

**Roster-level decisions:**

- **Warlock is authored to ten with Shadow Step removed** — open item #81
  recommends that cut, and it is the only way the table fits ten. Restoring the
  row reverses it.
- **Cleric stays at nine rows.** Its tenth, Rally, is revive utility with no
  revive-channel system to hook; authoring it as anything else is a different
  ability. The kit is recorded as one short of the set.
- `class_openers.json` gains eight entries: warhammer, longsword, twin_daggers,
  dagger, longbow, arcane_dart, death_bolt, and the warlock's cantrip. **If the
  table names no warlock cantrip, the kit gains a `Shadow Bolt` projectile
  (base 18, cooldown 1.2) — a naming decision flagged to the owner, not
  invented silently.**
- The silent fallback at `main.gd:559` (`openers.get(member_class,
  "arcane_bolt")`) is left alone but covered by the kit test: every class must
  have an opener, and it must be row 0.

### 6. Hero select

`Rows` becomes a `GridContainer` (2 columns) inside a left panel, with a detail
panel beside it. The node keeps its name so the rest of the scene works, but both
hard casts in `hero_select.gd` (`bind()` :14, `_highlight()` :49-50) become
`GridContainer`. The grid is filled from `bind(rows)` in JSON order, so roster
order is display order. The detail panel shows the class name, one stat line —
`HP 140 · Move 90 · Damage 115 · Cast 90 · Crit 5%` — and the three innate
labels, each suffixed `(soon)` when its row is deferred. Armour is not shown
because nothing consumes it.

Layout numbers: grid 2 × 5 buttons of 300 × 40 with 12 separation; detail panel
420 wide; both inside a 1000 × 420 block centred under the title. Actions row
stays where it is.

No 3D preview: it needs a SubViewport, a camera, a light and a live rig, which is
a slice of its own; the meadow is one click away.

### 7. Dev shot tool

`shot_model.gd` gains a class→model map covering all ten, plus `all` (one rig per
class, posed, written to `builds/shots/<class>.png` in one run). Its current
ternary maps every non-wizard target to the cleric, so the enemy names never
worked; this slice does not add enemy rendering, it replaces the ternary with the
map.

## Testing

- `test_class_registry.gd` — ten rows in roster order; full stat set per row;
  three innates per row in slot order; paladin/knight HP and assassin crit
  spot-checked; wizard still has nothing deferred; total deferred count is 25
  (cleric one + 24 new).
- `test_class_kits.gd` (new) — every class: opener exists in
  `class_openers.json` and is row 0; ids unique within the kit; every emitter in
  the known vocabulary; every row's `aspects` pass `Aspects.expressible`;
  `reach` never declared from `range` alone; nine or ten rows (cleric nine); a
  buff row (`blessing`/`aura`) carries at least one live key.
- `test_aspect_rows.gd` — the `["wizard", "cleric"]` loops become every class.
- `test_roster_models.gd` (new) — `model_for_class` is total over the ten ids;
  every body has the six required parts and non-empty meshes; the ten are not all
  identical; `ActorVisual` with a model set and `_ready()` builds (the rig must
  be parented, since `_ready` only runs in a tree).
- `test_roster_animation.gd` (new) — every class model has a profile with all six
  keys and a known style; a tree-parented rig posed through a move→attack→stop
  sequence returns each arm to its rest angle at `attack == 0`, and each style
  moves at least one arm > 10° at the strike. (No "weapon arm differs from the
  other" assertion — `overhead` and `incant` move both.)
- `test_hero_select.gd` — ten buttons in roster order; the detail panel names the
  clicked class and its stat line; a deferred innate reads `(soon)`; out-of-range
  is now `choose(10)` (index 9 is the warlock); a run starts for a non-wizard
  class through the real signal path.
- `test_class_stats.gd` (new) — a member built for each class reports the seeded
  Move/Cast/Crit totals through `stat_total`; a knight run moves slower than a
  rogue run through `speed_multiplier`; a wizard's cast cooldown is 5% shorter
  than baseline.
- Full suite green, SCRIPT ERROR-free, documented count updated in
  `CODEX_HANDOFF.md:52`.

Screenshots: one `shot_model all` pass reviewed by eye before handover.

## Risks

- **Silhouette sameness.** Four hooded robe classes (rogue, ranger, necromancer,
  warlock) can collapse into one shape at distance. Mitigation: the brief table's
  "the one thing you see" is the acceptance test, and the shot tool renders all
  ten side by side.
- **Pose regressions.** Rewriting the shared else-branch touches wizard and
  cleric. Mitigation: enemy branches untouched; the wizard's and cleric's shots
  are compared before and after; the cleric's arm change is deliberate and
  recorded.
- **Stat seeding leaks.** `build.stats` is read by cards and the shop display.
  Mitigation: seed once in `_build_member`, after the meta loop, and test the
  seeded totals per class.
- **Inert and approximated rows invite bug reports.** Mitigation: documented here
  and in the handoff, with the exact rows listed.
- **Ten buttons in a 320 × 140 box.** The layout is rebuilt, not stretched.
- **JSON authoring errors** (duplicate ids, an inexpressible aspect, a missing
  opener) are caught by the kit test rather than at playtime.

## Build order

1. Bodies: roster file, enum values, `model_for_class`, `_ready` dispatch and
   default, shot tool with `all`; render all ten and review.
2. Profiles and attack styles in `pose()`; animation tests; before/after shots.
3. Class rows and openers; stat seeding; registry and stats tests.
4. Eight kits, one class at a time, with the kit test enforcing them all.
5. Hero select grid and detail panel; screen tests.
6. Docs: `HANDOFF.md` roster/kit tables and the `CODEX_HANDOFF.md:68` "choose
   Wizard or Cleric" line; `PLAYTEST.md`; count at `CODEX_HANDOFF.md:52`.

Commits name `game/` explicitly (new files: the roster builder, eight kit JSONs,
three new tests) and the one `--import` for `class_name ActorModelsRoster` is
scheduled before the first test run in step 1.

## Left to the builder

- Exact body proportions and part counts; the brief fixes what must read, not
  the polygon budget.
- Degree magnitudes per attack style, and whether `stab` needs two phase offsets
  (a change to the shared curve, not a style detail).
- Whether the roster builders stay in one file if it passes ~600 lines.
- The detail panel's exact measurements and whether deferred labels read
  `(soon)` or `not active yet`.
- How each new class's three innates get their `id`/`effect`/`label` strings —
  `HANDOFF.md` gives prose only.

## Open items for the owner

- Sequencing is settled (roster first); the composition rule above assumes it.
- Warlock cut (Shadow Step removed, open item #81) and the warlock cantrip name
  (likely `Shadow Bolt`).
- Ranger's crit-chance affinity is dead past the 50% cap; open item #86 proposes
  crit damage ×1.2 instead. It ships as authored and deferred either way.
- Cleric's tenth ability (Rally) needs the revive-channel system; kit is nine.
- 24 new innates are data-only in this slice, so the select screen marks them
  `(soon)`; wiring them is a later slice.
- Armour has no combat consumer at all — not class-specific, an older gap.
