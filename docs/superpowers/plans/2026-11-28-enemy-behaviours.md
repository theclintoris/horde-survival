# Enemy Behaviours Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Skeletons keep chasing the player blindly; hounds and guards take up a
bearing around their target, hold on a ring outside melee reach, dart in to
strike and fall back. The field ceiling drops from 300 to 240 bodies.

**Architecture:** `Enemy` gains a second movement decision beside its existing
chase: a four-state ring cycle (close, hold, dart, recover) driven by the
existing `_contact_cooldown`, with a per-archetype ring radius, stalk time and
retreat scale. The movement decision is split out of `_pursue` into
`steer_velocity`, which a headless test can call without a physics step. The
spawner hands each spawned body an ordinal that becomes its bearing, so
consecutive spawns spread around the circle. `_facing` keeps pointing at the
target in every state: the strike geometry and the wind-up marker are built from
it, so a body that backs away while watching you is the correct read.

**Tech Stack:** GDScript, Godot 4.7.2. Headless test suite, no new engine
features, no new dependencies.

**Spec:** `docs/superpowers/specs/2026-11-28-enemy-behaviours-design.md`

## Global Constraints

- Godot 4.7.2 at `D:\GameDev\bin\godot.cmd`; suite command is
  `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`.
- Baseline before this plan: `TESTS 670 passed 0 failed`.
- **Test counts are a contract**: the suite counts one pass per `test_*` method.
  `CODEX_HANDOFF.md` states the count; update it to the printed number.
- A `SCRIPT ERROR` fails the run even when the summary says passed. Treat one as
  a real failure and fix it before committing.
- Never `add_child` in a `TestCase` (tests are `RefCounted`). Nodes built by hand
  are registered with `track()` so `cleanup()` frees them.
- Text files are UTF-8 with `\n` newlines.
- Commit only the files named in the task (`git add` takes explicit paths):
  the working tree holds another session's uncommitted icon and spell-fx work,
  which must not enter these commits.
- No new `class_name`, so no `--import` run is needed.
- The game runs at 60 Hz with up to 240 bodies: steering stays O(1) per body,
  no neighbour queries, no per-frame allocations of new nodes.

## Review Focus

Inputs the spec implies but no plan test would otherwise exercise. Each line has
its test in Task 2.

1. **A target standing exactly on the body** (offset zero): expect no NaN, no
   drift, no error — the body stands. `test_a_target_on_top_of_a_raider_produces_no_velocity`.
2. **The target outruns a dart:** expect the body to keep closing at full speed
   instead of stalling on a ring point it will never reach.
   `test_a_hound_mid_dart_keeps_chasing_a_fleeing_target`.
3. **A chilled body falls back:** expect the retreat to use the slowed speed the
   frame was given, not the base speed.
   `test_a_hound_falls_back_at_the_slower_speed_it_is_given`.
4. **A co-op retarget swaps the player:** expect the ring to be built around the
   new target, so the body walks around rather than to the old player.
   `test_the_ring_moves_with_the_target`.
5. **The target walks into a body that is falling back:** expect the strike to
   win over the ring when the swing is ready — no walking away from something it
   can already hit — and expect a body whose swing is still on cooldown to keep
   leaving the pile anyway, or the cycle stalls in reach and re-swings forever.
   `test_a_hound_in_reach_strikes_instead_of_falling_back`,
   `test_a_hound_backs_out_even_when_it_is_still_in_reach`.

---

### Task 1: The field holds 240 bodies

**Files:**
- Modify: `game/combat/spawner.gd:16-21`
- Test: `game/tests/test_spawner.gd:126-132`
- Modify: `CODEX_HANDOFF.md:14-17` (the 300-body bullet) and `:23`

**Interfaces:**
- Consumes: nothing.
- Produces: `Spawner.DEFAULT_CAP == 240`. Nothing else in the plan depends on
  the value; every test that sets `alive_cap` explicitly is unaffected.

- [ ] **Step 1: Tighten the cap test to the new number**

In `game/tests/test_spawner.gd`, replace the whole
`test_the_field_holds_three_hundred_bodies` function with:

```gdscript
func test_the_field_holds_two_hundred_and_forty_bodies() -> void:
	var spawner := Spawner.new()
	assert_eq(spawner.alive_cap, Spawner.DEFAULT_CAP, "the default ceiling is 240")
	assert_eq(Spawner.DEFAULT_CAP, 240, "and the number is 240")
	assert_true(not spawner.should_spawn(0.0, 240, 1.0), "a full field holds")
	assert_true(spawner.should_spawn(0.0, 239, 1.0), "one slot left lets the wave in")
	spawner.free()
```

Leave `test_a_ceiling_can_still_be_removed` alone: it sets `NO_CAP`, where 300
alive is legitimately still spawnable.

- [ ] **Step 2: Run the suite and watch it fail**

Run: `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`
Expected: non-zero exit and two failures naming the ceiling, e.g.
`test_the_field_holds_two_hundred_and_forty_bodies expected 240 got 300`.

- [ ] **Step 3: Change the constant**

In `game/combat/spawner.gd` replace the comment block and constant at lines
16-20 with:

```gdscript
## The field only ever holds this many bodies, and the horde spreads around the
## player rather than stacking in one lane, so 240 reads as a crowd without
## paying for the extra physics. The benchmark measured 325 fps at 240 bodies
## (and 188 at 300). Tests that want no spawning set this to 0; NO_CAP removes
## the ceiling.
const NO_CAP := -1
const DEFAULT_CAP := 240
```

- [ ] **Step 4: Run the suite and watch it pass**

Run the same command. Expected: `TESTS 670 passed 0 failed`, exit 0, no leak
warnings. The count does not move: one test was renamed, not added.

- [ ] **Step 5: Update the handoff**

In `CODEX_HANDOFF.md` change the bullet at lines 14-17 to read
"**The field holds 240 bodies**: `Spawner.alive_cap` defaults to `DEFAULT_CAP`
(240); ... A benchmark of the real arena measured 1350 / 878 / 325 / 188 / 33.5
fps at 60 / 120 / 240 / 300 / 400 bodies on the RTX 4070, so 240 leaves roughly
five times the headroom the 60 Hz floor needs." and the line 23 phrase
"the 300-body ceiling" to "the 240-body ceiling".

- [ ] **Step 6: Commit**

```bash
git add game/combat/spawner.gd game/tests/test_spawner.gd CODEX_HANDOFF.md
git commit -m "feat: cap the field at 240 bodies"
```

---

### Task 2: Hounds and guards hold a ring, dart, and recover

**Files:**
- Modify: `game/combat/enemy.gd:6` (archetype enum sits here; the new `Phase`
  enum goes beside it), `:21-31` (state vars), `:100-120` (`configure`),
  `:193-218` (`_pursue`), `:220-223` (`strike_reaches`).
- Test: `game/tests/test_enemy_modes.gd` (create)

**Interfaces:**
- Consumes: `Enemy._place`, `Enemy.strike_reaches`, `Enemy._contact_cooldown`,
  `Enemy._attack_elapsed`, `Enemy._windup`, `Enemy.FOLLOW_THROUGH` (all exist).
- Produces, relied on by Task 3:
  - `enum Phase { CLOSE, HOLD, DART, RECOVER }`
  - `var slot_angle: float` (radians, default `0.0`)
  - `func set_slot(ordinal: int) -> void`
  - `func steer_velocity(offset: Vector3, step: float, speed: float) -> Vector3`
  - `func _slot_point() -> Vector3`
  - `func _advance_swing(offset: Vector3, step: float, attack_rate: float) -> void`
  - per-archetype vars `_surrounds: bool`, `_standoff: float`, `_stalk: float`,
    `_retreat_scale: float`, and `_phase: int`, `_stalk_left: float`

- [ ] **Step 1: Write the failing test file**

Create `game/tests/test_enemy_modes.gd`:

```gdscript
extends TestCase

## The steering seam exists so a test can ask what a body would do this frame
## without a physics step, a tree, or a rig. Everything below drives it directly.

func _body(kind: int, at: Vector3, slot: int) -> Enemy:
	var enemy := Main.ENEMY_SCENE.instantiate() as Enemy
	enemy.configure(kind)
	enemy.set_slot(slot)
	enemy.position = at
	track(enemy)
	return enemy

func _target(at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	track(node)
	return node

func _steer(enemy: Enemy, speed := -1.0) -> Vector3:
	var pace := enemy.move_speed() if speed < 0.0 else speed
	return enemy.steer_velocity(enemy.target.position - enemy.position, 1.0 / 60.0, pace)

func _slot_point(enemy: Enemy, at: Vector3) -> Vector3:
	return at + Vector3(cos(enemy.slot_angle), 0.0, sin(enemy.slot_angle)) * enemy._standoff

func test_a_raider_steers_straight_at_its_target() -> void:
	var enemy := _body(Enemy.Archetype.BONE_RAIDER, Vector3(0.0, 0.0, 10.0), 0)
	enemy.target = _target(Vector3.ZERO)
	var velocity := _steer(enemy, 1.0)
	assert_almost_eq(velocity.x, 0.0, 0.001, "no sideways drift")
	assert_almost_eq(velocity.z, -1.0, 0.001, "one metre per second straight at the target")

func test_a_raider_in_reach_stands_still() -> void:
	var enemy := _body(Enemy.Archetype.BONE_RAIDER, Vector3(0.0, 0.0, 0.70), 0)
	enemy.target = _target(Vector3.ZERO)
	assert_eq(_steer(enemy), Vector3.ZERO, "in reach it holds for the swing")

func test_a_target_on_top_of_a_raider_produces_no_velocity() -> void:
	var enemy := _body(Enemy.Archetype.BONE_RAIDER, Vector3.ZERO, 0)
	enemy.target = _target(Vector3.ZERO)
	assert_eq(enemy.steer_velocity(Vector3.ZERO, 1.0 / 60.0, 1.0), Vector3.ZERO, "an overlapping target asks for no movement")

func test_a_hound_waits_on_its_ring_while_the_cooldown_runs() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3.ZERO, 0)
	enemy.target = _target(Vector3.ZERO)
	enemy.position = _slot_point(enemy, Vector3.ZERO)
	enemy._contact_cooldown = 1.0
	assert_eq(_steer(enemy), Vector3.ZERO, "a hound on its ring waits out the cooldown")

func test_a_hound_darts_once_its_cooldown_is_ready() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3.ZERO, 0)
	enemy.target = _target(Vector3.ZERO)
	enemy.position = _slot_point(enemy, Vector3.ZERO)
	enemy._contact_cooldown = 0.0
	var velocity := Vector3.ZERO
	for i in 20:
		velocity = _steer(enemy)
	var at_target := (enemy.target.position - enemy.position).normalized()
	assert_almost_eq(velocity.length(), enemy.move_speed(), 0.001, "a ready hound closes at full speed")
	assert_almost_eq(velocity.normalized().dot(at_target), 1.0, 0.01, "straight at the target")

func test_a_hound_falls_back_outward_after_a_swing() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(2.0, 0.0, 0.0), 0)
	enemy.target = _target(Vector3.ZERO)
	enemy._phase = Enemy.Phase.RECOVER
	enemy._contact_cooldown = 0.5
	var velocity := _steer(enemy)
	assert_almost_eq(velocity.length(), enemy.move_speed(), 0.001, "back out at full speed")
	assert_true(velocity.dot(enemy.position) > 0.0, "away from the target, not toward it")

func test_a_hound_falls_back_at_the_slower_speed_it_is_given() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(2.0, 0.0, 0.0), 0)
	enemy.target = _target(Vector3.ZERO)
	enemy._phase = Enemy.Phase.RECOVER
	enemy._contact_cooldown = 0.5
	assert_almost_eq(_steer(enemy, 2.0).length(), 2.0, 0.001, "a chilled hound retreats at the speed it was given")

func test_a_hound_in_reach_strikes_instead_of_falling_back() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.6, 0.0, 0.0), 0)
	enemy.target = _target(Vector3.ZERO)
	enemy._phase = Enemy.Phase.RECOVER
	enemy._contact_cooldown = 0.0
	assert_eq(_steer(enemy), Vector3.ZERO, "the strike wins over the ring")

func test_a_hound_backs_out_even_when_it_is_still_in_reach() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.6, 0.0, 0.0), 0)
	enemy.target = _target(Vector3.ZERO)
	enemy._phase = Enemy.Phase.RECOVER
	enemy._contact_cooldown = 0.3
	var velocity := _steer(enemy)
	assert_true(velocity.length() > 0.0, "a body mid-swing does not stand in reach")
	assert_true(velocity.dot(enemy.position) > 0.0, "it leaves the pile while the cooldown runs")

func test_a_hound_mid_dart_keeps_chasing_a_fleeing_target() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 9.0), 0)
	enemy.target = _target(Vector3.ZERO)
	enemy._phase = Enemy.Phase.DART
	var velocity := _steer(enemy)
	var at_target := (enemy.target.position - enemy.position).normalized()
	assert_almost_eq(velocity.length(), enemy.move_speed(), 0.001, "no stalling on an unreachable ring")
	assert_almost_eq(velocity.normalized().dot(at_target), 1.0, 0.01, "still closing")

func test_the_ring_moves_with_the_target() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(4.5, 0.0, 0.0), 0)
	enemy.target = _target(Vector3.ZERO)
	var here := enemy._slot_point()
	var elsewhere := _target(Vector3(10.0, 0.0, 0.0))
	enemy.target = elsewhere
	assert_almost_eq(enemy._slot_point().x - 10.0, here.x, 0.001, "the same bearing around the new player")

func test_a_boss_hound_ignores_the_ring() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3.ZERO, 0)
	enemy.make_boss("Warden", 8.0, "Fire")
	enemy.target = _target(Vector3.ZERO)
	enemy.position = _slot_point(enemy, Vector3.ZERO)
	enemy._contact_cooldown = 1.0
	assert_almost_eq(_steer(enemy).length(), enemy.move_speed(), 0.001, "a boss walks straight in, cooldown or not")

func test_the_guard_holds_a_wider_ring_than_the_hound() -> void:
	var hound := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3.ZERO, 0)
	var guard := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 0)
	assert_true(guard._standoff > hound._standoff, "the guard waits farther out than the hound")
	assert_true(hound._standoff > 2.0, "and both wait outside melee reach")
```

