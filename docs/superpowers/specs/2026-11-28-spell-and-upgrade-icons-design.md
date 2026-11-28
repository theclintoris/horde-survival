# Spell and upgrade icons — design

Date: 2026-11-28. Owner approved the scope on 2026-11-28: level-up cards only
(21 upgrade icons), plus every in-game spell and weapon (19). 40 icons total.

## Intent

The game has no icon language at all. The level-up screen is four text boxes and
`game/ui/spell_bar.gd` draws a name plus a cooldown bar. Every ability is
described in `HANDOFF.md:552` as "data plus VFX plus an icon", and the icon is
the one third that does not exist. This set gives the player something to read
at a glance: which spell is in a slot, what a card is offering, which element is
being imbued.

## Goals

- 19 ability icons: wizard ×10, cleric ×9.
- 21 upgrade icons: 6 stat, 7 aspect, 8 imbue. Learn/Replace cards reuse the
  spell icon, so the level-up screen is covered end to end.
- One visual language: flat-shaded low-poly emblem, near-black outline, one
  saturated hero colour, on the game's dark-teal badge with a cyan-family rim.
- 256×256 transparent PNG, readable at 72 px (card) and 28 px (spell slot).
- Reproducible: one committed generator, no hand-edited binaries.
- A lookup (`IconSet`) so a card dictionary or an ability id resolves to a path
  without the UI hard-coding filenames.

## Non-goals

- Scroll and meta-shop icons (out of the approved scope).
- Per-spell aspect variants: an aspect is one icon, not ten.
- New spell VFX, new art for the 3D bodies, the 100-ability roster.
- Rewiring `card_view.tscn` / `spell_bar.gd` to draw the icons. The assets and
  the lookup ship first; wiring is the next slice and needs its own test pass.

## Approaches considered

1. **Local SDXL-turbo generation** (`imagegen-local`). Fast per image, but 40
   images drift in line weight, palette and shading; alpha cutouts leave matte
   halos; every icon needs retries. Rejected: the set must look like one hand
   drew it, and at 28 px AI detail turns to mush.
2. **One hand-authored SVG per icon.** Best ceiling, but 40 files with no shared
   grammar, and a palette tweak means 40 edits.
3. **One procedural generator (Pillow, 4× supersampled, downsampled to 256).**
   Chosen. A small primitive library (gem, blade, flame, bolt, shield, ring,
   skull, hourglass, feather, boot, flask, scythe…) composes every emblem from
   flat facets; the badge, outline and glow are one shared pass. A palette
   change is one constant.

## Design

### Icon grammar

- Canvas 256×256, transparent. Badge inset 16, radius 42.
- Badge fill is a vertical gradient `#14232b → #091116`, rim `#3c5f69` mixed 35%
  toward the icon's hue, plus a 1 px inner glint at 10% white.
- Emblem: flat polygons only, 2–3 tones of one hue, shaded by a fixed light from
  the upper left. No gradients inside the emblem.
- Outline: the emblem alpha dilated by 3 px at final size, filled `#1a1420`
  (the same near-black the 3D outline shader uses).
- Glow: the emblem alpha, blurred 9 px, tinted toward the hue at 55% — a halo,
  not a light source.

### Colour families

| Family | Hue | Rationale |
|---|---|---|
| Wizard | violet `#8e7bf0`, cyan `#6fe3f0` | the wizard's robe and staff orb |
| Cleric | gold `#e8ac58`, cream `#e9d9a7` | the cleric's trim and bone |
| Stats | cyan-steel `#7fd3e0` | the UI accent |
| Aspects | magenta-violet `#b07ce8` | reads as "modifier", distinct from stats |
| Imbues | `ElementFx.COLORS` exactly | the same colour the hit burst already uses |

### Symbols

| Id | Read |
|---|---|
| arcane_bolt | diamond bolt with a trail and a tip spark |
| arcane_blast | three concentric nova rings around a core |
| mana_lance | long tapered lance of light, diagonal |
| gravity_well | dark core with inward-pointing shards |
| blink | hollow after-image diamond, dashes, solid arrival |
| ward | shield with a gem and a barrier arc |
| sigil | ground-plane rune ring with ticks |
| arcane_orbit | core gem inside an orbit ring with two motes |
| time_warp | hourglass with a swirl |
| meteor | burning rock with a flame trail |
| mace | haft with a flanged head |
| mend | cross of light with sparks |
| zeal | flaming heart |
| swiftness | winged boot with speed chevrons |
| warding_light | shield backlit by rays |
| hymn_of_renewal | note inside a broken halo |
| sanctuary | lit dome over an altar |
| consecration | rune ring under a radiant cross |
| absolution | chalice with rising light |
| damage | crossed blades |
| cast_speed | spiral with clock ticks |
| critical_damage | starburst with a blade |
| critical_chance | die with a spark |
| max_hp | heart with a plus |
| move_speed | three chevrons |
| strength | fist |
| speed | feather |
| reach | four outward arrows |
| multicast | three gems in a fan |
| shield (aspect) | shield with a hex |
| duration | hourglass |
| reduction | shield with a minus |
| fire/water/lightning/poison/acid/ice/light/death | flame, droplet+wave, bolt, skull+drops, flask+drip, snowflake, sun, scythe+wisp |

### Files

- `tools/icon_forge/forge.py` — generator (Pillow only, offline).
- `game/ui/icons/abilities/<ability_id>.png` ×19.
- `game/ui/icons/upgrades/<key>.png` ×21.
- `game/ui/icons/icon_sheet.png` — contact sheet for review.
- `game/ui/icon_set.gd` — `class_name IconSet`, static lookups.

## Verification

- Every expected id resolves to an existing PNG at 256×256 with an alpha channel.
- Contact sheet reviewed at full size and again at 72 px and 28 px on the card
  background.
- `godot --headless --import` succeeds; the existing suite still passes, since
  no scene or script behaviour changes.
- `game/tests/test_icon_set.gd` holds the set honest: it reads the ability ids
  out of `classes/wizard.json` and `classes/cleric.json`, walks
  `CardDeck.STAT_POOL`, `Aspects.LABELS` and `ImbueEffects.offered_elements`,
  and fails if any of them resolves to null or if the shipped PNG count drifts
  from 19 + 21.

## Regenerating

```
python tools/icon_forge/forge.py                 # all 40 + sheet + size strip
python tools/icon_forge/forge.py --only meteor   # one icon, sheet still rebuilt
```

Then `godot --headless --path game --import` so the new PNGs get their `.import`
sidecars. The sheet and the size strip are review artefacts, not shipped art:
they live in `game/ui/icons/` next to the subfolders.

## Result (2026-11-28)

40 icons drawn, reviewed at 256, 72 and 28 px, and imported. Two revisions came
out of review: `death` first read as a parasol (a crescent domed over the shaft)
and was rebuilt as a side-swept blade on a vertical shaft; `meteor` first read
as a campfire beside a rock and was rebuilt as a single comet trail. Both lessons
belong in the grammar above: a silhouette reads as an object only when its mass
sits on one side of its axis.

