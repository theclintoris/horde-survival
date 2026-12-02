"""Draw the enamel spell, upgrade, and debuff icons. Requires Pillow.

Run python tools/icon_forge/redraw.py from the repository root.
"""

import json
import math
from pathlib import Path

from PIL import Image, ImageColor, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[2]
ICONS = ROOT / "game/ui/icons"
CLASSES = ROOT / "game/classes"
SIZE = 256
INK = "#14131e"
BONE = "#fff1d4"

# Coordinates are on a 24-unit square. Each stroke is independent, so a glyph
# stays legible when it is paired with a second symbol or stamped on a badge.
# p = solid polygon, c = engraved polygon, l = rounded stroke, o = disc, r = ring.
GLYPHS = {
    "flute": "p 2 15 20 5 23 8 5 18; o 8 14 1.3; o 12 12 1.3; o 16 10 1.3; l 4 17 6 21",
    "notes": "l 7 18 7 5 19 2 19 14; o 4 18 3; o 16 15 3",

    "comet": "p 2 21 7 8 13 3 20 4 22 10 17 17; c 4 19 14 10 10 10",
    "burst": "p 12 1 15 8 22 5 19 12 23 17 16 17 12 23 9 17 2 19 5 12 2 5 9 8",
    "spear": "p 22 2 18 13 14 13 6 22 2 18 11 10 11 6; l 15 9 19 5",
    "portal": "r 12 12 9 8; l 14 3 8 8 8 14 12 17; o 13 12 2",
    "gate": "l 4 22 4 11 8 4 12 2 16 4 20 11 20 22; l 3 21 21 21; p 9 20 9 12 12 9 15 12 15 20",
    "shield": "p 12 2 21 6 20 15 16 20 12 23 8 20 4 15 3 6; l 12 6 12 17",
    "rune": "r 12 12 10 10; l 6 16 12 5 18 16 6 16; o 12 12 1",
    "orbit": "r 12 12 10 6; o 12 12 3; o 5 6 3; o 20 15 3",
    "clock": "r 12 12 9 9; l 12 6 12 12 16 15; l 9 2 15 2",
    "meteor": "p 6 18 4 12 8 7 12 7 21 2 17 11 19 15 15 21 10 22; o 11 15 3",
    "mace": "l 3 21 14 10; p 10 4 14 5 16 1 19 5 23 5 21 9 23 13 19 13 17 17 15 13 11 13 13 9",
    "heart": "p 12 22 3 14 2 8 5 4 9 4 12 7 15 4 19 4 22 8 21 14; l 6 11 10 11 12 8 14 14 18 14",
    "flame": "p 12 1 16 8 16 11 20 8 22 14 20 19 16 22 8 22 3 18 2 13 6 7 7 13 10 9; c 9 20 9 16 13 12 16 17 14 21",
    "wing": "p 1 14 8 12 15 4 22 2 21 8 17 11 20 11 18 15 13 16 15 17 12 21 5 21; l 5 17 13 13",
    "lantern": "l 9 6 9 3 15 3 15 6; p 6 7 18 7 20 13 17 21 7 21 4 13; c 12 9 15 14 12 18 9 14",
    "bell": "p 12 3 16 6 17 13 21 17 21 19 3 19 3 17 7 13 8 6; o 12 22 2",
    "halo": "r 12 9 10 5; l 12 1 12 3; l 12 16 12 22; l 3 16 5 18; l 21 16 19 18",
    "sun": "o 12 12 5; l 12 1 12 4; l 12 20 12 23; l 1 12 4 12; l 20 12 23 12; l 4 4 6 6; l 20 4 18 6; l 4 20 6 18; l 20 20 18 18",
    "chalice": "p 4 3 20 3 19 9 16 14 13 15 13 20 19 21 19 23 5 23 5 21 11 20 11 15 8 14 5 9; l 8 7 16 7",
    "lift": "p 12 2 23 12 17 12 17 20 7 20 7 12 1 12; l 8 23 16 23",
    "sword": "p 22 2 21 9 12 17 8 13 17 3; l 6 12 12 18; l 9 15 3 21",
    "impact": "l 2 13 8 11; l 5 3 9 7; l 15 2 14 7; l 22 7 18 10; l 21 18 17 15; l 11 22 12 17; o 13 12 2",
    "swirl": "l 20 7 18 4 12 2 5 6 2 12 5 19 11 22 18 19 22 13 19 9 13 7 8 11 9 16 13 17",
    "chevrons": "p 2 5 7 5 13 12 7 19 2 19 8 12; p 12 5 17 5 23 12 17 19 12 19 18 12",
    "helm": "p 12 2 19 5 22 11 21 17 16 21 8 21 3 17 2 11 5 5; l 5 12 10 13 10 17; l 19 12 14 13 14 17",
    "horn": "p 3 10 11 9 21 3 21 18 12 14 8 14 9 20 6 21; l 3 10 3 15",
    "fist": "p 5 4 18 4 21 8 21 14 16 20 15 23 7 23 7 19 3 14 3 8; l 6 10 17 10 17 15; l 10 5 10 9; l 14 5 14 9",
    "flag": "l 5 3 5 23; p 6 4 22 4 18 9 22 15 6 15; l 9 8 15 8",
    "hammer": "l 7 21 14 9; p 5 5 10 1 22 9 20 15 16 16 4 8; l 8 5 19 12",
    "wall": "p 2 6 22 6 22 20 2 20; l 2 11 22 11; l 2 15 22 15; l 7 6 7 11; l 16 6 16 11; l 12 11 12 15; l 7 15 7 20; l 16 15 16 20",
    "hand": "p 7 22 7 17 2 12 3 9 6 9 8 12 8 4 10 3 11 11 12 1 14 1 15 11 16 3 18 4 18 12 20 7 22 8 21 17 17 22",
    "balance": "l 12 3 12 21; l 7 22 17 22; l 3 7 21 7; p 5 8 1 16 9 16; p 19 8 15 16 23 16; o 12 6 2",
    "field": "p 12 3 23 12 12 21 1 12; l 5 9 15 17; l 9 6 19 14; l 5 15 15 7; l 9 18 19 10",
    "bow": "l 9 2 16 6 19 12 16 18 9 22 11 12 9 2; l 2 12 21 12; p 19 9 23 12 19 15",
    "target": "r 12 12 8 8; l 12 1 12 5; l 12 19 12 23; l 1 12 5 12; l 19 12 23 12; o 12 12 2",
    "arrows": "l 4 19 4 8; p 1 8 4 3 7 8; l 12 22 12 6; p 9 6 12 1 15 6; l 20 19 20 8; p 17 8 20 3 23 8",
    "arrow": "l 3 20 18 5; p 12 5 22 2 19 12; p 2 13 7 13 11 17 11 22 7 20 4 20",
    "trap": "r 12 13 10 7; p 4 10 8 10 6 15; p 10 7 14 7 12 13; p 16 10 20 10 18 15; l 9 20 9 22 15 22 15 20",
    "net": "l 12 2 22 12 12 22 2 12 12 2; l 7 7 17 17; l 17 7 7 17; l 7 7 17 7 17 17 7 17 7 7",
    "boot": "p 5 3 14 3 14 10 18 14 21 14 22 18 20 21 4 21 3 18 7 14; l 6 17 12 17 14 14",
    "leaf": "p 21 2 21 11 17 17 11 20 5 18 3 12 7 6 13 3; l 3 22 16 8; l 11 13 16 13",
    "print": "o 6 9 2.5; o 11 5 2.5; o 16 6 2.5; o 20 10 2.4; p 5 17 9 13 15 12 19 17 17 21 12 20 7 21",
    "dagger": "p 14 5 22 2 20 11 12 16 8 12; l 7 11 13 17; l 10 14 4 21",
    "ricochet": "l 2 5 8 19 14 5 20 15; p 16 15 22 19 23 11",
    "cloud": "p 3 18 1 14 4 10 7 9 9 4 14 3 18 6 19 10 22 11 23 15 20 18; l 5 22 15 22",
    "coin": "r 12 12 9 9; l 8 12 12 6 16 12 12 18 8 12",
    "eye": "p 1 12 6 6 12 4 18 6 23 12 18 18 12 20 6 18; o 12 12 4",
    "web": "l 12 2 12 22; l 3 7 21 17; l 3 17 21 7; l 12 4 19 8 19 16 12 20 5 16 5 8 12 4",
    "book": "p 2 3 10 3 12 5 14 3 22 3 22 19 15 19 12 22 9 19 2 19; l 12 7 12 18; l 5 8 9 8; l 15 12 19 12",
    "mask": "p 2 6 12 8 22 6 21 15 17 19 12 16 7 19 3 15; c 5 10 10 11 8 14; c 19 10 14 11 16 14",
    "skull": "p 5 4 12 2 19 4 22 9 21 15 17 17 16 22 8 22 7 17 3 15 2 9; o 8 11 2.4; o 16 11 2.4; l 12 17 12 21",
    "bone": "l 6 18 18 6; o 4 16 3; o 8 20 3; o 16 4 3; o 20 8 3",
    "grave": "p 6 21 6 9 8 4 12 2 16 4 18 9 18 21; l 3 22 21 22; l 12 7 12 16; l 9 10 15 10",
    "claw": "p 2 21 6 7 11 2 9 11 5 21; p 8 21 12 7 17 2 15 11 11 21; p 14 21 18 7 23 2 21 11 17 21",
    "beam": "p 2 16 20 4 22 5 11 21; l 5 10 12 5; l 15 19 22 13",
    "drop": "p 12 2 19 12 21 16 19 20 16 22 8 22 5 20 3 16 5 12; l 7 16 9 18",
    "bolt": "p 13 1 4 14 11 14 8 23 21 9 14 9 18 1",
    "crystal": "p 12 1 21 8 19 17 12 23 5 17 3 8; l 12 3 9 9 12 19 16 9 12 3",
    "crack": "l 10 1 7 8 15 10 9 16 12 23; l 14 10 21 6; l 9 16 3 14; l 10 19 17 21",
    "spark": "p 12 1 15 9 23 12 15 15 12 23 9 15 1 12 9 9",
    "horns": "p 2 3 8 8 12 7 16 8 22 3 21 12 18 18 12 22 6 18 3 12; c 5 12 10 13 9 16; c 19 12 14 13 15 16",
    "hound": "p 2 6 8 10 12 8 14 3 18 9 22 11 22 16 17 17 14 21 8 19 5 15; o 16 11 1.6",
    "tower": "p 3 3 7 3 7 7 10 7 10 3 14 3 14 7 17 7 17 3 21 3 21 11 18 14 19 22 5 22 6 14 3 11; l 12 15 12 20",
    "hourglass": "l 4 2 20 2; l 4 22 20 22; p 6 4 18 4 18 8 14 12 18 16 18 20 6 20 6 16 10 12 6 8; l 8 18 12 15 16 18",
    "snow": "l 12 2 12 22; l 3 7 21 17; l 3 17 21 7; l 9 4 12 7 15 4; l 9 20 12 17 15 20; l 3 11 7 9 7 5; l 21 11 17 9 17 5; l 3 13 7 15 7 19; l 21 13 17 15 17 19",
    "vial": "p 8 3 16 3 16 10 21 17 21 20 18 22 6 22 3 20 3 17 8 10; l 8 15 16 15; o 12 18 1.4",
    "waves": "l 2 7 6 5 10 5 14 8 18 8 22 6; l 2 13 6 11 10 11 14 14 18 14 22 12; l 2 19 6 17 10 17 14 20 18 20 22 18",
    "expand": "l 2 9 2 2 9 2; l 15 2 22 2 22 9; l 22 15 22 22 15 22; l 9 22 2 22 2 15; o 12 12 2.1",
    "filter": "p 2 3 22 3 16 11 14 13 14 20 10 22 10 13 8 11; l 7 6 17 6",
    "corrosion": "p 2 18 9 16 12 18 15 15 22 17 22 21 2 21; p 8 2 12 8 12 11 9 13 6 11 6 8; p 16 5 20 10 19 13 16 12 14 10",
}

