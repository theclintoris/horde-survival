# Playtest log

Manual checks that need two real windows. Each entry records what was asked for
and what was actually seen. An entry is only "passed" after the owner has run it
and filled in the observations.

## 2026-11-28 — Task 10: host or join a co-op run from the lobby

**Status: not yet run by the owner.** The automated suite passes
(`TESTS 433 passed 0 failed`), but nothing below has been observed in two real
windows. Do not mark this entry passed until the checklist has answers.

### Launch

From the repo root, in PowerShell:

```powershell
& "D:\GameDev\bin\godot.cmd" --path game          # window 1 = host
& "D:\GameDev\bin\godot.cmd" --path game          # window 2 = guest
```

### Host

1. Window 1: pick a hero row (it highlights), then press **Host**.
2. If the router accepts UPnP and reports a public address, the lobby shows a
   room code (`ABCDE-12345`); press **Copy code**. If the router refuses, the
   lobby shows the manual instruction naming UDP 7777 (and the LAN address) and
   there is no code to copy — expected, and the host can still press
   **Start run** and play alone.
3. Press **Start run**.

### Guest

1. Window 2: pick a hero row, then press **Join**.
2. Paste the host's code into **Paste the room code**, press **Join**.

### Checklist for the first run

- [ ] Both bodies move: the host steers its own body, the guest steers its own.
- [ ] Damage is shared: an enemy hitting one body removes health from that body
      on both windows.
- [ ] A level-up pauses both windows; each window draws its own cards.
- [ ] A downed partner shows the revive bar on the host; standing next to the
      downed body for 5 s revives it at half health.
- [ ] The guest's third death hides its body, and it stops being offered cards.
- [ ] Closing the host's window sends the guest back to the hero select with
      nothing left to resume.
- [ ] (If UPnP refused) the lobby text names UDP 7777 and the host can still
      start and play alone.

Record the answers in this entry. Any item that fails needs its own defect note.

### Known limits before the first run

These are visible in the code that ships with this entry, not test results:

- The guest's movement and card picks are not sent to the host yet: the wire
  constants exist (`KIND_INPUT`, `KIND_PICK`) but no sender or handler is
  wired. The guest's window walks its own body and the host corrects it back to
  the host's copy, so "both bodies move" and "a level-up pauses both" are the
  first items likely to need a follow-up task.
- The guest's class is the default `cleric`; there is no class message yet.
- The room code is only produced when the router both accepts the mapping and
  reports a public address. A CGNAT address shows the warning instead.
- The hero screen now selects first: solo play is the **Play solo** button.
