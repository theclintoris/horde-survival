# HUD Spell Bar and Damage Numbers Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Equipped spells get a bottom-centre bar with a re-arm meter each, and combat damage prints floating numbers at the enemy hit and at the local body hurt.

**Architecture:** `Ability` exposes readiness; `SpellBar` (a widget the HUD builds in code) draws it from `Main.abilities`; `DamageNumbers` (a pooled Node3D of Label3Ds under `Main`) is fed by an optional reporter callable threaded through `CombatWiring.resolve_hit` and by a new `Wizard.damaged` signal for damage taken.

**Tech Stack:** Godot 4.7.2 GDScript; headless test suite `game/tests/run_all.gd`.

**Spec:** `docs/superpowers/specs/2026-11-28-hud-spell-bar-and-damage-numbers-design.md`

## Global Constraints

- Suite: `& "D:\GameDev\bin\godot.cmd" --headless --path game --script res://tests/run_all.gd` — must print `TESTS <n> passed 0 failed`.
- Baseline at plan time: **452 passed**. Each task states the new expected total.
- Effects advance in 0.10 s ticks (`RunClock.MAX_STEP`); never one big `tick(1.0)`.
- New `class_name` scripts need `godot --headless --path game --import` before the suite, and their `.uid` sibling files are committed.
- Existing public signatures gain only defaulted parameters; no test may need editing to keep passing.
- `Main.profile_path` must be deleted/reset per test (`user://test_meta_*.json`) or results leak between tests.
- Windows: no `head`; use `Select-String`/`Select-Object`.

## Review Focus

- A run with **no equipped abilities** (a guest before its first sync, an off-tree HUD) — the bar must draw zero slots and raise nothing.
- A **killing blow**: the reporter runs before `queue_free` and must use a position captured at hit time, not a freed node.
- **Zero damage** (fully resisted, out of range, or a shield that absorbed everything) — no `0` label, and a fully-soaked hit still shows the blue absorbed number.
- **More than 32 concurrent numbers** — the pool recycles the oldest, never crashes or leaks nodes.
- **Crits** — a crit must be visually distinct and must carry the same applied value the enemy lost, including after `resolve_area`'s `damage_mult`.

---

### Task 1: Ability readiness

**Files:**
- Modify: `game/ability/ability.gd` (fields near `_cooldown` line 21; the arm at line 37; add two members)
- Test: `game/tests/test_ability_cooldown.gd`

**Interfaces:**
- Consumes: existing `_cooldown`, `definition.cadence`, `definition.duration`.
- Produces: `Ability._rearm: float` and `Ability.cooldown_fraction() -> float` (1.0 when ready, else `clampf(1.0 - _cooldown / _rearm, 0.0, 1.0)`; 1.0 when `_rearm <= 0.0`), for Task 2's bar.

- [ ] **Step 1: Write the failing test** — `test_ability_cooldown.gd` with an aura definition (`emitter = "aura"`, `cadence = 0.0`, `duration = 4.0`, `base_heal = 1.0`) so it casts with no enemies: fresh ability `cooldown_fraction() == 1.0`; after one `tick(0.1, [])` that fired (`casts == 1`) it is `0.0`; after twenty more `tick(0.1, [])` it is `assert_almost_eq(frac, 0.5, 0.06)`; after forty more steps `1.0` again.

- [ ] **Step 2: Run the suite** — expected `SCRIPT ERROR` about `cooldown_fraction` (or a failed assertion) and a nonzero failed count.

- [ ] **Step 3: Implement** — set `_rearm = _cooldown` wherever `_cooldown` is armed (the line-37 arm), and add `func cooldown_fraction() -> float` returning 1.0 when `_rearm <= 0.0`, else the clamp above.

- [ ] **Step 4: Run the suite** — expected `TESTS 455 passed 0 failed` (452 + 3).

- [ ] **Step 5: Commit** — `feat: expose how re-armed a spell is`.

### Task 2: Spell bar widget

**Files:**
- Create: `game/ui/spell_bar.gd`
- Test: `game/tests/test_spell_bar.gd`

