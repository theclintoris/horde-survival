# Co-op Vertical Slice Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a two-player, host-authoritative Godot slice that proves the game's feel, frame budget and co-op run loop: one wizard, one ability with all eight element imbues, the card screen, shared XP with paused lockstep levelling, and a clock that reaches 5:00.

**Architecture:** A thin Godot project under `game/` with pure-logic modules (clock, damage model, rarity, card text, XP, build state, session model) unit-tested headlessly, and a small scene layer (player, enemy, spawner, ability, card screen) that binds to them. Networking is one `Transport` interface with an ENet implementation; everything above the handshake is host-authoritative and transport-agnostic.

**Tech Stack:** Godot 4.7.2 stable (`4.7.2.stable.official.ed1daf0bf`), GDScript only. No C#, no addons, no native plugins. Tests are a ~70-line in-repo harness run with `--headless`.

**Spec:** `docs/superpowers/specs/2026-11-16-horde-survival-design.md` (§12 is the slice definition; §7 the build system; §8 pacing; §14 the answered builder questions).

## Global Constraints

- **Engine:** Godot `4.7.2.stable.official.ed1daf0bf`, launched as `D:\GameDev\bin\godot.cmd`. GDScript only; no C#, no native plugins, no third-party addons. (GodotSteam is a release-only exception and is **not** in this plan.)
- **Project root:** `game/` inside the workspace. Every command is run from `D:\Deepseek Workspaces\horde survival`.
- **Assets:** no files from The Spell Brigade. Grey-box primitives, one inverted-hull outline shader, one flat toon material.
- **Names:** element-neutral. `Arcane Bolt`, never `Fireball`; elements arrive only at ability level 10.
- **Run clock:** 900 s total, in *game* time, frozen while the run is paused. The slice stops at **300 s**.
- **Frame budget:** 60 fps at 1080p on an RTX 3060-class GPU. The slice tests 2 players × 60 enemies; the 4-player worst case is 240 bodies and is a manual check, not a test.
- **Co-op:** 2 players, host-authoritative, room codes over ENet, no host migration, no mid-run join. A disconnected player resolves as "picked" so the host never waits.
- **Crit:** total chance clamped to **0.50**; crit damage is a bonus (`0.50` = +50%); `crit_mult = 1 + cc * (1 + cd)`.
- **Rarity ladder:** magnitude **×1 / ×2 / ×3 / ×4 / ×5**; discrete stats **+1 / +1 / +2 / +2 / +3**; ability cards **+1 / +2 / +3 / +4 / +5** levels, clamped to 15.
- **Damage:** `hit = (C + B) × (1 + G) × (1 + S)`, `C = char_dps × cadence`, `char_dps = 5.0 × class_damage / 100`, `B = base_1 × (1 + 0.08 (level − 1))`. Percentages inside a pool add; the pools multiply.
- **Damage-typed cards** carry the ×1.25 card-type bonus: `6 × 1.25 × rarity_multiplier`.
- **Commits:** one per task, conventional commits, `feat:` / `test:` / `chore:`.
- **Fresh checkout (importer step):** `class_name` registration lives in `.godot/global_script_class_cache.cfg`, which is gitignored. On a never-imported project the runner therefore fails with `Could not find base class "TestCase"` and then hangs, because the `SceneTree` never reaches `quit()`. Run `D:\GameDev\bin\godot.cmd --headless --path game --import` **once** after a fresh clone (and in CI) **and once after any task creates a new `class_name` script** before running the tests. This workspace already has the cache, so the plain test command works here.
- **Boot check is red until Task 20:** `run/main_scene` points at `res://scenes/arena.tscn`, and both that scene and `tests/boot_check.gd` are created in Task 20. Until then the project has no bootable arena; that is expected, not a regression.
- **A `SCRIPT ERROR` is a failed run.** GDScript has no exceptions: a runtime error inside a test aborts that body and returns to the runner normally, and a parse error can leave the process hanging. The harness guards both (a file that cannot load is a failure, and a test that executed zero assertions is a failure), but the printed summary is only trustworthy when the output contains **no** `SCRIPT ERROR` or `Parse Error` line. If one appears, the task is red no matter what the counts say — fix the error before reporting.

## Review Focus

The five things most likely to break that no happy-path test naturally covers. Each has a named test in the task that owns the code.

1. **A paused game that keeps thinking.** Pausing must freeze the clock, spawner, cooldowns and movement, and a 2-second hitch must not teleport the clock forward on resume. → `test_long_frame_is_clamped`, `test_time_frozen_while_paused` (Task 2); spawner pause check (Task 12).
2. **A level-up nobody can finish.** A client that disconnects, stalls, or picks twice must never leave the host waiting, and two simultaneous picks must resume exactly once. → `test_disconnect_resolves_the_pause` (Task 15), `test_resolution_happens_exactly_once` (Task 17).
3. **Room codes that connect to the wrong thing.** Codes are typed by humans: lowercase, spaces, hyphens, lookalikes (O/0, I/1/L), wrong length. A bad code fails with a message and never crashes. → `test_bad_inputs_fail_cleanly`, `test_lookalikes_are_mapped` (Task 3).
4. **Frame-rate dependence.** Movement, cadence and spawn rates use `delta`, and a long frame is clamped (0.10 s) rather than firing ten casts. → `test_long_frame_fires_once_not_ten_times` (Task 9), `test_burst_is_bounded_per_frame` (Task 12).
5. **The number changing under the player.** The delta printed on a card must equal what `BuildState` applies, at the current totals. → `test_detail_prints_before_and_after` (Task 6), `test_damage_card_moves_the_total_by_the_printed_value` (Task 14).

---

## File Structure

```
game/
  project.godot
  .gitignore
  README.md                     # how to run the game and the tests
  core/run_clock.gd             # in-game time, pause, TTK target
  cards/
    rarity.gd                   # weights, roll, magnitude and discrete ladders
    card_text.gd                # FACE and DETAIL strings — the legibility laws
    auto_pick.gd                # safe random pick (never a replacement)
    card_deck.gd                # builds the three offers at a level-up
  combat/
    damage_model.gd             # formula v3, crit clamp
    hp_ramp.gd                  # authored enemy HP curve
    projectile.gd/.tscn
    enemy.gd/.tscn
    spawner.gd
  ability/
    element_table.gd            # element × event_kind rules, offered-element derivation
    imbue_effects.gd            # turns a rule into statuses and damage multipliers
    ability_def.gd              # Resource: id, name, base_1, cadence, emitter, event_kinds
    ability.gd                  # cooldown, auto-target, cast
    arcane_bolt.tres
    data/elements.json
  progress/
    xp_pool.gd                  # shared XP, pending levels
    build_state.gd              # applies a picked card to stats / ability / imbue
  net/
    room_code.gd                # encode/decode IPv4:port → 10-char Crockford code
    transport.gd                # interface
    enet_transport.gd           # implementation
    snapshot.gd                 # world state encode/decode
    session_model.gd            # roster + paused pick collection
    run_host.gd                 # host tick loop, paused level-up resolution
  ui/
    card_screen_model.gd        # timer, picks, auto-pick resolution
    card_screen.tscn/.gd
    card_view.tscn/.gd
    hud.tscn/.gd
  player/
    wizard.tscn/.gd
    camera_rig.gd/.tscn
  shaders/
    outline.gdshader
    toon.gdshader
  scenes/
    arena.tscn
    main.gd                     # wiring: clock, spawner, xp, level-up, slice end
    combat_wiring.gd            # resolve_hit: multiplier, statuses, chains, execute
  tests/
    test_case.gd
    run_all.gd
    smoke_host.gd
    smoke_client.gd
    boot_check.gd               # headless arena boot probe
    test_*.gd                   # one file per module, listed per task
```

Each file has one responsibility. Pure logic never imports a scene; scenes call into modules. That split is what lets the suite run with no renderer and the network logic be tested without sockets.

---

### Task 1: Project scaffold and the test harness

**Files:**
- Create: `game/project.godot`, `game/.gitignore`, `game/README.md`
- Create: `game/tests/test_case.gd`, `game/tests/run_all.gd`, `game/tests/test_harness.gd`
- Create: `.git` at the workspace root (not yet a repo)

**Interfaces:**
- Produces: `TestCase` with `failures: Array[String]`, `assert_eq(actual, expected, msg := "")`, `assert_true(condition, msg := "")`, `assert_almost_eq(actual, expected, eps := 0.001, msg := "")`.
- Produces: a runner that discovers `res://tests/test_*.gd`, instantiates each, awaits every `test_*` method, prints `TESTS <n> passed <m> failed`, and exits non-zero when any assertion failed.

- [ ] **Step 1: Create the project and a deliberately failing test**

`game/project.godot`:

```ini
config_version=5

[application]
config/name="Horde Survival Slice"
run/main_scene="res://scenes/arena.tscn"
config/features=PackedStringArray("4.7", "Forward Plus")

[display]
window/size/viewport_width=1920
window/size/viewport_height=1080
window/stretch/mode="canvas_items"

[physics]
common/physics_ticks_per_second=60
```

`game/tests/test_case.gd`:

```gdscript
extends RefCounted
class_name TestCase

var failures: Array[String] = []
var assert_count := 0

func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> void:
	assert_count += 1
	if actual != expected:
		failures.append("%s expected %s got %s" % [msg, str(expected), str(actual)])

func assert_true(condition: bool, msg: String = "") -> void:
	assert_count += 1
	if not condition:
		failures.append("%s expected true" % msg)

func assert_almost_eq(actual: float, expected: float, eps: float = 0.001, msg: String = "") -> void:
	assert_count += 1
	if absf(actual - expected) > eps:
		failures.append("%s expected %.4f got %.4f" % [msg, expected, actual])
```

`game/tests/test_harness.gd`:

```gdscript
extends TestCase

func test_assertions_record_failures() -> void:
	assert_eq(2 + 2, 5, "deliberate failure")
```

`game/tests/run_all.gd`:

```gdscript
extends SceneTree

var passed := 0
var failed := 0
var report: Array[String] = []

func _initialize() -> void:
	_run_all()

func _run_all() -> void:
	var files := DirAccess.get_files_at("res://tests")
	files.sort()
	for file in files:
		if not file.begins_with("test_") or not file.ends_with(".gd") or file == "test_case.gd":
			continue
		var script: Script = load("res://tests/" + file)
		# A parse error or a missing base class makes load() return null or an
		# uninstantiable script. Without this guard script.new() errors and
		# quit() is never reached, so the headless process hangs instead of
		# reporting a failure.
		if script == null or not script.can_instantiate():
			failed += 1
			report.append("%s failed to load" % file)
			continue
		var instance: Object = script.new()
		for method in instance.get_method_list():
			var name: String = method["name"]
			if not name.begins_with("test_"):
				continue
			await instance.call(name)
			# A runtime error aborts the test body but returns here normally
			# with an empty failure list. A test that executed no assertion
			# therefore proves nothing and must not count as passed.
			if instance.failures.is_empty() and instance.assert_count == 0:
				failed += 1
				report.append("%s::%s ran no assertions" % [file, name])
			elif instance.failures.is_empty():
				passed += 1
			else:
				failed += 1
				for failure in instance.failures:
					report.append("%s::%s %s" % [file, name, failure])
			instance.failures.clear()
			instance.assert_count = 0
	for line in report:
		printerr("FAIL ", line)
	print("TESTS %d passed %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
```

- [ ] **Step 2: Run it and watch it fail**

Run: `D:\GameDev\bin\godot.cmd --headless --path "D:\Deepseek Workspaces\horde survival\game" --script res://tests/run_all.gd`
Expected: `TESTS 0 passed 1 failed` and a line containing `deliberate failure`.

- [ ] **Step 3: Delete the deliberate failure**

Delete `game/tests/test_harness.gd`. The failing run is the proof; every later task brings real tests.

- [ ] **Step 4: Verify the harness passes empty**

Run the same command. Expected: `TESTS 0 passed 0 failed`, exit code 0.

**Review follow-up (already applied in `game/`):** the harness also fails a test file that cannot load (`failed to load`) and a test that executed zero assertions (`ran no assertions`), and every assertion increments `assert_count`. Verified against three cases: a file with a parse error → `TESTS 0 passed 1 failed`, exit 1, no hang; a test that errors on a nonexistent method before asserting → `ran no assertions`, exit 1; a real assertion → `TESTS 1 passed 0 failed`, exit 0. The counts this plan pins are unchanged.

- [ ] **Step 5: Init the repo and commit**

```bash
cd "D:/Deepseek Workspaces/horde survival"
git init
printf '%s\n' '.godot/' '*.import' 'export_presets.cfg' > game/.gitignore
git add -A
git commit -m "chore: scaffold Godot slice project and headless test harness"
```

`README.md` records the exact Godot binary, the test command, and `--headless --quit-after 120` as the boot check.

---

### Task 2: The run clock

**Files:**
- Create: `game/core/run_clock.gd`
- Test: `game/tests/test_run_clock.gd`

**Interfaces:**
- Produces: `RunClock` (RefCounted): `const RUN_LENGTH := 900.0`, `const SLICE_END := 300.0`, `var time`, `var paused`, `func advance(delta: float) -> void`, `func pause() -> void`, `func resume() -> void`, `func target_ttk() -> float`.

- [ ] **Step 1: Write the failing tests**

```gdscript
extends TestCase

func test_time_advances_when_running() -> void:
	var clock := RunClock.new()
	clock.advance(0.05)
	clock.advance(0.05)
	assert_almost_eq(clock.time, 0.10, 0.001, "time")

func test_time_frozen_while_paused() -> void:
	var clock := RunClock.new()
	clock.advance(0.10)
	clock.advance(0.10)
	clock.pause()
	clock.advance(0.10)
	clock.advance(5.0)
	assert_almost_eq(clock.time, 0.20, 0.001, "paused time")
	clock.resume()
	clock.advance(0.10)
	assert_almost_eq(clock.time, 0.30, 0.001, "resumed time")

func test_long_frame_is_clamped() -> void:
	var clock := RunClock.new()
	clock.advance(2.0)
	assert_almost_eq(clock.time, 0.10, 0.001, "clamped frame")

func test_time_never_passes_run_length() -> void:
	var clock := RunClock.new()
	for i in 9001:
		clock.advance(0.1)
	assert_almost_eq(clock.time, RunClock.RUN_LENGTH, 0.001, "run cap")

func test_target_ttk_drifts_down() -> void:
	var clock := RunClock.new()
	assert_almost_eq(clock.target_ttk(), 1.80, 0.001, "t=0")
	clock.time = 300.0
	assert_almost_eq(clock.target_ttk(), 1.50, 0.001, "t=5min")
	clock.time = 900.0
	assert_almost_eq(clock.target_ttk(), 0.90, 0.001, "t=15min")
```

- [ ] **Step 2: Run and confirm failure**

Run: `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd`
Expected: FAIL — `RunClock` is not defined.

- [ ] **Step 3: Implement `game/core/run_clock.gd`**

```gdscript
extends RefCounted
class_name RunClock

const RUN_LENGTH := 900.0
const SLICE_END := 300.0
const MAX_STEP := 0.10

var time := 0.0
var paused := false

func advance(delta: float) -> void:
	if paused:
		return
	time = minf(time + minf(delta, MAX_STEP), RUN_LENGTH)

func pause() -> void:
	paused = true

func resume() -> void:
	paused = false

func target_ttk() -> float:
	return 1.80 - 0.90 * (time / RUN_LENGTH)
```

The clamp is per frame, not on the total: a single 2 s freeze advances the clock by 0.10 s, while 9001 frames of 0.1 s would reach 900.1 s without the cap and stop at exactly 900 s with it. Every test above therefore advances in steps no larger than `MAX_STEP` — a test that calls `advance(1.5)` and expects `+1.5` is testing a clock with no clamp. The pause test also covers `resume()`, so a regression that leaves `paused` stuck true cannot pass.

**Class-name registration.** A newly created `class_name` script is not visible to the runner until the project's gitignored `.godot` cache sees it. After creating `run_clock.gd`, run `D:\GameDev\bin\godot.cmd --headless --path game --import` once before the GREEN run; without it the runner reports `Identifier "RunClock" not declared`. That is the same importer step the global constraints require, not a code defect.

- [ ] **Step 4: Run and confirm pass**

Run the same command. Expected: `TESTS 5 passed 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/core/run_clock.gd game/tests/test_run_clock.gd
git commit -m "feat: add pause-safe run clock with drifting TTK target"
```

---

### Task 3: Room codes

**Files:**
- Create: `game/net/room_code.gd`
- Test: `game/tests/test_room_code.gd`

**Interfaces:**
- Produces: `RoomCode.encode(ip: String, port: int) -> String`, `RoomCode.decode(code: String) -> Dictionary` → `{"ok": bool, "ip": String, "port": int, "error": String}`.

**Decision:** a code is an IPv4 address plus a port — 48 bits — written in Crockford base32 in two groups of five (`ABCDE-12345`). No relay, so the code *is* the address (spec §11). Crockford drops I, L, O and U, and decoding maps `O→0`, `I/L→1`: exactly the mistakes people make reading a code aloud.

- [ ] **Step 1: Write the failing tests**

```gdscript
extends TestCase

func test_roundtrip() -> void:
	var code := RoomCode.encode("192.168.1.24", 8910)
	var result := RoomCode.decode(code)
	assert_true(result["ok"], "decode ok")
	assert_eq(result["ip"], "192.168.1.24", "ip")
	assert_eq(result["port"], 8910, "port")

func test_code_shape() -> void:
	var code := RoomCode.encode("10.0.0.5", 7777)
	assert_eq(code.length(), 11, "length with hyphen")
	assert_eq(code[5], "-", "grouping")

func test_case_and_spacing_are_forgiven() -> void:
	var code := RoomCode.encode("127.0.0.1", 9000)
	var messy := "  " + code.to_lower().replace("-", " ") + " "
	assert_true(RoomCode.decode(messy)["ok"], "messy code accepted")

func test_lookalikes_are_mapped() -> void:
	var canonical := RoomCode.decode("01234-56781")
	assert_true(canonical["ok"], "canonical decodes")
	assert_eq(RoomCode.decode("O1234-56781"), canonical, "O reads as zero")
	assert_eq(RoomCode.decode("01234-5678I"), canonical, "I reads as one")
	assert_eq(RoomCode.decode("01234-5678L"), canonical, "L reads as one")

func test_bad_inputs_fail_cleanly() -> void:
	for bad in ["", "ABC", "ABCDE-1234", "ABCDE-12345X", "!!!!!-12345", "00000-00000", "ZZZZZ-ZZZZZ"]:
		var result := RoomCode.decode(bad)
		assert_eq(result["ok"], false, "rejected " + bad)
		assert_true(result["error"] != "", "error text for " + bad)

func test_out_of_range_port_is_refused_at_encode() -> void:
	assert_eq(RoomCode.encode("127.0.0.1", 70000), "", "port too large")
	assert_eq(RoomCode.encode("999.0.0.1", 9000), "", "bad octet")
	assert_eq(RoomCode.encode("192.168.1.x", 9000), "", "non-numeric octet")
	assert_eq(RoomCode.encode("192.168..1", 9000), "", "empty octet")
```

