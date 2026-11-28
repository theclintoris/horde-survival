# Playtest log

Manual checks that need two real windows. Each entry records what was asked for
and what was actually seen. An entry is only "passed" after the owner has run it
and filled in the observations.

## 2026-11-28 — Task 11: connect the two windows into one run

**Status: PASSED (owner-reported, 2026-11-28).** The owner launched the two
windows from this build, ran the co-op test and reported co-op working
(`a41af31`, `TESTS 626 passed 0 failed`, Windows build 111,486,072 bytes). The
checklist below was not filled item by item; anything that looked off later
should become its own defect note. Two extra fixes shipped after this entry was
written and are in the build that was tested: element visuals and the uncapped
horde.

### Launch

From the repo root, in PowerShell, open two windows:

```powershell
& "D:\GameDev\bin\godot.cmd" --path game          # window 1 = host
& "D:\GameDev\bin\godot.cmd" --path game          # window 2 = guest
```

Both windows open on the title screen. Two windows on one machine is the
supported test: the guest's **Host address** is prefilled with `127.0.0.1`, so no
router, code or second machine is needed.

### Host

1. Window 1: press **Co-op** on the title, pick a hero row (it highlights), then
   press **Host**.
2. Leave the guest until it has joined, then press **Start run**.
3. If the router accepted UPnP, the lobby also shows a room code
   (`ABCDE-12345`) and **Copy code**. If it refused, the lobby shows the manual
   instruction naming UDP 7777 instead; the same-machine path still works, and
   the host can press **Start run** and play alone.

### Guest

1. Window 2: press **Co-op** on the title, pick a hero row, then press **Join**.
2. Leave **Host address** at `127.0.0.1` (same machine) or type the host's LAN
   address, then press **Join**.
3. For a friend on another network: clear **Host address**, paste the host's
   copied room code into **Paste the room code**, then press **Join**.

A join that nobody answers reports a failure in the lobby instead of opening a
run over a host that never replied.

Pressing **Esc** during a run asks before leaving; confirming takes that window
back to the title. Closing the game outright is not required to stop testing.

### Checklist for the first run

- [ ] Both bodies move: the host steers its own body, the guest steers its own,
      and each window sees the other's body move too.
- [ ] Damage is shared: an enemy hitting one body removes health from that body
      on both windows.
- [ ] The guest can choose the same hero class as the host; its body is built as
      that class on the host's window.
- [ ] A level-up pauses both windows. The host's window shows the full card
      screen with Reroll/Banish/Lock; the guest's window shows the host's three
      offers with no draft buttons and a running 20 s countdown.
- [ ] Both picks resolve the pause in both windows; the guest's chosen card
      changes that guest's own build on the host.
- [ ] If the guest never picks, the host's 20 s deadline forces a random card
      and the guest's screen closes on that forced card.
- [ ] A downed partner shows the revive bar on the host; standing next to the
      downed body for 5 s revives it at half health.
- [ ] The guest's third death hides its body, and it stops being offered cards.
- [ ] Closing the host's window sends the guest back to the title with nothing
      left to resume.
- [ ] Closing the guest's window removes its body on the host without adding a
      death, and the host can finish the run alone.
- [ ] (If UPnP refused) the lobby text names UDP 7777 and the host can still
      start and play alone.
- [ ] The ambient bed keeps playing across the title, the lobby and the run; a
      card screen ducks it rather than cutting it.

Record the answers in this entry. Any item that fails needs its own defect note.

### Known limits before the first run

These are visible in the code that ships with this entry, not test results:

- The room code is only produced when the router both accepts the mapping and
  reports a public address. A CGNAT address shows the warning instead; use the
  typed address or the manual UDP 7777 instruction in that case.
- Enemy spawning, XP, cards and the run clock stay host authority. The guest
  mirrors the host's snapshot, so its HUD can trail the host by one frame.
- The hero screen selects first: solo play is the **Play solo** button.
- A guest who drops and rejoins keeps its death count, so a rejoin after three
  deaths is one down away from being out again.
- Sound is synthesised in the repo (`tools/audio/build_audio.py`); the bed's
  loop seam is a blend, so a listening pass is the only way to judge it.
- All ten classes (wizard, cleric, paladin, knight, rogue, assassin, ranger, sorcerer,
  necromancer, warlock) are selectable now, each with its own body and walk. The eight new kits are
  first-pass placeholders: nineteen rows wait on systems that do not exist yet, so some cards fall
  back to a plain projectile.
