# Cast loop and the healer's kit — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every equipped ability auto-casts on its own cooldown, and the cleric actually heals — Mend, Warding Light, Hymn of Renewal, Sanctuary, Consecration and Absolution all work under the decided sustain rules.

**Architecture:** One `Ability` instance per build slot, each ticking independently and emitting `cast_fired`; `Main` binds the instance so `resolve_cast` reads that ability's own row and owns every effect (nova, aura, barrier, rune, heal). Three pure helpers — `CastRules` (is it time?), `HealMath` (how much would land?) and the existing `Healing` (clamping and cleanse) — keep the decisions testable without a scene tree.

**Tech Stack:** Godot 4.7.2, GDScript, headless `SceneTree` test harness (`game/tests/run_all.gd`), JSON kit rows under `game/classes/`.

**Spec:** `docs/superpowers/specs/2026-11-27-cast-loop-and-heal-design.md`

## Status: COMPLETE (2026-11-27)

All ten tasks implemented, reviewed task-by-task, then reviewed as a whole branch and fixed. Merged to `main` as `e11b19f`; `milestone/fifteen-minute-run` carries the same commits. Suite went **267 → 340 passed, 0 failed**. Ledger with every ruling and deferred minor: `.superpowers/sdd/2026-11-27-cast-loop-and-heal/progress.md`.

Deferred with reasons (not part of this plan):

- `game/tests/run_all.gd` counts only assertion failures, so a stderr `SCRIPT ERROR` can pass. Tightening it would have mixed pre-existing failures into this feature's diff.
- Sanctuary's damage reduction is unreachable in live play: `game/combat/enemy.gd:146` calls `Wizard.take_damage` directly, bypassing `Main._damage_taken`.
- The cleric still renders the wizard rig: `game/scenes/main.gd:158` calls `rig.set_model(...)` before `player` exists.
- `arcane_orbit` (emitter `"orbit"`) is absent from `CastRules.PERSISTENT`; the offer side can still hand a finalised build a dead new-ability card (`game/cards/card_deck.gd:50`, `game/cards/auto_pick.gd:27`).
- Ground effects pass no element, so an imbue never reaches them; `area_mult` and the allies-count path have no production callers yet.

## Global Constraints

- GDScript only; no .NET build. Godot `4.7.2.stable.official`.
- Kit numbers live in JSON (`game/classes/*.json`), never duplicated in scripts.
- Every test extends `TestCase` (`game/tests/test_case.gd`) and asserts with `assert_eq` / `assert_true` / `assert_almost_eq`.
- Full suite command, run from the repo root: `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`. Pass criterion is `TESTS <n> passed 0 failed`; today n = 267.
- A test that runs no assertions is a failure by design — do not write a test without an assertion.
- Profile hygiene: every test helper deletes its own `user://test_meta_*.json` before `start_run` (`if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))`), so a rerun cannot inherit a saved Regen bonus. Tasks 5–7 show the pattern; Tasks 8–10 helpers do the same.
- Main ticks in 0.10 s steps (`RunClock.MAX_STEP`), and `Ability` decrements its cooldown by at most 0.10 per call. Never assert a multi-second effect after one `tick(8.0)`; loop `tick(RunClock.MAX_STEP)`.
- Any test that asserts an exact health number must first set `main._regen = 0.0`, because every tick regenerates.
- Commit after every task, conventional-commit style, no attribution trailers.

## Review Focus

- **Heal fired with nothing to heal** — at full HP the trigger must be false (the first draft was `0 >= 0`). Pinned in Task 2 and Task 6.
- **Aura re-cast every frame** — a `cooldown: 0` row must re-arm after its duration, not cadence 0. Pinned in Task 4 and Task 9.
- **Overheal/cap** — healing must clamp to `max_health` and never resurrect at 0. Pinned in Task 6.
- **Soak ordering** — shield, `reduction` and health must consume damage in one order, and a fully absorbed hit must not change health. Pinned in Task 8.
- **Stale HUD label after a slot swap** — the ability line must follow the build, not the opener. Pinned in Task 10.

---

### Task 1: The kit row reaches `AbilityDef`

**Files:**
- Modify: `game/ability/ability_def.gd`
- Modify: `game/classes/class_kit.gd:34-43`
- Test: `game/tests/test_kit_projection.gd` (create)

**Interfaces:**
- Consumes: `ClassKit.row(class_id, ability_id)` (existing).
- Produces: `AbilityDef.base_heal: float`, `.duration: float`, `.shield: float`, `.reduction: float`, `.cleanse: Array[String]`, `.instant: bool`, and `ClassKit.definition_for(class_id, ability_id) -> AbilityDef` projecting all six. `base_1` is `0.0` when the row has no `base` key.

- [ ] **Step 1: Write the failing test**

`game/tests/test_kit_projection.gd`:

```gdscript
extends TestCase

func test_mend_carries_its_heal_and_duration_fields() -> void:
	var def := ClassKit.definition_for("cleric", "mend")
	assert_almost_eq(def.base_heal, 30.0, 0.001, "base_heal projects")
	assert_true(def.instant, "instant projects")

func test_warding_light_carries_its_shield() -> void:
	var def := ClassKit.definition_for("cleric", "warding_light")
	assert_almost_eq(def.shield, 40.0, 0.001, "shield projects")
	assert_almost_eq(def.duration, 8.0, 0.001, "duration projects")

func test_sanctuary_carries_its_reduction() -> void:
	var def := ClassKit.definition_for("cleric", "sanctuary")
	assert_almost_eq(def.reduction, 0.15, 0.001, "reduction projects")

func test_absolution_carries_its_cleanse() -> void:
	var def := ClassKit.definition_for("cleric", "absolution")
	assert_eq(def.cleanse, ["burn", "poison", "chilled"], "cleanse projects")

func test_a_row_without_base_deals_no_damage() -> void:
	var def := ClassKit.definition_for("cleric", "mend")
	assert_almost_eq(def.base_1, 0.0, 0.001, "no base key means no damage")

func test_a_weapon_only_commits_inside_its_reach() -> void:
	var def := ClassKit.definition_for("cleric", "mace")
	assert_almost_eq(def.range_m, 2.6, 0.001, "reach equals the arc radius")

func test_a_spell_keeps_the_default_range() -> void:
	var def := ClassKit.definition_for("wizard", "arcane_bolt")
	assert_almost_eq(def.range_m, 14.0, 0.001, "non-weapons keep 14 m")
```

