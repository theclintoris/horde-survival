# Co-op Guest Build Mirror Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Make a co-op guest's own spell bar, spell levels and imbue suffix show the cards the host actually landed on that guest's member.

**Architecture:** A reliable `build` wire frame carries one member's ability rows (id, aspect ranks, imbues) from the host to its peer, sent once per change and once on join. The guest loads the rows into its local build of that member and runs the same `_sync_member` path a local card uses, so the bar and derived levels refresh without touching host authority.

**Tech Stack:** Godot 4.7.2 GDScript, the repo's own `TestCase` suite (`game/tests/run_all.gd`).

**Spec:** `docs/superpowers/specs/2026-11-27-coop-port-forward-design.md` (section "Amendment (2026-11-28): the guest's own build").

## Global Constraints

- Suite command: `& "D:\GameDev\bin\godot.cmd" --headless --path game --script res://tests/run_all.gd`; gate on the `TESTS %d passed %d failed` line and `0 failed`. Kill stale `godot*` processes first or the suite hangs.
- Baseline suite is **605 passed 0 failed**.
- Every wire message carries a numeric `tick` (`Snapshot.decode` rejects a tickless frame).
- Test methods take no parameters; `TestCase` helpers are `assert_eq`, `assert_true`, `assert_almost_eq`.
- `BuildState` validates arrivals: at most `slots` rows, each with a non-empty string `ability_id`, aspect keys limited to `Aspects.is_known` with finite non-negative integer ranks; a malformed payload leaves the build untouched.
- Only a guest applies a `build` frame, and only one naming its own member.

## Review Focus

- A hostile or truncated `build` frame must never blank or enlarge a guest's build (validate then replace only on success).
- A build frame naming the host's member, or a duplicate arriving after the guest already has it, must be a no-op.
- The guest's bar must read the *same* level the host computes (rank-derived, `1 + ranks`), never a stale cached level.
- A member with an empty ability list must never reach `_sync_member` (it indexes `abilities[0]`).
- Two different rows with the same spell id must not create two instances of that spell on the guest.

---

### Task 1: The frame and the loader

**Files:**
- Modify: `game/net/coop_protocol.gd:66-73`
- Modify: `game/progress/build_state.gd` (append after `as_context`)
- Test: `game/tests/test_coop_build.gd` (create)

**Interfaces:**
- Produces: `CoopProtocol.build_message(player: int, abilities: Array, tick: float) -> Dictionary` returning `{"kind": KIND_BUILD, "tick", "player", "abilities"}`.
- Produces: `BuildState.ability_rows() -> Array` and `BuildState.load_abilities(rows: Array) -> bool`.
- Consumes: `Aspects.is_known(aspect: String) -> bool`.

- [ ] **Step 1: Write the failing tests**

```gdscript
extends TestCase

func test_a_build_message_round_trips() -> void:
	var rows := [{"ability_id": "mace", "aspects": {"strength": 3}, "imbue": "Fire", "second_imbue": ""}]
	var decoded := CoopProtocol.decode(CoopProtocol.encode(CoopProtocol.build_message(2, rows, 12.5)))
	assert_true(bool(decoded.get("ok", false)), "the frame decodes")
	var message: Dictionary = decoded.get("state", {})
	assert_eq(CoopProtocol.kind_of(message), CoopProtocol.KIND_BUILD, "a build frame")
	assert_eq(int(message.get("player", 0)), 2, "for the guest member")
	assert_eq((message.get("abilities", []) as Array).size(), 1, "one row")

func test_loading_rows_replaces_the_build() -> void:
	var build := BuildState.new()
	assert_true(build.load_abilities([
		{"ability_id": "mace", "aspects": {"strength": 3, "reach": 1}, "imbue": "Fire"},
		{"ability_id": "mend", "aspects": {"strength": 2}, "imbue": ""},
	]), "the rows load")
	assert_eq(build.abilities.size(), 2, "two spells")
	assert_eq(build.level_of("mace"), 5, "three strength and one reach make level five")
	assert_eq(build.rank_of("mend", "strength"), 2, "mend's strength")
	assert_eq(str(build.abilities[0].get("imbue", "")), "Fire", "the imbue travels")

func test_a_bad_row_leaves_the_build_alone() -> void:
	var build := BuildState.new()
	build.load_abilities([{"ability_id": "mace", "aspects": {"strength": 2}}])
	assert_eq(build.load_abilities([]), false, "no rows is not a build")
	assert_eq(build.load_abilities([{"aspects": {"strength": 9}}]), false, "a row without an id")
	assert_eq(build.abilities.size(), 1, "the previous build survives")
	assert_eq(build.rank_of("mace", "strength"), 2, "and keeps its ranks")

func test_unknown_aspects_and_bad_ranks_are_dropped() -> void:
func test_unknown_aspects_and_bad_ranks_are_dropped() -> void:
	var build := BuildState.new()
	build.load_abilities([{"ability_id": "mace", "aspects": {"strength": 2, "banana": 3, "speed": -4, "reach": "x"}}])
	assert_eq(build.rank_of("mace", "strength"), 2, "a real rank")
	assert_eq(build.rank_of("mace", "banana"), 0, "an unknown aspect")
	assert_eq(build.rank_of("mace", "speed"), 0, "a negative rank")
	assert_eq(build.rank_of("mace", "reach"), 0, "a non-numeric rank")
```