# Each ability has its own composition. One glyph is centered, two combine a
# dominant glyph with a smaller inset, three read as a fan or a cluster.
SETS = {
    "bard": ("#df80b7", """
pied_piper flute notes
battle_ballad horn spark
quickstep_reel notes chevrons
iron_chorus helm bell
falcon_fanfare wing target
grand_crescendo burst notes
warding_refrain shield flute
mending_melody heart notes
renewal_nocturne leaf heart
cleansing_canticle sun flute
"""),

    "assassin": ("#e87387", """
dagger dagger
ghost_step mask boot
backstab dagger crack
bladestorm swirl dagger
assassinate target dagger
garrote portal claw
thousand_cuts claw spark
killers_focus eye target
deaths_ledger book skull
shadow_twin mask mask
"""),
    "cleric": ("#fbd589", """
mace mace
mend heart
zeal sun flame
swiftness wing spark
warding_light lantern shield
hymn_of_renewal bell heart
sanctuary halo gate
consecration field sun
absolution chalice spark
rally lift halo
"""),
    "knight": ("#9dbced", """
longsword sword
shield_bash shield impact
whirl sword swirl
lunge spear chevrons
iron_guard helm shield
warcry horn
ground_slam fist crack
banner flag
crushing_blow hammer impact
hold_the_line wall sword
"""),
    "necromancer": ("#cda5ed", """
death_bolt skull bolt
raise_skeleton_warrior skull sword
raise_skeleton_archer bow bone
reanimate grave lift
risen_husk helm bone
bone_colossus bone tower
siphoning_beam beam drop
decay_field field skull
grasping_hands hand grave
soul_burst burst skull
"""),
    "paladin": ("#f2bb72", """
warhammer hammer
hammerfall meteor hammer
charge chevrons sun
aegis shield sun
hand_of_the_fallen hand halo
vow_of_vigour book heart
judgement balance
warding_ground field shield
unbroken_line shield shield shield
martyrs_vow heart flame
"""),
    "ranger": ("#b8da83", """
longbow bow
aimed_shot target arrow
volley arrows
piercing_shot arrow crack
rain_of_arrows arrows cloud
snare_trap trap
barbed_net net
backstep boot wing
camouflage leaf eye
hunting_grounds print target
"""),
    "rogue": ("#b7a7ee", """
twin_daggers dagger dagger
fan_of_knives dagger dagger dagger
ricochet ricochet dagger
dash boot chevrons
shadowstep boot cloud
caltrops burst burst burst
smoke_bomb cloud
cutpurse coin dagger
evasion wing eye
blade_dance swirl sword
"""),
    "sorcerer": ("#86e6ed", """
arcane_dart crystal arrow
discharge bolt portal
force_lance beam spear
cataclysm crystal burst
rift_step gate chevrons
double_vision eye eye
orbiting_orbs orbit
charged_ground field bolt
mana_font chalice crystal
fracture crack crystal
"""),
    "warlock": ("#f29977", """
shadow_bolt comet horns
imp_pack horns horns horns
hell_hound hound
hellcaster flame horns
bulwark tower flame
rupture_imp horns burst
soul_lance spear flame
hellgate gate flame
mark_of_the_abyss eye rune
doom hourglass skull
"""),
    "wizard": ("#9faef7", """
arcane_bolt comet spark
arcane_blast burst
mana_lance spear crystal
gravity_well portal orbit
blink gate spark
ward shield rune
sigil rune
arcane_orbit orbit spark
time_warp clock swirl
meteor meteor
"""),
}

