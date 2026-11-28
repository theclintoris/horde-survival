# Spell Aspects Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace generic "spell +1 level" level-up cards with per-spell aspect ranks (strength, speed, reach, multicast, and field-driven signatures), four-card screens, Learn/Replace at a 25% roll, and a lock-in button.

**Architecture:** Aspects live on the spell (`BuildState` entry `aspects: Dictionary`). `Ability` derives its own base, cadence, range, area, duration, shield, reduction and multicast count from those ranks, so no damage path reads `level` any more. `CardDeck.level_up` draws exactly four cards (two spell, two stat) from the held spells' authored aspect lists, `CardText` renders them from values the deck pre-computes, and `CardScreen` widens to four columns.

**Tech Stack:** Godot 4.7.2 (GDScript), the repo's hand-rolled `TestCase`/`run_all.gd` suite.

**Spec:** `docs/superpowers/specs/2026-11-28-spell-aspects-design.md`

## Global Constraints

- Suite command: `& "D:\GameDev\bin\godot.cmd" --headless --path game --script res://tests/run_all.gd`, output ends `TESTS <n> passed 0 failed` and exits 0. Baseline is **518**.
- Kill stale `godot*` processes before a run (`Get-Process godot* | Stop-Process -Force`); a leftover editor holds the project lock and the suite hangs with no output.
- A new `class_name` needs `& "D:\GameDev\bin\godot.cmd" --headless --path game --import` and its generated `.uid` committed in the same commit.
- Tests `extends TestCase` and may only use `assert_eq`, `assert_true`, `assert_almost_eq`; a test with zero assertions fails the suite.
- Test functions take **no parameters** (the runner calls `test_*()` with zero arguments).
- Never round-trip UTF-8 through PowerShell `Get-Content`/`Set-Content`; use `[IO.File]::ReadAllText`/`WriteAllText` with `UTF8Encoding($false)`, or the `write`/`edit` tools.
- No new runtime dependencies; no network.
- Every class JSON row carries an authored `"aspects"` list (Task 2); nothing in the deck invents aspects at draw time.
- Aspect ids are exactly: `strength`, `speed`, `reach`, `multicast`, `shield`, `duration`, `reduction`.
- Card ids are exactly: `aspect_<spell>_<aspect>`, `learn_<spell>`, `replace_<leaving>_<arrival>`, `stat_<stat>`, `imbue_<element>`.
- Multicast is legendary-only and worth **+1 target per rank**; a new-spell card (Learn or Replace) appears on a **25%** roll; replacement keeps `floor(0.8 × rank)` per aspect; Speed is `0.94^rank` on cadence, floored at 0.05 s.

## Review Focus

- **A spell whose aspects are all banished or unauthored** — the screen must still show four cards; the deck fills the gap with stat cards rather than drawing fewer or repeating an id.
- **A build locked at four spells** — no Learn, no Replace, ever again, on either member's screen.
- **Multicast on a row that cannot repeat** (Warding Light barrier, Sanctuary reduction) — those rows must never be offered the aspect, because a second `max()` or passive does nothing.
- **Rank 0 or a hostile card** — an aspect card with `ranks: 0`, negative, or an unknown aspect id must not corrupt the build or crash the deck.
- **Replacement at rank 1** — `floor(0.8 × 1)` is 0, so the arriving spell can legibly lose everything; the card must say so, not silently drop it.

---

### Task 1: The aspect table and its projection

**Files:**
- Create: `game/ability/aspects.gd`, `game/tests/test_aspects.gd`
- Modify: `game/ability/ability_def.gd`, `game/classes/class_kit.gd:41-70` (`_def_from_row`)

**Interfaces:**
- Produces: `Aspects.STRENGTH/SPEED/REACH/MULTICAST/SHIELD/DURATION/REDUCTION` (String consts), `Aspects.SHARED` (`Array[String]` of the first three), `Aspects.label(id) -> String`, `Aspects.per_rank(id) -> float`, `Aspects.is_known(id) -> bool`, `Aspects.list_for(row: Dictionary) -> Array[String]`, `Aspects.expressible(aspect: String, row: Dictionary) -> bool`; `AbilityDef.aspects: Array[String]`.

- [ ] **Step 1: Write the failing test** — `game/tests/test_aspects.gd`

```gdscript
extends TestCase

func test_every_aspect_has_a_label_and_a_step() -> void:
	for id in [Aspects.STRENGTH, Aspects.SPEED, Aspects.REACH, Aspects.MULTICAST, Aspects.SHIELD, Aspects.DURATION, Aspects.REDUCTION]:
		assert_true(Aspects.label(id) != "", "%s has a label" % id)
		assert_true(Aspects.per_rank(id) > 0.0, "%s has a step" % id)

func test_the_shared_three_are_not_multicast() -> void:
	assert_eq(Aspects.SHARED.size(), 3, "three shared aspects")
	assert_true(not Aspects.SHARED.has(Aspects.MULTICAST), "multicast is not shared")

func test_an_unknown_aspect_is_rejected() -> void:
	assert_eq(Aspects.is_known("wobble"), false, "unknown id")
	assert_eq(Aspects.per_rank("wobble"), 0.0, "no step for an unknown id")

func test_a_row_without_aspects_gets_the_shared_three() -> void:
	var row := {"id": "mace", "emitter": "weapon", "base": 9.0, "cooldown": 1.1, "radius": 2.6}
	var list := Aspects.list_for(row)
	assert_eq(list, Aspects.SHARED, "fallback to the shared three")

func test_a_row_may_only_list_what_it_can_express() -> void:
	var heal_only := {"id": "mend", "emitter": "nova", "base_heal": 30.0, "cooldown": 8.0, "radius": 3.0}
	assert_true(Aspects.expressible(Aspects.STRENGTH, heal_only), "a heal can be strengthened")
	var blessing := {"id": "zeal", "emitter": "blessing", "cooldown": 12.0}
	assert_true(not Aspects.expressible(Aspects.STRENGTH, blessing), "a blessing has no base")
	assert_true(not Aspects.expressible(Aspects.MULTICAST, blessing), "a blessing never repeats")
	var barrier := {"id": "warding_light", "emitter": "barrier", "shield": 40.0, "cooldown": 16.0}
	assert_true(not Aspects.expressible(Aspects.MULTICAST, barrier), "a barrier has nothing to repeat")
	assert_true(Aspects.expressible(Aspects.SHIELD, barrier), "a barrier can thicken")

func test_the_projector_carries_the_authored_list() -> void:
	var def := ClassKit.definition_for("cleric", "mace")
	assert_true(def.aspects.size() > 0, "the row's aspects reach the def")
```

