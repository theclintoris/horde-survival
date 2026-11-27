# Co-op over a forwarded port â€” design

**Status:** awaiting owner approval.
**Date:** 2026-11-27.
**Owner ask (m00999):** "I plan on releasing on steam eventually, so in the future we can work on that, for now finish the port forward option." Approved scope and sync model at m01008 ("go").

## What this is

A second player, one run, one arena, reached by opening a single UDP port on the host's router. No accounts, no matchmaking, no relay, no Steam. It exists so two friends can play the real game together tonight, and so the replication layer is standing when Steam lobbies land later.

## Intent and why

The game is balanced around co-op but has never been played in it. `game/net/` already holds the skeleton of a host-authoritative session â€” `Transport` (ENet), `RoomCode` (IPv4 + port as a shareable code), `Snapshot` (capped `var_to_bytes` state), `SessionModel` + `RunHost` (party-synchronised level-up pause) â€” and nothing calls any of it. This slice wires that skeleton into a playable two-player run and makes the host reachable from outside the LAN without hosting infrastructure.

## Goals

- Two players, one run, host-authoritative, in the existing arena.
- Host picks a class; guest picks a class in the lobby; both bodies exist and can be hurt, healed, shielded and killed independently.
- Enemies, damage, XP, levels, cards, gems, scrolls, the boss and the run outcome are decided once, by the host, and shown identically to both players.
- Level-up is a party pause: both players see the screen, each picks their own card, the clock resumes when both have picked (or a picker has left).
- Host opens UDP 7777 automatically where the router allows it (UPnP), and the lobby shows a copy-paste invite code plus, when UPnP is refused, the exact port and where to open it.
- A guest's own movement feels local (predicted) and is corrected by the host, not rubber-banded constantly.
- Disconnects are honest: host lost, guest left, and the run keeps going for the survivor.

## Non-goals

- No matchmaking, lobby browser, quick-match, invites or friends list. Those arrive with Steam.
- No relay, no NAT traversal beyond UPnP and manual port forwarding.
- No revives, no downed state, no spectate camera work beyond a follow-cam on the dead player's body (see below).
- No reconnection into a run in progress.
- No three- or four-player support in the shipped slice, even if the transport allows it.
- No anti-cheat or validation beyond what `Snapshot` already rejects. This is a friends build.
- No per-player card pools; both players draw from the same pool with their own offers.

## Constraints inherited from the project

- Godot 4.7.2, GDScript, headless `SceneTree` tests (`game/tests/run_all.gd`), currently **340 passed / 0 failed** on `main` at `ea751b4`.
- `Main` (`game/scenes/main.gd`) is the run, and it is one-player-shaped: one `player: Wizard`, one `spawner`, one `hud`, one `build`, one `draft`, `spawner.tick(..., target: Node3D)` takes the single body enemies chase.
- `Enemy.target` is a single `Node3D`; `Enemy.take_damage` is called by `CombatWiring`; `game/combat/enemy.gd:146` calls `Wizard.take_damage` directly.
- `RunClock` clamps every step to `MAX_STEP := 0.10`; effects are tested by stepping `0.10` in a loop. Anything replicated must not assume a frame rate.
- The project treats a stderr `SCRIPT ERROR` as a defect even though `run_all.gd` does not fail on it.
- No remote; `main` and `milestone/fifteen-minute-run` both exist. Work lands on a new branch.

## Approaches considered

**A. Host-authoritative snapshots (chosen).** The host runs the whole simulation â€” both players, every enemy, every projectile, every gem â€” and ships state at 20 Hz. The guest sends its movement intent and its card picks; it renders what it is told. Client-side prediction is limited to the guest's own body: it moves locally immediately and accepts a host position only when the drift exceeds a threshold.

*Why chosen:* it matches the skeleton that exists (`Snapshot`, `RunHost`), it keeps one RNG stream (spawner element cycling, archetypes, crits), and a bad connection degrades into lag rather than a broken world. It also composes with Steam later: Steam's relay carries the same datagrams; only `Transport` changes.

**B. Deterministic lockstep.** Both sides simulate the same world from the same seed and exchange only inputs. Smallest bandwidth by an order of magnitude, and no host advantage.

