# HUD spell bar and damage numbers — design

Date: 2026-11-28. Status: approved by the owner ("and go on the rest").

## Intent and why

A run currently tells you that you own "Mace 1 · Mend 2" in a small line in the
bottom-left stats panel, and nothing about whether a spell is ready. Damage is
invisible: the enemy flashes red, the shield shell appears, and the numbers
live only inside `CombatWiring`. The owner asked for the equipped spells along
the bottom of the screen with a cooldown meter each, and floating damage
numbers for hits landed and hits taken, so readiness and damage are readable
mid-fight.

## Goals

- A bottom-centre bar listing the local player's equipped spells by name and
  level, one slot each, with a meter that fills as the spell re-arms.
- Floating numbers at the enemy for damage the local player deals, and at the
  local body for damage it takes.
- Numbers are whole values: the damage actually applied, after element
  multipliers, resistance, reduction and the shield.
- Crits read bigger and orange; damage taken reads red; shield absorption
  reads blue.
- Everything tested headless in the existing suite; solo and co-op host work
  identically for the host's own numbers.

## Non-goals

- No damage numbers for the other player's hits on your screen (owner's call):
  a guest only sees what it takes, not what the host deals.
- No heal numbers, no vote/average displays, no floating text for status ticks
  (burn/poison drain health without passing through `take_damage`).
- No new art, fonts, or shaders; Label3D with the default font and the HUD's
  existing palette.
- The stats panel keeps level/HP/XP; its spell-name line is retired (hidden),
  because the bar now says the same thing.

## Current shape (what the change touches)

- `game/ui/hud.gd` + `hud.tscn` — one Control; clock top-centre, stats panel
  bottom-left, controls hint bottom-right; `ability_text` pushed by
  `Main._push_ability_line()`.
- `game/ability/ability.gd` — `_cooldown` is private, decremented by at most
  0.10 per tick, and re-armed from the cast's cadence (or the effect's duration
  when `cadence <= 0`). Nothing exposes readiness.
- `Main.abilities` — the local member's live `Ability` instances, rebuilt by
  `_sync_member()` and reused by definition id so cooldown survives a resync.
- `CombatWiring.resolve_hit()` — the single funnel for player-dealt damage
  (weapon arc, nova, rune pulse, bolt, chains, execute); it returns the exact
  damage applied.
- `game/player/wizard.gd:taken` — `take_damage` applies `damage_scale`
  (Sanctuary), then soaks with `shield`, then health. It knows both numbers.

## Approaches considered

1. **Bar as a HUD child built in code, numbers as world-space Label3D.**
   The bar needs live `Ability` instances, which only `Main` owns; the HUD is
   the thing that draws per-frame UI. Label3D billboards need no camera
   projection code and survive the torus-wrap position handling.
2. **A separate `CanvasLayer` scene for the bar.** More scene files, and
   `hud.tscn` already owns every per-frame readout; rejected as duplication.
3. **2D labels projected from world positions each frame.** Exact control of
   pixel size, but every label must be re-projected after the camera moves and
   the torus seam, and it needs camera plumbing into the HUD; rejected.
4. **Static global reporter on `CombatWiring`.** Fewer parameters, but a
   process-wide mutable sink that tests must clear and runs must reset;
   rejected in favour of passing a `Callable` down the call chain.

Picked: 1 + explicit callable.

## Design

**Ability readiness.** `Ability` gains `_rearm` (the value `_cooldown` was last
armed with) and `cooldown_fraction() -> float`: `1.0` when ready, else
`1.0 - _cooldown / _rearm`, clamped. A persistent aura (cadence 0) therefore
shows its duration draining, which is what "ready for 8 s" looks like.

**Spell bar.** New `game/ui/spell_bar.gd` (`extends HBoxContainer`,
`class_name SpellBar`), built by the HUD in code and anchored bottom-centre.
`refresh(abilities: Array)` rebuilds one slot per equipped ability: a Label
(`"Mace 3"`, level included) over a `ProgressBar` sized 132 × 6. `_process`
sets each fill from `cooldown_fraction()` and dims the label while cooling.
`Hud` gains `abilities: Array`, `_ensure_bar()`, and `set_abilities()`; its
`_process` calls the bar's refresh only when the list changed, and updates the
fills every frame. `Main._push_ability_line()` now pushes both the text and the
array, so every sync point already in place feeds the bar.

**Damage numbers.** New `game/ui/damage_numbers.gd` (`extends Node3D`,
`class_name DamageNumbers`): a 32-slot pool of `Label3D`s, billboarded,
`no_depth_test`, outlined, rising 1.1 m over 0.7 s while fading;
`show_hit(at, amount, crit)` white or orange-bigger, `show_taken(at, lost,
absorbed)` red and/or blue. `tick(delta)` advances and hides finished labels.

**Dealt.** `CombatWiring.resolve_hit(foe, base, element, kind, crit := false,
reporter := Callable())` calls `reporter` with the foe's position, the applied
damage and the crit flag; `resolve_area` and `resolve_weapon` forward both.
`Main` passes `_report_dealt`. `Ability._cast_damage` records `last_crit`; the
weapon, nova and rune paths forward it, and `_spawn_bolt`/`Projectile` carry it
so a bolt in flight keeps its cast's crit.

**Taken.** `Wizard` gains `signal damaged(lost: float, absorbed: float)` emitted
after `take_damage`; `Main` connects it for the local member's body (host body
1, or the guest's own body 2 on a client) and forwards to the numbers view.

## Decisions left to the builder

Exact slot spacing, label font sizes and the bar's vertical offset; whether the
numbers view lives under `Main` or the HUD's parent (it must be a Node3D, so
`Main`); pooling size if the horde outruns 32 concurrent labels.