- [ ] **Step 2: Run it and watch it fail**

Run the suite command. Expected: parse error `Identifier "Aspects" not declared`, and the file's tests count as failed.

- [ ] **Step 3: Implement**

`game/ability/aspects.gd` — `extends RefCounted`, `class_name Aspects`, the consts above, `LABELS`/`PER_RANK` dictionaries keyed by id, and:

```gdscript
static func label(id: String) -> String        # LABELS.get(id, "")
static func per_rank(id: String) -> float      # PER_RANK.get(id, 0.0)
static func is_known(id: String) -> bool       # LABELS.has(id)
static func list_for(row: Dictionary) -> Array[String]
static func expressible(aspect: String, row: Dictionary) -> bool
```

`list_for` returns the row's `aspects` array when present and non-empty, else `SHARED.duplicate()`. `expressible` rules, all reading the raw JSON row: `strength` needs `base` or `base_heal` > 0; `speed` needs `cooldown` > 0; `reach` needs `radius` or `range` > 0; `shield` needs `shield` > 0; `duration` needs `duration` > 0; `reduction` needs `reduction` > 0; `multicast` needs `emitter` in `projectile`, `weapon`, `nova`, `aura`, `placed_rune`, with `base` or `base_heal` > 0.

`AbilityDef` gains `@export var aspects: Array[String] = []`; `ClassKit._def_from_row` ends with `def.aspects.assign(Aspects.list_for(row))`.

- [ ] **Step 4: Import, run, commit**

Run `--import` (new `class_name`), then the suite. Expected: `0 failed`, count **524**. Commit `game/ability/aspects.gd`, `game/ability/aspects.gd.uid`, `game/ability/ability_def.gd`, `game/classes/class_kit.gd`, `game/tests/test_aspects.gd` (+ `.uid`) with `feat: describe the aspects a spell can grow`.

---

### Task 2: Author every row's aspects

**Files:**
- Modify: `game/classes/wizard.json`, `game/classes/cleric.json`
- Test: `game/tests/test_aspect_rows.gd`

**Interfaces:**
- Consumes: `Aspects.list_for`, `Aspects.expressible`.
- Produces: every class row carrying `"aspects"`.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func _rows() -> Array:
	var all: Array = []
	for class_id in ["wizard", "cleric"]:
		for row in ClassKit.rows_for(class_id):
			all.append(row)
	return all

func test_every_row_lists_aspects() -> void:
	for row in _rows():
		assert_true(row.has("aspects"), "%s is authored" % str(row.get("id", "")))
		assert_true((row["aspects"] as Array).size() >= 2, "%s offers at least two" % str(row.get("id", "")))

func test_no_row_lists_an_aspect_it_cannot_express() -> void:
	for row in _rows():
		for aspect in Aspects.list_for(row):
			assert_true(Aspects.expressible(aspect, row), "%s can express %s" % [str(row.get("id", "")), aspect])

func test_multicast_is_only_on_repeatable_rows() -> void:
	for row in _rows():
		var emitter := str(row.get("emitter", "projectile"))
		if Aspects.list_for(row).has(Aspects.MULTICAST):
			assert_true(emitter in ["projectile", "weapon", "nova", "aura", "placed_rune"], "%s emits" % str(row.get("id", "")))
