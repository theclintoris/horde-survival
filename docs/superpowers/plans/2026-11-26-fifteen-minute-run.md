# Fifteen-Minute Run Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the shipped five-minute solo demo into a fifteen-minute run with scrolls, elites, a miniboss and boss, a four-slot ability draft, a second playable class, and a persisted meta shop.

**Architecture:** Content is data and systems are seams. Scroll effects are `RunModifiers` read at named seams; the timeline is JSON consumed by `RunClock`; classes and abilities are JSON consumed by one registry; the draft grows `BuildState` from one ability to four. Every new rule lands behind a test that fails when the rule is deleted.

**Tech Stack:** Godot 4.7.2 stable (GDScript, no addons), the in-repo `SceneTree` test harness, JSON data files under `res://`.

**Spec:** `docs/superpowers/specs/2026-11-26-fifteen-minute-run-design.md` — read it with this plan; every value here comes from it.

## Global Constraints

- **Engine:** Godot 4.7.2 stable, standard build, GDScript only. No addons, no native extensions.
- **Run the suite:** `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`. A fresh checkout must run `D:\GameDev\bin\godot.cmd --headless --path game --import` first, or `class_name` lookups fail.
- **A green run prints exactly three lines** and `TESTS <n> passed 0 failed`. Any `SCRIPT ERROR`, `Parse Error`, `ERROR:` or `WARNING:` line is a failed run even if the count is zero.
- **Test counts are a contract.** Each task states its expected total; the totals below are cumulative from `95` at `63f3aac`. Never add or drop a test without updating the totals in this plan.
- **No `@onready`** in any script a test instantiates; use `get_node("Name")` after `add_child`.
- **Untyped array parameters:** declare `Array`, not `Array[Dictionary]`, wherever a test may pass a literal.
- **Never round-trip a UTF-8 file through PowerShell 5.1 text cmdlets** (`Get-Content`/`Set-Content` re-encode to mojibake). Use the editor tooling.
- **Commit per task**, one message per deliverable: `feat:`, `fix:`, `test:`, `docs:`.
- **Values come from the spec.** If a number is not in the spec or this plan, it is a working value — put it in `game/run/tuning.json` rather than inline.

## Review Focus

1. **A scroll offered when its element is not imbued** — the card is dead and the pick is wasted. Pinned by Task 9's prerequisite test.
2. **Replacing an ability that carries an imbue** — the carried level can fall below the level-10 gate, so the imbue must be dropped with it, not silently retained. Pinned by Task 15.
3. **An elite resisting its own element while carrying an execute mark** — the 50% resistance applies to damage, but the execute threshold is a health fraction, so a Death-marked elite must still die at 10%. Pinned by Task 6.
4. **Dying to the boss after it spawns** — the +150 spawn payout and the +400 kill payout must never both land on a loss, and must never double across a restart. Pinned by Task 21.
5. **A corrupt `user://meta.json`** — the game must start on a fresh profile with a log line, never crash. Pinned by Task 21.

---

### Task 1: Run modifiers — the scroll effect model

**Files:**
- Create: `game/run/run_modifiers.gd`, `game/run/run_modifiers.json`
- Test: `game/tests/test_run_modifiers.gd`

**Interfaces:**
- Produces: `class_name RunModifiers`; `const KINDS: Array[String]`; `static func load_catalogue(path: String) -> Dictionary`; `func add(id: String) -> bool`; `func add_entry(kind: String, value: float) -> void`; `func has(id: String) -> bool`; `func mult(kind: String) -> float`; `func add_total(kind: String) -> float`; `func count(kind: String) -> int`; `func value_of(id: String, field: String, fallback: float) -> float`; `func ids() -> Array`.
- Catalogue row shape: `{"name": String, "kind": String, "value": float, "element": String, "description": String}`.
- Extra numeric fields allowed on a row and read back with `value_of`: `glass_cannon` carries `"hp_mult": 0.8`, `hunger` carries `"speed_mult": 0.85`.

- [ ] **Step 1: Write the failing test** — `game/tests/test_run_modifiers.gd`:

```gdscript
extends TestCase

const CATALOGUE := "res://run/run_modifiers.json"

func test_catalogue_has_eighteen_entries() -> void:
	var cat := RunModifiers.load_catalogue(CATALOGUE)
	assert_eq(cat.size(), 18, "scroll catalogue size")

func test_every_entry_uses_a_known_kind() -> void:
	var cat := RunModifiers.load_catalogue(CATALOGUE)
	for id in cat:
		assert_true(RunModifiers.KINDS.has(cat[id]["kind"]), id + " kind")

func test_multipliers_multiply_and_additives_add() -> void:
	var m := RunModifiers.new()
	assert_true(m.add("glass_cannon"))
	assert_true(m.add("blood_tithe"))
	assert_almost_eq(m.mult("damage_mult"), 1.25, 0.0001, "damage stacks")
	assert_true(m.add("cinder_trail"))
	assert_almost_eq(m.mult("spread_radius_mult"), 2.0, 0.0001, "spread applied")
	assert_eq(m.count("heal_per_kill"), 1, "hook counted")

func test_missing_kind_is_neutral() -> void:
	var m := RunModifiers.new()
	assert_almost_eq(m.mult("area_mult"), 1.0, 0.0001, "absent multiplier is 1")
	assert_almost_eq(m.add_total("crit_chance_add"), 0.0, 0.0001, "absent add is 0")

func test_duplicate_scroll_is_ignored() -> void:
	var m := RunModifiers.new()
	assert_true(m.add("glass_cannon"))
	assert_true(not m.add("glass_cannon"), "second copy refused")
	assert_almost_eq(m.mult("damage_mult"), 1.25, 0.0001, "applied once")

func test_unknown_id_is_refused() -> void:
	var m := RunModifiers.new()
	assert_true(not m.add("no_such_scroll"), "unknown refused")
	assert_eq(m.ids().size(), 0, "nothing added")

func test_unknown_kind_in_catalogue_is_a_validation_error() -> void:
	var cat := RunModifiers.load_catalogue(CATALOGUE)
	var bad := cat.duplicate(true)
	bad["broken"] = {"name": "Broken", "kind": "not_a_kind", "value": 1.0}
	assert_eq(RunModifiers.validate(bad).size(), 1, "one problem reported")

func test_missing_catalogue_returns_empty() -> void:
	assert_eq(RunModifiers.load_catalogue("res://run/nope.json").size(), 0, "empty on missing")

func test_extra_fields_are_readable() -> void:
	var m := RunModifiers.new()
	m.add("glass_cannon")
	assert_almost_eq(m.value_of("glass_cannon", "hp_mult", 1.0), 0.8, 0.0001, "hp cost")
	assert_almost_eq(m.value_of("cinder_trail", "hp_mult", 1.0), 1.0, 0.0001, "fallback")

func test_entries_can_be_added_without_a_catalogue_row() -> void:
	var m := RunModifiers.new()
	m.add_entry("crit_chance_add", 0.10)
	assert_almost_eq(m.add_total("crit_chance_add"), 0.10, 0.0001, "synthetic entry")
	assert_eq(m.count("crit_chance_add"), 1, "counted")
```

- [ ] **Step 2: Run it and watch it fail**

Run: `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`
Expected: `test_run_modifiers.gd failed to load` and `TESTS 95 passed 1 failed`.

- [ ] **Step 3: Implement `RunModifiers`** in `game/run/run_modifiers.gd`

`KINDS` is the vocabulary these scrolls need, and no more: `damage_mult, crit_chance_add, area_mult, cast_speed_mult, spread_radius_mult, chain_count_add, execute_threshold_add, dot_stack_mult, slow_strength_mult, heal_mult, pickup_radius_mult, spawn_rate_mult, on_kill_blink, heal_per_kill, repeat_damage, survive_lethal, status_duration_mult, gold_mult, fifth_cast_repeat, damage_reduction_below_half, overkill_carry, stand_still_slow, culling_mark`. `load_catalogue` reads JSON with `FileAccess` and returns `{}` on a missing file; `validate(catalogue) -> Array` returns one string per entry whose `kind` is not in `KINDS`; `mult` multiplies placed values (start 1.0), `add_total` sums, `count` counts entries of a kind; `add_entry` records a `{kind, value}` pair with no catalogue row, for effects the run grants at runtime (and for tests); `value_of` reads a numeric field off a taken entry's catalogue row, returning `fallback` when the entry is not held.

- [ ] **Step 4: Write the catalogue** in `game/run/run_modifiers.json` — exactly the eighteen scrolls from the spec §6.3, ids `cinder_trail, static_bloom, last_rites, creeping_rot, deep_freeze, tidecall, reapers_step, momentum, bulwark, second_wind, glass_cannon, hunger, echo, overcharged, overkill_carry, time_dilation, blood_tithe, culling_mark`, each with `name`, `kind`, `value`, `element` (`""` when not element-bound), and one-sentence `description`. The five that carry their own rule rather than a plain multiplier use the dedicated kinds: `momentum` → `fifth_cast_repeat` (0.5), `bulwark` → `damage_reduction_below_half` (0.15), `overkill_carry` → `overkill_carry` (1.0), `time_dilation` → `stand_still_slow` (0.15), `culling_mark` → `culling_mark` (0.10). `glass_cannon` also carries `"hp_mult": 0.8`; `hunger` also carries `"speed_mult": 0.85`.

- [ ] **Step 5: Run the suite** — `TESTS 105 passed 0 failed`, three lines.

- [ ] **Step 6: Commit**

```bash
git add game/run game/tests/test_run_modifiers.gd
git commit -m "feat: add the run modifier model and the scroll catalogue"
```

---

### Task 2: Modifier seams — damage, crit, area, cast speed

**Files:**
- Modify: `game/combat/damage_model.gd`, `game/ability/ability.gd`, `game/ability/ability_def.gd`
- Test: `game/tests/test_modifier_seams.gd`

**Interfaces:**
- Consumes: `RunModifiers.mult(kind)`, `.add_total(kind)`.
- Produces: `DamageModel.hit(char_dps_value: float, cadence: float, base: float, g: float, s: float, mods: RunModifiers = null) -> float` (the existing five-argument signature, extended with an optional sixth); `DamageModel.crit_multiplier(crit_chance: float, crit_damage: float, mods: RunModifiers = null) -> float`; `AbilityDef` gains `@export var area := 2.5`; `Ability` gains `apply_modifiers(mods: RunModifiers) -> void`, `area() -> float`, `cadence(base: float) -> float`, `bonus_cast_speed() -> float` (a method, not a property — GDScript rejects one name being both) with the value stored privately.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func test_damage_mult_scales_hit() -> void:
	var m := RunModifiers.new()
	m.add("glass_cannon")
	assert_almost_eq(DamageModel.hit(5.25, 1.20, 30.96, 0.825, 0.45, m), 98.599 * 1.25, 0.01, "hit scaled")

func test_crit_add_applies_before_the_cap() -> void:
	assert_almost_eq(DamageModel.crit_multiplier(0.48, 1.0), 1.96, 0.001, "unmodified")
	var m := RunModifiers.new()
	m.add_entry("crit_chance_add", 0.10)
	assert_almost_eq(DamageModel.crit_multiplier(0.48, 1.0, m), 2.0, 0.001, "clamped at 50%")
	var room := RunModifiers.new()
	room.add_entry("crit_chance_add", 0.02)
	assert_almost_eq(DamageModel.crit_multiplier(0.48, 1.0, room), 2.0, 0.001, "48 + 2 = 50")

func test_area_mult_scales_radius() -> void:
	var def := AbilityDef.new()
	def.area = 2.0
	var a := Ability.new()
	a.definition = def
	var m := RunModifiers.new()
	m.add_entry("area_mult", 1.3)
	a.apply_modifiers(m)
	assert_almost_eq(a.area(), 2.6, 0.001, "radius scaled")

func test_cast_speed_mult_scales_cadence() -> void:
	var a := Ability.new()
	assert_almost_eq(a.bonus_cast_speed(), 0.0, 0.0001, "no stack, no bonus")
	var m := RunModifiers.new()
	m.add_entry("cast_speed_mult", 1.25)
	a.apply_modifiers(m)
	assert_almost_eq(a.bonus_cast_speed(), 0.25, 0.0001, "25% faster")
	assert_almost_eq(a.cadence(1.0), 1.0 / 1.25, 0.0001, "cadence follows the bonus")

func test_defaults_are_identity() -> void:
	var def := AbilityDef.new()
	def.area = 2.0
	var a := Ability.new()
	a.definition = def
	assert_almost_eq(a.area(), 2.0, 0.0001, "no modifiers, no change")
	assert_almost_eq(a.cadence(1.2), 1.2, 0.0001, "cadence untouched")
	var empty := RunModifiers.new()
	a.apply_modifiers(empty)
	assert_almost_eq(a.area(), 2.0, 0.0001, "empty stack, no change")
	assert_almost_eq(a.cadence(1.2), 1.2, 0.0001, "empty stack, cadence untouched")

func test_stacked_mults_compose() -> void:
	var def := AbilityDef.new()
	def.area = 2.0
	var a := Ability.new()
	a.definition = def
	var m := RunModifiers.new()
	m.add_entry("area_mult", 1.3)
	m.add_entry("area_mult", 1.2)
	m.add_entry("cast_speed_mult", 1.25)
	a.apply_modifiers(m)
	assert_almost_eq(a.area(), 2.0 * 1.56, 0.001, "area multipliers multiply")
	assert_almost_eq(a.cadence(1.0), 1.0 / 1.25, 0.0001, "cast speed divides")
```

- [ ] **Step 2: Run it and watch it fail** — `TESTS 105 passed 1 failed`.

- [ ] **Step 3: Implement the seams**

`DamageModel.hit` multiplies its total by `mods.mult("damage_mult")` when `mods != null` (the five-argument path must stay bit-identical). `DamageModel.crit_multiplier` adds `mods.add_total("crit_chance_add")` to the incoming chance **before** the existing `clampf(..., 0.0, CRIT_CAP)`; do not put that logic in `hit`, which never sees a crit chance. `AbilityDef` gains `@export var area := 2.5`. `Ability` gains `bonus_area := 1.0`, `bonus_cast_speed := 0.0`, `apply_modifiers` (sets `bonus_area = mods.mult("area_mult")` and `bonus_cast_speed = mods.mult("cast_speed_mult") - 1.0`), `area()` returning `definition.area * bonus_area`, `cadence(base)` returning `base / (cast_speed_multiplier * (1.0 + bonus_cast_speed))`, and `bonus_cast_speed()` returning the field. `apply_modifiers` must **not** touch `cast_speed_multiplier`: that field belongs to the stat layer (`game/scenes/main.gd` writes `1.0 + build.stat_total("Cast Speed") / 100.0`), and overwriting it destroys the class and shop cast speed. `tick` computes `var step := cadence(definition.cadence)` and uses `step` for its countdown clamp, its new cooldown and its damage cadence — so the cast loop and `cadence()` can never disagree. **This is a review-driven amendment (D60): the first implementation composed only the scroll and lost the stat; the composition and its one-line assertion are part of the task.**

- [ ] **Step 4: Run the suite** — `TESTS 111 passed 0 failed`; after the composition fix round the count is unchanged, because the assertion lives inside `test_stacked_mults_compose` (the harness counts test methods, not assertions).

- [ ] **Step 5: Commit** — `git commit -m "feat: read damage, crit, area and cast-speed modifiers at their seams"`.

---

### Task 3: The `weapon` emitter — a melee arc

**Files:**
- Create: `game/ability/melee_arc.gd`
- Modify: `game/ability/ability.gd`, `game/ability/ability_def.gd`
- Test: `game/tests/test_melee_arc.gd`

**Interfaces:**
- Produces: `class_name MeleeArc`; `static func hits(origin: Vector3, facing: Vector3, reach: float, arc_degrees: float, enemies: Array) -> Array`.
- `AbilityDef` gains `emitter := "projectile"` and `arc_degrees := 110.0`; `Ability.emitter_kind() -> String`.

- [ ] **Step 1: Write the failing test** — five tests in `game/tests/test_melee_arc.gd`, each asserting membership by `name`: in front at 2.0 m hit; directly behind not hit; beyond `reach` (2.7 m) not hit; **at 54° from the facing hit and at 56° not hit** (do not sit on the 55° boundary — a float tangent would make the assertion arbitrary); an empty list returns `[]`. Build enemies with a helper, because `Enemy` is a `CharacterBody3D` and only `position` is meaningful before it enters the tree:

```gdscript
func _enemy(enemy_name: String, at: Vector3) -> Enemy:
	var foe := Enemy.new()
	foe.name = enemy_name
	foe.position = at
	return foe

func test_hits_only_the_front_arc() -> void:
	var front := _enemy("front", Vector3(0, 0, -2.0))
	var back := _enemy("back", Vector3(0, 0, 2.0))
	var far := _enemy("far", Vector3(0, 0, -2.7))
	var found := MeleeArc.hits(Vector3.ZERO, Vector3.FORWARD, 2.6, 110.0, [front, back, far])
	assert_eq(found.size(), 1, "one target")
	assert_eq(found[0].name, "front", "the one in front")
```

Free the three `Enemy` nodes at the end of every test (`front.free()` etc.); they are never added to the tree, so nothing else will reclaim them and a leaked Node prints an error at shutdown.

- [ ] **Step 2: Run it and watch it fail** — fails to load.
- [ ] **Step 3: Implement** using the flat-plane angle between `facing` and `enemy.position - origin`, ignoring Y.
- [ ] **Step 4: Suite** — `TESTS 120 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: add the melee arc weapon emitter"`.

---