UPGRADES = """
acid #b8dd5e corrosion
cast_speed #a7b4f8 bolt clock
critical_chance #f2ce88 target spark
critical_damage #f48a8b burst target
damage #f0a582 sword spark
death #d0a1ed skull
duration #98c4e4 hourglass
fire #f59a61 flame
ice #9ce7fa snow
light #ffe1a0 sun
lightning #c3adff bolt
max_hp #ef96a6 heart lift
move_speed #a6d7be boot
multicast #d2b4f9 spark spark spark
poison #9de28b vial skull
reach #ade1e8 expand
reduction #a9bfd7 filter
shield #9dcfee shield
speed #b9c7fb chevrons
strength #ebba92 fist
water #78d7ef drop
"""

DEBUFFS = """
charmed #ef88da notes
burn #ff9753 flame
poison #aee66a vial
chilled #a1e9ff snow
corroded #ffe078 corrosion
soaked #6fcaf5 drop
"""


def mix(color, other, ratio):
    rgb = ImageColor.getrgb(color)
    target = ImageColor.getrgb(other)
    return tuple(round(a + (b - a) * ratio) for a, b in zip(rgb, target))


def glyph(draw, name, x, y, span, front, cut=INK, angle=0):
    """Stamp an independently scaled, rotated glyph with its engraved detail."""
    scale = span / 24
    radians = math.radians(angle)
    cos, sin = math.cos(radians), math.sin(radians)
    for command in GLYPHS[name].split("; "):
        op, *raw = command.split()
        numbers = list(map(float, raw))
        points = []
        for a, b in zip(numbers[::2], numbers[1::2]):
            u, v = (a - 12) * scale, (b - 12) * scale
            points.append((x + cos * u - sin * v, y + sin * u + cos * v))
        if op in ("p", "c"):
            draw.polygon(points, fill=front if op == "p" else cut)
        elif op in ("o", "r"):
            cx, cy = points[0]
            rx = numbers[2] * scale
            ry = numbers[3] * scale if op == "r" else rx
            box = (cx - rx, cy - ry, cx + rx, cy + ry)
            detail = cut if name in {"eye", "skull", "hound", "meteor"} else front
            if op == "o":
                draw.ellipse(box, fill=detail)
            else:
                draw.ellipse(box, outline=front, width=max(1, round(1.65 * scale)))
        else:
            color = cut if name in {"spear", "shield", "heart", "wing", "chalice",
                                     "lift", "helm", "fist", "flag", "hammer", "wall",
                                     "field", "boot", "leaf", "book", "skull", "grave",
                                     "drop", "crystal", "tower", "vial", "filter"} else front
            # Strokes outside filled silhouettes use the high-contrast ink.
            if name == "lift" or (name == "grave" and numbers[0] == 3):
                color = front
            width = max(2, round(1.55 * scale))
            draw.line(points, fill=color, width=width, joint="curve")
            radius = width / 2
            for cx, cy in points:
                draw.ellipse((cx - radius, cy - radius, cx + radius, cy + radius), fill=color)