- [ ] **Step 2: Run and confirm failure**

Expected: FAIL — `RoomCode` is not defined.

- [ ] **Step 3: Implement `game/net/room_code.gd`**

```gdscript
extends RefCounted
class_name RoomCode

const ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

static func encode(ip: String, port: int) -> String:
	if port < 1 or port > 65535:
		return ""
	var octets := ip.split(".")
	if octets.size() != 4:
		return ""
	var value := 0
	for octet in octets:
		if octet == "" or not octet.is_valid_int():
			return ""
		var number := int(octet)
		if number < 0 or number > 255:
			return ""
		value = (value << 8) | number
	value = (value << 16) | port
	var chars := ""
	for i in 10:
		chars = ALPHABET[value & 31] + chars
		value >>= 5
	return chars.substr(0, 5) + "-" + chars.substr(5, 5)

static func decode(code: String) -> Dictionary:
	var cleaned := code.strip_edges().to_upper().replace(" ", "").replace("-", "")
	cleaned = cleaned.replace("O", "0").replace("I", "1").replace("L", "1")
	if cleaned.length() != 10:
		return {"ok": false, "ip": "", "port": 0, "error": "Code must be 10 characters."}
	var value := 0
	for i in 10:
		var index := ALPHABET.find(cleaned[i])
		if index < 0:
			return {"ok": false, "ip": "", "port": 0, "error": "Code contains an invalid character."}
		value = (value << 5) | index
	if value >= (1 << 48):
		return {"ok": false, "ip": "", "port": 0, "error": "Code is out of range."}
	var port := value & 0xFFFF
	value >>= 16
	if port == 0:
		return {"ok": false, "ip": "", "port": 0, "error": "Code has no port."}
	var ip := "%d.%d.%d.%d" % [(value >> 24) & 255, (value >> 16) & 255, (value >> 8) & 255, value & 255]
	return {"ok": true, "ip": ip, "port": port, "error": ""}
```

- [ ] **Step 4: Run and confirm pass**

Expected: `TESTS 11 passed 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/net/room_code.gd game/tests/test_room_code.gd
git commit -m "feat: add human-readable room codes for host and join"
```

---

### Task 4: The element table

**Files:**
- Create: `game/ability/data/elements.json`, `game/ability/element_table.gd`
- Test: `game/tests/test_element_table.gd`

**Interfaces:**
- Produces: `ElementTable.load_default() -> ElementTable`, `func offered_elements(event_kinds: Array) -> Array[String]`, `func effect(element: String, event_kind: String) -> Dictionary`.

The schema is `element → {event_kind: effect}` over `hit`, `heal`, `summon`, `aura_tick`, `barrier_break` — 40 possible slots of which 18 are populated in the slice, and an ability's imbue offer is *derived* from the events it produces (spec §14 Q1). A heal-only ability never offers Fire.

- [ ] **Step 1: Write the failing tests**

```gdscript
extends TestCase

func test_damage_ability_offers_all_eight() -> void:
	var table := ElementTable.load_default()
	assert_eq(table.offered_elements(["hit"]).size(), 8, "all elements for hit")

func test_heal_offers_exactly_water_light_death() -> void:
	var table := ElementTable.load_default()
	var expected: Array[String] = ["Death", "Light", "Water"]
	assert_eq(table.offered_elements(["heal"]), expected, "heal elements")

func test_summon_offers_exactly_four() -> void:
	var table := ElementTable.load_default()
	var expected: Array[String] = ["Death", "Fire", "Ice", "Poison"]
	assert_eq(table.offered_elements(["summon"]), expected, "summon elements")

func test_effect_lookup_is_exact() -> void:
	var table := ElementTable.load_default()
	assert_eq(table.effect("Fire", "hit")["status"], "burn", "fire burn")
	assert_eq(table.effect("Fire", "heal"), {}, "no fire heal rule")
	var copy := table.effect("Fire", "hit")
	copy["status"] = "mutated"
	assert_eq(table.effect("Fire", "hit")["status"], "burn", "effect hands back a copy")

func test_unknown_element_is_empty() -> void:
	assert_eq(ElementTable.load_default().effect("Nope", "hit"), {}, "unknown element")
```

- [ ] **Step 2: Run and confirm failure**

Expected: FAIL — `ElementTable` is not defined.

- [ ] **Step 3: Write the data and the loader**

`game/ability/data/elements.json`:

```json
{
  "Fire":     {"hit": {"status": "burn", "duration": 3.0, "damage": 4.0, "spreads": true}, "summon": {"status": "burn", "duration": 3.0, "damage": 2.0}},
  "Water":    {"hit": {"status": "soaked", "duration": 4.0}, "heal": {"amount": 8.0, "over_time": true}, "barrier_break": {"heal": 0.2}},
  "Lightning":{"hit": {"chains": 2, "damage": 0.6}},
  "Poison":   {"hit": {"status": "poison", "duration": 8.0, "damage": 2.0, "stacks": 5}, "summon": {"status": "poison", "duration": 6.0, "damage": 1.0, "stacks": 3}},
  "Acid":     {"hit": {"status": "corroded", "armour_reduction": 5, "duration": 6.0}},
  "Ice":      {"hit": {"status": "chilled", "move_slow": 0.35, "attack_slow": 0.25, "duration": 3.0}, "summon": {"status": "chilled", "move_slow": 0.20, "duration": 2.0}},
  "Light":    {"hit": {"bonus_vs_family": {"undead": 1.5}}, "heal": {"amount": 12.0, "burst": true}, "aura_tick": {"heal": 2.0}},
  "Death":    {"hit": {"execute_threshold": 0.10, "drain": 0.05}, "heal": {"targets": "undead"}, "summon": {"tag": "undead"}, "aura_tick": {"drain": 0.02}}
}
```

`game/ability/element_table.gd`:

```gdscript
extends RefCounted
class_name ElementTable

const EVENT_KINDS := ["hit", "heal", "summon", "aura_tick", "barrier_break"]

var rules: Dictionary = {}

static func load_default() -> ElementTable:
	return load_from("res://ability/data/elements.json")

static func load_from(path: String) -> ElementTable:
	var table := ElementTable.new()
	var file := FileAccess.open(path, FileAccess.READ)
	table.rules = JSON.parse_string(file.get_as_text())
	return table

# `Array`, not `Array[String]`: a caller holding an untyped array would otherwise
# abort at runtime with "does not have the same element type as the expected typed array argument".
func offered_elements(event_kinds: Array) -> Array[String]:
	var offered: Array[String] = []
	for element in rules:
		for kind in event_kinds:
			if rules[element].has(kind):
				offered.append(element)
				break
	offered.sort()
	return offered

func effect(element: String, event_kind: String) -> Dictionary:
	if not rules.has(element):
		return {}
	var per_element: Dictionary = rules[element]
	if not per_element.has(event_kind):
		return {}
	var rule: Dictionary = per_element[event_kind]
	return rule.duplicate(true)
```

- [ ] **Step 4: Run and confirm pass**

Expected: `TESTS 16 passed 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/ability/data/elements.json game/ability/element_table.gd game/tests/test_element_table.gd
git commit -m "feat: add event-derived element table for imbue offers"
```

---

### Task 5: The damage model

**Files:**
- Create: `game/combat/damage_model.gd`
- Test: `game/tests/test_damage_model.gd`

**Interfaces:**
- Produces static functions on `DamageModel`: `char_dps(class_damage: float) -> float`, `ability_base(base_1: float, level: int, kill_stacks := 0, stack_rate := 0.0) -> float`, `hit(char_dps_value: float, cadence: float, base: float, g: float, s: float) -> float`, `crit_multiplier(crit_chance: float, crit_damage: float) -> float`, `expected_hit(char_dps_value, cadence, base, g, s, crit_chance, crit_damage) -> float`.

Values pinned from the spec and the workbook's verified calculator: wizard class damage 105 → 5.25; Arcane Bolt `base_1` 18 at level 10 → 30.96; `hit(5.25, 1.20, 30.96, 0.825, 0.45)` → 98.599; crit 1.42 at cc 0.30 / cd 0.40 → expected 140.011.

- [ ] **Step 1: Write the failing tests**

```gdscript
extends TestCase

func test_char_dps_from_class_damage() -> void:
	assert_almost_eq(DamageModel.char_dps(105.0), 5.25, 0.001, "wizard")
	assert_almost_eq(DamageModel.char_dps(80.0), 4.00, 0.001, "cleric")

func test_ability_base_grows_8_percent_per_level() -> void:
	assert_almost_eq(DamageModel.ability_base(18.0, 1), 18.0, 0.001, "L1")
	assert_almost_eq(DamageModel.ability_base(18.0, 10), 30.96, 0.001, "L10")
	assert_almost_eq(DamageModel.ability_base(18.0, 15), 38.16, 0.001, "L15")

func test_kill_stacks_add_to_base() -> void:
	assert_almost_eq(DamageModel.ability_base(18.0, 10, 100, 0.005), 39.96, 0.001, "100 stacks")

func test_hit_multiplies_the_two_pools() -> void:
	var base := DamageModel.ability_base(18.0, 10)
	assert_almost_eq(DamageModel.hit(5.25, 1.20, base, 0.825, 0.45), 98.599, 0.01, "hit")

func test_crit_multiplier_is_capped() -> void:
	assert_almost_eq(DamageModel.crit_multiplier(0.05, 0.50), 1.075, 0.001, "base")
	assert_almost_eq(DamageModel.crit_multiplier(0.30, 0.40), 1.42, 0.001, "built")
	assert_almost_eq(DamageModel.crit_multiplier(0.80, 1.40), 2.20, 0.001, "clamped to 0.50")
	assert_almost_eq(DamageModel.crit_multiplier(0.80, 0.0), 1.50, 0.001, "the cap is on the chance")

func test_expected_hit_applies_crit_once() -> void:
	var base := DamageModel.ability_base(18.0, 10)
	var expected := DamageModel.expected_hit(5.25, 1.20, base, 0.825, 0.45, 0.30, 0.40)
	assert_almost_eq(expected, 140.011, 0.05, "expected hit")
```

- [ ] **Step 2: Run and confirm failure**

Expected: FAIL — `DamageModel` is not defined.

- [ ] **Step 3: Implement `game/combat/damage_model.gd`**

```gdscript
extends RefCounted
class_name DamageModel

const CRIT_CAP := 0.50

static func char_dps(class_damage: float) -> float:
	return 5.0 * class_damage / 100.0

static func ability_base(base_1: float, level: int, kill_stacks: int = 0, stack_rate: float = 0.0) -> float:
	return base_1 * (1.0 + 0.08 * float(level - 1) + stack_rate * float(kill_stacks))

static func hit(char_dps_value: float, cadence: float, base: float, g: float, s: float) -> float:
	return (char_dps_value * cadence + base) * (1.0 + g) * (1.0 + s)

static func crit_multiplier(crit_chance: float, crit_damage: float) -> float:
	var chance: float = clampf(crit_chance, 0.0, CRIT_CAP)
	return 1.0 + chance * (1.0 + crit_damage)

static func expected_hit(char_dps_value: float, cadence: float, base: float, g: float, s: float, crit_chance: float, crit_damage: float) -> float:
	return hit(char_dps_value, cadence, base, g, s) * crit_multiplier(crit_chance, crit_damage)
```

- [ ] **Step 4: Run and confirm pass**

Expected: `TESTS 22 passed 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/combat/damage_model.gd game/tests/test_damage_model.gd
git commit -m "feat: add multiplicative damage model with capped crit"
```

---

### Task 6: Rarity, magnitudes, and card text

**Files:**
- Create: `game/cards/rarity.gd`, `game/cards/card_text.gd`, `game/cards/card_deck.gd`
- Test: `game/tests/test_rarity.gd`, `game/tests/test_card_text.gd`

**Interfaces:**
- Produces: `Rarity.weights(luck: int) -> Array[float]`, `Rarity.roll(rng, luck) -> int`, `Rarity.magnitude(rarity) -> float`, `Rarity.discrete(rarity) -> int`, `Rarity.ability_levels(rarity) -> int`, `Rarity.value_for(card: Dictionary) -> float`.
- Produces: `CardText.face(card) -> String`, `CardText.detail(card, context) -> String`, `CardText.fmt(value) -> String`.
- Produces: `CardDeck.offers(state: Dictionary, rng: RandomNumberGenerator) -> Array[Dictionary]`.

Card schema used everywhere:

```gdscript
{
	"id": "stat_Damage",        # unique within one screen
	"kind": "stat",             # "stat" | "ability" | "imbue"
	"stat": "Damage",           # stat kind only
	"ability_id": "arcane_bolt",# ability kind only
	"element": "Fire",          # imbue kind only
	"rarity": 2,                # 0..4
	"base": 6.0,                # un-bonused percent for damage-typed stats
	"damage_typed": true,       # applies the x1.25 bonus
	"scope": "self"             # "self" | "party"
}
```

- [ ] **Step 1: Write the failing rarity tests**

```gdscript
extends TestCase

func test_zero_luck_matches_base_weights() -> void:
	var weights := Rarity.weights(0)
	assert_almost_eq(weights[0], 0.60, 0.001, "common")
	assert_almost_eq(weights[4], 0.01, 0.001, "mythic")

func test_ten_luck_matches_the_spec_table() -> void:
	var weights := Rarity.weights(10)
	assert_almost_eq(weights[0], 0.4570, 0.001, "common")
	assert_almost_eq(weights[2], 0.1523, 0.001, "rare")
	assert_almost_eq(weights[4], 0.0259, 0.001, "mythic")

func test_weights_always_sum_to_one() -> void:
	for luck in [0, 5, 10, 20, 30]:
		var total := 0.0
		for weight in Rarity.weights(luck):
			total += weight
		assert_almost_eq(total, 1.0, 0.0001, "sum at luck " + str(luck))

func test_magnitude_ladder_is_linear() -> void:
	assert_eq(Rarity.magnitude(0), 1.0, "common")
	assert_eq(Rarity.magnitude(2), 3.0, "rare")
	assert_eq(Rarity.magnitude(4), 5.0, "mythic")

func test_discrete_and_level_ladders() -> void:
	assert_eq(Rarity.discrete(0), 1, "C reroll")
	assert_eq(Rarity.discrete(2), 2, "R reroll")
	assert_eq(Rarity.discrete(4), 3, "M reroll")
	assert_eq(Rarity.ability_levels(0), 1, "C levels")
	assert_eq(Rarity.ability_levels(4), 5, "M levels")

func test_damage_typed_value_carries_the_125_bonus() -> void:
	var card := {"kind": "stat", "stat": "Damage", "rarity": 2, "base": 6.0, "damage_typed": true}
	assert_almost_eq(Rarity.value_for(card), 22.5, 0.001, "rare damage")

func test_damage_typed_bonus_is_not_compounded_per_rarity() -> void:
	var card := {"kind": "stat", "stat": "Damage", "rarity": 4, "base": 6.0, "damage_typed": true}
	assert_almost_eq(Rarity.value_for(card), 37.5, 0.001, "mythic damage")

func test_roll_is_deterministic_for_a_seeded_rng() -> void:
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 1234
	b.seed = 1234
	for i in 20:
		assert_eq(Rarity.roll(a, 0), Rarity.roll(b, 0), "same seed")
```

- [ ] **Step 2: Write the failing card-text tests**

```gdscript
extends TestCase

func test_face_uses_the_coarse_unit() -> void:
	var card := {"kind": "stat", "stat": "Damage", "rarity": 2, "base": 6.0, "damage_typed": true}
	assert_eq(CardText.face(card), "Damage +22.5%")

func test_face_for_ability_uses_levels() -> void:
	assert_eq(CardText.face({"kind": "ability", "ability_id": "arcane_bolt", "rarity": 2}), "Arcane Bolt +3 levels")

func test_face_for_imbue_names_the_element() -> void:
	assert_eq(CardText.face({"kind": "imbue", "element": "Fire"}), "Imbue: Fire")

func test_discrete_stat_face_is_whole_points() -> void:
	var card := {"kind": "stat", "stat": "Reroll", "rarity": 4, "base": 1.0, "damage_typed": false}
	assert_eq(CardText.face(card), "Reroll +3")

func test_detail_prints_before_and_after() -> void:
	var card := {"kind": "stat", "stat": "Damage", "rarity": 2, "base": 6.0, "damage_typed": true, "scope": "self"}
	assert_eq(CardText.detail(card, {"stat_total": 118.0}), "Damage +22.5% · 118% → 140.5% · applies to you")

func test_detail_marks_party_scope() -> void:
	var card := {"kind": "stat", "stat": "Exp Gain", "rarity": 1, "base": 5.0, "damage_typed": false, "scope": "party"}
	assert_eq(CardText.detail(card, {"stat_total": 0.0}), "Exp Gain +10% · 0% → 10% · party-wide")

func test_fmt_strips_trailing_zeroes() -> void:
	assert_eq(CardText.fmt(22.0), "22")
	assert_eq(CardText.fmt(22.5), "22.5")
	assert_eq(CardText.fmt(0.0), "0")
```

- [ ] **Step 3: Run and confirm failure**

Expected: FAIL — `Rarity` / `CardText` not defined.

- [ ] **Step 4: Implement `game/cards/rarity.gd`**

```gdscript
extends RefCounted
class_name Rarity

const BASE_WEIGHTS := [60.0, 25.0, 10.0, 4.0, 1.0]
const LUCK_K := [0.0, 0.05, 0.10, 0.16, 0.24]
const MAGNITUDE := [1.0, 2.0, 3.0, 4.0, 5.0]
const DISCRETE := [1, 1, 2, 2, 3]
const LEVELS := [1, 2, 3, 4, 5]
const DAMAGE_CARD_BONUS := 1.25
const DISCRETE_STATS := ["Reroll", "Banish", "Lock", "Revive Charges", "Luck"]

static func weights(luck: int) -> Array[float]:
	var raw: Array[float] = []
	var total := 0.0
	for i in 5:
		var weight: float = BASE_WEIGHTS[i] * (1.0 + float(luck) * LUCK_K[i])
		raw.append(weight)
		total += weight
	for i in 5:
		raw[i] = raw[i] / total
	return raw

static func roll(rng: RandomNumberGenerator, luck: int) -> int:
	var unit := rng.randf()
	var cumulative := 0.0
	var table := weights(luck)
	for i in 5:
		cumulative += table[i]
		if unit < cumulative:
			return i
	return 4

static func magnitude(rarity: int) -> float:
	return MAGNITUDE[clampi(rarity, 0, 4)]

static func discrete(rarity: int) -> int:
	return DISCRETE[clampi(rarity, 0, 4)]

static func ability_levels(rarity: int) -> int:
	return LEVELS[clampi(rarity, 0, 4)]

static func value_for(card: Dictionary) -> float:
	var rolled: int = card.get("rarity", 0)
	if card.get("kind") == "ability":
		return float(ability_levels(rolled))
	if card.get("stat", "") in DISCRETE_STATS:
		return float(discrete(rolled))
	var base: float = card.get("base", 0.0)
	var value := base * magnitude(rolled)
	if card.get("damage_typed", false):
		value *= DAMAGE_CARD_BONUS
	return value
```