- [ ] **Step 2: Run the suite and watch it fail**

Run the suite command. Expected: failures, not a parse error — `set_slot` and
`steer_velocity` are missing, so the test file's bodies report
`Invalid call. Nonexistent function 'set_slot'`.

- [ ] **Step 3: Add the state, the archetype rows and the bearing**

In `game/combat/enemy.gd`:

1. Below `enum Archetype` add, with nothing else in between:

```gdscript
## A surrounder's place in its cycle: walk to the ring, wait on it, dart in,
## fall back. A raider never leaves CLOSE.
enum Phase { CLOSE, HOLD, DART, RECOVER }
```

2. In the constants block (beside `RETARGET_SECONDS`) add:

```gdscript
## The golden angle: consecutive spawns take bearings this far apart, so a batch
## spreads around the player instead of stacking in one lane.
const GOLDEN_ANGLE := 2.399963
## How close counts as standing on the ring, and how far a body may drift off it
## before it walks back.
const ARRIVE_RADIUS := 0.4
```

3. With the other per-archetype tuning vars (after `_cooldown`) add:

```gdscript
var _surrounds := false
var _standoff := 0.0
var _stalk := 0.0
var _retreat_scale := 1.0
var _phase := Phase.CLOSE
var _stalk_left := 0.0
## The bearing this body takes around its target, in radians.
var slot_angle := 0.0
```

4. Add the setter next to `configure`:

```gdscript
## The spawner's ordinal becomes a bearing. The golden angle plus a small jitter
## keeps a batch spread around the circle without a table to keep in sync.
func set_slot(ordinal: int) -> void:
	slot_angle = fposmod(float(ordinal) * GOLDEN_ANGLE + randf_range(-0.12, 0.12), TAU)
```

5. In `configure`, after each archetype's existing lines, add its ring row:

```gdscript
		Archetype.BRAMBLE_HOUND:
			...
			_surrounds = true
			_standoff = 4.5
			_stalk = 0.25
			_retreat_scale = 1.0
		Archetype.BRIAR_GUARD:
			...
			_surrounds = true
			_standoff = 5.0
			_stalk = 0.60
			_retreat_scale = 0.70
```

- [ ] **Step 4: Split the swing out of `_pursue` and add the steering seam**

Replace `_pursue` (lines 193-218) with:

```gdscript
func _pursue(step: float, speed: float, attack_rate: float) -> void:
	var offset := target.global_position - global_position
	offset.y = 0.0
	if _attack_elapsed >= 0.0:
		_advance_swing(offset, step, attack_rate)
		return

	_contact_cooldown = maxf(0.0, _contact_cooldown - step * attack_rate)
	if not offset.is_zero_approx():
		_facing = offset.normalized()
	var desired := steer_velocity(offset, step, speed)
	if desired == Vector3.ZERO and _contact_cooldown == 0.0 and strike_reaches(offset, _facing):
		_attack_elapsed = 0.0
	if desired == Vector3.ZERO or _attack_elapsed >= 0.0:
		velocity = Vector3.ZERO
		return
	velocity = desired
	var start := global_position
	move_and_slide()
	velocity = (global_position - start) / step if step > 0.0 else Vector3.ZERO

## The swing already in flight: advance it, land the hit at the wind-up boundary
## and start the cooldown when the follow-through ends.
func _advance_swing(offset: Vector3, step: float, attack_rate: float) -> void:
	var previous := _attack_elapsed
	_attack_elapsed += step * attack_rate
	if previous < _windup and _attack_elapsed >= _windup:
		if strike_reaches(offset, _facing) and target.has_method("take_damage"):
			target.take_damage(_damage)
	if _attack_elapsed >= _windup + FOLLOW_THROUGH:
		_attack_elapsed = -1.0
		_contact_cooldown = _cooldown
		if _surrounds and not is_boss:
			_phase = Phase.RECOVER

## The velocity this body wants this frame. A body whose target is already in
## reach never walks: the strike wins over the ring. The one exception is backing
## out, which runs only while the swing is on cooldown and so cannot step away
## from a strike the body is allowed to take. Split out of `_pursue` so a test can
## ask without moving the body or owning a tree.
func steer_velocity(offset: Vector3, step: float, speed: float) -> Vector3:
	if offset.is_zero_approx():
		return Vector3.ZERO
	var to_target := offset.normalized()
	if not _surrounds or is_boss:
		if strike_reaches(offset, to_target):
			return Vector3.ZERO
		return to_target * speed
	if _phase == Phase.RECOVER and _contact_cooldown > 0.0:
		return _ring_velocity(offset, step, speed)
	if strike_reaches(offset, to_target):
		return Vector3.ZERO
	return _ring_velocity(offset, step, speed)

## Where this body would stand to be on its ring: its bearing, its standoff,
## measured from whatever target it currently pursues.
func _slot_point() -> Vector3:
	return _place(target) + Vector3(cos(slot_angle), 0.0, sin(slot_angle)) * _standoff

## The four-state cycle. CLOSE walks to the ring, HOLD waits out both the stalk
## time and the strike cooldown, DART closes, RECOVER backs out. Falling back is
## what keeps a surrounder off the pile; it is driven by the same cooldown that
## gates the next strike, so a unit that has just swung is always the one leaving.
func _ring_velocity(offset: Vector3, step: float, speed: float) -> Vector3:
	var to_slot := _slot_point() - _place(self)
	to_slot.y = 0.0
	var to_target := offset.normalized()
	match _phase:
		Phase.HOLD:
			_stalk_left -= step
			if to_slot.length() > ARRIVE_RADIUS * 2.0:
				_phase = Phase.CLOSE
			elif _contact_cooldown == 0.0 and _stalk_left <= 0.0:
				_phase = Phase.DART
			if _phase == Phase.DART:
				return to_target * speed
			if _phase == Phase.CLOSE:
				return to_slot.normalized() * speed
			return Vector3.ZERO
		Phase.DART:
			return to_target * speed
		Phase.RECOVER:
			if to_slot.length() <= ARRIVE_RADIUS or _contact_cooldown == 0.0:
				_phase = Phase.HOLD
				_stalk_left = _stalk
				return Vector3.ZERO
			return to_slot.normalized() * speed * _retreat_scale
		_:
			if to_slot.length() <= ARRIVE_RADIUS:
				_phase = Phase.HOLD
				_stalk_left = _stalk
				return Vector3.ZERO
			return to_slot.normalized() * speed
```

- [ ] **Step 5: Run the suite and watch it pass**

Run the suite command. Expected: `TESTS 683 passed 0 failed`, exit 0, no leak
warnings. If the count differs, trust the printed number — the important part is
`0 failed`.

- [ ] **Step 6: Prove the old behaviour did not move**