**Interfaces:**
- Consumes: `Ability.cooldown_fraction()`, `Ability.definition.display_name`, `Ability.level`.
- Produces: `class_name SpellBar extends HBoxContainer`; `refresh(abilities: Array, imbue: String = "") -> void`; `slot_count() -> int`; `slot_text(index: int) -> String`; `slot_fraction(index: int) -> float`; `tick(delta: float) -> void` for tests that drive it without a tree. Labels read `"<name> <level>"` and, for slot 0 only, `" · <imbue>"` when `imbue != ""`.

- [ ] **Step 1: Write the failing test** — build two `Ability`s by hand (`definition.display_name = "Mace"`, level 3; `"Mend"`, level 1), `SpellBar.new()`, `refresh([a, b], "Fire")`: `slot_count() == 2`, `slot_text(0) == "Mace 3 · Fire"`, `slot_text(1) == "Mend 1"`, `slot_fraction(0) == 1.0`; `refresh([])` gives `slot_count() == 0` and no error; a cooling ability (`_cooldown` set, `_rearm` set) reports a fraction under 1.0 after `tick`.

- [ ] **Step 2: Run the suite** — expected failure `Identifier "SpellBar" not declared`.

- [ ] **Step 3: Implement** — `HBoxContainer`, `alignment = ALIGNMENT_CENTER`, `add_theme_constant_override("separation", 10)`; each slot a `VBoxContainer` with a `Label` (font size 15) and a `ProgressBar` (`custom_minimum_size = Vector2(132, 6)`, `show_percentage = false`, `max_value = 1.0`, `step = 0.01`, track/fill `StyleBoxFlat`s matching the HUD palette: track `0.115,0.18,0.22`, fill `0.31,0.75,0.78`); `refresh` frees previous children and rebuilds; `tick` sets `value` per slot and dims the label (`modulate.a = 0.55`) while `fraction < 1.0`.

- [ ] **Step 4: Run the suite** — expected `TESTS 460 passed 0 failed`.

- [ ] **Step 5: Commit** — `feat: draw the equipped spells and their meters`.

### Task 3: HUD bar and Main push

**Files:**
- Modify: `game/ui/hud.gd` (add `abilities`, `_ensure_bar`, `set_abilities`; hide `ability_label` in `_ready`)
- Modify: `game/scenes/main.gd` (`_push_ability_line()` around line 627)
- Test: `game/tests/test_hud_spell_bar.gd`

**Interfaces:**
- Consumes: Task 2's `SpellBar.refresh/ab/b/tick`.
- Produces: `Hud.abilities: Array`, `Hud.set_abilities(abilities: Array, imbue := "")`, `Hud.spell_bar` (the bar node or null); `Main._push_ability_line()` keeps setting `hud.ability_text` and now also calls `hud.set_abilities(abilities, str(build.imbue))`.

- [ ] **Step 1: Write the failing test** — off-tree `Hud.new()` (call `_process(0.0)` directly): `set_abilities([])` then `spell_bar != null && spell_bar.slot_count() == 0`; `set_abilities([one_ability], "Fire")` gives one slot reading `"Mace 1 · Fire"`; and with `Main.new()` + `start_run("wizard")` in a tree, `main.hud.abilities.size() == main.abilities.size()` and the bar's slot count matches.

- [ ] **Step 2: Run the suite** — expected failures on the missing `set_abilities`.