*Rejected:* it requires bit-exact float determinism across two machines and two builds for the whole simulation â€” physics, `move_and_collide`, `RandomNumberGenerator` draws in `Spawner` (`_next_element`, `_next_archetype`, elite rolls) and `DamageModel`. One drift desynchronises enemies silently, and the failure mode is invisible rather than laggy. The project has no determinism harness and no reason to build one for two friends.

**C. Split authority.** Each client simulates its own player and its own abilities; the host simulates enemies and adjudicates damage.

*Rejected for this slice:* it doubles the code paths that already decide damage and healing (host-side and client-side copies of `Ability.tick`, `_nova`, auras, runes) and every one of them can disagree. It is the right shape if a host's CPU ever cannot carry four players; not now.

## What gets built

### Session shape

```
Main menu â”€â”€â–º Host  â”€â”€â–º lobby (code shown, port opened, class picked)
        â””â”€â”€â”€â–º Join â”€â”€â–º paste code â”€â”€â–º lobby (class picked) â”€â”€â–º ready
                                     both ready â”€â”€â–º start_run(host_class)
```

- **Host flow:** `EnetTransport.host(7777)`; then `PortForwarder` asks UPnP for a UDP mapping for 7777 and reads the external address; the lobby shows `RoomCode.encode(external_ip, 7777)` with a Copy button, or the failure text plus "open UDP 7777 on your router to this machine (192.168.88.2)".
- **Join flow:** paste a code, `RoomCode.decode` â†’ `EnetTransport.join(ip, port)`. A failed connect reports "No host answered" within ENet's timeout.
- **Both ready:** the host starts the run and tells the guest which class each player has; the guest enters the same scene and the same clock.

### Authority rules

| Thing | Decided by | Replicated as |
|---|---|---|
| Run clock | host | snapshot `tick` (seconds, float) |
| Enemy spawn, stats, movement, death | host | snapshot enemy table |
| Damage to enemies, gems dropped | host | snapshot + event log |
| Damage to players, heals, shields, statuses | host | snapshot player rows |
| Ability triggers (`Ability.tick`) | host, for both players | snapshot cast events |
| Projectiles in flight | host | snapshot projectile table |
| Guest body position | guest, corrected by host | input packet up, correction down |
| Card offers and picks | host (offers), both (picks) | offer packet down, pick up |
| Scroll offers, boss spawn, run end | host | snapshot/event |

The guest never runs `Spawner`, `GemField`, `Ability.tick`, `DraftActions` or the clock. Its `Main` is in a "remote" mode where those systems are recipients of state instead of simulations.

### Wire format

Two message kinds, both on the existing ENet channel, both prefixed by `Snapshot.encode`'s dictionary:

```gdscript
# host -> guest, 20 Hz
{"kind": "state", "tick": 123.4, "players": [...], "enemies": [...],
 "gems": [...], "runes": [...], "boss": {...}, "events": [...]}

# guest -> host, 20 Hz (or on change)
{"kind": "input", "seq": 91, "move": Vector2(0.3, -0.9)}
```

- Enemy row: `[id, archetype, x, z, health_fraction, elite, element_index]`. 60 enemies â‰ˆ 1.0 KB; at 20 Hz with deltas that is under 25 KB/s.
- Full state on the first packet and after any event; deltas after that is a nice-to-have, not required for v1. `Snapshot.MAX_BYTES` is 64 KiB â€” a full state at 60 enemies plus gems fits; the host must assert the size and drop rather than truncate.
- Ids: enemies and projectiles get an `int` id assigned by the host on creation (`_next_id`), so the guest can interpolate the same entity across packets. Ids are never reused within a run.
- Interpolation: the guest renders entities 100 ms in the past, interpolating between the two bracketing snapshots; a missing id is hidden, not popped.
- The guest's own body: input applied locally each frame; when a snapshot's host position differs by more than 0.75 m, the guest snaps to it (and resets interpolation for its own body).

### Level-up pause

`RunHost` + `SessionModel` already model exactly this: `begin_level_up(offers_by_player)` pauses the clock, `handle_pick(id, index)` records, `_check_resolved()` resumes once. Wire it in:

- Host: on `open_level_up`, draw offers for **each** player from that player's build, send `{"kind": "offers", "index": 0, "offers": [...]}` per player, call `RunHost.begin_level_up(...)`.
- Guest: shows `CardScreen` with its offers; a pick sends `{"kind": "pick", "index": 3}`; the host validates it against the stored offers (index in range, that player has not picked) and calls `RunHost.handle_pick`.
- Guest leaving mid-pause: `RunHost.handle_player_left` already removes them and resolves.
- The guest's clock must not advance while paused: it does not run a clock at all, but its HUD time is the snapshot `tick`, so the two agree automatically.