- [ ] **Step 2: Run the suite to verify it fails**

Run: `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`
Expected: `0 failed` is absent; `test_kit_projection.gd` fails on `base_heal` (property does not exist at parse time counts as a load failure, which the harness reports as `failed to load`).

- [ ] **Step 3: Add the fields and the projection**

`game/ability/ability_def.gd` — after `area`:

```gdscript
@export var base_heal := 0.0
@export var duration := 0.0
@export var shield := 0.0
@export var reduction := 0.0
@export var cleanse: Array[String] = []
@export var instant := false
```

`game/classes/class_kit.gd` `_def_from_row`:

```gdscript
def.base_1 = float(row["base"]) if row.has("base") else 0.0
def.base_heal = float(row.get("base_heal", 0.0))
def.duration = float(row.get("duration", 0.0))
def.shield = float(row.get("shield", 0.0))
def.reduction = float(row.get("reduction", 0.0))
def.instant = bool(row.get("instant", false))
if row.has("cleanse"):
	def.cleanse.assign(row["cleanse"])
if def.emitter == "weapon":
	def.range_m = def.area
```

`Array.assign` converts the untyped JSON array into `Array[String]`; do not assign directly.

- [ ] **Step 4: Run the suite to verify it passes**

Expected: `TESTS 274 passed 0 failed`. If `test_cleric_combat` or another existing test asserted a default `base_1` of 18 for a row with no `base`, fix the test data, not the projection — a heal row must not deal 18 damage.

- [ ] **Step 5: Commit**

```bash
git add game/ability/ability_def.gd game/classes/class_kit.gd game/tests/test_kit_projection.gd
git commit -m "feat: project heal, duration, shield, reduction and cleanse into AbilityDef"
```

---

### Task 2: `CastRules` decides when to fire

**Files:**
- Create: `game/ability/cast_rules.gd`
- Test: `game/tests/test_cast_rules.gd` (create)

**Interfaces:**
- Consumes: `AbilityDef` from Task 1.
- Produces: `CastRules.PERSISTENT: Array[String]` and `static func wants(def: AbilityDef, cooldown_ready: bool, context: Dictionary) -> bool`, reading `context["enemy_in_range"]: bool`, `context["missing_hp"]: float`, `context["landing_heal"]: float`, all optional.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func _def(emitter: String, heal := 0.0) -> AbilityDef:
	var def := AbilityDef.new()
	def.emitter = emitter
	def.base_heal = heal
	return def

func _ctx(enemy := false, missing := 0.0, landing := 0.0) -> Dictionary:
	return {"enemy_in_range": enemy, "missing_hp": missing, "landing_heal": landing}

func test_a_cooling_ability_never_fires() -> void:
	assert_true(not CastRules.wants(_def("projectile"), false, _ctx(true, 100.0, 10.0)), "cooldown gates everything")

func test_a_projectile_needs_an_enemy() -> void:
	assert_true(not CastRules.wants(_def("projectile"), true, _ctx(false, 100.0, 10.0)), "no enemy, no bolt")
	assert_true(CastRules.wants(_def("projectile"), true, _ctx(true, 0.0, 0.0)), "an enemy is enough")

func test_a_heal_fires_exactly_when_it_would_land_in_full() -> void:
	var mend := _def("nova", 30.0)
	assert_true(not CastRules.wants(mend, true, _ctx(false, 14.0, 15.0)), "below the landing amount, hold")
	assert_true(CastRules.wants(mend, true, _ctx(false, 15.0, 15.0)), "exactly enough, fire")
	assert_true(CastRules.wants(mend, true, _ctx(false, 40.0, 15.0)), "more than enough, fire")

func test_a_heal_never_fires_at_full_health() -> void:
	assert_true(not CastRules.wants(_def("nova", 30.0), true, _ctx(false, 0.0, 0.0)), "0 missing is not a reason to heal")

func test_persistent_emitters_fire_on_cooldown_alone() -> void:
	for emitter in ["aura", "barrier", "placed_rune"]:
		assert_true(CastRules.wants(_def(emitter), true, _ctx(false, 0.0, 0.0)), emitter + " ignores HP and enemies")

func test_a_healing_aura_is_persistent_not_targeted() -> void:
	var hymn := _def("aura", 4.0)
	assert_true(CastRules.wants(hymn, true, _ctx(false, 0.0, 0.0)), "the aura branch wins over the heal branch")
```

- [ ] **Step 2: Run the suite to verify it fails**

Expected: `test_cast_rules.gd failed to load` (class `CastRules` does not exist).

- [ ] **Step 3: Implement**

`game/ability/cast_rules.gd`:

```gdscript
extends RefCounted
class_name CastRules

## Persistent effects live on the ground or on the body, so they fire on their
## cooldown whether or not anything is in range. Everything else needs a reason.
const PERSISTENT: Array[String] = ["aura", "barrier", "placed_rune"]

