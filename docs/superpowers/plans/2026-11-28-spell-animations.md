# Spell Animations Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every planned spell and the mace gets a distinct code-generated effect and a distinct caster performance, and the six wizard spells that currently fall through to Arcane Bolt get their real behaviour.

**Architecture:** Three pure data layers (a recipe table, a performance curve table, a zone record list) behind three pooled players (`SpellFx`, `ActorVisual` pose blending, `SpellZones` + `ZoneVisual`). `Main.resolve_cast_for` makes one new call, `_play_cast`, that every emitter shares. No spell owns bespoke rendering code; a new spell is one recipe row and one archetype id.

**Tech Stack:** Godot 4.7.2 (Forward+, GDScript), headless test suite, no imported art, no skeleton, no particles, no `AnimationPlayer`.

**Spec:** `docs/superpowers/specs/2026-11-28-spell-animations-design.md` (read it with this plan; the numbers below are copied from it and from the class JSONs)

## Global Constraints

- Engine: `D:\GameDev\bin\godot.cmd` (Godot 4.7.2). Suite: `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`, baseline **TESTS 636 passed 0 failed**, exit 0.
- Test count is a contract: one pass per `test_*` method, no test may run zero assertions, a test that cannot fail is worse than none. A `SCRIPT ERROR` fails a run even when the summary says passed.
- New `class_name` scripts need one `D:\GameDev\bin\godot.cmd --headless --path game --import` before the suite can see them.
- Tests extend `RefCounted` (`TestCase`) and must not `add_child` themselves into the tree; hand-built nodes go through `track()` (or are added to `(Engine.get_main_loop() as SceneTree).root` and freed by hand, as `test_element_fx.gd` does).
- Visuals are code-generated primitives (`LowPolyMesh`, `TorusMesh`, `SphereMesh`, `BoxMesh`, `PlaneMesh`) and shaders. **No imported mesh, no `AnimationPlayer`, no `AnimationTree`, no `Skeleton3D`, no `GPUParticles`/`CPUParticles`.**
- Effects: unshaded, `shadows_disabled`, `depth_draw_never`, alpha through `GeometryInstance3D.transparency`, no shadows, no per-node `_process`, pooled, no allocation during a run.
- Caps: `SpellFx.MAX_EFFECTS = 12`, 67 pooled nodes, one-shot beats live ≤ 1.6 s.
- Camera is 24 m back at 49° pitch (`CameraRig.PITCH_DEG`, `DISTANCE`); every visual reads from behind.
- One synthesised cue per spell already exists and plays at cast time via `_cue(id, 0.04)`. Add no audio.
- Writes are UTF-8: use the editor tools, never PowerShell 5.1 or Python `write_text` round-trips.
- Commit with explicit paths (`git add game/ …`); never `git add -A`. The worktree already has unrelated dirty files (`CODEX_HANDOFF.md`, `docs/testing-results.csv`, `game/README.md`, `game/ui/lobby.gd`, `docs/INTERNET_PLAY.md`, `game/tests/shot_lobby.gd`) — leave them alone.

## Review Focus

Inputs and conditions the spec implies but no single task's happy-path test may exercise. Each is pinned by the named task's test:

1. **Two casts on the same body in one frame** (multicast firing twice, or a nova plus a manual `resolve_cast`) — the later cast must win, the pose must not stick mid-archetype, and no effect may leak. → Task 4 and Task 5.
2. **A cast from a downed or absent caster** (health 0, `member == null`, a hand-built `Ability`) — no body motion, no crash, no effect that outlives the body. → Task 5, Task 7.
3. **Blink at the arena edge or across the torus seam** — the body must stay inside `arena_limit`, `y = 0`, and the arrival nova must land at the arrival point, not the origin. → Task 7.
4. **Three overlapping fields with 300 enemies inside them** — pull/slow/orbit must be O(enemies) per tick, leave no body permanently slowed, and skip beats rather than allocate. → Task 9 and Task 10.
5. **An imbued persistent field** (Fire Time Warp, Poison Gravity Well) — the element must tint the field, and the tint must not survive the death of the zone. → Task 8 and Task 11.

---

### Task 1: The pooled beat player (`SpellFx`)

**Files:**
- Create: `game/visuals/spell_fx.gd`, `game/shaders/spell_glow.gdshader`
- Test: `game/tests/test_spell_fx.gd`

**Interfaces:**
- Produces: `class_name SpellFx extends Node3D`
  - `const MAX_EFFECTS := 12`
  - `const POOLS := {"ring": 8, "disc": 6, "dome": 3, "beam": 4, "orb": 10, "shard": 12, "streak": 8, "glyph": 4, "rock": 2, "ghost": 6, "slash": 4}`
  - `func play(beats: Array, tint: Color) -> void` — one effect is the whole list; `tint` is the fallback for beats whose `tint` is missing or `"spell"`.
  - `func tick(delta: float) -> void`
  - `func active_effects() -> int`, `func live_beats() -> int`, `func skipped_beats() -> int`, `func clear() -> void`
  - Beat keys: `shape`, `delay` (s), `life` (s), `at` (point name or `Vector3`), `dir` (`"aim"` or omitted), `size` (m), `grow`, `rise`, `spin` (deg/s), `alpha`, `arc`, `tint`.
  - Point names: `feet`, `muzzle`, `target`, `aim_end`, `body`, `overhead` — resolved from a context the caller stashes with `func set_context(ctx: Dictionary) -> void` (keys `origin`, `aim`, `target`, `radius`, `reach`).

- [ ] **Step 1: Write the failing test** `game/tests/test_spell_fx.gd`

```gdscript
extends TestCase

func _fx() -> SpellFx:
	var fx := SpellFx.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(fx)
	return fx

func test_a_beat_appears_then_expires() -> void:
	var fx := _fx()
	fx.play([{"shape": "ring", "delay": 0.0, "life": 0.2, "at": Vector3.ZERO, "size": 1.0}], Color.AQUA)
	fx.tick(0.016)
	assert_eq(fx.live_beats(), 1, "the ring is out")
	fx.tick(0.25)
	assert_eq(fx.live_beats(), 0, "and gone")
	fx.free()

func test_a_delayed_beat_waits() -> void:
	var fx := _fx()
	fx.play([{"shape": "orb", "delay": 0.3, "life": 0.2, "at": Vector3.ZERO, "size": 0.4}], Color.RED)
	fx.tick(0.2)
	assert_eq(fx.live_beats(), 0, "not yet")
	fx.tick(0.2)
	assert_eq(fx.live_beats(), 1, "now")
	fx.free()

func test_every_pool_is_sized_as_designed() -> void:
	var total := 0
	for shape in SpellFx.POOLS.keys():
		total += int(SpellFx.POOLS[shape])
	assert_eq(total, 67, "the whole node budget")
	assert_eq(SpellFx.MAX_EFFECTS, 12, "and the effect budget")

func test_the_thirteenth_effect_is_refused() -> void:
	var fx := _fx()
	var beats := [{"shape": "ring", "delay": 0.0, "life": 5.0, "at": Vector3.ZERO, "size": 1.0}]
	for i in 12:
		fx.play(beats, Color.WHITE)
	assert_eq(fx.active_effects(), 12, "twelve stands")
	fx.play(beats, Color.WHITE)
	assert_eq(fx.active_effects(), 12, "the thirteenth is refused")
	fx.free()

func test_a_shape_pool_overflow_is_skipped_not_allocated() -> void:
	var fx := _fx()
	var beats := []
	for i in 40:
		beats.append({"shape": "ring", "delay": 0.0, "life": 5.0, "at": Vector3.ZERO, "size": 1.0})
	fx.play(beats, Color.WHITE)
	assert_eq(fx.live_beats(), 8, "only the pool's worth are live")
	assert_eq(fx.skipped_beats(), 32, "the rest are counted")
	fx.free()

func test_every_live_node_carries_the_tint() -> void:
	var fx := _fx()
	fx.play([{"shape": "ring", "delay": 0.0, "life": 1.0, "at": Vector3.ZERO, "size": 1.0}], Color.RED)
	fx.tick(0.016)
	var tinted := 0
	for child in fx.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).visible:
			tinted += 1
			var color: Color = (child as MeshInstance3D).get_instance_shader_parameter("glow_color")
			assert_true(color.a > 0.0 and color.r > color.b, "red glow with alpha")
	assert_eq(tinted, 1, "one visible node")
	fx.free()

func test_clear_empties_the_pools() -> void:
	var fx := _fx()
	fx.play([{"shape": "orb", "delay": 0.0, "life": 5.0, "at": Vector3.ZERO, "size": 0.3}], Color.WHITE)
	fx.clear()
	assert_eq(fx.active_effects(), 0, "no effects")
	assert_eq(fx.live_beats(), 0, "no beats")
	fx.free()
```

