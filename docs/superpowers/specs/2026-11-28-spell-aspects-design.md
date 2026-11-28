# Spell aspects — design (2026-11-28)

## Intent

A level-up should deepen the spells the run has actually invested in, not hand out a
generic "Mace +1 level". The owner wants each spell's own numbers on offer — strength,
speed, reach, and spell-specific extras — with rarity swinging the size, and with a
legendary option (multicast) that changes how a spell behaves rather than how big its
number is.

The request, in the owner's words: "on level up screens, I dont want a generic spell level
up. I want you to be able to level up a certain aspect of each spell … On a legendary spell
option I would like multicast to be an option, so eventually even simple single target
spells can begin clearing many units."

## What the owner decided

- A level-up screen offers **four cards**: two spell cards and two generic stat cards.
- A spell card is an **aspect of a spell the run already holds**, or **"Learn <spell>"**
  while there is a free slot. **At most one "Learn" card per screen.**
- **Strength** is one word for both damage and healing; the spell decides which.
- Aspects have **no maximum rank**.
- **Multicast** is a legendary aspect: each rank adds one more firing — a second attack at a
  second target when one exists, otherwise the same target; it also repeats heals, healing
  aura pulses and rune pulses (barriers and reduction auras cannot use it).
- Once all four spell slots are full, **"Learn" is replaced by "Replace <held spell> with
  <new spell>"**: the arriving spell keeps **80% of the replaced spell's upgrades**.
- A **"Lock in spells" button** appears on the level-up screen once four spells are held.
  Pressing it closes the spell build for the rest of the run: no Learn and no Replace cards
  ever appear again.
- A new spell (Learn or Replace) has only a **25% chance** of appearing on a level-up
  screen; otherwise both spell cards are aspects of spells already held.

## Goals

- Every level-up shows exactly four cards: two spell, two stat.
- Spell cards carry a spell name and an aspect name, and read as a concrete change
  (`Mace · Strength +2 · base 18 → 20.9`).
- A spell's displayed level is derived: `1 + sum of its aspect ranks`.
- Multicast works on every spell that can pick a target, and stacks without a cap.
- The old generic ability-level card is gone.

## Non-goals

- No new spell art, no per-aspect icons.
- No rework of scrolls, meta upgrades or the imbue rules beyond what the derived level
  implies.
- No second spell-lock beyond the one button: locking is a one-way door for the run.
- No balance pass beyond the starting numbers below.

## Anti-goals

- A level-up that offers the same spell twice with interchangeable numbers.
- An aspect that cannot be expressed on its spell (e.g. damage on Mend, multicast on an
  aura).

## What exists today

- `game/cards/card_deck.gd` draws three cards: one ability-level card (new spell, upgrade
  or replacement), an imbue card once `ability_level >= 10`, and stat cards from a fixed
  pool of six (`Damage`, `Cast Speed`, `Critical Damage`, `Critical Chance`, `Max HP`,
  `Move Speed`), scaled by rarity (`game/cards/rarity.gd`: five rarities; magnitudes 1–5;
  stat values per stat in `CardDeck.STAT_BASE`).
- Ability levels **only** scale damage: `DamageModel.ability_base(base_1, level) = base_1 ×
  (1 + 0.08 × (level − 1))`, clamped at 15 (`BuildState.ability_level` setter, deck's
  `level < 15` test). Cast speed, range and area are global modifiers, never per spell.
- `Ability` (`game/ability/ability.gd`) owns `definition`, `level`, `_cooldown`, and emits
  `cast_fired(origin, target, damage)`; it picks exactly one target (`_nearest`), and
  `Main` resolves the cast per emitter.
- `Main._draw_offers` loops `CardDeck.offers` until three unbanished cards land;
  `CardScreenModel` counts 20 s; `CardScreen` lays out three columns.

## Approaches

**A — aspects live on the spell (chosen).** `BuildState` keeps per-slot
`aspects: {strength: 3, speed: 1}`; the ability's row declares which aspects it offers;
`Ability` computes its own effective base, cadence, range, area, heal and multicast from
those ranks. Everything about a spell lives in one place, card faces can print exact
before/after values, and a spell's level is simply `1 + ranks`.