static func wants(def: AbilityDef, cooldown_ready: bool, context: Dictionary) -> bool:
	if def == null or not cooldown_ready:
		return false
	if PERSISTENT.has(def.emitter):
		return true
	if def.base_heal > 0.0:
		var missing := float(context.get("missing_hp", 0.0))
		return missing > 0.0 and missing >= float(context.get("landing_heal", 0.0))
	return bool(context.get("enemy_in_range", false))
```

- [ ] **Step 4: Run the suite to verify it passes**

Expected: `TESTS 281 passed 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/ability/cast_rules.gd game/tests/test_cast_rules.gd
git commit -m "feat: add CastRules for auto-cast triggers"
```

---

### Task 3: `HealMath` decides how much lands

**Files:**
- Create: `game/ability/heal_math.gd`
- Modify: `game/ability/healing.gd:4` (`CLEANSED` spelling)
- Test: `game/tests/test_heal_math.gd` (create), `game/tests/test_healing.gd` (adjust the `chill` expectation)

**Interfaces:**
- Consumes: `AbilityDef`, `RunModifiers.mult(kind)`.
- Produces:
  - `static func mult(class_affinity: float, level: int, mods: RunModifiers) -> float`
  - `static func landing(def: AbilityDef, heal_mult: float, missing_hp: float, zone: bool, allies: int) -> float`
  - `Healing.CLEANSED == ["burn", "poison", "chilled"]`

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func _def(heal: float) -> AbilityDef:
	var def := AbilityDef.new()
	def.base_heal = heal
	return def

func test_levels_grow_the_multiplier_on_the_damage_curve() -> void:
	var mods := RunModifiers.new()
	assert_almost_eq(HealMath.mult(1.2, 1, mods), 1.2, 0.001, "level 1 is the affinity")
	assert_almost_eq(HealMath.mult(1.2, 15, mods), 2.544, 0.001, "level 15 sits in the crossover band")

func test_a_heal_scroll_multiplies_on_top() -> void:
	var mods := RunModifiers.new()
	mods.add_entry("heal_mult", 1.5)
	assert_almost_eq(HealMath.mult(1.0, 1, mods), 1.5, 0.001, "the drafted multiplier is visible")

func test_solo_targeted_heals_land_at_half() -> void:
	assert_almost_eq(HealMath.landing(_def(30.0), 1.0, 100.0, false, 0), 15.0, 0.001, "50% alone")

func test_a_zone_heals_in_full() -> void:
	assert_almost_eq(HealMath.landing(_def(6.0), 1.0, 100.0, true, 0), 6.0, 0.001, "standing in your own ground")

func test_with_allies_present_a_targeted_heal_skips_the_caster() -> void:
	assert_almost_eq(HealMath.landing(_def(30.0), 1.0, 100.0, false, 1), 0.0, 0.001, "no self-heal in a party")

func test_a_heal_never_exceeds_the_missing_health() -> void:
	assert_almost_eq(HealMath.landing(_def(30.0), 1.0, 4.0, true, 0), 4.0, 0.001, "clamped to the gap")

func test_the_cleanse_list_uses_the_enemy_spelling() -> void:
	assert_eq(Healing.CLEANSED, ["burn", "poison", "chilled"], "chilled is what enemies apply")
```

- [ ] **Step 2: Run the suite to verify it fails**

Expected: `test_heal_math.gd failed to load`; `test_healing.gd` may also fail on the spelling — that is expected at this stage.

- [ ] **Step 3: Implement**

`game/ability/heal_math.gd`:

```gdscript
extends RefCounted
class_name HealMath

## The same 8%-per-level curve DamageModel uses for damage, applied to the heal
## multiplier instead of the base, so the player sees one heal number.
const LEVEL_GROWTH := 0.08

static func mult(class_affinity: float, level: int, mods: RunModifiers) -> float:
	var level_term := 1.0 + LEVEL_GROWTH * float(maxi(level, 1) - 1)
	var drafted := mods.mult("heal_mult") if mods != null else 1.0
	return class_affinity * level_term * drafted

static func landing(def: AbilityDef, heal_mult: float, missing_hp: float, zone: bool, allies: int) -> float:
	var factor := 1.0
	if not zone:
		factor = 0.5 if allies == 0 else 0.0
	return clampf(def.base_heal * heal_mult * factor, 0.0, maxf(0.0, missing_hp))
```

Change `game/ability/healing.gd:4` to `const CLEANSED := ["burn", "poison", "chilled"]`, update any `"chill"` assertion in `game/tests/test_healing.gd`, and change `cleric.json`'s Absolution `cleanse` to `["burn", "poison", "chilled"]` (the JSON change belongs to Task 6 in spirit but keeps this task's test honest).

- [ ] **Step 4: Run the suite to verify it passes**

Expected: `TESTS 288 passed 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/ability/heal_math.gd game/ability/healing.gd game/tests/test_heal_math.gd game/tests/test_healing.gd game/classes/cleric.json
git commit -m "feat: add HealMath for level-scaled, solo-aware healing"
```

---

### Task 4: `Ability` casts from a context

**Files:**
- Modify: `game/ability/ability.gd:22-41` (`tick`)
- Test: `game/tests/test_ability_context.gd` (create)

**Interfaces:**
- Consumes: `CastRules.wants` (Task 2).
- Produces: `Ability.tick(delta: float, enemies: Array, context: Dictionary = {}) -> void`; a self-cast emits `cast_fired(origin, origin, 0.0)` with no enemies present; `_cooldown` after a persistent cast is at least `definition.duration`.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func _ability(emitter: String, cadence: float, duration := 0.0) -> Ability:
	var def := AbilityDef.new()
	def.emitter = emitter
	def.cadence = cadence
	def.duration = duration
	def.base_1 = 10.0
	var ability := Ability.new()
	ability.definition = def
	return ability