```

- [ ] **Step 2: Run it — fails** (`is authored` for every row).

- [ ] **Step 3: Author the lists**

Every row gets `"aspects": [...]`, chosen with `Aspects.expressible`. Opening rows (`arcane_bolt`, `mace`) get all four: `["strength", "speed", "reach", "multicast"]`. Damaging novas and projectiles get strength/speed/reach/multicast. `mend` gets `["strength", "speed", "reach", "multicast"]` (heal novas repeat). `zeal`/`swiftness` get `["duration"]` (blessings have no base, no target). `warding_light` gets `["shield", "duration"]`. `hymn_of_renewal` gets `["strength", "reach", "duration", "multicast"]`. `sanctuary` gets `["reach", "duration", "reduction"]`. `consecration` gets `["strength", "reach", "duration", "multicast"]`. Any other row: pick from what it can express; every row must list at least two.

- [ ] **Step 4: Run the suite** — expected `0 failed`, count unchanged except the new 3 tests.

- [ ] **Step 5: Commit** `game/classes/wizard.json`, `game/classes/cleric.json`, `game/tests/test_aspect_rows.gd` (+ `.uid`) with `feat: author the aspects each spell offers`.

---

### Task 3: BuildState ranks, derived level, apply

**Files:**
- Modify: `game/progress/build_state.gd`
- Test: `game/tests/test_aspect_ranks.gd`

**Interfaces:**
- Produces: `BuildState.rank_of(ability_id, aspect) -> int`, `spell_ranks(ability_id) -> int`, `aspect_total(aspect) -> int`, `level_of(id) -> int` (`1 + spell_ranks`, `-1` when unheld), getter-only `ability_level`, `set_ranks(ability_id, aspect, rank) -> void`, `add_ranks(ability_id, aspect, ranks) -> void`, `replace_ability(replaces: String, id: String) -> int`; entries are `{"ability_id", "aspects": {}, "imbue", "second_imbue"}`; `apply` kinds `"aspect"`, `"learn"`, `"replace"`, `"imbue"`, `"stat"`.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func test_a_fresh_spell_is_level_one_with_no_ranks() -> void:
	var build := BuildState.new()
	assert_eq(build.level_of("arcane_bolt"), 1, "level one")
	assert_eq(build.spell_ranks("arcane_bolt"), 0, "no ranks")
	assert_eq(build.rank_of("arcane_bolt", Aspects.STRENGTH), 0, "no strength")

func test_ranks_raise_the_derived_level() -> void:
	var build := BuildState.new()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 3)
	build.add_ranks("arcane_bolt", Aspects.SPEED, 2)
	assert_eq(build.level_of("arcane_bolt"), 6, "five ranks means level six")
	assert_eq(build.ability_level, 6, "the alias follows slot zero")

func test_ranks_are_unbounded() -> void:
	var build := BuildState.new()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 40)
	assert_eq(build.level_of("arcane_bolt"), 41, "no cap")
	assert_eq(build.aspect_total(Aspects.STRENGTH), 40, "totals add up")

func test_set_ranks_replaces_instead_of_adding() -> void:
	var build := BuildState.new()
	build.add_ranks("arcane_bolt", Aspects.SPEED, 3)
	build.set_ranks("arcane_bolt", Aspects.SPEED, 1)
	assert_eq(build.rank_of("arcane_bolt", Aspects.SPEED), 1, "set wins")

func test_a_learn_card_adds_the_spell_with_its_seed_ranks() -> void:
	var build := BuildState.new()
	build.apply({"kind": "learn", "ability_id": "nova", "aspect": Aspects.STRENGTH, "ranks": 2})
	assert_eq(build.slot_of("nova"), 1, "second slot")
	assert_eq(build.rank_of("nova", Aspects.STRENGTH), 2, "seeded ranks")

func test_an_aspect_card_lands_on_the_named_spell() -> void:
	var build := BuildState.new()
	build.add_ability("nova")
	build.apply({"kind": "aspect", "ability_id": "nova", "aspect": Aspects.SPEED, "ranks": 2})
	assert_eq(build.rank_of("nova", Aspects.SPEED), 2, "speed rank")
	assert_eq(build.level_of("bolt"), -1, "unknown spell stays unheld")

func test_an_aspect_card_for_an_unheld_spell_is_ignored() -> void:
	var build := BuildState.new()
	build.apply({"kind": "aspect", "ability_id": "nova", "aspect": Aspects.STRENGTH, "ranks": 3})
	assert_eq(build.slot_of("nova"), -1, "no ghost slot")
	assert_eq(build.level_of("arcane_bolt"), 1, "the bolt is untouched")

func test_a_hostile_aspect_card_cannot_go_below_zero() -> void:
	var build := BuildState.new()
	build.apply({"kind": "aspect", "ability_id": "arcane_bolt", "aspect": Aspects.SPEED, "ranks": -5})
	assert_eq(build.rank_of("arcane_bolt", Aspects.SPEED), 0, "clamped")
	assert_eq(build.level_of("arcane_bolt"), 1, "level intact")
```

- [ ] **Step 2: Run it — fails** on `rank_of` not existing and on `apply` shape.

- [ ] **Step 3: Implement**

In `game/progress/build_state.gd`: entries become `{"ability_id": id, "aspects": {}, "imbue": "", "second_imbue": ""}` in `add_ability`; `ability_level` becomes getter-only; `level_of` returns `1 + spell_ranks(id)`; `rank_of`/`spell_ranks`/`aspect_total` read the dictionaries; `set_ranks` writes `maxi(0, rank)`; `add_ranks` calls `set_ranks` with the sum, ignoring unknown aspect ids (`Aspects.is_known`); `replace_ability(replaces, id)` keeps the slot, transfers `floor(0.8 × rank)` per aspect from the old entry, drops unknown aspects, and keeps the imbue only when the arriving level clears 10/15 (compute from the transferred ranks). `apply` gains `"aspect"` (requires the spell held), `"learn"` (`add_ability` then seed `card["aspect"]` with `card["ranks"]`) and `"replace"` (`replace_ability(str(card["replaces"]), str(card["ability_id"]))`); the old `"ability"` kind is deleted.

- [ ] **Step 4: Migrate the tests that used the old shape**

`game/tests/test_build_slots.gd` (drop `ability_level` writes; `level_of` assertions stand), `game/tests/test_ability_replacement.gd` (build the level through ranks; `replace_ability("a", "b")`), `game/tests/test_cast_slots.gd` (the level-13 card case becomes aspect ranks), `game/tests/test_ability_cards.gd` (moves with Task 6 if it still fails).