- [ ] **Step 3: Implement** — `_ensure_bar()` creates the bar once, adds it as a child of `self` (the Hud Control), anchors it bottom-centre (`anchor_left = anchor_right = 0.5`, `anchor_top = 1.0`, `offset_top = -118`, `offset_bottom = -92`, `offset_left = -300`, `offset_right = 300`), `mouse_filter = MOUSE_FILTER_IGNORE`; `set_abilities` stores and refreshes; `_process` calls `spell_bar.tick(0.0)`-style fill update each frame (the bar's `_process` may do it instead — pick one, and the test calls `hud._process(0.0)`); hide `ability_label` in `_ready` (`ability_label.visible = false`) since the bar now carries the names, but keep setting `ability_text` (existing test).

- [ ] **Step 4: Run the suite** — expected `TESTS 464 passed 0 failed`.

- [ ] **Step 5: Commit** — `feat: put the spell bar on the hud`.

### Task 4: Damage numbers view

**Files:**
- Create: `game/ui/damage_numbers.gd`
- Test: `game/tests/test_damage_numbers.gd`

**Interfaces:**
- Produces: `class_name DamageNumbers extends Node3D`; `show_hit(at: Vector3, amount: float, crit := false) -> void`; `show_taken(at: Vector3, lost: float, absorbed: float) -> void`; `tick(delta: float) -> void`; `active_count() -> int`; `label_text(index: int) -> String`; `label_position(index: int) -> Vector3`. Pool of 32 `Label3D`s, `POOL := 32`, `LIFE := 0.7`, `RISE := 1.1`.

- [ ] **Step 1: Write the failing test** — `DamageNumbers.new()`; `show_hit(Vector3(1, 0, 2), 12.4)` → `active_count() == 1`, `label_text(0) == "12"`, `label_position(0).y` near 0; `show_hit(at, 40.0, true)` → second label `"40"`; `show_taken(at, 20.0, 10.0)` → two labels (`"20"` red, `"10"` blue) or one joined label — pin whichever the implementation uses; zero values show nothing (`show_hit(at, 0.0)` adds no label, `show_taken(at, 0.0, 0.0)` adds none); 40 hits at once keep `active_count() <= 32`; `tick(0.7)` hides everything (`active_count() == 0`) and a shown label rose by ~`RISE` at half life.

- [ ] **Step 2: Run the suite** — expected `Identifier "DamageNumbers" not declared`.

- [ ] **Step 3: Implement** — build the 32 labels lazily in `_ready` or on first use (`Label3D`, `billboard = BaseMaterial3D.BILLBOARD_ENABLED`, `no_depth_test = true`, `outline_size = 8`, `font_size` 40 for a hit / 52 for a crit, `pixel_size = 0.0025`, `visible = false`, added as children); `show_hit` recycles the oldest live label (`roundi`), sets text/modulate (white, or `Color(1, 0.62, 0.2)` on crit) and starts its life; `show_taken` shows lost in `Color(1, 0.35, 0.32)` and absorbed in `Color(0.45, 0.75, 1)`; `tick` advances life, raises `position.y += RISE * delta / LIFE`, fades `modulate.a`, and hides at the end.

- [ ] **Step 4: Run the suite** — expected `TESTS 470 passed 0 failed`.

- [ ] **Step 5: Commit** — `feat: float the damage numbers over the fight`.

### Task 5: Report the dealt damage

**Files:**
- Modify: `game/scenes/combat_wiring.gd` (signatures at lines 6-25, 50-54, 56-70)
- Modify: `game/ability/ability.gd` (`_cast_damage`, line 60-66: set `last_crit`)
- Modify: `game/ability/projectile.gd` (carry `crit`)
- Test: `game/tests/test_damage_report.gd`

**Interfaces:**
- Consumes: Task 4's `show_hit`.
- Produces: `CombatWiring.resolve_hit(foe, base_damage, element, event_kind, crit := false, reporter := Callable()) -> Dictionary` (same return); `resolve_area(foe, base_damage, element, event_kind, mods, crit := false, reporter := Callable())`; `resolve_weapon(ability, enemies, mods, from, facing, reporter := Callable())`; `Ability.last_crit: bool`; `Projectile.crit: bool`.

- [ ] **Step 1: Write the failing test** — an `Enemy.new()` at a known position; a `Callable` collector; `resolve_hit(foe, 10.0, "", "hit", false, collector)` reports `(Vector3 position of foe, 10.0, false)`; `resolve_hit(foe, 10.0, "", "hit", true, collector)` reports crit true; a dead foe reports nothing; `resolve_hit(foe, 10.0, "", "hit", false)` with no reporter is silent and still damages; `resolve_area(foe, 10.0, "", "hit", mods_with_damage_mult_1_5, false, collector)` reports 15.0.

- [ ] **Step 2: Run the suite** — expected failure (`Method expected 4 argument(s)`).

- [ ] **Step 3: Implement** — call `reporter` only when `reporter.is_valid()`; capture the position with `_position_of(foe)` before `foe.take_damage(...)`; forward `crit` and `reporter` through `resolve_area` and `resolve_weapon`; in `Ability._cast_damage` set `last_crit` from the crit roll; `Projectile.crit` defaults false and is set by the caller.

- [ ] **Step 4: Run the suite** — expected `TESTS 478 passed 0 failed`.

- [ ] **Step 5: Commit** — `feat: report the damage a hit actually applied`.

### Task 6: Wire the numbers into a run

**Files:**
- Modify: `game/player/wizard.gd` (`signal damaged(lost, absorbed)`, emit at the end of `take_damage`)
- Modify: `game/scenes/main.gd` (`numbers: DamageNumbers`, `_report_dealt`, `_on_local_damaged`, tick, `start_run`, `spawn_guest_body`, `rejoin_guest_body`, `_nova`, `_tick_runes`, `cast_at`, `_on_bolt_hit`, `_spawn_bolt`)
- Test: `game/tests/test_damage_numbers_run.gd`

**Interfaces:**
- Consumes: Task 4, Task 5.
- Produces: `Main.numbers: DamageNumbers` created in `start_run` and added as a child; `Main._report_dealt(at: Vector3, amount: float, crit: bool) -> void`; `Main._local_member_id() -> int` = `CoopSession.GUEST_MEMBER_ID` when `remote` else `CoopSession.HOST_MEMBER_ID`; `Wizard.damaged(lost, absorbed)`.

- [ ] **Step 1: Write the failing test** — `Main.new()` in a tree, `start_run("wizard")`: `main.numbers != null`; `main._report_dealt(Vector3.ZERO, 7.0, false)` leaves `numbers.active_count() == 1`; `main.player.take_damage(20.0)` with `shield = 5.0` leaves two more active labels and the labels read `"15"` and `"5"`; `main.tick(RunClock.MAX_STEP)` does not error and ages them.

- [ ] **Step 2: Run the suite** — expected failures on `numbers` / `damaged`.

- [ ] **Step 3: Implement** — `Wizard.take_damage` emits `damaged(maxf(0.0, hit - soak), soak)` after applying; `start_run` builds the numbers node, connects `player.damaged` when `member.id == _local_member_id()`, and connects the same signal for the guest's own body in `spawn_guest_body`/`rejoin_guest_body`; `tick` calls `numbers.tick(step)`; `_nova` and `_tick_runes` pass `who.last_crit`/`rune.crit`; `cast_at` and `_spawn_bolt` carry `crit`; `_on_bolt_hit` forwards it. Every call site passes `_report_dealt` (bound callable, guard `numbers != null`).

- [ ] **Step 4: Run the suite** — expected `TESTS 483 passed 0 failed`.

- [ ] **Step 5: Commit** — `feat: show the numbers you deal and take in a run`.

### Task 7: Close-out

**Files:**
- Modify: `docs/testing-results.csv` (append the milestone row)
- Modify: `docs/superpowers/specs/2026-11-28-hud-spell-bar-and-damage-numbers-design.md` (status header)

- [ ] **Step 1:** Run the suite once more; record the count.
- [ ] **Step 2:** Append `2026-11-28, <sha>, <tests>, <baseline>, 0` to `docs/testing-results.csv`.
- [ ] **Step 3:** Rebuild `builds/windows/HordeSurvival.exe` with the established export command.
- [ ] **Step 4:** Commit both docs; report the build path and the suite count to the owner.

---

## Status: COMPLETE (2026-11-28)

Shipped in commits `b8d6b82` (damage numbers wiring, on top of `d1f88ed` bar commit). Suite 451 → **480 passed 0 failed**. Live arena probe: bar read `Mace 1`, four mace casts in four seconds, 500 → 446.4 on a planted guard, one number on screen. Build uilds/windows/HordeSurvival.exe, 109,562,744 bytes.

Known limits: a guest's own dealt damage is resolved on the host, so a guest only sees the damage it takes; DoT ticks (burn/poison) drain health without passing `take_damage` and print no number; the numbers pool is 32 labels and recycles the oldest.