func test_an_empty_context_keeps_the_old_behaviour() -> void:
	var ability := _ability("projectile", 1.0)
	ability.tick(0.1, [])
	assert_eq(ability.casts, 0, "no enemy, no cast")

func test_a_heal_casts_with_no_enemy_present() -> void:
	var ability := _ability("nova", 8.0)
	ability.definition.base_heal = 30.0
	var fired := []
	ability.cast_fired.connect(func(o, t, d): fired.append([o, t, d]))
	ability.tick(0.1, [], {"missing_hp": 40.0, "landing_heal": 15.0})
	assert_eq(ability.casts, 1, "the heal fired")
	assert_eq(fired.size(), 1, "and emitted")
	assert_almost_eq(fired[0][2], 0.0, 0.001, "a heal carries no damage payload")

func test_a_heal_holds_while_the_gap_is_too_small() -> void:
	var ability := _ability("nova", 8.0)
	ability.definition.base_heal = 30.0
	ability.tick(0.1, [], {"missing_hp": 5.0, "landing_heal": 15.0})
	assert_eq(ability.casts, 0, "not yet")

func test_a_barrier_casts_without_an_enemy() -> void:
	var ability := _ability("barrier", 16.0, 8.0)
	ability.tick(0.1, [])
	assert_eq(ability.casts, 1, "barriers are self-cast")

func test_a_zero_cooldown_aura_rearms_after_its_duration() -> void:
	var ability := _ability("aura", 0.0, 8.0)
	ability.tick(0.1, [])
	assert_eq(ability.casts, 1, "first pulse")
	ability.tick(0.1, [])
	assert_eq(ability.casts, 1, "does not re-fire every frame")
	for i in 80:
		ability.tick(0.1, [])
	assert_eq(ability.casts, 2, "re-arms when the aura would have expired")
```

- [ ] **Step 2: Run the suite to verify it fails**

Expected: `test_ability_context.gd` failures on `casts` (the current `tick` returns early without enemies).

- [ ] **Step 3: Implement**

Replace the body of `Ability.tick` up to the emit. Keep the damage math for casts that aim at an enemy; a self-cast sets `last_damage = 0.0` and `last_target = origin`.

```gdscript
func tick(delta: float, enemies: Array, context: Dictionary = {}) -> void:
	_cooldown = maxf(0.0, _cooldown - minf(delta, 0.10))
	if _cooldown > 0.0:
		return
	var target := _nearest(enemies)
	var probe := {
		"enemy_in_range": target != null,
		"missing_hp": float(context.get("missing_hp", 0.0)),
		"landing_heal": float(context.get("landing_heal", 0.0)),
	}
	if not CastRules.wants(definition, true, probe):
		return
	var step := cadence(definition.cadence)
	_cooldown = maxf(step, definition.duration) if definition.cadence <= 0.0 else step
	casts += 1
	if target == null:
		# A persistent effect or a heal: it happens where the caster stands.
		last_target = origin
		last_damage = 0.0
		cast_fired.emit(origin, origin, 0.0)
		return
	# ... the existing damage, crit and aim block, unchanged ...
```

- [ ] **Step 4: Run the suite to verify it passes**

Expected: `TESTS 293 passed 0 failed`. Existing `test_ability.gd` and `test_melee_arc.gd` must stay green; they call `tick(delta, enemies)`.

- [ ] **Step 5: Commit**

```bash
git add game/ability/ability.gd game/tests/test_ability_context.gd
git commit -m "feat: let abilities cast from a context instead of requiring an enemy"
```

---

### Task 5: `Main` holds one ability per slot

**Files:**
- Modify: `game/scenes/main.gd` (fields `abilities`, `class_id`; `start_run`; `_sync_build_stats`; `resolve_cast`; new `_sync_abilities`, `_on_ability_cast`, `_ability_line`)
- Test: `game/tests/test_cast_slots.gd` (create)

**Interfaces:**
- Consumes: `ClassKit.definition_for`, `ClassKit.row`, `CastRules`.
- Produces: `Main.abilities: Array[Ability]`; `Main.ability` aliasing `abilities[0]`; `Main._sync_abilities() -> void`; `Main.resolve_cast(origin: Vector3, target: Vector3, damage: float, index := 0) -> void`; `Main._ability_line() -> String`; each `Ability.slot` set to its index.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func _main(class_id := "cleric") -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_cast_slots.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run(class_id)
	return main

func test_the_opener_is_the_only_ability_at_run_start() -> void:
	var main := _main()
	assert_eq(main.abilities.size(), 1, "one equipped ability")
	assert_eq(main.abilities[0].definition.id, "mace", "the mace")
	main.free()

func test_a_second_ability_gets_its_own_instance_and_casts() -> void:
	var main := _main()
	main.build.add_ability("mend")
	main._sync_abilities()
	assert_eq(main.abilities.size(), 2, "two instances")
	main._regen = 0.0
	main.player.health = 40.0
	main.abilities[1].origin = main.player.position
	for i in 60:
		main.tick(0.1)
	assert_true(main.player.health > 40.0, "Mend healed at some point")
	main.free()

func test_every_ability_receives_the_build_damage_stats() -> void:
	var main := _main()
	main.build.add_ability("zeal")
	main.build.stats["Damage"] = 50.0
	main._sync_build_stats()
	for ability in main.abilities:
		assert_almost_eq(ability.damage_bonus, 0.5, 0.001, "the card reaches every slot")
	main.free()

func test_resyncing_does_not_duplicate_connections() -> void:
	var main := _main()
	main._sync_abilities()
	main._sync_abilities()
	for ability in main.abilities:
		assert_eq(ability.cast_fired.get_connections().size(), 1, "one listener per instance")
	main.free()

func test_replacing_the_opener_rebuilds_the_definition() -> void:
	var main := _main()
	main.build.abilities[0]["ability_id"] = "mend"
	main._sync_abilities()
	assert_eq(main.abilities[0].definition.id, "mend", "slot 0 follows the build")
	main.free()

func test_the_ability_line_follows_the_build() -> void:
	var main := _main()
	main.build.add_ability("mend")
	main.build.abilities[0]["level"] = 3
	main._sync_abilities()
	assert_eq(main._ability_line(), "Mace 3 · Mend 1", "names and levels come from the kit")
	main.free()
```

