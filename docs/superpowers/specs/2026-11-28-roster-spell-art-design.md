# Roster spell art — design

Date: 2026-11-28

## Why

The ranger's spells looked wrong: instead of arrows, every cast drew a colour and
a wide arc. The player asked for projectiles. Investigation found the same bug for
all seven new classes, so this slice covers every roster spell, not only the bow.

## Root cause

Three separate gaps, all of them in the seam between data and art:

1. `game/visuals/spell_recipes.gd` `IDS` listed only the nineteen wizard and
   cleric ids. `main.gd:1140` calls
   `SpellRecipes.build(id, ctx) if SpellRecipes.has(id) else SpellRecipes.build_weapon(ctx)`,
   so every one of the eighty new spells fell through to the generic weapon.
2. `build_weapon()` returns a `slash` — a 120° ring segment built at
   `game/visuals/spell_fx.gd:356` and drawn at the caster. That is the arc the
   player saw on every ranger cast.
3. `CLASS_TINTS` held only wizard green and cleric gold, so an unknown class fell
   back to wizard purple, and `Projectile.color_for()` fell back to cyan for any
   spell with no imbue — the "colour" the player saw.

`game/tests/test_spell_recipes.gd` only walked wizard and cleric, which is why
eighty art-less spells still passed.

## Shape grammar

Eighty recipes are not eighty functions. Each spell is a row naming one of fifteen
families plus the numbers that family needs:

| family | used by |
|---|---|
| `bow` | longbow, aimed_shot, volley, fan_of_knives, ricochet |
| `rain` | rain_of_arrows |
| `blade` | longsword, warhammer, twin_daggers, dagger |
| `slam` | shield_bash, ground_slam |
| `beam` | piercing_shot, garrote, force_lance, soul_lance, siphoning_beam |
| `field` | runes, nets, auras, grounds (18 spells) |
| `dash` | lunges, steps, charges (7 spells) |
| `blessing` | warcry, camouflage, focus buffs (7 spells) |
| `barrier` | iron_guard, aegis, vow_of_vigour |
| `summon` | all eleven `summon_persistent` rows |
| `nova` | bursts and discharges (5 spells) |
| `orbit` | whirl, blade_dance, orbiting_orbs |
| `bolt` | dart and bolt casts |
| `pull` | hellgate, fracture |
| `falling` | hammerfall, cataclysm, assassinate, doom |

Every family opens with something anchored at the caster (feet, muzzle, body), so
the existing "a cast starts at the caster" test still means something.

## Decisions

- **The bow keeps its cone.** The ranger's longbow is a 90° weapon with a cone
  hit; the fix was art, not damage. The shot now draws a fan of arrowheads across
  that same cone, and `arrows`/`fan` are data on the row.
- **One hue per class**, so two players of different classes never read as the
  same caster: knight steel 0.66/0.76/0.90, paladin gold 1.0/0.86/0.50, ranger
  pale lime 0.86/1.0/0.62, rogue smoke 0.60/0.62/0.86, assassin blood 0.92/0.24/0.34,
  sorcerer arc cyan 0.34/0.88/1.0, warlock hellfire 1.0/0.44/0.16, necromancer
  grave violet 0.66/0.38/0.92.
- **Un-imbued bolts belong to somebody.** `Projectile.tint(element, fallback)` and
  `_spawn_bolt` pass the caster's class tint, so an arrow is never the shared cyan.
- **Summons rise in front of the caster**, not under them: a glyph under the body
  reads as a self-buff.
- **The ring is the radius, the disc is a tint.** Fills at the full hitbox size
  saturated the frame into a flat bubble, so discs now sit at 0.7–0.8× radius and
  0.12–0.20 alpha.

## What changed

- `game/visuals/spell_recipes.gd`: ten class tints; `ROSTER` table with all eighty
  ids; `has()`/`ids()` cover both; `_by_family()` plus fifteen family builders.
- `game/combat/projectile.gd`: `color_for(element, fallback)` / `tint(element, fallback)`.
- `game/scenes/main.gd`: `_spawn_bolt` passes the caster's class tint.
- `game/tests/test_spell_recipes.gd`: walks every class in `classes.json`, asserts
  each shipped spell has its own recipe (not the generic slash), each class has a
  unique tint, volley sends five arrowheads, rain telegraphs before it falls, and
  a rune holds for its data duration.
- `game/tests/capture_ranger_spells.gd`, `game/tests/capture_roster_casts.gd`:
  render one cast per emitter/class in the real arena.
- `builds/shots/roster_casts.png`: the contact sheet.

## Verification

- `godot --headless --path game --script res://tests/run_all.gd` → 817 passed,
  0 failed.
- Ranger casts captured at 1920x1080 in the arena: arrows fly along the aim and
  land in front of the player; the 120° arc is gone.

## Second pass

- **Arrows** are three pieces now: a fletched shaft in a near-white core blended
  45% toward the class hue, two splayed fletching streaks at the tail in the class
  hue, and an arrowhead at the landing point. The white is what separates the shot
  from the meadow; the hue is what keeps it owned.
- **`piercing_shot` has its own family** (`pierce`): a full-length arrow with a
  bright core, a wider ghost of the class hue around it, fletching, and an impact
  ring at the far end. It is no longer the shared thin beam.
- **Delayed strikes telegraph with a light column**: a soft downward beam at the
  target plus a ring held for the whole delay, so a hammerfall reads before it
  lands instead of popping in.
- **Pool budget** rose from 67 to 79 nodes (16 shards, 16 streaks) because a
  five-arrow volley is now three beats per arrow. `test_spell_fx.gd` pins the new
  total with the reason.

## Known rough edges

- Fletching is a beat too subtle to read at play zoom; the head does the work.
- A ranger's lime tint is still the hardest to separate from the meadow, which is
  why the shaft carries a hot core rather than the hue alone.
- `piercing_shot`'s halo is a wide, low-alpha streak: at extreme range it thins
  into a hairline.

## Icons for the roster (120 total)

`tools/icon_forge/roster.py` draws the 80 roster abilities with the same badge-free
grammar as the original set: flat facets, a near-black outline, one class hue.
It imports `forge.py` for the primitives and adds the shapes those spells need
(arrow head, dagger, hammer, bow, trap jaws, net, smoke, gate, bone, claw, eye,
banner, book, coin, roar, crescent, lance, hand).

Colours follow `SpellRecipes.CLASS_TINTS`, so a spell's icon and its cast share a
hue: knight steel, paladin gold, ranger leaf, rogue smoke, assassin blood,
sorcerer cyan, warlock hellfire, necromancer grave violet.

Run `python tools/icon_forge/roster.py` to redraw all 80, or
`python tools/icon_forge/roster.py --only longbow` for one; then
`godot --headless --path game --import`. The script rebuilds `icon_sheet.png`
and `icon_sizes.png` from every PNG on disk, so the contact sheet always shows
the whole set (99 abilities + 21 upgrades).

`game/tests/test_icon_set.gd` now walks `classes.json`, so a new class cannot
ship without icons, and it asserts the imported PNG count (99 / 21).
