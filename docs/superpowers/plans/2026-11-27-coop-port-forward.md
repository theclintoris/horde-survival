# Co-op over a Forwarded Port Implementation Plan

## Status: IMPLEMENTED, AWAITING THE OWNER'S TWO-WINDOW RUN (2026-11-28)

Tasks 1–11 are implemented on `main` and the suite is **449 passed / 0 failed**. The slice was proven end-to-end twice in a real two-process headless run (a real `arena.tscn` host on UDP 7777, a guest joining `127.0.0.1` through the lobby with no explicit peer addressing, plus a wrong-port third process): state frames arrive and decode (≤1200 bytes), the guest's real input moves the host's member-2 body, a host `offers` frame opens the guest's pick-only screen and its pick resolves the pause, a forged summary is refused, a disconnect makes the member OUT without a death, and the guest's run end shows the host's numbers. What remains is a human check: `PLAYTEST.md` holds the launch commands and the checklist, and its status stays "not yet run by the owner" until the two windows have answered every item.

Commit trail: `20b3dc2` (plan) → `b1e0cb7`/`b39d223`/`bf70626` (transport) → `03088fd`/`436ff24` (protocol) → `89df89b` (tick on every message) → `3183f6c`/`cb2fc63` (port + lobby model) → `8a6a60c`/`8d08ce7` (party) → `547b4c5`/`74238ce` (two bodies) → `097c76b` (snapshots) → `eeb33f6`/`95aa6f9` (guest render) → `02a0bae`/`3a80d4f` (party pause) → `240eeb9` (deaths/revives) → `dc9dee9` (lobby + session) → `6ae64ba` (integration) → `799c9c1` (wire fixes from the proof) → `9bc7384` (hostile input + rejoin).

Known limits that the owner will meet in the first run (already in `PLAYTEST.md`): the room code only appears when UPnP mapped the port and the public address is not CGNAT, so two windows on one machine are the supported test; a lost `offers` frame costs that draft but cannot wedge the pause; a rejoin keeps the death count; the HUD trails the host by a frame; the hero screen selects first and **Play solo** starts a solo run.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A second player joins the real run over ENet through one UPnP-forwarded UDP port, sharing the clock, the horde, the XP and the cards, with downing, revives and a three-death cap.

**Architecture:** The host keeps simulating the whole run — both bodies, every enemy, gem, rune and the boss — and ships a 20 Hz dictionary snapshot (`Snapshot.encode`) over a raw ENet datagram channel that this plan adds to the existing `Transport`. The guest sends only movement intent and card picks, renders what it is told, and predicts nothing except its own walk. Membership, deaths and revive progress live in a new `Party`/`PartyMember` pair that `Main` owns; `Main.player` remains the local hero so every existing behaviour (and every existing test) keeps its meaning.

**Tech Stack:** Godot 4.7.2, GDScript, ENet (`ENetMultiplayerPeer`), headless `SceneTree` test suite.

**Spec:** `docs/superpowers/specs/2026-11-27-coop-port-forward-design.md` (read it first; this plan implements it, including the Cabled decisions and the owner amendments for revives, three deaths and the 20-second auto-pick).

## Global Constraints