- [ ] **Step 2: Run the suite to verify it fails**

Expected: `test_cast_slots.gd` fails with `Invalid access to property 'abilities'` on `Main` (or a load failure if typed as `Array[Ability]` before the field exists).

- [ ] **Step 3: Implement**

- Add `var class_id := "wizard"` and `var abilities: Array[Ability] = []`; keep `var ability: Ability = null` as the alias.
- `start_run`: record `class_id = class_id_arg` (rename the parameter to `hero_id` or store before reassigning), drop the single `Ability.new()` block, call `_sync_abilities()` after `_sync_build_stats()`.
- `_sync_abilities()`: for each `build.abilities` entry, reuse the existing instance when `definition.id` matches, otherwise `queue_free()` and create one; set `definition`, `level`, `slot`, `origin`, connect `cast_fired` to `_on_ability_cast` once (guard with `get_connections().is_empty()`), then set `ability = abilities[0]` and `kit_row = ClassKit.row(class_id, abilities[0].definition.id)` — the kit_row seam must follow slot 0, or a swapped-in Mend resolves as a weapon.
- `_on_ability_cast(origin, target, damage, who: Ability)` → `resolve_cast(origin, target, damage, maxi(abilities.find(who), 0))`.
- `resolve_cast(...)` keeps `kit_row` as the slot-0 override when a test sets it; otherwise reads `ClassKit.row(class_id, abilities[index].definition.id)`.
- `_sync_build_stats()`: wrap the six assignments in `for a in abilities:`.
- `tick`: replace the single `ability.*` block with a loop that sets level/origin/modifiers and calls `tick(delta, spawner.get_children(), {"missing_hp": player.max_health - player.health, "landing_heal": HealMath.landing(...)})` — the landing value is wired for real in Task 6; until then pass `0.0`.
- `_ability_line()`: `" · ".join(...)` of `"%s %d" % [def.display_name, level]`.

- [ ] **Step 4: Run the suite to verify it passes**

Expected: `TESTS 299 passed 0 failed`. The existing `test_run_wiring.gd` `kit_row` tests must stay green.

- [ ] **Step 5: Commit**

```bash
git add game/scenes/main.gd game/tests/test_cast_slots.gd
git commit -m "feat: tick one ability per build slot"
```

---

### Task 6: Healing lands — Mend, Absolution, solo 50%, zone

**Files:**
- Modify: `game/scenes/main.gd` (`resolve_cast` nova branch, `_heal_self`, tick context), `game/classes/cleric.json` (Absolution `base`)
- Test: `game/tests/test_heal_solo.gd` (create)

**Interfaces:**
- Consumes: `HealMath.mult`, `HealMath.landing`, `Healing.cleanses`, `Wizard.heal` (Task 7 adds `heal`; this task may use `player.health = minf(...)` until Task 7 lands — prefer adding `Wizard.heal` here, since this task needs it).
- Produces: `Main.heal_mult() -> float`; `Main._nova(ability: Ability, damage: float) -> void`; `Main._in_own_zone() -> bool` (false until Task 9 fills it).

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func _cleric_with(ability_id: String) -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_heal_solo.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	main.build.abilities[0]["ability_id"] = ability_id
	main._sync_abilities()
	return main

func test_mend_heals_the_solo_cleric_at_half() -> void:
	var main := _cleric_with("mend")
	main.player.health = 50.0
	main.resolve_cast(main.player.position, main.player.position, 0.0)
	assert_almost_eq(main.player.health, 68.0, 0.5, "30 base x 1.2 affinity x 0.5 solo")
	main.free()

func test_mend_does_not_overheal() -> void:
	var main := _cleric_with("mend")
	main.player.health = main.player.max_health - 2.0
	main.resolve_cast(main.player.position, main.player.position, 0.0)
	assert_almost_eq(main.player.health, main.player.max_health, 0.001, "capped at max")
	main.free()

func test_a_heal_scroll_raises_the_amount() -> void:
	var main := _cleric_with("mend")
	main.mods.add_entry("heal_mult", 2.0)
	main.player.health = 50.0
	main.resolve_cast(main.player.position, main.player.position, 0.0)
	assert_almost_eq(main.player.health, 86.0, 0.5, "double the heal")
	main.free()

func test_the_heal_multiplier_grows_with_the_ability_level() -> void:
	var main := _cleric_with("mend")
	main.build.abilities[0]["level"] = 15
	assert_almost_eq(main.heal_mult(), 2.544, 0.001, "affinity x level curve")
	main.free()

func test_absolution_cleanses_an_injected_status() -> void:
	var main := _cleric_with("absolution")
	main.player.apply_status("burn")
	main.resolve_cast(main.player.position, main.player.position, 0.0)
	assert_true(main.player.statuses.is_empty(), "the burn is gone")
	main.free()