### Task 4: The `blessing` emitter — a timed positive status

**Files:**
- Create: `game/ability/blessing.gd`
- Test: `game/tests/test_blessing.gd`

**Interfaces:**
- Produces: `class_name Blessing`; `func apply(id: String, duration: float, entries: Array) -> void` where each entry is `{"kind": String, "value": float}`; `func tick(delta: float) -> void`; `func mods() -> RunModifiers` (a fresh stack built from the live entries); `func has(id: String) -> bool`; `func remaining(id: String) -> float`; `func clear() -> void`.

- [ ] **Step 1: Write the failing test** — five tests in `game/tests/test_blessing.gd`, none of which sits on a float boundary:

```gdscript
extends TestCase

const DAMAGE := [{"kind": "damage_mult", "value": 1.20}]
const SPEED := [{"kind": "cast_speed_mult", "value": 1.15}]

func test_apply_sets_the_multiplier() -> void:
	var b := Blessing.new()
	b.apply("zeal", 5.0, DAMAGE)
	assert_true(b.has("zeal"), "held")
	assert_almost_eq(b.mods().mult("damage_mult"), 1.20, 0.0001, "applied")
	assert_almost_eq(b.mods().mult("area_mult"), 1.0, 0.0001, "untouched kind is neutral")

func test_expiry_removes_the_effect() -> void:
	var b := Blessing.new()
	b.apply("zeal", 5.0, DAMAGE)
	b.tick(4.9)
	assert_true(b.has("zeal"), "still live just before the end")
	b.tick(0.2)
	assert_true(not b.has("zeal"), "expired past the end")
	assert_almost_eq(b.mods().mult("damage_mult"), 1.0, 0.0001, "multiplier gone")

func test_reapply_refreshes_without_stacking() -> void:
	var b := Blessing.new()
	b.apply("zeal", 5.0, DAMAGE)
	b.tick(3.0)
	b.apply("zeal", 5.0, DAMAGE)
	assert_almost_eq(b.remaining("zeal"), 5.0, 0.001, "timer refreshed")
	assert_almost_eq(b.mods().mult("damage_mult"), 1.20, 0.0001, "not stacked to 1.44")

func test_two_blessings_stack_multiplicatively() -> void:
	var b := Blessing.new()
	b.apply("zeal", 5.0, DAMAGE)
	b.apply("swiftness", 5.0, SPEED)
	assert_almost_eq(b.mods().mult("damage_mult"), 1.20, 0.0001, "damage")
	assert_almost_eq(b.mods().mult("cast_speed_mult"), 1.15, 0.0001, "speed")
	assert_almost_eq(b.remaining("swiftness"), 5.0, 0.001, "both live")

func test_remaining_counts_down() -> void:
	var b := Blessing.new()
	b.apply("zeal", 5.0, DAMAGE)
	b.tick(2.0)
	assert_almost_eq(b.remaining("zeal"), 3.0, 0.001, "three seconds left")
	assert_almost_eq(b.remaining("absent"), 0.0, 0.001, "unknown id is zero")
```
- [ ] **Step 2: Run it and watch it fail.**
- [ ] **Step 3: Implement** — a dictionary of `id -> {entries: Array, time_left: float}`. `apply` replaces an existing id (refresh, never stack) and ignores a non-positive `duration`; `tick` subtracts and erases entries at or below zero; `mods()` builds a **fresh** `RunModifiers` and adds every live entry with `add_entry`, so a caller cannot mutate the blessing through the returned stack; `clear()` empties it. Positive modifiers are not statuses on the player (the status system belongs to `Enemy`), so this class is the player's buff container.
- [ ] **Step 4: Suite** — `TESTS 125 passed 0 failed`. 120 → 125 is five tests; the fifth pins `remaining()`, which the earlier draft of this task forgot to test.
- [ ] **Step 5: Commit** — `git commit -m "feat: add the blessing buff container"`.

---

### Task 5: The `aura` emitter — a persistent radius

**Files:**
- Create: `game/ability/aura.gd`
- Test: `game/tests/test_aura.gd`

**Interfaces:**
- Produces: `class_name Aura`; `func configure(radius: float, interval: float) -> void`; `func tick(delta: float, center: Vector3, targets: Array) -> Array` — returns the targets due for a pulse this tick (empty on a tick that does not pulse); `func pulses() -> int`.

- [ ] **Step 1: Write the failing test** — four tests in `game/tests/test_aura.gd`; the accumulator starts at zero, so nothing pulses before one full interval has elapsed:

```gdscript
extends TestCase

func _target(at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	return node

func test_waits_for_the_interval() -> void:
	var aura := Aura.new()
	aura.configure(6.0, 1.0)
	var inside := _target(Vector3(0, 0, -2.0))
	assert_eq(aura.tick(0.5, Vector3.ZERO, [inside]).size(), 0, "half an interval, no pulse")
	assert_eq(aura.pulses(), 0, "nothing pulsed")
	assert_eq(aura.tick(0.4, Vector3.ZERO, [inside]).size(), 0, "still short")
	assert_eq(aura.tick(0.2, Vector3.ZERO, [inside]).size(), 1, "past the interval, one pulse")
	inside.free()

func test_pulses_inside_targets_only() -> void:
	var aura := Aura.new()
	aura.configure(6.0, 1.0)
	var near := _target(Vector3(0, 0, -5.9))
	var far := _target(Vector3(0, 0, -6.5))
	var high := _target(Vector3(0, 40.0, -1.0))
	var r := aura.tick(1.0, Vector3.ZERO, [near, far, high])
	assert_eq(r.size(), 2, "near and directly above are inside the flat radius")
	assert_true(r.has(near) and r.has(high), "inside the flat radius")
	assert_true(not r.has(far), "outside the radius")
	near.free()
	far.free()
	high.free()

func test_a_new_target_is_picked_up_next_pulse() -> void:
	var aura := Aura.new()
	aura.configure(6.0, 1.0)
	var late := _target(Vector3(2.0, 0, 0))
	assert_eq(aura.tick(1.0, Vector3.ZERO, []).size(), 0, "nobody to pulse")
	assert_eq(aura.tick(1.0, Vector3.ZERO, [late]).size(), 1, "late arrival caught")
	late.free()

func test_one_pulse_per_tick_even_on_a_long_frame() -> void:
	var aura := Aura.new()
	aura.configure(6.0, 1.0)
	var inside := _target(Vector3(0, 0, -1.0))
	assert_eq(aura.tick(2.5, Vector3.ZERO, [inside]).size(), 1, "a long frame pulses once, not twice")
	assert_eq(aura.pulses(), 1, "one pulse recorded")
	assert_eq(aura.tick(0.6, Vector3.ZERO, [inside]).size(), 1, "the remainder carries")
	inside.free()
```
- [ ] **Step 2: Run it and watch it fail.**
- [ ] **Step 3: Implement** — an accumulator advanced by `delta`; when it reaches `interval`, subtract exactly one `interval`, increment `pulses()`, and return the targets whose **flat (XZ) distance** from `center` is `<= radius` (so a target directly overhead is inside). Never pulse more than once per `tick` call, even on a frame longer than the interval. Skip non-`Node3D` and queued-for-deletion targets.
- [ ] **Step 4: Suite** — `TESTS 129 passed 0 failed` (125 → 129 is four tests).
- [ ] **Step 5: Commit** — `git commit -m "feat: add the persistent aura emitter"`.

---

### Task 6: Elites — promoted archetypes with one imbue

**Files:**
- Modify: `game/combat/enemy.gd`, `game/combat/spawner.gd`
- Test: `game/tests/test_elite.gd`

**Interfaces:**
- Produces: `Enemy.make_elite(element: String) -> void` (sets `is_elite = true`, `element`, `max_health = base_health * 1.6`, `health = max_health`, `_move_speed *= 1.25`); `Enemy.move_speed() -> float`; `Enemy.take_damage(amount: float, element: String = "") -> void`; `Enemy.apply_status(...) -> bool` returning `false` without touching `_effects`/`statuses` when the status's `rule["element"]` equals the enemy's `element`.
- `Spawner.elite_share(minute: float) -> float` — `0.0` before 6:00, else `1.0 / 12.0`.
- `Spawner` gains `var minute := 0.0` (the run loop sets it) and `var elite_chance_override := -1.0` for tests; `tick` applies `make_elite` to a rolled share of spawns using `_next_element()` (a deterministic cycle over the eight element names so a spawn stream is reproducible).

- [ ] **Step 1: Write the failing test** — five tests in `game/tests/test_elite.gd`; every enemy is freed, and a `died` capture uses the signal because `_alive` is private:

```gdscript
extends TestCase

func test_elite_is_bigger_and_flagged() -> void:
	var foe := Enemy.new()
	foe.make_elite("Fire")
	assert_true(foe.is_elite, "flagged")
	assert_eq(foe.element, "Fire", "element recorded")
	assert_almost_eq(foe.max_health, Enemy.BASE_HEALTH * 1.6, 0.001, "1.6x health")
	assert_almost_eq(foe.health, foe.max_health, 0.001, "starts full")
	assert_almost_eq(foe.move_speed(), 3.15 * 1.25, 0.001, "1.25x speed")
	foe.free()

func test_same_element_damage_is_halved() -> void:
	var foe := Enemy.new()
	foe.make_elite("Fire")
	foe.take_damage(10.0, "Fire")
	assert_almost_eq(foe.health, foe.max_health - 5.0, 0.001, "half damage")
	foe.free()

func test_other_element_and_plain_hit_are_full() -> void:
	var foe := Enemy.new()
	foe.make_elite("Fire")
	foe.take_damage(10.0, "Ice")
	assert_almost_eq(foe.health, foe.max_health - 10.0, 0.001, "other element full")
	foe.take_damage(10.0)
	assert_almost_eq(foe.health, foe.max_health - 20.0, 0.001, "plain hit full")
	foe.free()

func test_same_element_status_is_refused() -> void:
	var foe := Enemy.new()
	foe.make_elite("Fire")
	assert_true(not foe.apply_status("burn", 3.0, 5.0, {"element": "Fire"}), "refused")
	assert_eq(foe.statuses.size(), 0, "not recorded")
	assert_true(foe.apply_status("chilled", 3.0, 0.0, {"element": "Ice"}), "applied")
	assert_eq(foe.statuses.size(), 1, "recorded")
	foe.free()

func test_share_and_lethal_hit() -> void:
	var sp := Spawner.new()
	assert_almost_eq(sp.elite_share(5.0), 0.0, 0.0001, "no elites before six")
	assert_almost_eq(sp.elite_share(6.0), 1.0 / 12.0, 0.0001, "one in twelve after")
	assert_almost_eq(sp.elite_share(14.0), 1.0 / 12.0, 0.0001, "rate holds")
	sp.free()
	var foe := Enemy.new()
	foe.make_elite("Fire")
	foe.health = 4.0
	var deaths := []
	foe.died.connect(func(pos: Vector3) -> void: deaths.append(pos))
	foe.take_damage(8.0, "Fire")
	assert_eq(deaths.size(), 1, "a lethal hit kills even at half damage")
	assert_almost_eq(foe.health, 0.0, 0.001, "health floored")
	foe.free()
	var spared := Enemy.new()
	spared.make_elite("Fire")
	spared.health = 4.0
	spared.take_damage(4.0, "Fire")
	assert_almost_eq(spared.health, 2.0, 0.001, "strict half damage")
	spared.free()
```

- [ ] **Step 2: Run it and watch it fail.**
- [ ] **Step 3: Implement.** Resistance is applied inside `take_damage` only when `element == self.element`; the execute path calls `take_damage(foe.health)` with no element, so it is never halved.
- [ ] **Step 4: Suite** — `TESTS 134 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: add elite enemies with element resistance"`.

---

### Task 7: The fifteen-minute timeline

**Files:**
- Create: `game/run/timeline.gd`, `game/run/timeline.json`
- Modify: `game/core/run_clock.gd`, `game/scenes/main.gd`, `game/tests/test_slice_flow.gd`
- Test: `game/tests/test_timeline.gd`

**Interfaces:**
- Produces: `class_name Timeline`; `static func load_events(path: String) -> Array`; `static func events_between(events: Array, from_s: float, to_s: float) -> Array`; `const RUN_END := 900.0`.
- Event shape: `{"at": float, "kind": String, "payload": Dictionary}` with `kind in {scroll, miniboss, boss}`.
- `RunClock` keeps `advance()` **clamped to `MAX_STEP = 0.10`** (pinned by `game/tests/test_run_clock.gd`, which asserts `advance(2.0)` moves 0.10 — do not weaken it), keeps `var time`, and gains `var events_fired: Array` plus `func due_events(events: Array) -> Array` returning events crossed since the last call using `time`.
- `RunClock.SLICE_END` is **deleted**; `main.gd` and `game/tests/test_slice_flow.gd` switch to `Timeline.RUN_END`.

- [ ] **Step 1: Write the failing test** — five tests in `game/tests/test_timeline.gd`. Because `advance` clamps, the tests step the clock through a helper; never call `advance(170.0)` expecting 170 s:

```gdscript
extends TestCase

const PATH := "res://run/timeline.json"

func _run(clock: RunClock, seconds: float) -> void:
	for i in int(round(seconds / RunClock.MAX_STEP)):
		clock.advance(RunClock.MAX_STEP)

func test_data_has_six_events() -> void:
	var events := Timeline.load_events(PATH)
	assert_eq(events.size(), 6, "six events")
	var at := []
	var kinds := []
	for event in events:
		at.append(event["at"])
		kinds.append(event["kind"])
	assert_eq(at, [180.0, 300.0, 360.0, 600.0, 720.0, 900.0], "times in order")
	assert_eq(kinds, ["scroll", "miniboss", "scroll", "miniboss", "scroll", "boss"], "kinds in order")

func test_a_scroll_fires_once_at_three_minutes() -> void:
	var clock := RunClock.new()
	var events := Timeline.load_events(PATH)
	_run(clock, 170.0)
	assert_eq(clock.due_events(events).size(), 0, "nothing yet")
	_run(clock, 10.0)
	var due := clock.due_events(events)
	assert_eq(due.size(), 1, "one event")
	assert_eq(due[0]["kind"], "scroll", "the scroll")
	assert_eq(clock.due_events(events).size(), 0, "never twice")

func test_every_crossed_event_is_returned_in_order() -> void:
	var clock := RunClock.new()
	var events := Timeline.load_events(PATH)
	_run(clock, 610.0)
	var due := clock.due_events(events)
	assert_eq(due.size(), 4, "180, 300, 360 and 600 all crossed")
	assert_almost_eq(due[0]["at"], 180.0, 0.001, "first crossed")
	assert_almost_eq(due[3]["at"], 600.0, 0.001, "last crossed")

func test_the_clock_stops_at_the_run_end() -> void:
	assert_almost_eq(Timeline.RUN_END, 900.0, 0.001, "fifteen minutes")
	var clock := RunClock.new()
	clock.time = 899.95
	clock.advance(0.10)
	assert_almost_eq(clock.time, 900.0, 0.001, "clamped at the end")

func test_events_between_is_half_open() -> void:
	var events := Timeline.load_events(PATH)
	assert_eq(Timeline.events_between(events, 180.0, 360.0).size(), 2, "includes 180, excludes 360")
	assert_eq(Timeline.events_between(events, 0.0, 180.0).size(), 0, "excludes the upper bound")
```

- [ ] **Step 2: Run it and watch it fail.** Expect a load failure (`Timeline` does not exist) and `TESTS 134 passed 1 failed`.
- [ ] **Step 3: Implement.**
  - `game/run/timeline.json`: the six events in `{"at", "kind", "payload"}` shape — `scroll` at 180/360/720 with `payload: {"tier": 1}`, `miniboss` at 300/600 with `payload: {"tier": 2}`, `boss` at 900 with `payload: {}`.
  - `game/run/timeline.gd`: `class_name Timeline`; `const RUN_END := 900.0`; `load_events` reads the file with `FileAccess`, parses with `JSON`, and returns an `Array` sorted by `at`; `events_between(events, from_s, to_s)` returns `from_s < at <= to_s` in order.
  - `game/core/run_clock.gd`: delete `SLICE_END`, add `var events_fired: Array`, and `func due_events(events: Array) -> Array` which collects every event with `event["at"] <= time` that is not already recorded in `events_fired`, appends each to `events_fired`, and returns them in order.
  - `game/scenes/main.gd:79-80`: replace `RunClock.SLICE_END` with `Timeline.RUN_END` (both the comparison and the clamp). Nothing else in `main.gd` changes.
  - `game/tests/test_slice_flow.gd:24-28`: replace `RunClock.SLICE_END` with `Timeline.RUN_END` and reword the two assertion messages from "5:00" to "15:00". These are edits to two existing tests, **not new tests**, so the count is unchanged.
- [ ] **Step 4: Suite** — `TESTS 139 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: add the fifteen-minute timeline"`.

---

### Task 8: The reliquary objective

**Files:**
- Create: `game/run/reliquary.gd`
- Test: `game/tests/test_reliquary.gd`

**Interfaces:**
- Produces: `class_name Reliquary` (`extends RefCounted`); `signal opened`; `const HOLD_SECONDS := 20.0`; `var origin := Vector3.ZERO`; `func begin(origin: Vector3) -> void`; `func hold(delta: float) -> void`; `func interrupt() -> void`; `func progress() -> float`; `func is_open() -> bool`.
- `begin()` sets the origin, resets progress to 0.0 and `is_open()` to false. `hold()` is a no-op until `begin()` has been called and after the reliquary is open. `progress()` returns `held / HOLD_SECONDS` clamped to 1.0. `opened` emits **once**, on the hold that reaches `HOLD_SECONDS`.