- [ ] **Step 5: Run the suite, commit** `game/progress/build_state.gd`, the migrated tests, `game/tests/test_aspect_ranks.gd` (+ `.uid`) with `feat: rank each spell's aspects and derive its level`.

---

### Task 4: Ability numbers from ranks

**Files:**
- Modify: `game/ability/ability.gd`, `game/ability/heal_math.gd`, `game/ability/cast_rules.gd`
- Test: `game/tests/test_ability_aspects.gd`

**Interfaces:**
- Produces: `Ability.ranks: Dictionary`, `rank(aspect) -> int`, `base() -> float`, `heal_base() -> float`, `cast_cadence() -> float`, `cast_range() -> float`, `cast_area() -> float`, `multicast_targets() -> int`, `shield_value() -> float`, `effect_duration() -> float`, `reduction_value() -> float`; `HealMath.mult(class_affinity: float, strength_ranks: int, mods: RunModifiers) -> float`.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func _ability(id: String, class_id := "wizard") -> Ability:
	var made := Ability.new()
	made.definition = ClassKit.definition_for(class_id, id)
	return made

func test_strength_raises_the_base_eight_percent_per_rank() -> void:
	var made := _ability("arcane_bolt")
	made.ranks = {Aspects.STRENGTH: 3}
	assert_almost_eq(made.base(), 18.0 * 1.24, 0.001, "18 at three ranks")

func test_strength_raises_heals_too() -> void:
	var made := _ability("mend", "cleric")
	made.ranks = {Aspects.STRENGTH: 2}
	assert_almost_eq(made.heal_base(), 30.0 * 1.16, 0.001, "30 at two ranks")

func test_speed_lowers_the_interval_multiplicatively() -> void:
	var made := _ability("arcane_bolt")
	made.ranks = {Aspects.SPEED: 5}
	assert_almost_eq(made.cast_cadence(), 1.2 * pow(0.94, 5), 0.001, "1.2 at five ranks")

func test_the_interval_never_reaches_zero() -> void:
	var made := _ability("arcane_bolt")
	made.ranks = {Aspects.SPEED: 200}
	assert_true(made.cast_cadence() >= 0.05, "floored")

func test_reach_raises_range_and_area() -> void:
	var made := _ability("arcane_bolt")
	made.ranks = {Aspects.REACH: 5}
	assert_almost_eq(made.cast_range(), 14.0 * 1.4, 0.001, "range")
	assert_almost_eq(made.cast_area(), 2.5 * 1.4, 0.001, "area")

func test_signatures_fold_their_own_fields() -> void:
	var barrier := _ability("warding_light", "cleric")
	barrier.ranks = {Aspects.SHIELD: 2, Aspects.DURATION: 1}
	assert_almost_eq(barrier.shield_value(), 40.0 * 1.2, 0.001, "shield")
	assert_almost_eq(barrier.effect_duration(), 8.0 * 1.1, 0.001, "duration")

func test_multicast_adds_one_target_per_rank() -> void:
	var made := _ability("arcane_bolt")
	assert_eq(made.multicast_targets(), 1, "single target at rank zero")
	made.ranks = {Aspects.MULTICAST: 2}
	assert_eq(made.multicast_targets(), 3, "three firings at rank two")

func test_heal_mult_scales_with_strength_ranks() -> void:
	var mods := RunModifiers.new()
	assert_almost_eq(HealMath.mult(1.2, 5, mods), 1.2 * 1.4, 0.001, "affinity times ranks")
```

- [ ] **Step 2: Run it — fails.**

- [ ] **Step 3: Implement** the getters on `Ability` with the exact formulas above (`0.08` strength, `0.94^rank` speed with a `0.05` floor, `0.08` reach, `0.10` shield/duration, `+0.02` reduction clamped to `0.50`). `tick` uses `cast_cadence()`, `cast_range()`, `cast_area()`; `_cast_damage` uses `base()`; `HealMath.mult` drops its level term and takes the strength rank count.

- [ ] **Step 4: Run the suite** — fix call sites the compiler names (`heal_mult` callers in `game/scenes/main.gd`, `game/tests/test_heal_solo.gd`), expected `0 failed`.

- [ ] **Step 5: Commit** with `feat: derive every spell number from its aspects`.

---

### Task 5: Multicast emits once per target

**Files:**
- Modify: `game/ability/ability.gd` (signal + tick), `game/scenes/main.gd` (`_on_ability_cast`, `resolve_cast_for`, `_nova`, `_apply_aura`, `_tick_auras`, `_place_rune`, `_tick_runes`, `_cast_barrier`)
- Test: `game/tests/test_multicast.gd`

**Interfaces:**
- Produces: `signal cast_fired(origin: Vector3, target: Vector3, damage: float, at: Vector3)`; `Ability._targets(enemies: Array, count: int) -> Array[Node3D]`; `Main.resolve_cast_for(member, who, origin, target, damage, at := Vector3.INF)`; `Main._nova(ability, damage, member := null, at := Vector3.INF)`.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func _enemy(at: Vector3) -> Enemy:
	var foe := Enemy.new()
	foe.position = at
	return foe

func test_two_firings_pick_two_enemies() -> void:
	var made := Ability.new()
	made.definition = ClassKit.definition_for("wizard", "arcane_bolt")
	made.ranks = {Aspects.MULTICAST: 1}
	made.origin = Vector3.ZERO
	var fired: Array = []
	made.cast_fired.connect(func(_o, _t, _d, at): fired.append(at))
	made.tick(0.1, [_enemy(Vector3(2, 0, 0)), _enemy(Vector3(0, 0, 3))])
	assert_eq(fired.size(), 2, "one firing per target")
	assert_true(fired[0] != fired[1], "different aims")

func test_one_enemy_is_fired_on_twice() -> void:
	var made := Ability.new()
	made.definition = ClassKit.definition_for("wizard", "arcane_bolt")
	made.ranks = {Aspects.MULTICAST: 1}
	made.origin = Vector3.ZERO
	var fired: Array = []
	made.cast_fired.connect(func(_o, _t, _d, at): fired.append(at))
	made.tick(0.1, [_enemy(Vector3(2, 0, 0))])
	assert_eq(fired.size(), 2, "the same body twice")
	assert_eq(fired[0], fired[1], "same aim")

func test_no_multicast_still_fires_once() -> void:
	var made := Ability.new()
	made.definition = ClassKit.definition_for("wizard", "arcane_bolt")
	made.origin = Vector3.ZERO
	var fired: Array = []
	made.cast_fired.connect(func(_o, _t, _d, at): fired.append(at))
	made.tick(0.1, [_enemy(Vector3(2, 0, 0))])
	assert_eq(fired.size(), 1, "single fire")

func test_a_multicast_nova_detonates_at_each_target() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_multicast.json"
	main.start_run("wizard")
	var made := Ability.new()
	made.definition = ClassKit.definition_for("wizard", "arcane_blast")
	made.ranks = {Aspects.MULTICAST: 1}
	made.origin = Vector3.ZERO
	var places: Array = []
	made.cast_fired.connect(func(_o, _t, _d, at): places.append(at))
	main.ability = made
	made.tick(0.1, [_enemy(Vector3(3, 0, 0)), _enemy(Vector3(0, 0, -3))])
	assert_eq(places.size(), 2, "two firings")
	main.free()
```