func test_nova_damages_enemies_inside_its_radius() -> void:
	var main := _cleric_with("absolution")
	var foe := Enemy.new()
	foe.position = Vector3(2.0, 0.0, 0.0)
	main.spawner.add_child(foe)
	var before := foe.health
	main.resolve_cast(Vector3.ZERO, Vector3.ZERO, 50.0)
	assert_true(foe.health < before, "the burst lands")
	main.free()
```

- [ ] **Step 2: Run the suite to verify it fails**

Expected: failures on health numbers — today `mend` resolves through `cast_at`, spawning a projectile.

- [ ] **Step 3: Implement**

- Add `Wizard.heal(amount)`, `Wizard.apply_status(id)`, `Wizard.statuses`.
- `heal_mult()` returns `HealMath.mult(_class_heal_affinity, build.ability_level, effective_mods())`; read `_class_heal_affinity` from the class row's `heal_upgrade_mult` innate (default 1.0). Load it in `start_run` from `classes.json`.
- `resolve_cast` gains `"nova"`: `_nova(abilities[index])`.
- `_nova(ability, damage)`: `MeleeArc.hits(origin, Vector3.RIGHT, ability.area(), 360.0, enemies)` → `CombatWiring.resolve_hit(foe, damage, "", "hit")` for each; then if `def.base_heal > 0.0`, `player.heal(HealMath.landing(def, heal_mult(), max_health - health, _in_own_zone(), 0))`; then if `not def.cleanse.is_empty()`, `player.statuses.assign(Healing.cleanses(player.statuses))`. `damage` is the value `cast_fired` carried; a direct test call must pass a positive number (hence 50.0 in the nova test).
- `cleric.json`: give Absolution `"base": 30.0` and `"base_heal": 0.0` is implied absent.
- `tick`': pass the real `landing_heal`: `HealMath.landing(def, heal_mult(), missing, _in_own_zone(), 0)`.

- [ ] **Step 4: Run the suite to verify it passes**

Expected: `TESTS 305 passed 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/scenes/main.gd game/player/wizard.gd game/classes/cleric.json game/tests/test_heal_solo.gd
git commit -m "feat: make Mend heal and Absolution cleanse"
```

---

### Task 7: Regen, shield and damage soak on the player

**Files:**
- Modify: `game/player/wizard.gd` (`take_damage`, `heal`, `shield`)
- Modify: `game/scenes/main.gd` (`_regen`, `_shield_time`, tick)
- Test: `game/tests/test_regen.gd` (create)

**Interfaces:**
- Produces: `Wizard.shield: float`; `Wizard.take_damage(amount)` soaks shield first; `Wizard.heal(amount)` clamps; `Main._regen: float`; shield decays to 0 when `Main._shield_time` expires.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func _cleric() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_regen.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	return main

func _run_for(main: Main, seconds: float) -> void:
	for i in int(round(seconds / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)

func test_the_cleric_regenerates_at_the_class_rate() -> void:
	var main := _cleric()
	main.player.health = 50.0
	_run_for(main, 1.0)
	assert_almost_eq(main.player.health, 50.3, 0.001, "regen 0.3 per second")
	main.free()

func test_the_wizard_does_not_regenerate() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_regen_wizard.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("wizard")
	main.player.health = 50.0
	_run_for(main, 1.0)
	assert_almost_eq(main.player.health, 50.0, 0.001, "wizard regen is zero")
	main.free()

func test_regen_stops_at_the_cap() -> void:
	var main := _cleric()
	_run_for(main, 10.0)
	assert_almost_eq(main.player.health, main.player.max_health, 0.001, "no overheal from regen")
	main.free()

func test_regen_pauses_with_the_card_screen() -> void:
	var main := _cleric()
	main.player.health = 50.0
	main.clock.pause()
	_run_for(main, 1.0)
	assert_almost_eq(main.player.health, 50.0, 0.001, "paused means paused")
	main.free()

func test_shield_soaks_before_health() -> void:
	var main := _cleric()
	main.player.health = 100.0
	main.player.shield = 40.0
	main.player.take_damage(30.0)
	assert_almost_eq(main.player.health, 100.0, 0.001, "the shield took it")
	assert_almost_eq(main.player.shield, 10.0, 0.001, "and was spent")
	main.free()

func test_damage_past_the_shield_reaches_health() -> void:
	var main := _cleric()
	main.player.health = 100.0
	main.player.shield = 10.0
	main.player.take_damage(25.0)
	assert_almost_eq(main.player.health, 85.0, 0.001, "the overflow lands")
	assert_almost_eq(main.player.shield, 0.0, 0.001, "the shield is gone")
	main.free()
```

- [ ] **Step 2: Run the suite to verify it fails**

Expected: `test_regen.gd` fails — health does not change, `shield` is not a property.

- [ ] **Step 3: Implement**

- `Wizard`: `var shield := 0.0`; `take_damage` takes `var soak := minf(shield, amount)` first; `func heal(amount: float) -> void: health = clampf(health + amount, 0.0, max_health)`; do not emit `defeated` from a heal.
- `Main.start_run`: `_regen = float(row.get("regen", 0.0)) + meta.bonus("Regen")` (computed after `meta.load_from`).
- `Main.tick`: after `player.move(...)`, `player.heal(_regen * minf(delta, RunClock.MAX_STEP))`; then if `_shield_time > 0.0`: `_shield_time -= delta`, and at 0 `player.shield = 0.0`.
- `Main` gains `var _regen := 0.0` and `var _shield_time := 0.0`.

- [ ] **Step 4: Run the suite to verify it passes**

Expected: `TESTS 311 passed 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/player/wizard.gd game/scenes/main.gd game/tests/test_regen.gd
git commit -m "feat: give the player shield soak and class regen"
```

---

### Task 8: Warding Light and Sanctuary