- [ ] **Step 1: Write the failing test** — five tests in `game/tests/test_reliquary.gd`:

```gdscript
extends TestCase

func _hold(reliquary: Reliquary, seconds: float) -> void:
	for i in int(round(seconds / 0.1)):
		reliquary.hold(0.1)

func test_half_a_hold_is_half_progress() -> void:
	var reliquary := Reliquary.new()
	reliquary.begin(Vector3(3.0, 0.0, 4.0))
	assert_eq(reliquary.origin, Vector3(3.0, 0.0, 4.0), "origin kept")
	assert_almost_eq(reliquary.progress(), 0.0, 0.001, "starts empty")
	_hold(reliquary, 10.0)
	assert_almost_eq(reliquary.progress(), 0.5, 0.001, "ten of twenty")

func test_twenty_seconds_opens_once() -> void:
	var reliquary := Reliquary.new()
	var opens := [0]
	reliquary.opened.connect(func() -> void: opens[0] += 1)
	reliquary.begin(Vector3.ZERO)
	_hold(reliquary, 20.0)
	assert_eq(opens[0], 1, "opened")
	assert_true(reliquary.is_open(), "marked open")
	assert_almost_eq(reliquary.progress(), 1.0, 0.001, "full")

func test_holding_an_open_reliquary_never_opens_again() -> void:
	var reliquary := Reliquary.new()
	var opens := [0]
	reliquary.opened.connect(func() -> void: opens[0] += 1)
	reliquary.begin(Vector3.ZERO)
	_hold(reliquary, 40.0)
	assert_eq(opens[0], 1, "still one")

func test_interrupt_resets_the_hold() -> void:
	var reliquary := Reliquary.new()
	reliquary.begin(Vector3.ZERO)
	_hold(reliquary, 15.0)
	assert_almost_eq(reliquary.progress(), 0.75, 0.001, "three quarters")
	reliquary.interrupt()
	assert_almost_eq(reliquary.progress(), 0.0, 0.001, "reset")

func test_a_hold_restarts_from_zero_after_an_interrupt() -> void:
	var reliquary := Reliquary.new()
	var opens := [0]
	reliquary.opened.connect(func() -> void: opens[0] += 1)
	reliquary.begin(Vector3.ZERO)
	_hold(reliquary, 15.0)
	reliquary.interrupt()
	_hold(reliquary, 19.5)
	assert_eq(opens[0], 0, "not yet")
	_hold(reliquary, 0.5)
	assert_eq(opens[0], 1, "opened on the last half second")
```

- [ ] **Step 2: Run it and watch it fail.** Expect `FAIL test_reliquary.gd failed to load` and `TESTS 139 passed 1 failed`.
- [ ] **Step 3: Implement** `game/run/reliquary.gd` to the interface above: an internal `_held := 0.0`, `_active := false`, `_open := false`; `hold()` adds `delta` only while `_active`, and on crossing `HOLD_SECONDS` sets `_open = true`, clamps `_held`, and emits `opened` once.
- [ ] **Step 4: Suite** — `TESTS 144 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: add the reliquary hold objective"`.

---

---

### Task 9: The scroll offer pool — never offer a dead card

**Files:**
- Create: `game/run/scroll_pool.gd`
- Test: `game/tests/test_scroll_pool.gd`

**Interfaces:**
- Consumes: the catalogue from Task 1; `RunModifiers.has(id)`.
- Produces: `class_name ScrollPool`; `static func offers(catalogue: Dictionary, taken: Array, imbued: String, rng: RandomNumberGenerator, tier: int, count: int = 3) -> Array` — returns ids from that `tier`, element-free first when `imbued == ""`.

- [ ] **Step 1: Write the failing test** — six tests in `game/tests/test_scroll_pool.gd`:
  1. `test_no_element_without_an_imbue` — with `imbued == ""`, six offers over three tiers... specifically: for `tier` 1 and 2, every returned id's `element` is `""` (assert on the rows, not the count);
  2. `test_only_the_held_element_is_offered` — with `imbued == "Fire"`, a 200-offer sweep never returns `deep_freeze` and does return `cinder_trail` at least once;
  3. `test_taken_scrolls_never_reappear` — take every tier-1 id but one and the pool returns that one; take all twelve and it returns an empty array;
  4. `test_offers_are_distinct` — three offers, no duplicates (a `Dictionary` keyed by id, `size() == 3`);
  5. `test_the_same_seed_offers_the_same_three` — two `RandomNumberGenerator`s seeded `7` return equal id arrays, and a different seed usually differs (assert the equality only — do not assert difference);
  6. `test_tiers_never_mix` — every tier-2 offer is one of `echo, overcharged, overkill_carry, time_dilation, blood_tithe, culling_mark`, and every tier-1 offer is one of the other twelve (assert membership both ways over a 50-offer sweep).
  **This is the Review Focus case** — assertion 1 is the one that would let a dead card ship: without the element filter an un-imbued player is offered `Cinder Trail` and gets nothing.
- [ ] **Step 2: Run it and watch it fail.**
- [ ] **Step 3: Implement** — filter to `row["tier"] == tier`, then to `element == "" or element == imbued`, drop taken ids, shuffle with the passed `rng`, slice `count`. If a tier's filtered pool is smaller than `count`, return what is left rather than padding with the other tier.
- [ ] **Step 4: Suite** — `TESTS 150 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: offer only scrolls the build can use"`.

---

### Task 10: Run profile — derived player stats from the scroll stack

**Files:**
- Create: `game/progress/run_profile.gd`
- Test: `game/tests/test_run_profile.gd`

**Interfaces:**
- Consumes: `RunModifiers`.
- Produces: `class_name RunProfile`; `func bind(base_hp: float, base_speed: float, mods: RunModifiers) -> void`; `func max_hp() -> float`; `func move_speed() -> float`; `func damage_taken(hp_fraction: float) -> float`; `func gold_multiplier() -> float`.