- [ ] **Step 5: Implement `game/cards/card_text.gd`**

```gdscript
extends RefCounted
class_name CardText

static func fmt(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return String.num(value, 1)

static func face(card: Dictionary) -> String:
	match card.get("kind", "stat"):
		"ability":
			return "%s +%d levels" % [_ability_name(card), Rarity.ability_levels(card.get("rarity", 0))]
		"imbue":
			return "Imbue: " + str(card.get("element", ""))
		_:
			var amount := Rarity.value_for(card)
			if card.get("stat", "") in Rarity.DISCRETE_STATS:
				return "%s +%d" % [card.get("stat", ""), int(amount)]
			return "%s +%s%%" % [card.get("stat", ""), fmt(amount)]

static func detail(card: Dictionary, context: Dictionary) -> String:
	var scope := "party-wide" if card.get("scope", "self") == "party" else "applies to you"
	if card.get("kind") != "stat":
		return "%s · %s" % [face(card), scope]
	var before: float = context.get("stat_total", 0.0)
	if context.has("totals"):
		before = context["totals"].get(card.get("stat", ""), before)
	var after := before + Rarity.value_for(card)
	return "%s · %s%% → %s%% · %s" % [face(card), fmt(before), fmt(after), scope]

static func _ability_name(card: Dictionary) -> String:
	return {"arcane_bolt": "Arcane Bolt"}.get(card.get("ability_id"), str(card.get("ability_id", "Ability")))
```

- [ ] **Step 6: Implement `game/cards/card_deck.gd`**

```gdscript
extends RefCounted
class_name CardDeck

const STAT_POOL := ["Damage", "Cast Speed", "Critical Damage", "Critical Chance", "Max HP", "Move Speed"]
const STAT_BASE := {"Damage": 6.0, "Cast Speed": 5.0, "Critical Damage": 12.0, "Critical Chance": 1.0, "Max HP": 6.0, "Move Speed": 2.5}
const DAMAGE_TYPED := ["Damage", "Critical Damage", "Critical Chance"]

static func offers(state: Dictionary, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var offers: Array[Dictionary] = []
	var used_ids: Array[String] = []
	var luck: int = state.get("luck", 0)
	var level: int = state.get("ability_level", 1)
	if level < 15:
		var ability_card := _roll({"id": "ability_arcane_bolt", "kind": "ability", "ability_id": "arcane_bolt", "replaces": "arcane_bolt", "new_level": level + 1}, luck, rng)
		offers.append(ability_card)
		used_ids.append(ability_card["id"])
	if level >= 10 and str(state.get("imbue", "")) == "":
		var imbue_card := _roll({"id": "imbue_fire", "kind": "imbue", "element": "Fire"}, luck, rng)
		offers.append(imbue_card)
		used_ids.append(imbue_card["id"])
	while offers.size() < 3:
		var stat: String = STAT_POOL[rng.randi_range(0, STAT_POOL.size() - 1)]
		var id := "stat_" + stat
		if used_ids.has(id):
			continue
		var card := _roll({"id": id, "kind": "stat", "stat": stat, "base": STAT_BASE[stat], "damage_typed": stat in DAMAGE_TYPED}, luck, rng)
		offers.append(card)
		used_ids.append(id)
	return offers

static func _roll(card: Dictionary, luck: int, rng: RandomNumberGenerator) -> Dictionary:
	var rolled := card.duplicate()
	rolled["rarity"] = Rarity.roll(rng, luck)
	rolled["scope"] = "party" if rolled.get("stat", "") == "Exp Gain" else "self"
	return rolled
```

The `while` loop terminates because the stat pool has six entries and only three offers are drawn.

- [ ] **Step 7: Run and confirm pass**

Expected: `TESTS 37 passed 0 failed`.

- [ ] **Step 8: Commit**

```bash
git add game/cards/ game/tests/test_rarity.gd game/tests/test_card_text.gd
git commit -m "feat: add rarity ladder, card values and face/detail text"
```

---

### Task 7: Safe auto-pick

**Files:**
- Create: `game/cards/auto_pick.gd`
- Test: `game/tests/test_auto_pick.gd`

**Interfaces:**
- Produces: `AutoPick.choose(offers: Array[Dictionary], state: Dictionary) -> Dictionary` — the chosen card, or `{}` when nothing safe exists.

Rules (spec m00686): never a replacement; prefer an upgrade of an owned ability, then a new ability when a slot is free, then a stat card. Among equals, highest rarity, then offer order. Imbue cards are **never** auto-picked.

- [ ] **Step 1: Write the failing tests**

```gdscript
extends TestCase

func _state() -> Dictionary:
	return {"ability_level": 3, "ability_count": 1, "slots": 4}

func test_prefers_ability_upgrade_over_stat() -> void:
	var offers: Array[Dictionary] = [
		{"id": "s1", "kind": "stat", "stat": "Damage", "rarity": 4},
		{"id": "a1", "kind": "ability", "ability_id": "arcane_bolt", "rarity": 0, "replaces": "arcane_bolt", "new_level": 5, "current_level": 3},
		{"id": "n1", "kind": "ability", "ability_id": "ward", "rarity": 4, "new_level": 1},
	]
	assert_eq(AutoPick.choose(offers, _state())["id"], "a1", "upgrade wins even with a free slot")

func test_never_returns_a_downgrade() -> void:
	var offers: Array[Dictionary] = [{"id": "a1", "kind": "ability", "ability_id": "arcane_bolt", "rarity": 0, "replaces": "arcane_bolt", "new_level": 2, "current_level": 3}]
	assert_eq(str(AutoPick.choose(offers, _state()).get("id", "")), "", "no pick")

func test_never_returns_a_replacement() -> void:
	var offers: Array[Dictionary] = [{"id": "r1", "kind": "ability", "ability_id": "other", "rarity": 4, "replaces": "arcane_bolt", "new_level": 1, "current_level": 3}]
	var state := {"ability_level": 3, "ability_count": 1, "slots": 1}
	assert_eq(str(AutoPick.choose(offers, state).get("id", "")), "", "replacement refused")

func test_takes_new_ability_when_a_slot_is_free() -> void:
	var offers: Array[Dictionary] = [
		{"id": "s1", "kind": "stat", "stat": "Damage", "rarity": 4},
		{"id": "n1", "kind": "ability", "ability_id": "ward", "rarity": 1, "new_level": 1},
	]
	assert_eq(AutoPick.choose(offers, _state())["id"], "n1", "new ability")
	var full := {"ability_level": 3, "ability_count": 4, "slots": 4}
	var at_full: Array[Dictionary] = [
		{"id": "n2", "kind": "ability", "ability_id": "blink", "rarity": 4, "new_level": 1},
		{"id": "s3", "kind": "stat", "stat": "Max HP", "rarity": 1},
	]
	assert_eq(AutoPick.choose(at_full, full)["id"], "s3", "no new ability at 4/4")

func test_falls_back_to_the_highest_rarity_stat() -> void:
	var offers: Array[Dictionary] = [
		{"id": "s1", "kind": "stat", "stat": "Damage", "rarity": 1},
		{"id": "s2", "kind": "stat", "stat": "Max HP", "rarity": 3},
	]
	assert_eq(AutoPick.choose(offers, _state())["id"], "s2", "rarest stat")

func test_imbue_is_ignored_by_auto_pick() -> void:
	var offers: Array[Dictionary] = [{"id": "i1", "kind": "imbue", "element": "Fire", "rarity": 4}]
	assert_eq(str(AutoPick.choose(offers, _state()).get("id", "")), "", "imbue skipped")
```

- [ ] **Step 2: Run and confirm failure**

Expected: FAIL — `AutoPick` is not defined.

- [ ] **Step 3: Implement `game/cards/auto_pick.gd`**

```gdscript
extends RefCounted
class_name AutoPick

static func choose(offers: Array[Dictionary], state: Dictionary) -> Dictionary:
	var upgrades: Array[Dictionary] = []
	var new_abilities: Array[Dictionary] = []
	var stats: Array[Dictionary] = []
	var current_level: int = state.get("ability_level", 1)
	var slots: int = state.get("slots", 4)
	var count: int = state.get("ability_count", 1)

	for offer in offers:
		match offer.get("kind", "stat"):
			"ability":
				var replaces := str(offer.get("replaces", ""))
				if replaces != "" and replaces == str(state.get("ability_id", "arcane_bolt")):
					if int(offer.get("new_level", 1)) > current_level:
						upgrades.append(offer)
				elif replaces == "" and count < slots:
					new_abilities.append(offer)
			"stat":
				stats.append(offer)

	for bucket in [upgrades, new_abilities, stats]:
		if not bucket.is_empty():
			return _rarest_then_first(bucket)
	return {}

static func _rarest_then_first(cards: Array[Dictionary]) -> Dictionary:
	var best: Dictionary = {}
	for card in cards:
		if best.is_empty() or int(card.get("rarity", 0)) > int(best.get("rarity", 0)):
			best = card
	return best
```

The imbue card lands in no bucket on purpose: the player may take one, the 30-second fallback may not. The comment in the file says so.

- [ ] **Step 4: Run and confirm pass**

Expected: `TESTS 43 passed 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/cards/auto_pick.gd game/tests/test_auto_pick.gd
git commit -m "feat: add safe auto-pick that never replaces or downgrades"
```

---

### Task 8: Wizard, camera, and the outline look

**Files:**
- Create: `game/player/wizard.tscn`, `game/player/wizard.gd`, `game/player/camera_rig.gd`, `game/player/camera_rig.tscn`
- Create: `game/shaders/outline.gdshader`, `game/shaders/toon.gdshader`
- Test: `game/tests/test_movement.gd`

**Interfaces:**
- Produces: `Wizard` (CharacterBody3D): `const SPEED := 5.0`, `var health := 100.0`, `func move(direction: Vector2, delta: float) -> void`, `func take_damage(amount: float) -> void`.
- Produces: `CameraRig` (Node3D): `static func offset_for(pitch_deg: float, distance: float) -> Vector3`, `func attach_to(target: Node3D) -> void`.

- [ ] **Step 1: Write the failing tests**

```gdscript
extends TestCase

func _wizard() -> CharacterBody3D:
	var scene: PackedScene = load("res://player/wizard.tscn")
	var wizard: CharacterBody3D = scene.instantiate()
	Engine.get_main_loop().root.add_child(wizard)
	return wizard

func test_wizard_moves_at_five_metres_per_second() -> void:
	var wizard := _wizard()
	for i in 30:
		wizard.move(Vector2(1, 0), 1.0 / 60.0)
		await Engine.get_main_loop().process_frame
	await Engine.get_main_loop().physics_frame
	assert_almost_eq(wizard.global_position.x, 2.5, 0.4, "5 m/s for 0.5 s")
	wizard.queue_free()

	var second := _wizard()
	for i in 30:
		second.move(Vector2(1, 0), 1.0 / 30.0)
		await Engine.get_main_loop().process_frame
	await Engine.get_main_loop().physics_frame
	assert_almost_eq(second.global_position.x, 5.0, 0.4, "same distance per second at 30 fps")
	second.queue_free()

func test_diagonal_input_is_not_faster() -> void:
	var wizard := _wizard()
	for i in 60:
		wizard.move(Vector2(1, 1).normalized(), 1.0 / 60.0)
		await Engine.get_main_loop().process_frame
	await Engine.get_main_loop().physics_frame
	assert_almost_eq(Vector2(wizard.global_position.x, wizard.global_position.z).length(), 5.0, 0.6, "no diagonal boost")
	wizard.queue_free()

	var raw := _wizard()
	for i in 60:
		raw.move(Vector2(1, 1), 1.0 / 60.0)
		await Engine.get_main_loop().process_frame
	await Engine.get_main_loop().physics_frame
	assert_almost_eq(Vector2(raw.global_position.x, raw.global_position.z).length(), 5.0, 0.6, "move() normalises a raw stick vector")
	raw.queue_free()


func test_camera_offset_is_isometric() -> void:
	var offset := CameraRig.offset_for(35.0, 22.0)
	assert_almost_eq(offset.y, 12.62, 0.05, "height")
	assert_almost_eq(offset.z, 18.02, 0.05, "distance")
```

- [ ] **Step 2: Run and confirm failure**

Expected: FAIL — `CameraRig` is not declared in the current scope, and `res://player/wizard.tscn` cannot be loaded yet.

- [ ] **Step 3: Implement `game/player/wizard.gd`**

```gdscript
extends CharacterBody3D
class_name Wizard

const SPEED := 5.0

var health := 100.0

func move(direction: Vector2, delta: float) -> void:
	var planar := Vector3(direction.x, 0.0, direction.y)
	if planar.length_squared() > 0.0:
		planar = planar.normalized()
	velocity = planar * SPEED
	var motion := planar * SPEED * delta
	if is_inside_tree():
		move_and_collide(motion)
	else:
		position += motion

func take_damage(amount: float) -> void:
	health = maxf(0.0, health - amount)
```

`move()` normalises its own input, so a raw stick vector `(1, 1)` moves at `SPEED`, not `SPEED × √2`. That makes the contract local: callers pass a direction, never a magnitude, and the "diagonal is not faster" rule cannot be broken by a caller that forgets to normalise.

`move_and_slide()` is the wrong primitive here, for two reasons the implementer verified on 4.7.2: it reads the engine's physics delta instead of the `delta` argument, so a 1/60 step moves by whatever the frame actually took; and it errors out and moves nothing when the body is not yet inside the tree, which is exactly the first call in the test. `move_and_collide(motion)` takes the motion explicitly, so the same arithmetic holds inside and outside the tree, and collision still applies once the arena exists. The `else` branch exists only because the test calls `move()` before the first frame.

- [ ] **Step 4: Build the scene and the shaders**

`wizard.tscn`: `CharacterBody3D` → `MeshInstance3D` (CapsuleMesh, radius 0.4, height 1.8, `toon.gdshader`), child `MeshInstance3D` (same mesh, scale 1.03, `outline.gdshader` with `cull_front`), `CollisionShape3D` (CapsuleShape3D 0.4 × 1.8). Script `wizard.gd`.

`toon.gdshader`:

```glsl
shader_type spatial;
render_mode diffuse_toon, specular_disabled;

uniform vec3 albedo = vec3(0.35, 0.55, 0.85);

void fragment() {
	ALBEDO = albedo;
}
```

`outline.gdshader`:

```glsl
shader_type spatial;
render_mode unshaded, cull_front;

uniform float thickness = 0.03;

void vertex() {
	VERTEX += NORMAL * thickness;
}

void fragment() {
	ALBEDO = vec3(0.0);
}
```

- [ ] **Step 5: Implement `game/player/camera_rig.gd`**

```gdscript
extends Node3D
class_name CameraRig

const PITCH_DEG := 35.0
const DISTANCE := 22.0

static func offset_for(pitch_deg: float, distance: float) -> Vector3:
	var pitch := deg_to_rad(pitch_deg)
	return Vector3(0.0, sin(pitch) * distance, cos(pitch) * distance)

func attach_to(target: Node3D) -> void:
	var camera: Camera3D = get_node_or_null("Camera3D")
	if camera == null or target == null:
		return
	camera.position = offset_for(PITCH_DEG, DISTANCE)
	camera.look_at(target.global_position, Vector3.UP)
```

`camera_rig.tscn` is a `Node3D` with a `Camera3D` child named `Camera3D`.

- [ ] **Step 6: Run and confirm pass**

Expected: `TESTS 46 passed 0 failed`. If `--headless` refuses to load meshes, add `--rendering-driver opengl3` and record it in `README.md`.

- [ ] **Step 7: Commit**

```bash
git add game/player/ game/shaders/ game/tests/test_movement.gd
git commit -m "feat: add wizard body, isometric camera rig and outline shaders"
```

---

### Task 9: Arcane Bolt

**Files:**
- Create: `game/ability/ability_def.gd`, `game/ability/arcane_bolt.tres`, `game/ability/ability.gd`, `game/combat/projectile.gd`, `game/combat/projectile.tscn`
- Test: `game/tests/test_ability.gd`

**Interfaces:**
- Produces: `AbilityDef` (Resource): `id`, `display_name`, `base_1`, `cadence`, `range_m`, `event_kinds: Array[String]`, `max_level`.
- Produces: `Ability` (Node): `var definition`, `var level := 1`, `var imbue := ""`, `var origin := Vector3.ZERO`, `var casts := 0`, `var last_target := Vector3.ZERO`, `var last_damage := 0.0`, `signal cast_fired(origin, target, damage)`, `func tick(delta: float, enemies: Array) -> void`.
- Produces: `Projectile` (Node3D): `func launch(origin: Vector3, target: Vector3, hit_damage: float, speed := 24.0) -> void`.

- [ ] **Step 1: Write the failing tests**

```gdscript
extends TestCase

func _ability() -> Ability:
	var node := Ability.new()
	node.definition = load("res://ability/arcane_bolt.tres")
	return node

func test_cadence_gates_casts() -> void:
	var ability := _ability()
	var target := Node3D.new()
	target.position = Vector3(1, 0, 0)
	ability.tick(0.02, [target])
	assert_eq(ability.casts, 1, "first cast is immediate")
	for i in 23:
		ability.tick(0.05, [target])
	assert_eq(ability.casts, 1, "not yet one cadence later")
	for i in 2:
		ability.tick(0.05, [target])
	assert_eq(ability.casts, 2, "one cadence later")

func test_long_frame_fires_once_not_ten_times() -> void:
	var ability := _ability()
	var target := Node3D.new()
	target.position = Vector3(1, 0, 0)
	ability.tick(0.02, [target])
	ability.tick(5.0, [target])
	assert_eq(ability.casts, 1, "one cast per tick")

func test_no_target_no_cast() -> void:
	var ability := _ability()
	ability.tick(2.0, [])
	assert_eq(ability.casts, 0, "no enemies")

func test_targets_nearest_enemy_in_range() -> void:
	var ability := _ability()
	var near := Node3D.new()
	near.position = Vector3(3, 0, 0)
	var far := Node3D.new()
	far.position = Vector3(20, 0, 0)
	ability.tick(2.0, [far, near])
	assert_eq(ability.last_target, Vector3(3, 0, 0), "nearest")

	var gated := _ability()
	var outside := Node3D.new()
	outside.position = Vector3(15, 0, 0)
	gated.tick(2.0, [outside])
	assert_eq(gated.casts, 0, "out of range")

	near.free()
	far.free()
	outside.free()

func test_damage_matches_the_model() -> void:
	var ability := _ability()
	var target := Node3D.new()
	target.position = Vector3(1, 0, 0)
	ability.level = 1
	ability.tick(2.0, [target])
	assert_almost_eq(ability.last_damage, 18.0, 0.001, "L1 base")

	var bolt := Projectile.new()
	bolt.launch(Vector3.ZERO, Vector3(10, 0, 0), 18.0, 10.0)
	bolt._physics_process(0.5)
	assert_almost_eq(bolt.position.x, 5.0, 0.5, "projectile travels at the speed it was given")
	assert_almost_eq(bolt.damage, 18.0, 0.001, "projectile carries the hit damage")
	bolt.free()
	target.free()
```