- Suite command: `D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/run_all.gd` → prints `TESTS <n> passed <m> failed` and exits non-zero on failure. A test method with zero assertions counts as a failure. Baseline at the start of this plan: **340 passed / 0 failed** on `main` at `ea751b4`.
- Every test that calls `Main.start_run` must first set `main.profile_path = "user://test_meta_<unique>.json"` and must delete that file afterwards (`DirAccess.remove_absolute(ProjectSettings.globalize_path(path))`).
- Time is stepped in `RunClock.MAX_STEP` (0.10) increments in loops: `for i in int(round(seconds / RunClock.MAX_STEP)): main.tick(RunClock.MAX_STEP)`. Never `tick(5.0)` when an effect's arithmetic matters.
- No new dependencies. No `@rpc` anywhere: replication is raw datagrams via `Transport.send`.
- Wire budget: a full state must encode to `<= Snapshot.MAX_BYTES` (65536) at the worst case (2 players, 60 enemies, gems, runes). The host drops a too-large frame rather than truncating it.
- Every wire message carries `tick: float` (the host's run clock at send time) — `Snapshot.decode` (`game/net/snapshot.gd:25-30`) refuses a frame without a numeric `tick`, so `input`, `offers`, `pick`, `forced`, `build` and `summary` include it too. `CoopProtocol.kind_of` is the only kind switch.
- Host authority: only the host runs `Spawner`, `Ability.tick`, `RunClock.advance`, XP, card offers, revive progress and the run end. The guest's `Main` must never call any of them.
- Constants fixed by the spec: `PORT := 7777`, `SNAPSHOT_HZ := 20.0` (0.05 s interval), `CORRECTION_METERS := 0.75`, `INTERPOLATION_MS := 100.0`, `REVIVE_SECONDS := 5.0`, `REVIVE_HEALTH_FRACTION := 0.5`, `MAX_DEATHS := 3`, `PICK_SECONDS := 20.0`.
- Write UTF-8 without a BOM. Never round-trip content files through PowerShell 5.1 `Get-Content`/`Set-Content` (it double-encodes non-ASCII).
- The project treats a stderr `SCRIPT ERROR` as a defect even when the suite passes; a task that prints one is not done.

## Review Focus

- **A guest that simulates anything.** The worst outcome is a guest that ticks a spawner or an ability: enemies double, XP doubles, and the desync looks like a network problem. Task 7 pins that the guest's enemy count changes only when a snapshot arrives and that no ability fires locally.
- **Revive progress that leaks.** Five continuous seconds means a progress bar that resets when the helper steps out; a bar that keeps its value lets a player be revived by walking past. Task 9 pins reset-on-leave and the half-health return.
- **A snapshot over the wire budget.** Two players, 60 enemies, 40 gems and three runes at 20 Hz is the realistic worst case, and a silently truncated state shows as missing enemies. Task 6 pins the encoded size and the drop-not-truncate rule.
- **An auto-pick that only serves the local picker.** If the 20-second timer lives in the guest's UI it closes one screen while the host still waits, and the pause deadlocks. Task 8 pins that the host resolves every unpicked member at 20 s.
- **Both players dying on the same frame.** Order-dependent end-of-run logic can revive one player out of a dead party or leave the run alive with nobody in it. Task 9 pins the all-dead run end for both orderings.

---

### Task 1: Datagrams on the transport

**Files:**
- Modify: `game/net/transport.gd` (whole file, 21 lines)
- Modify: `game/net/enet_transport.gd` (whole file, 89 lines)
- Create: `game/tests/test_transport.gd`

**Interfaces:**
- Produces: `Transport.received(peer_id: int, bytes: PackedByteArray)` signal; `Transport.send(peer_id: int, bytes: PackedByteArray) -> void` (peer_id `0` = broadcast); `Transport.poll() -> void`; `Transport.local_id: int`; `EnetTransport` implements them over an owned `ENetMultiplayerPeer`.
- Deliberately unchanged: `host(port)`, `join(ip, port)`, `close()`, `is_host()`, and the `peer_joined`/`peer_left`/`failed` signals, so `game/tests/smoke_host.gd` and `smoke_client.gd` still describe the same API.

- [ ] **Step 1: Write the failing test**

```gdscript
# game/tests/test_transport.gd
extends TestCase

const PORT := 7841

func test_two_peers_exchange_a_datagram() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var server := EnetTransport.new()
	var client := EnetTransport.new()
	var got: Array = []
	client.received.connect(func(from: int, bytes: PackedByteArray) -> void: got.append([from, bytes]))
	server.host(PORT)
	client.join("127.0.0.1", PORT)
	for i in 200:
		server.poll()
		client.poll()
		await tree.process_frame
		if server.get_peer_count() > 0 and client.local_id != 0:
			break
	var id := client.local_id
	assert_true(id != 0, "client learns its own id")
	server.send(id, PackedByteArray([9, 8, 7]))
	for i in 200:
		server.poll()
		client.poll()
		await tree.process_frame
		if got.size() > 0:
			break
	assert_eq(got.size(), 1, "client receives exactly one datagram")
	assert_eq(got[0][1], PackedByteArray([9, 8, 7]), "bytes survive the wire")
	server.close()
	client.close()

func test_close_is_idempotent() -> void:
	var transport := EnetTransport.new()
	transport.close()
	transport.close()
	assert_true(true, "closing twice does not raise")
```

- [ ] **Step 2: Run the suite and see it fail**

Run the suite command. Expected: `test_transport.gd` fails with `Invalid call. Nonexistent function 'received' in base 'EnetTransport'` (or a parse error for `get_peer_count`).

If `run_all.gd` does not `await` a test that returns a coroutine (`await tree.process_frame` makes the method async), the loopback test cannot be written this way: in that case pump the real socket synchronously — `for i in 400: server.poll(); client.poll(); OS.delay_msec(5)` — and drop the `await` lines. Confirm which shape the harness supports before writing the test, and note it in the report.

- [ ] **Step 3: Extend the base class**

In `game/net/transport.gd` add, beside the existing signals:

```gdscript
signal received(peer_id: int, bytes: PackedByteArray)
var local_id := 0
func send(_peer_id: int, _bytes: PackedByteArray) -> void:
	pass
func poll() -> void:
	pass
func get_peer_count() -> int:
	return 0
```

- [ ] **Step 4: Implement it in `EnetTransport`**

Replace `EnetTransport`'s MultiplayerAPI attachment with an owned peer. Keep the comment block explaining why `get_multiplayer()` is not used. Shape:

```gdscript
var _peer: ENetMultiplayerPeer = null
var _last_status := MultiplayerPeer.CONNECTION_DISCONNECTED
var _announced := false

func host(port: int) -> void:
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_server(port, MAX_PEERS - 1) != OK:
		failed.emit("Could not host on port %d." % port)
		return
	_peer.peer_connected.connect(_on_peer_connected)
	_peer.peer_disconnected.connect(_on_peer_left)
	local_id = 1
	_host = true

func join(ip: String, port: int) -> void:
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_client(ip, port) != OK:
		failed.emit("Could not reach %s." % ip)
		return
	_peer.peer_connected.connect(_on_peer_connected)
	_peer.peer_disconnected.connect(_on_peer_left)
	_host = false

func poll() -> void:
	if _peer == null:
		return
	_peer.poll()
	var status := _peer.get_connection_status()
	if status != _last_status:
		_last_status = status
		_handle_status(status)
	while _peer.get_available_packet_count() > 0:
		var from := _peer.get_packet_peer()
		received.emit(from, _peer.get_packet())

func send(peer_id: int, bytes: PackedByteArray) -> void:
	if _peer == null:
		return
	_peer.set_target_peer(peer_id)
	_peer.put_packet(bytes)
	_peer.set_target_peer(0)

func get_peer_count() -> int:
	if _peer == null or not _host:
		return 0
	return _peer.get_peers().size()

func close() -> void:
	if _peer != null:
		_peer.close()
	_peer = null
	local_id = 0
	_last_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	_announced = false
	_host = false
```

`_handle_status` emits the existing signals from status transitions: a client that becomes `CONNECTION_CONNECTED` sets `local_id = _peer.get_unique_id()` and emits `peer_joined(local_id)` once (`_announced`); a client that drops to `CONNECTION_DISCONNECTED` after having announced emits `peer_left(1)`; a client that never connected emits `failed("No host answered.")`. Server-side joins arrive through `_on_peer_connected(id)`; guard both handlers with `is_connected` as the current file does.

- [ ] **Step 5: Run the suite and see it pass**

Expected: `test_two_peers_exchange_a_datagram` and `test_close_is_idempotent` pass; the previous count plus 2. If the loopback test is flaky on this host, the port is fixed at 7841 and 200 frames (≈3.3 s at 60 fps) is the budget — do not add retries; report the flake instead.

- [ ] **Step 6: Run the existing smoke tools by hand**

`D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/smoke_host.gd` in one terminal and `... --script res://tests/smoke_client.gd` in another; both must still print their join line. Kill both afterwards.

- [ ] **Step 7: Commit**

```bash
git add game/net/transport.gd game/net/enet_transport.gd game/tests/test_transport.gd
git commit -m "feat: carry raw datagrams over the enet transport"
```

---

### Task 2: The wire protocol

**Files:**
- Create: `game/net/coop_protocol.gd`
- Create: `game/tests/test_coop_protocol.gd`

**Interfaces:**
- Consumes: `Snapshot.encode/decode` (`game/net/snapshot.gd`), `PartyMember` fields from Task 4 (this task may store rows as plain arrays and not import `PartyMember`; the row helpers take field values, not the object, so the file compiles before Task 4).
- Produces: `CoopProtocol` (`class_name CoopProtocol`, `RefCounted`) with:
  - `const KIND_STATE := "state"`, `KIND_INPUT := "input"`, `KIND_OFFERS := "offers"`, `KIND_PICK := "pick"`, `KIND_FORCED := "forced"`, `KIND_BUILD := "build"`, `KIND_SUMMARY := "summary"`;
  - `const STATE_ALIVE := 0`, `STATE_DOWNED := 1`, `STATE_OUT := 2`;
  - `static func encode(message: Dictionary) -> PackedByteArray` (delegates to `Snapshot.encode`)
  - `static func decode(bytes: PackedByteArray) -> Dictionary` (delegates to `Snapshot.decode`; always returns the same `{ok, state, error}` shape)
  - `static func kind_of(state: Dictionary) -> String` (one of the seven constants, else `""`)
  - `static func player_row(id: int, class_id: String, at: Vector3, health: float, max_health: float, shield: float, level: int, xp_fraction: float, state: int, deaths: int, revive_progress: float, ability_line: String) -> Array`
  - `static func enemy_row(id: int, archetype: int, at: Vector3, health_fraction: float, elite: bool, element_index: int) -> Array`
  - `static func state_message(tick: float, players: Array, enemies: Array, gems: Array, runes: Array, boss: Dictionary, events: Array, paused: bool, reason: String) -> Dictionary`

- [ ] **Step 1: Write the failing test**

```gdscript
# game/tests/test_coop_protocol.gd
extends TestCase

func test_a_player_row_round_trips_every_field() -> void:
	var row := CoopProtocol.player_row(1, "cleric", Vector3(1.5, 0.0, -2.5), 55.0, 110.0, 12.0, 4, 0.25, CoopProtocol.STATE_DOWNED, 2, 0.6, "Mace 1 · Mend 2")
	assert_eq(row[0], 1, "id first")
	assert_eq(row[1], "cleric", "class second")
	assert_almost_eq(row[2], 1.5, 0.0001, "x")
	assert_almost_eq(row[3], -2.5, 0.0001, "z")
	assert_eq(row[9], CoopProtocol.STATE_DOWNED, "state travels")
	assert_eq(row[10], 2, "deaths travel")
	assert_almost_eq(row[11], 0.6, 0.0001, "revive progress travels")
	assert_eq(row[12], "Mace 1 · Mend 2", "ability line travels")

func test_an_enemy_row_keeps_health_as_a_fraction() -> void:
	var row := CoopProtocol.enemy_row(7, 2, Vector3(3.0, 0.0, 4.0), 0.5, true, 3)
	assert_eq(row.size(), 7, "row shape")
	assert_almost_eq(row[4], 0.5, 0.0001, "health fraction, not absolute")

func test_a_state_message_decodes_through_snapshot() -> void:
	var msg := CoopProtocol.state_message(12.5, [], [], [], [], {}, [], false, "")
	var back := CoopProtocol.decode(CoopProtocol.encode(msg))
	assert_true(back["ok"], "encodes and decodes")
	assert_almost_eq(back["state"]["tick"], 12.5, 0.0001, "tick travels")
	assert_eq(back["state"]["kind"], "state", "kind travels")

func test_a_state_message_at_the_worst_case_fits_the_budget() -> void:
	var players: Array = []
	for i in 2:
		players.append(CoopProtocol.player_row(i + 1, "cleric", Vector3(i, 0, 0), 110.0, 110.0, 40.0, 12, 0.9, 0, 0, 0.0, "Mace 12 · Mend 6 · Warding Light 3"))
	var enemies: Array = []
	for i in 60:
		enemies.append(CoopProtocol.enemy_row(i, 1, Vector3(i, 0, i), 0.75, i % 5 == 0, 2))
	var gems: Array = []
	for i in 40:
		gems.append([i, float(i), 0.0, float(i)])
	var bytes := CoopProtocol.encode(CoopProtocol.state_message(899.9, players, enemies, gems, [], {"id": 0, "health_fraction": 0.9}, [], false, ""))
	assert_true(bytes.size() <= Snapshot.MAX_BYTES, "worst case fits 64 KiB: %d" % bytes.size())

func test_an_unknown_kind_is_reported_not_guessed() -> void:
	var back := CoopProtocol.decode(CoopProtocol.encode({"kind": "mystery", "tick": 1.0}))
	assert_true(back["ok"], "framing is still valid")
	assert_eq(CoopProtocol.kind_of(back["state"]), "", "unknown kind resolves to empty")

func test_kind_of_reads_a_known_message() -> void:
	var msg := CoopProtocol.state_message(1.0, [], [], [], [], {}, [], true, "scroll")
	assert_eq(CoopProtocol.kind_of(msg), "state", "kind is readable")
	assert_true(msg["paused"], "paused flag is present")
	assert_eq(msg["reason"], "scroll", "reason is present")
```

- [ ] **Step 2: Run and see it fail** — Expected: `Invalid call. Nonexistent function 'player_row'` / parse error for `CoopProtocol`.

- [ ] **Step 3: Implement `game/net/coop_protocol.gd`**

Rows are plain arrays (an `Array` in Godot remains untyped inside a Dictionary after encode/decode). `kind_of(state: Dictionary) -> String` returns `str(state.get("kind", ""))` if the value is one of the seven constants, else `""`. `encode` returns `Snapshot.encode(message)`; `decode` returns `Snapshot.decode(bytes)`. Document in a header comment that row indices are the protocol: appending fields at the end is fine, inserting is not.

- [ ] **Step 4: Run the suite and see it pass** — Expected: previous count + 6.

- [ ] **Step 5: Commit**

```bash
git add game/net/coop_protocol.gd game/tests/test_coop_protocol.gd
git commit -m "feat: define the co-op wire rows and messages"
```

---

### Task 3: Opening the port and reading the code

**Files:**
- Create: `game/net/port_forwarder.gd`
- Create: `game/net/lobby_model.gd`
- Create: `game/tests/test_port_forwarder.gd`

**Interfaces:**
- Produces: `PortForwarder` (`class_name PortForwarder`, `RefCounted`):
  - `static func open(port: int, upnp: Object = null) -> Dictionary` → `{ok: bool, external_ip: String, reason: String}`; `upnp` is an injectable object exposing `discover(timeout: int, ttl: int) -> int`, `get_gateway() -> Object`, `query_external_address() -> String`, `add_port_mapping(port: int, internal: int, desc: String, proto: String, duration: int) -> int`, `delete_port_mapping(port: int, proto: String) -> void` (the real `UPNP` matches this).
  - `static func close(port: int, upnp: Object = null) -> void`
  - `static func is_cgnat(ip: String) -> bool` (true for `100.64.0.0/10`)
  - `static func lan_address() -> String` (first non-loopback IPv4 from `IP.get_local_addresses()`)
- Produces: `LobbyModel` (`class_name LobbyModel`, `RefCounted`):
  - `const PORT := 7777`
  - `var forwarded := false`, `var external_ip := ""`, `var reason := ""`
  - `func open_port(upnp: Object = null) -> String` → the code to show (`RoomCode.encode(external_ip, PORT)` on success, `""` on failure)
  - `func instructions() -> String` → the manual text naming the port and the LAN address, or the CGNAT warning (see spec §Port opening)
  - `func code() -> String`

- [ ] **Step 1: Write the failing test**

```gdscript
# game/tests/test_port_forwarder.gd
extends TestCase

class FakeUpnp:
	var discover_err := 0
	var external := "203.211.104.85"
	var add_err := 0
	var mappings: Array = []
	func discover(_timeout: int, _ttl: int) -> int: return discover_err
	func get_gateway() -> Object: return self
	func query_external_address() -> String: return external
	func add_port_mapping(port: int, internal: int, _d: String, proto: String, _dur: int) -> int:
		if add_err != 0:
			return add_err
		mappings.append([port, internal, proto])
		return 0
	func delete_port_mapping(port: int, _proto: String) -> void:
		mappings = mappings.filter(func(m: Array) -> bool: return m[0] != port)

func test_a_working_router_reports_the_external_address() -> void:
	var fake := FakeUpnp.new()
	var result := PortForwarder.open(7777, fake)
	assert_true(result["ok"], "ok")
	assert_eq(result["external_ip"], "203.211.104.85", "external ip")
	assert_eq(fake.mappings.size(), 1, "one mapping added")

func test_a_refused_mapping_is_explained() -> void:
	var fake := FakeUpnp.new()
	fake.add_err = 3
	var result := PortForwarder.open(7777, fake)
	assert_true(not result["ok"], "not ok")
	assert_true(result["reason"].contains("router"), "reason names the router")

func test_no_upnp_gateway_is_explained() -> void:
	var fake := FakeUpnp.new()
	fake.discover_err = 1
	var result := PortForwarder.open(7777, fake)
	assert_true(not result["ok"], "not ok")
	assert_true(result["reason"].contains("UPnP"), "reason names UPnP")

func test_a_cgnat_address_is_flagged() -> void:
	assert_true(PortForwarder.is_cgnat("100.64.1.9"), "100.64/10 is cgnat")
	assert_true(PortForwarder.is_cgnat("100.127.255.254"), "top of the block")
	assert_true(not PortForwarder.is_cgnat("100.128.0.1"), "just outside")
	assert_true(not PortForwarder.is_cgnat("203.211.104.85"), "public is not cgnat")

func test_close_removes_the_mapping() -> void:
	var fake := FakeUpnp.new()
	PortForwarder.open(7777, fake)
	PortForwarder.close(7777, fake)
	assert_eq(fake.mappings.size(), 0, "mapping removed")

func test_a_hostile_code_reports_an_error() -> void:
	var model := LobbyModel.new()
	model.external_ip = "203.211.104.85"
	model.forwarded = true
	var code := model.code()
	assert_eq(RoomCode.decode(code)["ok"], true, "code decodes")
	assert_eq(RoomCode.decode(code)["port"], 7777, "code carries the port")
```

- [ ] **Step 2: Run and see it fail** — Expected: parse errors for the two missing classes.

- [ ] **Step 3: Implement both classes**

`PortForwarder.open`: create `UPNP.new()` when `upnp == null`; `discover(2000, 2) != UPNP.UPNP_RESULT_SUCCESS` → `{ok:false, external_ip:"", reason:"No UPnP gateway answered; open UDP %d on your router." % port}`; a non-zero result from `add_port_mapping` → reason `"The router refused the port mapping; open UDP %d manually." % port`; success returns the `query_external_address()` string. `LobbyModel.open_port` stores the result, sets `forwarded`, returns the code only when `ok` and the address is not CGNAT — a CGNAT address still sets `external_ip` but `code()` returns `""` and `instructions()` carries the warning sentence from the spec.

- [ ] **Step 4: Run the suite and see it pass** — Expected: previous count + 6.

- [ ] **Step 5: Commit**

```bash
git add game/net/port_forwarder.gd game/net/lobby_model.gd game/tests/test_port_forwarder.gd
git commit -m "feat: open the udp port and explain what the router refused"
```

---

### Task 4: The party, its deaths and its revives

**Files:**
- Create: `game/net/party_member.gd`
- Create: `game/net/party.gd`
- Create: `game/tests/test_party.gd`

**Interfaces:**
- Produces: `PartyMember` (`class_name PartyMember`, `RefCounted`): `id: int`, `class_id: String`, `wizard: Wizard`, `build: BuildState`, `draft: DraftActions`, `abilities: Array`, `heal_mult: float = 1.0`, `deaths: int = 0`, `state: int = Party.State.ALIVE`, `revive_progress: float = 0.0`, `base_health: float = 100.0`, `damage: float = 100.0`; `func is_alive() -> bool`, `func is_out() -> bool`, `func down() -> void`, `func revive() -> void`.
- Produces: `Party` (`class_name Party`, `RefCounted`): `enum State { ALIVE, DOWNED, OUT }`, `const MAX_DEATHS := 3`, `const REVIVE_SECONDS := 5.0`; `var members: Array[PartyMember]`; `func add(member: PartyMember) -> void`, `func member(id: int) -> PartyMember`, `func living() -> Array[PartyMember]`, `func alive_count() -> int`, `func all_dead() -> bool`, `func centroid() -> Vector3`, `func nearest_living(at: Vector3) -> PartyMember`, `func on_defeated(id: int) -> String` (returns `"downed"`, `"out"` or `"run_end"`), `func tick_revives(delta: float, radius_of: Callable) -> Array` (returns revived ids; `radius_of` is `Callable(PartyMember) -> float`).
- `Party.on_defeated` is the only place death state changes; `PartyMember.down()` only sets the fields.

- [ ] **Step 1: Write the failing test**

```gdscript
# game/tests/test_party.gd
extends TestCase

func _member(id: int, at := Vector3.ZERO) -> PartyMember:
	var m := PartyMember.new()
	m.id = id
	m.class_id = "cleric"
	m.base_health = 110.0
	var body := Node3D.new()
	body.position = at
	m.wizard = null  # Party must not need the node for these rules
	m.meta = body  # keeps the node alive for free() in the test
	return m

func _party() -> Party:
	var p := Party.new()
	p.add(_member(1, Vector3.ZERO))
	p.add(_member(2, Vector3(10, 0, 0)))
	return p

func test_two_downings_are_revives_and_the_third_is_out() -> void:
	var p := _party()
	assert_eq(p.on_defeated(1), "downed", "first death downs")
	assert_eq(p.on_defeated(1), "downed", "second death downs")
	assert_eq(p.on_defeated(1), "out", "third death is out")
	assert_true(p.member(1).is_out(), "member is out")
	assert_true(not p.member(1).is_alive(), "out is not alive")

func test_solo_death_ends_the_run() -> void:
	var p := Party.new()
	p.add(_member(1))
	assert_eq(p.on_defeated(1), "run_end", "only player dying ends the run")

func test_the_second_player_dying_while_the_first_is_downed_ends_the_run() -> void:
	var p := _party()
	p.on_defeated(1)
	assert_eq(p.on_defeated(2), "run_end", "no living player left")

func test_one_player_dying_while_the_other_lives_does_not_end_the_run() -> void:
	var p := _party()
	assert_eq(p.on_defeated(1), "downed", "first downed")
	assert_true(p.member(2).is_alive(), "the other is alive")
	assert_eq(p.alive_count(), 1, "one alive")

func test_a_revive_takes_five_seconds_of_standing_close() -> void:
	var p := _party()
	p.on_defeated(1)
	var radius := func(_m: PartyMember) -> float: return 2.2
	var revived: Array = []
	for i in 49:
		revived = p.tick_revives(0.1, radius)
	assert_eq(revived.size(), 0, "not yet at 4.9 s")
	revived = p.tick_revives(0.1, radius)
	assert_eq(revived, [1], "revived at 5.0 s")
	assert_true(p.member(1).is_alive(), "alive again")
	assert_almost_eq(p.member(1).revive_progress, 0.0, 0.0001, "progress cleared")

func test_revive_resets_when_the_helper_leaves_range() -> void:
	var p := _party()
	p.on_defeated(1)
	var near := func(_m: PartyMember) -> float: return 2.2
	for i in 30:
		p.tick_revives(0.1, near)
	assert_almost_eq(p.member(1).revive_progress, 3.0, 0.0001, "three seconds banked")
	var far := func(_m: PartyMember) -> float: return 2.2
	p.member(2).wizard = null
	p.member(2).meta = null
	# The helper's radius function returns 99 m out: nobody is close.
	var nobody := func(_m: PartyMember) -> float: return -1.0
	p.tick_revives(0.1, nobody)
	assert_almost_eq(p.member(1).revive_progress, 0.0, 0.0001, "walking away resets")

func test_a_revive_restores_half_health() -> void:
	var p := _party()
	p.on_defeated(1)
	assert_almost_eq(p.member(1).base_health, 110.0, 0.0001, "fixture")
	assert_eq(p.member(1).state, Party.State.DOWNED, "downed")
	p.member(1).revive()
	assert_eq(p.member(1).state, Party.State.ALIVE, "alive")
	# The half-health value is applied by whichever body exists; Party records the
	# fraction it asked for so Main and the guest agree on the number.
	assert_almost_eq(p.member(1).revive_fraction, 0.5, 0.0001, "half health asked for")

func test_an_out_player_cannot_be_revived() -> void:
	var p := _party()
	for i in 3:
		p.on_defeated(1)
	var revived: Array = []
	for i in 60:
		revived = p.tick_revives(0.1, func(_m: PartyMember) -> float: return 2.2)
	assert_eq(revived.size(), 0, "out stays out")
	assert_true(p.member(1).is_out(), "still out")

func test_the_centroid_is_the_mean_of_living_players() -> void:
	var p := _party()
	assert_almost_eq(p.centroid().x, 5.0, 0.0001, "mean x")
	assert_almost_eq(p.centroid().z, 0.0, 0.0001, "mean z")
	p.on_defeated(2)
	assert_almost_eq(p.centroid().x, 0.0, 0.0001, "downed players do not drag the horde")

func test_the_nearest_living_player_is_chosen_from_both_sides() -> void:
	var p := _party()
	assert_eq(p.nearest_living(Vector3(9.0, 0, 0)).id, 2, "near the second")
	assert_eq(p.nearest_living(Vector3(1.0, 0, 0)).id, 1, "near the first")
	p.on_defeated(2)
	assert_eq(p.nearest_living(Vector3(9.0, 0, 0)).id, 1, "downed is skipped")
```

- [ ] **Step 2: Run and see it fail** — Expected: parse errors for `Party`/`PartyMember`, and `meta` is unknown (see Step 3).

- [ ] **Step 3: Implement `PartyMember` and `Party`**

`PartyMember` needs a place to hang the scene node for tests that build members without a `Wizard`: `var meta: Node = null`. In production `Main` sets `wizard` and `party` never touches `meta`.

`Party.on_defeated(id)`: increment `deaths`; if `deaths >= MAX_DEATHS` set `state = OUT` and return `"out"`; else `state = DOWNED`, `revive_progress = 0.0`; then if no member is `ALIVE`, return `"run_end"`, else `"downed"`/`"downed"`. The check for "no living player" must run after the state change so the second death of the pair returns `"run_end"`.

`Party.tick_revives(delta, radius_of)`: for each `DOWNED` member, find whether any `ALIVE` member is within `radius_of.call(downed)` ... the radius comes from the downed body (`Main.pickup_radius()` computed for that member); the distance is flat XZ between the two wizards (or `meta` nodes when `wizard == null`). If nobody is close, set `revive_progress = 0.0`. Otherwise add `delta`; if it reaches `REVIVE_SECONDS`, revive, append the id. `revive()` sets `state = ALIVE`, `revive_progress = 0.0`, `revive_fraction = 0.5`. `PartyMember.revive_fraction: float = 0.0` is a field. `PartyMember.revive()` does not touch the body; `Main` applies health.

- [ ] **Step 4: Run the suite and see it pass** — Expected: previous count + 11.

- [ ] **Step 5: Commit**

```bash
git add game/net/party_member.gd game/net/party.gd game/tests/test_party.gd
git commit -m "feat: model the party, its three deaths and its five-second revives"
```

---

### Task 5: Two bodies in the host's run

**Files:**
- Modify: `game/scenes/main.gd` (party construction, per-member abilities, targeting, revive/aura ownership)
- Modify: `game/combat/enemy.gd` (retarget from a list)
- Modify: `game/combat/spawner.gd` (accept a target array and assign it)
- Create: `game/tests/test_coop_host.gd`

**Interfaces:**
- Consumes: `Party`, `PartyMember` (Task 4).
- Produces: `Main.party: Party`; `Main.session: SessionModel` (created in `start_run`, ready before any level-up); `Main.members_alive() -> int`; `Main.make_member(id: int, class_id: String) -> PartyMember`; `Main.spawn_guest_body(id: int, class_id: String) -> Wizard`; `Main._sync_member(member: PartyMember) -> void`; `Enemy.targets: Array[Node3D]`; `Enemy.set_targets(list: Array[Node3D]) -> void`; `Enemy._pick_target() -> void`; `Spawner.tick(delta, kill_rate, paused, hp_multiplier, targets: Array[Node3D], spawning := true) -> int`.
- Unchanged on purpose: `Main.player`, `Main.build`, `Main.abilities`, `Main.kit_row`, `Main.heal_mult(level)` keep meaning the local hero (member 0), so the 340 existing tests pass untouched.

- [ ] **Step 1: Write the failing test**

```gdscript
# game/tests/test_coop_host.gd
extends TestCase

func _host() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_host.json"
	main.start_run("wizard")
	return main

func test_a_second_body_is_spawned_and_registered() -> void:
	var main := _host()
	var guest := main.spawn_guest_body(2, "cleric")
	assert_true(guest != null, "guest body exists")
	assert_eq(main.party.members.size(), 2, "two members")
	assert_eq(main.party.member(2).wizard, guest, "registered")
	assert_eq(main.members_alive(), 2, "both alive")
	main.free()

func test_each_body_carries_its_own_class_health() -> void:
	var main := _host()
	var guest := main.spawn_guest_body(2, "cleric")
	assert_almost_eq(guest.max_health, 110.0, 0.0001, "cleric max health")
	assert_almost_eq(main.player.max_health, 100.0, 0.0001, "wizard max health")
	main.free()

func test_enemies_target_the_nearest_living_body() -> void:
	var main := _host()
	var guest := main.spawn_guest_body(2, "cleric")
	var enemy := Enemy.new()
	main.add_child(enemy)
	enemy.global_position = Vector3(9.0, 0, 0)
	main.player.global_position = Vector3(0, 0, 0)
	guest.global_position = Vector3(10.0, 0, 0)
	enemy.set_targets([main.player, guest])
	enemy._pick_target()
	assert_eq(enemy.target, guest, "chases the closer body")
	main.free()

func test_a_downed_body_is_skipped_by_targeting() -> void:
	var main := _host()
	var guest := main.spawn_guest_body(2, "cleric")
	main.party.on_defeated(2)
	var enemy := Enemy.new()
	main.add_child(enemy)
	main.player.global_position = Vector3(0, 0, 0)
	guest.global_position = Vector3(1.0, 0, 0)
	enemy.set_targets([main.player, guest])
	enemy._pick_target()
	assert_eq(enemy.target, main.player, "downed body is not chased")
	main.free()

func test_the_spawn_ring_follows_the_centroid() -> void:
	var main := _host()
	var guest := main.spawn_guest_body(2, "cleric")
	main.player.global_position = Vector3(-10.0, 0, 0)
	guest.global_position = Vector3(10.0, 0, 0)
	assert_almost_eq(main.party.centroid().x, 0.0, 0.0001, "midpoint")
	main.free()

func test_a_drafted_card_reaches_only_the_picking_body() -> void:
	var main := _host()
	var guest := main.spawn_guest_body(2, "cleric")
	main._apply_and_resume({"kind": "ability", "ability_id": "mend", "rarity": 0})
	assert_true(main.build.level_of("mend") >= 1, "host took mend")
	assert_eq(main.party.member(2).build.level_of("mend"), 0, "guest did not")
	main.free()
```

- [ ] **Step 2: Run and see it fail** — Expected: `Invalid call. Nonexistent function 'spawn_guest_body'`, `Invalid call. Nonexistent function 'set_targets'`.

- [ ] **Step 3: Build the party in `start_run`**

Refactor the body/build section of `start_run` (`game/scenes/main.gd:143-220`) into `_build_member(id: int, class_id: String) -> PartyMember` used for member 0, then `party.add(member)`. Assign the existing aliases from that member: `player = member.wizard`, `build = member.build`, `draft = member.draft`, `class_id = member.class_id`, `_class_damage = member.damage`, `_class_base_health = member.base_health`. `spawn_guest_body` calls `_build_member(id, class_id)`, adds the body under `main` at a spawn offset (`Vector3(1.5, 0, 0)` from the host, snapped to ground), and returns the `Wizard`.

Per-member abilities: change `_sync_abilities()` to `_sync_abilities(member: PartyMember)` with the existing body parameterised on `member.build`/`member.abilities`, and a wrapper `_sync_all_abilities()` looping `party.members`. `_sync_build_stats(member)` applies that member's stats to that member's abilities. `_on_ability_cast` searches every member's `abilities` for `who` and calls `resolve_cast(..., member.id)`; `resolve_cast(origin, target, damage, member_id: int = 0)` resolves the member by id and uses its `kit_row` (the existing `kit_row` field becomes member 0's, refreshed from `member.build`). `_nova`, `_in_own_zone`, `_reduction` and `heal_mult` take the acting member (default member 0) so a Mend cast by the guest heals the guest.

