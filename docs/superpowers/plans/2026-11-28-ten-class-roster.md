# Ten-Class Roster Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make all ten launch classes pickable and walking in the meadow — eight new generated bodies, per-class walk and attack animation, eight class rows with real seeded stats, eight ten-row kits, and a ten-class hero select.

**Architecture:** Bodies are code-generated `LowPolyMesh` assemblies in one new roster file; animation stays procedural in `ActorVisual.pose()` and becomes table-driven by a per-model profile; class power comes from data (a `classes.json` row, a kit JSON, and the existing `ClassKit`/`AbilityDef` projection) with stat deltas seeded into each member's `BuildState`. Hero select grows from a two-button column into a grid plus a detail panel. No new gameplay systems ship in this slice.

**Tech Stack:** Godot 4.7.2 (GDScript + JSON data), Forward Plus, headless test suite under `game/tests/`.

**Spec:** `docs/superpowers/specs/2026-11-28-ten-class-roster-design.md` — read it before Task 1. It carries the silhouette briefs, the stat table, the buff-deviation table, and the agent-facing decisions this plan turns into code.

## Global Constraints

- Suite command: `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`. A run must end `TESTS <n> passed 0 failed` and contain no `SCRIPT ERROR`. Test counts are a contract: `CODEX_HANDOFF.md:52` records the number, and Task 6 updates it.
- Import step: after the first `class_name ActorModelsRoster` is added, run `D:\GameDev\bin\godot.cmd --headless --path game --import` once before any test run.
- `git add game/` — name the path explicitly; never `git add -A`.
- Never round-trip source files through PowerShell 5.1 or Python `write_text` (it mangles UTF-8); write files with the editor tool and keep the repo's tab indentation in `.json`.
- `game/tests/run_all.gd` auto-discovers `test_*.gd`; every test extends `TestCase` (`RefCounted`), a test that asserts nothing fails the file, and tests must not `add_child` a `RefCounted` into the tree. Tree-bound tests follow `game/tests/test_cleric_model.gd`: `tree.root.add_child(main)`, `await tree.process_frame`, `_drop(node)` at the end.
- New test files: `test_roster_models.gd`, `test_roster_animation.gd`, `test_class_kits.gd`, `test_class_stats.gd`.
- Nothing in this slice may change `resolve_cast_for` (`main.gd:904-954`) or the enemy animation branches (`actor_visual.gd:129-144`).
- Roster order everywhere (JSON, kits, select screen): wizard, cleric, paladin, knight, rogue, assassin, ranger, sorcerer, necromancer, warlock.

## Review Focus

Five inputs the spec implies but its tests do not obviously cover; each line has a test in the task that owns the code.

1. **An `ActorVisual.Model` value with no dispatch arm.** Expectation: a loud error and no half-built body — never a silent wizard. (Task 1.)
2. **A guest member built by the host.** Expectation: the guest's seeded class stats match the host's, so host-side simulation does not desync movement. (Task 3.)
3. **A short-cast class with a fast weapon.** Expectation: knight (cast 90) on the longsword still yields a positive, human-scale cadence, not a zero/negative cooldown. (Task 3.)
4. **An innately deferred row on the select screen.** Expectation: `(soon)` appears exactly on deferred rows and never on live ones — the screen must not promise behaviour that does not exist. (Task 5.)
5. **An unknown class id handed to the shot tool.** Expectation: a printed refusal and exit code 1, not a picture of the cleric. (Task 1.)

---

### Task 1: Eight bodies, the model map, and a shot tool that can see them

**Files:**
- Create: `game/visuals/actor_models_roster.gd`
- Modify: `game/visuals/actor_visual.gd:5-10` (enum), `:39-56` (`_ready` dispatch), add `static func model_for_class` near the top of the class
- Modify: `game/scenes/main.gd:571-572`
- Modify: `game/tests/shot_model.gd:14-18`
- Test: `game/tests/test_roster_models.gd` (create)

**Interfaces:**
- Consumes: `LowPolyMesh` (`game/visuals/low_poly_mesh.gd`) — `box`, `oval`, `taper`, `segment`, `triangle`, `bake() -> ArrayMesh`; `ActorModels._part(parts, id, pivot, design)` and `_side(kind, side)` helper style (`game/visuals/actor_models.gd`); palette consts `INK`, `BONE`, `GOLD`, `STEEL` (copy the values into the roster file, they are small).
- Produces:
  - `class_name ActorModelsRoster` with `static func paladin() -> Dictionary`, `knight()`, `rogue()`, `assassin()`, `ranger()`, `sorcerer()`, `necromancer()`, `warlock()`, each returning `{part_id: {"pivot": Vector3, "mesh": ArrayMesh}}` for at least `body`, `head`, `arm_left`, `arm_right`, `leg_left`, `leg_right`.
  - `ActorVisual.Model` gains `PALADIN, KNIGHT, ROGUE, ASSASSIN, RANGER, SORCERER, NECROMANCER, WARLOCK` after `BRIAR_GUARD`.
  - `static func ActorVisual.model_for_class(class_id: String) -> Model` — exact mapping for the ten ids, `-1` for anything else.
  - `shot_model.gd` accepts any class id and `all`.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

const IDS := ["wizard", "cleric", "paladin", "knight", "rogue", "assassin",
	"ranger", "sorcerer", "necromancer", "warlock"]
const PARTS := ["body", "head", "arm_left", "arm_right", "leg_left", "leg_right"]

func test_model_for_class_is_total_over_the_roster() -> void:
	for id in IDS:
		assert_true(ActorVisual.model_for_class(id) >= 0, id)
	var seen := {}
	for id in IDS:
		var model := ActorVisual.model_for_class(id)
		assert_false(seen.has(model), "duplicate model for " + id)
		seen[model] = true

func test_unknown_class_is_refused() -> void:
	assert_eq(ActorVisual.model_for_class("dragon"), -1)

func test_every_body_has_the_six_parts_and_geometry() -> void:
	for id in IDS:
		var parts: Dictionary = ActorVisual._model_parts(ActorVisual.model_for_class(id))
		for part in PARTS:
			assert_true(parts.has(part), id + " missing " + part)
			var mesh: ArrayMesh = parts[part]["mesh"]
			assert_true(mesh != null, id + " " + part)
			assert_true(mesh.get_surface_count() > 0, id + " " + part)
			assert_true(mesh.surface_get_array_len(0) > 0, id + " " + part)

func test_the_ten_bodies_are_not_one_body() -> void:
	var counts := {}
	for id in IDS:
		var parts: Dictionary = ActorVisual._model_parts(ActorVisual.model_for_class(id))
		var total := 0
		for part in PARTS:
			total += (parts[part]["mesh"] as ArrayMesh).surface_get_array_len(0)
		counts[total] = str(counts.get(total, "")) + id
	assert_eq(counts.size(), IDS.size(), "two bodies share a vertex count: " + str(counts))

