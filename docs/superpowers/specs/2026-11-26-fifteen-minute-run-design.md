# The 15-minute run, and the cleric — design

**Date:** 2026-11-26 · **Status:** awaiting owner approval · **Supersedes nothing**; builds on
`2026-11-16-horde-survival-design.md` and `HANDOFF.md` §5, which remain the source of truth for the game's rules.

## 1. Intent and why

The shipped slice ends at 5:00 with nothing to be there for: one wizard, eight imbues, three enemy archetypes and
a meadow. The design has always said the run is **15:00 with six run-defining effects** and **ten classes**. This
milestone builds the spine of that run and the second hero, so the game becomes the thing you play repeatedly
rather than a demo you finish once.

The owner's two decisions for this milestone:

- **Systems first, then content.** Build the shared machinery (`weapon`, `blessing`, `aura` emitters and a
  data-driven run-modifier stack) *before* authoring scrolls and the cleric on top, so the remaining eight classes
  and every later scroll reuse it instead of being rewritten.
- **The meta shop is in scope.** A 15-minute run without the 20 stat tiers is not survivable at a fair difficulty;
  gold, the shop and its persistence ship with the run so the ramp is tuned against a build the player is growing.
- **The 4-slot ability draft is in scope** (owner, this session). The cleric cannot reach Zeal, Mend or an aura
  without it, and it serves all ten classes — so it is built now rather than after the class.
- **Hero select and the class layer are in scope**: stat blocks for both classes and the two innates that solos can
  actually use; Martyr's Grip waits for the revive system with co-op.
- **Only shop rows with a live seam ship purchasable**; the four with nothing behind them are visible, locked and
  labelled, and the shop total is recomputed for the sixteen that work.

## 2. Goals

1. A run that lasts **15:00** on one map, with the timeline in `HANDOFF.md` §5.1: scroll objectives at 3/6/9/12,
   minibosses at 5/10, final boss at 15.
2. **Scroll effects that change how you play** — eighteen of them authored, twelve offered at tier 1, six at tier 2.
3. **The cleric** playable end to end, with `weapon`, `blessing` and `aura` built as real systems.
4. **The 4-slot ability draft** (HANDOFF §5.4) for both classes: ability cards, replacement at
   `L − ceil(0.2 × L)`, weapon swaps, Reroll/Banish/Lock. Without it the cleric has no route to its kit.
5. **Hero selection and the class layer** (§5.10): stat blocks for wizard and cleric, and the two innates that do
   not need revive plumbing (party-wide and numeric-self). Martyr's Grip is deferred with the revive system.
6. **The meta shop**: gold from a run, 20 rows over 10 tiers, spending between runs, saved to disk. **Every visible,
   purchasable row does something**; rows with no seam this milestone are shown locked and labelled.
7. Elites as a real threat, since they are what makes a 15-minute run read differently from a 5-minute one.
8. The suite stays honest: every new mechanic arrives with a test that fails when the mechanic is deleted.

## 3. Non-goals

- Co-op wiring. `RoomCode`, `Transport`/`EnetTransport`, `Snapshot`, `SessionModel` and `RunHost` stay built and
  tested but uncalled; live two-player is phase 2 (owner, m03682).
- The other eight classes, maps 2–3, and the scroll reliquary's multi-map variants.
- Element recipes (the 44 imbue table) and refined imbues. Imbues remain: element on `hit`/`heal`/`summon` at
  levels 10 and 15, exactly as shipped.
- Art beyond what the existing `actor_models.gd` low-poly kit can express.

## 4. Anti-goals — what would make this a failure even if it works

- **Scrolls that are just numbers.** "+10% damage" is a failed scroll. A scroll must change a decision the player
  makes: where they stand, what they kite, when they commit.
- **A cleric that is a weaker wizard.** If the mace cleave plus Zeal does not have a distinct rhythm (short range,
  heavy hits, standing in your own auras) it has no reason to exist.
- **A shop that trivialises the run.** If the first 30 minutes of gold makes 15:00 a walkover, the ramp is wrong.
- **A second tuning pass later.** Numbers in this document are working values taken from `HANDOFF.md` and
  `meta-progression-tuning.xlsx`; they are not re-invented here.

## 5. Approaches considered