`tick` advances the cooldown by at most 0.10 s per call, so a hitched frame cannot produce a burst of casts; the opening cast is immediate. The nodes built in these tests are never added to the tree, and on Godot 4.7.2 an **unparented `Node3D` returns `global_position == (0,0,0)`** and logs `Condition "!is_inside_tree()" is true` — it does not fall back to the local position. So `Ability` reads positions through `_position_of()`, which uses `global_position` when the node is in the tree and `position` when it is not. Free every node a test creates (`node.free()`) so the exit log stays clean.

- [ ] **Step 2: Run and confirm failure**

Expected: FAIL — `Ability` is not defined.

- [ ] **Step 3: Implement the resource, the ability and the projectile**

`game/ability/ability_def.gd`:

```gdscript
extends Resource
class_name AbilityDef

@export var id := ""
@export var display_name := ""
@export var base_1 := 18.0
@export var cadence := 1.20
@export var range_m := 14.0
@export var event_kinds: Array[String] = ["hit"]
@export var max_level := 15
```

`game/ability/arcane_bolt.tres`:

```
[gd_resource type="Resource" script_class="AbilityDef" load_steps=2 format=3]
[ext_resource type="Script" path="res://ability/ability_def.gd" id="1"]
[resource]
script = ExtResource("1")
id = "arcane_bolt"
display_name = "Arcane Bolt"
base_1 = 18.0
cadence = 1.2
range_m = 14.0
event_kinds = ["hit"]
max_level = 15
```

`game/ability/ability.gd`:

```gdscript
extends Node
class_name Ability

signal cast_fired(origin: Vector3, target: Vector3, damage: float)

var definition: AbilityDef
var level := 1
var imbue := ""
var origin := Vector3.ZERO
var casts := 0
var last_target := Vector3.ZERO
var last_damage := 0.0
var _cooldown := 0.0

func tick(delta: float, enemies: Array) -> void:
	_cooldown = maxf(0.0, _cooldown - minf(delta, 0.10))
	var target := _nearest(enemies)
	if target == null or _cooldown > 0.0:
		return
	_cooldown = definition.cadence
	casts += 1
	last_target = _position_of(target)
	last_damage = DamageModel.ability_base(definition.base_1, level)
	cast_fired.emit(origin, last_target, last_damage)

func _position_of(node: Node3D) -> Vector3:
	return node.global_position if node.is_inside_tree() else node.position

func _nearest(enemies: Array) -> Node3D:
	var best: Node3D = null
	var best_distance := definition.range_m * definition.range_m
	for enemy in enemies:
		if not (enemy is Node3D):
			continue
		var distance: float = _position_of(enemy).distance_squared_to(origin)
		if distance <= best_distance:
			best_distance = distance
			best = enemy
	return best
```

`game/combat/projectile.gd`:

```gdscript
extends Node3D
class_name Projectile

const SPEED := 24.0

var damage := 0.0
var direction := Vector3.FORWARD
var lifetime := 2.0
var travelling := false
var speed := SPEED

func launch(origin: Vector3, target: Vector3, hit_damage: float, launch_speed: float = SPEED) -> void:
	if is_inside_tree():
		global_position = origin
	else:
		position = origin
	damage = hit_damage
	speed = launch_speed if launch_speed > 0.0 else SPEED
	direction = (target - origin).normalized()
	lifetime = origin.distance_to(target) / speed + 0.2
	travelling = true

func _physics_process(delta: float) -> void:
	if not travelling:
		return
	position += direction * speed * delta
	lifetime -= minf(delta, 0.10)
	if lifetime <= 0.0:
		travelling = false
		queue_free()
```

`projectile.tscn` is a `Node3D` root with this script and one `MeshInstance3D` child holding a `SphereMesh` (radius 0.15, height 0.3) so the bolt is visible; Task 20 restyles it with the toon/outline materials. `Projectile` moves its **local** `position` at the `speed` it was given — the local frame is the world once it is a child of the arena, and the earlier version's constant `SPEED` made a slow projectile expire early while travelling fast.

- [ ] **Step 4: Run and confirm pass**

Expected: `TESTS 51 passed 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/ability/ability_def.gd game/ability/arcane_bolt.tres game/ability/ability.gd game/combat/projectile.gd game/combat/projectile.tscn game/tests/test_ability.gd
git commit -m "feat: add Arcane Bolt with cadence gate and nearest-target cast"
```

---

### Task 10: Enemy, HP ramp and XP

**Files:**
- Create: `game/combat/hp_ramp.gd`, `game/combat/enemy.gd` (scene base), `game/combat/enemy.tscn`, `game/progress/xp_pool.gd`
- Test: `game/tests/test_hp_ramp.gd`, `game/tests/test_enemy.gd`, `game/tests/test_xp_pool.gd`

**Interfaces:**
- Produces: `HpRamp.at(seconds: float) -> float`.
- Produces: `Enemy` (CharacterBody3D): `max_health`, `health`, `target: Node3D`, `signal died(position: Vector3)`, `func take_damage(amount: float) -> void`.
- Produces: `XpPool`: `var level := 1`, `var experience := 0.0`, `func add(amount: float) -> int` (levels earned), `static func xp_to_next(current_level: int) -> float`.

- [ ] **Step 1: Write the failing tests**

```gdscript
extends TestCase

func test_ramp_endpoints_and_interpolation() -> void:
	assert_almost_eq(HpRamp.at(0.0), 1.0, 0.001, "start")
	assert_almost_eq(HpRamp.at(300.0), 2.2, 0.001, "5 min")
	assert_almost_eq(HpRamp.at(240.0), 1.9, 0.01, "4 min interpolates 1.6→2.2")
	assert_almost_eq(HpRamp.at(900.0), 11.0, 0.001, "15 min")
	assert_almost_eq(HpRamp.at(1200.0), 11.0, 0.001, "clamped past the end")

func test_enemy_dies_at_zero() -> void:
	var enemy: CharacterBody3D = load("res://combat/enemy.tscn").instantiate()
	Engine.get_main_loop().root.add_child(enemy)
	enemy.max_health = 30.0
	enemy.health = 30.0
	var deaths := []
	enemy.died.connect(func(_position): deaths.append(1))
	enemy.take_damage(5.0)
	assert_eq(deaths.size(), 0, "a non-lethal hit does not kill")
	assert_almost_eq(enemy.health, 25.0, 0.001, "damage lands")
	enemy.take_damage(40.0)
	assert_eq(deaths.size(), 1, "died emitted once")
	assert_almost_eq(enemy.health, 0.0, 0.001, "a dead enemy sits at zero health")
	enemy.take_damage(40.0)
	assert_eq(deaths.size(), 1, "a dead enemy takes no more damage")
	assert_almost_eq(enemy.health, 0.0, 0.001, "and its health does not move")
	enemy._die()
	assert_eq(deaths.size(), 1, "the death path is re-entrant-safe")
	await Engine.get_main_loop().process_frame

func test_xp_curve() -> void:
	assert_almost_eq(XpPool.xp_to_next(1), 10.0, 0.001, "L1")
	assert_almost_eq(XpPool.xp_to_next(2), 18.0, 0.001, "L2")

func test_pool_returns_earned_levels() -> void:
	var pool := XpPool.new()
	assert_eq(pool.add(28.0), 2, "two levels")
	assert_eq(pool.level, 3, "level 3")
	assert_almost_eq(pool.experience, 0.0, 0.001, "carried zero")

func test_multiple_levels_queue() -> void:
	var pool := XpPool.new()
	assert_true(pool.add(1000.0) >= 6, "batched levels")
	assert_true(pool.level >= 7, "level rose")
```

`xp_to_next(L) = 10 + 8 (L−1)`; 28 = 10 + 18 → level 3 exactly. The big-batch test asserts a floor rather than an exact level so tuning the curve later does not break it.

- [ ] **Step 2: Run and confirm failure**

Expected: FAIL — `HpRamp` / `Enemy` / `XpPool` not defined.

- [ ] **Step 3: Implement**

`game/combat/hp_ramp.gd`:

```gdscript
extends RefCounted
class_name HpRamp

const KEYS := [0.0, 180.0, 300.0, 360.0, 540.0, 600.0, 720.0, 900.0]
const VALUES := [1.0, 1.6, 2.2, 2.7, 4.2, 5.0, 7.0, 11.0]

static func at(seconds: float) -> float:
	if seconds <= KEYS[0]:
		return VALUES[0]
	for i in range(1, KEYS.size()):
		if seconds <= KEYS[i]:
			var t: float = (seconds - KEYS[i - 1]) / (KEYS[i] - KEYS[i - 1])
			return lerpf(VALUES[i - 1], VALUES[i], t)
	return VALUES[VALUES.size() - 1]
```

`game/progress/xp_pool.gd`:

```gdscript
extends RefCounted
class_name XpPool

var level := 1
var experience := 0.0

static func xp_to_next(current_level: int) -> float:
	return 10.0 + 8.0 * float(current_level - 1)

func add(amount: float) -> int:
	experience += amount
	var earned := 0
	while experience >= xp_to_next(level):
		experience -= xp_to_next(level)
		level += 1
		earned += 1
	return earned
```

`game/combat/enemy.gd` — signals, movement, contact damage, death, plus the statuses added in Task 10:

```gdscript
extends CharacterBody3D
class_name Enemy

signal died(position: Vector3)

const SPEED := 3.2
const BASE_HEALTH := 30.0
const CONTACT_DAMAGE := 8.0
const CONTACT_INTERVAL := 0.8

var max_health := BASE_HEALTH
var health := BASE_HEALTH
var target: Node3D = null
var family := "undead"
var statuses: Array[String] = []
var _dots: Array[Dictionary] = []
var _contact_cooldown := 0.0
var _alive := true

func _physics_process(delta: float) -> void:
	if not _alive:
		return
	var step := minf(delta, 0.10)
	tick_statuses(step)
	if health <= 0.0:
		_die()
		return
	if target == null:
		return
	velocity = (target.global_position - global_position).normalized() * SPEED
	move_and_slide()
	_contact_cooldown = maxf(0.0, _contact_cooldown - step)
	if _contact_cooldown == 0.0 and global_position.distance_to(target.global_position) < 1.0:
		_contact_cooldown = CONTACT_INTERVAL
		if target.has_method("take_damage"):
			target.take_damage(CONTACT_DAMAGE)

func take_damage(amount: float) -> void:
	if not _alive:
		return
	health -= amount
	if health <= 0.0:
		_die()

func _die() -> void:
	if not _alive:
		return
	_alive = false
	health = 0.0
	died.emit(global_position if is_inside_tree() else position)
	queue_free()

func apply_status(name: String, duration: float, damage_per_second: float) -> void:
	if not statuses.has(name):
		statuses.append(name)
	_dots.append({"name": name, "time_left": duration, "dps": damage_per_second})

func tick_statuses(delta: float) -> void:
	var expired: Array[int] = []
	for i in _dots.size():
		var dot: Dictionary = _dots[i]
		var step: float = minf(delta, float(dot["time_left"]))
		dot["time_left"] = float(dot["time_left"]) - delta
		health -= float(dot["dps"]) * step
		if float(dot["time_left"]) <= 0.0:
			expired.append(i)
	for i in range(expired.size() - 1, -1, -1):
		var dead: Dictionary = _dots[expired[i]]
		_dots.remove_at(expired[i])
		statuses.erase(dead["name"])
```

`enemy.tscn`: CharacterBody3D + CapsuleMesh (0.5 × 1.6, toon material) + outline child + CapsuleShape3D.

- [ ] **Step 4: Run and confirm pass**

Expected: `TESTS 56 passed 0 failed` (the batched-levels test now asserts a floor, not an exact count).

- [ ] **Step 5: Commit**

```bash
git add game/combat/hp_ramp.gd game/combat/enemy.gd game/combat/enemy.tscn game/progress/xp_pool.gd game/tests/
git commit -m "feat: add enemy, authored HP ramp and shared XP pool"
```

---

### Task 11: Imbue effects on hit

**Files:**
- Create: `game/ability/imbue_effects.gd`
- Test: `game/tests/test_imbue_effects.gd`

**Interfaces:**
- Produces: `ImbueEffects.statuses(element: String, event_kind: String) -> Array[String]`, `ImbueEffects.damage_multiplier(element: String, event_kind: String, family: String) -> float`.
- Provided by Task 10: `Enemy.family`, `Enemy.statuses`, `apply_status(name, duration, damage_per_second)`, `tick_statuses(delta)`.

This is the task that makes an imbue *do* something. Without it the slice can offer eight elements and prove none of them.

- [ ] **Step 1: Write the failing tests**

```gdscript
extends TestCase

func test_fire_marks_a_burn() -> void:
	assert_eq(ImbueEffects.statuses("Fire", "hit"), ["burn"], "burn")

func test_ice_and_acid_and_poison_mark_statuses() -> void:
	assert_eq(ImbueEffects.statuses("Ice", "hit"), ["chilled"], "chilled")
	assert_eq(ImbueEffects.statuses("Acid", "hit"), ["corroded"], "corroded")
	assert_eq(ImbueEffects.statuses("Poison", "hit"), ["poison"], "poison")

func test_light_doubles_down_on_undead() -> void:
	assert_almost_eq(ImbueEffects.damage_multiplier("Light", "hit", "undead"), 1.5, 0.001, "undead")
	assert_almost_eq(ImbueEffects.damage_multiplier("Light", "hit", "construct"), 1.0, 0.001, "construct")
	assert_eq(ImbueEffects.statuses("Fire", "heal"), [], "no fire heal")
	assert_almost_eq(ImbueEffects.damage_multiplier("Light", "heal", "undead"), 1.0, 0.001, "bonus is hit-only")

func test_dot_ticks_damage_the_enemy() -> void:
	var at := Enemy.new()
	at.max_health = 100.0
	at.health = 100.0
	at.apply_status("burn", 3.0, 10.0)
	at.tick_statuses(1.0)
	assert_almost_eq(at.health, 90.0, 0.001, "burn ticked")
	at.tick_statuses(3.0)
	assert_almost_eq(at.health, 70.0, 0.001, "only the 2 s it had left")
	at.free()
```

- [ ] **Step 2: Run and confirm failure**

Expected: FAIL — `ImbueEffects` is not defined.

- [ ] **Step 3: Implement `game/ability/imbue_effects.gd`**

```gdscript
extends RefCounted
class_name ImbueEffects

static func statuses(element: String, event_kind: String) -> Array[String]:
	var effect := ElementTable.load_default().effect(element, event_kind)
	if effect.has("status"):
		return [str(effect["status"])]
	return []

static func damage_multiplier(element: String, event_kind: String, family: String) -> float:
	var effect := ElementTable.load_default().effect(element, event_kind)
	var bonuses: Dictionary = effect.get("bonus_vs_family", {})
	return float(bonuses.get(family, 1.0))
```

`load_default()` re-reads the JSON on every call; for the slice that is one small file per hit. Note it in a comment next to a follow-up: cache the table when profiling shows it.

- [ ] **Step 4: Run and confirm pass**

Expected: `TESTS 60 passed 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/ability/imbue_effects.gd game/ability/imbue_effects.gd.uid game/tests/test_imbue_effects.gd game/tests/test_imbue_effects.gd.uid
git commit -m "feat: apply imbue statuses and family bonuses to enemy hits"
```

---

### Task 12: Spawner

**Files:**
- Create: `game/combat/spawner.gd`
- Test: `game/tests/test_spawner.gd`

**Interfaces:**
- Produces: `Spawner` (Node): `signal enemy_died(position: Vector3)`, `var alive_cap := 60`, `var enemy_scene: PackedScene`, `var arena_center := Vector3.ZERO`, `func spawn_count(kill_rate: float, delta: float) -> int`, `func should_spawn(kill_rate: float, alive: int, delta: float) -> bool`, `func tick(delta: float, kill_rate: float, paused: bool, hp_multiplier: float, target: Node3D) -> int`.

- [ ] **Step 1: Write the failing tests**