func test_unmapped_enum_fails_loudly_instead_of_building_a_wizard() -> void:
	var rig := ActorVisual.new()
	rig.model = 99 as ActorVisual.Model
	tree.root.add_child(rig)
	assert_eq(rig.get_child_count(), 0)
	_drop(rig)
```

`ActorVisual._model_parts(model)` is the small new seam the test needs: `static func _model_parts(model: Model) -> Dictionary` returning `{}` for unmapped values (and the cached builder result otherwise). `_ready()` uses it too, so the dispatch lives in one place.

- [ ] **Step 2: Run the test to verify it fails**

Run: `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`
Expected: `SCRIPT ERROR` / parse failure on `ActorVisual.model_for_class` — the function does not exist yet.

- [ ] **Step 3: Add the enum, the map and the dispatch**

In `game/visuals/actor_visual.gd`, extend `enum Model` and add:

```gdscript
const CLASS_MODELS := {
	"wizard": Model.WIZARD, "cleric": Model.CLERIC, "paladin": Model.PALADIN,
	"knight": Model.KNIGHT, "rogue": Model.ROGUE, "assassin": Model.ASSASSIN,
	"ranger": Model.RANGER, "sorcerer": Model.SORCERER,
	"necromancer": Model.NECROMANCER, "warlock": Model.WARLOCK,
}

static func model_for_class(class_id: String) -> Model:
	return CLASS_MODELS.get(class_id, -1)

static func _model_parts(model: Model) -> Dictionary:
	match model:
		Model.WIZARD: return ActorModels.wizard()
		Model.CLERIC: return ActorModels.cleric()
		Model.PALADIN: return ActorModelsRoster.paladin()
		# … one arm per new model, plus the three enemy models, all returning
		# the same shape ActorModels already returns.
		_:
			push_error("ActorVisual: unmapped model %d" % int(model))
			return {}
```

`_ready()`'s `match` becomes `var parts := _model_parts(model)` then `if parts.is_empty(): return` before building children; `_models` caching keys off `model` and must never be indexed with a missing key (write through `_models.get(model, {})`).

- [ ] **Step 4: Build the eight bodies**

Create `game/visuals/actor_models_roster.gd` with `class_name ActorModelsRoster`, the mirrored palette consts, and the eight builders. Follow each class's silhouette brief from the spec §1 (table at lines 161-172) — that table is the acceptance criterion: the class must read at 20 m and from behind. Weapon-in-arm rule: the weapon is part of the `arm_left` or `arm_right` mesh so `pose()` swings it (wizard's staff at `actor_models.gd:120-140` is the pattern; cleric's mace in `arm_right` at `:225-231`). Extra decorative parts are allowed and static — `pose()` drives only the six required parts plus `tail`.

- [ ] **Step 5: Point the run at the map and extend the shot tool**

`game/scenes/main.gd:571-572` becomes:

```gdscript
member.wizard.body_model = ActorVisual.model_for_class(member_class)
```

`game/tests/shot_model.gd`: replace the ternary at `:18` with `var model := ActorVisual.model_for_class(target)`; when `target == "all"`, iterate `ClassRegistry.load_all("res://classes/classes.json").keys()`, build one rig per class on a widened stage, and save `<class>.png` per class; when the map returns `-1`, `push_error("shot_model: unknown target '" + target + "'")` and `quit(1)`.

- [ ] **Step 6: Run the tests to verify they pass**

Run: `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`
Expected: all green including the four new tests; `test_cleric_model.gd` unchanged and still green.

- [ ] **Step 7: Render and eyeball the ten bodies**

Run: `D:\GameDev\bin\godot.cmd --path game --script res://tests/shot_model.gd -- all`
Expected: `builds/shots/wizard.png` … `warlock.png`. Open them; check each class against its brief and that no two silhouettes read the same. Re-pose any that fail before committing.

- [ ] **Step 8: Commit**

```bash
git add game/visuals/actor_models_roster.gd game/visuals/actor_visual.gd game/scenes/main.gd game/tests/shot_model.gd game/tests/test_roster_models.gd
git commit -m "feat: eight generated class bodies and a total class-to-model map"
```

---

### Task 2: Walk profiles and fallback attack styles

**Files:**
- Modify: `game/visuals/actor_visual.gd:100-150` (`pose` and the wizard/cleric else-branch)
- Test: `game/tests/test_roster_animation.gd` (create)

**Interfaces:**
- Consumes: `ActorVisual.model_for_class` and the ten models from Task 1.
- Produces: `static func _profile(model: Model) -> Dictionary` returning `{stride, arm_swing, arm_lift, lean, attack, weapon_arm}` for the ten class models and `{}` for the enemy models; `pose()` consumes it. Signature of `pose` is unchanged: `pose(heading: Vector3, speed: float, delta: float, attack: float)`.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

const STYLES := ["cast", "swing", "overhead", "thrust", "stab", "draw", "incant"]
const IDS := ["wizard", "cleric", "paladin", "knight", "rogue", "assassin",
	"ranger", "sorcerer", "necromancer", "warlock"]

func test_every_class_model_has_a_complete_profile() -> void:
	for id in IDS:
		var p := ActorVisual._profile(ActorVisual.model_for_class(id))
		for key in ["stride", "arm_swing", "arm_lift", "lean", "attack", "weapon_arm"]:
			assert_true(p.has(key), id + " profile missing " + key)
		assert_true(p["attack"] in STYLES, id + " style " + str(p["attack"]))
		assert_true(p["weapon_arm"] in ["left", "right"], id)
		assert_true(float(p["stride"]) > 0.0, id)

func test_enemy_models_keep_their_own_motion() -> void:
	for model in [ActorVisual.Model.BONE_RAIDER, ActorVisual.Model.BRAMBLE_HOUND, ActorVisual.Model.BRIAR_GUARD]:
		assert_true(ActorVisual._profile(model).is_empty(), str(model))

func test_each_style_moves_an_arm_at_the_strike_and_rests_after() -> void:
	for id in IDS:
		var rig := ActorVisual.new()
		rig.model = ActorVisual.model_for_class(id)
		tree.root.add_child(rig)
		var arms: Array[Node3D] = [rig._arm_left, rig._arm_right]
		var rest: Array = []
		rig.pose(Vector3.BACK, 0.0, 0.016, 0.0)
		for arm in arms:
			rest.append(arm.rotation)
		rig.pose(Vector3.BACK, 0.0, 0.016, 0.5)
		var moved := false
		for i in arms.size():
			if arms[i].rotation.distance_to(rest[i]) > deg_to_rad(10.0):
				moved = true
		assert_true(moved, id + " strike moves neither arm")
		rig.pose(Vector3.BACK, 0.0, 0.016, 0.0)
		for i in arms.size():
			assert_almost_eq(arms[i].rotation.x, rest[i].x, 0.02, id + " arm did not settle")
		_drop(rig)