1. **Systems-first (chosen).** Build `weapon`, `blessing`, `aura` and a typed run-modifier stack, then author the
   scroll catalogue, the timeline and the cleric on top. Costs more before anything is visible; nothing is rewritten
   when the paladin and the remaining scrolls arrive.
2. **Content-first.** Fake auras with `nova`/`orbit`, hard-code each scroll's effect, ship the 15:00 loop, refactor
   when the second support class lands. Fastest to visible, but the auras and every scroll get built twice.
3. **Cleric-first.** Ship the cleric into the current 5:00 slice, leave the run length alone. Proves the class early
   but leaves the run's spine untouched, which is the thing this milestone exists for.

Owner chose **1**. The tradeoff accepted: roughly a third of the work is invisible until the content lands on it.

## 6. What gets built

### 6.1 Three new emitters (14 total systems)

- **`weapon`** — a melee arc: reach, arc width, cadence, and a cleave that hits every enemy inside the arc once per
  swing. Used by cleric, paladin, knight, rogue, assassin (and ranger's bow as a single-target variant). Slot 1 of a
  martial hero is a weapon drawn from the shared ten-weapon pool (§5.8b of the handoff).
- **`blessing`** — a timed status with **positive** modifiers, applied to the caster and, in co-op, to allies in
  radius. Rides the existing status system (`apply_status`, `tick_statuses`), so a buff is a status whose modifiers
  add rather than damage. No new subsystem.
- **`aura`** — a persistent radius whose effect is re-applied on a tick to everything inside. Reuses the status path
  for its effect and the `slow_field` shape for its radius.

`blessing` and `aura` carry the cleric's support kit; `weapon` carries its offence. All three are data rows plus one
script each, in the shape `ability_def.gd` already defines.

### 6.2 The run-modifier stack (how scrolls work)

A single `RunModifiers` object on the run, holding an array of `{id, kind, value}`, loaded from
`game/run/run_modifiers.json` so effects are content, not code. The kinds are a small closed vocabulary:

| Kind | Read by | Example |
|---|---|---|
| `damage_mult` | `DamageModel` | +15% damage |
| `crit_chance_add` | `DamageModel` | +10% crit, still capped at 50% |
| `area_mult` | ability spawn | +30% Ability Size |
| `cast_speed_mult` | `Ability` cadence | +20% cast speed |
| `spread_radius_mult` | `CombatWiring` (Fire) | Fire spreads twice as far |
| `chain_count_add` | `CombatWiring` (Lightning) | +2 chain targets |
| `execute_threshold_add` | `CombatWiring` (Death) | +5% execute threshold, still capped at 30% |
| `dot_stack_mult` | status application | Poison stacks twice as fast |
| `slow_strength_mult` | status application | Ice slows 50% harder |
| `heal_mult` | healing paths | +40% healing |
| `pickup_radius_mult` | `XpPool` pickup | +50% pickup radius |
| `spawn_rate_mult` | `Spawner` | +20% spawn rate (a *cursed* scroll) |
| `on_kill:<effect>` | event hook | blink 1.5 m, or refund a cast |
| `on_lethal` | death path | survive one lethal hit at 1 HP |
| `repeat_damage` | `CombatWiring` | 25% of damage repeats after 0.5 s |

`on_kill`, `on_lethal` and `repeat_damage` are the three that cannot be expressed as a multiplier, so they are event
hooks with one implementation each. Everything else is a number read at a named seam — which is what makes 18
scrolls a data file rather than 18 bespoke systems.

### 6.3 Scroll catalogue (map 1)

Tier 1, offered one-of-three at 3/6/9/12. Each entry states the **decision it changes**.

**Prerequisite rule (important).** Six of the twelve read an element, and the first imbue does not land until
ability level 10 — so at 3:00 most builds have no element at all. Therefore: an **element-free pool** seeds the
3:00 offer (entries 7, 8, 10, 11, 12 plus the replacement 9 below), and an element scroll is only ever offered once
the build actually holds that element. A scroll is never offered dead, and never silently wasted.

1. **Cinder Trail** — Fire spreads to enemies 2× as far. *Kite into packs instead of away from them.*
2. **Static Bloom** — Lightning chains to 2 extra targets. *Fight in the thickest part of the wave.*
3. **Last Rites** — +5% execute threshold. *Chip, don't burst.*
4. **Creeping Rot** — Poison stacks twice as fast. *Stay on one target instead of spreading.*
5. **Deep Freeze** — Ice slows 50% harder. *Use control as your defence instead of movement.*
6. **Tidecall** — +40% healing and Water's heal-over-time ticks twice. *Stand in damage you would otherwise avoid.*
7. **Reaper's Step** — a kill blinks you 1.5 m toward the cursor. *Kill in a line; movement becomes a reward.*
8. **Momentum** — every fifth cast repeats at 50%. *Build cast speed to feed the fifth cast.*
9. **Bulwark** — 15% damage reduction while below half HP. *Fight low instead of fleeing low.*
10. **Second Wind** — survive one lethal hit at 1 HP, once per run. *Take the risky wave.*
11. **Glass Cannon** — +25% damage, −20% max HP. *Trade the safety net for the tempo.*
12. **Hunger** — +50% gold, −15% move speed. *Greed: the run pays for the next run.*

Tier 2, from the 5:00 and 10:00 minibosses.

13. **Echo** — 25% of all damage repeats after 0.5 s. *Front-load, don't sustain.*
14. **Overcharged** — statuses you apply last 50% longer and tick 50% harder. *Commit to one element's status rather
    than swapping targets.* (Refined Edge is cut: refined imbues are a non-goal here — §3.)
15. **Overkill Carry** — excess damage from a killing hit spills to the nearest enemy. *Hit the big one last.*
16. **Time Dilation** — enemies within 6 m are 15% slower while you stand still. *Plant your feet as a tactic.*
17. **Blood Tithe** — heal 2% max HP per kill, capped at 10 HP/s. *Aggression as sustain.*
18. **Culling Mark** — every 20th kill marks the wave's strongest enemy for 10% extra damage taken. *Track kills.*

### 6.4 The timeline

`RunClock` gains the full event table. Each event is data (`game/run/timeline.json`): `{at, kind, payload}` with
`kind ∈ {wave_shift, scroll, miniboss, boss, end}`. The slice's `SLICE_END = 300` becomes `RUN_END = 900`; the
0.5 XP-curve multiplier from the slice is removed and the baseline `10 + 8(L−1)` curve is retuned against the shop.

- **Scroll objective:** a reliquary spawns at a marked point 18–24 m from the player, with a 20 s hold to open
  (`E`/pad south; holding is interrupted by damage). Choosing from three scrolls pauses the game.
- **Minibosses (5:00 and 10:00):** one authored archetype each, seeded from the map's ecosystem, with **one unique
  ability plus two shared** abilities. Killing one offers one of three tier-2 scrolls.
- **Boss (15:00):** the map's guardian, **three unique abilities plus two shared**, three phases at 66% and 33% HP,
  and a health bar. The run ends on its death (win) or the player's (loss).

**Clock and payouts at the end.** The clock **clamps at 900**, the horde **stops spawning** once the boss is alive
(the arena keeps the enemies already on the field), and the HP ramp holds at its 900 s value. The **+150 survival
payout is awarded when the boss spawns**, so a player who dies to the boss keeps it; the **+400 win payout is
additional** and only on the kill. That means the three payouts are `+150` boss spawned, `+400` boss killed, and
`+250` per miniboss killed, on top of `1 × kills × bounty_mult`.

### 6.5 Enemy ramp to 15:00

`HpRamp` **keeps the shipped keys exactly as they are** — `[0,1.0] [180,1.6] [300,2.2] [360,2.7] [540,4.2]
[600,5.0] [720,7.0] [900,11.0]`. There are no keys past 900 because the clock clamps at 900 (§6.4); the 11.0×
multiplier at 900 s *is* the boss-fight difficulty. The spawner's per-second curve stays kill-rate driven; the alive
cap rises from 60 to **80** after 10:00 to make the last third feel like a horde rather than a queue.

The **Tempo Governor is out of scope** (HANDOFF §5.15 keeps it as designed): it adapts enemy HP from measured party
DPS, which makes the end-to-end probe non-deterministic, and this milestone's job is a playable authored ramp.
`RunClock.target_ttk()` stays unused.

**Elites** arrive as designed (handoff §5.11): never on basics; an elite rolls one imbue at `min(1, 0.10 × minute)`,
a second past 10:00; imbued enemies take 50% from their own element and ignore that element's status. Elites are the
reason a mono-element build has a bad minute 12.

### 6.6 The cleric

Numbers from `HANDOFF.md` §5.10 (`HP 110`, class Damage `80` → `char_dps 4.00`, lowest damage in the game) and the
ten-ability table in §5.2. Abilities, in build order:

| # | Ability | Emitter | Note for the builder |
|---|---|---|---|
| 1 | **Mace** | `weapon` | cleave arc, reach 2.6 m, ~110° arc, slow cadence; its entire offence |
| 2 | **Zeal** | `blessing` | +damage, +cast speed; includes the caster — this is the cleric's damage |
| 3 | **Mend** | heal | biggest single heal; self in solo |
| 4 | **Hymn of Renewal** | `aura` | regen tick inside radius |
| 5 | **Warding Light** | `barrier` | absorb shield on caster (and allies in co-op) |
| 6 | **Consecration** | `placed_rune` | heals allies, chips enemies — the only damage spell |
| 7 | **Sanctuary** | `aura` | damage reduction inside radius |
| 8 | **Swiftness** | `blessing` | +move speed, +dodge |
| 9 | **Absolution** | `nova` utility | strips burn/poison/chill from the caster (and allies in co-op) |
| 10 | **Rally** | utility | **not buildable in solo** — no ally to raise |

Rally is out of scope by design (owner accepted, m00588): the solo cleric draws from nine. The class therefore needs
`weapon`, `blessing`, `aura`, plus reuse of `barrier`, `placed_rune` and the heal path. The cleric is deliberately
weak solo; that is accepted, not a bug to fix.

### 6.7 The meta shop

- **Gold:** `1 × kills × bounty_mult` plus an outcome payout (working values: **+150** for surviving, **+400** for a
  win, **+250** for a miniboss kill). Working values, tuned with the ramp.
- **Twenty rows**, ten tiers each, costs from `meta-progression-tuning.xlsx` sheet `Meta shop`
  (**A** utility base 60, **B** defence 90, **C** offence 130, ratio 1.5).
- **Sixteen rows are purchasable and all of them work:** Damage, Critical Chance, Critical Damage, Cast Speed,
  Ability Size, Max HP, Move Speed, Luck, Reroll, Banish, Lock, Exp Gain, Bounty, Regen, Armour, Dodge. Each gets a
  seam in this milestone — Reroll/Banish/Lock exist only because the draft ships (§6.10).
- **Four rows are visible, locked and labelled**, because nothing behind them exists yet: **Pickup Range** (*no item
  pickups in the game*) and the revive trio **Revive Speed / Charges / AoE** (*co-op only*).
- **The shop total is recomputed** for the sixteen purchasable rows from the workbook and pinned in the plan; the
  headline 234,618 figure covers stats this milestone does not sell, so it is not restated here.
- **Persistence:** `user://meta.json` (`{"gold": int, "levels": {stat: int}}`), written on every purchase and every
  run end, read at boot; corrupt or missing file starts fresh with a log line, never a crash.
- **Shop UI:** a scene between runs with the 20 rows, current level, next cost and the stat's effect; keyboard and
  pad navigable; a Play button starts the run.

### 6.8 What stays exactly as it is

Element table and imbues, card rarity and card text, the 30 s safe auto-pick and its rules, `RunHost`/`Snapshot`/
`SessionModel`, the meadow's look, and the harness and its rules. `BuildState` grows from one `ability_level` to a
four-slot list, but the *mechanics* of a card (rarity, magnitude, text, delta) do not change. Every new table is data
with a loader test; every new rule gets a mutation-proof test.

### 6.10 The ability draft (four slots)

`BuildState` becomes a four-slot list of `{ability_id, level}`, slot 1 seeded from the hero's kit. The card deck
gains an **ability** card kind beside stat and imbue cards, drawn from the hero's own ten-ability pool (never the
other class's). Rules from HANDOFF §5.4, all in scope:

- A new ability fills an empty slot; with four full it **replaces** one, arriving at `L − ceil(0.2 × L)`, floor 1.
- An upgrade card levels an ability the build already holds; it never introduces a replacement.
- A replaced ability loses its element if the carried level drops below 10 (or the second imbue below 15).
- **Weapon swaps** are replacements drawn from the ten-weapon pool filtered by the class's allowlist; for martial
  heroes the weapon occupies slot 1.
- **Reroll / Banish / Lock** are draft actions bought from the shop: Reroll redraws the three offers (each use costs
  one charge), Banish removes a card from this run's pool permanently, Lock pins the current three offers into the
  next level-up. Charges are per run, from shop tiers plus nothing else — no in-run reroll economy.
- **"Finalise build"** blocks replacements for the rest of the run, and never blocks imbues. It is a button on the
  card screen, available from minute 1.
- The 30 s auto-pick stays safe: it never replaces, never downgrades, never takes an imbue.

### 6.11 Hero selection and the class layer

A **hero-select screen** at the start of a run (and inside the shop's Play flow) offering the two built classes.
Each class carries HANDOFF §5.10's stat block — max HP, armour, move speed, cast speed, crit chance, regen, class
damage — plus its **innates**: the party-wide one (scales 25% → 100% between level 1 and 20, solo reads as self) and
the numeric-self one (the affinity bonus, applied once per category, never stacked). The unique personal innate
ships for both classes **except** the cleric's Martyr's Grip, which needs revive plumbing and is deferred with it.
Class restrictions block **self-acquisition** only: the knight cannot buy Dodge and the sorcerer/assassin cannot buy
Armour, but an ally-granted buff still applies.

### 6.12 Deliberately out, and why

| Cut | Why |
|---|---|
| **Tempo Governor** | Adaptive HP from measured DPS makes the seeded probe non-deterministic; the authored ramp is what this milestone tunes. |
| **Floor XP pickups** | XP stays direct on kill (`on_enemy_died`). No pickup system means Pickup Range is inert (see §6.7) and no scroll may depend on pickups. |
| **Refined / double imbues** | Non-goal (§3); Refined Edge was replaced by Overcharged. |
| **Revive plumbing** | Solo has nobody to revive; the three revive shop rows stay visible-but-locked and Martyr's Grip is deferred. |
| **Elite authored art** | An elite is a *promoted* shipped archetype — scale 1.6× HP, 1.25× speed, one rolled imbue, 50% resistance to its own element, immune to that element's status. Spawn share rises from 0 to about 1 in 12 spawns after 6:00. This is what makes minute 12 hostile to a mono-element build. |

## 7. Testing

- Unit tests per module, in the existing harness: modifier stack (each kind read at its seam), scroll catalogue
  (18 entries parse; every kind is one the stack implements), weapon arc geometry, blessing/aura application and
  expiry, timeline events at each minute, HP ramp keys, shop costs and persistence round-trip, cleric ability
  definitions.
- One **seeded end-to-end probe** that drives the run with scripted input like the QA probe in `CODEX_HANDOFF.md`.
  Two contracts, stated exactly: a **fresh profile reaches the boss at 15:00 and is expected to lose that fight**;
  a **mid-tier profile (~60% of the shop) kills the boss**. The first target is "reach it", not "win it" — the shop
  is what converts a reached boss into a killed one, and that is the whole point of the meta layer.
- The suite's total is a contract: state the new expected count up front and keep it exact.

## 8. Risks

1. **The 15-minute ramp is a guess.** Mitigated by the seeded probe and by keeping every pacing number in one
   `game/run/tuning.json` so it can be retuned without touching code.
2. **The cleric is unfun solo.** Accepted by the owner as a co-op-first consequence; if it reads as broken, the fix
   is a solo-only self-heal on the mace, not a redesign.
3. **Scope**: this is roughly 3× the vertical slice once the draft and the class layer are counted. The timeline and
   scrolls land before the cleric, and the draft before the shop, so a partial delivery is still a better game.

## 9. Left to the builder

- Exact mace arc/timing, blessing/aura radii and durations, and elite stat multipliers — working values not yet
  fixed anywhere; tune against the seeded probe.
- Boss and miniboss kits' damage numbers, and whether the map-1 boss reuses the Briar Guard model at scale.
- Whether `overkill_carry` and `repeat_damage` read as one system or two.
- Shop UI's exact layout on pad.
- The exact clause order of the draft offer roller (ability vs stat vs imbue weights) and how many ability cards a
  hero sees before minute 5 — the draft's pacing is a feel question, not a rules question.
- Which of the two innates each class gets as its "unique personal" one, given Martyr's Grip is deferred.
