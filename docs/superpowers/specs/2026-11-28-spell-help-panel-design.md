# Spell help panel — design

Date: 2026-11-28. Small change: a `?` button in the top right of the level-up
screen and the in-run HUD, opening a small box that lists the local player's
spells and explains what each one does.

## Intent

The icons shipped on 2026-11-28 but nothing in the game draws them yet, and a
player who wants to know what "Consecration" actually does has nowhere to look:
the level-up card prints the *change* it offers ("cooldown 8.0 → 7.1"), never the
spell's own behaviour. This panel is the one place that answers "what do my
spells do?" — mid-run without stopping the game, and again on the level-up
screen while deciding.

Confirmed by the owner in conversation: reachable from **both** screens; in-run
it is "just a little box in the top right", it does **not** pause the run.

## Goals

- A `?` button, top right, on `card_screen.tscn` and on `hud.tscn`.
- Clicking toggles a panel listing the local player's **held** spells, in slot
  order, each as: icon, name and level, one line saying what it does, its
  current aspect ranks, and its imbue if it has one.
- The same panel code on both screens, so the two can never disagree.
- Nothing new to author: every word is derived from the class row the game
  already ships.

## Non-goals

- Per-icon hover tooltips. Dropped in favour of this panel.
- Icons on the level-up cards themselves; the card layout is unchanged.
- Pausing the run. The box is a readout, not a modal.
- Explaining spells the player does not hold, or the other player's spells.
- Scrolls, relics, meta-shop upgrades.

## Design

### The panel (`game/ui/spell_help.gd`)

`class_name SpellHelp extends PanelContainer`, built in code like `SpellBar`,
so `hud.tscn` and `card_screen.tscn` gain one node each rather than a subtree.

- Styling matches the HUD panel: bg `Color(0.045, 0.075, 0.095, 0.94)`, 1 px
  border `Color(0.28, 0.43, 0.47)`, radius 8, content margin 14.
- Width 380; rows stack vertically with 10 px separation.
- Each row: `TextureRect` 34×34 (the `IconSet.ability_icon(id)` texture, nearest
  filtering so the 256 px art stays crisp), then a `VBoxContainer` with
  `"<Name> <level>"` (font 15) over the effect line (font 12, muted
  `Color(0.62, 0.75, 0.79)`).
- Hidden by default. `toggle()`, `show_for(rows)`, `is_open()`.
- Empty build prints one muted line, "No spells yet", rather than an empty box.

### The effect line (`game/ui/spell_text.gd`)

`class_name SpellText`, static, pure, testable without a scene. One function:

`describe(definition: AbilityDef, ranks: Dictionary, imbue: String) -> String`

It prints a verb from the emitter, then only the numbers that matter for that
emitter, then the aspect ranks, then the imbue:

| Emitter | Verb |
|---|---|
| projectile | "Fires a bolt at the nearest enemy" |
| nova | "Bursts around you" |
| line | "Pierces everything in a line" |
| pull_zone | "Pulls enemies toward a point" |
| mobility | "Blinks you toward your aim" |
| barrier | "Shields you" |
| placed_rune | "Places a rune that burns what stands in it" |
| orbit | "Orbits around you" |
| slow_field | "Slows everything inside" |
| delayed_strike | "Calls down a delayed strike" |
| weapon | "Swings in an arc in front of you" |
| blessing | "Blesses the whole party" |
| aura | "Radiates while you stand in it" |
| (heal rows) | "Heals the party" (overrides the emitter verb) |

Tail, in this order, skipping zeros: `N damage` · `heals N` · `N shield` ·
`N s` (duration) · `N% less damage` · `N s cooldown` · `N m` (area, area
emitters only). Then `· Str 3 · Speed 1` for the ranks actually held, then
`· Fire` for the imbue. Numbers use one decimal only when the value is not a
whole number, so the line reads "18 damage · 1.2 s cooldown · 2.5 m".

### Wiring

- **HUD**: a `HelpButton` (28×28 `Button`, text `?`, top-right at offset
  `-56, 24`, styled like the panel) and a `SpellHelp` anchored under it, both
  created in `hud.gd` so `hud.tscn` stays a fixed readout. `set_abilities()`
  already receives the live `Ability` array, so the panel reads definitions and
  ranks straight off those nodes; it refreshes when the bar is rebuilt.
- **Card screen**: the same two nodes created in `card_screen.gd`. The screen
  knows its cards, not the build, so `CardScreen.bind()` gains an optional
  `build: Dictionary` argument — `Main` passes `build.as_context()`, which
  already carries `abilities` entries and the imbue. Definitions resolve through
  `ClassKit.definition_for(run class id, id)`; `CardScreen.set_class_id()` is
  set by `Main` once per run. A screen bound without a class id shows the rows
  with names only.