Tick: loop `party.members` to tick abilities with that member's context (`missing_hp`, `landing_heal` using that member's `heal_mult`); keep the blessing tick global.

Targeting: `Spawner.tick` gains `targets: Array[Node3D]` (replace the single `target` parameter; update the one call site at `main.gd:772`); the spawn ring uses `_centroid(targets)`; each spawned enemy gets `set_targets(targets)`. In `Enemy`, replace `var target: Node3D` with `var targets: Array[Node3D] = []`, `var target: Node3D = null` (kept as the resolved chase target), `func set_targets(list)`, and `func _pick_target()` that runs every 0.5 s (`_retarget_time`) choosing the nearest valid node whose `health > 0.0`; `_physics_process` calls `_pick_target()` before `_pursue`, and `_pursue` keeps its `is_instance_valid(target)` guard. The existing single-target behaviour is `set_targets([player])` at spawn and after every level-up.

- [ ] **Step 4: Run the suite and see it pass** — Expected: the previous count plus 5, and every pre-existing test still green. If any existing test breaks, the refactor changed a solo behaviour: fix the code, not the test.

- [ ] **Step 5: Commit**

```bash
git add game/scenes/main.gd game/combat/enemy.gd game/combat/spawner.gd game/tests/test_coop_host.gd
git commit -m "feat: run two bodies in one host simulation"
```