- [ ] **Step 2: Run the suite and watch it fail**

Run the suite command. Expected: `TESTS` with failures for the missing `build_message`, `load_abilities` and `ability_rows`.

- [ ] **Step 3: Implement**

`CoopProtocol`:

```gdscript
static func build_message(player: int, abilities: Array, tick: float) -> Dictionary:
	return {"kind": KIND_BUILD, "tick": tick, "player": player, "abilities": abilities}
```

`BuildState`:

```gdscript
## The wire shape of this build: what a peer needs to draw the same bar.
func ability_rows() -> Array:
	var rows: Array = []
	for entry in abilities:
		var e: Dictionary = entry
		rows.append({
			"ability_id": str(e.get("ability_id", "")),
			"aspects": (e.get("aspects", {}) as Dictionary).duplicate(),
			"imbue": str(e.get("imbue", "")),
			"second_imbue": str(e.get("second_imbue", "")),
		})
	return rows

## Replaces the build from a peer's rows. Anything malformed aborts the whole
## load so a truncated frame cannot empty or corrupt a working build.
func load_abilities(rows: Array) -> bool:
	var next: Array = []
	for raw in rows:
		if next.size() >= slots:
			break
		if not (raw is Dictionary):
			return false
		var entry: Dictionary = raw
		var id := str(entry.get("ability_id", ""))
		if id.is_empty():
			return false
		var ranks := {}
		var source: Variant = entry.get("aspects", {})
		if source is Dictionary:
			for key in (source as Dictionary).keys():
				var aspect := str(key)
				if not Aspects.is_known(aspect):
					continue
				var value: Variant = (source as Dictionary)[key]
				if not (value is int or value is float):
					continue
				if not is_finite(float(value)):
					continue
				var rank := int(value)
				if rank <= 0:
					continue
				ranks[aspect] = rank
		next.append({
			"ability_id": id,
			"aspects": ranks,
			"imbue": str(entry.get("imbue", "")),
			"second_imbue": str(entry.get("second_imbue", "")),
		})
	if next.is_empty():
		return false
	abilities = next
	imbue = str((next[0] as Dictionary).get("imbue", ""))
	return true
```

- [ ] **Step 4: Run the suite and confirm 608 passed 0 failed**

- [ ] **Step 5: Commit**

`feat: carry a player's build between the peers`

---

### Task 2: The host sends it

**Files:**
- Modify: `game/scenes/main.gd` (`_apply_card_for` :2196-2204, `spawn_guest_body` :577, `rejoin_guest_body` :613)
- Test: `game/tests/test_coop_build.gd` (extend)

**Interfaces:**
- Produces: `Main._send_member_build(member: PartyMember) -> void` — no-op when there is no host transport or the member is local.
- Consumes: `BuildState.ability_rows()`, `CoopProtocol.build_message`, `CoopHost.transport`.

- [ ] **Step 1: Write the failing test**

```gdscript
func test_the_host_sends_the_guest_build_after_a_card() -> void:
	var main := _host_run()          # Main.new(), start_run("wizard"), spawn_guest_body(2, "cleric")
	var transport := RecordingTransport.new()
	transport.local_id = 1
	var host := CoopHost.new()
	host.attach(transport)
	main.coop_host = host
	main._apply_card_for(main.party.member(2), {"kind": "learn", "ability_id": "mend", "rarity": 0, "new_level": 1})
	var frame := _last_build_frame(transport)
	assert_true(not frame.is_empty(), "a build frame went out")
	assert_eq(int(frame.get("player", 0)), 2, "for the guest")
	assert_eq((frame.get("abilities", []) as Array).size() >= 1, true, "with the guest's rows")
```

`_last_build_frame(transport)` decodes `transport.reliable` from the end and returns the first `KIND_BUILD` frame.

- [ ] **Step 2: Run the suite and watch it fail** (no frame on the wire)

- [ ] **Step 3: Implement**

```gdscript
## Tells a remote member's peer what its build now is. Called once per card and
## once on join; the guest renders from it, so it must never be dropped.
func _send_member_build(member: PartyMember) -> void:
	if member == null or member.build == null:
		return
	if coop_host == null or coop_host.transport == null:
		return
	if member == _local_member():
		return
	var message := CoopProtocol.build_message(member.id, member.build.ability_rows(), clock.time)
	coop_host.transport.send(0, CoopProtocol.encode(message))
```