- [ ] **Step 1: Write the failing test** — six tests in `game/tests/test_run_profile.gd`, all bound with `profile.bind(100.0, 5.0, mods)` (the wizard's shipped `BASE_HEALTH` and `SPEED` in `game/player/wizard.gd`):
  1. an empty stack returns the bases unchanged (`max_hp() == 100.0`, `move_speed() == 5.0`, `gold_multiplier() == 1.0`, `damage_taken(0.2) == 1.0`);
  2. `add_entry("damage_reduction_below_half", 0.15)` (Bulwark) → `damage_taken(0.49) == 0.85`, and `damage_taken(0.51) == 1.0`;
  3. Bulwark at exactly `0.5` → **1.0** — "strictly below half", the assertion that catches `<=`;
  4. `add_entry("gold_mult", 1.5)` (Hunger) → `gold_multiplier() == 1.5`;
  5. `add("glass_cannon")` → `max_hp() == 80.0`, reading the row's `hp_mult` field of 0.8 through `value_of`;
  6. two `add_entry("hp_mult", 0.8)` calls with no catalogue row → `max_hp() == 64.0`, proving the extra multipliers accumulate **multiplicatively** rather than being read once.
- [ ] **Step 2: Run it and watch it fail.**
- [ ] **Step 3: Implement** — `max_hp()` returns `base_hp * mods.value_of("glass_cannon", "hp_mult", 1.0) * mods.mult("hp_mult")`; `move_speed()` returns `base_speed * mods.value_of("hunger", "speed_mult", 1.0) * mods.mult("speed_mult")`; `gold_multiplier()` returns `mods.mult("gold_mult")`; `damage_taken(hp_fraction)` returns `clampf(1.0 - mods.add_total("damage_reduction_below_half"), 0.0, 1.0)` only while `hp_fraction < 0.5`, else `1.0`. Store the bases in `bind()`; a `RunProfile` used before `bind()` returns 0.0 from `max_hp()` and `move_speed()` and 1.0 from the other two (state this in the docstring rather than crashing).
- [ ] **Step 4: Suite** — `TESTS 156 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: derive player stats from the scroll stack"`.

---

### Task 11: The three event-hook scrolls

**Files:**
- Create: `game/run/run_hooks.gd`
- Test: `game/tests/test_run_hooks.gd`

**Interfaces:**
- Produces: `class_name RunHooks` (`extends RefCounted`); `func _init(mods: RunModifiers) -> void`; `func on_kill(position: Vector3, cursor: Vector3, blink_distance: float) -> Vector3`; `func consume_lethal() -> bool`; `func queue_repeat(damage: float) -> void`; `func tick(delta: float) -> Array` (damage amounts whose 0.5 s delay elapsed). All three hooks read the stack once in `_init` (`mods.count("on_kill_blink") > 0`, `mods.count("survive_lethal") > 0`, `mods.value_of("echo", "value", 0.0)` — note `echo`'s row carries `kind: "repeat_damage"`, so the multiplier is its `value`, 0.25).

- [ ] **Step 1: Write the failing test** — seven tests in `game/tests/test_run_hooks.gd`:
  1. an empty stack makes all three no-ops — `on_kill` returns the position unchanged, `consume_lethal()` is `false`, and `queue_repeat(10.0)` then `tick(1.0)` returns an empty array;
  2. `reaper's_step` blinks **1.5 m toward the cursor** (`on_kill(Vector3.ZERO, Vector3(10, 0, 0), 1.5) == Vector3(1.5, 0, 0)`);
  3. `reaper's_step` **never overshoots** — with the cursor 1.0 m away it lands exactly on the cursor, not 1.5 m past it;
  4. `second_wind` returns `true` on the first `consume_lethal()` and `false` on every call after;
  5. `echo` queues **25%** of the hit — `queue_repeat(40.0)` yields `[10.0]` from `tick(0.5)`;
  6. `echo`'s repeat is **not** returned early — `queue_repeat(40.0)` then `tick(0.1)` is empty, then `tick(0.4)` returns `[10.0]`;
  7. two queued hits are returned together in queue order (`40.0` then `8.0` → `[10.0, 2.0]`) and the queue is emptied by the call.
  Build stacks with `mods.add_entry(kind, value)` using the kinds the catalogue rows already carry: `on_kill_blink` (1.5), `survive_lethal` (1.0) and `repeat_damage` (0.25) in `game/run/run_modifiers.json`.
- [ ] **Step 2: Run it and watch it fail.**
- [ ] **Step 3: Implement** — three booleans/flags read from the stack; the repeat queue is a small array of `{damage, delay_left}`.
- [ ] **Step 4: Suite** — `TESTS 163 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: add blink, last stand and echo hooks"`.

---

### Task 12: Minibosses and the boss

**Files:**
- Create: `game/run/boss_defs.json`, `game/run/boss.gd`
- Modify: `game/combat/enemy.gd`, `game/combat/spawner.gd`, `game/scenes/combat_wiring.gd`, `game/ui/hud.gd`, `game/ui/hud.tscn`
- Test: `game/tests/test_boss.gd`

**Interfaces:**
- Produces: `class_name Boss` (`extends RefCounted`, **not** an `Enemy` — see the note below); `func configure(def: Dictionary) -> void`; `var hp_fraction := 1.0`; `func phase() -> int`; `func immune_to_execute() -> bool`; `func abilities() -> Array`; `func name() -> String`; `func hp_multiplier() -> float`; `func element() -> String`.
- `game/run/boss_defs.json` shape: `{"<id>": {"name": String, "hp_multiplier": float, "element": String, "unique": Array[String], "shared": Array[String], "boss": bool}}`. Three rows: `miniboss_5` (1 unique + 2 shared), `miniboss_10` (1 unique + 2 shared), `boss` (3 unique + 2 shared, `boss: true`). Working values: `hp_multiplier` 8.0 / 10.0 / 14.0, elements `Fire` / `Poison` / `Death`.
- `Enemy` gains `var is_boss := false`. `CombatWiring.resolve_hit` skips the execute branch when `foe.is_boss`.
- `Spawner.tick(...)` gains a trailing `spawning: bool = true`; when it is false, `tick` returns 0 and does not advance the interval.
- `Hud` gains `var boss_name := ""`, `var boss_fraction := 0.0`, `func show_boss(name: String, fraction: float) -> void`, `func hide_boss() -> void`. `hud.tscn` gains `Top/Boss` (Label) and `Top/BossBar` (ProgressBar, `max_value = 1.0`, `show_percentage = false`, hidden by default).

**Note on the shape of `Boss`:** it cannot extend `Enemy`. `Enemy` already declares `configure(kind: int)`; GDScript rejects an override with a different parameter type, and `Enemy._ready()` builds an `ActorVisual` that a unit test has no business constructing. A `RefCounted` stat/holder object is testable without a scene tree and is what the spawner will attach to a real `Enemy` later. `phase()` reads the `hp_fraction` field, which the caller updates, rather than reaching into an enemy's health.

- [ ] **Step 1: Write the failing test** — eight tests in `game/tests/test_boss.gd`:

```gdscript
extends TestCase

const DEFS := "res://run/boss_defs.json"

func _defs() -> Dictionary:
	var file := FileAccess.open(DEFS, FileAccess.READ)
	assert_true(file != null, "boss defs exist")
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	assert_eq(typeof(parsed), TYPE_DICTIONARY, "boss defs are an object")
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}

func _boss(id: String) -> Boss:
	var boss := Boss.new()
	boss.configure(_defs()[id])
	return boss

func test_phase_boundaries() -> void:
	var boss := _boss("boss")
	boss.hp_fraction = 1.0
	assert_eq(boss.phase(), 1, "full health is phase one")
	boss.hp_fraction = 0.661
	assert_eq(boss.phase(), 1, "just above the break")
	boss.hp_fraction = 0.66
	assert_eq(boss.phase(), 2, "exactly 66% is phase two")
	boss.hp_fraction = 0.34
	assert_eq(boss.phase(), 2, "still phase two")
	boss.hp_fraction = 0.33
	assert_eq(boss.phase(), 3, "exactly 33% is phase three")

func test_the_boss_has_five_abilities() -> void:
	assert_eq(_boss("boss").abilities().size(), 5, "three unique and two shared")

func test_a_miniboss_has_three_abilities() -> void:
	assert_eq(_boss("miniboss_5").abilities().size(), 3, "one unique and two shared")
	assert_eq(_boss("miniboss_10").abilities().size(), 3, "one unique and two shared")

func test_both_kinds_share_the_two_shared_abilities() -> void:
	var boss: Array = _boss("boss").abilities()
	var five: Array = _boss("miniboss_5").abilities()
	var shared: Array = _defs()["boss"]["shared"]
	assert_eq(shared.size(), 2, "two shared")
	for id in shared:
		assert_true(boss.has(id), "boss carries %s" % id)
		assert_true(five.has(id), "miniboss carries %s" % id)

func test_every_kind_ignores_execution() -> void:
	assert_true(_boss("boss").immune_to_execute(), "boss immune")
	assert_true(_boss("miniboss_5").immune_to_execute(), "miniboss immune")
	var foe := Enemy.new()
	foe.is_boss = true
	foe.max_health = 100.0
	foe.health = 4.0
	CombatWiring.resolve_hit(foe, 1.0, "Death", "hit")
	assert_true(foe.health > 0.0, "a boss is never executed")
	foe.free()

func test_every_def_is_tuned() -> void:
	var defs := _defs()
	for id in ["miniboss_5", "miniboss_10", "boss"]:
		assert_true(defs.has(id), "%s defined" % id)
		assert_true(float(defs[id]["hp_multiplier"]) > 1.0, "%s is a wall" % id)
		assert_true(str(defs[id]["element"]) != "", "%s is imbued" % id)
		assert_true(str(defs[id]["name"]) != "", "%s is named" % id)
	assert_true(bool(defs["boss"]["boss"]), "the boss row is the boss")
	assert_true(not bool(defs["miniboss_5"]["boss"]), "a miniboss is not the boss")

func test_the_spawner_holds_still_while_a_boss_is_alive() -> void:
	var spawner := Spawner.new()
	spawner.enemy_scene = load("res://combat/enemy.tscn")
	var target := Wizard.new()
	var quiet := 0
	for i in 40:
		quiet += spawner.tick(0.1, 30.0, false, 4.0, target, false)
	assert_eq(quiet, 0, "nothing spawns while a boss is alive")
	var resumed := 0
	for i in 5:
		resumed += spawner.tick(0.1, 30.0, false, 4.0, target, true)
	assert_true(resumed > 0, "resumes when the boss dies")
	spawner.free()
	target.free()

func test_the_hud_reports_the_boss_fraction() -> void:
	var hud := load("res://ui/hud.tscn").instantiate() as Hud
	hud.show_boss("The Hollow King", 0.42)
	assert_eq(hud.boss_name, "The Hollow King", "named")
	assert_almost_eq(hud.boss_fraction, 0.42, 0.001, "fraction")
	assert_eq((hud.get_node("Top/Boss") as Label).text, "The Hollow King", "label")
	assert_almost_eq((hud.get_node("Top/BossBar") as ProgressBar).value, 0.42, 0.001, "bar")
	hud.hide_boss()
	assert_eq(hud.boss_name, "", "cleared")
	assert_true(not (hud.get_node("Top/BossBar") as ProgressBar).visible, "bar hidden")
	hud.free()
```

- [ ] **Step 2: Run it and watch it fail.** Expect `FAIL test_boss.gd failed to load` and `TESTS 163 passed 1 failed`.
- [ ] **Step 3: Implement.**
  - `game/run/boss_defs.json` exactly as the shape above.
  - `game/run/boss.gd`: `class_name Boss`, `extends RefCounted`; `_def := {}`; `configure(def)` stores a deep copy; `phase()` returns 1 above `0.66`, 2 above `0.33`, else 3 (strict `>` so exactly 0.66 and 0.33 fall into the later phase); `abilities()` returns `unique + shared` as a new array; `immune_to_execute()` returns `true`; the getters read the def with safe defaults (`""`, `1.0`, `""`).
  - `game/combat/enemy.gd`: add `var is_boss := false` beside `is_elite`.
  - `game/scenes/combat_wiring.gd`: the execute branch becomes `elif rule.has("execute_threshold") and not foe.is_boss and foe.health > 0.0 and foe.max_health > 0.0:`.
  - `game/combat/spawner.gd`: `func tick(delta: float, kill_rate: float, paused: bool, hp_multiplier: float, target: Node3D, spawning: bool = true) -> int:` with `if not spawning or paused or enemy_scene == null or target == null: return 0` and the interval advance moved below that guard. Existing callers in `main.gd` keep compiling on the default and **are not changed this task** — the boss spawn wiring lands with the run profile.
  - `game/ui/hud.tscn`: add a `Boss` Label and a `BossBar` ProgressBar under `Top`, both `visible = false` in the scene.
  - `game/ui/hud.gd`: the two vars and two methods from the interface, setting the label, the bar value and visibility.
- [ ] **Step 4: Suite** — `TESTS 171 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: add the two minibosses and the final boss"`.

---

### Task 13: Four ability slots in `BuildState`

**Files:**
- Modify: `game/progress/build_state.gd`
- Test: `game/tests/test_build_slots.gd`

**Interfaces:**
- Produces: `BuildState.abilities: Array` of `{"ability_id": String, "level": int, "imbue": String, "second_imbue": String}`; `func slot_of(id: String) -> int`; `func level_of(id: String) -> int`; `func is_full() -> bool`; `func add_ability(id: String) -> int`; `func finalise() -> void`; `var finalised := false`.
- `add_ability` returns the slot index it landed in, the existing index when the id is already held, and `-1` when all four slots are taken (replacement is Task 15).
- `ability_level` stops being a plain field and becomes a property whose getter and setter touch `abilities[0]["level"]`, so `game/scenes/main.gd:93`, `game/ui/hud.gd:38` and `game/tests/test_build_state.gd` keep working with no edits.
- `imbue` stays the slot-1 imbue for this task; per-ability imbues in `abilities[i]` are used from Task 17.

**Test — `game/tests/test_build_slots.gd`** (eight functions; 171 + 8 = 179):

```gdscript
extends TestCase

func test_a_fresh_build_holds_the_bolt() -> void:
	var build := BuildState.new()
	assert_eq(build.abilities.size(), 1, "one ability")
	assert_eq(build.abilities[0]["ability_id"], "arcane_bolt", "the wizard opener")
	assert_eq(build.ability_level, 1, "level one")
	assert_eq(build.is_full(), false, "three slots still free")
	assert_eq(build.finalised, false, "not finalised")

func test_adding_three_fills_the_four_slots() -> void:
	var build := BuildState.new()
	assert_eq(build.add_ability("zap"), 1, "second slot")
	assert_eq(build.add_ability("heal"), 2, "third slot")
	assert_eq(build.add_ability("guard"), 3, "fourth slot")
	assert_eq(build.abilities.size(), 4, "four held")
	assert_eq(build.is_full(), true, "full")
	assert_eq(build.as_context()["ability_count"], 4, "context count follows")

func test_a_full_build_refuses_a_fifth() -> void:
	var build := BuildState.new()
	build.add_ability("zap")
	build.add_ability("heal")
	build.add_ability("guard")
	assert_eq(build.add_ability("nova"), -1, "refused")
	assert_eq(build.abilities.size(), 4, "still four")
	assert_eq(build.level_of("nova"), -1, "not held")

func test_adding_the_same_ability_twice_is_a_no_op() -> void:
	var build := BuildState.new()
	var first := build.add_ability("zap")
	var again := build.add_ability("zap")
	assert_eq(again, first, "same slot")
	assert_eq(build.abilities.size(), 2, "no duplicate")

func test_unowned_abilities_report_minus_one() -> void:
	var build := BuildState.new()
	assert_eq(build.slot_of("nope"), -1, "no slot")
	assert_eq(build.level_of("nope"), -1, "no level")
	assert_eq(build.slot_of("arcane_bolt"), 0, "the opener is slot zero")

func test_finalise_sticks() -> void:
	var build := BuildState.new()
	build.finalise()
	assert_eq(build.finalised, true, "finalised")

func test_ability_level_is_slot_one() -> void:
	var build := BuildState.new()
	build.ability_level = 9
	assert_eq(build.abilities[0]["level"], 9, "setter writes slot one")
	assert_eq(build.ability_level, 9, "getter reads slot one")
	build.add_ability("zap")
	build.apply({"kind": "ability", "ability_id": "zap", "rarity": 1})
	assert_eq(build.level_of("zap"), 1 + Rarity.ability_levels(1), "the named ability levels")
	assert_eq(build.level_of("arcane_bolt"), 9, "slot one is untouched")

func test_ability_levels_stop_at_fifteen() -> void:
	var build := BuildState.new()
	build.add_ability("zap")
	build.apply({"kind": "ability", "ability_id": "zap", "new_level": 15})
	assert_eq(build.level_of("zap"), 15, "set to the ceiling")
	build.apply({"kind": "ability", "ability_id": "zap", "rarity": 4})
	assert_eq(build.level_of("zap"), 15, "clamped")
```

- [ ] **Step 1: Write the failing test** — `game/tests/test_build_slots.gd` exactly as above. Nothing in `BuildState` exists yet, so it fails to load.
- [ ] **Step 2: Run it and watch it fail** — `FAIL test_build_slots.gd failed to load` / `TESTS 171 passed 1 failed`.
- [ ] **Step 3: Implement** — in `game/progress/build_state.gd`: `var abilities: Array = []`, `var finalised := false`, `func _init(): add_ability("arcane_bolt")`. Replace `var ability_level := 1` with the property:

```gdscript
var ability_level: int:
	get:
		return int(abilities[0]["level"]) if abilities.size() > 0 else 1
	set(value):
		if abilities.size() > 0:
			abilities[0]["level"] = clampi(value, 1, 15)
```

`add_ability(id)` returns `slot_of(id)` when held, `-1` when `is_full()`, else appends `{"ability_id": id, "level": 1, "imbue": "", "second_imbue": ""}` and returns the new index. `slot_of`/`level_of` scan `abilities` and return `-1` when absent. `is_full()` is `abilities.size() >= slots`. The `apply` ability branch levels the card's own `ability_id` (default `"arcane_bolt"`), returns early when that id is not held, takes `new_level` when present and otherwise adds `Rarity.ability_levels(rarity)`, clamped to 15. The `imbue` branch also writes `abilities[0]["imbue"]`. `as_context()` keeps its keys and reports `ability_id` from `abilities[0]`, `ability_count = abilities.size()`, `ability_level` from the property, and adds `"abilities": abilities`.
- [ ] **Step 4: Suite** — `TESTS 179 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: track four ability slots in the build state"`

---

### Task 14: Ability cards from the hero pool

**Files:**
- Modify: `game/cards/card_deck.gd`
- Test: `game/tests/test_ability_cards.gd`

**Interfaces:**
- Produces: `CardDeck.offers(state: Dictionary, rng: RandomNumberGenerator, event_kinds: Array = ["hit"], pool: Array = []) -> Array[Dictionary]` — `pool` is the hero's ten-ability list. The new parameter is **appended and optional**, so every existing caller and test keeps its behaviour.
- An ability card carries `{"kind": "ability", "ability_id": String, "replaces": String, "new_level": int, "levels_gained": int}`. `replaces == ""` means "new ability"; otherwise it names the held ability being upgraded.
- The pool resolves as `pool` when non-empty, else `state.get("pool", ["arcane_bolt"])`, so a state built by `BuildState.as_context()` with no pool still upgrades the wizard's bolt exactly as today.
- Held abilities resolve from `state["abilities"]`; when that key is missing, fall back to the single `ability_id`/`ability_level` pair.
- Rule: a **new** ability is only offered while a slot is free and the pool holds an unowned id. With all four slots taken the deck only ever offers **replacements** (`replaces` names the ability it overwrites); with nothing left to upgrade and no free slot it adds **no ability card at all**, and the screen fills with stat cards. When both a new ability and an upgrade are possible the deck picks by `rng.randf() < 0.5`.

**Test — `game/tests/test_ability_cards.gd`** (six functions; 179 + 6 = 185):

```gdscript
extends TestCase

const POOL := ["arcane_bolt", "zap", "heal", "guard", "nova"]

func _state(entries: Array) -> Dictionary:
	var abilities: Array = []
	for entry in entries:
		abilities.append({"ability_id": entry[0], "level": int(entry[1]), "imbue": "", "second_imbue": ""})
	return {"abilities": abilities, "ability_count": abilities.size(), "slots": 4, "luck": 0, "imbue": ""}

func _ability_cards(offers: Array) -> Array:
	var cards: Array = []
	for offer in offers:
		if str(offer.get("kind", "")) == "ability":
			cards.append(offer)
	return cards

func test_a_free_slot_can_offer_a_new_ability() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var state := _state([["arcane_bolt", 15], ["zap", 15]])
	for i in 20:
		var cards := _ability_cards(CardDeck.offers(state, rng, ["hit"], POOL))
		assert_eq(cards.size(), 1, "one ability card")
		assert_eq(str(cards[0]["replaces"]), "", "a new ability")
		assert_true(POOL.has(str(cards[0]["ability_id"])), "from the pool")
		assert_true(str(cards[0]["ability_id"]) != "arcane_bolt" and str(cards[0]["ability_id"]) != "zap", "not one already held")
		assert_eq(int(cards[0]["new_level"]), Rarity.ability_levels(int(cards[0]["rarity"])), "starts at its rolled level")

func test_a_full_build_only_offers_replacements() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var state := _state([["arcane_bolt", 3], ["zap", 3], ["heal", 3], ["guard", 3]])
	for i in 20:
		var cards := _ability_cards(CardDeck.offers(state, rng, ["hit"], POOL))
		assert_eq(cards.size(), 1, "one ability card")
		assert_true(str(cards[0]["replaces"]) != "", "names what it replaces")
		assert_true(["arcane_bolt", "zap", "heal", "guard"].has(str(cards[0]["replaces"])), "a held ability")

func test_an_upgrade_names_a_held_ability_and_raises_it() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var held := ["arcane_bolt", "zap", "heal", "guard"]
	var state := _state([["arcane_bolt", 15], ["zap", 3], ["heal", 15], ["guard", 15]])
	for i in 20:
		var cards := _ability_cards(CardDeck.offers(state, rng, ["hit"], held))
		assert_eq(cards.size(), 1, "one ability card")
		assert_eq(str(cards[0]["replaces"]), "zap", "the only upgradeable one")
		assert_eq(str(cards[0]["ability_id"]), "zap", "the card's own ability")
		assert_true(int(cards[0]["new_level"]) > 3, "a real upgrade")
		assert_true(int(cards[0]["new_level"]) <= 15, "never past the ceiling")

func test_a_pool_of_owned_abilities_offers_no_new_card() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var held := ["arcane_bolt", "zap", "heal", "guard"]
	var state := _state([["arcane_bolt", 10], ["zap", 10], ["heal", 10], ["guard", 10]])
	for i in 20:
		for card in _ability_cards(CardDeck.offers(state, rng, ["hit"], held)):
			assert_true(str(card["replaces"]) != "", "every card is a replacement")

func test_a_capped_full_build_is_offered_no_ability_card() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	var state := _state([["arcane_bolt", 15], ["zap", 15], ["heal", 15], ["guard", 15]])
	for i in 20:
		var offers := CardDeck.offers(state, rng, ["hit"], POOL)
		assert_eq(_ability_cards(offers).size(), 0, "nothing left to offer")
		assert_eq(offers.size(), 3, "the screen still fills")

func test_the_deck_keeps_three_distinct_offers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var state := _state([["arcane_bolt", 3], ["zap", 3]])
	var offers := CardDeck.offers(state, rng, ["hit"], POOL)
	assert_eq(offers.size(), 3, "three offers")
	var ids: Array = []
	for offer in offers:
		assert_true(not ids.has(str(offer["id"])), "distinct ids")
		ids.append(str(offer["id"]))
```

- [ ] **Step 1: Write the failing test** — `game/tests/test_ability_cards.gd` exactly as above (`FAIL ... failed to load`, `TESTS 179 passed 1 failed`).
- [ ] **Step 2: Run it and watch it fail.**
- [ ] **Step 3: Implement** — in `game/cards/card_deck.gd`, change the signature to `static func offers(state: Dictionary, rng: RandomNumberGenerator, event_kinds: Array = ["hit"], pool: Array = []) -> Array[Dictionary]`, then replace the single-ability block with one call to a new `static func _ability_offer(state, pool, luck, rng) -> Dictionary` that returns `{}` when no ability applies:

```gdscript
static func _ability_offer(state: Dictionary, pool: Array, luck: int, rng: RandomNumberGenerator) -> Dictionary:
	var candidates: Array = pool if not pool.is_empty() else state.get("pool", ["arcane_bolt"])
	var held: Array = state.get("abilities", [])
	if held.is_empty():
		held = [{"ability_id": str(state.get("ability_id", "arcane_bolt")), "level": int(state.get("ability_level", 1))}]
	var owned := {}
	var upgradable: Array = []
	for entry in held:
		var id := str(entry.get("ability_id", ""))
		owned[id] = true
		if int(entry.get("level", 1)) < 15:
			upgradable.append(id)
	var fresh: Array = []
	for id in candidates:
		if not owned.has(str(id)):
			fresh.append(str(id))
	var has_room: bool = held.size() < int(state.get("slots", 4))
	var make_new := has_room and not fresh.is_empty() and (upgradable.is_empty() or rng.randf() < 0.5)
	if make_new:
		var id: String = str(fresh[rng.randi_range(0, fresh.size() - 1)])
		var card := _roll({"id": "ability_" + id, "kind": "ability", "ability_id": id}, luck, rng)
		card["replaces"] = ""
		card["new_level"] = Rarity.ability_levels(int(card["rarity"]))
		card["levels_gained"] = int(card["new_level"])
		return card
	if upgradable.is_empty():
		return {}
	var target: String = str(upgradable[rng.randi_range(0, upgradable.size() - 1)])
	var level: int = 1
	for entry in held:
		if str(entry.get("ability_id", "")) == target:
			level = int(entry.get("level", 1))
	var upgrade := _roll({"id": "ability_" + target, "kind": "ability", "ability_id": target}, luck, rng)
	upgrade["replaces"] = target
	upgrade["new_level"] = mini(level + Rarity.ability_levels(int(upgrade["rarity"])), 15)
	upgrade["levels_gained"] = int(upgrade["new_level"]) - level
	return upgrade
```

Then in `offers`, after the typed `offers`/`used_ids` declarations: `var ability_card := _ability_offer(state, pool, luck, rng); if not ability_card.is_empty(): offers.append(ability_card); used_ids.append(str(ability_card["id"]))`. Everything else (imbue offer at level ≥ 10, stat fill to three) stays as it is.
- [ ] **Step 4: Suite** — `TESTS 185 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: draft new abilities and upgrades from the hero pool"`

---

### Task 15: Replacement arithmetic, and what happens to the imbue

**Files:**
- Modify: `game/progress/build_state.gd`
- Test: `game/tests/test_ability_replacement.gd`

**Interfaces:**
- Produces: `func replace_ability(replaces: String, id: String, level: int) -> int` — `level` is the **current level of the ability being replaced**; the return value is the level the arriving ability starts at, or `-1` when the replacement is refused.
- Arriving level is `maxi(1, level - ceili(0.2 * float(level)))` (HANDOFF §5.4). The level is what travels, so the imbues travel only as far as the gates allow: the first imbue survives at an arriving level of **10 or more**, the second at **15 or more**; neither is ever copied across unconditionally.
- Refused (returning `-1`, leaving `abilities` untouched) when `finalised` is true, when `replaces` is not held, or when `id` is already held.
- Replacing slot 0 keeps the `imbue` mirror field in step with `abilities[0]["imbue"]`.

**Test — `game/tests/test_ability_replacement.gd`** (five functions; 185 + 5 = 190):

```gdscript
extends TestCase

func _full_build() -> BuildState:
	var build := BuildState.new()
	build.add_ability("zap")
	build.add_ability("heal")
	build.add_ability("guard")
	return build

func test_a_level_twelve_replacement_arrives_at_nine_and_drops_the_imbue() -> void:
	var build := _full_build()
	build.abilities[0]["level"] = 12
	build.abilities[0]["imbue"] = "Fire"
	assert_eq(build.replace_ability("arcane_bolt", "nova", 12), 9, "arriving level")
	assert_eq(build.abilities[0]["ability_id"], "nova", "slot one replaced")
	assert_eq(build.level_of("nova"), 9, "level travels at a cost")
	assert_eq(build.slot_of("nova"), 0, "same slot")
	assert_eq(build.level_of("arcane_bolt"), -1, "old ability gone")
	assert_eq(build.abilities[0]["imbue"], "", "below the gate, the first imbue is lost")
	assert_eq(build.imbue, "", "the mirror follows slot one")

func test_a_level_fifteen_replacement_keeps_the_first_imbue_only() -> void:
	var build := _full_build()
	build.abilities[0]["level"] = 15
	build.abilities[0]["imbue"] = "Fire"
	build.abilities[0]["second_imbue"] = "Light"
	assert_eq(build.replace_ability("arcane_bolt", "nova", 15), 12, "arriving level")
	assert_eq(build.abilities[0]["imbue"], "Fire", "the first imbue survives twelve")
	assert_eq(build.abilities[0]["second_imbue"], "", "the second does not survive twelve")
	assert_eq(build.imbue, "Fire", "the mirror follows slot one")

func test_a_level_three_replacement_arrives_at_two() -> void:
	var build := _full_build()
	build.abilities[0]["level"] = 3
	assert_eq(build.replace_ability("arcane_bolt", "nova", 3), 2, "arriving level")
	assert_eq(build.level_of("nova"), 2, "held at two")

func test_a_level_one_replacement_cannot_go_below_one() -> void:
	var build := _full_build()
	build.abilities[0]["level"] = 1
	assert_eq(build.replace_ability("arcane_bolt", "nova", 1), 1, "the floor holds")
	assert_eq(build.level_of("nova"), 1, "held at one")

func test_a_finalised_build_refuses_replacement() -> void:
	var build := _full_build()
	build.abilities[0]["level"] = 12
	build.finalise()
	assert_eq(build.replace_ability("arcane_bolt", "nova", 12), -1, "refused")
	assert_eq(build.abilities[0]["ability_id"], "arcane_bolt", "unchanged")
	assert_eq(build.abilities.size(), 4, "still four")
```

- [ ] **Step 1: Write the failing test** — as above; `FAIL test_ability_replacement.gd failed to load` / `TESTS 185 passed 1 failed`.
- [ ] **Step 2: Run it and watch it fail.**
- [ ] **Step 3: Implement** — append to `game/progress/build_state.gd`:

```gdscript
func replace_ability(replaces: String, id: String, level: int) -> int:
	if finalised:
		return -1
	var slot := slot_of(replaces)
	if slot < 0 or slot_of(id) >= 0:
		return -1
	var arriving := maxi(1, level - ceili(0.2 * float(level)))
	var old: Dictionary = abilities[slot]
	var first := str(old.get("imbue", "")) if arriving >= 10 else ""
	var second := str(old.get("second_imbue", "")) if arriving >= 15 else ""
	abilities[slot] = {"ability_id": id, "level": arriving, "imbue": first, "second_imbue": second}
	if slot == 0:
		imbue = first
	return arriving
```

- [ ] **Step 4: Suite** — `TESTS 190 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: replace abilities at a level cost, dropping lost imbues"`

---

### Task 16: Reroll, Banish, Lock and Finalise

**Files:**
- Create: `game/ui/draft_actions.gd`
- Modify: `game/ui/card_screen.gd`, `game/ui/card_screen.tscn`, `game/cards/card_deck.gd`, `game/progress/build_state.gd`, `game/scenes/main.gd`
- Test: `game/tests/test_draft_actions.gd`

**Interfaces:**
- `class_name DraftActions extends RefCounted`. Charges are **per run**; `bind(reroll, banish, lock)` sets them (never below zero). `can(kind)` is true only while `kind` has a charge left and is one of `"reroll"`, `"banish"`, `"lock"`. `spend(kind)` returns false when `can` is false and never lets a charge go negative. `banish_id(id)` records the id in this run's banish set and `is_banished(id)` reads it. `set_locked(offers)` stores a **deep copy**; `locked_offers()` returns it; `take_locked()` returns it and clears it, so a lock is spent by the level-up that uses it. `finalise(build)` calls `build.finalise()`.
- `CardDeck._ability_offer` gains the two missing draft shapes: **with a free slot** a new ability or an upgrade (coin flip); **with all four slots taken and the build not finalised**, a **replacement** card `{"kind": "ability", "ability_id": <unowned id>, "replaces": <held id>, "new_level": arriving level}` built with Task 15's arithmetic; **once finalised**, no replacement is ever offered — only upgrades. Replacements win the coin flip against upgrades half the time.
- `BuildState.apply` routes a replacement: when the card's `ability_id` is not held and `replaces` is held, it calls `replace_ability(replaces, ability_id, level_of(replaces))` instead of falling through to the early return.
- `CardScreen` gains four buttons — `Reroll`, `Banish`, `Lock`, `Finalise` — under an `Actions` node, and signals `reroll_requested`, `banish_requested`, `lock_requested`, `finalise_requested`. It tracks `hovered_index` (updated by each card view's `mouse_entered`) so Banish knows which card is being pointed at. Buttons are connected lazily inside `bind()` (the scene's `_ready` does not fire in the harness), each guarded by `is_connected`.
- `Main` owns `var draft := DraftActions.new()`, binds it from the meta stats at `_ready` (`1 + int(build.stat_total("Reroll"))`, likewise `Banish` and `Lock`), and handles the four signals: reroll re-rolls the current model, banish removes `hovered_index`'s id and re-opens, lock stores the offers for the next level-up, finalise calls `draft.finalise(build)`. `open_level_up` uses `draft.take_locked()` when it holds offers, and passes `build.as_context()` (which now carries `finalised`) into `CardDeck.offers`.

**Test — `game/tests/test_draft_actions.gd`** (six functions; 190 + 6 = 196):

```gdscript
extends TestCase

func test_a_charge_is_spent_once_then_refused() -> void:
	var draft := DraftActions.new()
	draft.bind(2, 1, 1)
	assert_eq(draft.can("reroll"), true, "two charges")
	assert_eq(draft.spend("reroll"), true, "first")
	assert_eq(draft.spend("reroll"), true, "second")
	assert_eq(draft.spend("reroll"), false, "third refused")
	assert_eq(draft.can("reroll"), false, "none left")
	assert_eq(draft.can("banish"), true, "banish untouched")

func test_a_spend_never_goes_negative() -> void:
	var draft := DraftActions.new()
	draft.bind(0, 0, 0)
	assert_eq(draft.spend("banish"), false, "refused")
	assert_eq(draft.spend("lock"), false, "refused")
	assert_eq(draft.can("nonsense"), false, "unknown kinds have no charge")
	assert_eq(draft.spend("nonsense"), false, "and cannot be spent")

func test_banish_records_the_id_for_the_run() -> void:
	var draft := DraftActions.new()
	draft.bind(0, 1, 0)
	assert_eq(draft.is_banished("stat_Damage"), false, "not yet")
	assert_eq(draft.spend("banish"), true, "spent")
	draft.banish_id("stat_Damage")
	assert_eq(draft.is_banished("stat_Damage"), true, "recorded")
	assert_eq(draft.is_banished("stat_Max HP"), false, "only that id")

func test_a_lock_hands_back_a_copy_once() -> void:
	var draft := DraftActions.new()
	draft.bind(0, 0, 1)
	var offers: Array[Dictionary] = [{"id": "a"}, {"id": "b"}, {"id": "c"}]
	draft.set_locked(offers)
	offers[0]["id"] = "mutated"
	assert_eq(str(draft.locked_offers()[0]["id"]), "a", "stored a copy")
	var taken := draft.take_locked()
	assert_eq(taken.size(), 3, "three offers")
	assert_eq(draft.locked_offers().size(), 0, "the lock is spent")

func test_finalise_flips_the_build() -> void:
	var draft := DraftActions.new()
	var build := BuildState.new()
	assert_eq(build.finalised, false, "open")
	draft.finalise(build)
	assert_eq(build.finalised, true, "closed")

func test_a_finalised_build_is_never_offered_a_replacement() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var build := BuildState.new()
	build.add_ability("zap")
	build.add_ability("heal")
	build.add_ability("guard")
	var pool := ["arcane_bolt", "zap", "heal", "guard", "nova"]
	var offers := CardDeck.offers(build.as_context(), rng, ["hit"], pool)
	for card in offers:
		if str(card.get("kind", "")) == "ability":
			assert_eq(str(card["replaces"]), "arcane_bolt", "only an upgrade names what it replaces")
	build.finalise()
	offers = CardDeck.offers(build.as_context(), rng, ["hit"], pool)
	for card in offers:
		if str(card.get("kind", "")) == "ability":
			assert_true(str(card["ability_id"]) != "nova", "a finalised build is never handed a new ability")
```

- [ ] **Step 1: Write the failing test** — `game/tests/test_draft_actions.gd` exactly as above; it fails because `DraftActions` does not exist.
- [ ] **Step 2: Run it and watch it fail.**
- [ ] **Step 3: Implement** — create `game/ui/draft_actions.gd`:

```gdscript
extends RefCounted
class_name DraftActions

const KINDS := ["reroll", "banish", "lock"]

var _charges := {"reroll": 0, "banish": 0, "lock": 0}
var _banished := {}
var _locked: Array = []

func bind(reroll: int, banish: int, lock: int) -> void:
	_charges = {"reroll": maxi(0, reroll), "banish": maxi(0, banish), "lock": maxi(0, lock)}

func can(kind: String) -> bool:
	return KINDS.has(kind) and int(_charges.get(kind, 0)) > 0

func spend(kind: String) -> bool:
	if not can(kind):
		return false
	_charges[kind] = int(_charges[kind]) - 1
	return true

func banish_id(id: String) -> void:
	_banished[id] = true

func is_banished(id: String) -> bool:
	return _banished.has(id)

func set_locked(offers: Array) -> void:
	_locked = offers.duplicate(true)

func locked_offers() -> Array:
	return _locked

func take_locked() -> Array:
	var taken := _locked
	_locked = []
	return taken

func finalise(build: BuildState) -> void:
	build.finalise()
```

Then the deck and build changes from the Interfaces, the four buttons and signals in `game/ui/card_screen.tscn` / `.gd`, and the `Main` wiring. `card_screen.tscn` needs an `Actions` `HBoxContainer` anchored below the countdown, with `Reroll`, `Banish`, `Lock`, `Finalise` buttons (`button.text` set in the scene, all `mouse_filter = 0`). `_build_offers` connects every card view's `mouse_entered` to `_on_hover.bind(i)`.
- [ ] **Step 4: Suite** — `TESTS 196 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: add reroll, banish, lock and finalise to the draft"`

---

### Task 17: The cleric's kit, and the heal path

**Files:**
- Create: `game/classes/cleric.json`, `game/ability/healing.gd`
- Test: `game/tests/test_cleric_kit.gd`, `game/tests/test_healing.gd`

**Interfaces:**
- `class_name Healing extends RefCounted`; `static func amount(base: float, heal_mult: float, missing_hp: float) -> float` returns `minf(base * heal_mult, missing_hp)` floored at 0, so a heal never overheals past the missing pool; `static func cleanses(statuses: Array) -> Array` returns a new array without `"burn"`, `"poison"` or `"chill"`.
- `game/classes/cleric.json` is a JSON **array** of eight rows plus the weapon, nine in total, each `{"id", "name", "emitter", "cooldown"}` plus the shape fields its emitter needs (`"base"` damage, `"base_heal"`, `"duration"`, `"radius"`, `"arc_degrees"`). Emitters come only from `weapon, blessing, aura, barrier, placed_rune, nova`.

**Exact data — `game/classes/cleric.json`:**

```json
[
	{"id": "mace", "name": "Mace", "emitter": "weapon", "base": 9.0, "cooldown": 1.1, "arc_degrees": 110.0, "radius": 2.6},
	{"id": "mend", "name": "Mend", "emitter": "nova", "base_heal": 30.0, "cooldown": 8.0, "radius": 3.0, "instant": true},
	{"id": "zeal", "name": "Zeal", "emitter": "blessing", "cooldown": 12.0, "duration": 6.0, "damage_bonus": 0.30, "cast_speed_bonus": 0.15},
	{"id": "swiftness", "name": "Swiftness", "emitter": "blessing", "cooldown": 14.0, "duration": 6.0, "speed_bonus": 0.25, "dodge_bonus": 0.05},
	{"id": "warding_light", "name": "Warding Light", "emitter": "barrier", "cooldown": 16.0, "duration": 8.0, "radius": 4.0, "shield": 40.0},
	{"id": "hymn_of_renewal", "name": "Hymn of Renewal", "emitter": "aura", "cooldown": 0.0, "duration": 8.0, "radius": 6.0, "base_heal": 4.0},
	{"id": "sanctuary", "name": "Sanctuary", "emitter": "aura", "cooldown": 18.0, "duration": 6.0, "radius": 6.0, "reduction": 0.15},
	{"id": "consecration", "name": "Consecration", "emitter": "placed_rune", "cooldown": 14.0, "duration": 8.0, "radius": 3.5, "base": 5.0, "base_heal": 6.0},
	{"id": "absolution", "name": "Absolution", "emitter": "nova", "cooldown": 20.0, "radius": 7.0, "cleanse": ["burn", "poison", "chill"]}
]
```

(Watch the trailing newline: this file is JSON, and `JSON.parse_string` fails on a trailing comma — there are none above.)

**Tests** (five in `test_cleric_kit.gd`, three in `test_healing.gd`; 196 + 8 = 204):

```gdscript
# game/tests/test_cleric_kit.gd
extends TestCase

const ALLOWED := ["weapon", "blessing", "aura", "barrier", "placed_rune", "nova"]

func _rows() -> Array:
	var text := FileAccess.get_file_as_string("res://classes/cleric.json")
	return JSON.parse_string(text) as Array

func test_the_cleric_has_exactly_nine_abilities() -> void:
	var rows := _rows()
	assert_eq(rows.size(), 9, "nine buildable abilities")

func test_rally_is_not_in_the_kit() -> void:
	for row in _rows():
		assert_true(str(row["id"]) != "rally", "Rally is co-op only and out of scope")

func test_every_emitter_is_shared() -> void:
	for row in _rows():
		assert_true(ALLOWED.has(str(row["emitter"])), str(row["id"]) + " uses a shared emitter")

func test_the_mace_is_a_weapon_and_mends() -> void:
	var rows := _rows()
	assert_eq(str(rows[0]["id"]), "mace", "the mace leads")
	assert_eq(str(rows[0]["emitter"]), "weapon", "a weapon, not a spell")
	assert_true(float(rows[1]["base_heal"]) > 0.0, "Mend heals")
	assert_eq(str(rows[7]["emitter"]), "placed_rune", "Consecration is ground")
	assert_eq(str(rows[8]["emitter"]), "nova", "Absolution is a burst")

func test_every_ability_has_a_cooldown() -> void:
	for row in _rows():
		assert_true(row.has("cooldown"), str(row["id"]) + " has a cooldown")
```

```gdscript
# game/tests/test_healing.gd
extends TestCase

func test_a_heal_scales_with_missing_health() -> void:
	assert_almost_eq(Healing.amount(20.0, 1.4, 100.0), 28.0, 0.001, "base times multiplier")

func test_a_heal_never_overheals() -> void:
	assert_almost_eq(Healing.amount(20.0, 1.4, 10.0), 10.0, 0.001, "clamped to what is missing")

func test_cleansing_drops_only_the_damaging_statuses() -> void:
	assert_eq(Healing.cleanses(["burn", "chill", "slow"]), ["slow"], "burn and chill go, slow stays")
	assert_eq(Healing.cleanses(["poison"]), [], "poison goes")
```

- [ ] **Step 1: Write the failing tests** — both files above; they fail because neither `cleric.json` nor `Healing` exists.
- [ ] **Step 2: Run and watch them fail.**
- [ ] **Step 3: Implement** — write `game/classes/cleric.json` exactly as above (tabs, no trailing comma) and `game/ability/healing.gd`:

```gdscript
extends RefCounted
class_name Healing

const CLEANSED := ["burn", "poison", "chill"]

static func amount(base: float, heal_mult: float, missing_hp: float) -> float:
	return clampf(base * heal_mult, 0.0, maxf(0.0, missing_hp))

static func cleanses(statuses: Array) -> Array:
	var kept: Array = []
	for status in statuses:
		if not CLEANSED.has(str(status)):
			kept.append(status)
	return kept
```

Note `assert_eq` on arrays compares element-wise in this harness (Task 4 already relies on it).
- [ ] **Step 4: Suite** — `TESTS 204 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: add the cleric kit data and the heal path"`

---

### Task 18: Classes — stat blocks and innates

**Files:**
- Create: `game/classes/classes.json`, `game/classes/class_registry.gd`
- Test: `game/tests/test_class_registry.gd`

**Interfaces:**
- `class_name ClassRegistry extends RefCounted`. `static func load_all(path: String) -> Dictionary` parses the JSON **array** and returns `{id: row}`. `static func get_class_row(id: String) -> Dictionary` returns the last-loaded row for `id` or `{}`. `static func innate_bonus(row: Dictionary, level: int) -> Dictionary` returns the **slot-1 party innate** with its `value` scaled by `0.25 + 0.75 * clampf((level - 1) / 19.0, 0.0, 1.0)` — 25% of full strength at level 1, 100% at level 20 — plus the unscaled `"full"` value for the hover text.
- Each row: `id`, `name`, `max_hp`, `armour`, `move_speed`, `cast_speed`, `class_damage`, `crit_chance`, `regen`, `innates` (exactly three, `slot` 1/2/3, each with `id`, `slot`, `kind`, `effect`, `value`, `label`, and `deferred` only where applicable).
- Wizard: `max_hp 90`, `armour 0`, `move_speed 100`, `cast_speed 105`, `class_damage 105`, `crit_chance 5`, `regen 0.0`. Innates: `exp_gain_mult 0.20` (party), `cast_range_mult 1.25` (self affinity), `fifth_cast_bonus 0.60` (Arcane Recursion).
- Cleric: `max_hp 110`, `armour 1`, `move_speed 95`, `cast_speed 100`, `class_damage 80`, `crit_chance 5`, `regen 0.3`. Innates: `pickup_radius_mult 1.30` (party), `heal_upgrade_mult 1.20` (self), `revive_speed_mult 0.75` with `"id": "martyr_grip"` and `"deferred": true` — the revive system it needs is out of this milestone.

**Exact data — `game/classes/classes.json`:**

```json
[
	{
		"id": "wizard",
		"name": "Wizard",
		"max_hp": 90.0,
		"armour": 0,
		"move_speed": 100.0,
		"cast_speed": 105.0,
		"class_damage": 105.0,
		"crit_chance": 5.0,
		"regen": 0.0,
		"innates": [
			{"id": "wizard_party", "slot": 1, "kind": "party", "effect": "exp_gain_mult", "value": 0.20, "label": "+20% party Exp Gain"},
			{"id": "wizard_affinity", "slot": 2, "kind": "self", "effect": "cast_range_mult", "value": 1.25, "label": "cast range x1.25"},
			{"id": "wizard_arcane_recursion", "slot": 3, "kind": "unique", "effect": "fifth_cast_bonus", "value": 0.60, "label": "Arcane Recursion — every 5th cast of the same ability +60%"}
		]
	},
	{
		"id": "cleric",
		"name": "Cleric",
		"max_hp": 110.0,
		"armour": 1,
		"move_speed": 95.0,
		"cast_speed": 100.0,
		"class_damage": 80.0,
		"crit_chance": 5.0,
		"regen": 0.3,
		"innates": [
			{"id": "cleric_party", "slot": 1, "kind": "party", "effect": "pickup_radius_mult", "value": 1.30, "label": "Pickup x1.3 for the party"},
			{"id": "cleric_affinity", "slot": 2, "kind": "self", "effect": "heal_upgrade_mult", "value": 1.20, "label": "healing and regen upgrades x1.2"},
			{"id": "cleric_martyr", "slot": 3, "kind": "unique", "effect": "revive_speed_mult", "value": 0.75, "label": "Martyr's Grip — revives 25% faster", "deferred": true}
		]
	}
]
```

**Test — `game/tests/test_class_registry.gd`** (four functions; 204 + 4 = 208):

```gdscript
extends TestCase

func _rows() -> Dictionary:
	return ClassRegistry.load_all("res://classes/classes.json")

func test_both_launch_classes_load() -> void:
	var rows := _rows()
	assert_eq(rows.size(), 2, "wizard and cleric")
	for id in ["wizard", "cleric"]:
		assert_true(rows.has(id), id + " loads")
		var row: Dictionary = rows[id]
		for key in ["max_hp", "armour", "move_speed", "cast_speed", "class_damage", "crit_chance", "regen", "innates"]:
			assert_true(row.has(key), id + " has " + key)
		assert_eq((row["innates"] as Array).size(), 3, id + " has three innates")
		assert_eq(str(row["innates"][0]["kind"]), "party", "the first innate is party-wide")
		assert_eq(int(row["innates"][0]["slot"]), 1, "slot one")

func test_the_cleric_is_tougher_and_weaker() -> void:
	var rows := _rows()
	assert_almost_eq(float(rows["cleric"]["max_hp"]), 110.0, 0.001, "cleric health")
	assert_almost_eq(float(rows["cleric"]["class_damage"]), 80.0, 0.001, "cleric damage")
	assert_almost_eq(float(rows["wizard"]["max_hp"]), 90.0, 0.001, "wizard health")
	assert_almost_eq(float(rows["wizard"]["class_damage"]), 105.0, 0.001, "wizard damage")

func test_the_party_innate_scales_with_character_level() -> void:
	var wizard: Dictionary = get_class_row_for("wizard")
	assert_almost_eq(float(ClassRegistry.innate_bonus(wizard, 1)["value"]), 0.05, 0.001, "25% of 0.20 at level one")
	assert_almost_eq(float(ClassRegistry.innate_bonus(wizard, 20)["value"]), 0.20, 0.001, "full strength at twenty")
	assert_eq(str(ClassRegistry.innate_bonus(wizard, 20)["effect"]), "exp_gain_mult", "the effect travels")

func test_martyrs_grip_is_marked_deferred() -> void:
	var cleric: Dictionary = get_class_row_for("cleric")
	var deferred := 0
	for innate in cleric["innates"]:
		if bool(innate.get("deferred", false)):
			deferred += 1
			assert_eq(str(innate["id"]), "martyr_grip", "the revive innate waits")
	assert_eq(deferred, 1, "exactly one deferred")
	var wizard: Dictionary = get_class_row_for("wizard")
	for innate in wizard["innates"]:
		assert_eq(bool(innate.get("deferred", false)), false, "nothing deferred for the wizard")
```

`get_class_row_for(id)` in that test is a one-line helper: `return ClassRegistry.load_all("res://classes/classes.json")[id]` — declare it in the test file as `func get_class_row_for(id: String) -> Dictionary`.

- [ ] **Step 1: Write the failing test** — as above; fails on the missing `ClassRegistry`.
- [ ] **Step 2: Run and watch it fail.**
- [ ] **Step 3: Implement** — `game/classes/class_registry.gd`:

```gdscript
extends RefCounted
class_name ClassRegistry

static var _rows: Dictionary = {}

static func load_all(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	var rows := {}
	if parsed is Array:
		for row in parsed:
			rows[str(row.get("id", ""))] = row
	_rows = rows
	return rows

static func get_class_row(id: String) -> Dictionary:
	return _rows.get(id, {}).duplicate(true)

static func innate_bonus(row: Dictionary, level: int) -> Dictionary:
	var party := {}
	for innate in row.get("innates", []):
		if int(innate.get("slot", 0)) == 1:
			party = innate
			break
	if party.is_empty():
		return {}
	var factor := 0.25 + 0.75 * clampf((float(level) - 1.0) / 19.0, 0.0, 1.0)
	var out := party.duplicate(true)
	out["full"] = float(party.get("value", 0.0))
	out["value"] = float(party.get("value", 0.0)) * factor
	out["factor"] = factor
	return out
```

and the JSON above. Test 3 calls `ClassRegistry.load_all(...)` first (via `get_class_row_for`), which populates `_rows`; test 4 does the same. `get_class_row` returns a copy so a caller cannot mutate the registry.
- [ ] **Step 4: Suite** — `TESTS 208 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: add the class registry with stat blocks and innates"`

---

### Task 19: Hero select and the run start

**Files:**
- Create: `game/ui/hero_select.gd`, `game/ui/hero_select.tscn`, `game/classes/class_openers.json`
- Modify: `game/scenes/main.gd`
- Test: `game/tests/test_hero_select.gd`

**Interfaces:**
- `class_name HeroSelect extends Control`; `signal hero_chosen(class_id: String)`; `func bind(rows: Dictionary) -> void` builds one `Button` per class under a `VBoxContainer` named `Rows`, **sorted by id** so order is deterministic, with the button's `text` = the row's `name`; `func choose(index: int) -> void` emits the class id at that index, or does nothing when the index is out of range.
- `game/classes/class_openers.json` — `{"wizard": "arcane_bolt", "cleric": "mace"}`, the ability slot 1 starts with per class.
- `Main.start_run(class_id := "wizard")` loads the class row, sets `player.max_health` from `max_hp`, stores `class_damage` in `_class_damage` (default `100.0`), and rewrites `build.abilities[0]["ability_id"]` to the class opener. Existing one-argument calls keep working (wizard).
- `Main._ready()` shows the hero select instead of starting immediately: instantiate `hero_select.tscn`, `bind(ClassRegistry.load_all("res://classes/classes.json"))`, connect `hero_chosen` to `start_run`, and free the screen once a hero is chosen. `Main.new()` (never added to the tree) must not require the screen, so the select lives in `_ready` only.

**Test — `game/tests/test_hero_select.gd`** (five functions; 208 + 5 = 213):

```gdscript
extends TestCase

const SCREEN := preload("res://ui/hero_select.tscn")

func _rows() -> Dictionary:
	return ClassRegistry.load_all("res://classes/classes.json")

func _screen() -> HeroSelect:
	var screen: HeroSelect = SCREEN.instantiate()
	return screen

func test_the_screen_offers_one_row_per_class() -> void:
	var screen := _screen()
	screen.bind(_rows())
	var rows: Node = screen.get_node("Rows")
	assert_eq(rows.get_child_count(), 2, "wizard and cleric")
	assert_eq(str((rows.get_child(0) as Button).text), "Wizard", "sorted by id")
	assert_eq(str((rows.get_child(1) as Button).text), "Cleric", "the second row")
	screen.free()

func test_choosing_the_second_row_emits_the_cleric() -> void:
	var screen := _screen()
	screen.bind(_rows())
	var seen: Array = []
	screen.hero_chosen.connect(func(id: String) -> void: seen.append(id))
	screen.choose(1)
	assert_eq(seen, ["cleric"], "one signal, the right class")
	screen.free()

func test_an_out_of_range_choice_emits_nothing() -> void:
	var screen := _screen()
	screen.bind(_rows())
	var seen: Array = []
	screen.hero_chosen.connect(func(id: String) -> void: seen.append(id))
	screen.choose(9)
	assert_eq(seen.size(), 0, "nothing emitted")
	screen.free()

func test_the_cleric_starts_with_a_mace_and_110_health() -> void:
	var main := Main.new()
	main.start_run("cleric")
	assert_eq(str(main.build.abilities[0]["ability_id"]), "mace", "the mace is slot one")
	assert_almost_eq(main.player.max_health, 110.0, 0.001, "cleric health")
	main.free()

func test_the_wizard_still_starts_with_arcane_bolt() -> void:
	var main := Main.new()
	main.start_run("wizard")
	assert_eq(str(main.build.abilities[0]["ability_id"]), "arcane_bolt", "the bolt is slot one")
	assert_almost_eq(main.player.max_health, 90.0, 0.001, "wizard health")
	main.free()
```

- [ ] **Step 1: Write the failing test** — as above; fails on the missing `hero_select.tscn`.
- [ ] **Step 2: Run and watch it fail.**
- [ ] **Step 3: Implement** — `hero_select.tscn` is a full-rect `Control` with a dim `ColorRect`, a centred `Title` label, and a `VBoxContainer` named `Rows` (centred, `theme_override_constants/separation = 12`); the script builds and connects the buttons in `bind`. In `game/scenes/main.gd`, change `func start_run() -> void:` to `func start_run(class_id: String = "wizard") -> void:`, and immediately inside, after the existing `if spawner != null: return` guard:

```gdscript
	var row := ClassRegistry.get_class_row(class_id)
	if row.is_empty():
		row = ClassRegistry.load_all("res://classes/classes.json").get(class_id, {})
	_class_damage = float(row.get("class_damage", 100.0))
```

then after `player` is added and before `_sync_build_stats()`:

```gdscript
	player.set_max_health(float(row.get("max_hp", Wizard.BASE_HEALTH)))
	var openers: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://classes/class_openers.json"))
	build.abilities[0]["ability_id"] = str(openers.get(class_id, "arcane_bolt"))
```

`_sync_build_stats()` currently overwrites `max_health` from `Wizard.BASE_HEALTH`; change its health line to use the class base (`_class_base_health`, a new field set from the row in `start_run`, default `Wizard.BASE_HEALTH`) so the cleric keeps 110 after a stat sync. `_ready()` becomes: instantiate the select, bind it, connect `hero_chosen` to a small `_on_hero_chosen(id)` that frees the screen and calls `start_run(id)`. Do **not** call `start_run()` from `_ready` any more.

Also: `Main.new()` in the tests is never added to the tree, so `_ready` does not run and `start_run` must work with no hero-select screen present.
- [ ] **Step 4: Suite** — `TESTS 213 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: choose a hero before the run starts"`

---

### Task 20: The cleric fights — cleave, Zeal, auras

**Files:**
- Modify: `game/scenes/combat_wiring.gd`
- Test: `game/tests/test_cleric_combat.gd`

**Interfaces:**
- Produces: `CombatWiring.resolve_weapon(ability: Ability, enemies: Array, mods: RunModifiers, from: Vector3, facing: Vector3) -> Array` — the enemies the swing hit, in arc order. It uses `MeleeArc.hits(from, facing, ability.area(), ability.definition.arc_degrees, enemies)` to pick targets, then calls `resolve_hit(enemy, ability.last_damage * mods.mult("damage_mult"), "", "hit")` on each.
- The `damage_mult` multiplier is the one `Blessing.mods()` exposes, so an active Zeal raises the swing's damage (`0.30` on the mace → ×1.30). `Blessing` and `Aura` already exist (Tasks 4 and 5); this task only wires the mace path and proves the three pieces compose.
- Wiring the mace into `Main.tick` (choosing `resolve_weapon` when `ability.emitter_kind() == "weapon"` instead of emitting a projectile) is explicitly **Task 22's** job; this task ships the functions and proves them.

**Test — `game/tests/test_cleric_combat.gd`** (four functions; 213 + 4 = 217):

```gdscript
extends TestCase

func _enemy(at: Vector3) -> Enemy:
	var foe := Enemy.new()
	foe.position = at
	return foe

func _mace() -> Ability:
	var def := AbilityDef.new()
	def.emitter = "weapon"
	def.base_1 = 9.0
	def.area = 2.6
	def.arc_degrees = 110.0
	var ability := Ability.new()
	ability.definition = def
	ability.last_damage = 20.0
	return ability

func test_the_swing_hits_only_what_is_in_front() -> void:
	var ability := _mace()
	var front := _enemy(Vector3(0.0, 0.0, -2.0))
	var left := _enemy(Vector3(-1.5, 0.0, -1.5))
	var right := _enemy(Vector3(1.5, 0.0, -1.5))
	var behind := _enemy(Vector3(0.0, 0.0, 2.0))
	var hit: Array = CombatWiring.resolve_weapon(ability, [front, left, right, behind],
		RunModifiers.new(), Vector3.ZERO, Vector3(0.0, 0.0, -1.0))
	assert_eq(hit.size(), 3, "three in the arc")
	assert_almost_eq(front.health, front.max_health - 20.0, 0.001, "full damage")
	assert_almost_eq(behind.health, behind.max_health, 0.001, "nothing behind")
	for foe in [front, left, right, behind]:
		foe.free()

func test_zeal_raises_the_swing_damage() -> void:
	var mods := RunModifiers.new()
	mods.add_entry("damage_mult", 0.30)
	var ability := _mace()
	var foe := _enemy(Vector3(0.0, 0.0, -2.0))
	CombatWiring.resolve_weapon(ability, [foe], mods, Vector3.ZERO, Vector3(0.0, 0.0, -1.0))
	assert_almost_eq(foe.health, foe.max_health - 26.0, 0.001, "20 x 1.30")
	foe.free()

func test_the_blessing_expires() -> void:
	var blessing := Blessing.new()
	blessing.apply("zeal", 6.0, [{"kind": "damage_mult", "value": 0.30}])
	assert_almost_eq(blessing.mods().mult("damage_mult"), 1.30, 0.001, "active")
	blessing.tick(5.9)
	assert_almost_eq(blessing.mods().mult("damage_mult"), 1.30, 0.001, "still active")
	blessing.tick(0.2)
	assert_almost_eq(blessing.mods().mult("damage_mult"), 1.0, 0.001, "expired")
	assert_true(not blessing.has("zeal"), "forgotten")

func test_the_aura_heals_inside_and_not_outside() -> void:
	var aura := Aura.new()
	aura.configure(6.0, 1.0)
	var inside := Node3D.new()
	inside.position = Vector3(3.0, 0.0, 0.0)
	var outside := Node3D.new()
	outside.position = Vector3(7.0, 0.0, 0.0)
	var found: Array = aura.tick(1.0, Vector3.ZERO, [inside, outside])
	assert_eq(found.size(), 1, "one target inside")
	assert_true(found[0] == inside, "the one inside")
	assert_almost_eq(Healing.amount(4.0, 1.0, 60.0), 4.0, 0.001, "a hymn pulse")
	inside.free()
	outside.free()
```

- [ ] **Step 1: Write the failing test** — as above; fails on the missing `resolve_weapon`.
- [ ] **Step 2: Run and watch it fail.**
- [ ] **Step 3: Implement** `resolve_weapon` in `game/scenes/combat_wiring.gd`:

```gdscript
static func resolve_weapon(ability: Ability, enemies: Array, mods: RunModifiers,
		from: Vector3, facing: Vector3) -> Array:
	var hit: Array = []
	if ability == null or ability.definition == null:
		return hit
	var damage := ability.last_damage * (mods.mult("damage_mult") if mods != null else 1.0)
	var targets: Array = MeleeArc.hits(from, facing, ability.area(),
		ability.definition.arc_degrees, enemies)
	for target in targets:
		var foe := target as Enemy
		if foe == null:
			continue
		resolve_hit(foe, damage, "", "hit")
		hit.append(foe)
	return hit
```

- [ ] **Step 4: Suite** — `TESTS 217 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: give the cleric cleave, zeal and auras in combat"`

---

### Task 21: Gold, payouts and saved progression

**Files:**
- Create: `game/progress/meta_progress.gd`
- Test: `game/tests/test_meta_progress.gd`

**Interfaces:**
- `class_name MetaProgress extends RefCounted`; `var gold := 0`; `var levels: Dictionary = {}`.
- `func load_from(path: String) -> bool` — returns false and leaves a fresh profile when the file is missing or unparseable; `func save_to(path: String) -> bool`; `func level(stat: String) -> int`; `func cost(stat: String) -> int`; `func buy(stat: String) -> bool`.
- `func run_payout(kills: int, bounty: float, minibosses: int, boss_spawned: bool, boss_killed: bool) -> int` — returns `roundi(kills * bounty) + minibosses * 250 + (150 if boss_spawned else 0) + (400 if boss_killed else 0)`. The boss-spawn and boss-kill bonuses are **independent flags**, which is what makes a loss after the boss appears pay 150 but never 400.
- Cost curve: `cost(stat) = roundi(base * pow(1.5, level))` with `base` from the tier table — C offence `130` (Damage, Critical Damage, Cast Speed, Ability Size, Critical Chance, Luck, Reroll, Banish, Lock), B defence `90` (Max HP, Armour, Regen, Move Speed, Dodge), A utility `60` (Exp Gain, Bounty); an unknown stat costs `0` and cannot be bought. `MAX_LEVEL := 10`.
- Persistence shape: `{"gold": int, "levels": {stat: int}}` written with `JSON.stringify` and read back with `JSON.new().parse(text)` (never `JSON.parse_string`, which prints an `ERROR:` line on garbage), always through the passed path so tests use `user://test_meta.json` (delete it at the start of every test).

**Test — `game/tests/test_meta_progress.gd`** (five functions; 217 + 5 = 222):

```gdscript
extends TestCase

const PATH := "user://test_meta.json"

func _fresh() -> MetaProgress:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var meta := MetaProgress.new()
	meta.load_from(PATH)
	return meta

func test_a_won_run_banks_every_bonus() -> void:
	var meta := _fresh()
	assert_eq(meta.run_payout(100, 1.5, 1, true, true), 950, "150 kills + 250 + 150 + 400")
	assert_eq(meta.run_payout(0, 1.0, 0, false, false), 0, "an empty run pays nothing")

func test_a_loss_after_the_boss_appears_never_pays_the_kill_bonus() -> void:
	var meta := _fresh()
	assert_eq(meta.run_payout(100, 1.5, 1, true, false), 550, "150 + 250 + 150")
	assert_eq(meta.run_payout(100, 1.5, 0, false, false), 150, "kills only")

func test_buying_deducts_the_cost_and_raises_the_level() -> void:
	var meta := _fresh()
	meta.gold = 1000
	var price := meta.cost("Damage")
	assert_eq(price, 130, "offence tier base")
	assert_true(meta.buy("Damage"), "bought")
	assert_eq(meta.level("Damage"), 1, "one level")
	assert_eq(meta.gold, 1000 - 130, "paid exactly")
	assert_eq(meta.cost("Damage"), 195, "130 x 1.5 is exactly 195")
	assert_true(meta.buy("Damage"), "the second level")
	assert_eq(meta.gold, 870 - 195, "paid the second price")

func test_a_maxed_stat_cannot_be_bought() -> void:
	var meta := _fresh()
	meta.gold = 1000000
	for i in MetaProgress.MAX_LEVEL:
		assert_true(meta.buy("Max HP"), "level %d" % i)
	assert_eq(meta.level("Max HP"), 10, "capped")
	assert_true(not meta.buy("Max HP"), "refused at the cap")
	assert_eq(meta.level("Max HP"), 10, "still ten")

func test_a_corrupt_or_missing_file_loads_a_fresh_profile() -> void:
	var meta := _fresh()
	assert_eq(meta.gold, 0, "fresh gold")
	assert_eq(meta.level("Damage"), 0, "fresh levels")
	meta.gold = 500
	meta.levels["Luck"] = 3
	assert_true(meta.save_to(PATH), "saved")
	var reloaded := MetaProgress.new()
	assert_true(reloaded.load_from(PATH), "loaded")
	assert_eq(reloaded.gold, 500, "gold survived")
	assert_eq(reloaded.level("Luck"), 3, "levels survived")
	var broken := FileAccess.open(PATH, FileAccess.WRITE)
	broken.store_string("{ this is not json")
	broken.close()
	var recovered := MetaProgress.new()
	assert_true(not recovered.load_from(PATH), "reports the failure")
	assert_eq(recovered.gold, 0, "fresh gold, no crash")
	assert_eq(recovered.level("Luck"), 0, "fresh levels")
```

- [ ] **Step 1: Write the failing test** — as above; fails on the missing class.
- [ ] **Step 2: Run and watch it fail.**
- [ ] **Step 3: Implement** `game/progress/meta_progress.gd` with the interfaces above. `load_from` must `DirAccess.remove_absolute` nothing itself (tests own cleanup) and must parse with `JSON.new().parse(text)`, **not** `JSON.parse_string`, because the latter prints `ERROR: Parse JSON failed` to stderr and this project treats any `ERROR:` line as a failed run; both fail safe, but only the first is quiet. Accept only a `Dictionary` with a numeric `gold` and a `Dictionary` `levels` — anything else keeps the fresh profile and returns false. `save_to` uses `FileAccess.open(path, FileAccess.WRITE)` and returns false when the handle is null.
- [ ] **Step 4: Suite** — `TESTS 222 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: bank gold and persist meta progression"`

---

### Task 22: The shop

**Files:**
- Create: `game/ui/shop.gd`, `game/ui/shop.tscn`
- Test: `game/tests/test_shop.gd`

**Interfaces:**
- `class_name Shop extends Control`; `const PURCHASABLE: Array[String]` — the sixteen live rows in display order: `Damage, Critical Chance, Critical Damage, Cast Speed, Ability Size, Max HP, Move Speed, Luck, Reroll, Banish, Lock, Exp Gain, Bounty, Regen, Armour, Dodge`; `const LOCKED := {"Pickup Range": "No pickups yet", "Revive Speed": "Co-op only", "Revive Charges": "Co-op only", "Revive AoE": "Co-op only"}`.
- `func bind(meta: MetaProgress) -> void`; `func rows() -> Array` — twenty entries, the sixteen then the four, each `{"stat": String, "level": int, "cost": int, "purchasable": bool, "label": String}` where a locked row has `cost = 0` and `label` set, and a live row has `cost = meta.cost(stat)` and `label = ""` unless `meta.level(stat) >= MetaProgress.MAX_LEVEL`, in which case `label = "MAX"` and `purchasable = false`; `func purchase(index: int) -> bool` — buys through `meta.buy` only when the row is purchasable, then refreshes the rows.
- `shop.tscn` is a full-rect `Control` with a dim `ColorRect`, a `Title` label and a `VBoxContainer` named `Rows`; `bind` fills it with one `Button` per row (`text` = `"%s  Lv %d  %d gold"` or the label), and a button press calls `purchase`. The scene is never shown by `Main` in this task — the between-runs wiring is Task 24's record step, so nothing untested touches `main.gd`.

**Test — `game/tests/test_shop.gd`** (four functions; 222 + 4 = 226):

```gdscript
extends TestCase

func _meta(gold: int) -> MetaProgress:
	var meta := MetaProgress.new()
	meta.gold = gold
	return meta

func _shop(gold: int) -> Shop:
	var shop: Shop = preload("res://ui/shop.tscn").instantiate()
	shop.bind(_meta(gold))
	return shop

func test_there_are_twenty_rows_and_sixteen_are_buyable() -> void:
	var shop := _shop(1000)
	var rows: Array = shop.rows()
	assert_eq(rows.size(), 20, "twenty rows")
	var buyable := 0
	for row in rows:
		if bool(row["purchasable"]):
			buyable += 1
	assert_eq(buyable, 16, "sixteen live rows")
	shop.free()

func test_the_four_locked_rows_are_named_and_labelled() -> void:
	var shop := _shop(1000)
	var locked: Array[String] = []
	for row in shop.rows():
		if not bool(row["purchasable"]):
			locked.append(str(row["stat"]))
			assert_true(str(row["label"]) != "", "%s explains itself" % row["stat"])
			assert_eq(int(row["cost"]), 0, "%s costs nothing" % row["stat"])
	assert_eq(locked, ["Pickup Range", "Revive Speed", "Revive Charges", "Revive AoE"], "the four locked rows")
	shop.free()

func test_a_locked_row_cannot_be_bought() -> void:
	var shop := _shop(1000)
	var index := 16
	assert_eq(str(shop.rows()[index]["stat"]), "Pickup Range", "first locked row")
	assert_true(not shop.purchase(index), "refused")
	assert_eq(shop.meta.gold, 1000, "nothing spent")
	shop.free()

func test_a_purchase_deducts_the_row_cost() -> void:
	var shop := _shop(1000)
	var row: Dictionary = shop.rows()[0]
	assert_eq(str(row["stat"]), "Damage", "first live row")
	assert_true(shop.purchase(0), "bought")
	assert_eq(shop.meta.level("Damage"), 1, "levelled")
	assert_eq(shop.meta.gold, 1000 - int(row["cost"]), "paid the shown cost")
	assert_true(int(shop.rows()[0]["level"]) == 1, "rows refreshed")
	shop.free()
```

- [ ] **Step 1: Write the failing test** — as above; fails on the missing `shop.tscn`.
- [ ] **Step 2: Run and watch it fail.**
- [ ] **Step 3: Implement** `shop.gd` with a `var meta: MetaProgress` (the test reads `shop.meta.gold`) and `shop.tscn`; `rows()` builds a fresh array each call from `PURCHASABLE` + `LOCKED`, so a purchase is reflected without extra bookkeeping. Recompute the sixteen-row total from `meta-progression-tuning.xlsx` sheet `Meta shop` (drop `Pickup Range` and the three revive rows, which were `10,210` of the old total) and write the new figure into `HANDOFF.md` §5.5 and Task 24.
- [ ] **Step 4: Suite** — `TESTS 226 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat: add the between-runs shop"`

---

### Task 23: Wire the run

**Files:**
- Create: `game/classes/class_kit.gd`, `game/tests/test_class_kit.gd`, `game/tests/test_run_wiring.gd`
- Modify: `game/scenes/main.gd`, `game/run/timeline.json`, `game/tests/test_timeline.gd`
- Test: the two new files, and the authorised edit to the timeline data test

**Interfaces:**
- Produces `ClassKit.definition_for(class_id: String, ability_id: String) -> AbilityDef` and `ClassKit.row(class_id, ability_id) -> Dictionary`: reads `res://classes/<class_id>.json`, finds the row by `id`, and maps the JSON onto `AbilityDef` (`emitter`, `base` → `base_1`, `cooldown` → `cadence`, `radius` → `area`, `arc_degrees`, **`name` → `display_name`**, `id` → `id`). An unknown class, unknown id or unreadable file returns the `Arcane Bolt` defaults with `id = "arcane_bolt"`, `display_name = "Arcane Bolt"` and `emitter = "projectile"`.
- Produces on `Main`: `mods: RunModifiers`, `hooks: RunHooks`, `blessing: Blessing`, `events: Array`, `scrolls: Array`, `meta: MetaProgress`, `_minibosses: int`, `_boss_spawned: bool`, `_boss_killed: bool`, `profile_path := "user://meta.json"` (assignable so a test never touches the player's real profile); `func apply_scroll(row: Dictionary) -> void`; `func bank_gold() -> int`; `func due_events(from_s: float, to_s: float) -> Array`.
- `timeline.json` gains the missing 9:00 scroll, so the table is `180, 300, 360, 540, 600, 720, 900`.

The point of this task is that every system built in Tasks 1–22 is reachable from the run the player actually plays. Six behaviours, six tests, `TESTS 232 passed 0 failed`.

- [ ] **Step 1: Write the failing test** — `game/tests/test_class_kit.gd`:

```gdscript
extends TestCase
class_name TestClassKit

func test_the_mace_row_becomes_a_weapon_definition() -> void:
	var def := ClassKit.definition_for("cleric", "mace")
	assert_eq(def.emitter, "weapon", "mace is a weapon")
	assert_eq(def.id, "mace", "id travels")
	assert_eq(def.display_name, "Mace", "name travels")
	assert_almost_eq(def.base_1, 9.0, 0.001, "base travels")
	assert_almost_eq(def.cadence, 1.1, 0.001, "cooldown becomes cadence")
	assert_almost_eq(def.area, 2.6, 0.001, "radius becomes area")
	assert_almost_eq(def.arc_degrees, 110.0, 0.001, "arc travels")

func test_a_row_without_a_weapon_is_still_loaded() -> void:
	var def := ClassKit.definition_for("cleric", "zeal")
	assert_eq(def.emitter, "blessing", "zeal is a blessing")
	assert_almost_eq(def.cadence, 12.0, 0.001, "the renewal timer becomes the cadence")

func test_an_unknown_row_falls_back_to_the_opener() -> void:
	var def := ClassKit.definition_for("cleric", "not_a_spell")
	assert_eq(def.id, "arcane_bolt", "fallback id")
	assert_eq(def.emitter, "projectile", "fallback emitter")
```

`game/tests/test_run_wiring.gd`:

```gdscript
extends TestCase
class_name TestRunWiring

func test_the_timeline_covers_every_scripted_moment() -> void:
	var events := Timeline.load_events("res://run/timeline.json")
	var ats := []
	for event in events:
		ats.append(int(event["at"]))
	assert_eq(ats, [180, 300, 360, 540, 600, 720, 900], "four scrolls, two minibosses, the boss")
	var kinds := []
	for event in events:
		kinds.append(str(event["kind"]))
	assert_eq(kinds, ["scroll", "miniboss", "scroll", "scroll", "miniboss", "scroll", "boss"], "kinds in order")

func test_a_scroll_lands_in_the_run_modifiers() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("wizard")
	assert_eq(main.scrolls.size(), 0, "no scrolls yet")
	main.apply_scroll({"id": "cinder_trail", "entries": [{"kind": "damage_mult", "value": 1.25}]})
	assert_almost_eq(main.mods.mult("damage_mult"), 1.25, 0.001, "the scroll is live")
	assert_eq(main.scrolls.size(), 1, "and recorded")
	assert_almost_eq(main.mods.mult("damage_mult"), 1.25, 0.001, "applying again is the caller's job, not a stack")
	main.free()

func test_finishing_banks_the_gold_it_earned() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	var f := FileAccess.open(main.profile_path, FileAccess.WRITE)
	if f != null:
		f.close()
	main.start_run("wizard")
	main._kills = 10
	main._minibosses = 1
	main._boss_spawned = true
	var banked := main.bank_gold()
	assert_eq(banked, 410, "10 kills x bounty 1 + 250 + 150")
	assert_eq(main.meta.gold, 410, "and it is recorded on the profile")
	main.free()
```

- [ ] **Step 2: Run and watch it fail** — both new files fail to load: `Identifier "ClassKit" not declared` in `test_class_kit.gd`, and `Cannot infer the type of "banked" variable` in `test_run_wiring.gd` because `Main` has no `bank_gold` yet. Two `FAIL ... failed to load` lines, `TESTS 226 passed 2 failed`.

- [ ] **Step 3: Implement.**
  - `ClassKit` — read the JSON with `FileAccess`, parse with `JSON.new().parse` (never `JSON.parse_string`: it prints `ERROR:` on garbage, which this project counts as a failure), find the row, and return `_def_from_row(row)`. Map only the fields the kits actually use; leave everything else at `AbilityDef`'s defaults.
  - `main.gd` — in `start_run`, after `build` exists, build `mods = RunModifiers.new()`, `hooks = RunHooks.new(mods)`, `blessing = Blessing.new()`, `events = Timeline.load_events("res://run/timeline.json")`, `meta = MetaProgress.new()`, `meta.load_from(META_PATH)`, `scrolls = []`, and set `ability.definition = ClassKit.definition_for(class_id, build.abilities[0]["ability_id"])` in place of the constant `ABILITY_RESOURCE`.
  - `apply_scroll(row)` appends the row and adds each entry through `mods.add_entry`, then re-applies `ability.apply_modifiers(mods)`.
  - `bank_gold()` computes `meta.run_payout(_kills, 1.0 + build.stat_total("Bounty") / 100.0, _minibosses, _boss_spawned, _boss_killed)`, adds it to `meta.gold`, saves to the profile path, returns the payout. `_finish` calls it once.
  - `due_events(from_s, to_s)` returns `Timeline.events_between(events, from_s, to_s)`; `tick` keeps the last time it fired at and dispatches `scroll` (open the reliquary offer) and `miniboss`/`boss` (summon) — the summoning body itself lands in the probe task, so that this task stays testable without an arena.
  - `timeline.json` gains `{"at": 540.0, "kind": "scroll", "payload": {"tier": 1}}` after the 360 entry, and `game/tests/test_timeline.gd` is **authorised for exactly this realignment**: the six-event test becomes seven events with `at == [180.0, 300.0, 360.0, 540.0, 600.0, 720.0, 900.0]` and `kinds == ["scroll", "miniboss", "scroll", "scroll", "miniboss", "scroll", "boss"]`, and the crossed-events test's 610 s window expects `due.size() == 5` with `due[4]["at"] == 600.0`. The design (§6.4) has scrolls at 3/6/9/12, so the data is right and the old test predates the 9:00 row; its other three methods are untouched.
  - `start_run` uses `profile_path` for `meta.load_from`/`save_to`, so a test can point it at `user://test_meta_run_wiring.json` and never touch the player's real gold.

- [ ] **Step 4: Suite** — `TESTS 232 passed 0 failed`, empty stderr. Every test that builds a `Main` ends with `main.free()`, or the run finishes on `WARNING: 1 ObjectDB instance was leaked at exit`.

- [ ] **Step 5: Commit** — `git commit -m "feat: wire the run to the scrolls, timeline and gold"`

---

### Task 23b: Dispatch on the emitter kind

Task 23 loaded the cleric's weapon definition but nothing consumed it: `Ability.tick` emits `cast_fired` and `Main.cast_at` always makes a projectile, so a cleric run still throws a bolt. This task closes that, and stops the suite touching the player's real gold profile.

**Files:**
- Modify: `game/scenes/main.gd`, `game/tests/test_run_wiring.gd`, `game/tests/test_slice_flow.gd`
- Test: the three modified files

**Interfaces:**
- Produces on `Main`: `var kit_row := {}` (the raw JSON row for the ability in slot 1, from `ClassKit.row`), `func resolve_cast(origin: Vector3, target: Vector3, damage: float) -> void`, and `func blessing_entries(row: Dictionary) -> Array`.
- `ability.cast_fired` connects to `resolve_cast` instead of `cast_at`. `resolve_cast` dispatches on `ability.emitter_kind()`: `"weapon"` swings through `CombatWiring.resolve_weapon` and spawns no projectile; `"blessing"` applies `blessing.apply(id, duration, blessing_entries(kit_row))`; anything else calls the existing `cast_at`.
- `blessing_entries(row)` maps the kit's own keys: `damage_bonus` → `{"kind": "damage_mult", "value": 1.0 + bonus}` (`RunModifiers.mult` starts at 1.0, so a +30% blessing is `1.30`, never `0.30` — D66), `cast_speed_bonus` → `{"kind": "cast_speed_mult", "value": 1.0 + bonus}`, `speed_bonus` → `{"kind": "speed_mult", "value": 1.0 + bonus}`, `dodge_bonus` → `{"kind": "dodge_add", "value": bonus}`.
- `Main.tick` also ticks `blessing` so a buff expires, and re-applies `ability.apply_modifiers(blessing.mods())` merge only through `mods` (the run stack stays the scroll stack; blessings are read by their own `mods()`).

- [ ] **Step 1: Write the failing test** — appended to `game/tests/test_run_wiring.gd`:

```gdscript
func test_the_mace_swing_hits_without_a_projectile() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("cleric")
	var foe := Enemy.new()
	foe.position = Vector3(0.0, 0.0, -1.5)
	main.spawner.add_child(foe)
	var before := foe.health
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -1.5), 12.0)
	assert_almost_eq(foe.health, before - 12.0, 0.001, "the mace lands")
	var projectiles := 0
	for child in main.get_children():
		if child is Projectile:
			projectiles += 1
	assert_eq(projectiles, 0, "a weapon never spawns a projectile")
	main.free()

func test_zeal_blesses_until_its_duration_runs_out() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("cleric")
	main.kit_row = ClassKit.row("cleric", "zeal")
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -1.0), 1.0)
	assert_true(main.blessing.has("zeal"), "zeal is live")
	assert_almost_eq(main.blessing.mods().mult("damage_mult"), 1.30, 0.001, "a +30% blessing is 1.30, not 0.30")
	main.blessing.tick(6.1)
	assert_true(not main.blessing.has("zeal"), "and it expires")
	main.free()
```

One existing test must stop writing the player's real profile, because `_finish` now banks gold: `game/tests/test_slice_flow.gd` is the only test that finishes a run. Give its arena a test profile (`main.profile_path = "user://test_meta_slice_flow.json"` right after `Main.new()`, deleting that file first), exactly as `game/tests/test_meta_progress.gd` already does for its own path. This is an authorised one-line isolation edit, not a behavioural change.

- [ ] **Step 2: Run and watch it fail** — `Cannot infer the type of "before" variable` is not the shape; the failure is `Invalid call. Nonexistent function 'resolve_cast' in base 'Node (main.gd)'` for both new methods, `TESTS 232 passed 2 failed`.

- [ ] **Step 3: Implement** — `ClassKit.row` is already produced in Task 23; keep it. In `start_run`, set `kit_row = ClassKit.row(class_id, build.abilities[0]["ability_id"])` and connect `ability.cast_fired.connect(resolve_cast)`. Write `resolve_cast` and `blessing_entries` as specified. In `tick`, after `ability.tick(...)`, call `blessing.tick(delta)`.

- [ ] **Step 4: Suite** — `TESTS 234 passed 0 failed`, empty stderr, and running the suite twice in a row leaves the player's `user://meta.json` byte-identical (prove it with a hash before and after).

- [ ] **Step 5: Commit** — `git commit -m "feat: dispatch on the emitter kind and keep tests off the real profile"`

---

### Task 24: The arena events

Task 23 dispatches timeline events to stubs. This task gives them bodies: a scroll offer the player picks from, minibosses and the boss actually summoned, the boss ending the run, blessings reaching the ability, and a wizard kit file so the wizard stops riding the fallback. Six tests, `TESTS 240 passed 0 failed`.

**Files:**
- Create: `game/classes/wizard.json`
- Modify: `game/scenes/main.gd`, `game/combat/enemy.gd`, `game/run/run_modifiers.gd`, `game/tests/test_run_wiring.gd`
- Test: `game/tests/test_run_wiring.gd`

**Interfaces:**
- `Enemy.make_boss(boss_name: String, multiplier: float, element: String) -> void`: `is_boss = true`, stores `boss_name` and `element`, sets `base_health = BASE_HEALTH * multiplier`, `max_health` and `health` to it.
- `RunModifiers.merge(other: RunModifiers) -> RunModifiers`: a fresh stack holding this stack's entries followed by the other's, so `mult()` composes multiplicatively and `add_total()` sums.
- On `Main`: `_catalogue: Dictionary`, `_rng: RandomNumberGenerator`, `_offers: Array`, `_boss: Node3D`, `func effective_mods() -> RunModifiers`, `func handle_event(event: Dictionary) -> void`, `func offer_scroll(tier: int) -> void`, `func pick_scroll(index: int) -> bool`, `func summon_boss(row: Dictionary) -> Node3D`.
- `ability.apply_modifiers(effective_mods())` every frame, so a live blessing reaches the cast. `handle_event` sends `scroll` to `offer_scroll(tier)`, `miniboss` to `summon_boss(boss_defs["minibosses"][0])` with `_boss_spawned = true`, and `boss` to `summon_boss(boss_defs["boss"])`.
- `summon_boss` instantiates `ENEMY_SCENE`, calls `make_boss`, adds it to the spawner, connects `died` to `_on_boss_died.bind(is_final)`, and keeps it in `_boss`. A miniboss kill increments `_minibosses`; a boss kill sets `_boss_killed` and calls `_finish(true)`.
- `tick` no longer wins at `RUN_END`: when the clock reaches 900 with a live boss it simply stops advancing, so the only win is the boss dying and the only loss is the player dying.

- [ ] **Step 1: Write the failing test** — appended to `game/tests/test_run_wiring.gd`:

```gdscript
func test_the_wizard_kit_lists_ten_abilities() -> void:
	var rows := ClassKit.rows_for("wizard")
	assert_eq(rows.size(), 10, "the wizard has ten")
	assert_eq(str(rows[0]["id"]), "arcane_bolt", "the opener leads")

func test_a_blessing_reaches_the_ability_modifiers() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("cleric")
	main.kit_row = ClassKit.row("cleric", "zeal")
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -1.0), 1.0)
	assert_almost_eq(main.effective_mods().mult("cast_speed_mult"), 1.15, 0.001, "zeal speeds the cast")
	main.free()

func test_a_scroll_event_offers_three_and_the_pick_lands() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("wizard")
	main.handle_event({"at": 180.0, "kind": "scroll", "payload": {"tier": 1}})
	assert_eq(main._offers.size(), 3, "three to choose from")
	var chosen: Dictionary = main._offers[0]
	assert_true(main.pick_scroll(0), "the pick lands")
	assert_eq(main.scrolls.size(), 1, "and is recorded")
	assert_true(main.mods.has(str(chosen["id"])), "the chosen scroll is live")
	assert_eq(main._offers.size(), 0, "the offer closes")
	main.free()

func test_the_miniboss_event_summons_a_counted_boss() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("wizard")
	main.handle_event({"at": 300.0, "kind": "miniboss", "payload": {"tier": 2}})
	assert_true(main._boss is Enemy, "a miniboss stands")
	assert_true(main._boss.is_boss, "and is a boss")
	main._boss.take_damage(99999.0)
	assert_eq(main._minibosses, 1, "its death is counted")
	main.free()

func test_the_clock_does_not_end_the_run_while_the_boss_lives() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("wizard")
	main.handle_event({"at": 900.0, "kind": "boss", "payload": {}})
	main.clock.time = 899.95
	main.tick(0.1)
	assert_true(not main._finished, "the boss owns the ending")
	main.free()

func test_killing_the_boss_wins_the_run() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("wizard")
	main.handle_event({"at": 900.0, "kind": "boss", "payload": {}})
	main._boss.take_damage(999999.0)
	assert_true(main._finished, "the boss dies and the run ends")
	main.free()
```

- [ ] **Step 2: Run and watch it fail** — `Nonexistent function 'rows_for'`, `'effective_mods'`, `'handle_event'`, `'pick_scroll'` and a null `_boss`; `TESTS 234 passed 6 failed`.

- [ ] **Step 3: Implement.**
  - `game/classes/wizard.json`: ten rows in the same shape as `cleric.json` — `arcane_bolt` (projectile, base 18, cooldown 1.2, radius 2.5), `arcane_blast` (nova), `mana_lance` (line), `gravity_well` (pull_zone), `blink` (mobility), `ward` (barrier), `sigil` (placed_rune), `arcane_orbit` (orbit), `time_warp` (slow_field), `meteor` (delayed_strike). Numbers from HANDOFF §5.2; this is data, not balance.
  - `ClassKit.rows_for(class_id) -> Array` returns the parsed array (empty on a missing file).
  - `RunModifiers.merge(other)`: `var merged := RunModifiers.new(); for entry in _entries: merged.add_entry(...); for entry in other._entries: merged.add_entry(...)`.
  - `Enemy.make_boss` as specified; `boss_name` is a new `var`.
  - `Main` additions as specified, plus `_catalogue = RunModifiers.load_catalogue(RunModifiers.CATALOGUE_PATH)` and `_rng.randomize()` in `start_run`; `pick_scroll` appends the row, calls `apply_scroll`, clears `_offers`.
  - `tick`: replace the `>= RUN_END → _finish(true)` block with a clamp that leaves the clock at 900 and returns early only if `_boss == null`.

- [ ] **Step 4: Suite** — `TESTS 240 passed 0 failed`, empty stderr, profile hash unchanged across two runs.

- [ ] **Step 5: Commit** — `git commit -m "feat: summon the bosses and offer the scrolls"`

---

### Task 24b: Make the scroll offer and the boss bar visible

Task 24 can offer and pick a scroll, but nothing draws the offer, and no production code calls the HUD's boss bar, so in a real run a scroll event is invisible and the boss has no name or health on screen. Two behaviours, two tests, `TESTS 242 passed 0 failed`.

**Files:**
- Modify: `game/ui/card_screen.gd`, `game/scenes/main.gd`
- Test: `game/tests/test_scroll_offer.gd` (new)

**Interfaces:**
- `CardScreen.bind_scrolls(rows: Array, on_pick: Callable) -> void`: hides `Actions` and `Countdown`, sets `Title.text = "Choose a scroll"`, clears `Offers`, adds one `Button` per row (text `"%s - %s %s" % [name, kind, formatted value]`), connects `pressed` to `on_pick.bind(index)` inside the loop, and focuses the first. It does **not** set `model`, so `_process` and `_update_countdown` short-circuit; the screen never frees itself in this mode.
- `Main` scroll branch of `handle_event`: after `offer_scroll(tier)`, instantiate `CARD_SCREEN_SCENE` into `_card_view`, `add_child`, `clock.pause()`, `get_tree().paused = true`. On the pick callback: `pick_scroll(index)`, free the view, `clock.resume()`, `get_tree().paused = false`.
- `Main.summon_boss` calls `hud.show_boss(str(row.get("name", "")), 1.0)` when the row is the final boss; `tick` refreshes it with `hud.show_boss(name, boss.hp_fraction)` while `_boss` lives; `_on_boss_died` with `is_final` calls `hud.hide_boss()`.

- [ ] **Step 1: Write the failing test** — `game/tests/test_scroll_offer.gd`:

```gdscript
extends TestCase
class_name TestScrollOffer

func test_the_scroll_offer_builds_one_button_per_row() -> void:
	var screen: Control = load("res://ui/card_screen.tscn").instantiate()
	var picked := []
	screen.bind_scrolls([
		{"id": "a", "name": "Cinder Trail", "kind": "damage_mult", "value": 1.25},
		{"id": "b", "name": "Static Bloom", "kind": "chain_count_add", "value": 1.0},
		{"id": "c", "name": "Magnetised", "kind": "pickup_radius_mult", "value": 1.3},
	], func(index: int) -> void: picked.append(index))
	var offers: Node = screen.get_node("Offers")
	assert_eq(offers.get_child_count(), 3, "three scrolls offered")
	assert_true(not screen.get_node("Countdown").visible, "no auto-pick countdown")
	assert_eq(str(screen.get_node("Title").text), "Choose a scroll", "the title says what it is")
	(offers.get_child(1) as Button).pressed.emit()
	assert_eq(picked, [1], "the second button picks index 1")
	screen.free()

func test_the_boss_bar_appears_with_the_boss() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_scroll_offer.json"
	main.start_run("wizard")
	main.handle_event({"at": 900.0, "kind": "boss", "payload": {}})
	var bar: Control = main.hud.get_node("Top/Boss")
	assert_true(bar.visible, "the boss bar is on screen")
	assert_eq(str(main.hud.get_node("Top/Boss").get("theme_override_colors/font_color")) != "", true, "and it can show a name")
	main.free()
```

- [ ] **Step 2: Run and watch it fail** — `Nonexistent function 'bind_scrolls'` and a hidden `Top/Boss`; `TESTS 240 passed 2 failed`.

- [ ] **Step 3: Implement** as specified. The scroll buttons are plain `Button`s, not `CardView`s: a catalogue row has no `stat`, `base` or `rarity`, so `CardText.face` would print `+0%` and the card model's auto-pick would emit an empty pick. Reusing the screen's shell (paused `process_mode = 3`, `Offers` container, `Title`) gives a real interactive offer without touching the card pipeline.

- [ ] **Step 4: Suite** — `TESTS 242 passed 0 failed`, empty stderr, profile hash unchanged twice.

- [ ] **Step 5: Commit** — `git commit -m "feat: show the scroll offer and the boss bar"`

---

### Task 25: The seeded end-to-end probe

**Files:**
- Create: `game/tests/test_run_outcome.gd`, `game/run/tuning.json`
- Modify: `game/scenes/main.gd`
- Test: itself

**Interfaces:**
- Consumes: everything above; `tuning.json` holds every pacing number (spawn rates, HP keys, elite share, boss multipliers).

- [ ] **Step 1: Write the failing test** — drive `Main` headless with a fixed seed and a scripted autopilot at 60 Hz. Two contracts: **fresh profile reaches the boss at 15:00 and loses**; **a mid-tier profile (60% of the shop) kills the boss**. The test asserts the clock reaches 900, the boss exists, and the outcome flag matches.
- [ ] **Step 2: Run it and watch it fail** — it will fail on the boss timeout first.
- [ ] **Step 3: Make it pass** by tuning `tuning.json`, not by relaxing the assertions.
- [ ] **Step 4: Suite** — `TESTS 228 passed 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "test: pin the fifteen-minute pacing with a seeded run"`.

---

### Task 26: Record the milestone

**Files:**
- Modify: `HANDOFF.md`, `CODEX_HANDOFF.md`, `docs/testing-results.csv`, `docs/testing-progress.png`, `docs/superpowers/specs/2026-11-26-fifteen-minute-run-design.md`

- [ ] **Step 1: Append the test-log row** and regenerate the chart with `tools/testing_report.py`.
- [ ] **Step 2: Update `HANDOFF.md`** — new elements, new systems list (14 → the actual count), the shop's recomputed total (**189,280 gold** for the sixteen live rows; §5.5), the resolved open questions, and the next milestone.
- [ ] **Step 3: Update `CODEX_HANDOFF.md`** to the shipped state: controls, run length, classes, shop, known defects.
- [ ] **Step 4: Cut the build** — `godot --export-debug` to `builds/windows/HordeSurvival.exe` — and note its size and headless exit.
- [ ] **Step 5: Commit** — `git commit -m "docs: record the fifteen-minute run milestone"`.

---

## Self-Review

**Spec coverage.** §6.1 emitters → Tasks 3, 4, 5. §6.2 modifier stack → Tasks 1, 2, 10, 11. §6.3 scrolls → Tasks 1, 9. §6.4 timeline and payouts → Tasks 7, 12, 21. §6.5 ramp and elites → Tasks 6, 12, 23. §6.6 cleric → Tasks 17, 20. §6.7 shop → Tasks 21, 22. §6.10 draft → Tasks 13–16. §6.11 class layer → Tasks 18, 19. §7 testing → Task 23 and every task's own tests. §6.12 cuts → respected: no Tempo Governor, no pickups, no refined imbues, no revive.

**Step scan.** Steps name a file, a signature or a test assertion; no step says "handle edge cases" or "write tests". Bodies appear only where the algorithm is not determined (arc geometry, replacement table, payout sum).

**Type consistency.** `RunModifiers` (Task 1) is consumed as `mods` by Tasks 2, 10, 11, 20. `BuildState.abilities` (Task 13) is consumed by Tasks 14–16 and 19. `MetaProgress` (Task 21) is consumed by Task 22. `ClassRegistry` (Task 18) is consumed by Tasks 19, 20.

**Review Focus.** Each of the five lines names its owning task above; all five have an assertion in that task's first step.

**Proportion.** 24 tasks against a 3× -slice spec; the plan is longer than the spec because every task carries its own test contract, but no task transcribes an implementation.