---

### Task 6: The host's snapshot

**Files:**
- Create: `game/net/coop_host.gd`
- Create: `game/tests/test_coop_snapshot.gd`

**Interfaces:**
- Consumes: `CoopProtocol` rows (Task 2), `Main.party` (Task 5), `Transport.send` (Task 1).
- Produces: `CoopHost` (`class_name CoopHost`, `RefCounted`): `var transport: Transport`, `var send_hz := 20.0`, `var max_bytes := Snapshot.MAX_BYTES`; `func attach(t: Transport) -> void`; `func tick(main: Main, delta: float) -> int` (returns bytes sent, `0` when the interval has not elapsed or the frame is oversize); `func state_for(main: Main) -> Dictionary`; `func forced_pick(player_id: int, index: int) -> Dictionary`; `func summary_for(main: Main, survived: bool) -> Dictionary`; `var _ids: Dictionary` (instance id → wire id, monotonic, never reused); `func wire_id(instance_id: int) -> int`.

- [ ] **Step 1: Write the failing test**

```gdscript
# game/tests/test_coop_snapshot.gd
extends TestCase

class Capture extends Transport:
	var sent: Array = []
	var target := 0
	func send(peer_id: int, bytes: PackedByteArray) -> void:
		sent.append([peer_id, bytes])
		target = peer_id

func _host() -> Array:
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_snapshot.json"
	main.start_run("wizard")
	main.spawn_guest_body(2, "cleric")
	var transport := Capture.new()
	var coop := CoopHost.new()
	coop.attach(transport)
	return [main, coop, transport]

func test_a_state_names_both_bodies() -> void:
	var setup := _host()
	var state := setup[1].state_for(setup[0])
	assert_eq(state["kind"], "state", "kind")
	assert_eq(state["players"].size(), 2, "two player rows")
	assert_eq(state["players"][0][0], 1, "host id")
	assert_eq(state["players"][1][0], 2, "guest id")
	assert_eq(state["players"][1][1], "cleric", "guest class")
	setup[0].free()

func test_ids_are_stable_and_never_reused() -> void:
	var setup := _host()
	var main: Main = setup[0]
	var coop: CoopHost = setup[1]
	var enemy := Enemy.new()
	main.add_child(enemy)
	var first := coop.wire_id(enemy.get_instance_id())
	var second := coop.wire_id(enemy.get_instance_id())
	assert_eq(first, second, "same instance keeps its id")
	enemy.free()
	var other := Enemy.new()
	main.add_child(other)
	assert_true(coop.wire_id(other.get_instance_id()) > first, "a new instance gets a new id")
	main.free()

func test_the_tick_is_rate_limited() -> void:
	var setup := _host()
	var coop: CoopHost = setup[1]
	var transport: Capture = setup[2]
	for i in 60:
		coop.tick(setup[0], 1.0 / 60.0)
	assert_true(transport.sent.size() >= 19 and transport.sent.size() <= 21, "≈20 packets, got %d" % transport.sent.size())
	setup[0].free()

func test_an_oversize_frame_is_dropped_not_truncated() -> void:
	var setup := _host()
	var coop: CoopHost = setup[1]
	coop.max_bytes = 8
	coop.tick(setup[0], 0.05)
	assert_eq(setup[2].sent.size(), 0, "nothing sent when the frame cannot fit")
	setup[0].free()

func test_the_summary_carries_the_payout() -> void:
	var setup := _host()
	var msg := setup[1].summary_for(setup[0], true)
	assert_eq(msg["kind"], "summary", "kind")
	assert_true(msg.has("gold"), "gold travels")
	assert_true(msg.has("survived"), "outcome travels")
	setup[0].free()

func test_a_forced_pick_names_the_player_and_the_index() -> void:
	var setup := _host()
	var msg := setup[1].forced_pick(2, 3)
	assert_eq(msg["kind"], "forced", "kind")
	assert_eq(msg["player"], 2, "player")
	assert_eq(msg["index"], 3, "index")
	setup[0].free()
```