(The fourth test only asserts the emission; the `Main` resolution half is covered by `test_a_nova_lands_at_the_second_target` below, which Task 5's implementation must satisfy.)

```gdscript
func test_a_nova_lands_at_the_second_target() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_multicast.json"
	main.start_run("wizard")
	var made := Ability.new()
	made.definition = ClassKit.definition_for("wizard", "arcane_blast")
	made.ranks = {Aspects.MULTICAST: 1}
	made.origin = Vector3.ZERO
	made.tick(0.1, [])
	main._nova(made, 10.0, null, Vector3(3, 0, 0))
	assert_true(main.nova_origin_for_test().is_equal_approx(Vector3(3, 0, 0)), "second detonation centred on the aim")
	main.free()
```

- [ ] **Step 2: Run it — fails** (signal arity, no `_targets`).

- [ ] **Step 3: Implement**

`Ability.tick` replaces the single `_nearest` call with `_targets(enemies, multicast_targets())`: nearest-first, skipping queued/dead, capped at `definition.range_m`; when empty it keeps the existing self-cast path (one emission at `origin`). Each emission rolls its own `_cast_damage(step)` and emits `at` = the target position (or `origin` for a self-cast).

`Main._on_ability_cast(origin, target, damage, who, at)` forwards `at`; `resolve_cast_for`'s `"nova"` branch calls `_nova(who, damage, member, at)`; `_nova` uses `at` when `at.is_finite()` else `ability.origin` for the `MeleeArc.hits` centre and heals `(1 + rank(multicast))` times, cycling the party's bodies inside the radius ordered by missing health. `_apply_aura` stores `"multicast": ability.rank(MULTICAST)` and `_tick_auras` lands the heal that many times per pulse. `_place_rune` stores the multicast count on the rune and `_tick_runes` repeats damage/heal per pulse. `_cast_barrier` uses `ability.shield_value()` / `effect_duration()`.

Add `Main.nova_origin_for_test() -> Vector3` returning the last nova centre, so the test can assert it without reading a private field.

- [ ] **Step 4: Update the connections/tests broken by the 4th signal parameter** (`game/tests/test_ability_context.gd`, `game/tests/test_cast_slots.gd`, any `cast_fired.connect` with three parameters).

- [ ] **Step 5: Run the suite, commit** with `feat: fire a spell once per multicast target`.

---

### Task 6: The four-card draw

**Files:**
- Modify: `game/cards/card_deck.gd`, `game/cards/rarity.gd`, `game/cards/card_text.gd`, `game/cards/auto_pick.gd`, `game/ui/draft_actions.gd`
- Test: `game/tests/test_aspect_cards.gd`

**Interfaces:**
- Produces: `Rarity.aspect_ranks(rarity) -> int` (`[1,1,2,2,3]`), `Rarity.learn_ranks(rarity) -> int` (`[0,0,1,1,2]`), `CardDeck.level_up(state, rng, event_kinds, pool, class_id, banished := []) -> Array[Dictionary]`, `DraftActions.banished_ids() -> Array[String]`, `CardText` support for `"aspect"`, `"learn"`, `"replace"` kinds.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func _rng(seed_value := 7) -> RandomNumberGenerator:
	var made := RandomNumberGenerator.new()
	made.seed = seed_value
	return made

func _state(build: BuildState) -> Dictionary:
	return build.as_context()

func _pool(class_id := "wizard") -> Array:
	var ids: Array = []
	for row in ClassKit.rows_for(class_id):
		ids.append(str(row["id"]))
	return ids

func test_a_screen_is_always_four_cards() -> void:
	var build := BuildState.new()
	var cards := CardDeck.level_up(_state(build), _rng(), ["hit"], _pool(), "wizard")
	assert_eq(cards.size(), 4, "four cards")

func test_two_spell_and_two_stat() -> void:
	var build := BuildState.new()
	build.add_ability("arcane_blast")
	var cards := CardDeck.level_up(_state(build), _rng(3), ["hit"], _pool(), "wizard")
	var spell_cards := 0
	var stat_cards := 0
	for card in cards:
		if str(card.get("kind", "")) in ["aspect", "learn", "replace"]:
			spell_cards += 1
		else:
			stat_cards += 1
	assert_eq(spell_cards, 2, "two spell cards")
	assert_eq(stat_cards, 2, "two stat cards")

func test_no_card_id_repeats() -> void:
	var build := BuildState.new()
	var seen := {}
	for card in CardDeck.level_up(_state(build), _rng(11), ["hit"], _pool(), "wizard"):
		var id := str(card.get("id", ""))
		assert_true(not seen.has(id), "%s is unique" % id)
		seen[id] = true

func test_aspect_cards_name_a_held_spell_and_an_authored_aspect() -> void:
	var build := BuildState.new()
	var cards := CardDeck.level_up(_state(build), _rng(5), ["hit"], _pool(), "wizard")
	for card in cards:
		if str(card.get("kind", "")) != "aspect":
			continue
		assert_eq(str(card["ability_id"]), "arcane_bolt", "the held spell")
		var row := ClassKit.row("wizard", "arcane_bolt")
		assert_true((row["aspects"] as Array).has(str(card["aspect"])), "authored aspect")
		assert_true(int(card["ranks"]) >= 1, "at least one rank")

func test_multicast_only_arrives_legendary() -> void:
	var build := BuildState.new()
	for seed_value in range(0, 60):
		for card in CardDeck.level_up(_state(build), _rng(seed_value), ["hit"], _pool(), "wizard"):
			if str(card.get("aspect", "")) == Aspects.MULTICAST:
				assert_eq(int(card.get("rarity", 0)), 4, "legendary only")

func test_banished_cards_never_come_back() -> void:
	var build := BuildState.new()
	var cards := CardDeck.level_up(_state(build), _rng(9), ["hit"], _pool(), "wizard", ["aspect_arcane_bolt_speed", "stat_Damage"])
	for card in cards:
		assert_true(str(card.get("id", "")) not in ["aspect_arcane_bolt_speed", "stat_Damage"], "banished stays out")
	assert_eq(cards.size(), 4, "still four cards")

func test_a_full_open_build_gets_a_replace_and_a_locked_one_does_not() -> void:
	var build := BuildState.new()
	for id in ["arcane_blast", "mana_lance", "gravity_well"]:
		build.add_ability(id)
	var saw_replace := false
	for seed_value in range(0, 80):
		for card in CardDeck.level_up(_state(build), _rng(seed_value), ["hit"], _pool(), "wizard"):
			if str(card.get("kind", "")) == "replace":
				saw_replace = true
	assert_true(saw_replace, "replacement turns up while open")
	build.finalise()
	for seed_value in range(0, 80):
		for card in CardDeck.level_up(_state(build), _rng(seed_value), ["hit"], _pool(), "wizard"):
			assert_true(str(card.get("kind", "")) != "replace", "a locked build is never offered a replacement")
			assert_true(str(card.get("kind", "")) != "learn", "nor a new spell")

func test_learn_only_with_room_and_at_most_one_per_screen() -> void:
	var build := BuildState.new()
	build.add_ability("arcane_blast")
	for seed_value in range(0, 60):
		var learns := 0
		for card in CardDeck.level_up(_state(build), _rng(seed_value), ["hit"], _pool(), "wizard"):
			if str(card.get("kind", "")) == "learn":
				learns += 1
				assert_eq(int(build.abilities.size()), 2, "room exists")
		assert_true(learns <= 1, "at most one learn")
```

- [ ] **Step 2: Run it — fails** (`level_up` does not exist).

- [ ] **Step 3: Implement `Rarity.aspect_ranks`/`learn_ranks`, `DraftActions.banished_ids()`, and `CardDeck.level_up`**

Algorithm, in order: read `held`, `slots`, `finalised`, `luck`; build the spell pool as every authored aspect of every held spell (skipping banished ids and unknown aspects, and skipping `multicast` unless the rolled rarity is 4); on `rng.randf() < 0.25` and the build open, reserve one slot for `learn_<spell>` (room and unowned) or `replace_<held>_<arrival>` (full), choosing the leaving spell at random; draw two distinct spell cards total; then two distinct `stat_` cards from `STAT_POOL` (skipping banished); if fewer than two spell cards could be drawn, fill the remainder with extra distinct stat cards. Every card carries `"ability_name"` (from `ClassKit.row(...)["name"]`), `"scope": "self"`, and for aspects `"before"`, `"after"` and `"field"` computed from the row and the rank step so `CardText` prints numbers without re-deriving them.

`CardText.face`: aspect `"%s · %s +%d"`, learn `"Learn %s"`, replace `"Replace %s with %s"`. `CardText.detail`: aspect `"%s %s → %s · %s"` (field label, before, after, scope), learn `"New spell · %s ranks"`, replace `"Keeps %s ranks · 80% of the leaving spell"`; unknown kinds keep the current stat path. `CardText._ability_name` reads `card["ability_name"]` first.

`AutoPick.choose` buckets `"aspect"` (safe), then `"learn"` (only with room), then `"stat"`; `"replace"` and `"imbue"` are never auto-picked.

- [ ] **Step 4: Run the suite** — the old `CardDeck.offers` is deleted; update `game/tests/test_ability_cards.gd`, `game/tests/test_ability_replacement.gd`, `game/tests/test_draft_actions.gd`, `game/tests/test_level_up_flow.gd`, `game/tests/test_coop_level_up.gd` to the new kinds and `level_up`.

- [ ] **Step 5: Commit** with `feat: draw level-up cards from each spell's aspects`.

---

### Task 7: Replacement keeps 80%, and the lock-in button

**Files:**
- Modify: `game/progress/build_state.gd` (`replace_ability`), `game/ui/card_screen.gd`, `game/scenes/main.gd` (`_draw_offers`, `_on_finalise_requested`)
- Test: `game/tests/test_aspect_replace.gd`, additions to `game/tests/test_card_screen.gd` if present (else create)

**Interfaces:**
- Consumes: Task 3's `replace_ability`, Task 6's `level_up`.
- Produces: `CardScreen.lock_visible() -> bool` and `CardScreen.refresh_actions()`.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func test_replacement_keeps_eighty_percent_of_ranks() -> void:
	var build := BuildState.new()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 5)
	build.add_ranks("arcane_bolt", Aspects.SPEED, 3)
	build.add_ranks("arcane_bolt", Aspects.REACH, 1)
	build.add_ability("arcane_blast")
	build.add_ability("mana_lance")
	build.add_ability("gravity_well")
	var slot := build.replace_ability("arcane_bolt", "nova")
	assert_eq(slot, 0, "the slot is reused")
	assert_eq(build.slot_of("nova"), 0, "nova holds it")
	assert_eq(build.rank_of("nova", Aspects.STRENGTH), 4, "5 * 0.8 floors to 4")
	assert_eq(build.rank_of("nova", Aspects.SPEED), 2, "3 * 0.8 floors to 2")
	assert_eq(build.rank_of("nova", Aspects.REACH), 0, "1 * 0.8 floors to 0")