```gdscript
extends TestCase

func test_idle_floor_keeps_a_trickle() -> void:
	var spawner := Spawner.new()
	assert_eq(spawner.spawn_count(0.0, 1.0), 4, "four per second idle floor")
	assert_eq(spawner.spawn_count(0.0, 0.5), 2, "half a second, half the trickle")
	assert_eq(spawner.spawn_count(0.0, 0.1), 1, "a tenth of a second still spawns one")
	assert_almost_eq(Spawner.SPAWN_INTERVAL, 0.25, 0.0001, "quarter-second batch interval")
	spawner.free()

func test_kill_rate_raises_pressure() -> void:
	var spawner := Spawner.new()
	assert_eq(spawner.spawn_count(10.0, 1.0), 12, "1.2x kill rate")
	assert_eq(spawner.spawn_count(5.0, 1.0), 6, "weighted, not added: 1.2+5 would be 7")
	spawner.free()

func test_burst_is_bounded_per_call() -> void:
	var spawner := Spawner.new()
	assert_eq(spawner.spawn_count(100.0, 1.0), 30, "clamped to 30 per call")
	spawner.free()

func test_cap_and_pause_block_spawning() -> void:
	var spawner := Spawner.new()
	assert_eq(spawner.should_spawn(100.0, 60, 1.0), false, "at cap")
	assert_eq(spawner.should_spawn(100.0, 59, 1.0), true, "below cap")

	var target := Node3D.new()
	assert_eq(spawner.tick(1.0, 10.0, true, 1.0, null), 0, "paused, no target")
	assert_eq(spawner.tick(1.0, 10.0, false, 1.0, target), 0, "no scene, no spawn")

	# The spawn loop itself: a real scene and target, no tree. The spawner is
	# offset far enough from the origin (50 > 22 + 0.5 + 22) that no point on an
	# origin-centred ring can land inside the 22 m band, so a hard-coded
	# Vector3.ZERO centre always fails rather than sometimes passing.
	spawner.arena_center = Vector3(50.0, 0.0, 0.0)
	spawner.enemy_scene = load("res://combat/enemy.tscn")
	# Pause is only isolated once the scene and target both exist: with either
	# missing the earlier guard returns first and the pause check is dead code.
	assert_eq(spawner.tick(1.0, 10.0, true, 1.0, target), 0, "paused with a live scene")
	assert_eq(spawner.get_child_count(), 0, "paused spawned nothing")
	var spawned: int = spawner.tick(1.0, 0.0, false, 1.5, target)
	assert_eq(spawned, 1, "one enemy per interval at the idle floor")
	assert_eq(spawner.get_child_count(), 1, "child added")
	var first: CharacterBody3D = spawner.get_child(0)
	assert_almost_eq(first.max_health, 45.0, 0.001, "hp multiplier applied")
	assert_almost_eq(first.health, 45.0, 0.001, "health filled to max")
	assert_eq(first.target, target, "target assigned, or the enemy never moves")
	assert_almost_eq(Vector2(first.position.x - 50.0, first.position.z).length(), 22.0, 0.5, "ring around arena_center")
	assert_almost_eq(first.position.y, 0.0, 0.001, "on the ground plane")

	var relayed: Array = []
	spawner.enemy_died.connect(func(at: Vector3): relayed.append(at))
	first.died.emit(Vector3(1.0, 2.0, 3.0))
	assert_eq(relayed.size(), 1, "death relayed once")
	if relayed.size() == 1:
		assert_eq(relayed[0], Vector3(1.0, 2.0, 3.0), "position forwarded")

	assert_eq(spawner.tick(0.1, 0.0, false, 1.0, target), 0, "interval gates the next batch")
	assert_eq(spawner.tick(0.2, 0.0, false, 1.0, target), 0, "a long frame is clamped, not banked")
	assert_eq(spawner.tick(0.05, 0.0, false, 1.0, target), 1, "the next interval fires")

	# The batch is clamped by the room left under the cap, not just by the cap
	# predicate: at 59 alive a 30-strong batch would overshoot.
	var capped := Spawner.new()
	capped.alive_cap = 3
	capped.enemy_scene = spawner.enemy_scene
	assert_eq(capped.tick(1.0, 100.0, false, 1.0, target), 3, "batch clamped to the room left")
	assert_eq(capped.get_child_count(), 3, "never over the cap")

	for child in capped.get_children():
		child.free()
	capped.free()
	for child in spawner.get_children():
		child.free()
	target.free()
	spawner.free()
```

- [ ] **Step 2: Run and confirm failure**

Expected: FAIL — `Spawner` is not defined.

- [ ] **Step 3: Implement `game/combat/spawner.gd`**

```gdscript
extends Node
class_name Spawner

signal enemy_died(position: Vector3)

const IDLE_RATE := 4.0
const KILL_WEIGHT := 1.2
const MAX_PER_CALL := 30
const SPAWN_RADIUS := 22.0
const SPAWN_INTERVAL := 0.25

var alive_cap := 60
var enemy_scene: PackedScene
var arena_center := Vector3.ZERO
var _interval_left := 0.0

func spawn_count(kill_rate: float, delta: float) -> int:
	var rate := maxf(IDLE_RATE, KILL_WEIGHT * kill_rate)
	return clampi(int(ceil(rate * delta)), 0, MAX_PER_CALL)

func should_spawn(kill_rate: float, alive: int, delta: float) -> bool:
	return alive < alive_cap and spawn_count(kill_rate, delta) > 0

func tick(delta: float, kill_rate: float, paused: bool, hp_multiplier: float, target: Node3D) -> int:
	if paused or enemy_scene == null or target == null:
		return 0
	_interval_left = maxf(0.0, _interval_left - minf(delta, 0.10))
	if _interval_left > 0.0:
		return 0
	var alive := get_child_count()
	if not should_spawn(kill_rate, alive, SPAWN_INTERVAL):
		return 0
	_interval_left = SPAWN_INTERVAL
	var count: int = mini(spawn_count(kill_rate, SPAWN_INTERVAL), alive_cap - alive)
	for i in count:
		var angle := randf() * TAU
		var enemy: CharacterBody3D = enemy_scene.instantiate()
		add_child(enemy)
		enemy.position = arena_center + Vector3(cos(angle), 0.0, sin(angle)) * SPAWN_RADIUS
		enemy.max_health = Enemy.BASE_HEALTH * hp_multiplier
		enemy.health = enemy.max_health
		enemy.target = target
		enemy.died.connect(_on_enemy_died)
	return count

func _on_enemy_died(position: Vector3) -> void:
	enemy_died.emit(position)
```

`spawn_count` is **per second**, so `tick` asks it for one interval's worth: `ceil(4 × 0.25) = 1` at the idle floor and `ceil(12 × 0.25) = 3` at a kill rate of 10, which is 4/s and 12/s once the batch repeats every 0.25 s. Passing a literal `1.0` here would spawn a full second's worth every quarter second — four times the intended pressure — and passing the frame `delta` instead would flatten both cases to one enemy per batch and delete kill-rate scaling entirely. The idle floor is what keeps a pause-less run alive when nothing has died yet.

The enemy is **added to the tree before its position is set**, and the position is set in the spawner's local space. Local `position` survives being written before `add_child`, but `global_position` does not: on Godot 4.7.2 an unparented `Node3D` reports and writes the origin and logs `!is_inside_tree()`, so a `global_position` assignment made before parenting silently parks every enemy at the world origin. The contract is that the spawner sits at the arena origin with no rotation or scale (Task 20 does exactly that), which makes local and world positions identical; a spawner under a transformed node would have to convert the ring direction into its own frame.

Deaths are re-emitted as `Spawner.enemy_died` rather than reaching for `get_parent().on_enemy_died`. That keeps the spawner testable without a parent and stops a rename in `Main` from silently orphaning every kill — but it means **Task 20 must connect `spawner.enemy_died` to its XP handler**.

- [ ] **Step 4: Run and confirm pass**

Expected: `TESTS 64 passed 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/combat/spawner.gd game/tests/test_spawner.gd
git commit -m "feat: add kill-rate driven spawner with a hard alive cap"
```

---

### Task 13: The card screen, paused

**Files:**
- Create: `game/ui/card_screen_model.gd`, `game/ui/card_screen.tscn`, `game/ui/card_screen.gd`, `game/ui/card_view.tscn`, `game/ui/card_view.gd`
- Test: `game/tests/test_card_screen_model.gd`

**Interfaces:**
- Produces: `CardScreenModel`: `signal picked(card)`, `signal timed_out(card)`, `var offers`, `var state`, `var seconds_left`, `var resolved`, `func open(offers: Array[Dictionary], state: Dictionary, seconds := 30.0) -> void`, `func tick(delta: float) -> void`, `func choose(index: int) -> bool`.

- [ ] **Step 1: Write the failing tests**

```gdscript
extends TestCase

func _model() -> CardScreenModel:
	var model := CardScreenModel.new()
	var offers: Array[Dictionary] = [{"id": "a"}, {"id": "b"}, {"id": "c"}]
	model.open(offers, {"ability_level": 3, "ability_count": 1, "slots": 4})
	return model

func test_choose_resolves_once() -> void:
	# The screen must render the offers and wire them. A bind that draws
	# nothing still auto-picks after 30 s, so every model assertion below would
	# stay green on a screen the player cannot use. This block runs FIRST: if
	# `bind` crashes, the failure lands before any earlier assertion has
	# counted, so the zero-assertion guard reddens the run instead of letting
	# four passes mask it. The scene is instantiated, not `CardScreen.new()`:
	# the bare class carries no "Offers" child.
	var screen: CardScreen = load("res://ui/card_screen.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(screen)
	var rendered := CardScreenModel.new()
	var three: Array[Dictionary] = [{"id": "a"}, {"id": "b"}, {"id": "c"}]
	rendered.open(three, {"ability_level": 3, "ability_count": 1, "slots": 4})
	screen.bind(rendered)
	var offers: HBoxContainer = screen.get_node("Offers")
	assert_eq(offers.get_child_count(), 3, "one view per offer")
	var first: CardView = offers.get_child(0)
	var second: CardView = offers.get_child(1)
	assert_eq(str(first.card.get("id", "")), "a", "first view bound to the first offer")
	assert_eq(str(second.card.get("id", "")), "b", "second view bound to the second offer")
	assert_true(first.pressed.get_connections().size() > 0, "a view press is wired")
	screen.free()

	var model := _model()
	var picked := []
	model.picked.connect(func(card): picked.append(card))
	assert_eq(model.choose(1), true, "first pick")
	assert_eq(model.choose(2), false, "second pick ignored")
	assert_eq(picked.size(), 1, "one signal")
	assert_eq(picked[0]["id"], "b", "correct card")
	assert_eq(_model().choose(-1), false, "negative index refused")
	assert_eq(_model().choose(3), false, "past the end refused")

func test_timer_autopicks_at_thirty_seconds() -> void:
	# The scene, not just the model, must drive the timer: deleting
	# `model.tick(delta)` from `_process` otherwise leaves every test green
	# because nothing else calls `tick` on a real screen.
	var screen: CardScreen = load("res://ui/card_screen.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(screen)
	var driven := CardScreenModel.new()
	var one: Array[Dictionary] = [{"id": "only"}]
	driven.open(one, {"ability_level": 3, "ability_count": 1, "slots": 4})
	var auto := []
	driven.timed_out.connect(func(card): auto.append(card))
	screen.bind(driven)
	screen._process(30.0)
	assert_eq(auto.size(), 1, "screen drives the timer")
	assert_true(driven.resolved, "resolved by the screen tick")
	screen.free()

	var model := _model()
	var again := []
	model.timed_out.connect(func(card): again.append(card))
	model.tick(29.0)
	assert_eq(again.size(), 0, "not yet")
	# 29.0 and 1.0 are binary-exact, so the countdown lands on exactly 0.0 and
	# pins `<=` against `<`. Do NOT use 29.9 + 0.1: that leaves +1.4e-15 and
	# neither comparison fires, which failed the plan's own test on 4.7.2.
	model.tick(1.0)
	assert_eq(again.size(), 1, "fires at the boundary")
	model.tick(1.0)
	assert_eq(again.size(), 1, "and only once")
	assert_true(model.resolved, "resolved")

func test_autopick_uses_the_safe_chooser() -> void:
	var model := CardScreenModel.new()
	# The imbue is FIRST on purpose: with the safe card first, a guarded
	# `offers[0]` is indistinguishable from the real chooser.
	var offers: Array[Dictionary] = [
		{"id": "i1", "kind": "imbue", "element": "Fire", "rarity": 4},
		{"id": "s1", "kind": "stat", "stat": "Damage", "rarity": 0},
	]
	model.open(offers, {"ability_level": 3, "ability_count": 1, "slots": 4}, 1.0)
	var auto := []
	model.timed_out.connect(func(card): auto.append(card))
	model.tick(1.0)
	assert_eq(auto.size(), 1, "picked something")
	assert_eq(auto[0]["id"], "s1", "never the imbue")

func test_empty_pool_times_out_without_a_card() -> void:
	var model := CardScreenModel.new()
	var none: Array[Dictionary] = []
	model.open(none, {"ability_level": 15, "ability_count": 4, "slots": 4}, 1.0)
	var auto := []
	model.timed_out.connect(func(card): auto.append(card))
	model.tick(2.0)
	assert_eq(auto.size(), 1, "signal still fires")
	assert_eq(auto[0], {}, "with an empty card")
```

- [ ] **Step 2: Run and confirm failure**

Expected: FAIL — `CardScreenModel` is not defined.

- [ ] **Step 3: Implement `game/ui/card_screen_model.gd`**

```gdscript
extends RefCounted
class_name CardScreenModel

signal picked(card: Dictionary)
signal timed_out(card: Dictionary)

var offers: Array[Dictionary] = []
var state: Dictionary = {}
var seconds_left := 30.0
var resolved := false

func open(new_offers: Array[Dictionary], new_state: Dictionary, seconds: float = 30.0) -> void:
	offers = new_offers
	state = new_state
	seconds_left = seconds
	resolved = false

func tick(delta: float) -> void:
	if resolved:
		return
	seconds_left -= delta
	if seconds_left <= 0.0:
		resolved = true
		timed_out.emit(AutoPick.choose(offers, state))

func choose(index: int) -> bool:
	if resolved or index < 0 or index >= offers.size():
		return false
	resolved = true
	picked.emit(offers[index])
	return true
```

- [ ] **Step 4: Build the thin scene binding**

`card_view.gd`:

```gdscript
extends Control
class_name CardView

signal pressed

var card: Dictionary = {}

func bind(new_card: Dictionary, context: Dictionary) -> void:
	card = new_card
	var name_label: Label = get_node("Name")
	var rarity_label: Label = get_node("Rarity")
	var detail_label: Label = get_node("Detail")
	var names := ["Common", "Uncommon", "Rare", "Legendary", "Mythic"]
	# Clamp the index: a malformed card must not index past the ladder, and a
	# raw dictionary `rarity` is not type-checked by GDScript.
	var index := clampi(int(new_card.get("rarity", 0)), 0, names.size() - 1)
	name_label.text = CardText.face(new_card)
	rarity_label.text = names[index]
	detail_label.text = CardText.detail(new_card, context)
	detail_label.visible = false

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit()
		accept_event()
	elif event.is_action_pressed("ui_accept"):
		pressed.emit()
		accept_event()

func show_detail() -> void:
	var detail_label: Label = get_node("Detail")
	detail_label.visible = true

func hide_detail() -> void:
	var detail_label: Label = get_node("Detail")
	detail_label.visible = false
```

The two detail toggles look the node up themselves: `bind`'s local `detail_label` is out of scope here, and a class-level `@onready` would never fire in the harness (see the note below).

The two scenes must be built with exact node names, because the scripts reach them with `$`:

- `card_view.tscn`: root `Control` named `CardView` (`custom_minimum_size = Vector2(220, 120)`, `size_flags_vertical = 4` (SHRINK_CENTER — without it a Control in a full-rect `HBoxContainer` stretches to viewport height, measured at 220×1080), `focus_mode = FOCUS_ALL`, `mouse_filter = STOP`) with three `Label` children named exactly `Name`, `Rarity`, `Detail` (the last one anchored below the first two and initially hidden; all three use `mouse_filter = IGNORE` so clicks reach the card root). Connect `mouse_entered` and `focus_entered` to `show_detail`, and `mouse_exited` and `focus_exited` to `hide_detail` — all four now zero-argument, so each connection is valid. A callable that requires an argument cannot be connected to a signal that supplies none: Godot rejects the connection when the scene loads and the hover/focus path silently never binds.
- `card_screen.tscn`: root `Control` named `CardScreen` (full rect, `process_mode = PROCESS_MODE_ALWAYS`, `mouse_filter = STOP`, a dark `ColorRect` child for the dim) with an `HBoxContainer` child named exactly `Offers`.

**Neither script may use `@onready`.** The harness runs inside `SceneTree._initialize()`, where a node added to `root` reports `is_inside_tree() == false` (probed on 4.7.2), so `_ready` never fires and every `@onready` variable stays `null` — `bind` would then fail with a null access. `get_node("…")` works in that state (probed), so both scripts look their children up inside the method that uses them. At real runtime this costs three name lookups per card, which is irrelevant.

```gdscript
extends Control
class_name CardScreen

const CARD_VIEW := preload("res://ui/card_view.tscn")

var model: CardScreenModel = null

func bind(new_model: CardScreenModel) -> void:
	# Guard the rebind: connecting `_close` to the same signal twice logs
	# "Signal 'picked' is already connected", and leaving the old model
	# connected would tick a dead timer behind the live screen.
	if model != null:
		model.picked.disconnect(_close)
		model.timed_out.disconnect(_close)
	model = new_model
	model.picked.connect(_close)
	model.timed_out.connect(_close)
	_build_offers()

func _build_offers() -> void:
	var box: HBoxContainer = get_node("Offers")
	for child in box.get_children():
		child.queue_free()
	for i in model.offers.size():
		var view: CardView = CARD_VIEW.instantiate()
		box.add_child(view)
		view.bind(model.offers[i], model.state)
		view.pressed.connect(choose.bind(i))

func _process(delta: float) -> void:
	if model != null:
		model.tick(delta)

func choose(index: int) -> void:
	if model != null:
		model.choose(index)

func _close(_card: Dictionary) -> void:
	queue_free()
```

The scene sets `process_mode = Node.PROCESS_MODE_ALWAYS` (a paused tree never ticks a `PROCESS_MODE_INHERIT` node, so the 30 s auto-pick would never fire while paused). `bind` is what makes the screen visible: it instantiates one `CardView` per offer, binds each with the model's `state` so the detail layer can print the right totals, and forwards a click to `model.choose(index)` through `Callable.bind` (a lambda over the loop variable would capture the wrong index). `_process` drives `model.tick(delta)`; `_close` frees the view on `model.picked`/`model.timed_out`. It **does not** apply cards and **does not** unpause: `Main` owns both (Task 19), so authority lives in exactly one place and the scene stays a view. The view connects after `Main`, so `Main` has already applied and unpaused by the time the view frees itself.

- [ ] **Step 5: Run and confirm pass**

Expected: `TESTS 68 passed 0 failed`.

- [ ] **Step 6: Commit**

```bash
git add game/ui/ game/tests/    # the .gd.uid companions are committed, not ignored
git commit -m "feat: add paused card screen with 30s safe auto-pick"
```

---

### Task 14: Build state

**Files:**
- Create: `game/progress/build_state.gd`
- Modify: `game/cards/card_deck.gd`
- Test: `game/tests/test_build_state.gd`

**Interfaces:**
- Produces: `BuildState`: `var stats: Dictionary`, `var ability_level := 1`, `var imbue := ""`, `var slots := 4`, `var ability_count := 1`, `var luck := 0`, `func stat_total(name: String) -> float`, `func apply(card: Dictionary) -> void`, `func as_context() -> Dictionary`.

This is the piece that makes the card real. It applies exactly the number `CardText` printed, which is Review Focus #5.

- [ ] **Step 1: Write the failing tests**