- [ ] **Step 2: Run and see it fail** — Expected: unknown `CoopHost`.

- [ ] **Step 3: Implement `CoopHost`**

`state_for` builds `CoopProtocol.state_message(clock.time, players, enemies, gems, runes, boss, events, paused, reason)`: players from `main.party.members` (skip `OUT` bodies but keep their row so the HUD can say "out" — include every member, `state` says which); enemies from `main.spawner.get_children()` filtered to `Enemy` with `health > 0`, each row `wire_id(instance)`, `archetype`, position, `health / max_health`, `elite`, `element_index`; gems from `main.gems` as `[wire_id, x, z, value]` (add `GemField.snapshot() -> Array` if reading the internal array is awkward — prefer the addition); runes from `main.runes` as `[x, z, radius, duration_left]`; boss from `main._boss` (`{"id": wire_id, "health_fraction": ...}` or `{}`); events from `main.events` since the last send, then cleared via a new `main.take_events() -> Array`.

`tick` accumulates `_accum += delta`, and while `_accum >= 1.0 / send_hz` sends: `_accum -= 1.0 / send_hz`; encode `state_for`; if `bytes.size() > Snapshot.MAX_BYTES` skip this frame and set `main.events` aside (drop the frame, never truncate); else `transport.send(0, bytes)` (broadcast) and return the byte count.