### Two bodies in one run

This is the part that is not plumbing.

- `Main.player` stays the host's body; a second `Wizard` is spawned for the guest and registered in `Main.players: Dictionary[int, Wizard]` (`1` = host peer id, guest id = its ENet unique id).
- Every site that reads `player` and means "the local hero" keeps `player`; every site that means "a body in the world" moves to the dictionary: enemy targeting (`Spawner.target` becomes "nearest player", updated per spawn), gem pickup (`GemField.tick` runs once per player and sums), enemy damage application (`enemy.gd:146` â†’ host picks the target by proximity, not "the player"), ability origins (`ability.origin` per owning player), aura/rune owners (`_in_own_zone` per player).
- Each player owns a `BuildState`, a set of `Ability` instances, a `DraftActions`, a `heal_mult`, and a `Wizard`. Shared: the run clock, the XP pool, the level number, the spawner, the gem field, the scrolls the host collects, the boss.
- XP is shared: `grant_xp` on the player who collects a gem feeds the same `XpPool`; the level-up offers are drawn per player at the shared level.
- HUD: the host's HUD shows its own body; the party line shows the other player's health and level. The guest's HUD is the same code, bound to its own body.

### Death, disconnect, run end

- A player at 0 HP emits `Wizard.defeated`: the host marks that player dead, keeps simulating the world for the survivor, and the dead player's camera follows the other body. The run ends on the survivor's death or the clock's end, and shows the same summary to both.
- Guest disconnects: host resumes the run alone (same as the existing solo path), HUD says "guest left".
- Host disconnects: guest shows "host lost", offers back-to-menu; no resume.

## Port opening and address stability

- `PortForwarder` (new, `game/net/port_forwarder.gd`): `open(port) -> Dictionary` with `{ok, external_ip, reason}`; uses Godot's `UPNP` discovery, `add_port_mapping(port, port, "Horde Survival", "UDP", 0)`, `query_external_address()`. Mapping is deleted on clean exit; a crashed host leaves it (duration 0 = permanent until deleted) â€” the lobby offers "close the port" so the player can undo it.
- If UPnP fails, the lobby shows: the port, the machine's LAN address, and the sentence "open UDP 7777 on your router, forwarded to 192.168.88.2". It still hosts â€” a manual forward made earlier works.
- CGNAT is undetectable cheaply and unfixable from here: if the external address is in `100.64.0.0/10` or differs from the LAN-facing address in a way the host cannot check, the lobby warns "your ISP may not allow this; if your friend cannot connect, port forwarding will not help and we will need the Steam relay".
- **DDNS helper (optional, outside the game):** `tools/duckdns-update.ps1 -Domain <name> -Token <token> -Port 7777`, run by the host; writes the current public IP to DuckDNS every five minutes and prints the stable `name.duckdns.org` join string. The game does not depend on it; the invite code is always the primary path. The owner supplies the DuckDNS token once.

## Testing

- Unit: `PortForwarder` decision table with a fake UPnP (ok / refused / no gateway / CGNAT address); `RoomCode` round-trip including 0.0.0.0 and 255.255.255.255; snapshot size guard at 60 enemies.
- Two-peer in one process: a `SceneTree` headless harness that starts an ENet server on 127.0.0.1 and a client, exchanges one state and one input packet, asserts both decode. This is the only honest way to test transport without a second machine.
- Replication: a host-only `Main` with a stubbed `Transport` records what it would send; assert the enemy table's ids are stable across two snapshots and that a gem appears exactly once.
- Authority: assert the guest's `Main` never calls `Spawner.tick` or `Ability.tick` (a flag + a test that the guest's enemy count only changes when a snapshot arrives).
- Manual, two processes on one machine, then two machines on the LAN, then one machine outside via the forwarded port. `PLAYTEST.md` records each step's date and result; `docs/testing-results.csv` gets the row.

## Cabled decisions (answers to the builder check)

A fresh builder read this document and asked eight questions. Each is answered here rather than left to the plan.