func test_a_locked_build_refuses_replacement() -> void:
	var build := BuildState.new()
	build.finalise()
	assert_eq(build.replace_ability("arcane_bolt", "nova"), -1, "refused")

func test_the_lock_button_shows_only_at_four_open_spells() -> void:
	var screen := CardScreenModel.new()
	var build := BuildState.new()
	screen.open([], build.as_context(), 20.0)
	var view := CardScreen.new()
	view.bind(screen)
	assert_eq(view.lock_visible(), false, "hidden at one spell")
	build.add_ability("arcane_blast")
	build.add_ability("mana_lance")
	build.add_ability("gravity_well")
	screen.open([], build.as_context(), 20.0)
	view.bind(screen)
	assert_eq(view.lock_visible(), true, "shown at four")
	build.finalise()
	screen.open([], build.as_context(), 20.0)
	view.bind(screen)
	assert_eq(view.lock_visible(), false, "hidden once locked")
	view.free()
```

- [ ] **Step 2: Run it — fails.**

- [ ] **Step 3: Implement** the 80% transfer in `replace_ability` (per-aspect `floor(0.8 * rank)`), and in `CardScreen`: rename the `Actions/Finalise` button text to `"Lock in spells"`, add `lock_visible()` = `not finalised and abilities.size() >= slots`, `refresh_actions()` setting `Actions/Finalise.visible` from it, called from `bind`. `Main._draw_offers` passes `member.class_id` and `draft.banished_ids()` into `CardDeck.level_up`.

- [ ] **Step 4: Run the suite, commit** with `feat: keep most of a replaced spell and let the build lock`.

---

### Task 8: Four columns, HUD level, and the run wiring

**Files:**
- Modify: `game/ui/card_screen.tscn` (Offers spacing), `game/scenes/main.gd` (`_draw_offers`, `_sync_member`, `_ability_line`), `game/ui/spell_bar.gd` (label already prints the level from `Ability`)
- Test: `game/tests/test_aspect_run.gd`

**Interfaces:**
- Consumes: everything above.
- Produces: a run whose held spell levels equal `1 + ranks`, whose spell bar prints them, and whose level-up shows four cards.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func _run(hero := "wizard") -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_aspect_run.json"
	main.start_run(hero)
	return main

func test_a_run_derives_the_level_from_ranks() -> void:
	var main := _run()
	main.build.add_ranks("arcane_bolt", Aspects.STRENGTH, 4)
	main._sync_member(main.party.members[0])
	assert_eq(main.abilities[0].level, 5, "four ranks is level five")
	assert_eq(main.abilities[0].ranks.get(Aspects.STRENGTH, 0), 4, "the instance carries them")
	main.free()

func test_the_spell_bar_prints_the_derived_level() -> void:
	var main := _run("cleric")
	main.build.add_ranks("mace", Aspects.SPEED, 2)
	main._sync_member(main.party.members[0])
	assert_eq(main.hud.spell_bar.slot_text(0), "Mace 3", "level one plus two ranks")
	main.free()

func test_a_level_up_draws_four_cards() -> void:
	var main := _run()
	var offers := main._draw_offers(main.build.as_context(), main.party.members[0])
	assert_eq(offers.size(), 4, "four offers")
	main.free()

func test_an_aspect_card_applied_mid_run_moves_the_level() -> void:
	var main := _run()
	var before := main.abilities[0].base()
	main._apply_card_for(main.party.members[0], {"kind": "aspect", "ability_id": "arcane_bolt", "aspect": Aspects.STRENGTH, "ranks": 1})
	assert_almost_eq(main.abilities[0].base(), before * 1.08, 0.001, "one strength rank")
	main.free()
```