```

`_arm_left` / `_arm_right` already exist as members (`actor_visual.gd:67-73`). `_profile` is static and returns `{}` for enemies so this test pins the seam the spec describes.

- [ ] **Step 2: Run the test to verify it fails**

Run: the suite command. Expected: parse error on `ActorVisual._profile` (does not exist).

- [ ] **Step 3: Add the profile table**

```gdscript
static func _profile(model: Model) -> Dictionary:
	match model:
		Model.WIZARD:      return {"stride": 3.7, "arm_swing": 0.30, "arm_lift": 0.10, "lean": 0.00, "attack": "cast",    "weapon_arm": "left"}
		Model.CLERIC:      return {"stride": 3.7, "arm_swing": 0.34, "arm_lift": 0.05, "lean": 0.00, "attack": "swing",   "weapon_arm": "right"}
		Model.PALADIN:     return {"stride": 3.4, "arm_swing": 0.28, "arm_lift": 0.08, "lean": 0.05, "attack": "overhead","weapon_arm": "right"}
		Model.KNIGHT:      return {"stride": 3.2, "arm_swing": 0.26, "arm_lift": 0.06, "lean": 0.06, "attack": "overhead","weapon_arm": "right"}
		Model.ROGUE:       return {"stride": 4.3, "arm_swing": 0.40, "arm_lift": 0.12, "lean": 0.08, "attack": "stab",    "weapon_arm": "right"}
		Model.ASSASSIN:    return {"stride": 4.4, "arm_swing": 0.42, "arm_lift": 0.10, "lean": 0.10, "attack": "stab",    "weapon_arm": "right"}
		Model.RANGER:      return {"stride": 3.9, "arm_swing": 0.32, "arm_lift": 0.14, "lean": 0.05, "attack": "draw",    "weapon_arm": "left"}
		Model.SORCERER:    return {"stride": 3.6, "arm_swing": 0.30, "arm_lift": 0.16, "lean": 0.00, "attack": "incant",  "weapon_arm": "right"}
		Model.NECROMANCER: return {"stride": 3.5, "arm_swing": 0.28, "arm_lift": 0.12, "lean": 0.00, "attack": "cast",    "weapon_arm": "left"}
		Model.WARLOCK:     return {"stride": 3.8, "arm_swing": 0.36, "arm_lift": 0.14, "lean": 0.02, "attack": "incant",  "weapon_arm": "right"}
		_:                 return {}
```

- [ ] **Step 4: Drive `pose()` from the profile**

Keep every enemy branch byte for byte. Replace only the wizard/cleric else-branch (`:145-148`):

- `stride` replaces the literal `3.7`; `arm_swing`/`arm_lift` replace the wizard's arm numbers in the shared idle sway.
- `lean` adds the forward body tilt while `_stride_weight > 0`.
- `match profile["attack"]` supplies the strike motion. The `cast` arm reproduces today's exact wizard motion (`_arm_left.rotation.x *= 0.49; += strike * 0.82; _arm_left.rotation.z = strike * 0.29`) so the wizard is unchanged. `swing` arcs `weapon_arm` across the body; `overhead` lifts both arms and brings them down through the strike; `thrust` punches the weapon arm straight forward while the other braces; `stab` alternates short jabs; `draw` pushes the bow arm out and pulls the string arm back, releasing at the strike; `incant` extends both arms, palms forward, with a peak tremble.
- Every style writes its own `rotation.z` each frame (the raider's pattern at `:143`), so no arm stays twisted after a cast. Magnitudes are the implementer's judgement; the test's bar is "an arm moves > 10° at the strike and every arm settles back within 0.02 rad".

- [ ] **Step 5: Run the tests to verify they pass**

Run: the suite command. Expected: green. Then render before/after shots of the wizard to confirm the cast arm is unchanged:

`D:\GameDev\bin\godot.cmd --path game --script res://tests/shot_model.gd -- wizard` and the same for `cleric` (the cleric's strike now visibly moves the mace arm — that change is intended and recorded in the spec).

- [ ] **Step 6: Commit**

```bash
git add game/visuals/actor_visual.gd game/tests/test_roster_animation.gd
git commit -m "feat: per-class walk profiles and fallback attack styles"
```

---

### Task 3: Ten class rows, real seeded stats, and openers

**Files:**
- Modify: `game/classes/classes.json` (append eight rows)
- Modify: `game/classes/class_openers.json` (add eight entries)
- Modify: `game/classes/class_registry.gd:20-31` (`innate_bonus` honours `scales`)
- Modify: `game/scenes/main.gd:563-567` (append the seed after the meta loop)
- Modify: `game/tests/test_class_registry.gd`, `game/tests/test_hero_select.gd` (expectations that the roster count changes)
- Test: `game/tests/test_class_stats.gd` (create)

**Interfaces:**
- Consumes: `ClassRegistry.load_all(path) -> Dictionary`, `get_class_row(id) -> Dictionary`, `innate_bonus(row, level) -> Dictionary`; `BuildState.stat_total(name) -> float` and `stats: Dictionary`; `Main.start_run(class_id)`, `Main.make_member(id, class_id)`.
- Produces: ten rows in `classes.json`; `ClassRegistry.innate_bonus` returning `factor == 1.0` for rows with `"scales": false`; every member's `build.stats` seeded with `row.move_speed - 100`, `row.cast_speed - 100`, `row.crit_chance - 5` added to whatever meta already wrote.

- [ ] **Step 1: Write the failing tests**