**B — aspects as prefixed global stats** (`stats["mace.strength"]`), reusing the stat
machinery. Least new code, but it pollutes the stat map that meta upgrades and scrolls
share, and card faces have to string-match keys.

**C — aspects as modifier objects** appended per pick. Flexible, but more machinery than
this slice needs and it duplicates `RunModifiers`.

The owner picked **A**.

## The design

### Aspects

`game/ability/aspects.gd` (`class_name Aspects`) is the single table. Each aspect has an
id, a label, the spell field it drives, and a per-rank value:

| id | label | drives | per rank |
|----|-------|--------|----------|
| `strength` | Strength | `base_1` for damaging spells, `base_heal` for heal rows | +8% of base |
| `speed` | Speed | `cadence` (attack/cast rate) | −6% cadence |
| `reach` | Reach | `range_m` for targeted rows, `area` for area rows | +8% |
| `multicast` | Multicast | extra targets per cast | +1 target (legendary only) |

Plus one **signature** aspect per spell, declared in its class JSON row and applied by an
explicit case in the ability's resolution: Zeal's Haste, Warding Light's Shield, Hymn's
Duration, Consecration's Pulses, Blink's Charges, Gravity Well's Pull, and so on. Each
ability row gains `"aspects": ["strength", "speed", "reach", "<signature>"]`; rows without
the key default to the three shared ones.

### Ranks and level

`BuildState` ability entries gain `"aspects": {}`. New helpers: `rank_of(ability_id,
aspect) -> int`, `spell_ranks(ability_id) -> int`, `aspect_total(aspect) -> int`.
`BuildState.level_of(id)` becomes `1 + spell_ranks(id)`, and the old `ability_level`
getter/setter derive from slot 0 the same way. The 15 clamp and the `level < 15`
upgrade gate are removed; the level is display and the imbue gate only.

`Ability.level` stays a plain int, set by `Main._sync_member` from the build's derived
level, so the HUD, co-op player rows and heal multiplier keep reading one number.
`Ability` gains `ranks: Dictionary` (aspect → rank), also set by `_sync_member`.

### Effective numbers

`Ability` computes and exposes:

- `base() -> float` — `definition.base_1 × (1 + 0.08 × strength)` for damaging rows;
  heal rows use `heal_base()` = `definition.base_heal × (1 + 0.08 × strength)`.
- `cast_cadence() -> float` — `cadence(definition.cadence) × pow(0.94, speed)`, floored at
  `0.05` s so a deep rank stack cannot produce a zero interval.
- `cast_range() -> float` — `definition.range_m × (1 + 0.08 × reach)`.
- `cast_area() -> float` — `definition.area × (1 + 0.08 × reach) × bonus_area`.
- `duration()`, `shield()`, `reduction()` where the row has them, each folded with its
  signature rank.
- `multicast_targets() -> int` — `1 + rank_of("multicast")`.

`DamageModel.ability_base` is no longer called by `Ability` (aspects replace level
scaling); `HealMath.mult` takes the spell's strength ranks instead of its level. Everything
else (crit, damage bonus, character DPS on weapons) is unchanged.

### Multicast

`Ability.tick` chooses up to `multicast_targets()` targets from distinct living enemies in
range, nearest first. It emits `cast_fired(origin, aim, damage, at_target: Vector3)` once
per target — the second and later emissions carry that target's position, so `Main` can
detonate a nova or swing a weapon at the second body rather than re-centreing on the caster.
When only one viable target exists, the extra emissions reuse it. The damage roll is per
emission (each hit rolls its own crit), which keeps a multicast run's numbers honest.

`Main`'s per-emitter resolution then:

- projectile / weapon: an extra bolt or arc at the second position, as today;
- **damaging nova** (`Arcane Blast`, `Absolution`): an extra detonation centred on the
  second target's position;
- **heal nova** (`Mend`): the extra firing lands on another wounded body inside the nova
  first, and on the caster when there is none — the same clamped heal, so it never overheals;