- [ ] **Step 2: Run it — fails** (`spell_bar` label form, `_apply_card_for` shape).

- [ ] **Step 3: Implement** the wiring: `_sync_member` copies `build.rank_of` into `ability.ranks` (all known aspects) and sets `ability.level = build.level_of(id)`; `_ability_line`/spell bar text keeps `Name N`; `card_screen.tscn` `Offers` separation widened so four cards fit at 1280 (`theme_override_constants/separation = 24`).

- [ ] **Step 4: Run the suite, commit** with `feat: show a run's aspect levels and four-card level-ups`.

---

### Task 9: Docs, results row, and the build

**Files:**
- Modify: `game/README.md`, `CODEX_HANDOFF.md`, `docs/superpowers/plans/2026-11-28-spell-aspects.md` (status block), `docs/testing-results.csv`, `PLAYTEST.md`
- Rebuild: `builds/windows/HordeSurvival.exe`

- [ ] **Step 1: Update the documents** — README's level-up section rewritten for four cards/aspects/25% new spell/lock-in; handoff header to the final commit and new suite count; plan gains `## Status: COMPLETE (date)` with the per-task commit list; `docs/testing-results.csv` gains a row (`<n>,<date>,<sha>,<tests>,<prev tests>,<new tests>,0,"<note>"`).
- [ ] **Step 2: Run the full suite once more** — expected `0 failed`, exit 0, tree clean.
- [ ] **Step 3: Rebuild** `& "D:\GameDev\bin\godot.cmd" --headless --path game --export-release "Windows Desktop" "D:\Deepseek Workspaces\horde survival\builds\windows\HordeSurvival.exe"`, then check size and timestamp.
- [ ] **Step 4: Commit** `docs: record the spell aspects` and report.