- [ ] **Step 2: Run the suite to verify it fails**

Run: `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`
Expected: `test_spell_fx.gd failed to load` (unknown `SpellFx`).

- [ ] **Step 3: Implement `SpellFx` and the shader**

`spell_glow.gdshader`:

```glsl
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
instance uniform vec4 glow_color : source_color = vec4(1.0);
uniform float soft_edge = 0.0;
void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float mask = mix(1.0, smoothstep(1.0, 0.15, r), soft_edge);
	ALBEDO = glow_color.rgb;
	EMISSION = glow_color.rgb * 1.6;
	ALPHA = glow_color.a * mask;
}
```

`spell_fx.gd` builds each pool once in `_ready`: one `ShaderMaterial` per shape is fine because `glow_color` is an instance uniform; `soft_edge` is a normal uniform, so give `disc` and `dome` their own material. Meshes: `ring` = `TorusMesh` (inner 0.86, outer 1.0, rings 24, ring_segments 8); `disc` = `PlaneMesh` (size 2) rotated -90° about X; `dome` = `SphereMesh` (radius 1, height 2, radial 16, rings 8) with the node scaled `(1, 0.45, 1)`; `beam` = `LowPolyMesh.box(Vector3(0, 0, 0.5), Vector3(1, 1, 1))` (unit length along +Z); `streak` = same box thinner; `orb` = `SphereMesh` (radius 0.5, height 1, radial 6, rings 4); `shard` = `BoxMesh(0.18, 0.5, 0.18)`; `rock` = `SphereMesh` (radius 0.5, height 1, radial 4, rings 2); `ghost` = `CylinderMesh` (top 0.18, bottom 0.55, height 1.5, radial 5) at y 0.75; `glyph` = `ArrayMesh` baked from eight `LowPolyMesh.box` at radius 1.0, 0.16 × 0.04 × 0.4, tangentially rotated; `slash` = `ArrayMesh` arc band inner 0.55 / outer 1.0 spanning 120°, 12 segments, flat at y = 0.

`tick` advances each effect: `age += delta`, for each beat whose `delay ≤ age` and not yet spawned, take a node from its pool (or `skipped += 1`) and place it; each live beat advances its own `t` and sets `position`, `basis` (for `beam`/`streak`: `Basis.looking_at(dir)`), `scale` (`size × lerp(1, grow, t)`), `transparency = 1.0 - peak × envelope(t)` and `visible`; at `t ≥ life` hide and return the node. `clear` hides everything and resets counters. `play` sets the context from the caller's `set_context` and refuses beyond `MAX_EFFECTS`.

- [ ] **Step 4: Run the suite to verify the new tests pass**

Run the suite command above; expect `test_spell_fx` methods passing and no new failures. Also run `--import` once first so `SpellFx` registers.

- [ ] **Step 5: Commit**

```bash
git add game/visuals/spell_fx.gd game/shaders/spell_glow.gdshader game/tests/test_spell_fx.gd
git commit -m "feat: pooled spell effect beat player"
```

---

### Task 2: The recipe table (`SpellRecipes`)

**Files:**
- Create: `game/visuals/spell_recipes.gd`
- Test: `game/tests/test_spell_recipes.gd`

**Interfaces:**
- Consumes: `SpellFx` beat keys and point names (Task 1); `ElementFx.COLORS`; `ClassKit.rows_for(class_id)`.
- Produces: `class_name SpellRecipes`
  - `const SHAPES := ["ring", "disc", "dome", "beam", "orb", "shard", "streak", "glyph", "rock", "ghost", "slash"]`
  - `const AT_NAMES := ["feet", "muzzle", "target", "aim_end", "body", "overhead"]`
  - `static func has(id: String) -> bool`
  - `static func ids() -> Array[String]`
  - `static func build(id: String, ctx: Dictionary) -> Array`
  - `static func tint_for(ctx: Dictionary) -> Color`
  - `static func build_weapon(ctx: Dictionary) -> Array` — the generic slash recipe for any `emitter == "weapon"` id that has no recipe row.
  - ctx keys: `id`, `emitter`, `origin`, `aim`, `target`, `radius`, `reach`, `duration`, `delay`, `element`, `base_tint`.
- Produces: `const CLASS_TINTS := {"wizard": Color(0.55, 0.47, 1.0), "cleric": Color(1.0, 0.86, 0.45)}`

- [ ] **Step 1: Write the failing test** `game/tests/test_spell_recipes.gd`

```gdscript
extends TestCase

func _class_of(id: String) -> String:
	for class_id in ["wizard", "cleric"]:
		for row in ClassKit.rows_for(class_id):
			if str(row["id"]) == id:
				return class_id
	return "wizard"

func _ctx(id: String, overrides := {}) -> Dictionary:
	var row := ClassKit.row(_class_of(id), id)
	var ctx := {
		"id": id,
		"emitter": str(row.get("emitter", "projectile")),
		"origin": Vector3.ZERO,
		"aim": Vector3.FORWARD,
		"target": Vector3(0.0, 0.0, 8.0),
		"radius": float(row.get("radius", 3.0)),
		"reach": float(row.get("range", 14.0)),
		"duration": float(row.get("duration", 0.0)),
		"delay": float(row.get("delay", 0.0)),
		"element": "",
		"base_tint": Color(0.55, 0.47, 1.0),
	}
	ctx.merge(overrides, true)
	return ctx

func test_every_planned_spell_has_a_recipe() -> void:
	for class_id in ["wizard", "cleric"]:
		for row in ClassKit.rows_for(class_id):
			assert_true(SpellRecipes.has(str(row["id"])), "%s has a recipe" % row["id"])

func test_every_recipe_is_more_than_one_beat() -> void:
	for id in SpellRecipes.ids():
		assert_true(SpellRecipes.build(id, _ctx(id)).size() >= 2, "%s is not a single flash" % id)

func test_every_beat_is_valid() -> void:
	for id in SpellRecipes.ids():
		for beat in SpellRecipes.build(id, _ctx(id)):
			assert_true(SpellRecipes.SHAPES.has(str(beat.get("shape", ""))), "%s shape" % id)
			assert_true(float(beat.get("life", 0.0)) > 0.0, "%s life" % id)
			assert_true(float(beat.get("delay", 0.0)) >= 0.0, "%s delay" % id)
			var at: Variant = beat.get("at", Vector3.ZERO)
			assert_true(at is Vector3 or SpellRecipes.AT_NAMES.has(str(at)), "%s at" % id)
			assert_true(float(beat.get("size", 0.0)) > 0.0, "%s size" % id)

func test_every_recipe_starts_at_the_caster() -> void:
	for id in SpellRecipes.ids():
		var anchors := ["feet", "muzzle", "body"]
		var found := false
		for beat in SpellRecipes.build(id, _ctx(id)):
			if anchors.has(str(beat.get("at", ""))):
				found = true
		assert_true(found, "%s has a caster-side tell" % id)

func test_an_imbued_cast_takes_the_element_colour() -> void:
	var fire := SpellRecipes.tint_for(_ctx("arcane_bolt", {"element": "Fire"}))
	assert_eq(fire, ElementFx.COLORS["Fire"], "the bolt's element colour")
	var plain := SpellRecipes.tint_for(_ctx("arcane_bolt"))
	assert_eq(plain, Color(0.55, 0.47, 1.0), "the wand's own colour")

func test_the_blast_ring_matches_its_radius() -> void:
	var widest := 0.0
	for beat in SpellRecipes.build("arcane_blast", _ctx("arcane_blast")):
		if str(beat["shape"]) == "ring":
			widest = maxf(widest, float(beat["size"]))
	assert_almost_eq(widest, 4.5, 0.7, "the ring is the hitbox, not a decoration")

func test_the_lance_reaches_its_range() -> void:
	for beat in SpellRecipes.build("mana_lance", _ctx("mana_lance")):
		if str(beat["shape"]) == "beam":
			assert_almost_eq(float(beat["size"]), 14.0, 0.5, "the beam is 14 m")
			return
	assert_true(false, "the lance has a beam")

func test_the_meteor_waits_for_its_delay() -> void:
	for beat in SpellRecipes.build("meteor", _ctx("meteor")):
		if str(beat["shape"]) == "rock":
			assert_true(float(beat["delay"]) >= 0.7, "the rock falls late, not on cast")
			return
	assert_true(false, "the meteor has a falling rock")

func test_a_weapon_without_a_row_gets_a_generic_slash() -> void:
	var ctx := {"origin": Vector3.ZERO, "aim": Vector3.FORWARD, "radius": 2.6,
			"element": "", "base_tint": Color(0.9, 0.85, 0.7)}
	var beats := SpellRecipes.build_weapon(ctx)
	assert_true(beats.size() >= 1, "something swings")
	assert_eq(str(beats[0]["shape"]), "slash", "an arc, not a ring")
```