- **healing aura** (`Hymn of Renewal`) and **placed rune** (`Consecration`): the extra firing
  repeats the pulse's effect, so a pulse heals (and a rune burns) twice per tick at rank 1;
- **barrier** (`Warding Light`) and **reduction-only aura** (`Sanctuary`): no multicast. A
  shield refresh is a `max()` and a damage reduction is a passive, so a second firing would
  do nothing.

### Cards

`CardDeck` gains `level_up(state, rng, event_kinds, pool) -> Array[Dictionary]` returning
exactly four cards:

1. **spell card 1** and **spell card 2**, drawn from held spells × their aspects. A card
   names `ability_id` and `aspect`, carries `ranks` (1 for common/uncommon, 2 for
   rare/epic, 3 for legendary through `Rarity`), and its id is
   `aspect_<ability>_<aspect>`. Multicast only appears at legendary rarity.
2. **stat card 1** and **stat card 2**, distinct, from the existing six-stat pool.

At most one of the two spell cards can instead be a **new-spell card**, and only on a
**25% roll** per level-up screen: `learn_<spell>` (a spell the hero's pool holds, unowned,
with a free slot) while there is room, or `replace_<leaving>_<arrival>` once all four slots
are held. On the other 75% of screens both spell cards are aspects. The imbue card, when
eligible (derived level ≥ 10, no imbue), takes one of the two spell-card slots and is the
only spell card that screen.

`CardDeck.offers` (three cards) is replaced by `level_up`; `Main._draw_offers` draws once,
up to four cards, skipping banished ids. Reroll/banish/lock/finalise keep working by id.
`BuildState.apply` gains `"aspect"` (write `abilities[slot]["aspects"][aspect] += ranks`),
`"learn"` (add the spell with no aspects) and `"replace"` (the 80% transfer above) cases.

### Locking in the spell build

`BuildState.finalise()` and the `Finalise` action already exist (`game/cards/draft_actions.gd:39`,
`game/progress/build_state.gd:48`). The card screen's button becomes **"Lock in spells"**,
and is shown only while four spells are held and the build is not yet locked; pressing it
locks the build for the rest of the run. After that no card ever offers Learn or Replace
(`CardDeck` already gates on `state["finalised"]`).

### UI

- `CardScreen`'s `Offers` HBox takes four columns; the card face is unchanged in shape.
- Faces: `Mace · Strength +2`, `Learn Meteor`, `Replace Mace with Meteor`, `Damage +6%`.
- Details: `base 18.0 → 20.9 · applies to you`; for a learn card with no ranks, `New spell`
  (`New spell · N ranks` when the arrival carries ranks); for a replace card,
  `Keeps N ranks · arrives at level M · 80% of the leaving spell`;
  multicast, `Extra target · legendary`.
- The card screen's action row shows **"Lock in spells"** only while four spells are held
  and the build is open; after locking it disappears.
- HUD spell bar labels keep the spell name and now print the derived level
  (`Mace 4`), which already reads `1 + ranks`.

### Co-op

Aspects are per member, like the rest of the build. Offers are already drawn per member and
carried in the offers packet; `CardScreenModel` and the 20 s force-pick are unchanged. The
player row's `ability_line` already carries each spell's level, so no wire change is needed
for v1.

### Starting numbers

| aspect | per rank | notes |
|--------|----------|-------|
| Strength | +8% of base (damage or heal) | unbounded |
| Speed | −6% cadence, multiplicative | unbounded |
| Reach | +8% range/area | unbounded |
| Multicast | +1 extra target | legendary only |
| Signature | per spell, e.g. Warding Shield +10%, Hymn Duration +10% of its duration, Zeal Haste +2% | declared per row |

### Testing

- `Aspects` table exposes the four shared ids and each row's signature id.
- `BuildState` rank helpers, derived level, unbounded ranks (rank 40 still works).
- Deck: always four cards; exactly two spell and two stat; at most one learn; learn only
  with a free slot and an unowned spell; replace (not learn) when four are held and the
  build is open; neither once locked; multicast only at legendary; banished ids absent.
