# Icon-first HUD and cards — design

Date: 2026-11-28. Second slice of the icon work: the spells and cards stop
printing their text and show the art instead; the words arrive on hover.

## Intent

The 40 icons exist and one screen uses them. The owner wants the rest of the UI
to lead with the art: **remove the boxes, show a large icon, and let the text
appear when the mouse is over it** — on the bottom spell bar and on the level-up
cards alike, so the two read as one design.

## Goals

- **Spell bar**: one large icon per equipped spell, with the cooldown readable
  from the icon itself. No caption, no meter bar.
- **Level-up cards**: one large icon per offer; name, rarity and detail appear
  only while the card is hovered or focused.
- The words on hover are the *same* words the `?` box prints — one source, no
  second phrasing.
- Both screens keep their current footprint: the bar stays a row along the
  bottom, the card row keeps its position and height.
- Mouse and keyboard both work: hover shows text, and so does focus, because the
  cards are already focusable and the screen must not become mouse-only.

## Non-goals

- Removing the `?` box. It remains the always-available full list; hover is the
  one-spell quick read.
- Changing what a card offers, how it is rolled, or how it is text-formatted.
- Touch. Nothing in the game reads touch input today.
- Animating the hover text in (a fade is fine; a wipe is not the point).

## Design

### Spell bar (`game/ui/spell_bar.gd`)

A slot becomes a 76×76 `Control` drawn by a small `SpellSlot` inner class:

- The spell's `IconSet.ability_icon(id)` texture, drawn with nearest filtering so
  the 256 px badge stays crisp at 76 px.
- A cooldown arc: `draw_arc` around the icon's rim, 4 px, cyan
  `Color(0.31, 0.75, 0.78)`, sweeping from 12 o'clock clockwise by the fraction
  of the wait already spent. At full readiness the arc closes into a full ring;
  while cooling the icon is drawn at 55% alpha, exactly as the label dims today.
- An imbued first slot gets a 2 px ring in the element's own colour
  (`ElementFx.color(imbue)`), so "this weapon is on fire" is visible without text.
- `mouse_filter = STOP` on the slot (the bar itself stays IGNORE) so it can be
  hovered; nothing else in the bar uses clicks.

Hovering a slot shows that spell's block above the bar — the same four lines the
`?` box prints (name + level, effect, ranks, imbue note). It is a `PopupPanel`-free
implementation: a small `PanelContainer` the bar owns, positioned above the
hovered slot, hidden on exit, and shown for the focused slot as well.

### Level-up card (`game/ui/card_view.tscn`, `game/ui/card_view.gd`)

- Card shrinks from 320×194 to 176×176; the icon is 112×112, centred.
- `Name`, `Rarity` and `Detail` are hidden by default.
- Rarity stays legible without words: the card's border takes the rarity colour
  (`CardView` already owns the panel stylebox) and a small 8 px dot sits in the
  top-right corner. This is the one piece of information that must not need a
  hover, because it is what the player is gambling on.
- On hover or focus, a scrim (`Color(0.02, 0.04, 0.05, 0.82)`) fades in over the
  icon and the three labels draw on top of it. The card's size never changes, so
  the row does not reflow when the pointer moves.
- The offer's icon comes from `IconSet.card_icon(card)`: a stat card shows its
  stat icon, an aspect card its aspect icon, an imbue its element, and a
  learn/replace the spell's own art.

### Shared text

`SpellHelp`'s row builder becomes the single place a spell's four lines are
assembled. Both the `?` box and the bar's hover use it, so a change to
`SpellText` lands in both. The card hover keeps using `CardText`, which is
already its own formatting and must not be duplicated.

## Risks

- **A card that is only an icon is a worse decision aid.** The rarity colour and
  dot are the mitigation; if it still reads as guesswork, the fallback is to keep
  the name label permanently visible under the icon.
- **Hover is not available on a gamepad.** Focus covers cards; the spell bar has
  no focus model, so the bar's hover text is mouse-only. The `?` box remains the
  controller-safe path and is the reason it is not being removed.
- `slot_text()` is used by tests and by nothing else; it is replaced by
  `slot_icon()`/`slot_caption()` rather than kept as a dead API.

## Verification

- `game/tests/test_spell_bar.gd` updated: a slot carries its ability's icon
  texture, the cooldown fraction still drains, an empty bar draws nothing, and a
  refresh replaces slots.
- `game/tests/test_card_view.gd` (new): a card binds its icon, hides its three
  labels until hovered, and reveals exactly those three on hover; rarity sets
  the border colour.
- `game/tests/test_spell_help.gd` still green: the `?` box is untouched.
- Full suite green, plus screenshots at 1920×1080 of the level-up screen at rest
  and under a hover, and the HUD bar at rest and hovered.

## What was built (and where it differs)