- Both buttons emit `toggled(open)`; nothing else listens. No pause, no input
  change, no network traffic: the panel is local UI over local state.

## Risks

- `BuildState.as_context()` is a hot dictionary; adding nothing to it keeps that
  stable, so only the caller passes it.
- The HUD's root is `mouse_filter = IGNORE`; the new button must set
  `MOUSE_FILTER_STOP` or the click never lands.
- A co-op guest's `build` mirrors the host's, so the panel shows the local
  player's own spells — which is what "the current player" asks for.

## Verification

- New `game/tests/test_spell_text.gd`: every emitter has a verb; a projectile
  line names damage, cooldown and area; a heal row says "Heals the party" and
  never prints "0 damage"; ranks and imbue append; unknown emitter degrades to
  the emitter token rather than an empty string.
- New `game/tests/test_spell_help.gd`: a bound HUD with two abilities opens a
  panel with two rows in slot order; the button toggles it closed; an empty
  build prints the empty line; the card screen with `build` bound shows the
  same rows; the button sits in the top-right quadrant.
- Full suite green; a screenshot of the HUD with the panel open and one of the
  level-up screen with it open.

## What was built (and where it differs)

The owner approved the design with one addition: **the imbue gets its own
explanation**, not just a "Fire" tag. So a spell's row is now four lines where
it used to be two:

1. `Arcane Bolt` … `7` — name left, level right, one line.
2. The effect line: verb plus the numbers that apply.
3. The modifier line: `Str 4 · Spd 2` in the panel's cyan.
4. One line per imbued element, printed in that element's own colour:
   `Fire — Burns for 4 damage over 3 s; the burn spreads.`

Deviations from the sketch above, all recorded because they are the parts that
were not obvious:

- **`SpellText` gained three entry points, not one.** `describe()` still returns
  the whole line (and is what the tests pin), but the panel uses
  `effect_line(definition, ranks)` and `tag_line(ranks)`. Splitting them keeps a
  wrapped sentence from ending mid-list on a bare `·`, and lets the ranks wear
  the accent colour while the description stays muted.
- **`imbue_note(element)` carries the element's explanation.** The eight strings
  are written from `game/ability/data/elements.json` — the same numbers the
  effect applies — so a later balance change has exactly one place to drift
  from, and the test suite reads both.
- **Definitions resolve through `ClassKit.any_definition(id)`**, not
  `definition_for(class_id, id)`: the panel is pushed the build dictionary and
  not the class id, and `any_definition` searches every shipped class (first
  match wins) so a co-op guest or a future class needs no wiring. `CardScreen`
  therefore gained no `set_class_id()`.
- **`mount(parent)` builds the button as a sibling of the panel**, named
  `HelpButton`, and both screens call it in `_ready()`. `bind_scrolls()` and
  `show_result()` call `set_available(false)` so the button cannot open a box
  over the scroll list or the end-of-run overlay.
- **`hud.tscn`'s fps label moved** from offsets `-124/-26` to `-164/-66`: the
  button owns the extreme top-right corner now, and the two would otherwise
  draw through each other.

### Layout lessons worth keeping

- A `TextureRect` reports the *texture's* size as its minimum, so a 256 px icon
  in a 34 px slot silently makes the row 256 px wide. Fix: `expand_mode =
  TextureRect.EXPAND_IGNORE_SIZE` and then `custom_minimum_size`.
- A wrapping `Label` reports almost no minimum width, so inside an `HBoxContainer`
  next to an expanding spacer it collapses to one character per line. Names and
  levels therefore use plain, non-wrapping labels; only the effect and imbue
  lines wrap.
- Wrapped text only knows its height after a layout pass, so the panel measures
  itself with `await get_tree().process_frame` before setting `offset_bottom`.

## Result

- `game/tests/test_spell_text.gd` — 12 tests. `game/tests/test_spell_help.gd` —
  10 tests. Full suite: **696 passed, 0 failed** (651 before this change).
- Screenshots at 1920×1080: `builds/shots/spell_help_hud.png` (HUD, box open)
  and `builds/shots/spell_help_cards.png` (level-up screen, box open), produced
  by `game/tests/capture_spell_help.gd`:

  ```
  & "D:\GameDev\bin\godot.cmd" --path game --resolution 1920x1080 `
      --script res://tests/capture_spell_help.gd
  ```

  It must not run with `--headless`: the dummy renderer produces a blank image.
  The file is not named `test_*`, so `run_all.gd` never picks it up.