1. **Packets move as raw datagrams, not RPCs.** `Transport` gains `send(bytes: PackedByteArray)` and a `received(bytes)` signal, implemented in `EnetTransport` over `MultiplayerPeer.put_packet`/`get_packet` on the peer's default channel, polled from `Main`'s tick. No `@rpc`: RPCs are addressed by node path, they honour `get_tree().paused` (which the scroll screen uses), and the two-peer harness would need identical scene trees on both sides. The `Snapshot` dictionary is the only wire format.
2. **The player row is complete, per player.** `[id, class_id, x, z, health, max_health, shield, level, xp_fraction, alive, ability_line]` where `ability_line` is the HUD string the host already builds (`_ability_line()`). The build itself (ability ids/levels, imbue, stat values) travels once when it changes â€” in the `offers` packet's `build` field and in a `resume` packet â€” and the guest applies it to a mirror `BuildState`. The guest keeps its own `DraftActions` object but only `pick` is reachable from the remote UI.
3. **The horde anchors to the players' centroid and retargets.** `Spawner` receives the centroid of living players as its `target` for the spawn ring; each `Enemy` re-checks the nearest living player every 0.5 s (one distance pass over a two-entry array per enemy is cheaper than it sounds, and it is the behaviour that keeps both players in the game). The straggler cull uses the same centroid.
4. **The guest's draft screen is pick-only.** Reroll, banish, lock and finalise stay host-only: they change the offer set, and re-sending offers after each action is a second protocol. The guest's `CardScreenModel` auto-pick timer is disabled in remote mode and the host's 60-second timeout is authoritative; the guest shows the host's countdown.
5. **Death removes a player from the level-up wait.** An eliminated player is removed from `SessionModel.players` (so the survivor never stalls on a dead picker), dropped from enemy targeting and collision, and their camera follows the survivor. They still see everything and the summary. No drafting while dead, because there is no revive to draft for.
6. **Scroll picks are a party pause.** The host's existing scroll screen already pauses; the snapshot carries `paused: true` with `reason: "scroll"`, and the guest shows a "Host is choosing a scroll" overlay. No second UI, no second timer.
7. **The guest predicts through enemies.** Guest-side enemy bodies are collision-disabled for the local `Wizard` only; the host remains the collision authority and corrects with the 0.75 m threshold. Rubber-banding against a 100 ms-stale enemy would feel worse than clipping a body that the host will have moved anyway.
8. **The host owns the payout; the guest earns the same gold.** `_finish` sends the summary (survived, time, kills, level, gold) and the guest applies that gold to its own profile, so a friends session pays both players. The numbers come only from the host, so the two profiles cannot disagree on what happened.

## Risks

| Risk | Mitigation |
|---|---|
| Router refuses UPnP | Lobby prints the manual instruction; the feature still works for anyone who forwards once. |
| ISP is CGNAT | Detected and stated plainly; that player cannot host, and that is the argument for the Steam relay. |
| Host CPU carrying two players and 60 enemies | Measured in the probe: host tick time budget 16 ms; if exceeded, lower `alive_cap` for co-op runs first. |
| Desync of entity ids after a drop | Ids are assigned once and never reused; a missing id is hidden and a new snapshot resolves it. |
| Guest feels laggy | Predicted own-body movement; 100 ms interpolation for the rest; the tuning constant is one value, not scattered. |
| Card pause deadlocks (guest never picks) | `SessionModel` already has the sentinel and the leave path; the host also times out after 60 s and picks for the guest. |
| Snapshot exceeds 64 KiB | Host asserts size and falls back to a coarser table (drop gems, distance-limited enemies) rather than sending a truncated state. |

## Decisions left to the builder

- Exact interpolation buffer and correction threshold (start at 100 ms and 0.75 m; tune in the two-process test).
- Whether projectiles are replicated as a table or as one-shot spawn events (table is simpler; try it first).
- Whether the guest's `Main` reuses `Main` with a `remote` flag or a thin `GuestRun` wrapper (reuse is less code; take it unless it fights).
- The prompt wording for the manual-forward instruction and the CGNAT warning.
- Where the lobby UI lives (new `game/ui/lobby.gd` scene vs a panel inside the existing hero select).

## What is left after this slice

- Steam lobbies, invites and the Datagram Relay (the owner's chosen future path).
- Revives and the downed state.
- Three- and four-player party sizes.
- Reconnection into a running session.
- Per-player card pools and role-specific innates in live play.