```gdscript
extends TestCase

func test_damage_card_moves_the_total_by_the_printed_value() -> void:
	var build := BuildState.new()
	var card := {"kind": "stat", "stat": "Damage", "rarity": 2, "base": 6.0, "damage_typed": true, "scope": "self"}
	var printed := Rarity.value_for(card)
	# Pin the number as well as the agreement: comparing `printed` to `applied`
	# alone is tautological if `value_for` itself regresses. Rare = x3, and
	# damage-typed adds x1.25, so 6 x 3 x 1.25 = 22.5.
	assert_almost_eq(printed, 22.5, 0.001, "rare damage-typed is 22.5")
	build.apply(card)
	assert_almost_eq(build.stat_total("Damage"), 22.5, 0.001, "printed == applied")

func test_ability_card_raises_level_and_clamps_at_fifteen() -> void:
	var build := BuildState.new()
	build.ability_level = 13
	build.apply({"kind": "ability", "ability_id": "arcane_bolt", "rarity": 3})
	assert_eq(build.ability_level, 15, "clamped")
	build.apply({"kind": "ability", "ability_id": "arcane_bolt", "rarity": 4})
	assert_eq(build.ability_level, 15, "still 15")

	# The shipped deck, not a hand-written dict, is what AutoPick and BuildState
	# actually see; the real offer must carry both upgrade fields.
	var fresh := BuildState.new()
	fresh.ability_level = 3
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var ability_offer: Dictionary = {}
	for offer in CardDeck.offers(fresh.as_context(), rng):
		if str(offer.get("kind", "")) == "ability":
			ability_offer = offer
			break
	assert_true(not ability_offer.is_empty(), "the deck offers the ability upgrade")
	assert_eq(str(ability_offer.get("replaces", "")), "arcane_bolt", "upgrade names the ability it replaces")
	assert_eq(int(ability_offer.get("new_level", 0)), 3 + Rarity.ability_levels(int(ability_offer["rarity"])), "new level is the current level plus the rolled rarity step")
	fresh.apply(ability_offer)
	assert_true(fresh.ability_level > 3, "applying the real offer raises the level")

func test_imbue_card_sets_the_element() -> void:
	var build := BuildState.new()
	build.apply({"kind": "imbue", "element": "Death"})
	assert_eq(build.imbue, "Death", "imbue set")

func test_context_reports_current_totals() -> void:
	var build := BuildState.new()
	build.apply({"kind": "stat", "stat": "Damage", "rarity": 0, "base": 6.0, "damage_typed": true})
	assert_almost_eq(build.as_context()["stat_total"], 7.5, 0.001, "common damage in context")
	assert_almost_eq(build.as_context()["totals"]["Damage"], 7.5, 0.001, "totals carry Damage")
	assert_eq(build.as_context()["luck"], 0, "context carries luck at zero")
	build.apply({"kind": "stat", "stat": "Luck", "rarity": 0, "base": 1.0, "damage_typed": false})
	assert_eq(build.as_context()["luck"], 1, "context carries luck for the rarity roll")
	assert_almost_eq(build.as_context()["totals"]["Luck"], 1.0, 0.001, "totals carry non-damage stats")
```

`test_context_reports_current_totals` asserts the context `CardText.detail` reads: a Common damage card is 7.5, because `6 × 1.25 × 1`.

- [ ] **Step 2: Run and confirm failure**

Expected: FAIL — `BuildState` is not defined.

- [ ] **Step 3: Implement `game/progress/build_state.gd`**

```gdscript
extends RefCounted
class_name BuildState

var stats: Dictionary = {}
var ability_level := 1
var imbue := ""
var slots := 4
var ability_count := 1
var luck := 0

func stat_total(name: String) -> float:
	return float(stats.get(name, 0.0))

func apply(card: Dictionary) -> void:
	match card.get("kind", "stat"):
		"ability":
			if str(card.get("ability_id", "arcane_bolt")) != "arcane_bolt":
				return
			if card.has("new_level"):
				ability_level = int(card["new_level"])
			else:
				ability_level += Rarity.ability_levels(int(card.get("rarity", 0)))
			ability_level = mini(ability_level, 15)
		"imbue":
			if imbue == "":
				imbue = str(card.get("element", ""))
		_:
			var stat_name := str(card.get("stat", ""))
			if stat_name == "":
				return
			stats[stat_name] = stat_total(stat_name) + Rarity.value_for(card)
			if stat_name == "Luck":
				luck = int(stats[stat_name])

func as_context() -> Dictionary:
	var totals := {}
	for key in stats:
		totals[key] = stat_total(key)
	return {"stat_total": stat_total("Damage"), "totals": totals, "luck": luck,
		"ability_id": "arcane_bolt", "ability_level": ability_level,
		"ability_count": ability_count, "slots": slots, "imbue": imbue}
```

`BuildState.apply` prefers `new_level` when the card carries it and otherwise advances by the rolled rarity step. That fallback keeps hand-written test cards working, but the shipped deck must stamp both fields: `AutoPick` treats a card as a safe upgrade only when `replaces` matches the build's `ability_id` **and** `new_level` beats the build's `ability_level`. A card without `replaces` looks brand-new, so the safe-upgrade guard never sees it.

- [ ] **Step 4: Stamp the upgrade fields in `game/cards/card_deck.gd`**

Replace the `if level < 15:` block in `CardDeck.offers` with:

```gdscript
	if level < 15:
		var ability_card := _roll({"id": "ability_arcane_bolt", "kind": "ability", "ability_id": "arcane_bolt"}, luck, rng)
		ability_card["replaces"] = "arcane_bolt"
		ability_card["new_level"] = mini(level + Rarity.ability_levels(int(ability_card["rarity"])), 15)
		offers.append(ability_card)
		used_ids.append(ability_card["id"])
```

The card is rolled first so its rarity is known, then the stamp uses the same `Rarity.ability_levels` step `BuildState` would otherwise apply. The two numbers must agree: if the deck wrote a different level from the one the build would use, the level would jump by an amount the card never printed. The clamp is applied here too, so the number `AutoPick` compares is already legal.

- [ ] **Step 5: Run and confirm pass**

Expected: `TESTS 72 passed 0 failed`.

- [ ] **Step 6: Commit**

```bash
git add game/progress/build_state.gd game/cards/card_deck.gd game/tests/test_build_state.gd
git commit -m "feat: apply picked cards to build state with matching totals"
```

---

### Task 15: Snapshot codec and session model

**Files:**
- Create: `game/net/snapshot.gd`, `game/net/session_model.gd`
- Test: `game/tests/test_snapshot.gd`, `game/tests/test_session_model.gd`

**Interfaces:**
- Produces: `Snapshot.encode(state: Dictionary) -> PackedByteArray`, `Snapshot.decode(bytes: PackedByteArray) -> Dictionary` → `{"ok", "state", "error"}`.
- Produces: `SessionModel`: `var players: Array[int]`, `var picks: Dictionary`, `func add_player(id)`, `func remove_player(id)`, `func begin(offers_by_player: Dictionary)`, `func submit(id: int, card_index: int) -> bool`, `func resolved() -> bool`, `func take_picks() -> Dictionary`.

- [ ] **Step 1: Write the failing snapshot tests**

```gdscript
extends TestCase

func test_roundtrip() -> void:
	var state := {"tick": 42, "players": [{"id": 1, "x": 1.5, "z": -2.0, "hp": 90.0, "level": 4}], "enemies": [{"id": 7, "x": 3.0, "z": 3.0, "hp": 12.0}]}
	var decoded := Snapshot.decode(Snapshot.encode(state))
	assert_true(decoded["ok"], "ok")
	assert_eq(decoded["state"]["tick"], 42, "tick")
	assert_almost_eq(decoded["state"]["players"][0]["x"], 1.5, 0.001, "x")

func test_garbage_is_rejected_not_crashed() -> void:
	var decoded := Snapshot.decode(PackedByteArray([1, 2, 3]))
	assert_eq(decoded["ok"], false, "garbage rejected")
	assert_true(decoded["error"] != "", "error text")
	# Eight bytes of noise is exactly the minimum length, and on 4.7.2
	# `bytes_to_var` decodes it silently to `true` - so the type guard, not the
	# length guard, is what rejects it. Pin that specifically.
	assert_eq(Snapshot.decode(PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8]))["ok"], false, "noise is not a state")
	var oversized := PackedByteArray()
	oversized.resize(70000)
	var refused := Snapshot.decode(oversized)
	assert_eq(refused["ok"], false, "oversized refused")
	assert_eq(str(refused["error"]), "Buffer too large.", "the size guard speaks")

func test_empty_is_rejected() -> void:
	assert_eq(Snapshot.decode(PackedByteArray())["ok"], false, "empty")
```

- [ ] **Step 2: Write the failing session tests**

```gdscript
extends TestCase

func _session() -> SessionModel:
	var model := SessionModel.new()
	model.add_player(1)
	model.add_player(2)
	model.begin({})
	return model

func test_unresolved_until_both_pick() -> void:
	var model := _session()
	model.submit(1, 2)
	assert_eq(model.resolved(), false, "one of two")

func test_two_simultaneous_picks_resolve_once() -> void:
	var model := _session()
	model.submit(1, 0)
	model.submit(2, 1)
	assert_eq(model.resolved(), true, "resolved")
	assert_eq(model.take_picks().size(), 2, "both picks")
	assert_eq(model.take_picks().size(), 0, "consumed once")

func test_disconnect_resolves_the_pause() -> void:
	var model := _session()
	model.submit(1, 0)
	model.remove_player(2)
	assert_eq(model.resolved(), true, "host not stranded")

func test_duplicate_submit_is_ignored() -> void:
	var model := _session()
	model.submit(1, 0)
	model.submit(1, 1)
	assert_eq(model.picks[1], 0, "first pick wins")
	assert_eq(model.take_picks(), {}, "still waiting on player 2")
	model.submit(2, 2)
	assert_eq(model.take_picks()[1], 0, "first pick survives resolution")
```

- [ ] **Step 3: Run and confirm failure**

Expected: FAIL — `Snapshot` / `SessionModel` not defined.

- [ ] **Step 4: Implement both**

```gdscript
extends RefCounted
class_name Snapshot

const MAX_BYTES := 65536

static func encode(state: Dictionary) -> PackedByteArray:
	return var_to_bytes(state)

static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 8:
		return {"ok": false, "state": {}, "error": "Buffer too small."}
	if bytes.size() > MAX_BYTES:
		return {"ok": false, "state": {}, "error": "Buffer too large."}
	var state: Variant = bytes_to_var(bytes)
	if typeof(state) != TYPE_DICTIONARY:
		return {"ok": false, "state": {}, "error": "Not a state dictionary."}
	if not state.has("tick"):
		return {"ok": false, "state": {}, "error": "State has no tick."}
	var tick: Variant = state["tick"]
	if not (tick is int or tick is float):
		return {"ok": false, "state": {}, "error": "State tick is not a number."}
	return {"ok": true, "state": state, "error": ""}
```

`var_to_bytes` is Godot's tagged binary encoding, stable within a build — all the slice needs. Two guards exist because the decoder is fed bytes from another machine: a size ceiling (a peer must not be able to make the host allocate), and a numeric `tick` check (a Dictionary that merely *has* a `tick` key is not a snapshot). Probed fact: on 4.7.2 `bytes_to_var([1,2,3,4,5,6,7,8])` returns the boolean `true` with **no error line**, so the type check is doing real work and the length check cannot stand in for it. The file notes that a shipped build must fence the codec behind a protocol version once players can run different builds.

```gdscript
extends RefCounted
class_name SessionModel

var players: Array[int] = []
var picks: Dictionary = {}
var _pending := false

func add_player(id: int) -> void:
	if not players.has(id):
		players.append(id)

func remove_player(id: int) -> void:
	players.erase(id)
	picks.erase(id)

func begin(_offers_by_player: Dictionary) -> void:
	picks.clear()
	for id in players:
		picks[id] = -1
	_pending = true

func submit(id: int, card_index: int) -> bool:
	if not _pending or not picks.has(id) or int(picks[id]) != -1:
		return false
	picks[id] = card_index
	return true

func resolved() -> bool:
	if not _pending:
		return true
	for id in players:
		if int(picks.get(id, -1)) == -1:
			return false
	return true

func take_picks() -> Dictionary:
	if not _pending or not resolved():
		return {}
	var result := picks.duplicate()
	picks.clear()
	_pending = false
	return result
```

- [ ] **Step 5: Run and confirm pass**

Expected: `TESTS 79 passed 0 failed`.

- [ ] **Step 6: Commit**

```bash
git add game/net/snapshot.gd game/net/session_model.gd game/tests/test_snapshot.gd game/tests/test_session_model.gd
git commit -m "feat: add state codec and host session pick model"
```

---

#### Task 15 review round (m03837) - open defects to fix before Task 18

The code is correct; five tests can stay green with their guard deleted. Fix all of these inside the existing test
functions where stated, so the pinned total stays **82** (Task 17 already moved it from 79).

1. **Type guard cannot fail (I1).** The 8-byte assertion sits third in `test_garbage_is_rejected_not_crashed`; under the
   mutant `snapshot.gd:23 -> if false:` the body aborts at `state.has(...)` with two SCRIPT ERROR lines and the test
   still counts as passed. Move the 8-byte assertion into **its own test function** `test_eight_byte_noise_is_not_a_state`
   (one assertion, so a crash reads `ran no assertions`). Renumber nothing else.
2. **Decode boundaries (I2).** Pin every error string, not just the max one: `Buffer too small.` for 3 bytes and for
   empty; `Not a state dictionary.` for 8-byte noise; `State has no tick.` for `{"players": []}`;
   `State tick is not a number.` for `{"tick": "later"}`. Pin the boundary: a state that encodes to **exactly**
   `Snapshot.MAX_BYTES` decodes, and one byte more is refused with `Buffer too large.` (currently `>` vs `>=` survives).
   Deep-compare the round trip: `decoded["state"] == state` on a state with a nested array and a nested dictionary.
3. **SessionModel (I3).** After `submit(1, 0)` then `remove_player(2)`, assert `take_picks() == {1: 0}` and
   `not picks.has(2)` - a stale `{2: -1}` currently reaches the host unremarked. Assert `resolved()` is **true** on a
   fresh model and **true after** `take_picks()` (removing `_pending = false` survives today). Assert `submit(99, 0)`
   and `submit` before `begin` both return **false**.
4. **Negative pick (M1).** `submit(id, -1)` must return **false** (reject `card_index < 0` before the sentinel check);
   a client sending `-1` currently gets `true` and never resolves.
5. **Late join (I4).** `add_player` during a pending pause must add `picks[id] = -1` for the new player, so the pause can
   still resolve; assert it with `players [1,2] -> begin -> submit(1,0) -> add_player(3) -> submit(3,0)` then
   `resolved()` is true.
6. **Deferred to co-op phase 2, do not build now:** encode-side size guard (M2), protocol-version byte and schema
   validation (phase-2 section), rate-limiting decode failures (M3), host-side timeout for a player who never picks.

### Task 16: ENet transport and the handshake

**Files:**
- Create: `game/net/transport.gd`, `game/net/enet_transport.gd`, `game/tests/smoke_host.gd`, `game/tests/smoke_client.gd`
- Modify: `game/README.md`

**Interfaces:**
- Produces: `Transport` (RefCounted): `signal peer_joined(id)`, `signal peer_left(id)`, `signal failed(reason)`, `func host(port: int)`, `func join(ip: String, port: int)`, `func close()`, `func is_host() -> bool`.
- Produces: `EnetTransport.new()` implementing it.

Verified by two real processes, not the unit suite: two `ENetMultiplayerPeer`s in one `SceneTree` would fight over `get_multiplayer().multiplayer_peer`, and a test that fights the engine is worse than a check that runs the real thing.

- [ ] **Step 1: Write the smoke scripts**

`game/tests/smoke_host.gd`:

```gdscript
extends SceneTree

func _initialize() -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(9911, 3) != OK:
		printerr("HOST FAILED")
		quit(1)
		return
	get_multiplayer().multiplayer_peer = peer
	get_multiplayer().peer_connected.connect(func(id): print("PEER ", id, " JOINED"))
	get_multiplayer().peer_disconnected.connect(func(id): print("PEER ", id, " LEFT"))
	print("HOST READY 9911")
	await create_timer(8.0).timeout
	print("HOST DONE")
	quit(0)
```

`game/tests/smoke_client.gd`:

```gdscript
extends SceneTree

func _initialize() -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client("127.0.0.1", 9911) != OK:
		printerr("CLIENT FAILED")
		quit(1)
		return
	get_multiplayer().multiplayer_peer = peer
	get_multiplayer().connected_to_server.connect(func(): print("CLIENT CONNECTED"))
	print("CLIENT CONNECTING")
	await create_timer(4.0).timeout
	quit(0)
```

- [ ] **Step 2: Run both and watch the handshake work**

Start the host, then the client, in separate shells:

```powershell
& "D:\GameDev\bin\godot.cmd" --headless --path game --script res://tests/smoke_host.gd
& "D:\GameDev\bin\godot.cmd" --headless --path game --script res://tests/smoke_client.gd
```

Expected host output: `HOST READY 9911`, then `PEER 1 JOINED`, then `HOST DONE`. Expected client output: `CLIENT CONNECTING`, then `CLIENT CONNECTED`. If the client finishes without connecting, note the firewall prompt and retry.

- [ ] **Step 3: Implement the interface and the ENet body**

`game/net/transport.gd`:

```gdscript
extends RefCounted
class_name Transport

signal peer_joined(id: int)
signal peer_left(id: int)
signal failed(reason: String)

var _host := false

func host(_port: int) -> void:
	pass

func join(_ip: String, _port: int) -> void:
	pass

func close() -> void:
	pass

func is_host() -> bool:
	return _host
```

`game/net/enet_transport.gd`:

```gdscript
extends Transport
class_name EnetTransport

const MAX_PEERS := 4

func host(port: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(port, MAX_PEERS - 1) != OK:
		failed.emit("Could not host on port %d." % port)
		return
	var tree := Engine.get_main_loop() as SceneTree
	tree.get_multiplayer().multiplayer_peer = peer
	_connect(tree)
	_host = true

func join(ip: String, port: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(ip, port) != OK:
		failed.emit("Could not reach %s." % ip)
		return
	var tree := Engine.get_main_loop() as SceneTree
	tree.get_multiplayer().multiplayer_peer = peer
	_connect(tree)
	_host = false

# Signals are connected by name, not by lambda, so `is_connected` can guard the
# connection. A second `host()`/`join()` on the same tree otherwise logs
# "Signal 'peer_connected' is already connected" - a warning this project treats
# as a failure - and would double-emit `peer_joined`. The smoke test cannot catch
# that because it connects exactly once; Task 20's boot path may call twice.
func _connect(tree: SceneTree) -> void:
	if not tree.get_multiplayer().peer_connected.is_connected(_on_peer_connected):
		tree.get_multiplayer().peer_connected.connect(_on_peer_connected)
	if not tree.get_multiplayer().peer_disconnected.is_connected(_on_peer_left):
		tree.get_multiplayer().peer_disconnected.connect(_on_peer_left)
	if not tree.get_multiplayer().connected_to_server.is_connected(_on_connected):
		tree.get_multiplayer().connected_to_server.connect(_on_connected)
	if not tree.get_multiplayer().connection_failed.is_connected(_on_connection_failed):
		tree.get_multiplayer().connection_failed.connect(_on_connection_failed)
	if not tree.get_multiplayer().server_disconnected.is_connected(_on_server_lost):
		tree.get_multiplayer().server_disconnected.connect(_on_server_lost)

func _on_peer_connected(id: int) -> void:
	peer_joined.emit(id)

func _on_peer_left(id: int) -> void:
	peer_left.emit(id)

func _on_connected() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	peer_joined.emit(tree.get_multiplayer().get_unique_id())

func _on_connection_failed() -> void:
	failed.emit("No host answered.")

func _on_server_lost() -> void:
	peer_left.emit(1)

func close() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var api := tree.multiplayer
	if api.multiplayer_peer != null:
		api.multiplayer_peer.close()
	api.multiplayer_peer = null
	for connection in [
		[api.peer_connected, _on_peer_connected],
		[api.peer_disconnected, _on_peer_left],
		[api.connected_to_server, _on_connected],
		[api.connection_failed, _on_connection_failed],
		[api.server_disconnected, _on_server_lost],
	]:
		var sig: Signal = connection[0]
		if sig.is_connected(connection[1]):
			sig.disconnect(connection[1])
	_host = false
```