New `game/tests/test_class_stats.gd` (tree-bound, modelled on `test_cleric_model.gd`'s `_boot`/`_drop`):

```gdscript
extends TestCase

const EXPECTED := {
	"wizard": {"move": 0.0, "cast": 5.0, "crit": 0.0},
	"cleric": {"move": -5.0, "cast": 0.0, "crit": 0.0},
	"paladin": {"move": -5.0, "cast": -5.0, "crit": 0.0},
	"knight": {"move": -10.0, "cast": -10.0, "crit": 0.0},
	"rogue": {"move": 15.0, "cast": 10.0, "crit": 0.0},
	"assassin": {"move": 10.0, "cast": 0.0, "crit": 5.0},
	"ranger": {"move": 5.0, "cast": 5.0, "crit": 0.0},
	"sorcerer": {"move": 0.0, "cast": 15.0, "crit": 0.0},
	"necromancer": {"move": -5.0, "cast": -5.0, "crit": 0.0},
	"warlock": {"move": 0.0, "cast": -5.0, "crit": 0.0},
}

func test_every_class_seeds_its_stat_deviation() -> void:
	for id in EXPECTED:
		var main := _boot("knight")
		var member: PartyMember = main.make_member(0, str(id))
		var e: Dictionary = EXPECTED[id]
		assert_almost_eq(member.build.stat_total("Move Speed"), e["move"], 0.001, id)
		assert_almost_eq(member.build.stat_total("Cast Speed"), e["cast"], 0.001, id)
		assert_almost_eq(member.build.stat_total("Critical Chance"), e["crit"], 0.001, id)
		_drop(main)

func test_guest_members_get_the_same_seed_as_the_host() -> void:
	var main := _boot("knight")
	var host: PartyMember = main.make_member(0, "knight")
	var guest: PartyMember = main.make_member(1, "knight")
	assert_almost_eq(host.build.stat_total("Move Speed"), guest.build.stat_total("Move Speed"), 0.001)
	assert_almost_eq(host.build.stat_total("Cast Speed"), guest.build.stat_total("Cast Speed"), 0.001)
	_drop(main)

func test_a_knight_body_actually_moves_slower_than_a_rogue() -> void:
	var main := _boot("knight")
	assert_almost_eq(main.party.members[0].wizard.body.speed_multiplier, 0.9, 0.001)
	_drop(main)

func test_short_cast_and_fast_weapon_keep_a_human_cadence() -> void:
	# Knight: cast speed 90 on the 1.0 s longsword must remain a positive cadence.
	var kit := ClassKit.definition_for("knight", "longsword")
	assert_true(kit.cadence / 0.9 > 0.5, "cadence %f" % (kit.cadence / 0.9))
	assert_true(kit.cadence / 0.9 < 2.0)
```

`_boot(profile)` is the local helper `test_cleric_model.gd` already demonstrates: a `Main` with a unique `profile_path` under `user://`, added to `tree.root`.

Extend `game/tests/test_class_registry.gd`:

```gdscript
func test_roster_is_ten_rows_in_roster_order() -> void:
	var rows := ClassRegistry.load_all("res://classes/classes.json")
	assert_eq(rows.size(), 10)
	assert_eq(rows.keys(), ["wizard", "cleric", "paladin", "knight", "rogue",
		"assassin", "ranger", "sorcerer", "necromancer", "warlock"])

func test_new_rows_spot_checks() -> void:
	assert_eq(int(ClassRegistry.get_class_row("paladin")["max_hp"]), 125)
	assert_eq(int(ClassRegistry.get_class_row("knight")["max_hp"]), 140)
	assert_eq(int(ClassRegistry.get_class_row("assassin")["crit_chance"]), 10)
	for id in ["paladin", "knight", "rogue", "assassin", "ranger", "sorcerer", "necromancer", "warlock"]:
		var row := ClassRegistry.get_class_row(id)
		assert_eq((row["innates"] as Array).size(), 3, id)
		assert_eq(row["innates"][0]["kind"], "party", id)

func test_deferred_rows_are_the_new_innates_plus_martrys_grip() -> void:
	var deferred := 0
	for id in ClassRegistry.load_all("res://classes/classes.json"):
		for innate in ClassRegistry.get_class_row(str(id))["innates"]:
			if innate.get("deferred", false):
				deferred += 1
	assert_eq(deferred, 25)
	var wizard_deferred := 0
	for innate in ClassRegistry.get_class_row("wizard")["innates"]:
		if innate.get("deferred", false):
			wizard_deferred += 1
	assert_eq(wizard_deferred, 0)

func test_non_scaling_innates_ignore_level() -> void:
	var row := ClassRegistry.get_class_row("cleric")
	var bonus := ClassRegistry.innate_bonus(row, 20)
	assert_almost_eq(bonus["value"], 1.3, 0.001)  # pickup x1.3 has "scales": false
```

Adjust the existing registry assertions that hardcode `2` rows, and in `game/tests/test_hero_select.gd` change the row count to 10, the expected order to the roster order, `choose(9)` to `choose(10)` (index 9 is now the warlock), and add `assert_eq(_ids[9], "warlock")` via `choose(9)` emitting `["warlock"]`.

- [ ] **Step 2: Run to verify they fail**

Run: the suite. Expected: `rows.size()` is 2, `paladin` row missing, `innate_bonus` factor still scales the pickup multiplier, stat totals zero.

- [ ] **Step 3: Add the eight class rows**

Append to `game/classes/classes.json`, in roster order, matching the existing tab-indented formatting and float style. Stats from the spec table (§3); innates as below. `kind` is `party` for slot 1, `self` for slot 2 and `unique` for slot 3 (the existing rows' convention), every new innate carries `"deferred": true`, and multiplier/flat party innates also carry `"scales": false`.

| id | party innate `id` / `effect` / `value` / label |
|---|---|
| paladin | `paladin_party` / `armour_add` / 2 / "+2 party Armour" (`scales:false`) |
| knight | `knight_party` / `max_health_mult` / 1.05 / "+5% party Max Health" (`scales:false`) |
| rogue | `rogue_party` / `move_speed_mult` / 1.10 / "+10% party Move Speed" (`scales:false`) |
| assassin | `assassin_party` / `kill_rush` / 0.05 / "+5% damage for 5 s per kill, cap +15%" |
| ranger | `ranger_party` / `revive_speed_mult` / 1.15 / "+15% party Revive Speed" (`scales:false`) |
| sorcerer | `sorcerer_party` / `reroll_add` / 1 / "+1 party reroll" (`scales:false`) |
| necromancer | `necromancer_party` / `bounty_mult` / 1.10 / "+10% party Bounty" (`scales:false`) |
| warlock | `warlock_party` / `high_health_damage` / 0.08 / "+8% damage to enemies above 50% health" |

| id | affinity innate `id` / `effect` / `value` / label (`scales:false` throughout) |
|---|---|
| paladin | `paladin_affinity` / `armour_upgrade_mult` / 1.20 / "armour upgrades x1.2" |
| knight | `knight_affinity` / `damage_upgrade_mult` / 1.20 / "damage upgrades x1.2" |
| rogue | `rogue_affinity` / `dodge_upgrade_mult` / 1.20 / "dodge upgrades x1.2" |
| assassin | `assassin_affinity` / `crit_damage_upgrade_mult` / 1.20 / "crit damage upgrades x1.2" |
| ranger | `ranger_affinity` / `crit_chance_upgrade_mult` / 1.20 / "crit chance upgrades x1.2" |
| sorcerer | `sorcerer_affinity` / `cast_speed_upgrade_mult` / 1.20 / "cast speed upgrades x1.2" |
| necromancer | `necromancer_affinity` / `ability_size_upgrade_mult` / 1.20 / "ability size upgrades x1.2" |
| warlock | `warlock_affinity` / `max_health_upgrade_mult` / 1.20 / "max health upgrades x1.2" |

| id | unique innate `id` / `effect` / `value` / label |
|---|---|
| paladin | `paladin_heal_armour` / `heal_grants_armour` / 5 / "Heals that restore missing health grant +5 Armour for 10 s (cap 10)" |
| knight | `knight_absorb` / `kill_absorb` / 2 / "Each kill grants +2 damage absorption, up to 30; you cannot dodge" |
| rogue | `rogue_slippery` / `dodge_speed` / 0.15 / "Slippery: dodging briefly raises your speed" |
| assassin | `assassin_killing_blow` / `killing_blow` / 0.15 / "Killing Blow: hits below 15% health execute; bosses at reduced effect" |
| ranger | `ranger_marked_prey` / `marked_prey` / 0.10 / "Marked Prey: marked enemies take 10% more damage from all sources" |
| sorcerer | `sorcerer_overcharge` / `overcharge` / 0.15 / "Overcharge: 15% chance to cast an ability twice" |
| necromancer | `necromancer_soul_harvest` / `soul_harvest` / 0.01 / "Soul Harvest: +1% ability damage per minion kill, up to +30%" |
| warlock | `warlock_pact_price` / `pact_price` / 0.80 / "Pact Price: your demons explode for 80% of their damage on death" |

- [ ] **Step 4: Make `innate_bonus` honour `scales`, add the openers, seed the stats**

`class_registry.gd`, inside `innate_bonus` after the factor is computed:

```gdscript
var factor := 1.0 if not row.get("scales", true) else 0.25 + 0.75 * clampf((level - 1) / 19.0, 0.0, 1.0)
```

`class_openers.json` becomes `{"wizard": "arcane_bolt", "cleric": "mace", "paladin": "warhammer", "knight": "longsword", "rogue": "twin_daggers", "assassin": "dagger", "ranger": "longbow", "sorcerer": "arcane_dart", "necromancer": "death_bolt", "warlock": "shadow_bolt"}`.

`main.gd`, immediately after the meta loop at `:563-567` (after it, never before — meta assigns those same three keys):

```gdscript
# Class baselines live in build.stats so every consumer of stat_total sees them.
# Seeded for every member: the host simulates the guest body too.
var stats: Dictionary = member.build.stats
stats["Move Speed"] = stats.get("Move Speed", 0.0) + float(row.get("move_speed", 100.0)) - 100.0
stats["Cast Speed"] = stats.get("Cast Speed", 0.0) + float(row.get("cast_speed", 100.0)) - 100.0
stats["Critical Chance"] = stats.get("Critical Chance", 0.0) + float(row.get("crit_chance", 5.0)) - 5.0
```

- [ ] **Step 5: Run the tests to verify they pass**

Run: the suite. Expected: green apart from anything Task 4 must satisfy later; `test_hero_select` green with ten rows in a tall column (the layout rebuild is Task 5).

- [ ] **Step 6: Commit**

```bash
git add game/classes/classes.json game/classes/class_openers.json game/classes/class_registry.gd game/scenes/main.gd game/tests/test_class_registry.gd game/tests/test_class_stats.gd game/tests/test_hero_select.gd
git commit -m "feat: ten class rows with seeded stats, innates and openers"
```

---

### Task 4: The eight kits

**Files:**
- Create: `game/classes/paladin.json`, `knight.json`, `rogue.json`, `assassin.json`, `ranger.json`, `sorcerer.json`, `necromancer.json`, `warlock.json`
- Modify: `game/tests/test_aspect_rows.gd` (widen the `["wizard", "cleric"]` loops to every class)
- Test: `game/tests/test_class_kits.gd` (create)

**Interfaces:**
- Consumes: `ClassKit.rows_for(class_id) -> Array`, `definition_for(class_id, ability_id) -> AbilityDef`, `ClassRegistry.load_all`; `Aspects.expressible(aspect: String, row: Dictionary) -> bool`.
- Produces: one kit file per class, ten rows each with the opener at index 0 and ids matching `class_openers.json`; buff rows carrying an `"intent"` string when the designed effect has no live form.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

const EMITTERS := ["weapon", "projectile", "nova", "barrier", "blessing", "aura",
	"placed_rune", "line", "pull_zone", "mobility", "orbit", "slow_field",
	"delayed_strike", "summon_persistent", "raise_corpse"]
const BUFF_KEYS := ["damage_bonus", "cast_speed_bonus", "speed_bonus", "dodge_bonus", "reduction", "base_heal"]

func _rows() -> Dictionary:
	return ClassRegistry.load_all("res://classes/classes.json")

func test_every_class_has_a_kit_with_its_opener_first() -> void:
	var openers := JSON.parse_string(FileAccess.get_file_as_string("res://classes/class_openers.json")) as Dictionary
	assert_eq(openers.size(), 10)
	for id in _rows():
		var rows := ClassKit.rows_for(str(id))
		assert_true(rows.size() >= 9, str(id) + " kit rows " + str(rows.size()))
		assert_true(openers.has(str(id)), str(id) + " has no opener")
		assert_eq(str(rows[0]["id"]), str(openers[str(id)]), str(id) + " opener is not row 0")

func test_kit_rows_are_well_formed() -> void:
	for id in _rows():
		var seen := {}
		for row in ClassKit.rows_for(str(id)):
			assert_true(EMITTERS.has(str(row["emitter"])), str(id) + " " + str(row.get("id")))
			assert_false(seen.has(str(row["id"])), "duplicate id " + str(row["id"]))
			seen[row["id"]] = true
			assert_true(row.has("name"), str(row["id"]) + " has no name")
			for aspect in row.get("aspects", []):
				assert_true(Aspects.expressible(str(aspect), row), "%s/%s: %s" % [id, row["id"], aspect])
			if str(row["emitter"]) in ["blessing", "aura"]:
				var live := false
				for key in BUFF_KEYS:
					if float(row.get(key, 0.0)) != 0.0:
						live = true
				assert_true(live, str(row["id"]) + " buff row has no live key")

func test_cleric_is_the_only_short_kit() -> void:
	for id in _rows():
		var expected := 9 if str(id) == "cleric" else 10
		assert_eq(ClassKit.rows_for(str(id)).size(), expected, str(id))

func test_inert_rows_are_data_only_not_broken() -> void:
	# A row with no damage and no heal resolves, and its definition carries zeros.
	for pair in [["rogue", "dash"], ["ranger", "backstep"], ["warlock", "hellgate"], ["necromancer", "grasping_hands"]]:
		var def := ClassKit.definition_for(str(pair[0]), str(pair[1]))
		assert_eq(def.base_1, 0.0)
		assert_eq(def.base_heal, 0.0)
```

- [ ] **Step 2: Run to verify it fails**

Run: the suite. Expected: `ClassKit.rows_for("paladin")` is empty; opener assertions fail on ten.

- [ ] **Step 3: Author the eight kits**

One flat JSON array per file, tab-indented exactly like `game/classes/wizard.json`, one object per row with `id`, `name`, `emitter`, and only the keys the row uses. Emitters are authored as designed even where the behaviour does not exist yet (the wizard already ships six such rows). Numbers below are first-pass and are the values the plan decides; `base`/`base_heal`/`cooldown` are floats.

**`game/classes/paladin.json`**

| id | name | emitter | base | base_heal | cd | radius | dur | extra |
|---|---|---|---|---|---|---|---|---|
| warhammer | Warhammer | weapon | 12 | — | 1.2 | 2.7 | — | `arc_degrees` 110 |
| hammerfall | Hammerfall | delayed_strike | 55 | — | 12 | 4 | — | `delay` 1.2, `stun` 0.6 |
| charge | Charge | mobility | 18 | — | 9 | 3 | — | `distance` 8 |
| aegis | Aegis | barrier | — | — | 16 | 3 | 8 | `shield` 45 |
| hand_of_the_fallen | Hand of the Fallen | nova | — | 35 | 9 | 3.5 | — | `instant` true, `intent` "a blessing that heals" |
| vow_of_vigour | Vow of Vigour | barrier | — | — | 18 | 3 | 10 | `shield` 35, `intent` "party +max HP and armour" |
| judgement | Judgement | nova | 30 | — | 8 | 5.5 | — | `knockback` 3 |
| warding_ground | Warding Ground | placed_rune | 8 | 4 | 14 | 3.5 | 8 | `intent` "ally armour inside, enemies slowed" |
| unbroken_line | Unbroken Line | aura | — | — | 18 | 6 | 6 | `reduction` 0.15 |
| martyrs_vow | Martyr's Vow | aura | — | — | 24 | 6 | 5 | `reduction` 0.20, `intent` "shares incoming damage" |

Aspects: every damage row `[strength, speed, reach]`; add `multicast` on weapon/nova and on placed_rune rows with damage; barrier rows `[shield, duration, reach]`; aura rows `[reach, duration, reduction]`; blessing rows `[speed, duration]`.

**`game/classes/knight.json`**

| id | name | emitter | base | base_heal | cd | radius | dur | extra |
|---|---|---|---|---|---|---|---|---|
| longsword | Longsword | weapon | 11 | — | 1.0 | 2.6 | — | `arc_degrees` 105 |
| shield_bash | Shield Bash | nova | 25 | — | 7 | 4 | — | `stun` 0.5 |
| whirl | Whirl | orbit | 8 | — | 0 | 2.4 | 8 | — |
| lunge | Lunge | mobility | 15 | — | 8 | 2.5 | — | `distance` 7 |
| iron_guard | Iron Guard | barrier | — | — | 15 | 3 | 8 | `shield` 45 |
| warcry | Warcry | blessing | — | — | 14 | — | 6 | `damage_bonus` 0.25, `intent` "party +damage" |
| ground_slam | Ground Slam | nova | 32 | — | 9 | 5 | — | `stun` 0.4 |
| banner | Banner | placed_rune | 6 | 4 | 14 | 3.5 | 10 | — |
| crushing_blow | Crushing Blow | delayed_strike | 58 | — | 13 | 3.5 | — | `delay` 1.2 |
| hold_the_line | Hold the Line | aura | — | — | 18 | 6 | 6 | `reduction` 0.15, `intent` "reflect damage" |

**`game/classes/rogue.json`**

| id | name | emitter | base | base_heal | cd | radius | dur | extra |
|---|---|---|---|---|---|---|---|---|
| twin_daggers | Twin Daggers | weapon | 8 | — | 0.9 | 2.4 | — | `arc_degrees` 100 |
| fan_of_knives | Fan of Knives | projectile | 16 | — | 3.0 | 2.4 | — | — |
| ricochet | Ricochet | projectile | 18 | — | 2.5 | 2.6 | — | — |
| dash | Dash | mobility | — | — | 6 | 2.5 | — | `distance` 8 |
| shadowstep | Shadowstep | mobility | — | — | 10 | 2.5 | — | `distance` 7 |
| caltrops | Caltrops | placed_rune | 7 | — | 12 | 3.5 | 8 | `slow` 0.3 |
| smoke_bomb | Smoke Bomb | slow_field | — | — | 15 | 4.5 | 5 | `slow` 0.35 |
| cutpurse | Cutpurse | blessing | — | — | 14 | — | 6 | `speed_bonus` 0.20, `intent` "extra gold" |
| evasion | Evasion | blessing | — | — | 20 | — | 6 | `dodge_bonus` 0.20 |
| blade_dance | Blade Dance | nova | 24 | — | 7 | 4 | — | — |

**`game/classes/assassin.json`**

| id | name | emitter | base | base_heal | cd | radius | dur | extra |
|---|---|---|---|---|---|---|---|---|
| dagger | Dagger | weapon | 9 | — | 0.9 | 2.4 | — | `arc_degrees` 95 |
| ghost_step | Ghost Step | mobility | — | — | 9 | 2.5 | — | `distance` 8 |
| backstab | Backstab | mobility | 40 | — | 8 | 2.5 | — | `distance` 4 |
| bladestorm | Bladestorm | orbit | 7 | — | 0 | 2.4 | 8 | — |
| assassinate | Assassinate | delayed_strike | 60 | — | 12 | 2.5 | — | `delay` 0.6 |
| garrote | Garrote | line | 30 | — | 6 | 1.2 | 1.0 | `root` 1.0 |
| thousand_cuts | Thousand Cuts | nova | 26 | — | 8 | 3.5 | — | — |
| killers_focus | Killer's Focus | blessing | — | — | 14 | — | 6 | `damage_bonus` 0.25, `intent` "+crit damage, execution threshold" |
| deaths_ledger | Death's Ledger | aura | — | — | 16 | 6 | 6 | `reduction` 0.10, `intent` "+20% damage to enemies below 25%" |
| shadow_twin | Shadow Twin | summon_persistent | — | — | 16 | 2.5 | 0 | — |

**`game/classes/ranger.json`**

| id | name | emitter | base | base_heal | cd | radius | dur | extra |
|---|---|---|---|---|---|---|---|---|
| longbow | Longbow | weapon | 10 | — | 1.1 | 2.8 | — | `arc_degrees` 90 |
| aimed_shot | Aimed Shot | projectile | 20 | — | 1.4 | 2.6 | — | `pierce` true |
| volley | Volley | nova | 26 | — | 8 | 5 | — | — |
| piercing_shot | Piercing Shot | line | 32 | — | 6 | 1.2 | — | — |
| rain_of_arrows | Rain of Arrows | delayed_strike | 52 | — | 13 | 4.5 | — | `delay` 1.3 |
| snare_trap | Snare Trap | placed_rune | 8 | — | 12 | 3 | 8 | `root` 0.8 |
| barbed_net | Barbed Net | slow_field | — | — | 15 | 4.5 | 5 | `slow` 0.4 |
| backstep | Backstep | mobility | — | — | 7 | 2.5 | — | `distance` 6 |
| camouflage | Camouflage | blessing | — | — | 16 | — | 6 | `speed_bonus` 0.25, `intent` "stealth" |
| hunting_grounds | Hunting Grounds | aura | — | — | 16 | 6 | 8 | `reduction` 0.10, `intent` "marked prey takes more damage" |

**`game/classes/sorcerer.json`**

| id | name | emitter | base | base_heal | cd | radius | dur | extra |
|---|---|---|---|---|---|---|---|---|
| arcane_dart | Arcane Dart | projectile | 18 | — | 1.2 | 2.5 | — | — |
| discharge | Discharge | nova | 28 | — | 7 | 4.5 | — | — |
| force_lance | Force Lance | line | 34 | — | 5 | 1.2 | — | — |
| cataclysm | Cataclysm | delayed_strike | 60 | — | 14 | 4.5 | — | `delay` 1.5 |
| rift_step | Rift Step | mobility | 20 | — | 9 | 3 | — | `distance` 8 |
| double_vision | Double Vision | blessing | — | — | 20 | — | 6 | `cast_speed_bonus` 0.30, `intent` "every cast twice for 6 s" |
| orbiting_orbs | Orbiting Orbs | orbit | 7 | — | 0 | 2.4 | 8 | — |
| charged_ground | Charged Ground | placed_rune | 9 | — | 13 | 3 | 8 | — |
| mana_font | Mana Font | aura | — | 3 | 0 | 6 | 8 | `intent` "party +cast speed" |
| fracture | Fracture | slow_field | 15 | — | 12 | 5 | 5 | `slow` 0.35 |

**`game/classes/necromancer.json`**

| id | name | emitter | base | base_heal | cd | radius | dur | extra |
|---|---|---|---|---|---|---|---|---|
| death_bolt | Death Bolt | projectile | 17 | — | 1.2 | 2.5 | — | — |
| raise_skeleton_warrior | Raise Skeleton Warrior | summon_persistent | — | — | 14 | 2.5 | 0 | — |
| raise_skeleton_archer | Raise Skeleton Archer | summon_persistent | — | — | 14 | 2.5 | 0 | — |
| reanimate | Reanimate | summon_persistent | — | — | 18 | 2.5 | 0 | — |
| risen_husk | Risen Husk | summon_persistent | — | — | 16 | 2.5 | 0 | — |
| bone_colossus | Bone Colossus | summon_persistent | — | — | 24 | 2.5 | 0 | — |
| siphoning_beam | Siphoning Beam | line | 28 | 6 | 6 | 1.2 | — | — |
| decay_field | Decay Field | placed_rune | 6 | — | 13 | 3.5 | 8 | — |
| grasping_hands | Grasping Hands | slow_field | — | — | 14 | 4.5 | 4 | `slow` 0.5 |
| soul_burst | Soul Burst | nova | — | 30 | 9 | 4 | — | `instant` true, `intent` "heals own summons" |

**`game/classes/warlock.json`**

| id | name | emitter | base | base_heal | cd | radius | dur | extra |
|---|---|---|---|---|---|---|---|---|
| shadow_bolt | Shadow Bolt | projectile | 18 | — | 1.2 | 2.5 | — | — |
| imp_pack | Imp Pack | summon_persistent | — | — | 14 | 2.5 | 0 | — |
| hell_hound | Hell Hound | summon_persistent | — | — | 14 | 2.5 | 0 | — |
| hellcaster | Hellcaster | summon_persistent | — | — | 15 | 2.5 | 0 | — |
| bulwark | Bulwark | summon_persistent | — | — | 16 | 2.5 | 0 | — |
| rupture_imp | Rupture Imp | summon_persistent | — | — | 15 | 2.5 | 0 | — |
| soul_lance | Soul Lance | line | 32 | — | 6 | 1.2 | — | — |
| hellgate | Hellgate | pull_zone | — | — | 16 | 5 | 3 | `pull_strength` 6 |
| mark_of_the_abyss | Mark of the Abyss | placed_rune | 8 | — | 13 | 3.5 | 8 | `intent` "+damage to enemies inside" |
| doom | Doom | delayed_strike | 55 | — | 13 | 4 | — | `delay` 1.4 |

Aspects, applied row by row: `strength` wherever the row has `base`/`base_heal`; `speed` wherever `cooldown > 0`; `reach` wherever `radius > 0`; `multicast` additionally on `weapon`/`nova`/`projectile`/`aura`/`placed_rune` rows that carry damage or healing; `shield` on barrier rows; `duration` on rows with `duration > 0`; `reduction` on aura rows with `reduction`. Never `reach` from a `range` key — this plan authors no `range` key at all.

- [ ] **Step 4: Widen the aspect test**

`game/tests/test_aspect_rows.gd`: both hardcoded `["wizard", "cleric"]` loops iterate `ClassRegistry.load_all("res://classes/classes.json").keys()` instead.

- [ ] **Step 5: Run the tests to verify they pass**

Run: the suite. Expected: green, including the widened aspect rows test. If a row hints an aspect `expressible` rejects, fix the row (add the value or drop the aspect) rather than loosening the test.

- [ ] **Step 6: Play the kits once**

Run a solo run per new class (`godot --path game`, then pick each class), press every ability once, and confirm no error prints and the HUD shows the ten rows. The inert rows are expected to fire a weak no-damage cast — that is this slice's known gap, not a bug to fix here.

- [ ] **Step 7: Commit**

```bash
git add game/classes/paladin.json game/classes/knight.json game/classes/rogue.json game/classes/assassin.json game/classes/ranger.json game/classes/sorcerer.json game/classes/necromancer.json game/classes/warlock.json game/tests/test_class_kits.gd game/tests/test_aspect_rows.gd
git commit -m "feat: eight ten-row class kits"
```

---

### Task 5: Hero select — ten classes, a grid and a detail panel

**Files:**
- Modify: `game/ui/hero_select.tscn` (`Rows` type and size, add `Detail`)
- Modify: `game/ui/hero_select.gd:13-31` (`bind`), `:48-55` (`_highlight`)
- Modify: `game/tests/test_hero_select.gd`
- Test: covered by the extended `game/tests/test_hero_select.gd`

**Interfaces:**
- Consumes: `ClassRegistry.load_all("res://classes/classes.json")` rows (`name`, `max_hp`, `move_speed`, `class_damage`, `cast_speed`, `crit_chance`, `innates`).
- Produces: `Rows` is a `GridContainer` with `columns = 2`; new nodes `Detail/DetailName` (Label), `Detail/DetailStats` (Label), `Detail/DetailInnates` (VBoxContainer with one Label per innate); `bind(rows)` keeps `_ids` and now also stores `_rows`.

- [ ] **Step 1: Write the failing test**

Extend `game/tests/test_hero_select.gd` (keeping its existing behaviour assertions, updated to ten rows in Task 3):

```gdscript
func test_rows_is_a_two_column_grid_of_ten() -> void:
	assert_true(select.get_node("Rows") is GridContainer)
	assert_eq((select.get_node("Rows") as GridContainer).columns, 2)
	assert_eq(select.get_node("Rows").get_child_count(), 10)

func test_detail_panel_names_the_selected_class_with_its_stat_line() -> void:
	select.choose(9)
	assert_eq(select.get_node("Detail/DetailName").text, "Warlock")
	var line: String = select.get_node("Detail/DetailStats").text
	assert_true(line.contains("HP 100"))
	assert_true(line.contains("Cast 95"))
	assert_true(line.contains("Crit 5%"))
	assert_false(line.contains("Armour"))

func test_deferred_innates_are_marked_soon_and_live_ones_are_not() -> void:
	select.choose(2)  # paladin: three deferred innates
	var labels := select.get_node("Detail/DetailInnates")
	assert_eq(labels.get_child_count(), 3)
	for label in labels.get_children():
		assert_true((label as Label).text.ends_with("(soon)"), (label as Label).text)
	select.choose(0)  # wizard: none deferred
	for label in select.get_node("Detail/DetailInnates").get_children():
		assert_false((label as Label).text.ends_with("(soon)"), (label as Label).text)

func test_choosing_a_new_class_starts_its_run() -> void:
	select.choose(2)
	assert_eq(main.party.members[0].class_id, "paladin")
	assert_eq(main.party.members[0].wizard.body_model, ActorVisual.Model.PALADIN)
```

- [ ] **Step 2: Run to verify they fail**

Run: the suite. Expected: `Rows` is still a `VBoxContainer`; `Detail` does not exist.

- [ ] **Step 3: Rebuild the scene nodes**

In `game/ui/hero_select.tscn`: change the `Rows` node to `type="GridContainer"` with `columns = 2`, and give it a left-hand panel position (offsets around `-500..-10`, y `-140..140`, `custom_minimum_size` 300 × 40 per button via the theme, `separation` 12). Add beside it:

```
[node name="Detail" type="VBoxContainer" parent="."]
offset_left = 20.0
offset_top = -140.0
offset_right = 440.0
offset_bottom = 140.0
theme_override_constants/separation = 10
```

with children `DetailName` (Label, font size 32), `DetailStats` (Label, size 18), `DetailInnates` (VBoxContainer, separation 6). Keep `Title`, `Dim` and `Actions` as they are; `Actions` stays under the whole block.

- [ ] **Step 4: Store the rows and render the detail panel**

`hero_select.gd`:

```gdscript
var _rows: Dictionary = {}

func bind(rows: Dictionary) -> void:
	var box := get_node("Rows") as GridContainer
	…
	_rows = rows.duplicate(true)
	… for id in rows: … (unchanged button creation) …

func _highlight() -> void:
	var box := get_node_or_null("Rows") as GridContainer
	if box == null:
		return
	for i in box.get_child_count():
		var button := box.get_child(i) as Button
		if button != null:
			button.button_pressed = i == _selected
	_show_detail(_ids[_selected] if _selected < _ids.size() else "")

func _show_detail(class_id: String) -> void:
	var name_label := get_node_or_null("Detail/DetailName") as Label
	var stats_label := get_node_or_null("Detail/DetailStats") as Label
	var innates := get_node_or_null("Detail/DetailInnates") as VBoxContainer
	if name_label == null or stats_label == null or innates == null:
		return
	for child in innates.get_children():
		innates.remove_child(child)
		child.queue_free()
	if class_id == "" or not _rows.has(class_id):
		name_label.text = ""
		stats_label.text = ""
		return
	var row: Dictionary = _rows[class_id]
	name_label.text = str(row.get("name", class_id))
	stats_label.text = "HP %d · Move %d · Damage %d · Cast %d · Crit %d%%" % [
		int(row.get("max_hp", 0.0)), int(row.get("move_speed", 100.0)),
		int(row.get("class_damage", 0.0)), int(row.get("cast_speed", 100.0)),
		int(row.get("crit_chance", 5.0)),
	]
	for innate in row.get("innates", []):
		var label := Label.new()
		label.text = str(innate.get("label", "—")) + ("  (soon)" if innate.get("deferred", false) else "")
		innates.add_child(label)
```

Both `VBoxContainer` casts become `GridContainer`; the `Rows` child count and order remain JSON order.

- [ ] **Step 5: Run the tests to verify they pass**

Run: the suite. Expected: green.

- [ ] **Step 6: Look at the screen**

Run `godot --path game`, open hero select, and check all ten buttons fit, the detail panel tracks the selection, and the deferred labels are visible but not alarming. Fix spacing if a label clips.

- [ ] **Step 7: Commit**

```bash
git add game/ui/hero_select.tscn game/ui/hero_select.gd game/tests/test_hero_select.gd
git commit -m "feat: ten-class hero select grid with a class detail panel"
```

---

### Task 6: Handoff, count, and the screenshot pass

**Files:**
- Modify: `CODEX_HANDOFF.md:52` (test count), `CODEX_HANDOFF.md:68` ("choose Wizard or Cleric")
- Modify: `HANDOFF.md` (short dated roster-slice section linking the spec and listing the inert rows)
- Modify: `PLAYTEST.md` (one bullet: all ten classes are selectable; kits are first-pass and 19 rows are inert)

**Interfaces:** none — documentation only.

- [ ] **Step 1: Run the full suite and record the count**
Run: `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`
Expected: `TESTS <n> passed 0 failed`, no `SCRIPT ERROR`. Write `<n>` into `CODEX_HANDOFF.md:52`.

- [ ] **Step 2: Update the two stale lines**

`CODEX_HANDOFF.md:68` becomes the ten-class instruction (choose any of the ten; note the kits are first-pass). `HANDOFF.md`: append a dated section "Ten-class roster (2026-11-28)" that names the spec, the eight kit files, and the exact inert rows (rogue Dash/Shadowstep/Smoke Bomb; assassin Ghost Step/Shadow Twin; ranger Barbed Net/Backstep; necromancer's five summons and Grasping Hands; warlock's five summons and Hellgate) plus the two approximations the playtest will notice (cleric mace arm now swings; class stats seeded as build-stat deltas).

- [ ] **Step 3: Screenshot pass**

Run: `D:\GameDev\bin\godot.cmd --path game --script res://tests/shot_model.gd -- all`
Open every PNG in `builds/shots/`. Acceptance: each body matches its brief, no two silhouettes are the same read, and the wizard's staff pose is unchanged. Re-shoot any class that fails.

- [ ] **Step 4: Commit the docs**

```bash
git add CODEX_HANDOFF.md HANDOFF.md PLAYTEST.md
git commit -m "docs: ten-class roster handoff and playtest notes"
```

---

## Self-Review

- **Spec coverage:** bodies (§1 → Task 1), animation (§2 → Task 2), class rows/innates/armour-as-data (§3 → Task 3), stat seeding (§4 → Task 3), kits incl. deviation/inert/warlock-cut/cleric-nine (§5 → Task 4), hero select (§6 → Task 5), shot tool (§7 → Tasks 1 and 6), docs and count (Build order 6 → Task 6). Open items in the spec (Rally, ranger affinity #86, twenty-four data-only innates, armour gap) are recorded, not implemented — matching Non-goals.
- **Step scan:** each step names a file, a signature or a command plus the expected output; the kit task carries the data it must not invent, and the geometry/style steps defer only what the brief and the tests already frame.
- **Type consistency:** `model_for_class` returns `Model` everywhere (Task 1 test and `main.gd`), `_model_parts(model: Model) -> Dictionary` is the one dispatch seam, `_profile(model: Model) -> Dictionary` is the animation seam, `_rows`/`_ids` in hero select, `definition_for`/`rows_for` unchanged.
- **Review Focus:** unmapped model (Task 1 test 5), guest seeding (Task 3 test 2), fast weapon cadence (Task 3 test 4), `(soon)` labelling (Task 5 test 3), unknown shot target (Task 1 test 2 via `model_for_class`, plus `shot_model` quits 1).
- **Proportion:** the plan is longer than the spec only where the spec left values open (kits, innates); no step transcribes an implementation body that its test already determines.