def tile(hue, marks, kind):
    image = Image.new("RGBA", (SIZE, SIZE))
    draw = ImageDraw.Draw(image)
    edge = mix(hue, INK, .48)
    enamel = mix(hue, INK, .87)
    light = mix(hue, BONE, .43)

    if kind == "debuffs":
        draw.ellipse((9, 9, 247, 247), fill=INK, outline="#0b1017", width=9)
        draw.ellipse((20, 20, 236, 236), outline=hue, width=9)
        draw.ellipse((34, 34, 222, 222), fill=enamel)
        glyph(draw, marks[0], 128, 128, 173, light)
        return image

    frame = [(47, 10), (209, 10), (246, 47), (246, 208),
             (211, 248), (45, 248), (10, 209), (10, 47)]
    interior = [(51, 23), (205, 23), (233, 51), (233, 204),
                (204, 234), (52, 234), (23, 205), (23, 51)]
    draw.polygon(frame, fill=INK)
    draw.line(frame + frame[:1], fill="#090b13", width=7, joint="curve")
    draw.polygon(interior, fill=enamel)
    draw.line(interior + interior[:1], fill=edge, width=5, joint="curve")
    draw.line(interior[:5], fill=hue, width=3, joint="curve")
    # Thin diagonal enamel facets are stepped away from the symbol.
    draw.polygon([(26, 66), (66, 26), (202, 26), (231, 53), (231, 78), (76, 231),
                  (52, 231), (26, 203)], fill=mix(hue, INK, .91))
    draw.line([(47, 78), (47, 58), (58, 47), (78, 47)], fill=edge, width=3)
    draw.line([(209, 178), (209, 198), (198, 209), (178, 209)], fill=edge, width=3)
    draw.polygon([(128, 19), (136, 26), (128, 33), (120, 26)], fill=hue)
    draw.polygon([(128, 223), (135, 230), (128, 237), (121, 230)], fill=edge)

    if len(marks) == 1:
        glyph(draw, marks[0], 128, 134, 165, mix(hue, BONE, .60))
    elif len(marks) == 3:
        for y_shift, x, angle, span, color, mark in zip(
                (24, -19, 24), (79, 128, 177), (-26, 0, 26), (91, 126, 91),
                (hue, BONE, light), marks):
            glyph(draw, mark, x, 126 + y_shift, span, color, angle=angle)
    elif marks[0] == marks[1]:
        glyph(draw, marks[0], 89, 118, 115, light, angle=-12)
        glyph(draw, marks[1], 171, 142, 115, hue, angle=12)
    else:
        glyph(draw, marks[0], 107, 143, 145, light)
        glyph(draw, marks[1], 180, 79, 73, hue)
    return image