Two things a reader should not "simplify": the connection guard (a double `host()` would otherwise log an already-connected warning and emit `peer_joined` twice) and `close()` clearing `multiplayer_peer` before the app quits (a live peer at exit prints ENet shutdown errors). Neither is covered by the smoke test, which connects exactly once - that is exactly why they are written down.

Facts proved on this machine while Task 16 was built (do not re-derive, do not "simplify" back):

- `SceneTree` in 4.7.2 has **no `multiplayer` property**. `get_multiplayer()` is the only way to reach the API; a bare `multiplayer` identifier is a parse error in a `--script` `SceneTree` context. All snippets above use the getter for that reason.
- A joining client receives **both** `connected_to_server` **and** `peer_connected(1)`, and on loss both `peer_disconnected(1)` **and** `server_disconnected`. Any handler that emits a user-facing event must ignore `peer_connected`/`peer_disconnected` with `id == 1` when it is not the host, or every client event fires twice.
- Peer ids are random 32-bit values (`921556544`, `1430990402`), never 1-4. Never assume a small id; never assume the host's view of a client id equals that client's `get_unique_id()`.
- The host prints `PEER <id> LEFT` whenever the client exits inside the smoke window; that is correct, not a lost connection.


- [ ] **Step 4: Re-run the smoke test through the transport class**

Change `smoke_host.gd` and `smoke_client.gd` to use `EnetTransport` instead of raw `ENetMultiplayerPeer`. Expected output is unchanged, which proves the seam carries the same handshake.

- [ ] **Step 5: Document the two commands in `README.md`**

Port 9911, two-window instructions, the firewall note, and `RoomCode.encode("127.0.0.1", 9911)` as the code the host reads aloud.

- [ ] **Step 6: Commit**

```bash
git add game/net/transport.gd game/net/enet_transport.gd game/tests/smoke_host.gd game/tests/smoke_client.gd game/README.md
git commit -m "feat: add transport seam and ENet host/join handshake"
```

---

### Task 17: Host run loop and paused level-up

**Files:**
- Create: `game/net/run_host.gd`
- Test: `game/tests/test_run_host.gd`

**Interfaces:**
- Produces: `RunHost` (Node): `signal level_up_resolved`, `func attach(world: Node3D, clock: RunClock, model: SessionModel) -> void`, `func begin_level_up(offers_by_player: Dictionary) -> void`, `func handle_pick(id: int, index: int) -> void`, `func handle_player_left(id: int) -> void`.

- [ ] **Step 1: Write the failing tests**

```gdscript
extends TestCase

func _host() -> Array:
	var clock := RunClock.new()
	var model := SessionModel.new()
	model.add_player(1)
	model.add_player(2)
	var world := Node3D.new()
	var host := RunHost.new()
	host.attach(world, clock, model)
	host.add_child(world)
	return [host, clock]

func test_pause_freezes_the_clock() -> void:
	var pair := _host()
	var host: RunHost = pair[0]
	var clock: RunClock = pair[1]
	host.begin_level_up({})
	assert_true(clock.paused, "paused")
	clock.advance(1.0)
	assert_almost_eq(clock.time, 0.0, 0.001, "frozen")
	host.handle_pick(1, 0)
	host.handle_pick(2, 0)
	assert_eq(clock.paused, false, "resumed after both picked")
	host.free()

func test_resolution_happens_exactly_once() -> void:
	var pair := _host()
	var host: RunHost = pair[0]
	var resumes := [0]
	host.level_up_resolved.connect(func(): resumes[0] += 1)
	host.begin_level_up({})
	host.handle_pick(1, 0)
	host.handle_pick(2, 0)
	host.handle_pick(1, 1)
	host.handle_pick(2, 2)
	assert_eq(resumes[0], 1, "one resume")
	host.free()

func test_disconnect_mid_pause_resumes_the_run() -> void:
	var pair := _host()
	var host: RunHost = pair[0]
	var clock: RunClock = pair[1]
	host.begin_level_up({})
	host.handle_pick(1, 0)
	host.handle_player_left(2)
	assert_eq(clock.paused, false, "not stranded")
	host.free()
```

The host owns the world it attaches: `_host()` parents the `Node3D` to the `RunHost`, and each test frees the host, so the world goes with it. Freeing the host also releases the `RunHost` itself; a test suite that leaves `Node`s unparented leaks them for the whole process, and repeated runs of the same suite compound the leak.

- [ ] **Step 2: Run and confirm failure**

Expected: FAIL — `RunHost` is not defined.

- [ ] **Step 3: Implement `game/net/run_host.gd`**

```gdscript
extends Node
class_name RunHost

signal level_up_resolved

var world: Node3D
var clock: RunClock
var model: SessionModel
var _paused_for_level_up := false

func attach(new_world: Node3D, new_clock: RunClock, new_model: SessionModel) -> void:
	world = new_world
	clock = new_clock
	model = new_model

func begin_level_up(_offers_by_player: Dictionary) -> void:
	_paused_for_level_up = true
	model.begin(_offers_by_player)
	clock.pause()

func handle_pick(id: int, index: int) -> void:
	if not _paused_for_level_up:
		return
	if model.submit(id, index):
		_check_resolved()

func handle_player_left(id: int) -> void:
	model.remove_player(id)
	_check_resolved()

func _check_resolved() -> void:
	if not _paused_for_level_up or not model.resolved():
		return
	_paused_for_level_up = false
	model.take_picks()
	clock.resume()
	level_up_resolved.emit()
```

`_paused_for_level_up` is what makes the resolution happen once: without it, a late duplicate pick would call `take_picks()` again, get `{}`, and emit a second resume.

- [ ] **Step 4: Run and confirm pass**

Expected: `TESTS 82 passed 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/net/run_host.gd game/tests/test_run_host.gd
git commit -m "feat: add host loop with paused level-up resolution"
```

---

### Task 18: Combat wiring — the wizard kills things

**Files:**
- Create: `game/scenes/combat_wiring.gd`, `game/scenes/main.gd`
- Test: `game/tests/test_combat_wiring.gd`

`main.gd` is created here, not in Task 20: Task 19 modifies it and Task 20 adds the HUD to it, so it must exist first. This task gives it the run skeleton — the member declarations, `start_run`, `tick`, `on_enemy_died`, `kill_rate`, `cast_at` and `_nearest_enemy`. Task 19 adds `grant_xp`, `open_level_up` and `_apply_and_resume`; Task 20 adds the HUD, the arena scene, the `_ready` call, the 300 s stop and the ability-level sync. The three listings compose into one file, and Task 20 ends by printing the complete composed file.

**Interfaces:**
- Produces: `CombatWiring.resolve_hit(enemy: Node, base_damage: float, element: String, event_kind: String) -> Dictionary` → `{"damage": float, "statuses": Array[String]}`.
- Produces on `Main`: `signal run_finished`, `var ability: Ability`, `var clock: RunClock`, `var spawner: Spawner`, `var xp: XpPool`, `var build: BuildState`, `var player: CharacterBody3D`, `var kill_times: Array[float]`, `func start_run() -> void`, `func tick(delta: float) -> void`, `func on_enemy_died(position: Vector3) -> void`, `func kill_rate() -> float`, `func cast_at(origin: Vector3, target: Vector3, damage: float) -> void`.

`Ability.cast_fired` emits **positions** (`origin, target, damage`), not a node — that is the contract from Task 9, and keeping `Ability` free of scene references is what lets it stay testable. `Main` resolves the victim itself.

- [ ] **Step 1: Write the failing tests**

```gdscript
extends TestCase

func _enemy(hp := 100.0) -> Enemy:
	var enemy := Enemy.new()
	enemy.max_health = hp
	enemy.health = hp
	return enemy

func test_plain_hit_deals_raw_damage() -> void:
	var enemy := _enemy()
	var result := CombatWiring.resolve_hit(enemy, 10.0, "", "hit")
	assert_almost_eq(result["damage"], 10.0, 0.001, "raw")
	assert_almost_eq(enemy.health, 90.0, 0.001, "applied")
	enemy.free()

func test_light_hits_undead_harder() -> void:
	var enemy := _enemy()
	enemy.family = "undead"
	assert_almost_eq(CombatWiring.resolve_hit(enemy, 10.0, "Light", "hit")["damage"], 15.0, 0.001, "1.5x")
	enemy.free()

	# Lightning is a chain, not a multiplier: the struck enemy takes the full
	# hit and two neighbours within 6 m take 60% of it.
	var host := Node3D.new()
	Engine.get_main_loop().root.add_child(host)
	var struck := _enemy()
	host.add_child(struck)
	var first := _enemy()
	first.position = Vector3(1.0, 0.0, 0.0)
	host.add_child(first)
	var second := _enemy()
	second.position = Vector3(-1.0, 0.0, 0.0)
	host.add_child(second)
	var far := _enemy()
	far.position = Vector3(20.0, 0.0, 0.0)
	host.add_child(far)
	var result := CombatWiring.resolve_hit(struck, 10.0, "Lightning", "hit")
	assert_almost_eq(struck.health, 90.0, 0.001, "the struck enemy takes the full hit")
	assert_almost_eq(first.health, 94.0, 0.001, "first chain takes 60%")
	assert_almost_eq(second.health, 94.0, 0.001, "second chain takes 60%")
	assert_almost_eq(far.health, 100.0, 0.001, "outside six metres")
	assert_eq(result["statuses"].size(), 0, "no status")
	host.free()

func test_fire_applies_burn() -> void:
	var enemy := _enemy()
	var result := CombatWiring.resolve_hit(enemy, 10.0, "Fire", "hit")
	assert_eq(result["statuses"], ["burn"], "burn reported")
	assert_true(enemy.statuses.has("burn"), "burn on the enemy")
	enemy.free()

	# End to end: the build's imbue must travel through Ability.cast_fired into
	# Main.cast_at and out through resolve_hit. The literal-element assertions
	# above would keep passing even if the signal were never connected.
	var main := Main.new()
	Engine.get_main_loop().root.add_child(main)
	main.start_run()
	main.build.imbue = "Fire"
	var victim := _enemy()
	main.spawner.add_child(victim)
	main.ability.cast_fired.emit(Vector3.ZERO, victim.position, 10.0)
	assert_true(victim.statuses.has("burn"), "imbue reaches the hit through Main")
	main.free()

func test_lethal_hit_emits_died() -> void:
	var enemy := _enemy(5.0)
	Engine.get_main_loop().root.add_child(enemy)
	var died := [false]
	enemy.died.connect(func(_position): died[0] = true)
	CombatWiring.resolve_hit(enemy, 10.0, "", "hit")
	assert_eq(died[0], true, "died")

	# Death's execute threshold turns a survivable hit into a kill when the
	# post-hit fraction is below 10% of maximum health.
	var wounded := _enemy(100.0)
	Engine.get_main_loop().root.add_child(wounded)
	CombatWiring.resolve_hit(wounded, 91.0, "Death", "hit")
	assert_almost_eq(wounded.health, 0.0, 0.001, "executed below ten percent")
	await (Engine.get_main_loop() as SceneTree).process_frame
```

- [ ] **Step 2: Run and confirm failure**

Expected: FAIL — `CombatWiring` is not defined.

- [ ] **Step 3: Implement `game/scenes/combat_wiring.gd`**

```gdscript
extends RefCounted
class_name CombatWiring

const CHAIN_RADIUS := 6.0

static func resolve_hit(enemy: Node, base_damage: float, element: String, event_kind: String) -> Dictionary:
	var foe := enemy as Enemy
	var damage := base_damage
	var applied: Array[String] = []
	var rule: Dictionary = {}
	var family := "none"
	if foe != null:
		family = foe.family
	if element != "":
		damage *= ImbueEffects.damage_multiplier(element, event_kind, family)
		rule = ElementTable.effect(element, event_kind)
		for status in ImbueEffects.statuses(element, event_kind):
			applied.append(status)
			if foe != null:
				foe.apply_status(status, float(rule.get("duration", 3.0)), float(rule.get("damage", 0.0)))
	if foe != null:
		foe.take_damage(damage)
	if foe != null and element == "Lightning":
		var remaining := int(rule.get("chains", 0))
		var chain_damage := damage * float(rule.get("damage", 0.0))
		for other in _enemies_within(foe, CHAIN_RADIUS):
			if remaining <= 0:
				break
			remaining -= 1
			other.take_damage(chain_damage)
	elif foe != null and element == "Death":
		var threshold := float(rule.get("execute_threshold", 0.0))
		# One gate, so a boss/immune rule can land here without touching the
		# damage path.
		var executable := foe.health > 0.0 and foe.max_health > 0.0 and threshold > 0.0
		if executable and foe.health / foe.max_health < threshold:
			foe.take_damage(foe.health)
	return {"damage": damage, "statuses": applied}

static func _enemies_within(center: Enemy, radius: float) -> Array[Enemy]:
	var found: Array[Enemy] = []
	var parent := center.get_parent()
	if parent == null:
		return found
	var here := _position_of(center)
	for sibling in parent.get_children():
		var other := sibling as Enemy
		if other != null and other != center and _position_of(other).distance_to(here) <= radius:
			found.append(other)
	return found

static func _position_of(node: Node3D) -> Vector3:
	return node.global_position if node.is_inside_tree() else node.position
```

The status's **duration and damage-per-second come from `elements.json`**, not from constants here: Poison is 8 s at 2 dps, Fire 3 s at 4, while Acid and Ice carry a duration and no damage at all (their effect is armour reduction and slow, which the slice does not model yet). `rule.get("damage", 0.0)` is therefore correct for them, and a status whose data has no duration falls back to 3 s. Hard-coding 3 s / 4 dps would silently turn Poison into Fire and make the data file decorative.

Lightning and Death are the two elements whose effect is not a status, so they are the two a status-only resolver silently drops. Both read their numbers from `elements.json`: Lightning's `chains: 2` and `damage: 0.6` mean two further enemies within 6 m take 60% of the hit, and Death's `execute_threshold: 0.10` means a target the hit leaves below 10% of maximum health dies outright. `_enemies_within` searches the victim's parent rather than the whole scene because in this slice every enemy is a child of the spawner; a target with no parent has no neighbours, and the search is a bounded sibling scan rather than a physics query. That is enough for the vertical slice and keeps `CombatWiring` free of the scene tree.

- [ ] **Step 4: Create `game/scenes/main.gd`**

This is the whole file at the end of Task 18. Task 19 adds three functions and swaps the `xp.add` call for `grant_xp`; Task 20 adds the HUD, the `_finished` early return and 300 s branch, the `_ready` call and the ability-level sync. Everything else below survives unchanged to the final listing.

```gdscript
extends Node
class_name Main

signal run_finished

const PROJECTILE_SCENE := preload("res://combat/projectile.tscn")
const ENEMY_SCENE := preload("res://combat/enemy.tscn")
const WIZARD_SCENE := preload("res://player/wizard.tscn")
const RIG_SCENE := preload("res://player/camera_rig.tscn")
const ABILITY_RESOURCE := preload("res://ability/arcane_bolt.tres")

var clock := RunClock.new()
var spawner: Spawner = null
var xp := XpPool.new()
var build := BuildState.new()
var player: CharacterBody3D = null
var kill_times: Array[float] = []
var _finished := false
var ability: Ability = null
var screen: CardScreenModel = null
var rng := RandomNumberGenerator.new()
var rig: Node3D = null
var _rig_attached := false

func start_run() -> void:
	if spawner != null:
		return
	clock = RunClock.new()
	xp = XpPool.new()
	build = BuildState.new()
	kill_times.clear()
	_finished = false
	_rig_attached = false
	spawner = Spawner.new()
	spawner.enemy_scene = ENEMY_SCENE
	spawner.enemy_died.connect(on_enemy_died)
	add_child(spawner)
	player = WIZARD_SCENE.instantiate()
	add_child(player)
	rig = RIG_SCENE.instantiate()
	add_child(rig)
	ability = Ability.new()
	ability.definition = ABILITY_RESOURCE
	ability.cast_fired.connect(cast_at)
	add_child(ability)

func _process(delta: float) -> void:
	tick(delta)

func tick(delta: float) -> void:
	clock.advance(delta)
	if screen != null or player == null:
		return
	if not _rig_attached and player.is_inside_tree():
		_rig_attached = true
		rig.attach_to(player)
	spawner.tick(delta, kill_rate(), clock.paused, HpRamp.at(clock.time), player)
	player.move(Vector2(cos(clock.time * 0.4), sin(clock.time * 0.4)), delta)
	ability.origin = player.global_position if player.is_inside_tree() else player.position
	ability.tick(delta, spawner.get_children())

func kill_rate() -> float:
	var window := 5.0
	var recent := 0
	for stamp in kill_times:
		if clock.time - stamp <= window:
			recent += 1
	return float(recent) / window

func on_enemy_died(position: Vector3) -> void:
	kill_times.append(clock.time)
	xp.add(1.0)
	kill_times.assign(kill_times.filter(func(stamp): return clock.time - stamp <= 5.0))

func cast_at(origin: Vector3, target: Vector3, damage: float) -> void:
	var projectile: Projectile = PROJECTILE_SCENE.instantiate()
	add_child(projectile)
	projectile.launch(origin + Vector3.UP, target + Vector3.UP, damage)
	var victim := _nearest_enemy(target, 2.0)
	if victim != null:
		CombatWiring.resolve_hit(victim, damage, build.imbue, "hit")

func _nearest_enemy(where: Vector3, radius: float) -> Node:
	var best: Node = null
	var best_distance := radius
	for child in spawner.get_children():
		var foe := child as Enemy
		if foe != null:
			var at: Vector3 = foe.global_position if foe.is_inside_tree() else foe.position
			var distance: float = at.distance_to(where)
			if distance <= best_distance:
				best_distance = distance
				best = child
	return best
```