Call `_send_member_build(member)` at the end of `_apply_card_for`, and after the member is created in `spawn_guest_body`/`rejoin_guest_body`.

- [ ] **Step 4: Run the suite, confirm 609 passed 0 failed**

- [ ] **Step 5: Commit** `feat: mirror a guest's build from the host`

---

### Task 3: The guest applies it

**Files:**
- Modify: `game/net/coop_guest.gd` (after `on_forced`, :396-406)
- Modify: `game/scenes/main.gd` (`_on_coop_message` :294-321, plus `_load_member_build`)
- Test: `game/tests/test_coop_build.gd` (extend)

**Interfaces:**
- Produces: `CoopGuest.on_build(main_node: Main, message: Dictionary) -> bool` and `Main._load_member_build(id: int, rows: Array) -> bool`.
- Consumes: `BuildState.load_abilities`, `Main._sync_member`.

- [ ] **Step 1: Write the failing tests**

```gdscript
func test_the_guest_bar_follows_the_host_build() -> void:
	var main := _guest_run()         # remote = true, start_run("cleric"), local member id 2
	var rows := [
		{"ability_id": "mace", "aspects": {"strength": 3}, "imbue": ""},
		{"ability_id": "mend", "aspects": {"strength": 2}, "imbue": ""},
	]
	var frame := CoopProtocol.build_message(2, rows, 10.0)
	assert_true(main.guest.on_build(main, frame), "the guest takes its build")
	assert_eq(main.abilities.size(), 2, "two live spells")
	assert_eq(main.abilities[0].level, 4, "mace shows level four")
	assert_eq(main.abilities[1].level, 3, "mend shows level three")
	assert_true(main._ability_line().begins_with("Mace 4"), "the bar reads the new level")

func test_a_build_for_someone_else_is_ignored() -> void:
	var main := _guest_run()
	var before := main._ability_line()
	var frame := CoopProtocol.build_message(1, [{"ability_id": "arcane_bolt", "aspects": {"strength": 5}}], 10.0)
	assert_eq(main.guest.on_build(main, frame), false, "the host's member is not mine")
	assert_eq(main._ability_line(), before, "the bar did not move")

func test_a_host_never_applies_a_build() -> void:
	var main := _host_run()
	var frame := CoopProtocol.build_message(2, [{"ability_id": "mend", "aspects": {"strength": 5}}], 10.0)
	assert_eq(main.guest.on_build(main, frame), false, "a host has no guest half")
```

- [ ] **Step 2: Run the suite and watch it fail**

- [ ] **Step 3: Implement**

`CoopGuest`:

```gdscript
## The host's copy of this guest's build: same rows, same derived levels. This is
## display-only — the host still owns every cast this body makes.
func on_build(main_node: Main, message: Dictionary) -> bool:
	if main_node == null or CoopProtocol.kind_of(message) != CoopProtocol.KIND_BUILD:
		return false
	var player: Variant = message.get("player")
	if not CoopProtocol.is_number(player) or int(player) != _my_id():
		return false
	var rows: Variant = message.get("abilities")
	if not (rows is Array) or (rows as Array).is_empty():
		return false
	return main_node._load_member_build(int(player), rows as Array)
```

`Main`:

```gdscript
## Loads a peer's build into this machine's member and rebuilds its live spells.
## The local-member check is what keeps a host from rendering someone else's kit.
func _load_member_build(id: int, rows: Array) -> bool:
	if party == null or rows.is_empty():
		return false
	var member := party.member(id)
	if member == null or member.build == null or member != _local_member():
		return false
	if not member.build.load_abilities(rows):
		return false
	_sync_member(member)
	return true
```

Route it in `_on_coop_message`:

```gdscript
		CoopProtocol.KIND_BUILD:
			if remote and guest != null:
				guest.on_build(self, msg)
```

- [ ] **Step 4: Run the suite, confirm 612 passed 0 failed**

- [ ] **Step 5: Commit** `feat: show a guest the build the host holds`

---

### Task 4: Docs and build

- [ ] Update `CODEX_HANDOFF.md` header (sha, suite count) and `docs/testing-results.csv` with the new row.
- [ ] Rebuild `builds/windows/HordeSurvival.exe` with `godot.cmd --headless --path game --export-release "Windows Desktop" <abs path>`.
- [ ] Commit `docs: record the guest build mirror`.

## Status: COMPLETE (2026-11-28)

Implemented in 707fbbe (mirror) and 8315e69 (party-scaled horde, bundled here).
Suite 605 -> 615. Files: game/net/coop_protocol.gd, game/progress/build_state.gd,
game/net/coop_guest.gd, game/scenes/main.gd, game/tests/test_coop_build.gd, game/combat/spawner.gd.
