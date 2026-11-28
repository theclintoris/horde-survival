# Horde Survival Slice

Five-minute single-player Godot 4.7.2 vertical slice set in a grassy meadow. Move the wizard and survive Bone Raiders, Bramble Hounds and Briar Guards as Arcane Bolt auto-casts. Bolts hit the first enemy they touch. Step out of the marked area when an enemy winds up a strike. Kills earn XP and pause the run for four cards: two spell aspects that raise a held spell's ranks and level, and two stats. A new spell arrives on a 25% roll (Learn, or Replace keeping 80% of the leaving ranks); at four spells **Lock in spells** freezes the build. Arcane Bolt can earn an element from ability level 10 onwards.

See [the current project handoff](../CODEX_HANDOFF.md) for verification and the next milestone.

## Toolchain

- Godot binary: `D:\GameDev\bin\godot.cmd` (`4.7.2.stable.official.ed1daf0bf`)
- Engine features: GDScript only, Forward Plus, no addons, no C#

## Run the game

Double-click `builds/windows/HordeSurvival.exe` from the repository root. The Windows x64 release embeds the game data in the executable.

To play directly from the Godot project, run:

```
D:\GameDev\bin\godot.cmd --path "D:\Deepseek Workspaces\horde survival\game"
```

The game opens on the title screen: **Play solo**, **Co-op**, **Options** and **Quit**. Options
hold window mode, music and sound volume, damage numbers, reset progress and quit. Co-op opens
the hero screen with **Host** and **Join**; the lobby carries the room code, or an address the
guest types (`127.0.0.1:7777`, `192.168.88.2:7777`, or a tunnel name like
`name.playit.gg:12345`). Playing with a friend on another network is described in
`docs/INTERNET_PLAY.md`.

Move with WASD, the arrow keys, or the left stick. Select cards with the mouse or focus a card
and confirm. A draft auto-picks after 20 seconds. Select **Play again** after the run ends to
restart, or press **Esc** in a run to leave (it asks first) and land back on the title.

In a debug build, **F6** cycles through the eight imbues for quick playtesting.

## Run the tests

Headless test harness; prints `TESTS <n> passed <m> failed` and exits non-zero when any assertion failed.

```
D:\GameDev\bin\godot.cmd --headless --path "D:\Deepseek Workspaces\horde survival\game" --script res://tests/run_all.gd
```

After a fresh clone, run `D:\GameDev\bin\godot.cmd --headless --path game --import` once first: `class_name`
registration lives in `.godot/global_script_class_cache.cfg`, which is gitignored, so without the import the
runner fails with `Could not find base class "TestCase"`.

A `SCRIPT ERROR` or `Parse Error` line in the output means the run failed even if the summary line is green:
the harness counts an unloadable file and a test that executed zero assertions as failures, but a runtime
error after the first assertion still aborts the body silently.

## Boot check

The boot probe loads the configured main scene (the title), checks the four ways in, then boots
`arena.tscn`, chooses a hero and verifies the player, ability, spawner, HUD and gems. It prints
`BOOT OK title=...` then `BOOT OK run ...` on success.

```
D:\GameDev\bin\godot.cmd --headless --path game --script res://tests/boot_check.gd
```

## Audio

Sounds are synthesised in the repo, not shipped from a pack: `tools/audio/build_audio.py`
(numpy + `D:\GameDev\bin\ffmpeg.cmd`) writes `game/audio/sfx/*.wav` (one per ability id plus the
shared hit/crit/gem/level-up/end/boss/UI cues) and `game/audio/music/ambient_bed.ogg` (a 2:24
looping bed whose seam is a crossfade). Rebuild a single side with `--sfx-only` / `--music-only`
and list the ids with `--check`. `game/audio/audio.gd` (autoload `Audio`) owns the Music and SFX
bus volumes, a 12-player cue pool and the ambient stream; `game/core/settings.gd` (autoload
`Settings`) persists the sliders to `user://settings.json`.

## Two-process smoke test (networking)

These scripts test the standalone phase 2 transport. Start two processes on the same machine. The first listens on port 9911 for 8 seconds and the second joins `127.0.0.1`.

Window 1 — host:

```
D:\GameDev\bin\godot.cmd --headless --path "D:\Deepseek Workspaces\horde survival\game" --script res://tests/smoke_host.gd
```

Window 2 — client (start it after the host prints `HOST READY 9911`):

```
D:\GameDev\bin\godot.cmd --headless --path "D:\Deepseek Workspaces\horde survival\game" --script res://tests/smoke_client.gd
```

The host prints `HOST READY 9911`, then `PEER <id> JOINED` (and `PEER <id> LEFT` when the client quits at 4 s), then `HOST DONE`; the client prints `CLIENT CONNECTING` then `CLIENT CONNECTED`. `<id>` is Godot's assigned unique id — the server is always `1`, client ids are random, so the smoke output is not fixed. Both processes must exit 0 with no `SCRIPT ERROR`/`ERROR:` lines.

Windows may show a firewall prompt for Godot on the first run; this smoke uses the 127.0.0.1 loopback, so no rule is needed (allow the prompt if it appears). If the client prints `CLIENT CONNECTING` but never `CLIENT CONNECTED`, check that the host window is still inside its 8 s.

These scripts are standalone `SceneTree` scripts, deliberately not named `test_*`, so `run_all.gd` does not discover them. The smoke is also the only integration proof for `net/enet_transport.gd` and the `Transport` seam it implements.

The real host reads its room code aloud; for the smoke address and port, `RoomCode.encode("127.0.0.1", 9911)` gives the code `3Z000-029NQ`.

## Test layout

- `tests/run_all.gd` — discovers `res://tests/test_*.gd`, runs every `test_*` method, reports and exits.
- `tests/test_case.gd` — `TestCase` base class with `assert_eq`, `assert_true`, `assert_almost_eq` and a `failures` list.
- `tests/boot_check.gd` verifies the project entry scene and the assembled run.
- `tests/smoke_host.gd` / `tests/smoke_client.gd` — standalone two-process networking smoke scripts (see above); the runner ignores them because they are not named `test_*` and define no `test_*` methods.