---

## Self-review

**Spec coverage:** aspects table and per-row authoring (Tasks 1–2), ranks/derived level/apply (Task 3), effective numbers replacing level scaling (Task 4), multicast including heals/auras (Task 5), four-card draw with 25% new spell, Learn/Replace, legendary-only multicast, banish handling and stat padding (Task 6), 80% replacement and the lock-in button (Task 7), four-column UI and run wiring (Task 8), docs/build (Task 9). The spec's "learn stops at four spells, replaced by Replace" is Task 6's deck rule plus Task 7's lock. The spec's co-op section needs no new wire fields; per-member offers already carry card dictionaries.

**Type consistency:** `level_of` returns `-1` for unheld (as today); `rank_of` returns 0; `replace_ability` returns the slot or `-1`; `cast_fired` has four parameters everywhere; `CardDeck.level_up` takes `(state, rng, event_kinds, pool, class_id, banished)` at every call site; `heal_mult(ability, member)` replaces `heal_mult(level, member)`.

**Deliberate simplifications:** signatures only fold `shield`, `duration`, `reduction` (plus shared strength/speed/reach), so no new movement or pull systems; runes and auras capture their radius, duration and strength at cast time, while the heal multiplier is re-read on each pulse (`game/scenes/main.gd:1069-1071`, `:1123-1126`); the second Mend firing heals another wounded body first, then the caster.

---

## Status: COMPLETE (2026-11-28)

Landed on `main`, suite 518 -> **605 passed 0 failed** at `f9d8f23`, from the plan commit `0b81d7f`.

- Task 1 aspect table and projection - `62916a7`
- Task 2 author every row's aspects - `5f3513c`
- Task 3 ranks, derived level and apply - `02d1267`
- Task 4 every spell number from its aspects - `b16bbfb`
- Task 5 multicast emits once per target - `594ca90` (heal honesty fix `9802f8a`)
- Task 6 four-card draw - `37d30c8` (edge tests `2179070`, `fea7284`)
- Task 7 keep 80% and the lock-in button - `8af6e8a`
- Task 8 four columns, HUD level and run wiring - `b75bb9f`
- Task 9 docs, results row and the Windows build - `65abcf3` (uid chore `68ed06c`)
- Branch review fixes - `f9d8f23`: Sanctuary's reduction rank and a blessing's duration rank now reach the live
  run (`game/scenes/main.gd:1036`, `:863-870`), the Reach card previews the field its emitter actually reads,
  a zero-rank learn card reads "New spell", and reduction prints as a percentage. Live probe at rank 3 / rank 2:
  Sanctuary cut 21% of incoming damage, Zeal lasted 7.2 s.

Evidence: `TESTS 605 passed 0 failed`; a live arena probe (deleted) confirmed a Strength-ranked mace
(level 4, base 11.16, bar "Mace 4"), a four-card draw with a learn card, a replace card past four spells,
the lock visible only while four are held and unfinalised, and twelve post-lock draws with no learn or replace.
Windows export `builds/windows/HordeSurvival.exe` rebuilt (111,477,080 bytes).

Deferred on purpose: signatures only fold shield/duration/reduction (no movement or pull systems),
runes and auras capture their radius, duration and strength at cast time (the heal multiplier is
re-read on each pulse, `game/scenes/main.gd:1069-1071`, `:1123-1126`), and a replacement at rank 1
keeps nothing. Known debt: Reach on the seven emitter-debt rows (`projectile`, `line`, `mobility`,
`pull_zone`, `slow_field`, `orbit`, `delayed_strike`) only grows the flat auto-target range; a guest's
spell bar never shows a landed card's level (co-op build mirror is a follow-up); `Rarity.ability_levels`,
`Ability.heal_base()` and `DamageModel.ability_base` are now production-dead.