The `preload` constants exist so a cast is not a file access. The `start_run` guard makes the entry point idempotent: `_ready` (Task 20) and the tests both call it, and whichever runs first builds the run exactly once.

The camera attach is **deferred to the first tick**. `start_run` is called synchronously from `SceneTree._initialize` in the tests, and a node added in that same call still reports `is_inside_tree() == false`; `CameraRig.attach_to` reads `target.global_position` and calls `look_at`, both of which log `!is_inside_tree()` on an out-of-tree node, which this plan counts as a failure. Waiting for `player.is_inside_tree()` costs one idle tick and removes the whole class of test-only errors. `ability.origin` uses the same `is_inside_tree()` guard for the same reason, matching `Wizard.move` and `Ability._position_of`.

`kill_times.assign(kill_times.filter(...))` is deliberate: `Array.filter` returns an untyped `Array` on 4.7.2, and assigning that directly to an `Array[float]` aborts at runtime with a type error. `assign` copies the surviving floats into the typed array. The filter keeps `kill_rate` a five-second window without growing the array forever.

The hit is resolved against the enemy nearest the position `Ability` already chose, and the projectile is the visual. That keeps `Ability` scene-free and still makes a cast kill something. A real hit volume arrives with the next plan, when enemy ids travel over the network. Record the simplification in a comment: it is deliberate, not an accident. `_nearest_enemy` also uses the `is_inside_tree()` guard because enemies can be parented to the spawner but not yet inside the tree while the tests assemble a scene by hand.

`_finished` and `screen` are declared here even though Task 18 only reads `screen` and never writes `_finished`: `screen` is the guard that keeps the run frozen while Task 19's card screen is open, and `_finished` is the latch Task 20's 300 s branch flips.

- [ ] **Step 5: Run and confirm pass**

Expected: `TESTS 86 passed 0 failed`.

- [ ] **Step 6: Commit**

```bash
git add game/scenes/combat_wiring.gd game/scenes/main.gd game/tests/test_combat_wiring.gd
git commit -m "feat: wire ability casts through imbue-aware damage"
```

---

### Task 19: The level-up flow

**Files:**
- Modify: `game/scenes/main.gd`
- Test: `game/tests/test_level_up_flow.gd`

**Interfaces:**
- Produces on `Main`: `var screen: CardScreenModel`, `var rng: RandomNumberGenerator`, `func grant_xp(amount: float) -> void`, `func open_level_up() -> void`.

The model is what makes this task testable headlessly, but `open_level_up` must also instantiate the real `card_screen.tscn`: a model with no scene leaves the shipped game paused with no UI and no auto-pick, which is a permanent softlock. The view is thin — it ticks the model and forwards clicks — and `Main` keeps both the apply and the unpause.

- [ ] **Step 1: Write the failing tests**

```gdscript
extends TestCase

func _main() -> Node:
	Engine.get_main_loop().paused = false
	var main: Node = load("res://scenes/main.gd").new()
	Engine.get_main_loop().root.add_child(main)
	main.start_run()
	return main

func test_level_up_pauses_and_opens_a_screen() -> void:
	var main := _main()
	main.grant_xp(10.0)
	assert_true(main.screen != null, "screen open")
	var view := false
	for child in main.get_children():
		if child is CardScreen:
			view = true
	assert_true(view, "card_screen.tscn is instantiated, not just the model")
	assert_eq(Engine.get_main_loop().paused, true, "paused")
	Engine.get_main_loop().paused = false
	main.queue_free()

func test_pick_applies_and_resumes_once() -> void:
	var main := _main()
	var before: int = main.build.ability_level
	main.grant_xp(10.0)
	main.screen.choose(0)
	assert_eq(Engine.get_main_loop().paused, false, "resumed")
	assert_true(main.build.ability_level > before, "ability upgraded")
	assert_eq(main.screen, null, "screen cleared")
	main.queue_free()
```

- [ ] **Step 2: Run and confirm failure**

Expected: FAIL — `grant_xp` is not a function on `Main`.

- [ ] **Step 3: Implement the flow in `game/scenes/main.gd`**

```gdscript
const CARD_SCREEN_SCENE := preload("res://ui/card_screen.tscn")

func grant_xp(amount: float) -> void:
	if xp.add(amount) > 0 and screen == null:
		open_level_up()

func open_level_up() -> void:
	var context := build.as_context()
	screen = CardScreenModel.new()
	screen.open(CardDeck.offers(context, rng), context)
	screen.picked.connect(_apply_and_resume)
	screen.timed_out.connect(_apply_and_resume)
	var view: CardScreen = CARD_SCREEN_SCENE.instantiate()
	add_child(view)
	view.bind(screen)
	(Engine.get_main_loop() as SceneTree).paused = true

func _apply_and_resume(card: Dictionary) -> void:
	if not card.is_empty():
		build.apply(card)
	screen = null
	(Engine.get_main_loop() as SceneTree).paused = false
```

`CARD_SCREEN_SCENE` goes beside the other preloads; `screen` and `rng` were declared in Task 18 and are not re-declared here. Replace the `xp.add(1.0)` call in `on_enemy_died` with `grant_xp(1.0)`. The `if screen != null or player == null` guard already sits at the top of `tick`, so no edit is needed there: opening a screen makes `screen` non-null, and `_apply_and_resume` clears it.

The view is instantiated **before** the tree is paused and bound before the first frame, so its `_process` never sees a null model. `CardScreen` sets `PROCESS_MODE_ALWAYS` in its own scene; without that, the 30 s auto-pick would never tick in a paused tree and the run would never resume. `Main` owns applying and unpausing; the view owns only the timer and click forwarding. Task 20 must not create a second card screen — this is the one and only instance.

- [ ] **Step 4: Run and confirm pass**

Expected: `TESTS 88 passed 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/scenes/main.gd game/tests/test_level_up_flow.gd
git commit -m "feat: add paused level-up flow that applies the picked card"
```

---

### Task 20: Arena, HUD and the 5:00 slice end

**Files:**
- Create: `game/scenes/arena.tscn`, `game/ui/hud.tscn`, `game/ui/hud.gd`, `game/tests/boot_check.gd`
- Modify: `game/scenes/main.gd` (HUD binding, `_ready`, 300 s stop, ability-level sync)
- Test: `game/tests/test_slice_flow.gd`

**Interfaces:**
- Produces: `Main` (Node): `signal run_finished`, `var clock: RunClock`, `var spawner: Spawner`, `var xp: XpPool`, `var build: BuildState`, `var player: CharacterBody3D`, `var ability: Ability`, `func _ready() -> void`, `func start_run() -> void`, `func tick(delta: float) -> void`, `func on_enemy_died(position: Vector3) -> void`, `func kill_rate() -> float`, `func cast_at(origin: Vector3, target: Vector3, damage: float) -> void`.
- Produces: `Hud`: `func bind(clock: RunClock, xp: XpPool, player: Node3D) -> void`.

This task ends by printing the **complete composed `main.gd`** (Tasks 18 + 19 + 20). That listing is the integration contract: if the arena boots, it is because that exact file parses and starts a run.

- [ ] **Step 1: Write the failing tests**

```gdscript
extends TestCase

func test_run_finishes_at_five_minutes() -> void:
	var main: Node = load("res://scenes/main.gd").new()
	Engine.get_main_loop().root.add_child(main)
	main.start_run()
	var finished := [false]
	main.run_finished.connect(func(): finished[0] = true)
	main.build.ability_level = 5
	main.tick(0.016)
	assert_eq(main.ability.level, 5, "the build is the source of truth for ability level")
	main.clock.time = RunClock.SLICE_END - 0.05
	main.clock.advance(0.2)
	main.tick(0.2)
	await (Engine.get_main_loop() as SceneTree).process_frame
	assert_true(finished[0], "run finished")
	main.queue_free()

func test_kill_grants_xp() -> void:
	var main: Node = load("res://scenes/main.gd").new()
	Engine.get_main_loop().root.add_child(main)
	main.start_run()
	main.on_enemy_died(Vector3.ZERO)
	assert_almost_eq(main.xp.experience, 1.0, 0.001, "one xp")
	main.queue_free()
```

- [ ] **Step 2: Run and confirm failure**

Expected: FAIL — `main.ability.level` stays 1 after `build.ability_level = 5` (the build-to-ability sync is missing) and `run_finished` never fires at `SLICE_END` (the 300 s branch is missing).

- [ ] **Step 3: Add the HUD**

`game/ui/hud.gd`:

```gdscript
extends Control
class_name Hud

@onready var clock_label: Label = $Clock
@onready var level_label: Label = $Level
@onready var xp_bar: ProgressBar = $Xp
@onready var frames_label: Label = $Frames

var clock: RunClock = null
var xp: XpPool = null
var player: Node3D = null

func bind(new_clock: RunClock, new_xp: XpPool, new_player: Node3D) -> void:
	clock = new_clock
	xp = new_xp
	player = new_player

func _process(_delta: float) -> void:
	if clock == null or xp == null:
		return
	clock_label.text = "%d:%02d" % [int(clock.time) / 60, int(clock.time) % 60]
	level_label.text = "Level %d" % xp.level
	xp_bar.max_value = XpPool.xp_to_next(xp.level)
	xp_bar.value = xp.experience
	frames_label.visible = OS.is_debug_build()
	if frames_label.visible:
		frames_label.text = "%d fps" % Engine.get_frames_per_second()
```

`game/ui/hud.tscn` is a `Control` root named `Hud` (full rect, `mouse_filter = MOUSE_FILTER_IGNORE`) with the script `res://ui/hud.gd` and four children named exactly `Clock`, `Level`, `Xp`, `Frames`: two `Label`s, a `ProgressBar` (`show_percentage = false`), and one more `Label` bottom-right. The names matter — the `@onready` paths bind them.

The HUD only reads. It never grants XP and never opens the card screen; Task 19 owns both. The `_process` guard is not paranoia: `bind` is called after `add_child`, so the first `_process` of the HUD can run before `start_run` reaches the bind.

- [ ] **Step 4: Complete `game/scenes/main.gd`**

This is the whole file after Task 20 — Tasks 18, 19 and 20 composed. Replace the Task 18 listing with this one; there is no second copy of the file.

```gdscript
extends Node
class_name Main

signal run_finished

const PROJECTILE_SCENE := preload("res://combat/projectile.tscn")
const ENEMY_SCENE := preload("res://combat/enemy.tscn")
const WIZARD_SCENE := preload("res://player/wizard.tscn")
const RIG_SCENE := preload("res://player/camera_rig.tscn")
const ABILITY_RESOURCE := preload("res://ability/arcane_bolt.tres")
const CARD_SCREEN_SCENE := preload("res://ui/card_screen.tscn")
const HUD_SCENE := preload("res://ui/hud.tscn")

var clock := RunClock.new()
var spawner: Spawner = null
var xp := XpPool.new()
var build := BuildState.new()
var player: CharacterBody3D = null
var kill_times: Array[float] = []
var _finished := false
var ability: Ability = null
var screen: CardScreenModel = null
var rng := RandomNumberGenerator.new()
var rig: Node3D = null
var _rig_attached := false

func _ready() -> void:
	start_run()

func start_run() -> void:
	if spawner != null:
		return
	clock = RunClock.new()
	xp = XpPool.new()
	build = BuildState.new()
	kill_times.clear()
	_finished = false
	_rig_attached = false
	spawner = Spawner.new()
	spawner.enemy_scene = ENEMY_SCENE
	spawner.enemy_died.connect(on_enemy_died)
	add_child(spawner)
	player = WIZARD_SCENE.instantiate()
	add_child(player)
	rig = RIG_SCENE.instantiate()
	add_child(rig)
	var hud: Hud = HUD_SCENE.instantiate()
	add_child(hud)
	hud.bind(clock, xp, player)
	ability = Ability.new()
	ability.definition = ABILITY_RESOURCE
	ability.cast_fired.connect(cast_at)
	add_child(ability)

func _process(delta: float) -> void:
	tick(delta)

func tick(delta: float) -> void:
	if _finished:
		return
	clock.advance(delta)
	if clock.time >= RunClock.SLICE_END:
		_finished = true
		run_finished.emit()
		return
	if screen != null or player == null:
		return
	if not _rig_attached and player.is_inside_tree():
		_rig_attached = true
		rig.attach_to(player)
	spawner.tick(delta, kill_rate(), clock.paused, HpRamp.at(clock.time), player)
	player.move(Vector2(cos(clock.time * 0.4), sin(clock.time * 0.4)), delta)
	ability.level = build.ability_level
	ability.origin = player.global_position if player.is_inside_tree() else player.position
	ability.tick(delta, spawner.get_children())

func kill_rate() -> float:
	var window := 5.0
	var recent := 0
	for stamp in kill_times:
		if clock.time - stamp <= window:
			recent += 1
	return float(recent) / window

func on_enemy_died(position: Vector3) -> void:
	kill_times.append(clock.time)
	grant_xp(1.0)
	kill_times.assign(kill_times.filter(func(stamp): return clock.time - stamp <= 5.0))

func grant_xp(amount: float) -> void:
	if xp.add(amount) > 0 and screen == null:
		open_level_up()

func open_level_up() -> void:
	var context := build.as_context()
	screen = CardScreenModel.new()
	screen.open(CardDeck.offers(context, rng), context)
	screen.picked.connect(_apply_and_resume)
	screen.timed_out.connect(_apply_and_resume)
	var view: CardScreen = CARD_SCREEN_SCENE.instantiate()
	add_child(view)
	view.bind(screen)
	(Engine.get_main_loop() as SceneTree).paused = true

func _apply_and_resume(card: Dictionary) -> void:
	if not card.is_empty():
		build.apply(card)
	screen = null
	(Engine.get_main_loop() as SceneTree).paused = false

func cast_at(origin: Vector3, target: Vector3, damage: float) -> void:
	var projectile: Projectile = PROJECTILE_SCENE.instantiate()
	add_child(projectile)
	projectile.launch(origin + Vector3.UP, target + Vector3.UP, damage)
	var victim := _nearest_enemy(target, 2.0)
	if victim != null:
		CombatWiring.resolve_hit(victim, damage, build.imbue, "hit")

func _nearest_enemy(where: Vector3, radius: float) -> Node:
	var best: Node = null
	var best_distance := radius
	for child in spawner.get_children():
		var foe := child as Enemy
		if foe != null:
			var at: Vector3 = foe.global_position if foe.is_inside_tree() else foe.position
			var distance: float = at.distance_to(where)
			if distance <= best_distance:
				best_distance = distance
				best = child
	return best
```

`_ready` is what makes the shipped arena run: before this task nothing called `start_run`, so the scene would sit empty forever. The guard inside `start_run` keeps it idempotent — `_ready` and the tests both call it, and whichever lands first builds the run once.

The HUD is created after the player and rig, then bound once. It reads the same `clock` and `xp` objects the run mutates, so there is no per-frame copy to keep in sync.

`tick` starts with `if _finished: return`. Without that line the finish branch only skips the rest of *that* tick: the clock would keep advancing, the spawner would keep spawning, the player would keep moving and the ability would keep casting after the 5:00 siren. The latch stops all four, and `run_finished` is emitted exactly once.

`ability.level = build.ability_level` is set before every `ability.tick`. `Ability` owns a `level` property and uses it for damage, but nothing else writes it; the build is the source of truth. Skip this line and an ability card raises `build.ability_level` while the damage stays at level 1 forever.

The camera attach stays deferred to the first tick, and `ability.origin` keeps the `is_inside_tree()` guard, for the reason stated in Task 18: tests assemble the run synchronously inside `SceneTree._initialize`, where a just-added child can still report `is_inside_tree() == false`, and `CameraRig.attach_to` reads `target.global_position` and calls `look_at`.

Task 19's `open_level_up` remains the only place a `CardScreen` is instantiated; this task adds no second one. `kill_times.assign(...)` stays as Task 18 wrote it because `Array.filter` returns an untyped `Array` on 4.7.2.

- [ ] **Step 5: Create the arena scene and the boot probe**

`game/scenes/arena.tscn` is a `Node3D` root named `Arena` with the script `res://scenes/main.gd`. It has no other nodes: `_ready` starts the run and `start_run` builds the player, rig, HUD, spawner and ability. `game/project.godot` already points `run/main_scene` at this file.

`game/tests/boot_check.gd`:

```gdscript
extends SceneTree

func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/arena.tscn")
	if packed == null:
		print("BOOT FAILED arena.tscn did not load")
		quit(1)
		return
	var arena := packed.instantiate()
	root.add_child(arena)
	await process_frame
	var player = arena.get("player")
	var ability = arena.get("ability")
	var spawner = arena.get("spawner")
	var ok: bool = player != null and ability != null and spawner != null
	print("BOOT %s player=%s ability=%s spawner=%s" % [
		"OK" if ok else "FAILED", player != null, ability != null, spawner != null,
	])
	quit(0 if ok else 1)
```

One frame is enough for `_ready` on the arena to run and for the members to be assigned. The probe reads `player`, `ability` and `spawner` by name rather than trusting the exit code: a process can survive a scene whose script never started, which is exactly the empty-arena failure this check exists to catch.

- [ ] **Step 6: Run and confirm pass**

Expected: `TESTS 90 passed 0 failed`.

- [ ] **Step 7: Boot the game headlessly**

Run: `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/boot_check.gd`
Expected: the line `BOOT OK player=true ability=true spawner=true`, exit 0, and no `ERROR` or `SCRIPT ERROR` lines.

This replaces the old `--quit-after 120` check. That check only proved the process stayed alive for two minutes; an arena with no player, no ability and no spawner also exits 0. The probe asserts the run actually assembled.

Update the boot-check line in `README.md` to this command while you are here; the Task 1 README step predates the probe. The README edit rides with this commit and needs no test.

- [ ] **Step 8: Commit**

```bash
git add game/scenes/ game/ui/ game/tests/test_slice_flow.gd game/tests/boot_check.gd README.md
git commit -m "feat: assemble arena, HUD and the 5:00 slice end"
```

---

## Out of scope for this plan (deliberately)

The meta shop, quests, class unlocks, the other nine classes, the 44 recipes' content, scrolls, maps 2–3, bosses, the three-ability card draft and the 4-player path. Each has a home in the spec and `HANDOFF.md`; none can be validated before the feel and the co-op loop are.

## Manual checks before calling the slice done

1. Two clients, one host, both at 60 fps with 60 enemies, on the dev machine.
2. Ability reaches level 10; all eight imbues forced with the debug key and watched once each.
3. Card screen: face reads at a glance, detail reads on hover and on pad focus; the 30 s auto-pick never hands out a downgrade.
4. Host Alt-F4 mid level-up: the client returns to the menu with no hang.
5. Clock reaches 5:00 and the run ends exactly once.