- [ ] **Step 2: Run the suite to verify it fails**

Expected: `test_spell_recipes.gd failed to load`.

- [ ] **Step 3: Implement the table**

One static `_rows() -> Dictionary` from id to a `Callable(ctx) -> Array`, or a `match` returning arrays. Requirements from the spec's move table, by id:

| id | beats |
|----|-------|
| `arcane_bolt` | orb at `muzzle` 0.22→0.5 (0.16 s); `streak` at `muzzle`, `dir: aim`, size 1.6, grow 1.8, life 0.12; `ring` at `feet` 0.5→1.4 (0.26 s) |
| `arcane_blast` | `ring` at `feet` 0.6→`radius` (0.32 s); `disc` at `feet` size `radius`, alpha 0.35, life 0.35; six `shard` at `feet` placed on a `radius` ring, `rise` 0.6; `ring` at `body` 0.4, grow to 1.6, rise 1.2 |
| `mana_lance` | `beam` at `muzzle`, `dir: aim`, size `reach`, 0.28 s; two `streak` at `muzzle` slightly rotated, size `reach * 0.8`; four `shard` at `aim_end` |
| `gravity_well` | `ring` at `feet` 0.5→`radius`; six `orb`s starting at radius `radius` and ending at 0.3 (compute each beat's `at` from the angle and `grow` 0.06) |
| `blink` | `orb` at `feet` 0.3→0.9; two `ghost` at `origin + aim * distance * 0.35` and `* 0.65` (life 0.3); `ring` at `target` 0.5→3.0 |
| `ward` | `ring` at `feet` 0.4→2.0; six `shard` at `feet` on a 1.2 m ring, `rise` 1.6; `dome` at `body`, size 2.0, alpha 0.12 |
| `sigil` | `glyph` at `target`, 0.5→3.0 (0.4 s), `spin` 180; four `shard` at `target` on the rim; `ring` at `target` 0.6→3.0 |
| `arcane_orbit` | `orb` at `muzzle` 0.2→0.6; `ring` at `feet` 0.4→2.4, alpha 0.3 |
| `time_warp` | `disc` at `target` 0.7→`radius`; eight `streak` at `target` radiating outward, size 1.8; `ring` at `target` `radius`→`radius * 0.82` (life 0.6) |
| `meteor` | `disc` at `target` 0→`radius` (delay 0, life `delay`); `ring` at `target` 0.3→`radius`, alpha pulse; `rock` at `target` from y 22, `delay = maxf(0.0, delay - 0.45)`, life 0.45, grow 0.2; impact `ring` 0.5→7, 12 `shard`, `dome`, eight `streak` |
| `mace` | `slash` at `body` size `radius`, life 0.14, alpha 0.7; two `streak` at `muzzle` `dir: aim` |
| `mend` | `ring` at `feet` 0.5→3.0; `disc` at `feet` 3.0, alpha 0.3; eight `orb` at `feet` `rise` 1.2; `ring` at `body` size 1.0, rise 1.4 |
| `zeal` | `glyph` at `overhead` 0.4→1.2, `spin` 240; two `orb` at `body` ±0.4 x; `ring` at `feet` 0.4→1.6 |
| `swiftness` | three `streak` at `body` (behind), `dir: aim`; `ring` at `feet` 0.4→1.8; `orb` at `feet` 0.3→0.6 |
| `warding_light` | `ring` at `feet` 0.5→`radius`; `dome` at `body` `radius`; six `shard` on the rim, `rise` 1.4 |
| `hymn_of_renewal` | `ring` at `feet` 0.5→`radius`; three `ring` at `feet` sizes 0.6 × `radius`, delay 0.0/0.25/0.5, rise 1.2; `dome` at `body`,`radius`, alpha 0.10 |
| `sanctuary` | `ring` at `feet` 0.6→`radius`; `glyph` at `feet` size `radius`, `spin` 40; `dome` at `body`, `radius` |
| `consecration` | `glyph` at `target` 0.5→`radius`, `spin` 180; four `shard` at `target` on the rim; `ring` at `target` 0.6→`radius` |
| `absolution` | `ring` at `feet` 0.6→`radius`; 12 `shard` at `feet` on the rim, `rise` 0.8; `dome` at `body`, `radius`; three `ring` at `body` sizes staggered, `rise` 2.0 |

`size` for a ring is its **outer radius in metres** (the `TorusMesh` outer is 1.0 at scale 1), so `ring.size = radius` is the hitbox. `tint` for `tint_for`: `ElementFx.COLORS[element]` when `element` is non-empty and known, else `ctx.base_tint`.

`build_weapon(ctx)` returns one `slash` beat at `body`, size `radius`, plus one `streak` if `radius > 1.5`.

- [ ] **Step 4: Run the suite to verify it passes**

- [ ] **Step 5: Commit**

```bash
git add game/visuals/spell_recipes.gd game/tests/test_spell_recipes.gd
git commit -m "feat: one effect recipe per planned spell"
```

---

### Task 3: The performance curves (`MovePerformance`)

**Files:**
- Create: `game/visuals/move_performance.gd`
- Test: `game/tests/test_move_performances.gd`

**Interfaces:**
- Produces: `class_name MovePerformance`
  - `const ARCHETYPES := ["point", "thrust", "slam", "raise", "guard", "plant", "hold", "step", "heavy", "swing"]`
  - `const LENGTHS := {"point": 0.30, "thrust": 0.34, "slam": 0.42, "raise": 0.45, "guard": 0.40, "plant": 0.38, "hold": 0.50, "step": 0.22, "heavy": 0.55, "swing": 0.28}`
  - `static func archetype_for(id: String) -> String`
  - `static func length_for(id: String) -> float`
  - `static func has(id: String) -> bool`
  - `static func sample(id: String, t: float) -> Dictionary` — returns `{"arm_left": Vector3, "arm_right": Vector3, "body": Vector3, "head": Vector3, "root": Vector3}`, rotations in **radians**, `root` in metres. `t` is 0..1 progress.
  - `static func weight(t: float) -> float` — 0 at the ends, 1 in the middle.
- Mapping (id → archetype): bolt/`point`, `mana_lance` → thrust, `arcane_blast`/`absolution` → slam, `mend`/`zeal`/`hymn_of_renewal` → raise, `ward`/`warding_light` → guard, `sigil`/`consecration` → plant, `gravity_well`/`time_warp`/`arcane_orbit`/`sanctuary` → hold, `blink`/`swiftness` → step, `meteor` → heavy, `mace` → swing.

- [ ] **Step 1: Write the failing test** `game/tests/test_move_performances.gd`

```gdscript
extends TestCase

func test_every_planned_spell_has_a_performance() -> void:
	for class_id in ["wizard", "cleric"]:
		for row in ClassKit.rows_for(class_id):
			assert_true(MovePerformance.has(str(row["id"])), "%s performs" % row["id"])

func test_every_performance_has_a_sane_length() -> void:
	for id in MovePerformance.LENGTHS.keys():
		assert_true(MovePerformance.length_for(id) >= 0.15 and MovePerformance.length_for(id) <= 0.7,
				"%s is a beat, not a cinematic" % id)

func test_a_performance_starts_and_ends_at_rest() -> void:
	for id in MovePerformance.LENGTHS.keys():
		for t in [0.0, 1.0]:
			var pose := MovePerformance.sample(id, t)
			for part in pose.keys():
				var offset: Vector3 = pose[part]
				assert_true(offset.length() < 0.001, "%s %s at t=%.1f" % [id, part, t])

func test_a_performance_moves_the_arms_in_the_middle() -> void:
	for id in MovePerformance.LENGTHS.keys():
		var pose := MovePerformance.sample(id, 0.5)
		var left: Vector3 = pose["arm_left"]
		var right: Vector3 = pose["arm_right"]
		var moved := maxf(left.length(), right.length())
		assert_true(moved > 0.25, "%s moves an arm 15 degrees or more" % id)

func test_the_weight_is_zero_at_the_ends() -> void:
	assert_almost_eq(MovePerformance.weight(0.0), 0.0, 0.001, "start")
	assert_almost_eq(MovePerformance.weight(1.0), 0.0, 0.001, "end")
	assert_almost_eq(MovePerformance.weight(0.5), 1.0, 0.001, "peak")

func test_an_unknown_spell_falls_back_to_the_point() -> void:
	assert_eq(MovePerformance.archetype_for("not_a_spell"), "point", "a safe default")
	assert_almost_eq(MovePerformance.length_for("not_a_spell"), 0.30, 0.001, "and its length")
```

- [ ] **Step 2: Run the suite to verify it fails** (load failure on `MovePerformance`).

- [ ] **Step 3: Implement the curve table**

`sample` returns deltas added to the rest pose. Implement each archetype as a small keyed curve over `t` (e.g. a `_keys(archetype)` array of `{t, left, right, body, head, root}` and a `_lerp_keys` with smoothstep). Keep the intent from the spec's archetype table. Signs are calibrated in Task 4 against the probe; the tests only pin magnitude, so implement literally and fix signs in the visual pass.

- [ ] **Step 4: Run the suite to verify it passes.**

- [ ] **Step 5: Commit**

```bash
git add game/visuals/move_performance.gd game/tests/test_move_performances.gd
git commit -m "feat: caster performance archetypes"
```

---

### Task 4: Blend performances into `ActorVisual.pose`

**Files:**
- Modify: `game/visuals/actor_visual.gd` (pose signature and tail of the player branch)
- Modify: `game/player/wizard.gd` (`cast_at`, `move`)
- Test: `game/tests/test_cast_performance.gd`

**Interfaces:**
- Consumes: `MovePerformance.sample`, `MovePerformance.weight` (Task 3).
- Produces:
  - `ActorVisual.pose(heading: Vector3, speed: float, delta: float, attack := -1.0, move := "") -> void`
  - `Wizard.cast_at(direction: Vector3, move := "") -> void`
  - `Wizard._cast_length: float` (defaults 0.34), `Wizard._cast_move: String` — both readable by tests.
- Rule: when `move == ""` behaviour is byte-for-byte today's. When `move != ""`, the generic wizard/cleric attack override is **skipped** and the archetype delta is added, weighted by `MovePerformance.weight(t)`.

- [ ] **Step 1: Write the failing test** `game/tests/test_cast_performance.gd`

```gdscript
extends TestCase

func _rig() -> ActorVisual:
	var rig := ActorVisual.new()
	rig.model = ActorVisual.Model.WIZARD
	(Engine.get_main_loop() as SceneTree).root.add_child(rig)
	return rig

func test_a_move_bends_the_arms_and_returns_to_walk() -> void:
	var rig := _rig()
	rig.pose(Vector3.BACK, 0.0, 0.016, -1.0, "")
	var idle: Vector3 = rig._arm_right.rotation
	rig.pose(Vector3.BACK, 0.0, 0.016, 0.5, "point")
	assert_true((rig._arm_right.rotation - idle).length() > 0.1, "the arm answers the move")
	rig.pose(Vector3.BACK, 0.0, 0.016, 0.0, "point")
	var rest: Vector3 = rig._arm_right.rotation
	rig.pose(Vector3.BACK, 0.0, 0.016, -1.0, "")
	assert_true((rig._arm_right.rotation - rest).length() < 0.05, "and the walk takes back over")
	rig.free()

func test_a_move_also_applies_to_an_enemy_model() -> void:
	var rig := ActorVisual.new()
	rig.model = ActorVisual.Model.HOUND
	(Engine.get_main_loop() as SceneTree).root.add_child(rig)
	rig.pose(Vector3.BACK, 2.0, 0.016, 0.4, "")
	var plain: Vector3 = rig._pose_root.rotation
	rig.pose(Vector3.BACK, 2.0, 0.016, 0.4, "mace")
	assert_true((rig._pose_root.rotation - plain).length() > 0.01, "the archetype still applies")
	rig.free()

func test_a_cast_stores_its_archetype_and_length() -> void:
	var body := Wizard.new()
	body.body_model = ActorVisual.Model.CLERIC
	(Engine.get_main_loop() as SceneTree).root.add_child(body)
	body.cast_at(Vector3.FORWARD, "mace")
	assert_almost_eq(body._cast_length, 0.28, 0.001, "the mace is a quick swing")
	assert_eq(body._cast_move, "mace", "and it is remembered")
	body.free()

func test_a_default_cast_still_uses_the_old_envelope() -> void:
	var body := Wizard.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(body)
	body.cast_at(Vector3.FORWARD)
	assert_almost_eq(body._cast_length, 0.34, 0.001, "unchanged for every caller that passes no move")
	body.free()
```

- [ ] **Step 2: Run the suite to verify it fails** (signature mismatch / missing `_cast_length`).

- [ ] **Step 3: Implement**

`ActorVisual.pose`: add `move := ""`; where the player branch currently does `_arm_left.rotation.x *= 0.49; _arm_left.rotation.x += strike * 0.82; _arm_left.rotation.z = strike * 0.29`, wrap the whole generic attack block in `if move == "":`, then after the model switch:

```gdscript
if move != "":
	var t := 1.0 - clampf(attack, 0.0, 1.0)
	var w := MovePerformance.weight(t)
	var off := MovePerformance.sample(move, t)
	_arm_left.rotation += off["arm_left"] * w
	_arm_right.rotation += off["arm_right"] * w
	_body.rotation += off["body"] * w
	_head.rotation += off["head"] * w
	_pose_root.position += off["root"] * w
```

(`attack` is -1 when idle → `t = 2`, clamp to 1, weight 0: safe.) `Wizard.cast_at(direction, move := "")` sets `_cast_move = move` and `_cast_length = MovePerformance.length_for(move) if move != "" else 0.34`; `_cast_time = _cast_length`; `move()` computes `attack = 1.0 - _cast_time / _cast_length` and passes `_cast_move`.

- [ ] **Step 4: Run the suite; confirm `test_melee_swing.gd` and `shot_model.gd` still pass.**

- [ ] **Step 5: Commit**

```bash
git add game/visuals/actor_visual.gd game/player/wizard.gd game/tests/test_cast_performance.gd
git commit -m "feat: blend cast performances over the walk cycle"
```

---

### Task 5: One hook for every cast (`Main._play_cast`) and the body tells

**Files:**
- Modify: `game/scenes/main.gd` (fields near :528, `resolve_cast_for` :893-954, `cast_at` :2396, tick near :1729)
- Modify: `game/visuals/actor_visual.gd` (`set_halo`, `set_orbit`)
- Test: `game/tests/test_cast_effects.gd`

**Interfaces:**
- Consumes: `SpellRecipes.build`, `SpellRecipes.tint_for`, `SpellRecipes.build_weapon`, `SpellFx`, `ActorVisual.set_halo` / `set_orbit`.
- Produces:
  - `Main.spell_fx: SpellFx` (Task 5); `Main.spell_zones: SpellZones` is added by Task 8, which owns that class.
  - `Main._play_cast(member: PartyMember, who: Ability, row: Dictionary, origin: Vector3, target: Vector3, at: Vector3) -> void`
  - `ActorVisual.set_halo(color: Color, on := true) -> void`, `ActorVisual.set_orbit(radius: float, count: int, color: Color, on := true) -> void`
  - `Main.HALO_TINTS := {"zeal": Color(1.0, 0.86, 0.45), "swiftness": Color(0.45, 0.95, 0.85)}`
  - `Main.halo_time: float` (test-readable), decremented by `_tick_numbers`.

- [ ] **Step 1: Write the failing test** `game/tests/test_cast_effects.gd`

```gdscript
extends TestCase

func _main(class_id := "cleric") -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_cast_fx.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run(class_id)
	main.abilities.clear()
	return main

func test_every_emitter_moves_the_caster() -> void:
	for spell in ["arcane_bolt", "arcane_blast", "ward", "sigil", "blink", "mace", "zeal", "mend"]:
		var main := _main("wizard" if spell != "mace" and spell != "zeal" and spell != "mend" else "cleric")
		main.kit_row = ClassKit.row("cleric" if main.player.body_model == ActorVisual.Model.CLERIC else "wizard", spell)
		main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -3.0), 10.0)
		assert_true(main.player._cast_time > 0.0, "%s moves the body" % spell)
		main.free()

func test_a_cast_leaves_an_effect_and_it_expires() -> void:
	var main := _main("wizard")
	main.kit_row = ClassKit.row("wizard", "arcane_bolt")
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -3.0), 10.0)
	assert_true(main.spell_fx.active_effects() >= 1, "the cast draws")
	for i in int(round(2.0 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_eq(main.spell_fx.active_effects(), 0, "and cleans up")
	main.free()

func test_zeal_lights_a_gold_halo_that_expires() -> void:
	var main := _main()
	main.kit_row = ClassKit.row("cleric", "zeal")
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -3.0), 0.0)
	assert_true(main.player.rig.halo_visible(), "the blessing is visible on the body")
	assert_eq(main.player.rig.halo_color(), Main.HALO_TINTS["zeal"], "gold")
	for i in int(round(6.2 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_true(not main.player.rig.halo_visible(), "and gone with the blessing")
	main.free()
```

- [ ] **Step 2: Run the suite to verify it fails.**

- [ ] **Step 3: Implement**

- Add `var spell_fx: SpellFx` and build it beside `fx` (`main.gd:528`): `spell_fx = SpellFx.new(); add_child(spell_fx)`.
- In `resolve_cast_for`, after the `match` (and in every branch that needs it), call `_play_cast(member, who, row, origin, target, at)`. The safest shape is to call it **once, after the match**, before the function returns, so no branch can forget it.
- Remove the two performance calls that would double up: `caster.cast_at(facing)` at `main.gd:917` and `caster.cast_at(target - origin)` at `main.gd:951`, and `body.cast_at(target - origin)` at `main.gd:2410`. `_play_cast` owns the body motion for every emitter.
- `_play_cast` resolves direction: `aim_flat = Vector3(target.x - origin.x, 0, target.z - origin.z)`; if near zero use `caster.facing`; calls `caster.cast_at(direction, id)`; builds ctx (`radius = who.cast_area()`, `reach = who.cast_range()`, `duration = who.effect_duration()`, `delay = definition.delay`, `element = _imbue_of(member)`, `base_tint = SpellRecipes.CLASS_TINTS[member.class_id]`), then `spell_fx.set_context(ctx)` and `spell_fx.play(SpellRecipes.build(id, ctx) if SpellRecipes.has(id) else SpellRecipes.build_weapon(ctx), SpellRecipes.tint_for(ctx))`.
- `set_halo` / `set_orbit` build one `TorusMesh` (0.35 m) and N orbs on the rig; `halo_time = who.effect_duration()` when `HALO_TINTS.has(id)`, decremented in `_tick_numbers`, hidden at 0.
- In `tick`, add `spell_fx.tick(step)` beside `fx.tick(delta)` inside `_tick_numbers` so a paused card screen freezes effects with the world.

- [ ] **Step 4: Run the whole suite.** `test_melee_swing.gd` must still pass (the mace path now gets its performance from `_play_cast`).

- [ ] **Step 5: Commit**

```bash
git add game/scenes/main.gd game/visuals/actor_visual.gd game/tests/test_cast_effects.gd
git commit -m "feat: every cast plays a recipe and a performance"
```

---

### Task 6: Mana Lance — the line behaviour

**Files:**
- Create: `game/ability/line_cast.gd`
- Modify: `game/ability/ability_def.gd` (`line_width`), `game/classes/class_kit.gd` (`_def_from_row`), `game/scenes/main.gd` (new `"line"` arm)
- Test: `game/tests/test_line_cast.gd`

**Interfaces:**
- Produces: `class_name LineCast`
  - `static func hits(origin: Vector3, aim: Vector3, length: float, half_width: float, enemies: Array) -> Array`
  - Flat XZ: point-to-segment distance ≤ `half_width`, and the projection onto `aim` is within `0..length`.
- Consumes: `Ability.cast_range()` for `length`, `Ability.cast_area() * 0.5` for `half_width`.
- Behaviour: each body caught takes `CombatWiring.resolve_hit(body, damage, element, "hit", who.last_crit, _report_dealt, _report_arc, _report_burst)`; multicast fires once per emission (each with its own `target`).

- [ ] **Step 1: Write the failing test** `game/tests/test_line_cast.gd`

```gdscript
extends TestCase

func _foe(at: Vector3) -> Enemy:
	var foe := Enemy.new()
	foe.position = at
	track(foe)
	return foe

func test_a_body_in_the_corridor_is_hit() -> void:
	var foe := _foe(Vector3(0.5, 0.0, -10.0))
	var hit := LineCast.hits(Vector3.ZERO, Vector3.FORWARD, 14.0, 0.6, [foe])
	assert_eq(hit.size(), 1, "0.5 m off the axis, 10 m out")

func test_a_body_outside_the_width_is_missed() -> void:
	var foe := _foe(Vector3(0.9, 0.0, -10.0))
	assert_eq(LineCast.hits(Vector3.ZERO, Vector3.FORWARD, 14.0, 0.6, [foe]).size(), 0,
			"0.9 m off a 0.6 m half-width")

func test_a_body_behind_or_beyond_is_missed() -> void:
	assert_eq(LineCast.hits(Vector3.ZERO, Vector3.FORWARD, 14.0, 0.6, [_foe(Vector3(0, 0, 2.0))]).size(), 0,
			"behind")
	assert_eq(LineCast.hits(Vector3.ZERO, Vector3.FORWARD, 14.0, 0.6, [_foe(Vector3(0, 0, -20.0))]).size(), 0,
			"beyond the reach")

func test_the_height_is_ignored() -> void:
	assert_eq(LineCast.hits(Vector3.ZERO, Vector3.FORWARD, 14.0, 0.6,
			[_foe(Vector3(0.0, 40.0, -10.0))]).size(), 1, "flat corridor")

func test_mana_lance_burns_a_body_in_line() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_lance.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("wizard")
	main.abilities.clear()
	main.kit_row = ClassKit.row("wizard", "mana_lance")
	var in_line := _foe(Vector3(0.3, 0.0, -10.0))
	var off_line := _foe(Vector3(6.0, 0.0, -10.0))
	main.spawner.add_child(in_line)
	main.spawner.add_child(off_line)
	var before := in_line.health
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -10.0), 34.0)
	assert_true(in_line.health < before, "the lance burns")
	assert_almost_eq(off_line.health, off_line.max_health, 0.001, "off-axis body untouched")
	main.free()
```

- [ ] **Step 2: Run the suite; expect `LineCast` load failure.**

- [ ] **Step 3: Implement** `LineCast`, the `line_width` field defaulting to 0.0, the ClassKit mapping (`line_width` ← row `radius`; fall back to 1.2 when the row has none), and the `"line"` arm in `resolve_cast_for`:

```gdscript
"line":
	var dir := Vector3(target.x - origin.x, 0.0, target.z - origin.z).normalized()
	if dir.is_zero_approx():
		dir = caster.facing if caster != null else Vector3.FORWARD
	var caught := LineCast.hits(origin, dir, who.cast_range(), who.cast_area() * 0.5,
			spawner.get_children())
	for body in caught:
		if body is Enemy:
			CombatWiring.resolve_hit(body, damage, _imbue_of(member), "hit", who.last_crit,
					_report_dealt, _report_arc, _report_burst)
```

- [ ] **Step 4: Run the suite.**

- [ ] **Step 5: Commit**

```bash
git add game/ability/line_cast.gd game/ability/ability_def.gd game/classes/class_kit.gd game/scenes/main.gd game/tests/test_line_cast.gd
git commit -m "feat: mana lance burns a corridor"
```

---

### Task 7: Blink — the mobility behaviour

**Files:**
- Modify: `game/ability/ability_def.gd` (`distance`), `game/classes/class_kit.gd`, `game/scenes/main.gd` (`"mobility"` arm)
- Test: `game/tests/test_blink_teleport.gd`

**Interfaces:**
- Produces: `Main.blink_to(body: Wizard, aim: Vector3, distance: float) -> Vector3` — returns the arrival point; clamps to `body.arena_limit` when it is > 0, calls `snap_to_ground()`.
- Behaviour: arrival nova at the arrival point with the cast's damage and `who.cast_area()`; the casts' extra firings each land their own nova.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func _wizard() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_blink.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("wizard")
	main.abilities.clear()
	main.kit_row = ClassKit.row("wizard", "blink")
	return main

func test_blink_moves_eight_metres_along_the_aim() -> void:
	var main := _wizard()
	var start: Vector3 = main.player.position
	main.resolve_cast(start, start + Vector3(0.0, 0.0, -10.0), 0.0)
	assert_almost_eq(main.player.position.distance_to(start), 8.0, 0.05, "eight metres")
	assert_almost_eq(main.player.position.y, 0.0, 0.001, "on the ground")
	main.free()

func test_blink_stays_inside_the_arena() -> void:
	var main := _wizard()
	main.player.arena_limit = 5.0
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -10.0), 0.0)
	assert_true(main.player.position.length() <= 5.001, "clamped to the arena")
	main.free()