def sheet(rows, filename, nominal, columns):
    label_height = 24
    cell_w, cell_h = max(118, nominal + 20), nominal + label_height + 16
    image = Image.new("RGB", (columns * cell_w, math.ceil(len(rows) / columns) * cell_h), "#202432")
    draw = ImageDraw.Draw(image)
    font = ImageFont.load_default()
    for index, (name, icon) in enumerate(rows):
        x, y = (index % columns) * cell_w, (index // columns) * cell_h
        image.paste(resized := icon.resize((nominal, nominal), Image.Resampling.LANCZOS),
                    (x + (cell_w - nominal) // 2, y + 6), resized)
        words = name.replace("_", " ").split()
        lines = [""]
        for word in words:
            candidate = (lines[-1] + " " + word).strip()
            if draw.textlength(candidate, font=font) > cell_w - 10:
                lines.append(word)
            else:
                lines[-1] = candidate
        draw.multiline_text((x + cell_w / 2, y + nominal + 11), "\n".join(lines),
                            fill="#ede6d9", font=font, anchor="ma", align="center", spacing=1)
    image.save(ICONS / filename)


def render():
    rows = []
    for hero, (color, recipes) in SETS.items():
        root_rows = [line.split() for line in recipes.strip().splitlines()]
        kit = json.loads((CLASSES / f"{hero}.json").read_text(encoding="utf-8"))
        assert {row["id"] for row in kit} == {row[0] for row in root_rows}, hero
        rows.extend(("abilities", name, color, marks) for name, *marks in root_rows)
    for kind, recipes in (("upgrades", UPGRADES), ("debuffs", DEBUFFS)):
        rows.extend((kind, name, color, marks)
                    for name, color, *marks in map(str.split, recipes.strip().splitlines()))
    for kind in ("abilities", "upgrades"):
        on_disk = {path.stem for path in (ICONS / kind).glob("*.png")}
        authored = {name for section, name, _, _ in rows if section == kind}
        if on_disk:
            assert on_disk == authored, (kind, on_disk ^ authored)
    rendered = []
    for kind, name, hue, marks in rows:
        icon = tile(hue, marks, kind)
        (ICONS / kind).mkdir(exist_ok=True)
        icon.save(ICONS / kind / f"{name}.png")
        rendered.append((name, icon))
    sheet(rendered, "icon_sheet.png", 76, 10)
    sheet(rendered, "icon_sizes.png", 36, 10)


if __name__ == "__main__":
    render()