**Files:**
- Modify: `game/scenes/main.gd` (barrier + reduction branches, `_damage_multiplier` hook on the player hit path)
- Test: `game/tests/test_barrier.gd` (create)

**Interfaces:**
- Consumes: `AbilityDef.shield`, `.duration`, `.reduction`.
- Produces: `Main._cast_barrier(def: AbilityDef) -> void`; `Main._reduction() -> float`; `Main._damage_taken(amount: float) -> void` used by the tick test; `Main.reduction_live: bool`.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func _cleric() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_barrier.json"
	main.start_run("cleric")
	return main

func test_warding_light_grants_a_shield_that_expires() -> void:
	var main := _cleric()
	main._cast_barrier(ClassKit.definition_for("cleric", "warding_light"))
	assert_almost_eq(main.player.shield, 40.0, 0.001, "the shield is up")
	main.tick(8.1)
	assert_almost_eq(main.player.shield, 0.0, 0.001, "and gone")
	main.free()

func test_a_second_barrier_refreshes_without_stacking() -> void:
	var main := _cleric()
	main._cast_barrier(ClassKit.definition_for("cleric", "warding_light"))
	main.player.take_damage(30.0)
	main._cast_barrier(ClassKit.definition_for("cleric", "warding_light"))
	assert_almost_eq(main.player.shield, 40.0, 0.001, "back to full, never 50")
	main.free()

func test_sanctuary_reduces_damage_only_while_inside() -> void:
	var main := _cleric()
	main._apply_aura(ClassKit.definition_for("cleric", "sanctuary"), main.player.position)
	main.player.shield = 0.0
	main.player.health = 100.0
	main._damage_taken(20.0)
	assert_almost_eq(main.player.health, 83.0, 0.05, "20 x 0.85 lands inside")
	main.player.position = main.player.position + Vector3(20.0, 0.0, 0.0)
	main._damage_taken(20.0)
	assert_almost_eq(main.player.health, 63.0, 0.05, "full damage outside")
	main.free()
```

- [ ] **Step 2: Run the suite to verify it fails**

Expected: `test_barrier.gd` fails — `_cast_barrier` and `_apply_aura` do not exist.

- [ ] **Step 3: Implement**

- `_cast_barrier(def)`: `player.shield = maxf(player.shield, def.shield)`; `_shield_time = def.duration`.
- `_reduction()`: sum `reduction` of live auras whose radius contains the player, clamped to 0.5.
- `_damage_taken(amount)`: `player.take_damage(amount * (1.0 - _reduction()))`. This is the seam enemy attacks will call once co-op lands; the tests call it directly. Do **not** rewire `Enemy._pursue` in this slice.
- `_apply_aura(def, at)` is introduced here in minimal form (a record in `auras` keyed by `def.id` with `radius`, `time_left`, `reduction`); Task 9 completes pulsing and healing.

- [ ] **Step 4: Run the suite to verify it passes**

Expected: `TESTS 314 passed 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/scenes/main.gd game/tests/test_barrier.gd
git commit -m "feat: add Warding Light shield and Sanctuary damage reduction"
```

---

### Task 9: Hymn of Renewal, Sanctuary pulses and Consecration

**Files:**
- Create: `game/ability/placed_rune.gd`
- Modify: `game/scenes/main.gd` (`auras` tick, rune owner, `_in_own_zone`)
- Test: `game/tests/test_auras.gd`, `game/tests/test_rune_wiring.gd` (create both)

**Interfaces:**
- Consumes: `Aura`, `HealMath`, `CastRules`.
- Produces: `PlacedRune` (`extends Node3D`, `setup(radius: float, duration: float, damage: float, heal: float)`, `tick(delta: float, enemies: Array, owner: Node3D) -> Dictionary` returning `{"damaged": Array, "healed": float}`); `Main._place_rune(def: AbilityDef, at: Vector3, damage := 0.0) -> void`; `Main._in_own_zone() -> bool` true while the player stands inside a live aura or rune.

- [ ] **Step 1: Write the failing test**

`test_auras.gd`:

```gdscript
extends TestCase

func _cleric() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_auras.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	main._regen = 0.0
	return main

func test_hymn_heals_the_owner_in_full_each_pulse() -> void:
	var main := _cleric()
	main.player.health = 50.0
	main._apply_aura(ClassKit.definition_for("cleric", "hymn_of_renewal"), main.player.position)
	main.tick(1.1)
	assert_true(main.player.health > 50.0, "the pulse healed")
	assert_almost_eq(main.player.health, 50.0 + 4.0 * main.heal_mult(), 0.01, "zone heals are full")
	main.free()

func test_hymn_does_not_heal_outside_its_radius() -> void:
	var main := _cleric()
	main.player.health = 50.0
	main._apply_aura(ClassKit.definition_for("cleric", "hymn_of_renewal"), Vector3(30.0, 0.0, 0.0))
	main.tick(1.1)
	assert_almost_eq(main.player.health, 50.0, 0.001, "standing outside is not standing in")
	main.free()

func test_a_recast_refreshes_and_does_not_stack() -> void:
	var main := _cleric()
	main._apply_aura(ClassKit.definition_for("cleric", "hymn_of_renewal"), main.player.position)
	main._apply_aura(ClassKit.definition_for("cleric", "hymn_of_renewal"), main.player.position)
	assert_eq(main.auras.size(), 1, "one record per id")
	main.free()

func test_an_aura_expires() -> void:
	var main := _cleric()
	main._apply_aura(ClassKit.definition_for("cleric", "hymn_of_renewal"), main.player.position)
	main.tick(8.1)
	assert_eq(main.auras.size(), 0, "the hymn ends")
	main.free()