func test_blink_nova_lands_where_you_arrive() -> void:
	var main := _wizard()
	var foe := Enemy.new()
	foe.position = Vector3(0.0, 0.0, -8.0)
	track(foe)
	main.spawner.add_child(foe)
	var before := foe.health
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -10.0), 12.0)
	assert_true(foe.health < before, "the arrival burns the body you land on")
	main.free()

func test_a_blink_with_no_body_does_not_crash() -> void:
	var main := _wizard()
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -10.0), 0.0, -1)
	assert_true(main.player.position.length() < 0.001, "the real body stays put")
	main.free()
```

- [ ] **Step 2: Run the suite; expect failure.**

- [ ] **Step 3: Implement** the `distance` field and mapping, `blink_to`, and the arm:

```gdscript
"mobility":
	var caster := _body_of(member)
	if caster != null:
		var aim := Vector3(target.x - origin.x, 0.0, target.z - origin.z).normalized()
		if aim.is_zero_approx():
			aim = caster.facing
		var arrival := blink_to(caster, aim, who.definition.distance)
		_nova(who, damage, member, arrival, _imbue_of(member))
```

- [ ] **Step 4: Run the suite.**

- [ ] **Step 5: Commit**

```bash
git add game/ability/ability_def.gd game/classes/class_kit.gd game/scenes/main.gd game/tests/test_blink_teleport.gd
git commit -m "feat: blink teleports and detonates on arrival"
```

---

### Task 8: `SpellZones` and Gravity Well's pull

**Files:**
- Create: `game/run/spell_zones.gd`, `game/visuals/zone_visual.gd`
- Modify: `game/ability/ability_def.gd` (`pull`), `game/classes/class_kit.gd`, `game/scenes/main.gd` (fields, tick near :1729, `"pull_zone"` arm)
- Test: `game/tests/test_pull_zone.gd`

**Interfaces:**
- Produces: `class_name SpellZones extends Node3D`
  - `func add(kind: String, data: Dictionary) -> void`
  - `func tick(delta: float, enemies: Array, bodies: Array) -> void`
  - `func clear() -> void`, `func count() -> int`
  - `func record(index: int) -> Dictionary`
  - Records: `{kind, center, radius, time_left, tick_left, member, node}`; one `ZoneVisual` child per record for the ground field.
- Consumes: `Torus.wrap_point` only when the offset crosses a seam; `Main.spell_zones.tick(step, spawner.get_children(), _living_bodies())` right after `_tick_runes(step)`.
- Pull numbers: `pull` 6 m/s, tick 0.1 s, radius 5, duration 3.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func _main() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_pull.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("wizard")
	main.abilities.clear()
	main.kit_row = ClassKit.row("wizard", "gravity_well")
	return main

func test_a_body_inside_is_pulled_to_the_centre() -> void:
	var main := _main()
	var foe := Enemy.new()
	foe.position = Vector3(5.0, 0.0, 0.0)
	track(foe)
	main.spawner.add_child(foe)
	main.resolve_cast(Vector3.ZERO, Vector3.ZERO, 0.0)
	for i in int(round(3.0 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_true(foe.position.length() < 1.0, "inside the well")
	main.free()

func test_a_body_outside_the_radius_is_untouched() -> void:
	var main := _main()
	var foe := Enemy.new()
	foe.position = Vector3(6.0, 0.0, 0.0)
	track(foe)
	main.spawner.add_child(foe)
	main.resolve_cast(Vector3.ZERO, Vector3.ZERO, 0.0)
	for i in int(round(1.0 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_almost_eq(foe.position.x, 6.0, 0.001, "outside the 5 m radius")
	main.free()

func test_the_well_expires() -> void:
	var main := _main()
	main.resolve_cast(Vector3.ZERO, Vector3.ZERO, 0.0)
	assert_eq(main.spell_zones.count(), 1, "one record")
	for i in int(round(3.2 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_eq(main.spell_zones.count(), 0, "and gone")
	main.free()
```