- Replacement transfers `floor(0.8 × rank)` per aspect and keeps the imbue only at the
  existing derived-level thresholds.
- The "Lock in spells" button appears only at four spells, locks the build, and no later
  screen offers learn or replace.
- `BuildState.apply("aspect")` writes ranks; `"learn"` adds a spell at level 1;
  `"replace"` swaps the spell and transfers the 80% ranks.
- `Ability` effective base/cadence/range/area change with ranks; level display equals
  `1 + ranks`.
- Multicast: two distinct targets when two exist; duplicate target when one exists; nova
  detonates at the second position; Mend heals a second wounded body or the caster again;
  an aura and a rune repeat their pulse; a barrier and a reduction-only aura never offer it.
- Card faces/details for aspect, learn and stat.
- The suite stays green; a co-op offer round-trip test with an aspect card.

## Cabled decisions (builder check)

The questions a fresh builder raised, answered so the plan can be written without guessing.

1. **`level` stops scaling anything.** No path doubles up. `HealMath.mult` drops its level
   term and takes the spell's strength ranks; `DamageModel.ability_base` stops being called
   for spell damage (only `Consecration`'s resolve-time fallback used it, and that becomes an
   aspect-computed base). Aura and rune records stop storing `level` and instead store the
   numbers computed at cast time (`damage`, `heal`, `area`, `duration`) plus the definition —
   a persistent effect keeps the numbers it was cast with.
2. **Multicast repeats the spell's own effect** (owner's call: it applies to Mend and auras
   too). Every emission is one more firing: a damaging spell fires at a second target, Mend
   heals a second wounded body (or the caster again, clamped), a healing aura and a rune
   repeat their pulse, a barrier and a reduction-only aura never offer it because a second
   `max()` or a passive does nothing.
3. **Four cards always.** Spell candidates are the unbanished aspects of held spells (plus
   the new-spell card on its 25% roll). If fewer than two spell cards can be drawn, the
   screen fills the remainder with extra distinct stat cards. No id is ever repeated on one
   screen, and a banished id is never redrawn.
4. **Aspects are authored per row, not defaulted.** Every one of the 19 class rows carries an
   explicit `"aspects"` list, and a row may only list an aspect it can express: Strength
   needs `base` or `base_heal` > 0, Speed needs `cadence` > 0, Reach needs `range_m`, `area`
   or `radius` > 0, Multicast needs a damaging target. A test asserts no authored aspect is
   dead on its row.
5. **Signatures fold existing fields only.** `duration`, `shield`, `reduction`,
   `damage_bonus`, `cast_speed_bonus`, `area`/`radius`, `interval`/pulse count, `cadence`
   and `base`. No new mechanics (no charges, pulls, teleports or new emitters) in this
   slice — Blink, Gravity Well, Time Warp and Arcane Orbit get field-only signatures
   (cooldown, radius, duration) rather than new behaviour.
6. **Speed is multiplicative:** `cadence × 0.94^rank` (a true −6% per rank), floored at
   0.05 s.
7. **Multicast is +1 target per rank, always.** It is a legendary-only aspect card, so a
   single pick is +1 target; stacking comes from more legendary picks. It is rolled like any
   other legendary (base 1% weight), with no pity timer in v1.
8. **Learn seeds starting ranks by rarity:** `[0, 0, 1, 1, 2]` for common…legendary, written
   into the learned spell's signature aspect (Strength when the row has none). A legendary
   Learn is therefore a real pick, not a trap.
9. **`BuildState.ability_level` becomes getter-only** (`1 + spell_ranks(slot 0)`). The setter
   is deleted; the tests and debug paths that assign it switch to a new
   `set_ranks(ability_id, aspect, rank)` helper writing the aspect dictionary, so level has
   exactly one source of truth.

## Left to the builder

- The full per-spell signature table (name, field, per-rank value) for all 19 abilities,
  within the field-only rule above.
- Exact wording of card faces/details; whether the imbue card keeps its own face.
- Whether the four-card layout needs a scene change or a single HBox with four children.
- The authored `"aspects"` lists per row, and the test that pins them as expressible.