func test_the_zone_answer_matches_the_aura_state() -> void:
	var main := _cleric()
	assert_true(not main._in_own_zone(), "nothing up yet")
	main._apply_aura(ClassKit.definition_for("cleric", "sanctuary"), main.player.position)
	assert_true(main._in_own_zone(), "standing in sanctuary")
	main.free()
```

`test_rune_wiring.gd`:

```gdscript
extends TestCase

func test_consecration_damages_inside_and_heals_the_owner() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_rune.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	main._regen = 0.0
	var foe := Enemy.new()
	foe.position = Vector3(1.0, 0.0, 0.0)
	main.spawner.add_child(foe)
	main.player.health = 60.0
	main.player.position = Vector3.ZERO
	main._place_rune(ClassKit.definition_for("cleric", "consecration"), Vector3.ZERO, 50.0)
	var before := foe.health
	main.tick(1.1)
	assert_true(foe.health < before, "the rune burned the enemy")
	assert_true(main.player.health > 60.0, "and healed the owner")
	main.free()

func test_a_rune_expires() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_rune.json"
	main.start_run("cleric")
	main._place_rune(ClassKit.definition_for("cleric", "consecration"), Vector3.ZERO)
	main.tick(8.1)
	assert_eq(main.runes.size(), 0, "and goes away")
	main.free()
```

- [ ] **Step 2: Run the suite to verify it fails**

Expected: both files fail — `auras`, `runes`, `_apply_aura`, `_place_rune`, `_in_own_zone` incomplete or missing.

- [ ] **Step 3: Implement**

- `Main.auras: Dictionary` (id → `{radius, time_left, interval, heal, reduction, center}`); tick each: `time_left -= delta`, erase at 0, and on `Aura.tick` pulse heal the player in full (`HealMath.landing(def, heal_mult(), missing, true, 0)`) when inside. `_in_own_zone()` returns true when the player is inside any live aura or rune.
- `resolve_cast` gains `"aura"` → `_apply_aura` (center = origin) and `"barrier"` → `_cast_barrier`; `"placed_rune"` → `_place_rune(def, origin)`.
- `PlacedRune`: a `Node3D` with an `Aura`, a `duration`, `damage`, `heal`; `tick` returns what it hit. `Main` keeps `var runes: Array[PlacedRune]`, ticks them, applies damage through `CombatWiring.resolve_hit` and heals the owner in full when inside.
- `heal_mult()` and `_nova` now pass `_in_own_zone()` for real.

- [ ] **Step 4: Run the suite to verify it passes**

Expected: `TESTS 321 passed 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/ability/placed_rune.gd game/scenes/main.gd game/tests/test_auras.gd game/tests/test_rune_wiring.gd
git commit -m "feat: add Hymn, Sanctuary and Consecration"
```

---

### Task 10: HUD, visuals and the full sweep

**Files:**
- Modify: `game/ui/hud.gd:40` (ability line), `game/scenes/main.gd` (`_sync_abilities` pushes the line)
- Modify: `game/visuals/actor_visual.gd` (aura dome, rune ring, barrier tint — reuse existing primitives)
- Test: `game/tests/test_hud_ability_line.gd` (create)

**Interfaces:**
- Consumes: `Main._ability_line()` (Task 5).
- Produces: `Hud.ability_text: String`; HUD renders it verbatim when non-empty.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func test_the_hud_shows_the_whole_equipped_list() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_hud_line.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	main.build.add_ability("mend")
	main.build.abilities[1]["level"] = 2
	main._sync_abilities()
	assert_eq(main.hud.ability_text, "Mace 1 · Mend 2", "the label follows the build")
	main.free()
```

- [ ] **Step 2: Run the suite to verify it fails**

Expected: `ability_text` is empty (the HUD still prints "Arcane Bolt").

- [ ] **Step 3: Implement**

- `Hud`: `var ability_text := ""`; `_process` uses `ability_label.text = ability_text if ability_text != "" else "Arcane Bolt %d%s" % [...]`.
- `Main._sync_abilities()`: when `is_instance_valid(hud)`, `hud.ability_text = _ability_line()`.
- Visuals: aura dome follows the player and fades with `time_left`; rune ring sits at the cast position; barrier tints the shell. Keep each a few primitives; no new shaders.

- [ ] **Step 4: Run the suite to verify it passes**

Run the full suite, then the seeded probe by hand:
`D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_probe.gd`
Expected: `TESTS 322 passed 0 failed`; the probe prints a run summary with no errors, and a cleric run shows health rising when hurt and the aura healing inside.

- [ ] **Step 5: Commit**

```bash
git add game/ui/hud.gd game/visuals/actor_visual.gd game/scenes/main.gd game/tests/test_hud_ability_line.gd
git commit -m "feat: show the equipped abilities and give the cleric's effects a body"
```

---

## Self-Review

**Spec coverage:** §1 → Task 1; §2 → Task 5; §3 → Tasks 2 and 4; §4 → Task 3; §5 emitters → Tasks 6, 8, 9; §6 → Task 7; §7 → Task 6; §8 → Task 10; §9 data → Tasks 3 and 6; §10 tests → distributed across every task. Party targeting and the missing tenth ability are non-goals, correctly absent.

**Type consistency:** `HealMath.landing(def, mult, missing, zone, allies)` is used identically in Tasks 3, 5, 6, 8 and 9. `resolve_cast(origin, target, damage, index := 0)` is called by tests in Task 5 and by the signal bridge. `_apply_aura(def, at)` is introduced in Task 8 and completed in Task 9 — the Task 8 test only asserts the reduction record, which that task's version provides.

**Proportion:** the plan is roughly the length of the spec; code blocks are test code and signatures, not bodies, except where precedence and clamping are not derivable from the tests.