- [ ] **Step 2: Run the suite; expect failure.**

- [ ] **Step 3: Implement** `ZoneVisual` (pooled disc + ring + inward orbs, `tick(delta, fraction)`), `SpellZones` (`add` builds the record and its visual; `tick` advances `time_left`, pulses pull every 0.1 s, calls `node.tick`), the `pull` field + mapping, `main.spell_zones` built beside `spell_fx` and ticked after `_tick_runes`, plus the `"pull_zone"` arm:

```gdscript
"pull_zone":
	spell_zones.add("pull", {"center": at if at.is_finite() else origin,
			"radius": who.cast_area(), "time_left": who.effect_duration(),
			"pull": who.definition.pull, "member": member})
```

On record death, remove and `queue_free` the visual.

- [ ] **Step 4: Run the suite.**

- [ ] **Step 5: Commit**

```bash
git add game/run/spell_zones.gd game/visuals/zone_visual.gd game/ability/ability_def.gd game/classes/class_kit.gd game/scenes/main.gd game/tests/test_pull_zone.gd
git commit -m "feat: gravity well pulls the horde in"
```

---

### Task 9: Time Warp — the slow field

**Files:**
- Modify: `game/combat/enemy.gd` (`speed_scale`, `effective_speed()`), `game/ability/ability_def.gd` (`slow`), `game/classes/class_kit.gd`, `game/scenes/main.gd` (`"slow_field"` arm)
- Modify: `game/run/spell_zones.gd` (slow records)
- Test: `game/tests/test_slow_field.gd`