The suite covers it, but check by eye that the raider path still reads the same:
`test_hit_geometry.gd` bodies have no target and still stand still;
`test_slice_flow.gd` and `test_combat_wiring.gd` still pass. If any of them now
fail, the seam changed a timing — fix the seam, do not edit those tests.

- [ ] **Step 7: Commit**

```bash
git add game/combat/enemy.gd game/tests/test_enemy_modes.gd
git commit -m "feat: hounds and guards hold a ring and dart instead of piling in"
```

---

### Task 3: The spawner hands every body its bearing

**Files:**
- Modify: `game/combat/spawner.gd:79-102` (the spawn loop)
- Test: `game/tests/test_enemy_modes.gd` (append), `game/tests/test_spawner.gd`
  (append)
- Modify: `CODEX_HANDOFF.md:51-52` (the suite count)

**Interfaces:**
- Consumes: `Enemy.set_slot(ordinal: int) -> void` and `Enemy.slot_angle` from
  Task 2.
- Produces: nothing later tasks use; this is the last task.

- [ ] **Step 1: Write the failing tests**

Append to `game/tests/test_enemy_modes.gd`:

```gdscript
func test_consecutive_bodies_get_far_apart_bearings() -> void:
	var a := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3.ZERO, 0)
	var b := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3.ZERO, 1)
	assert_true(absf(angle_difference(a.slot_angle, b.slot_angle)) > 1.0, "a batch does not share one lane")
```

Append to `game/tests/test_spawner.gd`:

```gdscript
func test_a_spawned_batch_is_handed_spread_bearings() -> void:
	var spawner := Spawner.new()
	spawner.arena_center = Vector3(50.0, 0.0, 0.0)
	spawner.player_relative_radius = 45.0
	spawner.enemy_scene = load("res://combat/enemy.tscn")
	var target := Node3D.new()
	var spawned := spawner.tick(0.25, 10.0, false, 1.0, target)
	assert_true(spawned >= 2, "a batch of at least two")
	var first: Enemy = spawner.get_child(0)
	var second: Enemy = spawner.get_child(1)
	assert_true(absf(angle_difference(first.slot_angle, second.slot_angle)) > 1.0, "the batch is spread around the player")
	for child in spawner.get_children():
		child.free()
	target.free()
	spawner.free()
```

- [ ] **Step 2: Run the suite and watch them fail**

Run the suite command. Expected: two failures — the spawner test reports equal
bearings (`expected true` on the spread assertion) because nothing calls
`set_slot` yet.

- [ ] **Step 3: Hand the ordinal over**

In `game/combat/spawner.gd`, inside the spawn loop, immediately after the
existing `if player_relative_radius > 0.0: enemy.configure(...)` block, add:

```gdscript
		# The ordinal becomes the bearing around whichever player it picks, so a
		# batch spreads around the circle instead of queueing in one lane.
		enemy.set_slot(_spawned)
```

`_spawned` is incremented at the end of the same loop iteration, so every body
in a batch gets a different ordinal.

- [ ] **Step 4: Run the suite and watch it pass**

Run the suite command. Expected: `TESTS 685 passed 0 failed`, exit 0, no leak
warnings. Trust the printed count over the number here.

- [ ] **Step 5: Update the handoff's suite line**

In `CODEX_HANDOFF.md` at line 52, replace the stale
`**`TESTS 636 passed 0 failed`**` with the count the run just printed.

- [ ] **Step 6: Commit**

```bash
git add game/combat/spawner.gd game/tests/test_enemy_modes.gd game/tests/test_spawner.gd CODEX_HANDOFF.md
git commit -m "feat: spread spawned bodies around the player by bearing"
```

---

## Playtest, after the tasks

The suite cannot tell you whether the ring reads well. Run the game and watch a
minute of the meadow with a crowd, checking in this order:

1. Hounds arrive, stop short, and dart in — not walk into the pile.
2. Guards hold a wider ring than hounds, and their charges are slower.
3. Skeletons still walk straight in and never step back.
4. Nothing orbits forever without striking, and nothing stalls on a ring point
   that a body is standing on.

The numbers to turn first are in `configure`: `_standoff` (how far out they
wait), `_stalk` (how long they hesitate) and `_retreat_scale` (how readily they
back off). `0.0` retreat turns a surrounder into a presser.