- [ ] **Step 4: Run the suite and see it pass** — Expected: previous count + 4.

- [ ] **Step 5: Commit**

```bash
git add game/net/coop_host.gd game/net/gem_field.gd game/scenes/main.gd game/tests/test_coop_snapshot.gd
git commit -m "feat: send the host's state to the guest at twenty hertz"
```

---

### Task 7: The guest renders what it is told

**Files:**
- Create: `game/net/coop_guest.gd`
- Modify: `game/scenes/main.gd` (a `remote: bool` mode that skips simulation)
- Create: `game/tests/test_coop_guest.gd`

**Interfaces:**
- Consumes: `CoopProtocol` (Task 2), `Transport.received` (Task 1).
- Produces: `CoopGuest` (`class_name CoopGuest`, `RefCounted`): `var transport: Transport`; `func attach(main: Main, t: Transport) -> void`; `func on_bytes(bytes: PackedByteArray) -> void`; `func apply(state: Dictionary) -> void`; `var actors: Dictionary` (wire id → `Node3D`); `var last_state: Dictionary`; `func correction_for(id: int, local_position: Vector3, host_position: Vector3) -> Vector3` (returns `host_position` when the flat distance exceeds 0.75 m, else `local_position`); `var posers: Dictionary` (wire id → `{ "from": Vector3, "to": Vector3, "at": float }`) — interpolation state; `func interpolate(delta: float) -> void`.
- Produces: `Main.remote: bool` (default `false`); in remote mode `start_run` builds the local body only and `tick` applies `guest.apply`/`guest.interpolate` instead of advancing the clock, spawner, abilities or XP.

- [ ] **Step 1: Write the failing test**

```gdscript
# game/tests/test_coop_guest.gd
extends TestCase

func _guest_run() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_guest.json"
	main.remote = true
	main.start_run("cleric")
	return main

func _state(players: Array, enemies: Array) -> Dictionary:
	return CoopProtocol.state_message(10.0, players, enemies, [], [], {}, [], false, "")

func test_a_state_creates_the_other_body_once() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	var row: Array = CoopProtocol.player_row(1, "wizard", Vector3(2, 0, 3), 100.0, 100.0, 0.0, 3, 0.4, 0, 0, 0.0, "Arcane Bolt 3")
	guest.apply(_state([row], []))
	guest.apply(_state([row], []))
	assert_eq(main.party.members.size(), 2, "the remote body is created once")
	assert_almost_eq(main.party.member(1).wizard.global_position.x, 2.0, 0.0001, "positioned")
	main.free()

func test_the_guest_never_advances_the_clock_or_spawner() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	var row: Array = CoopProtocol.player_row(1, "wizard", Vector3.ZERO, 100.0, 100.0, 0.0, 1, 0.0, 0, 0, 0.0, "Arcane Bolt 1")
	guest.apply(_state([row], []))
	var before := main.clock.time
	for i in 30:
		main.tick(RunClock.MAX_STEP)
	assert_almost_eq(main.clock.time, before, 0.0001, "clock does not move on the guest")
	assert_eq(main.spawner.get_child_count(), 0, "no enemy spawned locally")
	main.free()

func test_an_enemy_row_becomes_one_local_enemy() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	var enemy := CoopProtocol.enemy_row(5, 1, Vector3(4, 0, 5), 0.5, false, 0)
	guest.apply(_state([], [enemy]))
	guest.apply(_state([], [enemy]))
	assert_eq(guest.actors.size(), 1, "one enemy actor")
	assert_eq(main.spawner.get_child_count(), 0, "the guest never uses the spawner")
	main.free()

func test_a_far_correction_snaps_and_a_near_one_does_not() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	var local := Vector3(0, 0, 0)
	var near := guest.correction_for(1, local, Vector3(0.5, 0, 0))
	assert_eq(near, local, "within 0.75 m keeps the local position")
	var far := guest.correction_for(1, local, Vector3(3.0, 0, 0))
	assert_eq(far, Vector3(3.0, 0, 0), "beyond it snaps to the host")
	main.free()

func test_a_missing_enemy_is_hidden_not_popped() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	var enemy := CoopProtocol.enemy_row(9, 0, Vector3.ONE, 1.0, false, 0)
	guest.apply(_state([], [enemy]))
	guest.apply(_state([], []))
	assert_true(guest.actors.has(9), "actor is kept for interpolation")
	assert_true(not guest.actors[9].visible, "but hidden")
	main.free()

func test_guest_enemies_do_not_block_the_local_body() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	guest.apply(_state([], [CoopProtocol.enemy_row(3, 0, Vector3.ONE, 1.0, false, 0)]))
	var body: Node3D = guest.actors[3]
	assert_eq(body.collision_layer, 0, "no layer")
	assert_eq(body.collision_mask, 0, "no mask")
	assert_true(not body.is_physics_processing(), "no AI on the guest")
	main.free()
```

- [ ] **Step 2: Run and see it fail** — Expected: `Main` has no `remote` member; `CoopGuest` unknown.

- [ ] **Step 3: Implement the remote mode and the guest**

`CoopGuest.apply`: for each player row: find member by id or create it (`main.party.add(main.make_member(id, row[1]))` with the class from the row) and position it; make rows the `main.player`; on the row's `state` transition to `DOWNED` hide the body and show nothing else, to `OUT` hide it. For each enemy row: `actors` hit → update position/health fraction/elite tint; miss → instantiate `ENEMY_SCENE`, then `body.set_physics_process(false)`, `body.collision_layer = 0`, `body.collision_mask = 0` (the guest predicts through enemies per the spec), add under a `GuestActors` node, record. Absent ids: keep `visible = false` rather than freeing, so interpolation settles; free after 2 s. Gems: `GemView`-like meshes under `GuestActors`, keyed the same way.

`Main.remote` in `start_run`: skip spawner/gem/boss/event systems; `tick` keeps `_wrap_world`, rig follow, HUD binding and `guest.interpolate(delta)` plus local movement of `player` through the same `move()` call so the guest's body responds, then `guest.apply` when a datagram arrives.

- [ ] **Step 4: Run the suite and see it pass** — Expected: previous count + 6.

- [ ] **Step 5: Commit**

```bash
git add game/net/coop_guest.gd game/scenes/main.gd game/tests/test_coop_guest.gd
git commit -m "feat: render the host's state on the guest"
```

---

### Task 8: The party's card pause and the twenty-second pick

**Files:**
- Modify: `game/scenes/main.gd` (`open_level_up`, `_apply_and_resume`, `_draw_offers`)
- Modify: `game/ui/card_screen_model.gd` (30 s → 20 s default; no other change)
- Create: `game/tests/test_coop_level_up.gd`