**Interfaces:**
- Produces: `Enemy.speed_scale: float := 1.0`, `Enemy.effective_speed() -> float` = `_move_speed * speed_scale`; `_physics_process` uses `effective_speed()`.
- Slow semantics: `slow = 0.4` means speed × 0.6. A record sets `speed_scale = minf(current, 1.0 - slow)` on every enemy inside; a zone tick with any slow record first resets every enemy's `speed_scale` to 1.0 so no body stays slowed after leaving.
- Zone: radius `cast_area()` (5.5), duration `effect_duration()` (5), tick 0.1 s.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func _main() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_slow.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("wizard")
	main.abilities.clear()
	main.kit_row = ClassKit.row("wizard", "time_warp")
	return main

func test_a_body_in_the_field_is_slowed() -> void:
	var main := _main()
	var foe := Enemy.new()
	foe.position = Vector3(2.0, 0.0, 0.0)
	track(foe)
	main.spawner.add_child(foe)
	main.resolve_cast(Vector3.ZERO, Vector3.ZERO, 0.0)
	main.tick(0.1)
	assert_almost_eq(foe.speed_scale, 0.6, 0.001, "40% slow")
	assert_almost_eq(foe.effective_speed(), foe.move_speed() * 0.6, 0.001, "and the movement uses it")
	main.free()