- **Bar:** game/ui/spell_bar.gd now holds SpellSlot children. slot_text()
  is gone; the API is slot_count(), slot_id(), slot_icon(), slot_level(),
  slot_imbue() and slot_fraction(). The bar no longer prints anything, and
  hud.gd moved it up from -136/-60 (bottom offsets) to clear the 80 px discs.
- **Slot:** game/ui/spell_slot.gd draws the disc, the imbue ring, the icon
  (dimmed to 55% while cooling) and the cooldown arc in _draw(). Its tip is a
  real child, so the words are laid out by the same SpellHelp.row_for() that
  the "?" box uses — one renderer, two entry points.
- **Cards:** game/ui/card_view.tscn is 176x196 with a 92 px icon, a 10 px
  rarity dot and a 2 px rarity border. Name / rarity / detail and a scrim are
  revealed together on hover or focus; the scrim is inset by 2 px so it never
  swallows the border that carries the rarity.
- **Rarity palette** lives in CardView.COLOURS: Common grey-teal, Uncommon
  green, Rare blue, Legendary violet, Mythic amber. 
arity.gd still owns the
  weights; colour is a view concern.
- **Deviations from the sketch:** cards are 176x196 (not 176x176 — the detail
  line needed a third row), the icon is 92 px, and CardView keeps pressed
  rather than the old click-through, so card_screen.gd connects pressed.
- **Capture:** game/tests/capture_icon_hud.gd shoots all four states over a
  live arena run at 1920x1080.

## Boxless pass (second slice)

The owner asked for the cards to be nothing but art, larger, with the words on
hover and no frame of any kind. That meant changing the art, not only the tile:

- **The badge was in the PNG.** 
ender_badge() drew the rounded plate, the rim
  and the inner glint into every icon, so a borderless tile still showed a box.
  compose(..., bare=True) now skips the plate, keeps the ink outline and the
  hue glow, and the art is authored with its own 6% margin — zooming it to the
  frame edge clips the outermost sparks, so zoom stays at 1.0 and the UI scales
  instead. The old look is still one flag away: python tools/icon_forge/forge.py
  --badge.
- **Cards are 200x260 of nothing.** card_view.tscn uses StyleBoxEmpty so the
  Panel draws no face, the icon fills 200x182, and the three labels sit under it
  with a 5 px ink outline instead of a plate behind them. At rest a card is the
  icon alone; hover or focus adds the words. Rarity is no longer a dot in the
  corner — it is the colour of the rarity word, which only exists when the words
  do.
- **The bar keeps its disc.** The 76 px disc is what the cooldown arc is drawn
  against and what keeps a bare emblem legible over grass; the emblem inside it
  is now the bare art, so the two screens share one icon set.
- **Actions row** moved to 146..184 to clear the taller tiles.
- Two test-hygiene fixes fell out of the leak hunt: IconSet.forget() clears the
  static texture cache before the runner quits, and test_card_view.gd tracks
  every view it builds so a test that errors mid-body cannot leave a node behind.

## Rarity pips (third slice)

Rarity had to stay readable at rest without a frame, so each tile carries one
pip per rung under the art: 1 for Common through 5 for Mythic, drawn in the
rung's own colour, `PIP_SIZE` 9 with a 1.5 px dark rim (`PIP_RIM`
Color(0.02, 0.04, 0.05, 0.8)) because a grey Common pip on bright grass is
otherwise invisible. The pips are painted in `CardView._draw()` rather than
built as nodes — five controls that never change and never take input are five
controls too many.

The old border palette is reused verbatim, so a Mythic card still reads amber
and a Rare card still reads blue, just at 9 px instead of 2 px of frame. The
tile grew to 200x282 to hold the pips between the art and the words, and
`card_screen.tscn` Actions moved to 152/190 to clear it.

`game/tests/capture_icon_hud.gd` gained `_capture_rarity_row()`, which renders
one tile per rung side by side into `builds/shots/icon_cards_rarity.png`: a
random draft deals whatever it likes, so the ladder needs a deterministic
screenshot to be judged as a set.

## Bare bar and aspect badges (third slice)

- The spell bar lost its 76 px disc. A ready spell draws its art and nothing else;
  the cooldown arc only appears while the spell is actually cooling (a full
  circle would have been a ring, i.e. another frame). An imbued spell shows a
  small element-coloured dot at its lower right instead of a full ring.
- Cooling dims with a desaturated tint (`COOLING_TINT`) rather than alpha: half
  transparent art over bright grass turns to mud.
- Aspect cards no longer show the aspect glyph alone. `IconSet.card_icon` returns
  the spell's own icon for `kind == "aspect"` (falling back to the aspect glyph
  when the card has no `ability_id`), and `CardView` draws a small 44 px chip
  with the aspect glyph at the tile's top-left, so "Volley · Reach +1" still reads
  as Volley and carries the reach mark.