**Interfaces:**
- Consumes: `Party` (Task 4), `RunHost` + `SessionModel` (existing), `CoopHost.forced_pick` (Task 6).
- Produces: `Main.pick_seconds := 20.0`; `Main.open_level_up()` now opens one `CardScreen` per member that is a picker (alive or downed, not out) and resolves when every picker has chosen; `Main._force_picks() -> void` (random index per unpicked picker using `AutoPick.choose` on that member's offers); `Main.picker_ids() -> Array[int]`; `Main.pick_offers(id: int) -> Array` (that picker's stored offers, `[]` when not a picker); `Main.submit_pick(id: int, index: int) -> bool` (validates against that member's offers, then `session.submit`); `Main.tick_pick_timer(delta: float) -> void` (no-op once resolved); `Main._apply_local_pick(member, card) -> void`.
- Also in this task: the guest's card screen is pick-only — in `Main.remote` the local `CardScreen` reports `draft.can("reroll"/"banish"/"lock"/"finalise") == false` and only `choose` is live; and the scroll offer is a party pause — `open_scroll` sets `paused = true` and the snapshot carries `"reason": "scroll"`, the guest shows "Host is choosing a scroll" instead of a card screen.

- [ ] **Step 1: Write the failing test**

```gdscript
# game/tests/test_coop_level_up.gd
extends TestCase

func _host() -> Array:
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_level_up.json"
	main.start_run("wizard")
	main.spawn_guest_body(2, "cleric")
	var host := RunHost.new()
	host.attach(main, main.clock, main.session)
	return [main, host]

func test_both_players_are_pickers() -> void:
	var setup := _host()
	assert_eq(setup[0].picker_ids(), [1, 2], "both pick")
	setup[0].free()

func test_a_downed_player_is_still_a_picker_and_an_out_player_is_not() -> void:
	var setup := _host()
	var main: Main = setup[0]
	main.party.on_defeated(2)
	assert_eq(main.picker_ids(), [1, 2], "downed still picks")
	main.party.on_defeated(2)
	main.party.on_defeated(2)
	assert_eq(main.picker_ids(), [1], "out stops picking")
	main.free()

func test_the_pause_resolves_when_every_picker_has_chosen() -> void:
	var setup := _host()
	var main: Main = setup[0]
	main.clock.time = 120.0
	main.open_level_up()
	assert_eq(main.session.resolved(), false, "waiting for both")
	main.submit_pick(1, 0)
	assert_eq(main.session.resolved(), false, "one left")
	main.submit_pick(2, 0)
	assert_eq(main.session.resolved(), true, "resolved")
	main.free()

func test_twenty_seconds_forces_a_random_pick_for_the_idle_player() -> void:
	var setup := _host()
	var main: Main = setup[0]
	main.open_level_up()
	main.submit_pick(1, 0)
	var offers_before := main.pick_offers(2).size()
	assert_true(offers_before > 0, "the idle player has offers")
	for i in 199:
		main.tick_pick_timer(0.1)
	assert_eq(main.session.resolved(), false, "not yet at 19.9 s")
	main.tick_pick_timer(0.1)
	assert_eq(main.session.resolved(), true, "forced at 20.0 s")
	assert_eq(main.pick_offers(2).size(), offers_before, "offers were not mutated")
	main.free()

func test_the_card_screen_model_defaults_to_twenty_seconds() -> void:
	var model := CardScreenModel.new()
	model.open([], {})
	assert_almost_eq(model.seconds_left, 20.0, 0.0001, "twenty seconds")
	var first := AutoPick.choose([{"id": "a"}, {"id": "b"}], {})
	assert_true(first.has("id"), "auto pick returns a real card")

func test_the_guest_gets_no_draft_actions() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_level_up.json"
	main.remote = true
	main.start_run("wizard")
	assert_eq(main.draft_actions_visible(), false, "guests only pick")
	main.remote = false
	assert_eq(main.draft_actions_visible(), true, "the host keeps its toolbox")
	main.free()
```

- [ ] **Step 2: Run and see it fail** — Expected: `picker_ids` unknown; `seconds_left` is 30.

- [ ] **Step 3: Implement the party pause**

Split the current single-player pause into: `open_level_up()` calls `_draw_offers(member)` per picker into `_offers_by_member: Dictionary[int, Array]`, sends one `offers` message per guest picker via `CoopHost`, and starts `session.begin(_offers_by_member)`; the local picker's `CardScreen` binds to the selected member's model. `submit_pick(id, index)` validates against that member's offers and calls `session.submit`; when `session.resolved()`, `_apply_and_resume` applies each pick to its own member's `build`, then resumes.

`tick_pick_timer(delta)` decrements `_pick_time_left` from `pick_seconds`, and at zero calls `_force_picks()`: for each picker without a pick, `var card := AutoPick.choose(member_offers, member.build.as_context())`, `session.submit(id, index_of(card))` (find the card's index in the stored offers — `AutoPick` returns the dictionary, so compare by identity/index lookup), send `forced_pick(id, index)`, then resume. This method must be called from `tick` while paused and must be a no-op when `session.resolved()`.

Set `CardScreenModel`'s default `seconds` to `20.0` in both `open` and the field, and open the local `CardScreen` with `main.pick_seconds`.

`Main.draft_actions_visible() -> bool` returns `not remote`; the local `CardScreen` hides the reroll/banish/lock/finalise buttons when it is false, and the guest's pick messages are the only ones the host accepts from a guest.

- [ ] **Step 4: Run the suite and see it pass** — Expected: previous count + 6, plus the existing level-up tests (`test_level_up_flow.gd`, `test_draft_actions.gd`, `test_ability_cards.gd`) still green.

- [ ] **Step 5: Commit**

```bash
git add game/scenes/main.gd game/ui/card_screen_model.gd game/tests/test_coop_level_up.gd
git commit -m "feat: pause the party for cards and force a pick at twenty seconds"
```

---

### Task 9: Downing, revives and the end of a coop run

**Files:**
- Modify: `game/scenes/main.gd` (`_finish`, tick revive call, HUD progress push)
- Modify: `game/ui/hud.gd` (revive progress line for a downed partner)
- Create: `game/tests/test_revive.gd`

**Interfaces:**
- Consumes: `Party.tick_revives` (Task 4), `Party.on_defeated`.
- Produces: `Main.revive_progress_of(id: int) -> float`; `Main.apply_death(member: PartyMember) -> String`; `Hud.show_partner(health_fraction: float, state: int, revive_progress: float) -> void`.

- [ ] **Step 1: Write the failing test**

```gdscript
# game/tests/test_revive.gd
extends TestCase

func _host() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_revive.json"
	main.start_run("cleric")
	main.spawn_guest_body(2, "wizard")
	return main

func test_a_killed_guest_is_downed_and_can_be_revived() -> void:
	var main := _host()
	main.party.member(2).wizard.take_damage(500.0)
	assert_eq(main.party.member(2).state, Party.State.DOWNED, "downed by damage")
	main.player.global_position = main.party.member(2).wizard.global_position
	for i in int(Party.REVIVE_SECONDS / RunClock.MAX_STEP) + 1:
		main.tick(RunClock.MAX_STEP)
	assert_eq(main.party.member(2).state, Party.State.ALIVE, "revived")
	assert_almost_eq(main.party.member(2).wizard.health, 50.0, 0.5, "half of 100")
	main.free()

func test_walking_away_resets_the_revive_bar() -> void:
	var main := _host()
	main.party.member(2).wizard.take_damage(500.0)
	main.player.global_position = main.party.member(2).wizard.global_position
	for i in 30:
		main.tick(RunClock.MAX_STEP)
	assert_true(main.revive_progress_of(2) > 2.0, "banked three seconds")
	main.player.global_position += Vector3(20, 0, 0)
	main.tick(RunClock.MAX_STEP)
	assert_almost_eq(main.revive_progress_of(2), 0.0, 0.0001, "reset by leaving")
	main.free()

func test_the_third_death_removes_the_player_from_the_party() -> void:
	var main := _host()
	for death in 3:
		main.party.member(2).wizard.health = 1.0
		main.party.member(2).wizard.take_damage(10.0)
		main.tick(RunClock.MAX_STEP)
	assert_true(main.party.member(2).is_out(), "out after three")
	assert_eq(main.picker_ids(), [1], "no longer a picker")
	assert_true(not main.party.member(2).wizard.visible, "body hidden")
	main.free()

func test_both_dying_ends_the_run() -> void:
	var main := _host()
	main.party.member(2).wizard.take_damage(500.0)
	main.player.take_damage(500.0)
	main.tick(RunClock.MAX_STEP)
	assert_true(main._finished, "run is over")
	main.free()

func test_the_survivor_keeps_running_after_a_downing() -> void:
	var main := _host()
	main.party.member(2).wizard.take_damage(500.0)
	for i in 10:
		main.tick(RunClock.MAX_STEP)
	assert_true(not main._finished, "still running")
	assert_almost_eq(main.clock.time, 1.0, 0.02, "clock advanced")
	main.free()
```

- [ ] **Step 2: Run and see it fail** — Expected: `revive_progress_of` unknown; a dead guest ends the run today.

- [ ] **Step 3: Wire death and revival into the host**

In `start_run`, connect each member's `wizard.defeated` to `_on_member_defeated.bind(member.id)` instead of `_finish.bind(false)` (keep `_finish` for the solo case: `apply_death` returns `"run_end"` → `_finish(false)`). `apply_death(member)` calls `party.on_defeated(member.id)`, applies the visual (hide/blend the body), and returns the verdict. `tick` calls `party.tick_revives(step, func(m): return pickup_radius())` while not paused; each revived id sets `member.wizard.heal(member.base_health * 0.5)` and re-shows the body. `HUD` gains a partner line fed from `party` when there is a second member.

The enemy-side damage path (`enemy.gd:146 target.take_damage`) now goes through `Main._damage_taken` for the member being hit: use `enemy.target.call("apply_damage", _damage, reductions)` or route through the member's `wizard.take_damage` after `_reduction()` for that member. Keep it minimal: compute reduction for the member owning the target body, then call `take_damage`.

- [ ] **Step 4: Run the suite and see it pass** — Expected: previous count + 5; existing solo death tests (`test_run_wiring`, `test_slice_flow`) still green. Both-dead ends the run through the same `_finish` path, so the payout message still goes out (Task 6's `summary_for`).

- [ ] **Step 5: Commit**

```bash
git add game/scenes/main.gd game/ui/hud.gd game/combat/enemy.gd game/tests/test_revive.gd
git commit -m "feat: down, revive and end a co-op run by the party's state"
```

---

### Task 10: The lobby, the session and the playtest record

**Files:**
- Create: `game/ui/lobby.gd` + `game/ui/lobby.tscn`
- Create: `game/net/coop_session.gd`
- Modify: `game/scenes/main.gd` (`_show_hero_select` path offers Host/Join)
- Create: `game/tests/test_coop_session.gd`
- Create: `PLAYTEST.md` (first entry)
- Modify: `docs/testing-results.csv` (new row)

**Interfaces:**
- Consumes: `LobbyModel` (Task 3), `EnetTransport` (Task 1), `CoopHost` (Task 6), `CoopGuest` (Task 7).
- Produces: `CoopSession` (`class_name CoopSession`, `Node`): `var transport: Transport`, `var host: CoopHost`, `var guest: CoopGuest`, `var role: String` (`"host"`/`"guest"`/`""`), `var remote: bool`; `func host_session(port := 7777) -> String` (returns the code or `""`); `func host_session_with(port: int, upnp) -> String` (injectable forwarder, used by the test); `func join_session(code: String) -> bool`; `func join_session_with(t: Transport, ip: String, port: int) -> bool`; `func lobby_text() -> String` (the code, or the CGNAT/manual-forwarding instruction when UPnP refused; always names the port); `func start(host_class: String, guest_class: String) -> void`; `func poll() -> void`; `func stop() -> void`; signals `ready(host_class: String, guest_class: String)`, `left(reason: String)`, `started()`.
- Test doubles live at the bottom of `game/tests/test_coop_session.gd`: `FakeTransport extends Transport` (records sent bytes; `local_id` settable) and `FakeUpnpRefusing` (`open(_port)` returns `{"ok": false, "reason": "unavailable"}`). `Main._on_summary(msg) -> void` applies the host's payout the way `bank_gold` does for the host — `meta.gold += int(msg["gold"]); meta.save_to(profile_path)` — and shows the same result panel: `hud.show_result(bool(msg["survived"]), int(msg.get("kills", 0)))`. The host's `_finish` sends `CoopHost.summary_for(self, survived)` after `bank_gold()`.

- [ ] **Step 1: Write the failing test**

```gdscript
# game/tests/test_coop_session.gd
extends TestCase

func test_a_host_session_shows_a_code_even_when_upnp_refuses() -> void:
	var session := CoopSession.new()
	var code := session.host_session_with(7777, FakeUpnpRefusing.new())
	assert_eq(session.role, "host", "role is host")
	assert_eq(code, "", "no code without a mapping")
	assert_true(session.lobby_text().contains("7777"), "text names the port")

func test_joining_a_bad_code_reports_failure() -> void:
	var session := CoopSession.new()
	assert_true(not session.join_session("not a code"), "bad code refused")
	assert_eq(session.role, "", "no role")

func test_the_guest_role_disables_local_simulation() -> void:
	var session := CoopSession.new()
	session.join_session_with(FakeTransport.new(), "127.0.0.1", 7777)
	assert_eq(session.role, "guest", "guest role")
	assert_true(session.remote, "guest is a remote run")
	session.stop()

func test_the_guest_banks_the_hosts_payout() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_session.json"
	main.start_run("wizard")
	var before := main.meta.gold
	main._on_summary({"kind": "summary", "tick": 900.0, "survived": true, "gold": 42, "kills": 7})
	assert_eq(main.meta.gold, before + 42, "the host's gold is banked")
	main.free()
```

- [ ] **Step 2: Run and see it fail** — Expected: unknown `CoopSession`.

- [ ] **Step 3: Implement the session and its UI**

`CoopSession.host_session_with` uses `LobbyModel.open_port(upnp)` and `EnetTransport.host(PORT)`; `join_session(code)` decodes with `RoomCode.decode` and refuses an invalid code with a message; `poll()` calls `transport.poll()`. The lobby scene is a `Control` (`process_mode = 3`) built like `card_screen.tscn`: a `Title`, a `Code` label, a `Copy` button, an `Instructions` label, a `Paste` field, a `Join` button and a `Back` button; it shows `LobbyModel.code()` on host and `instructions()` when UPnP refused. Wire it from `_show_hero_select`: the hero select gains two buttons, "Host" and "Join", which open the lobby; `ready` starts `start_run`.

Disconnect: `Transport.peer_left(1)` on the guest → lobby `left("host lost")` → back to hero select; on the host → HUD note and run continues.

- [ ] **Step 4: Run the suite and see it pass** — Expected: previous count + 4.

- [ ] **Step 5: Manual two-process test on this machine**

Run two instances: `--path game` for the host (pick Host, copy the code), second instance Join with the pasted code; start a run; verify: both bodies move, damage is shared, a level-up pauses both, a guest downing shows the revive bar and a 5 s stand revives at half health, the third guest death hides it, and the host leaving sends the guest to the hero select. Record what happened in `PLAYTEST.md` and add the row to `docs/testing-results.csv` (`date, commit, tests, notes`).

- [ ] **Step 6: Commit**

```bash
git add game/ui/lobby.gd game/ui/lobby.tscn game/net/coop_session.gd game/scenes/main.gd game/tests/test_coop_session.gd PLAYTEST.md docs/testing-results.csv
git commit -m "feat: host or join a co-op run from the lobby"
```

---

## Task 11: wire the units into one run (added 2026-11-28)

The branch review of `20b3dc2..dc9dee9` found that Tasks 1–10 built and individually tested every unit of the co-op link but never connected them in the running game: `CoopHost.tick` had no caller, the guest sent no input and no pick, a level-up never reached the guest, and a second window could not join without a router-minted code. Task 11 closes that gap. Its contract is `.superpowers/sdd/2026-11-27-coop-port-forward/task-11-brief.md` (six RED tests, then host tick, guest input, pause round-trip, join robustness, peer-leave semantics, guest run end, guest class handshake, and a rewritten PLAYTEST checklist). Expected suite 439.

---

## Self-Review Notes

- Spec coverage: session shape (Task 10), authority (Tasks 5–9), wire format (Tasks 2, 6, 7), level-up pause and 20 s auto-pick (Task 8), two bodies (Task 5), revives/three deaths/all-dead (Tasks 4, 9), port opening + CGNAT + manual instruction (Task 3), disconnect (Task 10), testing plan (all tasks + Task 10 manual). Steam lobbies and 3–4 players stay out, as the spec says.
- `Pick off` risk: `Main.open_level_up` currently drives one `CardScreen`; Task 8 must keep the existing `test_level_up_flow.gd` green, which pins the solo flow.
- Deferred from the previous plan and untouched here: `run_all.gd` stderr strictness, Sanctuary's bypassed reduction, the cleric rig swap. Task 10's manual test may surface the rig swap; fix that in a follow-up, not in this plan.