func test_leaving_the_field_restores_full_speed() -> void:
	var main := _main()
	var foe := Enemy.new()
	foe.position = Vector3(2.0, 0.0, 0.0)
	track(foe)
	main.spawner.add_child(foe)
	main.resolve_cast(Vector3.ZERO, Vector3.ZERO, 0.0)
	main.tick(0.1)
	foe.position = Vector3(30.0, 0.0, 0.0)
	main.tick(0.1)
	assert_almost_eq(foe.speed_scale, 1.0, 0.001, "no sticky slow")
	main.free()

func test_the_field_expires_and_no_body_stays_slowed() -> void:
	var main := _main()
	var foe := Enemy.new()
	foe.position = Vector3(2.0, 0.0, 0.0)
	track(foe)
	main.spawner.add_child(foe)
	main.resolve_cast(Vector3.ZERO, Vector3.ZERO, 0.0)
	for i in int(round(5.2 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_eq(main.spell_zones.count(), 0, "the field is gone")
	assert_almost_eq(foe.speed_scale, 1.0, 0.001, "and the body is free")
	main.free()

func test_slow_actually_costs_distance() -> void:
	var main := _main()
	var foe := Enemy.new()
	foe.position = Vector3(0.0, 0.0, -10.0)
	track(foe)
	main.spawner.add_child(foe)
	var tree := Engine.get_main_loop() as SceneTree
	var start: Vector3 = foe.position
	for i in 10:
		await tree.physics_frame
	var open_distance: float = foe.position.distance_to(start)
	foe.position = start
	main.resolve_cast(Vector3.ZERO, Vector3.ZERO, 0.0)
	main.tick(0.1)
	for i in 10:
		await tree.physics_frame
	var slow_distance: float = foe.position.distance_to(start)
	assert_true(slow_distance < open_distance * 0.8, "slow covers less ground (%.3f vs %.3f)"
			% [slow_distance, open_distance])
	main.free()
```

- [ ] **Step 2: Run the suite; expect failure.**

- [ ] **Step 3: Implement** `speed_scale`/`effective_speed` in `Enemy`, the `slow` field + mapping, slow records in `SpellZones`, and the `"slow_field"` arm adding a record with `slow: who.definition.slow`.

- [ ] **Step 4: Run the suite.**

- [ ] **Step 5: Commit**

```bash
git add game/combat/enemy.gd game/run/spell_zones.gd game/ability/ability_def.gd game/classes/class_kit.gd game/scenes/main.gd game/tests/test_slow_field.gd
git commit -m "feat: time warp slows everything inside"
```

---

### Task 10: Arcane Orbit

**Files:**
- Modify: `game/scenes/main.gd` (`"orbit"` arm), `game/visuals/actor_visual.gd` (orbit orbs already added in Task 5)
- Modify: `game/run/spell_zones.gd` (orbit records)
- Test: `game/tests/test_orbit_zone.gd`

**Interfaces:**
- Consumes: `MeleeArc.hits(center, Vector3.RIGHT, radius, 360.0, enemies)`, `CombatWiring.resolve_area`.
- Behaviour: record `{kind: "orbit", follower: Wizard, radius: 2.4, time_left: 8, damage, tick: 0.5, member}`; every 0.5 s one hit on everything inside; the centre follows `follower.position`; `spell_zones` turns `follower.rig.set_orbit(...)` on at `add` and off when the record dies.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func _main() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_orbit.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("wizard")
	main.abilities.clear()
	main.kit_row = ClassKit.row("wizard", "arcane_orbit")
	return main

func test_a_body_inside_the_orbit_is_burned_every_half_second() -> void:
	var main := _main()
	var foe := Enemy.new()
	foe.position = Vector3(2.0, 0.0, 0.0)
	foe.max_health = 400.0
	foe.health = 400.0
	track(foe)
	main.spawner.add_child(foe)
	main.resolve_cast(Vector3.ZERO, Vector3.ZERO, 7.0)
	main.tick(0.6)
	var once := foe.health
	assert_true(once < 400.0, "one tick landed")
	assert_true(main.player.rig.orbit_visible(), "four orbs are circling")
	main.tick(0.5)
	assert_true(foe.health < once, "a second tick landed")
	main.free()

func test_a_body_outside_is_not_hit() -> void:
	var main := _main()
	var foe := Enemy.new()
	foe.position = Vector3(3.0, 0.0, 0.0)
	track(foe)
	main.spawner.add_child(foe)
	main.resolve_cast(Vector3.ZERO, Vector3.ZERO, 7.0)
	main.tick(0.6)
	assert_almost_eq(foe.health, foe.max_health, 0.001, "2.4 m radius, 3 m away")
	main.free()

func test_the_orbit_follows_the_caster() -> void:
	var main := _main()
	var foe := Enemy.new()
	foe.position = Vector3(30.0, 0.0, 0.0)
	track(foe)
	main.spawner.add_child(foe)
	main.resolve_cast(Vector3.ZERO, Vector3.ZERO, 7.0)
	main.player.position = Vector3(30.0, 0.0, 0.0)
	main.tick(0.6)
	assert_true(foe.health < foe.max_health, "the ring travelled with the body")
	main.free()

func test_the_orbit_expires_and_the_orbs_go_away() -> void:
	var main := _main()
	main.resolve_cast(Vector3.ZERO, Vector3.ZERO, 7.0)
	for i in int(round(8.2 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_eq(main.spell_zones.count(), 0, "record gone")
	assert_true(not main.player.rig.orbit_visible(), "orbs gone")
	main.free()
```

- [ ] **Step 2: Run the suite; expect failure.**

- [ ] **Step 3: Implement** the orbit record in `SpellZones` (follow the follower, tick every 0.5 s, resolve area hits), the `"orbit"` arm, and `ActorVisual.set_orbit`/`orbit_visible` (Task 5 already added the orbs; this task wires the visibility to the record).

- [ ] **Step 4: Run the suite.**

- [ ] **Step 5: Commit**

```bash
git add game/run/spell_zones.gd game/scenes/main.gd game/visuals/actor_visual.gd game/tests/test_orbit_zone.gd
git commit -m "feat: arcane orbit circles the caster"
```

---

### Task 11: Meteor — the delayed strike

**Files:**
- Modify: `game/run/spell_zones.gd` (delayed records), `game/scenes/main.gd` (`"delayed_strike"` arm), `game/ability/ability_def.gd` (`delay` already carried by Task 2, confirm the mapping)
- Test: `game/tests/test_delayed_strike.gd`

**Interfaces:**
- Behaviour: record `{kind: "delayed", center: at, radius: who.cast_area(), time_left: who.definition.delay, damage, member, element}`; on reaching zero, one area hit on everything inside `radius` through `CombatWiring.resolve_area` (flat radius, `360°`), then the record dies and the telegraph clears. The `ZoneVisual` shows a disc and a ring whose `urgency` grows with `1 - time_left / delay`.

- [ ] **Step 1: Write the failing test**

```gdscript
extends TestCase

func _main() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_meteor.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("wizard")
	main.abilities.clear()
	main.kit_row = ClassKit.row("wizard", "meteor")
	return main

func test_nothing_lands_before_the_delay() -> void:
	var main := _main()
	var foe := Enemy.new()
	foe.position = Vector3(1.0, 0.0, 0.0)
	track(foe)
	main.spawner.add_child(foe)
	main.resolve_cast(Vector3(2.0, 0.0, 0.0), Vector3(2.0, 0.0, 0.0), 60.0)
	main.tick(1.0)
	assert_almost_eq(foe.health, foe.max_health, 0.001, "not yet")
	main.free()

func test_the_meteor_lands_after_the_delay() -> void:
	var main := _main()
	var foe := Enemy.new()
	foe.position = Vector3(1.0, 0.0, 0.0)
	track(foe)
	main.spawner.add_child(foe)
	main.resolve_cast(Vector3(2.0, 0.0, 0.0), Vector3(2.0, 0.0, 0.0), 60.0)
	main.tick(1.35)
	assert_true(foe.health < foe.max_health, "and lands")
	main.free()

func test_a_body_outside_the_radius_is_missed() -> void:
	var main := _main()
	var foe := Enemy.new()
	foe.position = Vector3(9.0, 0.0, 0.0)
	track(foe)
	main.spawner.add_child(foe)
	main.resolve_cast(Vector3(2.0, 0.0, 0.0), Vector3(2.0, 0.0, 0.0), 60.0)
	main.tick(1.35)
	assert_almost_eq(foe.health, foe.max_health, 0.001, "4 m radius, 7 m away")
	main.free()

func test_a_second_meteor_does_not_cancel_the_first() -> void:
	var main := _main()
	var foe := Enemy.new()
	foe.position = Vector3(1.0, 0.0, 0.0)
	track(foe)
	main.spawner.add_child(foe)
	main.resolve_cast(Vector3(2.0, 0.0, 0.0), Vector3(2.0, 0.0, 0.0), 60.0)
	main.resolve_cast(Vector3(8.0, 0.0, 0.0), Vector3(8.0, 0.0, 0.0), 60.0)
	main.tick(1.35)
	assert_true(foe.health < foe.max_health, "the first still lands")
	main.free()
```

- [ ] **Step 2: Run the suite; expect failure.**

- [ ] **Step 3: Implement** the delayed record, the telegraph visual (`strike_marker.gdshader` with `urgency` on a `disc` + `ring` under the zone), and the `"delayed_strike"` arm:

```gdscript
"delayed_strike":
	spell_zones.add("delayed", {"center": at if at.is_finite() else origin,
			"radius": who.cast_area(), "time_left": who.definition.delay,
			"damage": damage, "member": member, "element": _imbue_of(member)})
```

The recipe's falling rock is already in Task 2's beat list and starts with the cast, so the visual and the timer agree.

- [ ] **Step 4: Run the suite.**

- [ ] **Step 5: Commit**

```bash
git add game/run/spell_zones.gd game/scenes/main.gd game/tests/test_delayed_strike.gd
git commit -m "feat: meteor telegraphs and lands where it promises"
```

---

### Task 12: The visual gate, the budget, and the 2p check

**Files:**
- Create: `game/tests/shot_spells.gd`
- Modify: `docs/testing-results.csv` only if the project's convention records the suite total (leave the unrelated dirty content alone)

**Interfaces:**
- Consumes: everything above. The probe is a `SceneTree` script like `probe_visuals.gd`: changes to `arena.tscn`, picks a hero, sets `arena.kit_row`, calls `arena.resolve_cast(...)`, waits `RenderingServer.frame_post_draw`, saves `builds/shots/spells/<id>.png`, prints `SPELLS ok=<n> skipped=<n>`.
- Produces: a contact sheet the owner can review without playing.

- [ ] **Step 1: Write the probe** so it fails loudly when a spell draws nothing: after each cast, `assert` the effect count rose; `ok += 1` per spell that did.

- [ ] **Step 2: Run it** (windowed, not `--headless`):

`D:\GameDev\bin\godot.cmd --path game --script res://tests/shot_spells.gd`

Expected: `SPELLS ok=19 skipped=0`, 19 PNGs in `builds/shots/spells/`.

- [ ] **Step 3: Look at the frames.** Every spell must be distinguishable in a still, from the default camera, at 24 m. Fix only recipes (sizes, delays, tints) — no new shapes. Re-run the suite after every recipe edit.

- [ ] **Step 4: Budget check.** Run the existing 300-body benchmark before and after the branch, same machine, same seed:
`D:\GameDev\bin\godot.cmd --path game --script res://tests/run_probe.gd` (or whatever the project's benchmark entry is today). Record both numbers in the commit message; a drop larger than 5 fps at 300 bodies is a bug to fix, not a number to explain.

- [ ] **Step 5: 2p check.** Host and join on two windows, each player casts once. Both players must see their *own* effect and performance. If the guest's casts resolve only on the host and the guest sees nothing, say so and stop — that is the spec's open question, not something to paper over.

- [ ] **Step 6: Report the honest total.** Run the suite and record `TESTS <n> passed 0 failed` together with the delta from 636 (every new method counts once). Commit:

```bash
git add game/tests/shot_spells.gd
git commit -m "test: contact sheet for all spell effects"
```

---

## Self-review notes (for the executor)

- Task 5 ships `spell_fx` only. `Main.spell_zones` is declared by Task 8, which creates `SpellZones`; a typed field for a class that does not exist yet is a parse error and would break every test run.
- Task 2's `_ctx` resolves the class with `_class_of(id)` so cleric ids are looked up under `"cleric"`; a `wizard` lookup returns `{}` for them.
- Every recipe must use `ctx["radius"]` / `ctx["reach"]` rather than the row numbers, so Reach and area scrolls change the picture.
- `test_spell_fx` asserts `skipped_beats() == 32`; if the implementation returns pool nodes to the pool on a *delay* (they are consumed at spawn), the count is stable. Keep `skipped` monotonic per `play` call, reset only by `clear()`.
